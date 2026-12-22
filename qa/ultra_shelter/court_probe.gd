extends SceneTree
## Small actual exterior builder and real shader. Records immutable mesh draw
## counts and renderer-specific on/off/on-off screenshots; no lifted test plane.
func _initialize()->void:run.call_deferred()
func run()->void:
	var path:=OS.get_environment("OROM_CAPTURE")
	if not path.is_absolute_path() or DisplayServer.get_name()=="headless":quit(2);return
	RenderingServer.set_render_loop_enabled(false)
	var view:=SubViewport.new()
	view.own_world_3d=true;view.size=Vector2i(640,360);view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(view)
	view.set_meta(&"orom_ultra",true)
	var walls=load("res://assets/yozgand_real/exterior_kit.gd").new()
	view.add_child(walls)
	var report:Dictionary=await walls.build([],Callable(),[],{"borders":[{"points":[[-3.,0.],[3.,0.]],"seed":195835003,"kind":"masonry"}]})
	if report.yard_borders!=1:quit(3);return
	var camera:=Camera3D.new();view.add_child(camera);camera.position=Vector3(1.02,1.37,2.72)
	camera.look_at(Vector3(.0,.63,0));camera.fov=49.;camera.make_current()
	var light:=DirectionalLight3D.new();view.add_child(light);light.rotation_degrees=Vector3(-38.,115.,0.);light.light_energy=.75
	var world_env:=WorldEnvironment.new();var e:=Environment.new()
	e.background_mode=Environment.BG_COLOR;e.background_color=Color("9eb5ca")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("bccbd8");e.ambient_light_energy=.54
	world_env.environment=e;view.add_child(world_env)
	var images:Array=[];var counts:Array=[]
	for phase in [0,1,2]:
		walls.set_shelter_daylight(phase==1)
		for i in 3:
			view.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame;RenderingServer.force_draw(false);await process_frame
		var im:=view.get_texture().get_image()
		if im==null or im.is_empty() or im.save_png(path.path_join("shelter-"+str(phase)+".png"))!=OK:quit(4);return
		images.append(im.get_data())
		counts.append([view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
	var same_cost:bool=counts[0]==counts[1] and counts[0]==counts[2] and counts[0][0]>0
	var ok:bool=images[0]==images[2] and images[0]!=images[1] and same_cost
	print("SHELTER_PROBE ",JSON.stringify({"ok":ok,"counts":counts,"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name()}))
	view.queue_free();await process_frame;quit(0 if ok else 5)
