extends SceneTree
## Isolated native playable-motion fixture. Production asset/art, inventory,
## living world, LAN and named households are not changed or instantiated.
const Cattle = preload("res://game/lr060_cattle_mover.gd")
const A = preload("res://game/lr060_cattle_activity.gd")
const GROUND_Y := 8.0
const NODES := [
	Vector3(-1.10,GROUND_Y,0.60), Vector3(1.10,GROUND_Y,0.60),
	Vector3(-1.10,GROUND_Y,-2.50), Vector3(1.10,GROUND_Y,-2.50),
	Vector3(-1.10,GROUND_Y,-7.30), Vector3(1.10,GROUND_Y,-6.80),
	Vector3(-3.70,GROUND_Y,-2.50), Vector3(3.70,GROUND_Y,-2.50),
	Vector3(-3.70,GROUND_Y,-.05), Vector3(3.70,GROUND_Y,-.05),
]
const EDGES := [
	Vector2i(0,2), Vector2i(1,3), Vector2i(2,4), Vector2i(3,5), Vector2i(4,5), Vector2i(0,1),
	Vector2i(2,6), Vector2i(3,7), Vector2i(6,8), Vector2i(7,9)
]
var world: Node3D
var cows: Array[CharacterBody3D] = []
var previous: Dictionary = {}
var max_step_m := 0.0
var left_bounds := false
var checks: Array[Dictionary] = []
var summaries: Dictionary = {}
var plan_nodes := PackedVector3Array()
var plan_edges: Array[Vector2i] = []
var adult_stations := PackedInt32Array([4,6,8,0])
var calf_stations := PackedInt32Array([5,7,9,1])


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"label": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))


