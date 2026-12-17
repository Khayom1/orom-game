extends SceneTree
## Runs on a level terrain fixture, with OROM's unmodified stock player and camera.
const Site = preload("res://assets/hospital/hospital_site.gd")
const Player = preload("res://game/player.gd")
const Layout = preload("res://game/rural_layout.gd")
const Forecourt = preload("res://game/hospital_forecourt.gd")
const Approach = preload("res://game/hospital_approach.gd")
const Definition = Layout.CHASHMASOR_HOSPITAL
const ORIGIN: Vector3 = Definition.position
const YAW: float = Definition.yaw

class Stick:
	extends Control
	var vec := Vector2.ZERO
	var sprint := false
	func movement() -> Vector2: return vec
	func consume_look() -> Vector2: return Vector2.ZERO
	func running() -> bool: return sprint
	func travel_speed(walk: float, run: float) -> float: return (run if sprint else walk) * vec.length()
	func reset_input() -> void: vec = Vector2.ZERO

var site := Site.new()
var stick := Stick.new()
var actor := Player.new()
var ground := StaticBody3D.new()
var checks := 0
var failures: Array[String] = []
var walks: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool, reading: Variant = null) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FAILED ", label, " ", reading)

func at(x: float, y: float, z: float) -> Vector3:
	return site.to_global(Vector3(x, y, z))

func terrain_height(x: float, z: float) -> float:
	return maxf(ORIGIN.y, site.floor_height_at(Vector3(x, ORIGIN.y, z)))

func install_actor() -> void:
	var slab := BoxShape3D.new()
	slab.size = Vector3(56, .5, 56)
	var shape := CollisionShape3D.new()
	shape.shape = slab
	ground.add_child(shape)
	ground.position = ORIGIN + Vector3.DOWN * .25
	root.add_child(ground)
	root.add_child(stick)
	actor.controls = stick
	actor.terrain_height = terrain_height
	actor.position = at(0, .01, 12)
	actor.last_safe_position = actor.position
	actor.yaw = YAW
	root.add_child(actor)

func load_close() -> bool:
	for _i in 2000:
		if site.get_node_or_null("HospitalNear") != null: return true
		await process_frame
	return false

func test_streaming() -> void:
	var far := site.get_node("HospitalFar") as Node3D
	var body := site.get_node("HospitalCollision") as StaticBody3D
	check("initial far", site.get_node_or_null("HospitalNear") == null and far.visible)
	check("layer mask", body.collision_layer == 1 and body.collision_mask == 0)
	check("proxies", body.get_child_count() >= 50, body.get_child_count())
	site.update_for_observer(at(0, 0, 35.1))
	check("far to 35", site.get_node_or_null("HospitalNear") == null)
	site.update_for_observer(at(0, 0, 34.99))
	check("near load", await load_close() and not far.visible)
	site.update_for_observer(at(0, 0, 43.9))
	check("hysteresis", site.get_node_or_null("HospitalNear") != null and not far.visible)
	var distant := Camera3D.new()
	distant.position = at(0, 1.7, 60)
	root.add_child(distant)
	var phone := Camera3D.new()
	phone.position = at(0, 2.1, 21)
	root.add_child(phone)
	distant.current = true
	site.set_camera_sources([phone])
	site.update_for_observer(at(0, 0, 44.1))
	check("secondary camera", not far.visible)
	phone.free()
	site.update_for_observer(at(0, 0, 44.1))
	await process_frame
	check("released secondary", site.get_node_or_null("HospitalNear") == null and far.visible)
	distant.position = at(0, 1, 18)
	site.update_for_observer(at(0, 0, 60))
	check("active camera", await load_close() and not far.visible)
	distant.free()
	site.update_for_observer(at(0, 0, 60))
	await process_frame
	check("only LOD changes", body == site.get_node("HospitalCollision") and far.visible)
	for _i in 4:
		var detached := Site.new()
		detached.position = ORIGIN
		root.add_child(detached)
		detached.update_for_observer(ORIGIN)
		detached.queue_free()
		await process_frame
	site.update_for_observer(ORIGIN)
	check("stream reentry", await load_close() and not far.visible)

