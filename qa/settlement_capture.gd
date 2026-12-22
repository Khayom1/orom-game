extends SceneTree
## Architectural inspection fixture, not a claim about the integrated terrain.
const Settlement = preload("res://game/settlement.gd")
const Climate = preload("res://game/climate.gd")
const Layout = preload("res://game/village_layout.gd")
var world: Node3D
var settlement: Node3D
var camera: Camera3D
var sky_material: ProceduralSkyMaterial
var env: Environment
var sun: DirectionalLight3D
var captures: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int) -> void:
	for i in count: await process_frame

func capture(title: String, at: Vector3, target: Vector3, night := false) -> void:
	camera.global_position = at
	camera.look_at(target)
	settlement.set_observer(at)
	settlement.update_climate(Climate.sample(23 if night else 10))
	sun.light_energy = .08 if night else 1.12
	sun.light_color = Color("9eb9d1") if night else Color("fff0d5")
	sky_material.sky_top_color = Color("07101d") if night else Color("5d859d")
	sky_material.sky_horizon_color = Color("182b3a") if night else Color("b7c7c7")
	sky_material.ground_horizon_color = Color("172221") if night else Color("a7b4a1")
	env.ambient_light_energy = .12 if night else .55
	for door in settlement.doors:door._set_open(true,100.0)
	await frames(15)
	await RenderingServer.frame_post_draw
	var filename := "res://build/settlement-"+title+".png"
	var image := root.get_texture().get_image()
	image.save_png(filename)
	captures.append({"name":title,"file":filename,"night":night,"camera":str(at),"rendering_method":RenderingServer.get_current_rendering_method(),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"fixture":"Real settlement meshes/collisions/lights on flat 6.5m ground; root has separate integrated terrain captures"})
	print("SETTLEMENT_CAPTURE "+title)

func _run() -> void:
	Engine.max_fps = 30
	root.size = Vector2i(1280,720)
	world = Node3D.new()
	root.add_child(world)
	var lighting := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b4c4ca")
	sky_material = ProceduralSkyMaterial.new()
	sky_material.ground_bottom_color = Color("3b4634")
	var sky := Sky.new()
	sky.sky_material = sky_material
	env.sky = sky
	lighting.environment = env
	world.add_child(lighting)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45,-35,0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 65
	world.add_child(sun)
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0,Layout.LEVEL-.5,154)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(130,1,126)
	collision.shape = shape
	floor_body.add_child(collision)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/visual/ground_diff.jpg")
	mat.albedo_color = Color("9d987b")
	mat.roughness = .96
	mat.uv1_scale = Vector3(30,30,30)
	mesh.material_override = mat
	floor_body.add_child(mesh)
	world.add_child(floor_body)
	settlement = Settlement.new()
	settlement.configure(func(_x:float,_z:float)->float:return Layout.LEVEL,Climate.new())
	world.add_child(settlement)
	for car in settlement.vehicles:car.audio_enabled=false
	camera = Camera3D.new()
	camera.fov = 68
	world.add_child(camera)
	camera.make_current()
	await frames(4)
	await capture("front",Vector3(-8,10.3,121.3),Vector3(-25,8.5,132))
	var home: Node3D = settlement.buildings[0]
	await capture("inside",home.to_global(Vector3(-4.35,1.65,-4.35)),home.to_global(Vector3(1.4,1.0,1.2)))
	await capture("bedroom",home.to_global(Vector3(-4.9,1.65,1.65)),home.to_global(Vector3(-2.7,.78,3.8)))
	var tea: Node3D = settlement.buildings[3]
	await capture("teahouse",tea.to_global(Vector3(-3.9,1.65,-4.2)),tea.to_global(Vector3(1.4,.95,1.4)))
	await capture("night",Vector3(-11,9.0,126),Vector3(-24,7.7,132),true)
	var file := FileAccess.open("res://build/settlement-captures.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"captures":captures},"\t"))
	file.close()
	print("OROM_SETTLEMENT_CAPTURE_OK captures="+str(captures.size()))
	world.queue_free()
	await process_frame
	quit()
