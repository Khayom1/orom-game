extends SceneTree
## Real stock title -> selected Quality -> Solo, then fixed optional QA viewpoint.
## A software capture with matching daylight, not a phone FPS benchmark.
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func fail(msg:String)->void:printerr("STOCK_WATER_CAPTURE_FAIL ",msg);quit(2)
func run()->void:
	var target:=OS.get_environment("OROM_COMPARE_PROFILE")
	var patch:=OS.get_environment("OROM_WATER_OVERLAY")
	if not patch.is_empty() and not ProjectSettings.load_resource_pack(patch,true):fail("Could not mount optional absolute R2 import overlay");return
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
	var site=session.world.get_node("CivicDestinations/water")
	var contacts=site.find_children("*","CollisionShape3D",true,false)
	var original_hulls=contacts.filter(func(n):return str(n.name).begins_with("Hull"))
	var step_count:int=1 if site.has_node("Static/DryUtilityReturnFoothold") else 0
	if original_hulls.size()!=28 or contacts.size()!=28+step_count:fail("Wrong public site collision registry");return
	var spots=[["entry", Vector3(15.55,1.63,-3.75),Vector3(10.7,1.46,-4.32)],["apron",Vector3(4.65,1.63,-1.64),Vector3(.33,.93,-2.79)],["tank",Vector3(-.20,1.61,5.95),Vector3(-6.05,1.20,-6.32)]]
	for row in spots:
		if OS.get_environment("OROM_WATER_SPOT")!="" and OS.get_environment("OROM_WATER_SPOT")!=row[0]:continue
		var p1:Vector3=site.to_global(row[1]);var p2:Vector3=site.to_global(row[2])
		var back:=Vector2(p1.x,p1.z)+Vector2(.5,-1.6)
		session.visitor.global_position=Vector3(back.x,float(session.world.height_local(back.x,back.y))+.12,back.y)
		session.visitor.last_safe_position=session.visitor.global_position;session.world.set_visit_focus(p1)
		ref.global_position=p1;ref.fov=59.;ref.look_at(p2);ref.make_current()
		for i in 30:await physics_frame
		for i in 2:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame;RenderingServer.force_draw(false);await process_frame
		var frame:=view.get_texture().get_image()
		var outfile=path.get_basename()+"-"+row[0]+".png"
		if frame==null or frame.is_empty() or frame.save_png(outfile)!=OK:fail("No rendered picture");return
		print("STOCK_WATER ",JSON.stringify({"pose":row[0],"profile":target,"world":str(session.world.name),"camera":str(ref.global_transform),"original_hulls":original_hulls.size(),"collision_shapes":contacts.size(),"resolution":str(frame.get_size()),"scale":view.scaling_3d_scale,"visible_draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"visible_primitives":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"render_device":RenderingServer.get_video_adapter_name()}))
	g.queue_free();await frames(3);quit()
