extends "res://qa/yozgand_world_physics_stress.gd"
## Native gameplay workload only; headless measures CPU, not GPU frame time.
func mount_map_solo() -> bool:
	root.size = Vector2i(2340,1080)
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

func percentile(samples: Array[int], factor: float) -> int:
	samples.sort()
	return samples[clampi(ceili(samples.size()*factor)-1,0,samples.size()-1)]

func mask(panj: Node3D) -> Dictionary:
	var result := {}
	for key: String in panj.art:
		var site: Node3D = panj.art[key]
		result[key] = {"near":is_instance_valid(site.get("_near")),"far":site.get("_far").visible}
	return result

func run() -> void:
	if not check(await mount_map_solo(),"native title -> Solo"):quit(1);return
	var panj: Node3D=world.panj
	var arrival: Vector3=panj.approach_origin
	place(arrival+Vector3.UP*.12)
	for _i in 300:
		if panj.built:break
		await physics_frame
	if not check(panj.built,"Panj mounted"):quit(1);return
	var hospital: Node3D = panj.art.hospital
	var target: Vector3=hospital.global_position
	var eye: Vector3=hospital.to_global(Vector3(0.0,0.0,19.0))
	place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.12,eye.z))
	var forward:= (target-eye).slide(Vector3.UP).normalized()
	actor.yaw=atan2(-forward.x,-forward.z)
	actor.pivot.rotation.y=actor.yaw
	await ticks(130)
	var viewport: SubViewport=game.session.viewport
	if not check(is_equal_approx(viewport.scaling_3d_scale,1.0) and viewport.size==Vector2i(2340,1080),"fixed 2340x1080 native scale"):quit(1);return
	var checksums := {}
	var measurements: Array[int]=[]
	for i in 240:
		var start := Time.get_ticks_usec()
		panj.update_focus(actor.global_position)
		measurements.append(Time.get_ticks_usec() - start)
		if i%30==0: checksums[str(i)]=mask(panj)
		await process_frame
	var result={"viewport":str(viewport.size),"scale":viewport.scaling_3d_scale,"display":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),"render_device":is_instance_valid(RenderingServer.get_rendering_device()),"focus_p50_us":percentile(measurements,.50),"focus_p95_us":percentile(measurements,.95),"sample_count":measurements.size(),"sites":checksums}
	print("PANJ_CPU_WORK ",JSON.stringify(result))
	quit(int(failures>0))
