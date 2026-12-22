extends SceneTree
## Synthetic known-radiance cards; actual Mobile pixels, not a game screenshot.
const Air = preload("res://qa/water_air_quality_common.gd")
var checks: Array[Dictionary] = []
var rows: Array[Dictionary] = []
var scene: Node3D
var viewport: SubViewport
var camera: Camera3D
var environment: WorldEnvironment
var plates: Array[MeshInstance3D] = []
var sources: Dictionary = {}
var output := ""
var started := 0

func _initialize() -> void: run.call_deferred()
func check(label: String, okay: bool, detail: Variant = "") -> bool:
	checks.append({"test": label, "passed": okay, "detail": detail})
	print(("PASS " if okay else "FAIL ") + label + " " + str(detail))
	return okay
func draw() -> void:
	await process_frame
	await RenderingServer.frame_post_draw
func place(distance: float) -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		plates[i].position = Vector3(side * sin(deg_to_rad(10.0)) * distance, 0, -cos(deg_to_rad(10.0)) * distance)
		var quad: QuadMesh = plates[i].mesh
		quad.size = Vector2(distance * 0.22, distance * 0.22)
func material(index: int, row: Dictionary) -> ShaderMaterial:
	var value := ShaderMaterial.new()
	value.shader = Air.calibration_shader(bool(row.candidate))
	value.set_shader_parameter("probe_color", Air.COLORS[index])
	value.set_shader_parameter("known_horizon", Air.HORIZON)
	value.set_shader_parameter("weather_haze", Vector4(Air.HAZE.x, Air.HAZE.y, Air.HAZE.z, float(row.alpha)))
	value.set_shader_parameter("mist", float(row.mist))
	value.set_shader_parameter("rain", float(row.rain))
	return value
func capture(distance: float, weather: Dictionary) -> bool:
	var label := "%d-%s" % [int(distance), str(weather.id)]
	var last := PackedByteArray()
	var stable := 0
	var observations: Array[Dictionary] = []
	var image: Image
	var begin := Time.get_ticks_msec()
	for i in 40:
		await draw()
		image = viewport.get_texture().get_image()
		if image == null or image.is_empty(): break
		var bytes := image.get_data()
		stable = stable + 1 if not last.is_empty() and bytes == last else 0
		var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(bytes)
		observations.append({"draw": i + 1, "wall_ms": Time.get_ticks_msec() - begin,
			"stable_streak": stable, "pixel_sha256": hash.finish().hex_encode()})
		last = bytes
		if i + 1 >= 8 and stable >= 6: break
		if Time.get_ticks_msec() - begin > 15000 or Time.get_ticks_msec() - started > 110000: break
	var settled := image != null and not image.is_empty() and observations.size() >= 8 and stable >= 6 and Time.get_ticks_msec() - begin <= 15000
	if not check(label + " reaches actual stable linear-output pixels", settled, observations): return false
	var path := output + "/water-calibration-" + label + ".png"
	if not check(label + " saves original512x256 Mobile pixels", image.get_size() == Vector2i(512, 256) and image.save_png(path) == OK): return false
	var samples: Array[Dictionary] = []
	for i in 2:
		var at: Vector3 = plates[i].global_position
		var projected := camera.unproject_position(at)
		var x := int(round(projected.x)); var y := int(round(projected.y))
		var pixels: Array[Array] = []
		var distances: Array[float] = []
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var color := image.get_pixel(x + dx, y + dy)
				pixels.append([color.r, color.g, color.b])
				var direction := camera.project_ray_normal(Vector2(x + dx + 0.5, y + dy + 0.5))
				distances.append(absf(at.z / direction.z))
		samples.append({"plate": i, "pixel": [x, y], "pixels_srgb": pixels,
			"pixel_distances_m": distances, "actual_distance_m": camera.global_position.distance_to(at),
			"plate_origin": [at.x, at.y, at.z], "declared_linear_albedo": [Air.COLORS[i].x, Air.COLORS[i].y, Air.COLORS[i].z]})
	rows.append({"id": label, "distance_m": distance, "weather": weather.duplicate(true),
		"file": path, "sha256": FileAccess.get_sha256(path), "image_size": [512, 256],
		"settled": settled, "draws": observations, "samples": samples,
		"known_horizon_linear": [Air.HORIZON.x, Air.HORIZON.y, Air.HORIZON.z],
		"known_haze_linear": [Air.HAZE.x, Air.HAZE.y, Air.HAZE.z],
		"production_block_sha256": (Air.AFTER_BLOCK if bool(weather.candidate) else Air.BEFORE_BLOCK).sha256_text(),
		"fog_enabled": environment.environment.fog_enabled, "tonemap": environment.environment.tonemap_mode,
		"exposure": environment.environment.tonemap_exposure, "sky_resource": environment.environment.sky != null})
	FileAccess.open(output + "/water-calibration-progress.json", FileAccess.WRITE).store_string(JSON.stringify({"status": "COLLECTING_NOT_ACCEPTED", "rows": rows, "checks": checks}, "\t"))
	return true
