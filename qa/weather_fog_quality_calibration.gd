extends RefCounted
## Deliberately synthetic, independent optical witness. The actual scene pairs
## remain separate. Linear tonemapping removes the nonlinear Filmic ambiguity.
const Proof = preload("res://qa/weather_fog_quality_common.gd")
const Climate = preload("res://game/climate.gd")
const COLORS := [Vector3(0.04, 0.08, 0.12), Vector3(0.40, 0.50, 0.65)]
var tree: SceneTree
var game: Node3D
var viewport: SubViewport
var scene: Node3D
var camera: Camera3D
var environment: WorldEnvironment
var plates: Array[MeshInstance3D] = []
var rows: Array[Dictionary] = []
var files: Array[String] = []
var note: Callable
var apply: Callable
var started := 0
var output := ""

func frames() -> void:
	await tree.process_frame
	await RenderingServer.frame_post_draw
func configure_environment() -> void:
	var original: Environment = game.world_environment.environment
	var env: Environment = original.duplicate()
	env.sky = null
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.015, 0.02)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.0
	env.glow_enabled = false
	env.adjustment_enabled = false
	environment.environment = env
func place(distance: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for i in 2:
		var sign_x := -1.0 if i == 0 else 1.0
		var at := Vector3(sign_x * sin(deg_to_rad(10.0)) * distance, 0.0, -cos(deg_to_rad(10.0)) * distance)
		plates[i].position = at
		var quad: QuadMesh = plates[i].mesh
		quad.size = Vector2(distance * 0.22, distance * 0.22)
		result.append(at)
	return result
func plain_material(color: Vector3) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode unshaded,cull_disabled;\nuniform vec3 probe_color;\nvoid fragment(){ALBEDO=probe_color;}\n"
	material.shader = shader
	material.set_shader_parameter("probe_color", color)
	return material
func helper_material(color: Vector3, candidate: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	var include := "res://shaders/lake_sky.gdshaderinc" if candidate else Proof.FIXTURES + "lake_sky.gdshaderinc"
	# The entire real helper is included verbatim; only the surrounding
	# calibration card is synthetic. No old lighting function is rewritten.
	shader.code = "shader_type spatial;\nrender_mode unshaded,cull_disabled,fog_disabled;\n#include \"" + include + "\"\nuniform vec3 probe_color;\nvoid fragment(){ALBEDO=lit_sky_filtered(normalize(vec3(0.1,0.15,-1.0)),false,vec4(probe_color,1.0),0.0);}\n"
	material.shader = shader
	for key in ["field", "ridges", "dir_to_sun", "sky_state", "drift", "mist"]:
		material.set_shader_parameter(key, game.sky_material.get_shader_parameter(key))
	if candidate:
		material.set_shader_parameter("weather_haze", game.sky_material.get_shader_parameter("weather_haze"))
	material.set_shader_parameter("probe_color", color)
	return material
func capture(label: String, kind: String, state: Dictionary, candidate: bool, at: Array[Vector3]) -> bool:
	var begin := Time.get_ticks_msec()
	var last := PackedByteArray()
	var stable := 0
	var draws: Array[Dictionary] = []
	var image: Image
	for i in 40:
		await frames()
		image = viewport.get_texture().get_image()
		if image == null or image.is_empty(): break
		var bytes := image.get_data()
		var identical := not last.is_empty() and bytes == last
		stable = stable + 1 if identical else 0
		var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(bytes)
		draws.append({"draw": i + 1, "wall_ms": Time.get_ticks_msec() - begin, "stable_streak": stable, "pixel_sha256": hash.finish().hex_encode()})
		last = bytes
		# No sky/radiance resource is used by this isolated unshaded fixture.
		if i + 1 >= 8 and stable >= 6: break
		if Time.get_ticks_msec() - begin > 30000: break
	var valid := image != null and not image.is_empty() and image.get_format() in [Image.FORMAT_RGB8, Image.FORMAT_RGBA8]
	var settled := valid and draws.size() >= 8 and stable >= 6 and Time.get_ticks_msec() - begin <= 30000
	note.call(label + " has stable actual linear-output calibration pixels", settled, draws)
	if not valid: return false
	var path := output + "/calibration-" + label + ".png"
	if not note.call(label + " saves the original calibration framebuffer", image.save_png(path) == OK): return false
	files.append(path)
	var samples: Array[Dictionary] = []
	for i in 2:
		var centre := camera.unproject_position(at[i])
		var x := int(round(centre.x)); var y := int(round(centre.y))
		var values: Array[Array] = []
		var pixel_distances: Array[float] = []
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var color := image.get_pixel(x + dx, y + dy)
				values.append([color.r, color.g, color.b])
				var direction := camera.project_ray_normal(Vector2(x + dx + 0.5, y + dy + 0.5))
				pixel_distances.append(absf(at[i].z / direction.z))
		samples.append({"plate": i, "pixel": [x, y], "pixels_srgb": values, "pixel_distances_m": pixel_distances,
			"actual_distance_m": camera.global_position.distance_to(plates[i].global_position),
			"plate_origin": [at[i].x, at[i].y, at[i].z],
			"declared_linear_albedo": [COLORS[i].x, COLORS[i].y, COLORS[i].z]})
	var env: Environment = environment.environment
	rows.append({"id": label, "kind": kind, "candidate": candidate, "climate": state,
		"file": path, "sha256": FileAccess.get_sha256(path), "image_size": [512, 256],
		"settled": settled, "draws": draws, "samples": samples,
		"fog_enabled": env.fog_enabled, "fog_density": env.fog_density,
		"fog_color_srgb": [env.fog_light_color.r, env.fog_light_color.g, env.fog_light_color.b],
		"fog_energy": env.fog_light_energy, "fog_aerial_perspective": env.fog_aerial_perspective,
		"fog_sun_scatter": env.fog_sun_scatter, "fog_height_density": env.fog_height_density,
		"tonemap": env.tonemap_mode, "exposure": env.tonemap_exposure,
		"background_sky_resource": env.sky != null,
		"weather_haze_diagnostic_only": str(game.sky_material.get_shader_parameter("weather_haze"))})
	FileAccess.open(output + "/calibration-progress.json", FileAccess.WRITE).store_string(JSON.stringify({"status": "COLLECTING_NOT_ACCEPTED", "rows": rows, "files": files}, "\t"))
	return settled
func run(owner_tree: SceneTree, world: Node3D, apply_variant: Callable, record_check: Callable) -> Dictionary:
	tree = owner_tree; game = world; apply = apply_variant; note = record_check; started = Time.get_ticks_msec()
	output = Proof.output_directory()
	viewport = SubViewport.new(); viewport.size = Vector2i(512, 256)
	viewport.own_world_3d = true; viewport.scaling_3d_scale = 1.0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(viewport)
	scene = Node3D.new(); viewport.add_child(scene)
	environment = WorldEnvironment.new(); scene.add_child(environment)
	camera = Camera3D.new(); camera.fov = 45.0; camera.near = 0.05; camera.far = 400.0
	scene.add_child(camera); camera.make_current()
	for i in 2:
		var plate := MeshInstance3D.new(); plate.mesh = QuadMesh.new()
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(plate); plates.append(plate)
	var okay := true
	for distance in [25.0, 100.0, 300.0]:
		var state := Climate.sample(14.65)
		apply.call(true, state); configure_environment()
		var at := place(distance)
		for i in 2: plates[i].material_override = plain_material(COLORS[i])
		environment.environment.fog_enabled = false
		var clear_ok: bool = await capture("geometry-%d-clear" % int(distance), "geometry", state, true, at)
		okay = clear_ok and okay
		environment.environment.fog_enabled = true
		var fog_ok: bool = await capture("geometry-%d-fog" % int(distance), "geometry", state, true, at)
		okay = fog_ok and okay
		if not okay: break
	if okay:
		var helper_cases := [{"id": "helper-reference-clear", "candidate": false, "fog": 0.0, "rain": 0.0},
			{"id": "helper-clear", "candidate": true, "fog": 0.0, "rain": 0.0},
			{"id": "helper-mist-0005", "candidate": true, "fog": 0.0005, "rain": 0.0},
			{"id": "helper-mist-002", "candidate": true, "fog": 0.002, "rain": 0.0},
			{"id": "helper-mist-01", "candidate": true, "fog": 0.01, "rain": 0.0},
			{"id": "helper-mist-37", "candidate": true, "fog": 0.37, "rain": 0.0},
			{"id": "helper-rain", "candidate": true, "fog": 0.0, "rain": 0.02},
			{"id": "helper-clear-return", "candidate": true, "fog": 0.0, "rain": 0.0}]
		for row in helper_cases:
			var state := Climate.sample(9.0); state.fog = row.fog; state.rain = row.rain
			apply.call(row.candidate, state); configure_environment()
			var at := place(1.0)
			for i in 2: plates[i].material_override = helper_material(COLORS[i], row.candidate)
			if not await capture(row.id, "shared-helper", state, row.candidate, at): okay = false; break
	var result := {"complete": okay and rows.size() == 14, "rows": rows, "files": files,
		"elapsed_wall_seconds": (Time.get_ticks_msec() - started) / 1000.0,
		"verification": "Independent Python verification of original PNG samples and exponential transmission is required; this native collection does not infer correctness from the weather uniform.",
		"scope": "Synthetic512x256 own-world unshaded plates, actual Mobile output, linear tonemapping/exposure1, no sky radiance. Known physical25/100/300m centre distances plus verbatim shared-helper cards. Full-scene Filmic lighting/reflection acceptance is separate."}
	viewport.queue_free()
	for i in 4: await tree.process_frame
	plates.clear(); camera = null; environment = null; scene = null; viewport = null
	return result
