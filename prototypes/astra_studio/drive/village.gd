extends SceneTree
## Isolated stock Sarband district and ground, without traffic, NPCs or saves.
const Village := preload("res://game/settlement.gd")
const Shore := preload("res://game/shore.gd")
const Nature := preload("res://game/nature.gd")

func _initialize() -> void:
	render.call_deferred()

func render() -> void:
	var studio := OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1280,720)
	root.msaa_3d = Viewport.MSAA_4X
	root.scaling_3d_scale = 1.0
	var stage := Node3D.new()
	root.add_child(stage)
	var nature := Nature.new()
	var terrain := nature.create_terrain_material()
	nature.free()
	var surfaces := {
		"sand":"sand_01.jpg", "sand_normal":"sand_01_normal.jpg",
		"coarse":"coast_sand_02.jpg", "stone":"dry_river_pebbles.jpg",
		"stone_normal":"dry_river_pebbles_normal.jpg", "field":"cloud_field.png"
	}
	for key in surfaces:
		terrain.set_shader_parameter(key,load("res://assets/surfaces/" + surfaces[key]))
	Shore.build_land(stage,terrain)
	var village := Village.new()
	village.configure(Shore.height)
	village.parking_definitions = []
	stage.add_child(village)
	if not village.is_built or village.buildings.size() != 4:
		quit(1)
		return
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.light_color = Color("fff2db")
	sun.light_energy = .85
	sun.rotation_degrees = Vector3(-40,38,0)
	sun.directional_shadow_max_distance = 39
	stage.add_child(sun)
	var env := Environment.new()
	env.sky = Sky.new()
	var sky := PanoramaSkyMaterial.new()
	sky.panorama = load("res://assets/visual/lighting.hdr")
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = .96
	env.ambient_light_energy = .6
	var environment := WorldEnvironment.new()
	environment.environment = env
	stage.add_child(environment)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(studio.path_join("out/Astra.glb"),state) != OK:
		quit(1)
		return
	var car := doc.generate_scene(state) as Node3D
	stage.add_child(car)
	var rig: RefCounted = load(studio.path_join("viewer/rig.gd")).new()
	if not rig.bind(car):
		quit(1)
		return
	rig.paint("dark_blue")
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.near = .22
	camera.fov = 26
	camera.make_current()
	car.position = Vector3(10,Shore.height(10,174),174)
	car.rotation.y = .27
	camera.position = car.position + Vector3(-6.95,1.92,-2.54)
	camera.look_at(car.position + Vector3.UP * .955)
	village.set_observer(camera.position)
	for i in 3:
		await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(studio.path_join("out/village.png"))
	stage.queue_free()
	await process_frame
	quit(0 if result == OK else 1)