func run() -> void:
	started = Time.get_ticks_msec(); output = Air.output_directory()
	if output.is_empty(): quit(2); return
	DirAccess.make_dir_recursive_absolute(output)
	if FileAccess.file_exists(output + "/water-calibration.json") or FileAccess.file_exists(output + "/water-calibration-progress.json"):
		push_error("Refusing to overwrite water calibration evidence"); quit(2); return
	sources = Air.hashes()
	if not check("actual Mobile display and ordinary wall time are required", RenderingServer.get_current_rendering_method() == "mobile" and DisplayServer.get_name() != "headless" and Engine.get_write_movie_path().is_empty() and not OS.get_cmdline_args().has("--fixed-fps")): await finish(); return
	if not check("exact source pair has only the authorized water-air replacement", bool(Air.source_pair().valid) and sources.values().all(func(value): return str(value).length() == 64)): await finish(); return
	Engine.max_fps = 0
	viewport = SubViewport.new(); viewport.size = Vector2i(512, 256); viewport.own_world_3d = true
	viewport.scaling_3d_scale = 1.0; viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(viewport)
	scene = Node3D.new(); viewport.add_child(scene)
	environment = WorldEnvironment.new(); environment.environment = Environment.new(); scene.add_child(environment)
	var env: Environment = environment.environment
	env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.01, 0.015, 0.02)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.tonemap_exposure = 1.0
	env.fog_enabled = false; env.glow_enabled = false; env.adjustment_enabled = false
	camera = Camera3D.new(); camera.fov = 45.0; camera.keep_aspect = Camera3D.KEEP_HEIGHT; camera.near = 0.05; camera.far = 400.0
	scene.add_child(camera); camera.make_current()
	for i in 2:
		var plate := MeshInstance3D.new(); plate.mesh = QuadMesh.new()
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(plate); plates.append(plate)
	for distance: float in Air.DISTANCES:
		place(distance)
		for row: Dictionary in Air.CASES:
			for i in 2: plates[i].material_override = material(i, row)
			if not await capture(distance, row): await finish(); return
	await finish()
func finish() -> void:
	check("all32 original distance and weather observations complete", rows.size() == 32, rows.size())
	check("full calibration stays within110wall seconds", Time.get_ticks_msec() - started <= 110000, Time.get_ticks_msec() - started)
	var unchanged := sources == Air.hashes()
	check("calibration source identities remain unchanged", unchanged)
	var pair := Air.source_pair(); pair.erase("before"); pair.erase("after")
	var passed := checks.all(func(row): return row.passed)
	var result := {"passed": passed, "checks": checks, "rows": rows, "source_hashes": sources,
		"source_unchanged": unchanged, "production_source_pair": pair, "renderer": RenderingServer.get_current_rendering_method(),
		"camera": {"fov": camera.fov, "keep_height": camera.keep_aspect == Camera3D.KEEP_HEIGHT,
			"identity_transform": camera.global_transform == Transform3D.IDENTITY} if is_instance_valid(camera) else {},
		"display_server": DisplayServer.get_name(), "engine": Engine.get_version_info().string,
		"adapter": RenderingServer.get_video_adapter_name(), "elapsed_wall_seconds": (Time.get_ticks_msec() - started) / 1000.0,
		"scope": "Synthetic actual Mobile linear-output cards using the exact production air block, known input radiances and real25/95/150/205m distances. Independent original-PNG verification is required; not a full-water screenshot, physical device or performance claim."}
	FileAccess.open(output + "/water-calibration.json", FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	for plate: MeshInstance3D in plates:
		plate.material_override = null; plate.mesh = null
	plates.clear()
	if is_instance_valid(viewport): viewport.queue_free()
	camera = null; environment = null; scene = null; viewport = null
	for i in 8: await process_frame
	print("OROM_WATER_AIR_CALIBRATION_OK" if passed else "OROM_WATER_AIR_CALIBRATION_FAILED")
	quit(0 if passed else 1)
