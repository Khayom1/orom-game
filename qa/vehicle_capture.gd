extends SceneTree
## Native engine review of the shipped vehicle asset, not a concept image.
const Vehicle = preload("res://game/vehicle.gd")
var world: Node3D
var car: RigidBody3D
var cam: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func settle(count: int) -> void:
	for i in count: await process_frame

func capture(title: String, at: Vector3, target: Vector3, fov: float = 45.0) -> void:
	cam.position = at
	cam.fov = fov
	cam.look_at(target,Vector3.UP)
	await settle(5)
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png("res://build/vehicle-"+title+".png")
	print("VEHICLE_CAPTURE ",title," ",error)

func _run() -> void:
	root.size = Vector2i(1280,720)
	Engine.max_fps = 30
	world = Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8da8b3")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d4e3f0")
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = env
	world.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34,-32,0)
	sun.light_color = Color("ffe3b7")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-45,150,0)
	fill.light_color = Color("a8d5f2")
	fill.light_energy = 0.22
	world.add_child(fill)
	var land := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200,200)
	land.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color("857460")
	ground_mat.roughness = 0.9
	land.material_override = ground_mat
	world.add_child(land)
	land.create_trimesh_collision()
	car = Vehicle.new()
	car.position.y = 0.65
	car.audio_enabled = false
	world.add_child(car)
	cam = Camera3D.new()
	cam.near = 0.035
	world.add_child(cam)
	cam.make_current()
	DirAccess.make_dir_recursive_absolute("res://build")
	await settle(30)
	await capture("front",Vector3(-5.2,2.9,-6.2),Vector3(0,1.0,0))
	await capture("rear",Vector3(4.6,2.7,6.0),Vector3(0,1.0,0.1))
	await capture("cabin",car.camera_transform(true,0).origin,car.global_transform*Vector3(0.0,0.53,-0.75),84)
	for door in car.doors: door.set_open(true)
	await settle(55)
	await capture("open",Vector3(-5.2,3.1,-6.2),Vector3(0,1.0,0))
	await capture("cargo",Vector3(-3.5,2.7,5.7),Vector3(0,1.07,1.0),52)
	print("OROM_VEHICLE_VISUAL_OK ",JSON.stringify({"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"renderer":RenderingServer.get_current_rendering_method(),"scope":"native Godot visual review; software GPU, not A35 FPS"}))
	quit()
