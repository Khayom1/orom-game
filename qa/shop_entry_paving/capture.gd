extends SceneTree
## Stock title -> Quality -> Solo, then a fixed exterior or oblique shop viewpoint.
## A software capture with matching daylight, not a phone FPS benchmark.
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func fail(msg:String)->void:printerr("ULTRA_CAPTURE_FAIL ",msg);quit(2)
func run()->void:
	var target:=OS.get_environment("OROM_COMPARE_PROFILE")
	var spot:="shop-entry"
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
	var shop=session.world.get_node("CivicDestinations/shop")
	var grazing:=OS.get_environment("OROM_PROOF_POSE")=="grazing"
	if grazing:spot="shop-entry-grazing"
	var p1:Vector3=shop.to_global(Vector3(3.2,1.31,14.25) if grazing else Vector3(-.9,1.64,12.0))
	var p2:Vector3=shop.to_global(Vector3(.38,.32,6.4) if grazing else Vector3(-.30,1.94,2.6))
	var contact:=PackedStringArray()
	for shape:CollisionShape3D in shop.find_children("*","CollisionShape3D",true,false):
		var box:=shape.shape as BoxShape3D
		contact.append(str(shape.name)+"|"+str(shape.transform)+"|"+str(box.size if box else shape.shape.get_class()))
	print("SHOP_CONTACTS ",contact.size()," ",str(contact).sha256_text())
	var back:=Vector2(p1.x,p1.z)+Vector2(.5,-1.6)
	var shade=shop.get_node_or_null("VerandaProduceSunshades")
	print("SHOP_SHADE ", is_instance_valid(shade), " collision_shapes ",shop.find_children("*","CollisionShape3D",true,false).size())
	session.visitor.global_position=Vector3(back.x,float(session.world.height_local(back.x,back.y))+.12,back.y)
	session.visitor.last_safe_position=session.visitor.global_position
	session.world.set_visit_focus(p1)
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
