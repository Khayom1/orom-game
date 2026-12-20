extends SceneTree
## Real stock title -> selected Quality -> Solo, then fixed optional QA viewpoint.
## A software capture with matching daylight, not a phone FPS benchmark.
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func fail(msg:String)->void:printerr("DISTRICT_CAPTURE_FAIL ",msg);quit(2)
func run()->void:
	var target:=OS.get_environment("OROM_COMPARE_PROFILE")
	var spot:=OS.get_environment("OROM_PROOF_POSE")
	var path:=OS.get_environment("OROM_COMPARE_PNG")
	if target not in ["low","high","ultra"] or not path.is_absolute_path() or path.get_extension().to_lower()!="png":
		fail("Set OROM_COMPARE_PROFILE low|high|ultra and OROM_COMPARE_PNG absolute .png");return
	if DisplayServer.get_name()=="headless":fail("Real non-headless render display required");return
	if FileAccess.file_exists("user://district-start.cfg"):fail("Use a fresh XDG_DATA_HOME to avoid modifying a player save");return
	RenderingServer.set_render_loop_enabled(false)
	root.size=Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	var g=current_scene
	var requested:int={"low":0,"high":2,"ultra":3}[target]
	if g==null or not g.mobile_startup_profile:fail("Android preset is required (--android-safe-profile)");return
	g.find_child("SettingsButton",true,false).pressed.emit();await frames(2)
	for i in 4:
		if g.quality==requested:break
		g.find_child("QualityButton",true,false).pressed.emit();await frames(2)
	if g.quality!=requested:fail("Requested profile is not in the stock settings menu");return
	g.find_child("MenuBack",true,false).pressed.emit();await frames(2)
	g.find_child("SoloButton",true,false).pressed.emit()
	var session:CanvasLayer
	for i in 2400:
		await physics_frame
		session=g.session
		if is_instance_valid(session) and not g._loading and session.active() and session.fleet.parking_ready:break
	if not is_instance_valid(session) or g._loading or not session.world.build_ok or not session.fleet.parking_ready:
		fail("Stock Solo launch failed");return
	var view:SubViewport=session.viewport
	session._set_clean_view(true)
	var ref:=Camera3D.new();ref.fov=65.;ref.far=5200.;view.add_child(ref)
	var p1:=Vector3(-478.4,0.,107.5)
	var p2:=Vector3(-440.3,0.,166.0)
	if OS.get_environment("OROM_PROOF_POSE")=="crossing":
		p1=Vector3(-548.2,0.,225.6);p2=Vector3(-510.9,0.,286.2)
	if spot=="panj-east":
		p1=session.world.panj.to_global(Vector3(48.0,0.,-96.4));p2=session.world.panj.to_global(Vector3(139.,0.,-110.))
	if spot=="panj-school":
		p1=session.world.panj.to_global(Vector3(-15.0,0.,-35.));p2=session.world.panj.to_global(Vector3(-112.,0.,-62.))
	if spot=="panj-street":
		p1=session.world.panj.to_global(Vector3(161.,0.,-113.4));p2=session.world.panj.to_global(Vector3(67.,0.,-107.5))
	p1.y=session.world.visit_floor_at(p1.x,p1.z)+1.61
	p2.y=session.world.visit_floor_at(p2.x,p2.z)+1.43
	var a:=p1-Vector3(2.,0.,2.)
	a.y=session.world.visit_floor_at(a.x,a.z)+.12
	session.visitor.global_position=a;session.visitor.last_safe_position=a
	session.world.set_visit_focus(a)
	var town=session.world.get_node_or_null("PanjMappedQuarter")
	if spot.begins_with("panj"):
		for i in 500:
			if session.world.panj.built and (not is_instance_valid(town) or (is_instance_valid(town.cells) and not town.cells.is_processing())):break
			await process_frame
		if not session.world.panj.built or (is_instance_valid(town) and not is_instance_valid(town.cells)):
			fail("Panj layer did not mount for the requested view");return
	var west=session.world.get_node_or_null("WesternNeighborhood")
	if is_instance_valid(west):
		for i in 400:
			if not west.is_processing():break
			await process_frame
		print("WEST_DETAILS_LOADED ",west.active.size()," from ",west.pages.size()," tiles. Failure count ",west.failed.size())
	var nature:=session.world.get_node_or_null("NeighborhoodShadeAndPlanting") as Node3D
	if nature:
		for i in 500:
			if not nature.is_processing():break
			await process_frame
		if nature.is_processing():fail("Nearby tree batches did not settle");return
		print("SETTLED_NEIGHBOR_CELLS ",nature.groups.size())
	ref.global_position=p1;ref.look_at(p2);ref.make_current()
	for i in 30:await physics_frame
	for i in 1:
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		await process_frame;RenderingServer.force_draw(false);await process_frame
	var frame:=view.get_texture().get_image()
	if frame==null or frame.is_empty() or frame.save_png(path)!=OK:fail("No rendered picture was saved");return
	var guard=session.get("_frame_guard")
	var level:=int(guard.level) if is_instance_valid(guard) else -1
	print("GAMEPLAY_CAPTURE ",JSON.stringify({"pose":spot,"profile":target,"quality":g.quality,"world":str(session.world.name),"camera":str(ref.global_transform),"fov":ref.fov,"pixels":str(frame.get_size()),"scale_3d":view.scaling_3d_scale,"msaa_3d":view.msaa_3d,"guard":level,"visible_draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"visible_primitives":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"renderer":RenderingServer.get_current_rendering_method(),"render_device":RenderingServer.get_video_adapter_name()}))
	g.queue_free();await frames(3);quit()
