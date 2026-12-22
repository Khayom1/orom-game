extends "res://qa/yozgand_world_physics_stress.gd"
## Native Solo and existing clinic worker; only the game's clock and observer
## are positioned by the test. Do not spawn, reposition or route the worker.
const Day := preload("res://game/yozgand/market_day.gd")
const WORKER := &"clinic_attendant"

func mount_clinic_solo() -> bool:
	root.size = Vector2i(1280,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK: return false
	var button: Button
	for _i in 180:
		await process_frame
		game = current_scene
		if not is_instance_valid(game): continue
		button = game.find_child("SoloButton",true,false) as Button
		if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled: break
	if not is_instance_valid(button) or button.disabled: return false
	await ticks(4)
	var at := root.get_final_transform() * button.get_global_rect().get_center()
	for pressed in [true,false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 2
		touch.pressed = pressed
		touch.position = at
		Input.parse_input_event(touch)
		Input.flush_buffered_events()
		await ticks(2)
	for _i in 2200:
		if mounted(): break
		await physics_frame
	if not mounted() or not game.session.lan_role.is_empty(): return false
	world = game.session.world
	actor = game.session.visitor
	return is_instance_valid(world) and is_instance_valid(actor)

func run() -> void:
	if not check(await mount_clinic_solo(), "native title -> Solo"): quit(1); return
	var director: Node3D = world.get_node_or_null("DistrictMarketLife")
	if not check(is_instance_valid(director), "stock workday director"): quit(1); return
	for _i in 120:
		if director.anchors.has(WORKER): break
		await physics_frame
	if not check(director.anchors.has(WORKER), "real clinic gate and service markers"): quit(1); return
	var posts: PackedVector3Array = director.anchors[WORKER]
	var heading := (posts[2] - posts[1]).slide(Vector3.UP).normalized()
	var side := Vector3(-heading.z, 0., heading.x)
	var minute := 510
	while Day.at(minute)[WORKER] != &"handover" and minute < 1049: minute += 1
	if not check(Day.at(minute)[WORKER] == &"handover", "actual clinic handover period"): quit(1); return
	director.clock.elapsed = float(minute - Day.START)
	var eye := posts[1] + side * 2.0
	place(Vector3(eye.x, world.visit_floor_at(eye.x, eye.z) + .12, eye.z))
	var worker: CharacterBody3D
	for _i in 170:
		worker = director.workers.get(WORKER) as CharacterBody3D
		if is_instance_valid(worker) and worker.is_on_floor(): break
		await physics_frame
	if not check(is_instance_valid(worker) and worker.is_on_floor(), "existing clinic employee materialized on floor"): quit(1); return
	var identity := worker.get_instance_id()
	var initial := worker.global_position
	minute = 510
	while Day.at(minute)[WORKER] != &"on_duty" and minute < 1010: minute += 1
	director.clock.elapsed = float(minute - Day.START)
	var moved := false
	for _i in 210:
		await physics_frame
		if not is_instance_valid(worker): break
		if worker.global_position.distance_to(initial) > 2.15 and worker.global_position.distance_to(posts[2]) < 1.6:
			moved = true
			break
	if not check(moved, "same worker walks from clinic handover toward duty marker"): quit(1); return
	var away := (worker.global_position - posts[1]).slide(Vector3.UP).normalized()
	eye = posts[1] + away * 58.3
	place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.12,eye.z))
	var post_distance := actor.global_position.distance_to(posts[1])
	var body_distance := actor.global_position.distance_to(worker.global_position)
	if not check(post_distance > 58.0 and body_distance < 58.0, "observer across post boundary but inside worker boundary"): quit(1); return
	await ticks(24)
	var after: CharacterBody3D = director.workers.get(WORKER) as CharacterBody3D
	check(is_instance_valid(after) and after.get_instance_id() == identity, "nearby employee does not vanish or regenerate")
	eye = posts[1] + away * 90.0
	place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.12,eye.z))
	await ticks(25)
	check(not director.workers.has(WORKER), "outside the bounded radius employee releases normally")
	print("CLINIC_RETAIN ", checks-failures, "/", checks, " post_m=",post_distance," actor_m=",body_distance)
	quit(int(failures > 0))
