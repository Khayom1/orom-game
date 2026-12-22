extends "res://qa/yozgand_world_physics_stress.gd"
## Native classroom; only observer and clock are changed. No teachers are spawned by QA.
const Day := preload("res://game/yozgand/market_day.gd")
const TEACHERS := ["p012_n01","p027_n01"]
func mount_map_solo() -> bool:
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

func at_minute(director: Node3D, market: Node3D, minute: int, activity: String, ids: Dictionary, paths: Dictionary) -> bool:
	market.clock.elapsed = float(minute - Day.START)
	for _i in 180:
		await physics_frame
		var ready := true
		for id: String in TEACHERS:
			var t: CharacterBody3D = director.walkers.get(id) as CharacterBody3D
			if not is_instance_valid(t) or not t.is_on_floor() or t.activity != activity:
				ready = false
				continue
			if ids.has(id) and t.get_instance_id() != int(ids[id]):
				ready = false
				continue
			if activity == "teach":
				var path: PackedVector3Array = paths[id]
				if t.global_position.distance_to(path[0])>1.20:
					ready=false
		if ready:return true
	return false

func run() -> void:
	if not check(await mount_map_solo(),"native title -> Solo"): quit(1); return
	var market: Node3D = world.get_node_or_null("DistrictMarketLife")
	if not check(is_instance_valid(market),"native market clock owner"): quit(1); return
	var director: Node3D = market.get_node_or_null("DistrictResidents")
	if not check(is_instance_valid(director),"native population director"): quit(1); return
	var campus: Node3D=director.village_school
	for _i in 160:
		if campus.bound: break
		await physics_frame
	if not check(campus.bound,"actual village school with original classroom anchors"): quit(1); return
	var eye: Vector3=campus.school.to_global(Vector3(-20.64,.095,-1.15))
	place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.12,eye.z))
	var paths := {}
	for id: String in TEACHERS:
		paths[id]=campus.teacher_path(director,int(director.rows[id].rank))
		if not check(not paths[id].is_empty(),"real teacher path at "+id): quit(1); return
	check(paths[TEACHERS[0]][0].distance_to(paths[TEACHERS[1]][0])>9.,"two distinct classrooms")
	var ids:={}
	if not check(await at_minute(director,market,510,"teach",ids,paths),"two teachers grounded at their original classroom fronts"): quit(1); return
	for id: String in TEACHERS:ids[id]=director.walkers[id].get_instance_id()
	if not check(await at_minute(director,market,522,"school_break",ids,paths),"the same teachers switch to break together"): quit(1); return
	await ticks(120)
	var nearby := true;var worst := 0.
	for id: String in TEACHERS:
		var t: CharacterBody3D = director.walkers.get(id) as CharacterBody3D
		if not is_instance_valid(t):
			nearby = false;continue
		var distance: float=(t.global_position-paths[id][0]).slide(Vector3.UP).length()
		worst=maxf(worst,distance)
		nearby=nearby and distance<2.0
	check(nearby,"short study break remains near each teacher's classroom")
	check(await at_minute(director,market,532,"teach",ids,paths),"same two teachers return to their own classroom fronts")
	print("VILLAGE_BREAK_RETURN ",checks-failures,"/",checks," max_break_distance_m=",worst," ids=",ids)
	quit(int(failures>0))
