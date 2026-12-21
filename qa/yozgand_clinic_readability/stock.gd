extends SceneTree
## Real stock title -> selected Quality -> Solo, then fixed optional QA viewpoint.
## A software capture with matching daylight, not a phone FPS benchmark.
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func fail(msg:String)->void:printerr("STOCK_CLINIC_CAPTURE_FAIL ",msg);quit(2)
func run()->void:
	var target:=OS.get_environment("OROM_COMPARE_PROFILE")
	var patch:=OS.get_environment("OROM_CLINIC_OVERLAY")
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
	var site=session.world.get_node("CivicDestinations/clinic")
	var contacts=site.find_children("*","CollisionShape3D",true,false)
	var marks=site.get_node("Anchors").get_children()
	if contacts.size()!=76 or marks.size()!=10:fail("Clinic authored hulls or anchors changed");return
	var spots=[["arrival",Vector3(2.9,1.65,3.0),Vector3(1.53,1.82,-6.45)],["fascia",Vector3(1.42,1.65,-1.42),Vector3(.75,2.35,-6.50)],["notice",Vector3(2.20,1.75,-8.88),Vector3(4.25,1.8,-8.50)]]
	for row in spots:
		var selected:=OS.get_environment("OROM_CLINIC_SPOT").split(",",false)
		if not selected.is_empty() and not row[0] in selected:continue
		var p1:Vector3=site.to_global(row[1]);var p2:Vector3=site.to_global(row[2])
		var back:=Vector2(p1.x,p1.z)+Vector2(.5,-1.6)
		session.visitor.global_position=Vector3(back.x,float(session.world.height_local(back.x,back.y))+.12,back.y)
		session.visitor.last_safe_position=session.visitor.global_position;session.world.set_visit_focus(p1)
		ref.global_position=p1;ref.fov=59.;ref.look_at(p2);ref.make_current()
		for i in 12:await physics_frame
		for i in 2:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame;RenderingServer.force_draw(false);await process_frame
		var frame:=view.get_texture().get_image()
		var outfile=path.get_basename()+"-"+row[0]+".png"
		if frame==null or frame.is_empty() or frame.save_png(outfile)!=OK:fail("No rendered picture");return
		print("STOCK_CLINIC ",JSON.stringify({"pose":row[0],"profile":target,"world":str(session.world.name),"camera":str(ref.global_transform),"anchors":marks.size(),"collision_shapes":contacts.size(),"resolution":str(frame.get_size()),"scale":view.scaling_3d_scale,"visible_draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"visible_primitives":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"render_device":RenderingServer.get_video_adapter_name()}))
	g.queue_free();await frames(3);quit()
