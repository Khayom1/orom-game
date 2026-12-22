extends SceneTree
const Life = preload("res://game/living_world.gd")
const Dialogue = preload("res://game/dialogue.gd")
const NPC = preload("res://game/npc.gd")
const Bird = preload("res://game/bird.gd")
var results: Array[Dictionary] = []

class GazeProbe extends Node3D:
	var following := false
	var seated := false
	func update_motion(_delta: float, _velocity: Vector3, sitting: bool, _water: bool, _floor: bool, _yaw: float, _first_person: bool, _exertion: float) -> void:
		seated = sitting
	func set_gaze_target(_at: Vector3) -> void:
		following = true
	func clear_gaze_target() -> void:
		following = false

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> void:
	results.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))

func frames(count: int) -> void:
	for index in range(count):
		await physics_frame

func box(parent: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body

func _run() -> void:
	Engine.max_fps = 60
	var dialogue := Dialogue.new()
	check("Tajik dialogue source loaded", dialogue.actor_name("farzona") == "Фарзона" and dialogue.data.get("language") == "tg")
	var ids: Array[String] = []
	for index in range(4):
		var line: Dictionary = dialogue.choose("daler", "quiet", {"hour": 9.0})
		ids.append(str(line.id))
	var distinct := {}
	for id in ids:
		distinct[id] = true
	check("anti repetition uses authored alternatives", distinct.size() == 4, ids)
	var evening_seen := false
	var complete := true
	for index in range(24):
		var line: Dictionary = dialogue.choose("farzona", "greeting", {"hour": 8.0})
		evening_seen = evening_seen or line.id == "greet_evening"
		complete = complete and line.voice_available and line.voice_seconds>0.7 and ResourceLoader.exists(line.voice_path)
	check("time context excludes evening greetings in morning", not evening_seen)
	check("authored greetings resolve to real imported speech",complete)
	var missing := Dialogue.new()
	missing.data.voice_directory="res://assets/audio/voices/absent/"
	var fallback := missing.choose("farzona","greeting")
	check("missing clips still use honest subtitle fallback",not fallback.voice_available and fallback.voice_path=="" and not fallback.text.is_empty())
	var restored := Dialogue.new()
	restored.restore(dialogue.snapshot())
	check("local conversation memory round trip stays bounded", restored.encounters("farzona") == 24 and restored.snapshot().farzona.recent.size() == 8)
	var actor_a := NPC.new()
	var actor_b := NPC.new()
	actor_b.courage = 0.30
	actor_b.fatigue = 0.72
	actor_b.wander_need = 0.23
	actor_b.social_need = 0.19
	actor_b.sociability = 0.26
	var context := {"clock": 30.0, "hour": 10.0, "rain": 0.0, "wind": 0.2, "peer_available": true}
	check("personalities and needs choose different activities", actor_a.preferred_state(context) == "walk" and actor_b.preferred_state(context) == "rest", [actor_a.preferred_state(context), actor_b.preferred_state(context)])
	# Outside the tree: direct perception memory has no dependency on rendering or assets.
	actor_a.alarm = 0.60
	actor_b.alarm = 0.60
	check("same threat permits alert versus flight", actor_a.preferred_state(context) == "alert" and actor_b.preferred_state(context) == "flee", [actor_a.preferred_state(context), actor_b.preferred_state(context)])
	actor_a.alarm = 0.0
	context.rain = 0.95
	check("weather changes the preferred goal", actor_a.preferred_state(context) == "shelter")
	actor_a.free()
	actor_b.free()
	var test_bird := Bird.new()
	test_bird.hunger = 0.2
	test_bird.thirst = 0.8
	check("bird thirst selects drinking", test_bird.choose_activity(10.0, 0.2, 1) == "drink")
	check("bird night wind and winter reduce activity", test_bird.choose_activity(23.0, 0.2, 1) == "perch" and test_bird.choose_activity(10.0, 0.9, 1) == "perch" and test_bird.choose_activity(10.0, 0.2, 3) == "perch")
	test_bird.free()
	var world := Node3D.new()
	root.add_child(world)
	box(world, Vector3(0.0, -0.5, 12.0), Vector3(60.0, 1.0, 60.0))
	var wall := box(world, Vector3(-2.0, 1.0, 7.0), Vector3(0.5, 2.0, 6.0))
	var observer := Node3D.new()
	observer.position = Vector3(0.0, 0.0, 7.0)
	world.add_child(observer)
	var life := Life.new()
	life.save_enabled = false
	life.time_scale = 0.0
	life.automatic_weather = false
	world.add_child(life)
	life.setup(observer, func(_x: float, _z: float) -> float: return 0.0, false)
	await frames(5)
	check("offline simulation spawns bounded populations", life.humans.size() == 6 and life.birds.size() == 7)
	check("navigation built from real collision queries", life.nav_ready)
	var route: Array[Vector3] = life.route_for(Vector3(-4.0, 0.0, 7.0), Vector3(2.0, 0.0, 7.0))
	var detour := false
	for point in route:
		if absf(point.z - 7.0) > 2.8:
			detour = true
	check("navigation routes around a physical wall", route.size() > 5 and detour, route.size())
	var near_goal := Vector3(15.46, 0.0, 15.0)
	var short_route: Array[Vector3] = life.route_for(Vector3(14.54, 0.0, 15.0), near_goal)
	check("same grid cell retains exact reachable destination", short_route.size() == 1 and short_route[0].is_equal_approx(near_goal), short_route)
	# Add the obstacle after the coarse grid is built: a short route must still
	# sweep its actual capsule rather than trusting an unchanged cell occupancy.
	var narrow_wall := box(world, Vector3(15.0, 1.0, 15.0), Vector3(0.1, 2.0, 1.5))
	await frames(3)
	check("same cell approach cannot cross a solid obstacle", life.route_for(Vector3(14.54, 0.0, 15.0), near_goal).is_empty())
	narrow_wall.queue_free()
	var npc: CharacterBody3D = life.humans[0]
	npc.set_physics_process(false)
	var gaze := GazeProbe.new()
	npc.add_child(gaze)
	npc.avatar = gaze
	npc.position = Vector3(-4.0, 0.05, 7.0)
	npc.facing = -PI * 0.5
	npc.call("_perceive", observer)
	check("visual perception respects occlusion", not npc.sees_player)
	gaze.set_gaze_target(observer.position)
	npc.call("_physics_process", 1.0 / 60.0)
	check("occlusion releases stale gaze target", not gaze.following)
	wall.queue_free()
	await frames(3)
	npc.call("_perceive", observer)
	check("visual perception acquires unobstructed player", npc.sees_player)
	npc.call("_physics_process", 1.0 / 60.0)
	check("near visible player receives gaze again", gaze.following)
	observer.position = Vector3(-4.0, 0.0, 5.0)
	var pickup: Dictionary = life.interact(npc, &"pickup", observer)
	check("humans cannot be picked up or thrown", not bool(pickup.get("ok", true)) and pickup.get("reason") == "incompatible_action")
	var talk: Dictionary = life.interact(npc, &"talk", observer)
	check("intentional reachable interaction selects Tajik dialogue", bool(talk.get("ok", false)) and not str(talk.get("text", "")).is_empty())
	var spam: Dictionary = life.interact(npc, &"talk", observer)
	check("interaction respects listening cooldown", spam.get("reason") == "listening")
	check("dialogue context hides while reachable NPC is listening", life.can_interact(npc, observer) and not life.action_available(npc, observer))
	var first: Node3D = life.birds[0]
	var second: Node3D = life.birds[3]
	first.position = Vector3(10.0, 0.02, 8.0)
	second.position = Vector3(14.0, 0.02, 8.0)
	first.courage = 0.16
	second.courage = 0.73
	first.state = "forage"
	second.state = "forage"
	first.call("hear_event", Vector3(12.0, 0.0, 8.0), 0.53, life.clock_seconds, true)
	second.call("hear_event", Vector3(12.0, 0.0, 8.0), 0.53, life.clock_seconds, true)
	await frames(42)
	check("individual birds react differently to one event", first.state == "fly" and second.state == "alert", [first.state, second.state])
	var high_y: float = first.position.y
	check("startled bird physically leaves the ground", high_y > 0.2, high_y)
	var fear_before: float = first.fear
	await frames(80)
	check("fear decays after the disturbance", first.fear < fear_before, [fear_before, first.fear])
	check("world continues when player is idle", life.clock_seconds > 1.9 and first.flight_elapsed > 1.0, life.clock_seconds)
	check("dialogue context returns after listening cooldown", life.action_available(npc, observer))
	var relation_before: float = npc.relationship
	life.notify_event(npc.global_position, 0.9, &"threat")
	check("direct actor impact becomes remembered threat", npc.last_heard_kind == "impact" and npc.alarm > 0.65 and npc.relationship < relation_before, {"heard": npc.last_heard_kind, "alarm": npc.alarm, "relationship": npc.relationship})
	# Approach a real supported seat from inside the old 0.7m early-stop range.
	# A physics-driven arrival must reach its foot marker before animation sits.
	var seat_point := Vector3(9.0, 0.02, 18.0)
	life.seats.clear()
	life.register_seat(seat_point)
	box(world, seat_point + Vector3(0.0, 0.25, 0.72), Vector3(0.9, 0.5, 0.5))
	observer.position = Vector3(-20.0, 0.0, 18.0)
	life.humans[1].set_physics_process(false)
	npc.position = seat_point + Vector3(0.0, 0.03, -0.6)
	npc.velocity = Vector3.ZERO
	npc.state = "walk"
	npc.state_age = 100.0
	npc.alarm = 0.0
	npc.conversation_until = 0.0
	npc.fatigue = 1.0
	npc.wander_need = 0.0
	npc.social_need = 0.0
	npc.interest = 0.0
	npc.call("_decide")
	npc.set_physics_process(true)
	var previous_seat_position := npc.global_position
	var largest_step := 0.0
	for index in range(120):
		await physics_frame
		largest_step = maxf(largest_step, npc.global_position.distance_to(previous_seat_position))
		previous_seat_position = npc.global_position
	var seat_error := Vector2(npc.position.x - seat_point.x, npc.position.z - seat_point.z).length()
	check("NPC reaches supported seat marker before sitting", seat_error < 0.01 and gaze.seated and largest_step < 0.06 and absf(npc.facing) < 0.001, {"horizontal_error": seat_error, "largest_physics_step": largest_step, "seated": gaze.seated})
	npc.set_physics_process(false)
	# This thin obstacle leaves the near position clear but blocks the exact
	# destination capsule. The final alignment must never teleport through it.
	box(world, seat_point + Vector3(0.30, 1.0, 0.0), Vector3(0.05, 2.0, 1.5))
	npc.position = seat_point + Vector3(-0.04, 0.03, 0.0)
	npc.velocity = Vector3.ZERO
	npc.state = "rest"
	npc.state_age = 0.0
	npc.route.clear()
	npc.route.append(seat_point)
	npc.set_physics_process(true)
	await frames(35)
	check("seat alignment cannot cross solid geometry", not gaze.seated and npc.position.x < seat_point.x - 0.015, {"offset": npc.position.x - seat_point.x, "seated": gaze.seated})
	var all_passed := true
	for result in results:
		all_passed = all_passed and bool(result.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var report := FileAccess.open("res://build/living-world.json", FileAccess.WRITE)
	report.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "test_scope": "Actual engine decisions, Input-independent physics perception, navigation and dialogue; no device performance claim", "passed": all_passed, "checks": results}, "\t"))
	if all_passed:
		print("OROM_LIVING_WORLD_OK: personalities, weather, perception, navigation, wildlife, Tajik dialogue")
	world.queue_free()
	await process_frame
	quit(0 if all_passed else 1)
