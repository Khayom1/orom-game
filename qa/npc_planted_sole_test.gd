extends SceneTree
## Real NPCs, flat/slope colliders, imported Rocketbox humanoid poses. Sample
## physical trace, authored swing and marker/bone clearance independently.
const Actor = preload("res://game/npc.gd")
const VillageResident = preload("res://game/village_resident.gd")
const CASES := [
	["flat_walk", Vector3.UP, "walk", false, false],
	["rise_walk", Vector3(0,.93969262,.34202014), "walk", false, false],
	["cross_walk", Vector3(.34202014,.93969262,0), "walk", false, false],
	["rise_stand", Vector3(0,.93969262,.34202014), "rest", false, false],
	["steep_walk", Vector3(0,.81915204,.57357644), "walk", false, false],
	["slope_run", Vector3(0,.93969262,.34202014), "flee", false, false],
	["slope_wade", Vector3(0,.93969262,.34202014), "walk", true, false],
	["slope_replica", Vector3(0,.93969262,.34202014), "rest", false, true],
]
const FLOOR_Y := 16.0
const TICKS := 380
const DT := 1.0 / 60
const SOLE_CENTER := Vector3(.096,.071,0)
const SOLE_HALF := Vector3(.012,.151,.071)

class Lane extends Node3D:
	var normal := Vector3.UP
	var player: Node3D
	var lodges: Node3D
	var humans: Array[CharacterBody3D] = []
	var rain := 0.0
	var wind := 0.0

	func ground(x: float, z: float) -> float:
		return 16.0 - (normal.x * x + normal.z * z) / normal.y

var world: Node3D
var cases: Dictionary = {}
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool, detail: Variant = "") -> void:
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))


func floor_at(normal: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), Vector3(0,FLOOR_Y,0))
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160,1,160)
	collider.shape = box
	collider.position.y = -.5
	body.add_child(collider)
	world.add_child(body)


func new_actor(i: int, lane: Lane, state: String, is_wet: bool, is_replica: bool) -> CharacterBody3D:
	var actor: CharacterBody3D = VillageResident.new() if is_replica else Actor.new()
	actor.model_index = i + 1
	actor.actor_id = "sole-fixture-" + str(i)
	actor.ecosystem = lane
	var x := float(i) * 1.7 - 4.25
	actor.position = Vector3(x, lane.ground(x,16) + .026, 16)
	actor.water_bed_height = lane.ground
	actor.water_height = func(px: float, pz: float) -> float: return lane.ground(px,pz) + .42 if is_wet else -INF
	actor.state = state
	if is_replica:
		actor.replica = true
	lane.add_child(actor)
	lane.humans.append(actor)
	actor._decision_timer = 1000.0
	actor.state_duration = 1000.0
	if state != "rest":
		var target := Vector3(x, lane.ground(x,-35), -35)
		actor.destination = target
		actor.route.assign([target])
	return actor


func quant(value: float) -> int:
	return roundi(value * 100000.0)


func hash_vector(hash: HashingContext, value: Vector3) -> void:
	hash.update(("%d,%d,%d;" % [quant(value.x),quant(value.y),quant(value.z)]).to_utf8_buffer())


func signature(physical: HashingContext, actor: CharacterBody3D) -> void:
	hash_vector(physical, actor.position)
	hash_vector(physical, actor.velocity)
	hash_vector(physical, actor.collision_shape.position)
	physical.update(("%d:%d:%d:%d;" % [quant(actor.facing), int(actor.is_on_floor()), actor.route.size(), int(actor.seated)]).to_utf8_buffer())


func representative_stance(clip: String, phase: float, side: int, model: int) -> bool:
	# Independently measured near-floor rearward travel from the source poses.
	# Use only the central part, away even from the fitter's fade boundaries.
	if clip == "idle" or clip == "idle_breathe" or clip == "idle_look_around":
		return true
	if clip == "stroll":
		if model % 2 == 1:
			return phase > .51 and phase < .675 if side == 0 else phase > .14 and phase < .25
		return phase > .14 and phase < .21 if side == 0 else phase > .54 and phase < .665
	if clip != "walk":
		return false
	if model % 2 == 1:
		return phase > .46 and phase < .60 if side == 0 else phase > .135 and phase < .185
	return phase > .125 and phase < .175 if side == 0 else phase > .49 and phase < .605


