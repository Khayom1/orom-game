extends SceneTree
## Small production-shader fixture for the actual Mobile Vulkan backend. Not
## gameplay or a phone speed test. The full stock Solo comparisons are separate.
func _initialize()->void:run.call_deferred()
func run()->void:
	var view:=SubViewport.new()
	view.size=Vector2i(480,256);view.own_world_3d=true;root.add_child(view)
	var stage:=Node3D.new();view.add_child(stage)
	var surface=load("res://assets/yozgand_real/streets.gd").new()
	stage.add_child(surface)
	surface.build([{"kind":"residential","width_m":4.6,"points":[[0.,-12.],[0.,12.]]}],[],Callable())
	var yard=load("res://assets/yozgand_real/exterior_kit.gd").new()
	stage.add_child(yard)
	await yard.build([],Callable(),[],{"borders":[{"kind":"brick","seed":153,"points":[[-2.7,-10.],[-2.7,-1.]]},{"kind":"masonry","seed":27,"points":[[-2.7,.2],[-2.7,6.]]}]})
	var cam:=Camera3D.new()
	stage.add_child(cam)
	cam.position=Vector3(1.3,1.55,5.);cam.look_at(Vector3(-2.26,.45,-2.5));cam.current=true
	var lit:=DirectionalLight3D.new();stage.add_child(lit);lit.rotation_degrees=Vector3(-47.,32.,0.)
	var env:=WorldEnvironment.new();env.environment=Environment.new()
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color(.92,.89,.84);env.environment.ambient_light_energy=.42
	stage.add_child(env)
	for f in 4:
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		await process_frame
		await RenderingServer.frame_post_draw
	var result:=view.get_texture().get_image()
	var okay=not result.is_empty() and result.save_png(OS.get_environment("OROM_CAPTURE").path_join("surface-fixture.png"))==OK
	print("VILLAGE_SURFACE_FIXTURE ",okay," device=",RenderingServer.get_video_adapter_name()," render=",RenderingServer.get_current_rendering_method()," draws=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," prim=",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	stage.queue_free();await process_frame
	quit(0 if okay and RenderingServer.get_current_rendering_method()=="mobile" else 1)
