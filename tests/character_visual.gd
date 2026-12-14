extends SceneTree
## Neutral-light asset inspection; these are not gameplay or phone benchmarks.
const CharacterVisual = preload("res://game/character_visual.gd")
var people: Array[Node3D] = []
var camera: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.14, 0.20, 0.23)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.79, 0.86, 0.92)
	environment.ambient_light_energy = 0.38
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment_node.environment = environment
	world.add_child(environment_node)
	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-38, -26, 0)
	sunlight.light_energy = 0.8
	sunlight.light_color = Color(1.0, 0.91, 0.81)
	sunlight.shadow_enabled = true
	world.add_child(sunlight)
	var ground := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(20, 20)
	ground.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.29, 0.34, 0.31)
	material.roughness = 1.0
	ground.material_override = material
	world.add_child(ground)
	for index in range(3):
		var person := CharacterVisual.new()
		person.model_index = index
		person.position.x = (index - 1) * 1.55
		world.add_child(person)
		people.append(person)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0, 1.55, 5.5)
	camera.look_at(Vector3(0, 0.95, 0))
	camera.fov = 38
	camera.current = true
	await process_frame
	for frame in range(35):
		for person in people:
			person.update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, PI, false, 0.0)
		await process_frame
	await _capture("character-idle.png")
	people[1].play_action("greet")
	for frame in range(28):
		people[0].update_motion(1.0 / 60.0, Vector3(0, 0, 3.8), false, false, true, PI, false, 0.4)
		people[1].update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, PI, false, 0.0)
		people[2].update_motion(1.0 / 60.0, Vector3(0, 0, 1.4), false, false, true, PI, false, 0.0)
		await process_frame
	await _capture("character-motion.png")
	for person in people:
		person.set_interaction_target(person.global_transform * Vector3(-0.26, 0.10, 0.46))
		person.play_action("touch")
	for frame in range(34):
		for person in people:
			person.update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, PI, false, 0.0)
		await process_frame
	await _capture("character-ground-interaction.png")
	for frame in range(50):
		for person in people:
			person.update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, PI, false, 0.0)
		await process_frame
	people[1].hide()
	people[2].hide()
	people[0].position = Vector3.ZERO
	people[0].rotation.y = PI
	camera.position = Vector3(0, 1.58, 0)
	camera.rotation = Vector3(-0.48, 0, 0)
	camera.fov = 66
	camera.near = 0.035
	people[0].set_carrying(true)
	for frame in range(20):
		people[0].update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, 0.0, true, 0.0)
		await process_frame
	await _capture("character-first-person.png")
	print("OROM_CHARACTER_VISUAL_OK: authored people, movement poses, first-person arms")
	quit(0)

func _capture(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://build")
	var capture: Image = root.get_texture().get_image()
	if capture.save_png("res://build/" + file_name) != OK:
		push_error("Could not save human render")
		quit(1)
