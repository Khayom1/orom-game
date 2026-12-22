extends SceneTree
## External QA harness: start via the stock Solo button, keep the stock lights
## and world, use repeatable eye-height inspection cameras. Not phone timing.
var fails:=0
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for _i in n:await process_frame
func run()->void:
	RenderingServer.set_render_loop_enabled(false)
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	var g=current_scene
	g.find_child("SettingsButton",true,false).pressed.emit()
	await frames(2)
	if g.quality==1:g.find_child("QualityButton",true,false).pressed.emit()
	await frames(2)
	g.find_child("MenuBack",true,false).pressed.emit()
	await frames(2)
	g.find_child("SoloButton",true,false).pressed.emit()
	var s:CanvasLayer
	for i in 2000:
		await physics_frame
		s=g.session
		if is_instance_valid(s) and not g._loading and s.active() and s.fleet.parking_ready:break
	if not is_instance_valid(s) or g._loading or g.quality!=2 or not s.world.build_ok:
		printerr("stock Solo or explicit High missing");quit(2);return
	var view:SubViewport=s.viewport
	s._set_clean_view(true)
	var ref:=Camera3D.new()
	ref.fov=65.;ref.far=5200.;view.add_child(ref);ref.make_current()
	var phys=s.world.get_world_3d().direct_space_state
	var ok:=0
	for pose:Array in [
		["west-gates",Vector2(-151.7,-16.7),Vector2(-144.0,-12.4),1.63,.92],
		["west-road",Vector2(-147,-16.8),Vector2(-114.9,-19.65),1.67,-2.90],
		["cross-street",Vector2(-242.4,-46.0),Vector2(-235.8,-51.8),1.60,1.02]]:
		var q:Vector2=pose[1];var t:Vector2=pose[2]
		var yp=float(s.world.height_local(q.x,q.y));var yt=float(s.world.height_local(t.x,t.y))
		var a:Vector3=Vector3(q.x,yp+pose[3],q.y);var b:Vector3=Vector3(t.x,yt+pose[4],t.y)
		# Keep the real player behind this inspection lens rather than inside the
		# avatar's third-person head. No scene meshes or lighting are hidden.
		var behind=q+(q-t).normalized()*3.1
		s.visitor.global_position=Vector3(behind.x,float(s.world.height_local(behind.x,behind.y))+.12,behind.y)
		s.visitor.last_safe_position=s.visitor.global_position
		s.world.set_visit_focus(a)
		ref.global_position=a;ref.look_at(b);ref.make_current()
		for i in 30:await physics_frame
		for n in 9:
			var h:Vector3=a.lerp(b,float(n)/8.)
			var ray:=PhysicsRayQueryParameters3D.create(h+Vector3.UP*6.,h-Vector3.UP*8.)
			ray.exclude=[s.visitor.get_rid()]
			if not phys.intersect_ray(ray).is_empty():ok+=1
		for i in 3:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame;RenderingServer.force_draw(false);await process_frame
		var tex=view.get_texture().get_image()
		var out=OS.get_environment("OROM_CAPTURE").path_join(str(pose[0])+".png")
		if tex.is_empty() or tex.save_png(out)!=OK:fails+=1
		var draws=view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var prim=view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		print("SURFACE_VIEW ",pose[0]," camera=",ref.global_transform," draws=",draws," prim=",prim," size=",tex.get_size())
	print("DISTRICT_SURFACE_SUPPORT ",ok,"/27")
	g.queue_free();await frames(3)
	quit(0 if fails==0 and ok==27 else 2)
