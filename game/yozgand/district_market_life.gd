extends Node3D
## First living-world slice, not a city-wide economy. Two site workers enact
## a district supply chain. No far-off character, vehicle, or route mesh ticks.
const Day := preload("res://game/yozgand/market_day.gd")
const Civic := preload("res://game/yozgand/civic.json")
const IN_RANGE := 40.0
const OUT_RANGE := 58.0
const LOOKUP_INTERVAL := 0.25
const ROLES := [&"loader", &"seller"]
const MASK := 1 | 2 | 4 | 16
var clock := Day.new()
var session: CanvasLayer
var player: CharacterBody3D
var land: Node3D
# Interface used only by the established NPC locomotion and bounded collision planner.
var lodges: Node3D
var rain := 0.0
var wind := 0.28
var nav := AStarGrid2D.new()
var workers := {}
var anchors := {}
var _shop := PackedVector2Array()
var _refresh := 0.0
var _last_minute := -1
var state := {}
var _shape := CapsuleShape3D.new()

class Worker extends "res://game/npc.gd":
	var duty: StringName
	func _ready() -> void:
		super()
		remove_meta("interaction_label")
	func _decide() -> void:
		pass # Only the district director may change the assigned post.
	func take_post(new_duty: StringName, target: Vector3) -> void:
		if duty == new_duty and destination.is_equal_approx(target): return
		duty = new_duty
		set_meta(&"market_duty", duty)
		obstacle_steering.reset()
		route.clear()
		destination = target
		state = "walk"
		var delta_xz := Vector2(target.x-global_position.x,target.z-global_position.z)
		if delta_xz.length_squared() > 0.16: route.append(target)

func setup(visit: CanvasLayer) -> void:
	session = visit
	land = visit.world
	player = visit.visitor
	_shape.radius = 0.34
	_shape.height = 1.72
	nav.cell_size = Vector2.ONE
	# Only the small bounded local planner samples it; this is not a baked map.
	nav.region = Rect2i(-1100, -1100, 5000, 7600)
	for c: Dictionary in Civic.data:
		if c.id != "shop": continue
		var gate := Vector2(c.gate[0], c.gate[1])
		var join := Vector2(c.join[0], c.join[1])
		var pavement := (join - gate).normalized()
		var side := Vector2(-pavement.y, pavement.x)
		_shop = PackedVector2Array([gate+0.8*side+0.7*pavement,gate+0.8*side+3.0*pavement,gate+0.8*side+4.9*pavement])
		break

func ground(x: float, z: float) -> float:
	return land.visit_floor_at(x, z)

func _resolve_sites() -> void:
	if not anchors.has(&"loader") and _shop.size() == 3:
		var pts := PackedVector3Array()
		for q in _shop: pts.append(Vector3(q.x, ground(q.x,q.y), q.y))
		anchors[&"loader"] = pts
	if anchors.has(&"seller"): return
	var panj: Node3D = land.get("panj") as Node3D
	if not is_instance_valid(panj) or not panj.built: return
	var bazaar: Node3D = panj.art.get("bazaar") as Node3D
	if not is_instance_valid(bazaar): return
	# East of the central spine, outside the stall posts, in bazaar-local metres.
	var a := PackedVector3Array()
	for p: Vector3 in [Vector3(1.1,0,7.7), Vector3(1.1,0,4.0), Vector3(1.1,0,2.5)]:
		a.append(bazaar.to_global(p))
	anchors[&"seller"] = a

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player): return
	var tick: bool = session.active() and not session.visit_controls.menu_open and not session._app_paused and session._app_focused
	if not tick:
		for body in workers.values():
			body.set_physics_process(false)
		return
	clock.advance(delta)
	_refresh -= delta
	if _refresh > 0: return
	_refresh = LOOKUP_INTERVAL
	if _last_minute != clock.now():
		_last_minute = clock.now()
		state = Day.at(_last_minute)
		land.set_meta(&"solo_market_clock_minute", int(state.minute))
	_resolve_sites()
	for role: StringName in ROLES:
		if not anchors.has(role): continue
		var pts: PackedVector3Array = anchors[role]
		var dist := player.global_position.distance_squared_to(pts[1])
		var body := workers.get(role) as Worker
		if is_instance_valid(body) and dist > OUT_RANGE * OUT_RANGE:
			workers.erase(role)
			body.queue_free()
			continue
		var duty: StringName = state[role]
		var target: Vector3 = pts[Day.post(state, role)]
		if not is_instance_valid(body):
			if duty == &"off_shift" or dist > IN_RANGE * IN_RANGE: continue
			body = _near_worker(role, target)
			if body == null: continue
			workers[role] = body
		body.set_physics_process(true)
		body.take_post(duty, target)
		# A shift ends by walking back to the entrance. Never vanish during a
		# watched departure; if the player stays alongside, keep this same body.
		if duty == &"off_shift" and body.route.is_empty() and dist > 9.0*9.0:
			if not _watched(body.global_position):
				workers.erase(role)
				body.queue_free()

func _watched(feet: Vector3) -> bool:
	var cams: Array[Camera3D] = []
	var primary := get_viewport().get_camera_3d()
	if is_instance_valid(primary): cams.append(primary)
	var handset: Node = session.get("handset") as Node
	var phone: Node = handset.get("phone") as Node if is_instance_valid(handset) else null
	if is_instance_valid(phone):
		var lens := phone.get("lens") as Camera3D
		var vp := phone.get("camera_viewport") as SubViewport
		if is_instance_valid(lens) and is_instance_valid(vp) and vp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			cams.append(lens)
	for cam in cams:
		if cam.is_position_in_frustum(feet+Vector3.UP*1.5) or cam.is_position_in_frustum(feet+Vector3.UP*.4):
			return true
	return false

func _near_worker(role: StringName, goal: Vector3) -> Worker:
	if not goal.is_finite() or not land.valid_visit_position(goal): return null
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(goal+Vector3.UP*0.75,goal-Vector3.UP*0.65,1)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.78 or absf(hit.position.y-goal.y) > 0.30: return null
	var feet: Vector3 = hit.position
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.collision_mask = MASK
	q.transform = Transform3D(Basis.IDENTITY, feet+Vector3.UP*0.91)
	if not space.intersect_shape(q, 1).is_empty(): return null
	var w := Worker.new()
	w.ecosystem = self
	w.actor_id = "yozgand_shop_loader" if role == &"loader" else "panj_bazaar_seller"
	w.display_name = "Борбардори мағоза" if role == &"loader" else "Фурӯшандаи бозор"
	w.model_index = 4 # Reuse shipped human skin; not two unique authored outfits.
	w.water_height = func(_x: float, _z: float) -> float: return -INF
	w.water_bed_height = ground
	w.position = to_local(feet+Vector3.UP*0.035)
	add_child(w)
	return w
