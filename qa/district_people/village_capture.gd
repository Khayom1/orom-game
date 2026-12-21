extends "res://qa/district_people/capture.gd"
## The two screenshots come only from the default Solo SubViewport. The QA
## places the observer and seeks the game clock; no set, actors or lights are
## created. This is software-rendered evidence, not smartphone performance.
func photo(directory:String,key:String)->void:
	for i in 4:
		view.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
	var im:=view.get_texture().get_image()
	var err:=im.save_png(directory.path_join(key+".png"))
	print("VILLAGE_CAPTURE ",key," png=",err," size=",im.get_size()," clock=",d.stamp," rendered_seats=",d.village_school.room.seated_count," unique_rural_walkers=",d.village_motion.trips.size()," draws=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
func run()->void:
	var out:=OS.get_environment("OROM_CAPTURE")
	if not DirAccess.dir_exists_absolute(out):quit(2);return
	root.size=Vector2i(1280,720);RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(6)
	game=current_scene;game.find_child("SoloButton",true,false).pressed.emit()
	for i in 1600:
		await physics_frame
		if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready:break
	if not game.session:quit(3);return
	s=game.session;view=s.viewport;s._set_clean_view(true)
	if not s.visitor.first_person:s.visitor.toggle_camera()
	market=s.world.get_node("DistrictMarketLife");d=market.get_node("DistrictResidents")
	for i in 600:
		await physics_frame
		if d.village_school.bound:break
	if not d.village_school.bound:quit(4);return
	var sc:Node3D=d.village_school.school
	station(sc.to_global(Vector3(-4.90,.08,3.85)),sc.to_global(Vector3(-12.40,1.03,-.45)))
	market.clock.elapsed=414.-476.;await frames(25)
	var captured:=false
	for i in 1800:
		market.clock.elapsed=414.+float(i)/60.-476.
		await physics_frame
		if i%12!=0:continue
		var group:=0
		for id:String in d.village_motion.trips:
			if not d.walkers.has(id):continue
			var a:CharacterBody3D=d.walkers[id];var pt:Vector3=sc.to_local(a.global_position)
			if pt.x< -5.3 and pt.x> -12.3 and absf(pt.z)<1.1 and a.current_clip=="walk":group+=1
		if group>=2:await photo(out,"yozgand-school-arrival");captured=true;break
	station(sc.to_global(Vector3(-17.43,.13,-6.80)),sc.to_global(Vector3(-21.00,1.05,-3.38)))
	for i in 600:
		market.clock.elapsed=540.-476.
		await physics_frame
		if d.village_school.room.seated_count==21 and i>=120:break
	var seated:bool=d.village_school.room.seated_count==21
	if seated:await photo(out,"yozgand-school-lesson")
	game.queue_free();await process_frame;quit(0 if captured and seated else 5)