func crossing(case: Array) -> void:
	var label: String = case[0]
	var normal: Vector3 = case[1]
	var state: String = case[2]
	var wet: bool = case[3]
	var replica: bool = case[4]
	var grade_fit := label in ["rise_walk", "cross_walk", "rise_stand"]
	normal = normal.normalized()
	world = Node3D.new()
	root.add_child(world)
	floor_at(normal)
	var lane := Lane.new()
	lane.normal = normal
	lane.player = Node3D.new()
	lane.add_child(lane.player)
	world.add_child(lane)
	var physical := HashingContext.new()
	var protected := HashingContext.new()
	physical.start(HashingContext.HASH_SHA256)
	protected.start(HashingContext.HASH_SHA256)
	var per_rig: Array[Dictionary] = []
	var matched_stance: Array[Array] = []
	var toe_ids: Array[Vector2i] = []
	for i in range(6):
		var actor := new_actor(i,lane,state,wet,replica)
		var rig: Skeleton3D = actor.avatar.skeleton
		toe_ids.append(Vector2i(rig.find_bone("Bip01 L Foot"),rig.find_bone("Bip01 R Foot")))
		per_rig.append({"model":i+1,"samples":0,"mean_deg":0.0,"mean_clearance_m":0.0,"lowest_m":1.0,"upper_m":-1.0,"ground_ticks":0,"swim_ticks":0,"wade_ticks":0,"valid":true,"clips":{}})
	for tick in TICKS:
		await physics_frame
		lane.player.position = Vector3(0,lane.humans[2].position.y + 1,lane.humans[2].position.z)
		for i in range(6):
			var actor := lane.humans[i]
			if replica:
				actor.refresh_replica(DT)
			if tick < 100:
				continue
			if tick % 6 == 0:
				signature(physical,actor)
			var av: Node3D = actor.avatar
			var anim: AnimationPlayer = av.animator
			var phase := anim.current_animation_position / maxf(anim.current_animation_length, .001)
			var rig: Skeleton3D = av.skeleton
			var row: Dictionary = per_rig[i]
			row.ground_ticks += int(actor.is_on_floor())
			row.swim_ticks += int(actor.swimming)
			row.wade_ticks += int(actor.in_water and not actor.swimming)
			row.clips[av.active_clip] = int(row.clips.get(av.active_clip,0)) + 1
			for side in range(2):
				var bone := toe_ids[i][side]
				var foot := rig.global_transform * rig.get_bone_global_pose(bone)
				if not grade_fit or (av.active_clip in ["walk", "stroll"] and phase > .795 and phase < .96):
					hash_vector(protected, foot.origin)
					hash_vector(protected, foot.basis.x)
					hash_vector(protected, foot.basis.y)
					hash_vector(protected, foot.basis.z)
				if not representative_stance(av.active_clip,phase,side,i+1):
					continue
				var gap_at_origin := (foot.origin - Vector3(foot.origin.x,lane.ground(foot.origin.x,foot.origin.z),foot.origin.z)).dot(normal)
				var n := foot.basis.transposed() * normal
				var clearance := gap_at_origin + SOLE_CENTER.dot(n) - SOLE_HALF.dot(n.abs())
				var shoe_up := -foot.basis.x.normalized()
				var theta := rad_to_deg(acos(clampf(shoe_up.dot(normal),-1.0,1.0)))
				if grade_fit and tick % 4 == 0:
					matched_stance.append([tick,i,side,quant(phase),theta,clearance,foot.origin.x,foot.origin.y,foot.origin.z,shoe_up.x,shoe_up.y,shoe_up.z])
				if absf(gap_at_origin - .065) > .09:
					continue
				row.samples += 1
				row.mean_deg += theta
				row.mean_clearance_m += clearance
				row.lowest_m = minf(row.lowest_m,clearance)
				row.upper_m = maxf(row.upper_m,clearance)
				row.valid = row.valid and is_finite(clearance) and is_finite(theta)
	for row in per_rig:
		row.mean_deg /= maxi(row.samples,1)
		row.mean_clearance_m /= maxi(row.samples,1)
	check(label + " actual rigs and stable physical scenario", per_rig.all(func(row): return row.valid and row.swim_ticks == 0 and (replica or row.ground_ticks > 260) and (not wet or row.wade_ticks > 250)))
	if grade_fit:
		check(label + " two feet on six actual stock rigs supply finite mid-support traces", per_rig.all(func(row): return row.samples > 20 and row.lowest_m > -.24 and row.upper_m < .19),per_rig.map(func(row):return row.samples))
	cases[label] = {"rigs":per_rig, "physical_sha256":physical.finish().hex_encode(), "protected_pose_sha256":protected.finish().hex_encode(), "matched_stance":matched_stance}
	world.queue_free()
	await process_frame


func run() -> void:
	for a_case in CASES:
		await crossing(a_case)
	print("OROM_NPC_SOLE_ORIENTATION " + JSON.stringify({"cases":cases,"failures":failures}))
	quit(0 if failures == 0 else 1)