func test_surface() -> void:
	for sample in [Vector3(-1.85, .18, -1.23), Vector3(1.85, .18, -.82), Vector3(-1.85, .18, .15),
			Vector3(1.85, .18, .15), Vector3(0, .18, 1.63), Vector3(0, .18, 4.38),
			Vector3(0, .18, 4.54), Vector3(0, .18, 4.70), Vector3(.5, .18, 5.80),
			Vector3(-.5, .135, 6.30), Vector3(0, .09, 6.80), Vector3(.5, .045, 7.30), Vector3(0, 0, 7.80)]:
		var p: Vector3 = sample
		var at_p := site.to_global(p)
		var floor_y := site.floor_height_at(at_p)
		check("surface %s" % p, absf(floor_y - at_p.y) < .0001, floor_y)
		var q := PhysicsRayQueryParameters3D.create(at_p + Vector3.UP * .5, at_p + Vector3.DOWN * .5, 1)
		var hit := site.get_world_3d().direct_space_state.intersect_ray(q)
		check("support %s" % p, not hit.is_empty() and absf(hit.position.y - at_p.y) < .001, hit)
	for p in [Vector3(0, 0, 7.81), Vector3(1.20, 0, 6.30), Vector3(-2.35, 0, 5.3), Vector3(-8.05, 0, 0), Vector3(0, 0, -4.71)]:
		check("terrain outside %s" % p, site.floor_height_at(site.to_global(p)) == -INF)
	check("hall dry", site.under_roof(at(0, 1.8, 1.7)))
	check("exam dry", site.under_roof(at(-6.2, 1.8, -2.27)))
	check("ward dry", site.under_roof(at(6.2, 1.8, -.82)))
	check("porch dry", site.under_roof(at(1, 1.8, 5.2)))
	check("ramp exposed", not site.under_roof(at(0, 1.8, 6.6)))
	check("sky exposed", not site.under_roof(at(0, 5.30, 0)))
	check("porch sky", not site.under_roof(at(0, 4.5, 6.1)))
	check("above hip", not site.under_roof(at(8.3, 3.65, 0)))
	check("outside overhang", not site.under_roof(at(8.55, 1.65, 0)))

func start_from(local: Vector3) -> void:
	stick.vec = Vector2.ZERO
	actor.global_position = site.to_global(local)
	actor.last_safe_position = actor.position
	actor.velocity = Vector3.ZERO
	for _i in 9: await physics_frame

func journey(offset: float, sprint: bool, road: bool) -> void:
	# No transform edits between the approach, both rooms and exit.
	var label := "%s x=%.2f" % ["run" if sprint else "walk", offset]
	await start_from(Vector3(-25 if road else offset, .01, 8.50))
	stick.sprint = sprint
	var route := [
		Vector2(offset, 8.50), Vector2(offset, 1.63),
		Vector2(-1.85, 1.63), Vector2(-1.85, -.55), Vector2(-6.12, -.55),
		Vector2(-1.85, -.55), Vector2(-1.85, -3.64), Vector2(-1.85, 1.63),
		Vector2(1.85, 1.63), Vector2(1.85, -.82), Vector2(6.70, -.82),
		Vector2(1.85, -.82), Vector2(1.85, 1.63),
		Vector2(offset, 1.63), Vector2(offset, 8.50)]
	if road:
		route.append(Vector2(-25, 8.50))
	var lost := 0
	var wet := 0
	var max_error := 0.0
	var max_step := 0.0
	var prior := actor.position.y
	var frames := 0
	for goal: Vector2 in route:
		var reached := false
		for _i in 800:
			var local := site.to_local(actor.position)
			var left := goal - Vector2(local.x, local.z)
			var speed := Player.RUN_SPEED if sprint else Player.WALK_SPEED
			stick.vec = left.normalized() * clampf((sqrt(28.0 * left.length()) - .23) / speed, 0, 1)
			if left.length() < .018 and actor.velocity.length() < .4:
				stick.vec = Vector2.ZERO
				reached = true
				break
			await physics_frame
			frames += 1
			if not actor.is_on_floor(): lost += 1
			if actor.in_water: wet += 1
			var p := actor.position
			max_error = maxf(max_error, absf(p.y - terrain_height(p.x, p.z)))
			max_step = maxf(max_step, absf(p.y - prior))
			prior = p.y
		check(label + " reaches %s" % goal, reached, site.to_local(actor.position))
		if not reached: break
	stick.vec = Vector2.ZERO
	for _i in 8: await physics_frame
	var finish := site.to_local(actor.position)
	check(label + " outside", finish.z > 8.43 and absf(finish.y) < .005 and not site.under_roof(actor.position))
	check(label + " continuous feet", lost == 0 and wet == 0 and actor.jump_count == 0 and max_error < .006 and max_step < .009, [lost, wet, max_error, max_step])
	walks.append({"label": label, "road": road, "exit": str(finish), "frames": frames, "lost": lost, "wet": wet, "max_step": max_step, "support_error": max_error})

