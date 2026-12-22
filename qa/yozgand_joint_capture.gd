extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var area: Node3D = (load("res://game/yozgand/yozgand_real.tscn") as PackedScene).instantiate()
	var sky := Sky.new()
	var colors := ProceduralSkyMaterial.new()
	colors.sky_top_color = Color("#5a84ad")
	colors.sky_horizon_color = Color("#c3d5d9")
	colors.ground_bottom_color = Color("#6a6656")
	sky.sky_material = colors
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d0ddf1")
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var setup := WorldEnvironment.new()
	setup.environment = env
	root.add_child(setup)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.light_color = Color("#fff0dd")
	sun.light_energy = 0.66
	root.add_child(sun)
	root.add_child(area)
	if not area.build_ok:
		quit(1)
		return
	var cams := [
		["village-overview", Vector3(85, 580, 523), Vector3(80, 0, -12), 850.0],
		["north-road", Vector3(-148, 2.5, -17), Vector3(-61, 2.4, -21), 0.0],
		["mosque-road", Vector3(42, 6.5, 34), Vector3(-5, 4.0, 0), 0.0],
		["orchard-lanes", Vector3(258, 22, -43), Vector3(158, 1.0, -95), 0.0],
	]
	var folder := OS.get_environment("OROM_CAPTURE")
	var cam := Camera3D.new()
	cam.far = 2000.0
	root.add_child(cam)
	cam.make_current()
	for sample in cams:
		var pp: Vector3 = sample[1]
		var to: Vector3 = sample[2]
		if sample[3] > 0.0:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = sample[3]
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			pp.y += area.height_local(pp.x, pp.z)
			to.y += area.height_local(to.x, to.z)
			cam.fov = 69.0
		cam.position = pp
		cam.look_at(to)
		for _i in range(3):
			await process_frame
			await RenderingServer.frame_post_draw
		var path := folder.path_join(sample[0] + ".png")
		var err := root.get_texture().get_image().save_png(path)
		if err != OK:
			printerr(path," failed: ",err)
			quit(1)
			return
		print(sample[0], " draws=", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), " primitives=", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	quit()
