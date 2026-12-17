extends SceneTree
## Runs on a level terrain fixture, with OROM's unmodified stock player and camera.
const Site = preload("res://assets/reception/reception_site.gd")
const Player = preload("res://game/player.gd")
const ORIGIN := Vector3(309, 92, 1530)
const YAW := -PI * .5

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
		if site.get_node_or_null("ReceptionNear") != null: return true
		await process_frame
	return false

func test_streaming() -> void:
	var far := site.get_node("ReceptionFar") as Node3D
	var body := site.get_node("ReceptionCollision") as StaticBody3D
	check("initial far", site.get_node_or_null("ReceptionNear") == null and far.visible)
	check("layer mask", body.collision_layer == 1 and body.collision_mask == 0)
	check("proxies", body.get_child_count() == 33, body.get_child_count())
	site.update_for_observer(at(0, 0, 34.1))
	check("far to 34", site.get_node_or_null("ReceptionNear") == null)
	site.update_for_observer(at(0, 0, 33.99))
	check("near load", await load_close() and not far.visible)
	site.update_for_observer(at(0, 0, 41.9))
	check("hysteresis", site.get_node_or_null("ReceptionNear") != null and not far.visible)
	var distant := Camera3D.new()
	distant.position = at(0, 1.7, 60)
	root.add_child(distant)
	var phone := Camera3D.new()
	phone.position = at(0, 2.1, 21)
	root.add_child(phone)
	distant.current = true
	site.set_camera_sources([phone])
	site.update_for_observer(at(0, 0, 42.1))
	check("secondary camera", not far.visible)
	phone.free()
	site.update_for_observer(at(0, 0, 42.1))
	await process_frame
	check("released secondary", site.get_node_or_null("ReceptionNear") == null and far.visible)
	distant.position = at(0, 1, 18)
	site.update_for_observer(at(0, 0, 60))
	check("active camera", await load_close() and not far.visible)
	distant.free()
	site.update_for_observer(at(0, 0, 60))
	await process_frame
	check("only LOD changes", body == site.get_node("ReceptionCollision") and far.visible)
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
	for sample in [Vector3(0, .24, 0), Vector3(0, .24, 2.99), Vector3(0, .24, 4.4),
			Vector3(0, .24, 4.68), Vector3(-.50, .18, 5.49), Vector3(0, .12, 6.30),
			Vector3(.51, .06, 7.11), Vector3(0, 0, 7.92)]:
		var p: Vector3 = sample
		var at_p := site.to_global(p)
		var floor_y := site.floor_height_at(at_p)
		check("surface %s" % p, absf(floor_y - at_p.y) < .0001, floor_y)
		var q := PhysicsRayQueryParameters3D.create(at_p + Vector3.UP * .5, at_p + Vector3.DOWN * .5, 1)
		var hit := site.get_world_3d().direct_space_state.intersect_ray(q)
		check("actual support %s" % p, not hit.is_empty() and absf(hit.position.y - at_p.y) < .001, hit)
	for p in [Vector3(0, 0, 8.02), Vector3(1.05, 0, 5.20), Vector3(-4.55, 0, 0), Vector3(0, 0, -3.45)]:
		check("terrain outside %s" % p, site.floor_height_at(site.to_global(p)) == -INF)
	check("hall dry", site.under_roof(at(0, 1.8, 0)))
	check("porch dry", site.under_roof(at(1, 1.8, 4.55)))
	check("ramp exposed", not site.under_roof(at(0, 1.8, 5.12)))
	check("sky exposed", not site.under_roof(at(0, 4.10, 0)))
	check("porch sky", not site.under_roof(at(0, 3, 4.35)))
	check("above eave", not site.under_roof(at(4.33, 3.50, 0)))
	check("outside overhang", not site.under_roof(at(4.75, 1.65, 0)))

func start_from(local: Vector3) -> void:
	stick.vec = Vector2.ZERO
	actor.global_position = site.to_global(local)
	actor.last_safe_position = actor.position
	actor.velocity = Vector3.ZERO
	for _i in 9: await physics_frame

func journey(offset: float, sprint: bool) -> void:
	await start_from(Vector3(offset, .01, 12))
	stick.sprint = sprint
	var label := "%s x=%.2f" % ["run" if sprint else "walk", offset]
	var lost := 0
	var wet := 0
	var max_error := 0.0
	var max_step := 0.0
	var prior := actor.position.y
	var frames := 0
	var inside := Vector3.INF
	var finish := Vector3.INF
	for to_exit in [false, true]:
		stick.vec = Vector2.DOWN if to_exit else Vector2.UP
		for _i in 420:
			await physics_frame
			frames += 1
			if not actor.is_on_floor(): lost += 1
			if actor.in_water: wet += 1
			var p := actor.position
			max_error = maxf(max_error, absf(p.y - terrain_height(p.x, p.z)))
			max_step = maxf(max_step, absf(p.y - prior))
			prior = p.y
			var loc := site.to_local(p)
			if (not to_exit and loc.z < .7) or (to_exit and loc.z > 11.1): break
		stick.vec = Vector2.ZERO
		for _i in 24: await physics_frame
		if to_exit:
			finish = site.to_local(actor.position)
			check(label + " street", finish.z > 11 and absf(finish.y) < .005 and not site.under_roof(actor.position))
		else:
			inside = site.to_local(actor.position)
			check(label + " inside", inside.z < .76 and inside.z > -.25 and absf(inside.y - .24) < .005 and site.under_roof(actor.position), inside)
	check(label + " continuous feet", lost == 0 and wet == 0 and actor.jump_count == 0 and max_error < .006 and max_step < .009, [lost, wet, max_error, max_step])
	walks.append({"label": label, "inside": str(inside), "exit": str(finish), "frames": frames, "lost": lost, "wet": wet, "max_step": max_step, "support_error": max_error})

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
	install_actor()
	for _i in 12: await physics_frame
	test_surface()
	for sprint in [false, true]:
		for offset in [-.5, 0.0, .5]:
			await journey(offset, sprint)
	await blocked("front window west", Vector3(-2.52, .01, 6.5), Vector2.UP, 3.39)
	await blocked("front window east", Vector3(2.52, .01, 6.5), Vector2.UP, 4.175)
	await blocked("front window east inside", Vector3(2.52, .25, 1.45), Vector2.DOWN, 2.34)
	await blocked("side pane north", Vector3(-6, .01, -1.43), Vector2.RIGHT, -4.61)
	await blocked("side pane south", Vector3(-6, .01, 1.43), Vector2.RIGHT, -4.61)
	await blocked("side solid", Vector3(6, .01, 0), Vector2.LEFT, 4.61)
	await blocked("back", Vector3(0, .01, -6), Vector2.DOWN, -3.39)
	await blocked("counter", Vector3(0, .25, 1.5), Vector2.UP, -.2225)
	await blocked("lower writing top", Vector3(1.38, .25, 1.5), Vector2.UP, -.247)
	await blocked("waiting seats", Vector3(1.34, .25, .56), Vector2.RIGHT, 3.125)
	await blocked("rail east", Vector3(2.8, .01, 6.2), Vector2.LEFT, 1.276)
	await blocked("rail west", Vector3(-2.8, .01, 6.2), Vector2.RIGHT, -1.276)
	print("RECEPTION_QA ", JSON.stringify({"checks": checks, "failures": failures, "journeys": walks}))
	actor.free()
	stick.free()
	ground.free()
	site.free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
