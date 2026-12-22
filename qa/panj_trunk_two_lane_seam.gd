extends "res://qa/yozgand_world_physics_stress.gd"
## Actual authored corridor plates and settlement collision; no synthetic NPCs or cars.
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

func run() -> void:
	if not check(await mount_map_solo(),"native title -> Solo"): quit(1); return
	var panj: Node3D = world.panj
	var corridor: Node3D = world.corridor
	if not check(is_instance_valid(panj) and is_instance_valid(corridor),"native trunk and its Panj arrival"): quit(1); return
	var end: float = corridor.length_m
	var end_point: Vector3 = corridor.point_at(end)
	place(end_point + Vector3.UP * .13)
	for _i in 260:
		if panj.built: break
		await physics_frame
	if not check(panj.built and panj.art.size() == 6,"Panj geometry and six civic sites physically present"): quit(1); return
	await ticks(20)
	var space := world.get_world_3d().direct_space_state
	var sedan := BoxShape3D.new()
	sedan.size = Vector3(1.87,1.36,4.32)
	var box := PhysicsShapeQueryParameters3D.new()
	box.shape = sedan
	box.collision_mask = 1 | 16
	var unsupported := 0
	var blocked := 0
	var positions := 0
	var max_step := 0.0
	for lane: float in [-1.75,1.75]:
		var last := INF
		for i in 93:
			var delta := -43.0 + i * .5
			var a: Vector3 = corridor.point_at(end + delta - 1.0)
			var b: Vector3 = corridor.point_at(end + delta + 1.0)
			if delta > -1.0:
				a = corridor.point_at(end - 2.0)
				b = end_point
			var heading := (b - a).slide(Vector3.UP).normalized()
			var side := heading.cross(Vector3.UP).normalized()
			var center: Vector3 = corridor.point_at(end + delta) if delta <= 0.0 else end_point + heading * delta
			var at := center + lane * side
			var probe_y := -INF
			for width: float in [-.74,0.,.74]:
				var foot := at + width * side
				var ray := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * .9,foot - Vector3.UP * .7,1)
				var hit := space.intersect_ray(ray)
				if hit.is_empty() or hit.normal.y < .78:
					unsupported += 1
					if unsupported <= 10: print("PANJ_SUPPORT_GAP lane=",lane," offset=",width," delta=",delta," hit=",hit)
				elif width == 0.:
					probe_y = hit.position.y
			if is_finite(probe_y):
				if is_finite(last): max_step = maxf(max_step,absf(probe_y-last))
				last = probe_y
				at.y = probe_y
			box.transform = Transform3D(Basis.looking_at(heading,Vector3.UP), at + Vector3.UP * .97)
			var hits := space.intersect_shape(box,4)
			if not hits.is_empty():
				blocked += 1
				if blocked <= 10: print("PANJ_LANE_BLOCK lane=",lane," delta=",delta," hits=",hits)
			positions += 1
	check(unsupported == 0 and max_step < .13,"continuous road support under both lanes and wheel tracks")
	check(blocked == 0,"both lanes clear for a sedan with clearance")
	print("PANJ_LANE_SEAM stations=",positions," ground_checks=",positions*3," missing=",unsupported," blockers=",blocked," max_step_m=",max_step)
	quit(int(failures>0))