func box(at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = at
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	world.add_child(body)
	return body


func actor_named(id: String, owner: String, stage: String, dam: String, start: int) -> CharacterBody3D:
	var mover := Cattle.new()
	var stations := calf_stations if stage == "calf" else adult_stations
	var configured := mover.configure_profile(id,owner,stage,dam,plan_nodes,plan_edges,stations,start)
	check(id + "+" + owner + " valid isolated actor profile",configured)
	mover.position = plan_nodes[start] + Vector3.UP*.06
	world.add_child(mover)
	cows.append(mover)
	return mover


func frame() -> void:
	await physics_frame
	for actor in cows:
		if not is_instance_valid(actor):
			continue
		var pos := actor.global_position
		var id := actor.get_instance_id()
		if previous.has(id):
			var old: Vector3 = previous[id]
			max_step_m = maxf(max_step_m, pos.distance_to(old))
		previous[id] = pos
		left_bounds = left_bounds or not pos.is_finite() or pos.x < -4.5 or pos.x > 4.5 or pos.z < -7.9 or pos.z > 1.30 or pos.y < GROUND_Y - .05


func ticks(count: int) -> void:
	for _i in count:
		await frame()


func until_state(mover: CharacterBody3D, target: StringName, limit: int) -> bool:
	for i in limit:
		await frame()
		if mover.state == target:
			return true
	return false


func position_ok(mover: CharacterBody3D, node: int) -> bool:
	return mover.reached_node == node and mover.is_on_floor() and mover.position.distance_to(plan_nodes[node]) < .39


func plan_signature() -> String:
	return JSON.stringify([plan_nodes,plan_edges,adult_stations,calf_stations]).sha256_text()


func run() -> void:
	plan_nodes = PackedVector3Array(NODES)
	plan_edges.assign(EDGES)
	var before := plan_signature()
	world = Node3D.new()
	root.add_child(world)
	box(Vector3(0,GROUND_Y-.5,0),Vector3(36,1,36),1)
	var invalid := Cattle.new()
	var duplicate := plan_edges.duplicate()
	duplicate.append(plan_edges[0])
	check("duplicate corridor rejected before owning shape or route",not invalid.configure_profile("bad", "fixture-a", "adult", "", plan_nodes, duplicate, adult_stations, 0))
	invalid.free()
	var adult := actor_named("cow-fixture", "fixture-a", "adult", "", 0)
	var calf := actor_named("calf-fixture", "fixture-a", "calf", "cow-fixture", 9)
	var wrong := Cattle.new()
	check("same ID in a different household is refused",wrong.configure_profile("cow-fixture", "fixture-b", "adult", "", plan_nodes, plan_edges, adult_stations, 0) and not calf.bind_dam(wrong))
	wrong.free()
	var wrong_graph := Cattle.new()
	var reversed_edges := plan_edges.duplicate()
	reversed_edges.reverse()
	check("wrong navigation graph fingerprint is refused",wrong_graph.configure_profile("cow-fixture","fixture-a","adult","",plan_nodes,reversed_edges,adult_stations,0) and not calf.bind_dam(wrong_graph))
	wrong_graph.free()
	var adult_shape: CapsuleShape3D = adult.collision_body.shape
	var calf_shape: CapsuleShape3D = calf.collision_body.shape
	check("actual long adult and smaller calf collision hulls",adult_shape.height > calf_shape.height and adult_shape.radius > calf_shape.radius and absf(adult.collision_body.rotation.x-PI*.5)<.00001)
	adult.set_clock_context(8.0)
	calf.set_clock_context(8.0)
	calf.set_local_authority(true)
	var dormant_position := adult.position
	await ticks(75)
	check("no authority leaves adult stationary and makes no route",adult.position==dormant_position and adult.state==&"dormant" and adult.route_builds==0)
	check("calf with no authorized dam stops on real floor",calf.state==&"waiting_dam" and calf.is_on_floor() and calf.route_builds==0 and calf.position.distance_to(plan_nodes[9])<.08)
	adult.set_local_authority(true)
	var grazed := await until_state(adult,&"foraging",840)
	check("authorized adult physically walks graph to forage",grazed and position_ok(adult,4) and adult.position.distance_to(dormant_position)>7.0,adult.route_diagnostics())
	check("only the separate same-home authorized adult binds the calf",calf.bind_dam(adult))
	var initial_gap := calf.position.distance_to(adult.position)
	var saw_follow := false
	var joined := false
	for _i in 1020:
		await frame()
		saw_follow = saw_follow or calf.intent==A.Intent.FOLLOW_DAM
		if calf.position.distance_to(adult.position)<2.35:
			joined = true
			break
	check("calf uses real same-household dam graph and closes the gap",saw_follow and joined and calf.is_on_floor() and initial_gap>5.0 and calf.route_builds>0,[initial_gap,calf.position.distance_to(adult.position),calf.route_diagnostics()])
	var block := box(Vector3(-1.25,GROUND_Y+.7,-4.7),Vector3(2.25,1.4,.35),16)
	adult.set_clock_context(11.0)
	calf.set_clock_context(11.0)
	var hits_wall := await until_state(adult,&"blocked",710)
	var blocked_position := adult.position
	var before_events: int = adult.blocked_events
	await ticks(165)
	check("solid blocked corridor is a stopped failure, not a late arrival",hits_wall and adult.blocked_events>=before_events and adult.blocked_events<=before_events+4 and adult.position.distance_to(blocked_position)<.12 and adult.position.z < -4.9 and not adult.complete and adult.is_on_floor(),adult.route_diagnostics())
	var witness: Dictionary = adult.route_diagnostics()
	var externally_held: PackedInt32Array = witness.path
	externally_held.clear()
	check("diagnostics expose a copy, not an externally mutable active path",adult.route_diagnostics().path.size()>1)
	block.queue_free()
	await frame()
	var watered := await until_state(adult,&"watering",960)
	check("removing a real blocker resumes the unchanged corridor and reaches water",watered and position_ok(adult,6) and adult.blocked_events>0,adult.route_diagnostics())
	summaries.water = {"position":[adult.position.x,adult.position.y,adult.position.z],"plans":adult.route_builds,"blocked":adult.blocked_events}
	adult.set_clock_context(13.0)
	calf.set_clock_context(13.0)
	await ticks(36)
	adult.set_local_authority(false)
	var hold := adult.position
	await ticks(55)
	check("revoking authority mid-route never moves body toward a goal",adult.position==hold and adult.velocity==Vector3.ZERO and adult.state==&"dormant")
	adult.set_local_authority(true)
	var rested := await until_state(adult,&"resting",590)
	check("rest arrives only after physical supported travel",rested and position_ok(adult,8),adult.route_diagnostics())
	adult.set_clock_context(20.0)
	calf.set_clock_context(20.0)
	var found_home := await until_state(adult,&"sheltered",890)
	var calf_home := await until_state(calf,&"sheltered",1050)
	check("night returns the same adult and calf to their own separate shelter anchors",found_home and calf_home and position_ok(adult,0) and position_ok(calf,1),[adult.route_diagnostics(),calf.route_diagnostics()])
	adult.set_local_authority(false)
	calf.set_clock_context(7.0)
	var last_calf_pos := calf.position
	await ticks(100)
	check("missing current dam authority leaves calf waiting and not pursuing a stale route",calf.state==&"waiting_dam" and calf.position.distance_to(last_calf_pos)<.08 and calf.is_on_floor())
	check("authored graph and anchors are bit-for-bit retained",plan_signature()==before,before)
	check("no teleport, boundary exit or invalid physical position",max_step_m<.065 and not left_bounds,max_step_m)
	summaries.maximum_step_m = max_step_m
	summaries.authored_sha256 = before
	var ok := checks.all(func(row):return row.passed)
	print("OROM_LR060_CATTLE_MOVEMENT " + JSON.stringify({"checks":checks,"summary":summaries,"passed":ok}))
	world.queue_free()
	await process_frame
	quit(0 if ok else 1)