func blocked(label: String, start: Vector3, direction: Vector2, target: float) -> void:
	await start_from(start)
	stick.vec = direction
	stick.sprint = true
	for _i in 78: await physics_frame
	var p := site.to_local(actor.position)
	var axis := p.x if direction.x != 0 else p.z
	check(label, absf(axis - target) < .035, p)

func run() -> void:
	site.position = ORIGIN
	site.rotation.y = YAW
	root.add_child(site)
	await test_streaming()
	var route: Array[Vector3] = [Definition.road_link, Definition.approach_turn, Definition.entrance]
	site.add_child(Forecourt.build(site, Layout.height))
	site.add_child(Approach.build(route, site, Layout.height))
	check("ramp toe aligned", at(0, 0, Site.TOE).distance_to(Definition.entrance) < .001)
	check("approach aligned", at(0, 0, 8.50).distance_to(Definition.approach_turn) < .001)
	check("valley link aligned", at(-25, 0, 8.50).distance_to(Definition.road_link) < .001)
	install_actor()
	for _i in 12: await physics_frame
	test_surface()
	for sprint in [false, true]:
		for offset in [-.62, 0.0, .62]:
			await journey(offset, sprint, offset == 0.0)
	await blocked("west bench", Vector3(2.55, .01, 6.14), Vector2.RIGHT, 2.833)
	await blocked("east bench", Vector3(-2.55, .01, 6.14), Vector2.LEFT, -2.833)
	await blocked("east bollard", Vector3(-3.89, .01, 10.70), Vector2.UP, 9.66)
	await blocked("west bollard", Vector3(3.89, .01, 10.70), Vector2.UP, 9.66)
	await blocked("front window west", Vector3(6.35, .01, 6.2), Vector2.UP, 4.99)
	await blocked("front window east", Vector3(-6.35, .01, 6.2), Vector2.UP, 4.99)
	await blocked("side pane", Vector3(-10, .01, -1.43), Vector2.RIGHT, -8.29)
	await blocked("side solid", Vector3(10, .01, 0), Vector2.LEFT, 8.29)
	await blocked("back", Vector3(0, .01, -6), Vector2.DOWN, -4.99)
	await blocked("counter", Vector3(-5, .19, 3.45), Vector2.UP, 2.757)
	await blocked("low writing desk", Vector3(-3.6, .19, 3.45), Vector2.UP, 2.74)
	await blocked("waiting", Vector3(4.7, .19, 2.1), Vector2.UP, 1.26)
	await blocked("rail west", Vector3(2.8, .01, 6.4), Vector2.LEFT, 1.486)
	await blocked("rail east", Vector3(-2.8, .01, 6.4), Vector2.RIGHT, -1.486)
	await blocked("partition", Vector3(0, .19, 2.4), Vector2.UP, .515)
	await blocked("divider", Vector3(1.75, .19, -.85), Vector2.LEFT, .36)
	await blocked("couch", Vector3(-5.7, .19, -1.2), Vector2.UP, -2.79)
	await blocked("linen", Vector3(-5.75, .19, -1.35), Vector2.DOWN, -.436)
	await blocked("exam desk", Vector3(-1.9, .19, -2.37), Vector2.LEFT, -2.37)
	for i in 3:
		await blocked("bed %d" % i, Vector3(1.45 + 2.4 * i, .19, -.75), Vector2.UP, -1.58)
	print("HOSPITAL_QA ", JSON.stringify({"shapes": site.get_node("HospitalCollision").get_child_count(), "checks": checks, "failures": failures, "journeys": walks}))
	actor.free()
	stick.free()
	ground.free()
	site.free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
