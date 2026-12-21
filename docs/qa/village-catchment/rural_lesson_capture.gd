extends SceneTree
# Stock Solo first-person camera, observer/clock only. One bounded capture.
func _initialize()->void:run.call_deferred()
func tick(n:int)->void:
	for i in n:await process_frame
func run()->void:
	RenderingServer.set_render_loop_enabled(false);root.size=Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await tick(5)
	var game=current_scene
	if not game or not game.mobile_startup_profile:quit(2);return
	game.find_child("SettingsButton",true,false).pressed.emit();await tick(2)
	for i in 4:
		if game.quality==2:break
		game.find_child("QualityButton",true,false).pressed.emit();await tick(2)
	game.find_child("MenuBack",true,false).pressed.emit();await tick(2)
	game.find_child("SoloButton",true,false).pressed.emit();print("RURAL_FRAME title")
	var s:CanvasLayer
	for i in 1300:
		await physics_frame;s=game.session
		if is_instance_valid(s) and not game._loading and s.active():break
	if not is_instance_valid(s) or not s.world.build_ok:quit(3);return
	var market:Node3D=s.world.get_node("DistrictMarketLife");var d:Node3D=market.get_node("DistrictResidents")
	for i in 180:
		await physics_frame
		if d.village_school.bound:break
	if not d.village_school.bound:quit(4);return
	s._set_clean_view(true);var b:CharacterBody3D=s.visitor
	if not b.first_person:b.toggle_camera()
	var school:Node3D=d.village_school.school;var pos:Vector3=school.to_global(Vector3(-17.43,.13,-6.80))
	var target:Vector3=school.to_global(Vector3(-21.00,1.05,-3.38));var v:=target-(pos+Vector3.UP*1.52)
	b.reset_motion();b.global_position=pos;b.last_safe_position=pos;s.world.set_visit_focus(pos)
	b.yaw=atan2(-v.x,-v.z);b.pitch=atan2(v.y,Vector2(v.x,v.z).length());print("RURAL_FRAME real school ",school.global_position)
	for i in 420:
		market.clock.elapsed=540.-476.;await physics_frame
		if i%100==0:print("RURAL_FRAME seating ",i," : ",d.village_school.room.seated_count)
		if i>=36 and d.village_school.room.seated_count==21:break
	if d.village_school.room.seated_count!=21:quit(5);return
	var view:SubViewport=s.viewport
	for i in 2:
		view.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
	var img:=view.get_texture().get_image()
	var err:=img.save_png(OS.get_environment("OROM_CAPTURE").path_join("rural-lesson.png"))
	print("RURAL_FRAME_21 ",err," ",img.get_size()," viewer=",b.global_position," eye=",view.get_camera_3d().global_transform," seats=",d.village_school.room.seated_count," close=",d.village_school.room.near_seats.size()," quality=",game.quality," draws=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," prims=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	game.queue_free();await tick(2);quit(0 if err==OK else 6)
