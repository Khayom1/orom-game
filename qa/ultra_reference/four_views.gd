extends SceneTree
## Real stock title -> selected Quality -> Solo, then fixed optional QA viewpoint.
## A software capture with matching daylight, not a phone FPS benchmark.
const POSES={
	"gates":[Vector2(-151.7,-16.7),Vector2(-144.,-12.4),1.63,.92],
	"lane":[Vector2(-147,-16.8),Vector2(-114.9,-19.65),1.67,-2.90],
	"cross-street":[Vector2(-242.4,-46.),Vector2(-235.8,-51.8),1.60,1.02],
	"valley":[Vector2(10.,-9.),Vector2(265.,-102.),2.4,.9]
}
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func fail(msg:String)->void:printerr("ULTRA_CAPTURE_FAIL ",msg);quit(2)
func run()->void:
	var target:=OS.get_environment("OROM_COMPARE_PROFILE")
	var spot:="gates"
	var out:=OS.get_environment("OROM_CAPTURE_DIR")
	var path:=out.path_join("gates.png")
	if target not in ["high","ultra"] or not DirAccess.dir_exists_absolute(out) or not out.is_absolute_path():
		fail("Set OROM_COMPARE_PROFILE=high|ultra and OROM_CAPTURE_DIR to a fresh absolute directory");return
	if DisplayServer.get_name()=="headless":fail("Real non-headless render display required");return
	if FileAccess.file_exists("user://district-start.cfg"):fail("Use a fresh XDG_DATA_HOME to avoid modifying a player save");return
	RenderingServer.set_render_loop_enabled(false)
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	var g=current_scene
	var requested:=2 if target=="high" else 3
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
	for frame_pose:String in ["gates","lane","valley","school"]:
		spot=frame_pose;path=out.path_join(spot+".png")
		var p1:Vector3
		var p2:Vector3
		var q:Vector2
		var t:Vector2
		if spot!="school":
			var pose:Array=POSES[spot]
			q=pose[0];t=pose[1]
			p1=Vector3(q.x,float(session.world.height_local(q.x,q.y))+pose[2],q.y)
			p2=Vector3(t.x,float(session.world.height_local(t.x,t.y))+pose[3],t.y)
		else:
			var pad:Node3D=session.world.panj
			var centre:=pad.to_global(Vector3(-15.,.15,-42.))
			session.visitor.global_position=centre;session.visitor.last_safe_position=centre
			session.world.set_visit_focus(centre)
			for _j in 350:
				await physics_frame
				if pad.built:break
			if not pad.built or pad.art.size()!=6:fail("Panj six civic sites not available");return
			var school:Node3D=pad.art.school
			p1=school.to_global(Vector3(1.1,1.65,16.4))
			p2=school.to_global(Vector3(0.,1.,1.8))
			q=Vector2(p1.x,p1.z);t=Vector2(p2.x,p2.z)
		var back:=q+(q-t).normalized()*3.1
		session.visitor.global_position=Vector3(back.x,float(session.world.height_local(back.x,back.y))+.12,back.y)
		session.visitor.last_safe_position=session.visitor.global_position
		session.visitor.velocity=Vector3.ZERO
		session.world.set_visit_focus(p1)
		ref.global_position=p1;ref.look_at(p2);ref.make_current()
		for i in 30:await physics_frame
		for i in 3:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame;RenderingServer.force_draw(false);await process_frame
		if view.get_camera_3d()!=ref:fail("Another camera became current at "+spot);return
		var coverage:=-1
		if spot=="school":
			var school_node:Node3D=session.world.panj.art.school
			var queries:=school_node.get_world_3d().direct_space_state
			coverage=0
			for j in 21:
				for lateral:float in [-.78,0.,.78]:
					var at:=school_node.to_global(Vector3(lateral,0.,lerpf(6.32,16.95,j/20.)))
					var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.48,at-Vector3.UP*.3,1,[session.visitor.get_rid()])
					var h:=queries.intersect_ray(ray)
					if not h.is_empty() and absf(h.position.y-at.y)<.05:coverage+=1
			if coverage!=63:fail("School approach floor support "+str(coverage)+"/63");return
		var frame:=view.get_texture().get_image()
		if frame==null or frame.is_empty() or frame.save_png(path)!=OK:fail("No rendered picture was saved");return
		var guard=session.get("_frame_guard")
		var level:=int(guard.level) if is_instance_valid(guard) else -1
		print("GAMEPLAY_CAPTURE ",JSON.stringify({"pose":spot,"profile":target,"quality":g.quality,"world":str(session.world.name),"camera":str(ref.global_transform),"fov":ref.fov,"pixels":str(frame.get_size()),"scale_3d":view.scaling_3d_scale,"msaa_3d":view.msaa_3d,"guard":level,"source":"stock_title_settings_solo","pixels_internal":str(view.size),"packed_scene":str(g.scene_file_path),"floor63":coverage,"visible_draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"visible_primitives":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"renderer":RenderingServer.get_current_rendering_method(),"render_device":RenderingServer.get_video_adapter_name()}))
	g.queue_free();await frames(3);quit()
