extends SceneTree
## Isolated directional-light Mobile Vulkan A/B, not device or world telemetry.
## Both trials call the stock building script, not a test shader or a proxy plane.
func _initialize()->void:run.call_deferred()
func run()->void:
	var out:=OS.get_environment("OROM_CAPTURE")
	if not out.is_absolute_path() or RenderingServer.get_current_rendering_method()!="mobile":quit(2);return
	var v:=SubViewport.new()
	v.size=Vector2i(640,400);v.own_world_3d=true;v.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(v)
	var cam:=Camera3D.new();v.add_child(cam)
	cam.position=Vector3(-.24,1.5,3.7);cam.look_at(Vector3(1.02,.05,-1.3));cam.current=true
	var l:=DirectionalLight3D.new();v.add_child(l);l.rotation_degrees=Vector3(-47.,32.,0.)
	var env:=WorldEnvironment.new();env.environment=Environment.new()
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color(.92,.89,.84);env.environment.ambient_light_energy=.42
	v.add_child(env)
	var calls:Array=[];var tris:Array=[];var reports:Array=[]
	for q in [false,true]:
		v.set_meta(&"orom_ultra",q)
		var surface=load("res://assets/yozgand_real/streets.gd").new()
		v.add_child(surface)
		var report=surface.build([{"kind":"residential","width_m":4.6,"points":[[0.,-15.],[0.,15.]]}],[],Callable(),{"north_ditch":[[-8.,-3.],[8.,-3.]]})
		reports.append(report.duplicate(true))
		var mat:ShaderMaterial=surface.get_node("RoadFieldSurface").mesh.surface_get_material(0)
		var bound:bool=mat.get_shader_parameter("alluvial_detail")!=null
		if (mat.get_shader_parameter("alluvial_detail_ready")==true)!=q or bound!=q:quit(3);return
		for k in 4:
			v.render_target_update_mode=SubViewport.UPDATE_ONCE
			await process_frame
			await RenderingServer.frame_post_draw
		var frame:=v.get_texture().get_image()
		if frame.is_empty() or frame.save_png(out.path_join("fixture-"+str(int(q))+".png"))!=OK:quit(4);return
		calls.append(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		tris.append(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		surface.queue_free();await process_frame;await process_frame
	var ok:bool=(reports[0]==reports[1] and calls[0]==calls[1] and tris[0]==tris[1] and calls[0]>0)
	print("ALLUVIAL_MOBILE_FIXTURE ",JSON.stringify({"ok":ok,"draws":calls,"primitives":tris,"geometry":reports[0],"device":RenderingServer.get_video_adapter_name()}))
	v.queue_free();await process_frame;quit(0 if ok else 5)
