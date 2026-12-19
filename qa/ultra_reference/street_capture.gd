extends SceneTree
## Real stock title -> selected Quality -> Solo, then fixed optional QA viewpoint.
## A software capture with matching daylight, not a phone FPS benchmark.
const POSES={
	"gates":[Vector2(-151.7,-16.7),Vector2(-144.,-12.4),1.63,.92],
	"lane":[Vector2(-147,-16.8),Vector2(-114.9,-19.65),1.67,-2.90],
	"cross-street":[Vector2(-242.4,-46.),Vector2(-235.8,-51.8),1.60,1.02],
	"garden-field":[Vector2(93.,-244.),Vector2(163.,-250.),1.66,1.04],
	"valley":[Vector2(10.,-9.),Vector2(265.,-102.),2.4,.9]
}
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func fail(msg:String)->void:printerr("ULTRA_CAPTURE_FAIL ",msg);quit(2)
func run()->void:
	var target:=OS.get_environment("OROM_COMPARE_PROFILE")
	var spot:=OS.get_environment("OROM_COMPARE_POSE")
	if spot=="":spot="gates"
	var path:=OS.get_environment("OROM_COMPARE_PNG")
	if target not in ["high","ultra"] or not path.is_absolute_path() or path.get_extension().to_lower()!="png" or not POSES.has(spot):
		fail("Set OROM_COMPARE_PROFILE high|ultra, OROM_COMPARE_PNG absolute .png, OROM_COMPARE_POSE gates|lane|cross-street");return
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
	var pose:Array=POSES[spot]
	var q:Vector2=pose[0];var t:Vector2=pose[1]
	var p1:=Vector3(q.x,float(session.world.height_local(q.x,q.y))+pose[2],q.y)
	var p2:=Vector3(t.x,float(session.world.height_local(t.x,t.y))+pose[3],t.y)
	var back:=q+(q-t).normalized()*3.1
	session.visitor.global_position=Vector3(back.x,float(session.world.height_local(back.x,back.y))+.12,back.y)
	session.visitor.last_safe_position=session.visitor.global_position
	session.world.set_visit_focus(p1)
	ref.global_position=p1;ref.look_at(p2);ref.make_current()
	for i in 30:await physics_frame
	for i in 3:
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		await process_frame;RenderingServer.force_draw(false);await process_frame
	var frame:=view.get_texture().get_image()
	if frame==null or frame.is_empty() or frame.save_png(path)!=OK:fail("No rendered picture was saved");return
	var guard=session.get("_frame_guard")
	var level:=int(guard.level) if is_instance_valid(guard) else -1
	print("GAMEPLAY_CAPTURE ",JSON.stringify({"pose":spot,"profile":target,"quality":g.quality,"world":str(session.world.name),"camera":str(ref.global_transform),"fov":ref.fov,"pixels":str(frame.get_size()),"scale_3d":view.scaling_3d_scale,"msaa_3d":view.msaa_3d,"guard":level,"visible_draws":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"visible_primitives":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"renderer":RenderingServer.get_current_rendering_method(),"render_device":RenderingServer.get_video_adapter_name()}))
	g.queue_free();await frames(3);quit()
