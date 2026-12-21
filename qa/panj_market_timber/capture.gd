extends SceneTree
func _initialize()->void: run.call_deferred()
func run()->void:
	var p:=OS.get_environment("MARKET_R2_OUT")
	root.size=Vector2i(640,360);root.scaling_3d_scale=1.
	RenderingServer.set_render_loop_enabled(false)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-46,-35,0);sun.shadow_enabled=true;sun.directional_shadow_max_distance=32.;root.add_child(sun)
	var env:=Environment.new();env.background_mode=Environment.BG_SKY
	var sky:=ProceduralSkyMaterial.new();env.sky=Sky.new();env.sky.sky_material=sky
	sky.sky_top_color=Color("#5893be");sky.sky_horizon_color=Color("#c6d5d8");sky.ground_horizon_color=Color("#a3a992")
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	var world:=WorldEnvironment.new();world.environment=env;root.add_child(world)
	var atmos: Variant=load("res://game/yozgand/region_atmosphere.gd").new();atmos.apply(env,sky,sun,0)
	var cam:=Camera3D.new();cam.fov=65.;root.add_child(cam);cam.make_current()
	var rows:=[["shade",Vector3(-6.26,1.63,.68),Vector3(-6.27,1.11,2.49)],["aisle",Vector3(.15,1.66,-4.1),Vector3(.50,1.18,4.65)],["fruit-control",Vector3(-4.0,1.63,7.22),Vector3(-3.85,1.13,5.51)]]
	for item in [["before","res://comparison/original.scn"],["after","res://assets/bazaar/bazaar_near.glb"]]:
		var scene:=ResourceLoader.load(item[1],"PackedScene") as PackedScene
		if scene==null:printerr("resource not loaded ",item);quit(2);return
		var site:=scene.instantiate() as Node3D;root.add_child(site)
		for row in rows:
			cam.position=row[1];cam.look_at(row[2])
			for i in range(3):
				await process_frame
				RenderingServer.force_draw(false)
			await process_frame
			var im:=root.get_texture().get_image()
			if im==null or im.is_empty() or im.save_png(p.path_join(item[0]).path_join(row[0]+".png"))!=OK:quit(3);return
			print("MARKET_WOOD ",JSON.stringify({"phase":item[0],"camera":row[0],"pose":str(cam.global_transform),"resolution":[im.get_width(),im.get_height()],"scale":root.scaling_3d_scale,"method":RenderingServer.get_current_rendering_method(),"draw_calls":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"visible_primitives":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}))
		site.queue_free();await process_frame;await process_frame
	world.queue_free();sun.queue_free();cam.queue_free();await process_frame;await process_frame;quit()
