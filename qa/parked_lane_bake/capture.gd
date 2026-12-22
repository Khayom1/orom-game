extends SceneTree
var opts=OS.get_cmdline_user_args()
var dest=OS.get_environment("OROM_REFLECT_OUT")
func _initialize(): run.call_deferred()
func frames(n:int):
	for i in n:await process_frame
func tap(id:String):
	current_scene.find_child(id,true,false).pressed.emit()
	await frames(2)
func draw(v:SubViewport):
	for i in 2:
		v.render_target_update_mode=SubViewport.UPDATE_ONCE
		await process_frame
		RenderingServer.force_draw(false)
		await process_frame
func run():
	RenderingServer.set_render_loop_enabled(false)
	var bake:bool="--bake" in opts
	root.size=Vector2i(256,256) if bake else Vector2i(720,405)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(7)
	await tap("SettingsButton")
	while current_scene.menu._values.quality!=2:await tap("QualityButton")
	await tap("MenuBack");await tap("SoloButton")
	for i in 2200:
		await physics_frame
		if is_instance_valid(current_scene.session) and not current_scene._loading and current_scene.session.active() and current_scene.session.fleet.parking_ready:break
	var s=current_scene.session
	if not is_instance_valid(s) or not s.active() or s.fleet.cars.size()!=4:
		printerr("NO_REAL_FLEET");quit(2);return
	print("REAL_SESSION ",s.fleet.cars.size()," ",current_scene.quality," ",RenderingServer.get_current_rendering_method())
	var a=s.visitor
	var v:SubViewport=s.viewport
	s._set_clean_view(true)
	for child in v.get_children():
		if child is CanvasLayer:child.visible=false
	for j in 2:
		var car=s.fleet.cars[j]
		var center:Vector3=car.global_position
		var point:=Vector3(center.x,s.world.height_local(center.x,center.z)+1.44,center.z)
		a.global_position=point+Vector3(0,0,4.)
		s.world.set_visit_focus(point)
		await frames(8)
		car.far_visual(false)
		var f=car.get_node("FleetVisual")
		for m in f.find_children("*","MeshInstance3D",true,false):
			for k in m.mesh.get_surface_count():
				var mat=m.get_active_material(k)
				if mat is BaseMaterial3D and mat.resource_name=="Enamel":
					print("ORIG_MAT ",mat.albedo_color," ",mat.metallic," ",mat.metallic_specular," ",mat.roughness," CC=",mat.clearcoat_enabled," cull=",mat.cull_mode," attr ",mat.vertex_color_use_as_albedo," ",mat.albedo_texture)
					break
		var cam:=Camera3D.new()
		v.add_child(cam);cam.current=true;cam.far=5200.;cam.fov=90.
		if bake:
			# No moving cars, visitor, other players, UI, handset or camera artifact in a static capture.
			for parked in s.fleet.cars:parked.hide()
			a.hide()
			var dirs=[Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]
			for k in 6:
				cam.global_position=point
				cam.look_at(point+dirs[k], Vector3.FORWARD if k==2 else Vector3.BACK if k==3 else Vector3.UP)
				await draw(v)
				var img=v.get_texture().get_image()
				img.save_png(dest.path_join("%d-%d.png"%[j,k]))
				print("BAKED ",j,"/",k," at ",point," img ",img.get_size())
		else:
			for viewid in (3 if j==0 else 1):
				var dir:Vector3=[Vector3(-3.52,1.61,4.35),Vector3(3.2,1.05,-4.4),Vector3(-4.2,.45,.8)][viewid]
				cam.global_position=center+dir
				cam.look_at(center+Vector3(0,.65,0.),Vector3.UP);cam.fov=52.
				await draw(v)
				v.get_texture().get_image().save_png(dest.path_join("astra%d-%d.png"%[j,viewid]))
				print("CAPTURE ",j,"/",viewid," center=",center," draws=",v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," tris=",v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		cam.free();a.camera.current=true
	current_scene.queue_free();await frames(4);quit()
