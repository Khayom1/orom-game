extends SceneTree
## Fixed 17:00 diagnostic. Renders the production street generator, texture
## binders and regional sky, no alternate material pipeline or size reduction.
func _initialize()->void:
	run.call_deferred()

func run()->void:
	var out:=OS.get_environment("OROM_CAPTURE_DIR")
	if not out.is_absolute_path() or DisplayServer.get_name()=="headless":quit(2);return
	var v:=SubViewport.new()
	v.size=Vector2i(1280,720);v.scaling_3d_scale=1.;v.own_world_3d=true
	v.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(v)
	var cam:=Camera3D.new();v.add_child(cam);cam.fov=62.;cam.current=true
	var sun:=DirectionalLight3D.new();v.add_child(sun)
	var layer:=WorldEnvironment.new();v.add_child(layer)
	var env:=Environment.new();layer.environment=env
	var colors:=ProceduralSkyMaterial.new()
	env.sky=Sky.new();env.sky.sky_material=colors;env.background_mode=Environment.BG_SKY
	var sky=load("res://game/yozgand/region_atmosphere.gd").new()
	sky.apply(env,colors,sun,0)
	var lighting=load("res://game/yozgand/visit_lighting.gd").new();v.add_child(lighting)
	lighting._sun=sun;lighting._env=env;lighting._fixed_sky=env.sky;lighting.atmosphere=sky;lighting._neutral={"sun_specular":1.}
	lighting._fixed_shadow_distance=110.;lighting._apply_fixed_afternoon()
	var surface=load("res://assets/yozgand_real/streets.gd").new()
	v.add_child(surface);var shape:Dictionary=surface.build([{"kind":"primary","game_paved":true,"width_m":7.4,"points":[[-90.,0.],[90.,0.]]}],[],Callable())
	if int(shape.get("surfaces",0))!=1:quit(3);return
	var mat:ShaderMaterial=surface.get_node("RoadFieldSurface").mesh.surface_get_material(0)
	for label:String in ["grazing","across","away","rain"]:
		cam.position=Vector3(5.,1.62,2.0) if label!="across" else Vector3(-4.,2.8,3.)
		mat.set_shader_parameter("district_pavement_wetness",1. if label=="rain" else 0.)
		var at:=Vector3(-9.,.06,.15) if label in ["grazing","rain"] else Vector3(0.,.06,-.5) if label=="across" else Vector3(16.,.06,1.0)
		cam.look_at(at)
		for k in 4:
			v.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame
			await RenderingServer.frame_post_draw
		var img:=v.get_texture().get_image()
		if img==null or img.get_size()!=v.size or img.save_png(out.path_join("road-"+label+".png"))!=OK:quit(4);return
		print("OPTICS_VIEW ",JSON.stringify({"pose":label,"pixels":str(img.get_size()),"scale":v.scaling_3d_scale,"camera":str(cam.global_transform),"draws":v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"primitives":v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"shadow":v.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name()}))
	sky=null;v.queue_free();await process_frame;await process_frame;quit()
