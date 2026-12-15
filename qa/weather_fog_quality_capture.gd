extends SceneTree
## Actual scene/reference pairs; staged observer, not an input or device benchmark.
const Scene = preload("res://game/main.tscn")
const Previous = preload("res://qa/fixtures/weather_fog_c670/atmosphere.gd")
const Proof = preload("res://qa/weather_fog_quality_common.gd")
const Calibration = preload("res://qa/weather_fog_quality_calibration.gd")
const Climate = preload("res://game/climate.gd")
const Rural = preload("res://game/rural_layout.gd")
const Shore = preload("res://game/shore.gd")
const CURRENT_SKY = preload("res://shaders/panorama.gdshader")
const CURRENT_WATER = preload("res://shaders/water.gdshader")
const MIN_DRAWS := 24
const STABLE_DRAWS := 12
const MAX_DRAWS := 60
const PHOTO_LIMIT_MS := 90000
const TOTAL_LIMIT_MS := 540000
var game: Node3D
var old: Node3D
var lens: Camera3D
var original_sky: Shader
var original_water: Shader
var checks: Array[Dictionary] = []
var pairs: Array[Dictionary] = []
var files: Array[String] = []
var loading: Array[Dictionary] = []
var pictures: Array[Dictionary] = []
var source_before: Dictionary = {}
var assets_before: Dictionary = {}
var saved_sky: Dictionary = {}
var saved_water: Dictionary = {}
var calibration: Dictionary = {}
var started := 0
var base_drift := Vector2.ZERO
var base_drops := 0.0
var current_state: Dictionary = {}
var finishing := false
var output := ""

func _initialize() -> void: run.call_deferred()
func check(label: String, ok: bool, detail: Variant = "") -> bool:
	checks.append({"test": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))
	return ok
func frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
func time_left() -> bool:
	return Time.get_ticks_msec() - started < TOTAL_LIMIT_MS
func state_identity() -> Dictionary:
	var result := Proof.optics(game.world_environment.environment, game.sun)
	result.camera_origin = [lens.global_position.x, lens.global_position.y, lens.global_position.z]
	result.camera_basis = str(lens.global_basis)
	result.fov = lens.fov; result.near = lens.near; result.far = lens.far
	result.clock_seconds = game.clock_seconds
	result.scale = root.scaling_3d_scale
	result.sky_state = str(game.sky_material.get_shader_parameter("sky_state"))
	result.drift = str(game.sky_material.get_shader_parameter("drift"))
	return result
func retain_static_collision(node: Node) -> int:
	var count := 0
	if node is StaticBody3D:
		node.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		count = 1
	for child in node.get_children(): count += retain_static_collision(child)
	return count
func progress() -> void:
	# A killed/failed attempt still leaves all completed stages and actual samples.
	var value := {"status": "RUNNING_OR_INTERRUPTED_NOT_ACCEPTED", "checks": checks,
		"image_pairs": pairs, "pictures": pictures, "loading": loading,
		"files": files, "source_hashes": source_before, "asset_hashes": assets_before,
		"elapsed_wall_seconds": (Time.get_ticks_msec() - started) / 1000.0}
	FileAccess.open(output + "/progress.json", FileAccess.WRITE).store_string(JSON.stringify(value, "\t"))
func save_parameters() -> void:
	for key: String in Proof.SKY_PARAMETERS: saved_sky[key] = game.sky_material.get_shader_parameter(key)
	for key: String in Proof.WATER_PARAMETERS: saved_water[key] = game.water_material.get_shader_parameter(key)
func apply_variant(candidate: bool, state: Dictionary) -> void:
	game.sky_material.shader = CURRENT_SKY if candidate else original_sky
	game.water_material.shader = CURRENT_WATER if candidate else original_water
	for key: String in saved_sky: game.sky_material.set_shader_parameter(key, saved_sky[key])
	for key: String in saved_water: game.water_material.set_shader_parameter(key, saved_water[key])
	game.atmosphere.visible = candidate
	old.visible = not candidate
	var atmosphere: Node3D = game.atmosphere if candidate else old
	atmosphere.drift = base_drift
	atmosphere.drops_clock = base_drops
	atmosphere.apply(state, lens.global_position, 0.0, false)
	current_state = state.duplicate(true)
func prepare_climate(hour: float) -> Dictionary:
	game.climate.elapsed_seconds = (hour - Climate.START_HOUR) * 60.0
	game.clock_seconds = hour * 60.0
	game._update_climate(0.0)
	# Identical, static existing wave/cloud clocks for both optical variants.
	game.water_material.set_shader_parameter("clock_seconds", game.clock_seconds)
	base_drift = game.atmosphere.drift
	base_drops = game.atmosphere.drops_clock
	save_parameters()
	return Climate.sample(hour)
func settle_world(observer: Vector3, label: String) -> bool:
	Engine.time_scale = 1.0
	game.process_mode = Node.PROCESS_MODE_INHERIT
	game.player.global_position = observer
	game._update_rural_observers()
	RenderingServer.set_render_loop_enabled(false)
	var begin := Time.get_ticks_msec()
	var stable_since := 0
	var previous := ""
	var samples: Array[Dictionary] = []
	while Time.get_ticks_msec() - begin < 90000 and time_left():
		await process_frame
		var terrain: Dictionary = game.world_stream.diagnostics()
		var content: Dictionary = game.rural_world.diagnostics()
		var done: bool = terrain.backdrop_ready and not terrain.worker_active and not terrain.finalizing and terrain.queued_cells == 0 and terrain.queued_unloads == 0 and not content.decor_pending and content.sites_building.is_empty()
		var counts := str([terrain.resident_cells, content.decor_cells, content.sites_loaded, content.landmarks])
		if not done or counts != previous: stable_since = Time.get_ticks_msec()
		previous = counts
		if samples.is_empty() or Time.get_ticks_msec() - int(samples[-1].wall_ms) - begin >= 500:
			samples.append({"wall_ms": Time.get_ticks_msec() - begin, "ready": done, "stream": terrain, "content": content})
		if done and stable_since > 0 and Time.get_ticks_msec() - stable_since >= 1500:
			loading.append({"stage": label, "wall_ms": Time.get_ticks_msec() - begin, "samples": samples, "stream": terrain, "content": content})
			var retained := retain_static_collision(game)
			game.process_mode = Node.PROCESS_MODE_DISABLED
			Engine.time_scale = 0.0
			RenderingServer.set_render_loop_enabled(true)
			return check(label + " completes real terrain/decor before freezing the same scene", retained > 100, loading[-1])
	RenderingServer.set_render_loop_enabled(true)
	loading.append({"stage": label, "wall_ms": Time.get_ticks_msec() - begin, "samples": samples})
	return check(label + " completes real terrain/decor before freezing the same scene", false, loading[-1])
func photo(label: String) -> Dictionary:
	var begin := Time.get_ticks_msec()
	var previous := PackedByteArray()
	var stable := 0
	var observations: Array[Dictionary] = []
	var image: Image
	for i in MAX_DRAWS:
		await frames(1)
		image = root.get_texture().get_image()
		if image == null or image.is_empty(): break
		var bytes := image.get_data()
		var identical := not previous.is_empty() and bytes == previous
		stable = stable + 1 if identical else 0
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256); hash.update(bytes)
		observations.append({"draw": i + 1, "wall_ms": Time.get_ticks_msec() - begin,
			"pixel_sha256": hash.finish().hex_encode(), "unchanged": identical, "stable_streak": stable})
		previous = bytes
		if i + 1 >= MIN_DRAWS and stable >= STABLE_DRAWS: break
		if Time.get_ticks_msec() - begin >= PHOTO_LIMIT_MS or not time_left(): break
	var valid := image != null and not image.is_empty() and image.get_format() in [Image.FORMAT_RGB8, Image.FORMAT_RGBA8]
	var ready := valid and observations.size() >= MIN_DRAWS and stable >= STABLE_DRAWS and Time.get_ticks_msec() - begin <= PHOTO_LIMIT_MS and time_left()
	var settling := {"ready": ready, "observations": observations, "actual_draws": observations.size(),
		"stable_consecutive": stable, "minimum_draws": MIN_DRAWS, "required_stable": STABLE_DRAWS,
		"maximum_draws": MAX_DRAWS, "maximum_wall_ms": PHOTO_LIMIT_MS, "elapsed_wall_ms": Time.get_ticks_msec() - begin}
	check(label + " has the full stable actual-draw tail", ready, settling)
	if not valid: progress(); return {}
	var path := output + "/" + label + ".png"
	if not check(label + " saves original framebuffer pixels", image.save_png(path) == OK): progress(); return {}
	files.append(path)
	var row := Proof.stats()
	row.path = path; row.sha256 = FileAccess.get_sha256(path)
	row.image_size = [image.get_width(), image.get_height()]
	row.settling = settling
	row.optical = state_identity()
	row.weather_haze = str(game.sky_material.get_shader_parameter("weather_haze"))
	pictures.append(row); progress()
	return {"image": image, "row": row}
func actual_water_samples(before: Image, after: Image) -> Dictionary:
	var space := game.get_world_3d().direct_space_state
	var samples: Array[Dictionary] = []
	var bands := {"near_lt95": 0, "blend_95_150": 0, "blend_150_205": 0, "far_ge205": 0}
	for y in range(8, 712, 4):
		for x in range(16, 1264, 32):
			var pixel := Vector2(x, y)
			var eye := lens.project_ray_origin(pixel)
			var direction := lens.project_ray_normal(pixel)
			if direction.y >= -0.0001: continue
			var distance := -eye.y / direction.y
			if distance <= 0.0 or distance >= lens.far: continue
			var at := eye + direction * distance
			if absf(at.x) > 275 or at.z > 4.5 or at.z < -275 or Shore.height(at.x, at.z) > -0.05: continue
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at - direction * 0.03, 1)).is_empty(): continue
			var band := "near_lt95" if distance < 95.0 else ("blend_95_150" if distance < 150.0 else ("blend_150_205" if distance < 205.0 else "far_ge205"))
			bands[band] += 1
			var a := before.get_pixel(x, y); var b := after.get_pixel(x, y)
			samples.append({"pixel": [x, y], "plane_distance_m": distance, "band": band,
				"before_srgb": [a.r, a.g, a.b], "after_srgb": [b.r, b.g, b.b]})
	return {"bands": bands, "samples": samples,
		"scope": "Actual unobstructed rays to the unchanged lake at y=0; waves make this a distance witness, not exact fragment-depth reconstruction. Original near/blend/far pixels require seam inspection."}
func pair(label: String, hour: float, eye: Vector3, target: Vector3, clear_guard: bool, water_witness: bool = false) -> bool:
	lens.global_position = eye; lens.look_at(target); lens.make_current()
	var state := prepare_climate(hour)
	if clear_guard and not check(label + " is an actual clear Climate sample", state.fog == 0.0 and state.rain == 0.0, state): return false
	if label == "village-fog":
		if not check("village uses the recorded real hour14.65 fog0.37 state", absf(state.fog - 0.37) < 0.000001 and state.rain == 0.0 and absf(state.cloud - 0.80104076596914) < 0.000001, state): return false
	if label == "village-rain":
		if not check("rain case has real rain but zero mist", state.rain > 0.0 and state.fog == 0.0, state): return false
	# Warm both material pipelines; the measured photos still require all24
	# draws plus12 identical consecutive outputs. Never infer readiness by sleep.
	apply_variant(false, state); await frames(3)
	apply_variant(true, state); await frames(3)
	apply_variant(false, state)
	var identity := state_identity()
	var materials_before := [game.sky_material.get_instance_id(), game.water_material.get_instance_id()]
	var before := await photo(label + "-before")
	if before.is_empty() or not before.row.settling.ready: return false
	apply_variant(true, state)
	var after := await photo(label + "-after")
	if after.is_empty() or not after.row.settling.ready: return false
	var materials_after := [game.sky_material.get_instance_id(), game.water_material.get_instance_id()]
	var delta := Proof.image_difference(before.image, after.image)
	check(label + " preserves all geometry-fog light exposure and camera settings", identity == state_identity(), identity)
	check(label + " adds no actual draws or primitives", before.row.draw_calls == after.row.draw_calls and before.row.primitives == after.row.primitives, {"before": before.row, "after": after.row})
	check(label + " preserves textures and adds exactly the two pinned material UBO layouts", before.row.texture_bytes == after.row.texture_bytes and after.row.buffer_bytes - before.row.buffer_bytes == Proof.UNIFORM_BUFFER_BYTES.exact_delta and materials_before == materials_after and materials_before[0] != materials_before[1], {"before": before.row.texture_bytes, "after": after.row.texture_bytes, "buffer_before": before.row.buffer_bytes, "buffer_after": after.row.buffer_bytes, "uniform_buffer_bytes": Proof.UNIFORM_BUFFER_BYTES, "material_ids_before": materials_before, "material_ids_after": materials_after})
	if clear_guard:
		check(label + " is pixel-identical in clear weather", bool(delta.valid) and delta.maximum_channel_delta == 0, delta)
	else:
		check(label + " actually changes visible weather extinction", bool(delta.valid) and delta.changed_channels > 0, delta)
	var row := {"stage": label, "hour": hour, "climate": state, "clear_guard": clear_guard,
		"before": before.row, "after": after.row, "difference": delta, "optical": identity,
		"uniform_buffer_bytes": Proof.UNIFORM_BUFFER_BYTES, "material_ids_before": materials_before,
		"material_ids_after": materials_after}
	if water_witness:
		row.water = actual_water_samples(before.image, after.image)
		check(label + " observes actual unchanged lake surface rays", row.water.samples.size() > 100, row.water.bands)
		if label.begins_with("water-continuation"):
			check(label + " samples both sides of the real95-205m transition", row.water.bands.blend_95_150 > 0 and row.water.bands.blend_150_205 > 0 and row.water.bands.far_ge205 > 0, row.water.bands)
	pairs.append(row); progress()
	return true
func run() -> void:
	started = Time.get_ticks_msec(); root.size = Vector2i(1280, 720)
	output = Proof.output_directory()
	if output.is_empty(): quit(2); return
	DirAccess.make_dir_recursive_absolute(output)
	if FileAccess.file_exists(output + "/render.json") or FileAccess.file_exists(output + "/progress.json"):
		push_error("Refusing to overwrite an earlier weather-fog render attempt"); quit(2); return
	if not check("actual Mobile rendering is required", RenderingServer.get_current_rendering_method() == "mobile" and DisplayServer.get_name() != "headless", RenderingServer.get_video_adapter_name()): quit(2); return
	if not check("no MovieMaker or fixed-fps acceleration is used", OS.get_cmdline_args().find("--fixed-fps") < 0 and Engine.get_write_movie_path().is_empty()): quit(2); return
	source_before = Proof.hashes(Proof.SOURCES); assets_before = Proof.hashes(Proof.ASSETS)
	if not check("complete declared source/assets and immutable c670 reference exist", Proof.references_valid() and source_before.values().all(func(value): return str(value).length() == 64) and assets_before.values().all(func(value): return str(value).length() == 64)): await finish(); return
	original_sky = Proof.reference_shader("panorama"); original_water = Proof.reference_shader("water")
	game = Scene.instantiate(); game.inspection = true; root.add_child(game)
	game.settings.quality = 1; game.settings.adaptive = false; game.settings.fps = 0; game._apply_settings()
	game.frame_sampling_active = false; game.controls.hud_visible = false; game.set_process(false)
	game.player.enabled = false; game.player.visible = false; game.player.set_physics_process(false)
	game.rural_life.delivery.enabled = false
	lens = Camera3D.new(); lens.fov = 65.0; lens.near = 0.075; lens.far = 850.0; game.add_child(lens)
	old = Previous.new(); game.add_child(old)
	old.setup(game.world_environment.environment, game.sun, game.sky_material, game.water_material, game.terrain_material)
	old.visible = false
	var village_eye := Vector3(-250, Rural.height(-250, 760) + 1.62, 760)
	lens.global_position = village_eye; lens.look_at(Vector3(-250, 44, 945)); lens.make_current()
	if not await settle_world(Vector3(-250, Rural.height(-250, 760) + 0.05, 760), "village"): await finish(); return
	if not await pair("village-fog", 14.65, village_eye, Vector3(-250, 44, 945), false): await finish(); return
	var turned := village_eye + Basis(Vector3.UP, deg_to_rad(35.0)) * (Vector3(-250, 44, 945) - village_eye)
	if not await pair("village-fog-turn", 14.65, village_eye, turned, false): await finish(); return
	for row in [{"id": "village-clear-day", "hour": 9.0}, {"id": "village-clear-dusk", "hour": 18.5}, {"id": "village-clear-night", "hour": 22.6}]:
		if not await pair(row.id, row.hour, village_eye, Vector3(-250, 44, 945), true): await finish(); return
	if not await pair("village-rain", 12.5, village_eye, Vector3(-250, 44, 945), false): await finish(); return
	lens.global_position = Vector3(0, 2.1, 7); lens.look_at(Vector3(0, 0.6, -35))
	if not await settle_world(Vector3(0, Shore.height(0, 7) + 0.05, 7), "shore"): await finish(); return
	if not await pair("shore-fog", 14.65, Vector3(0, 2.1, 7), Vector3(0, 0.6, -35), false, true): await finish(); return
	if not await pair("shore-clear-day", 9.0, Vector3(0, 2.1, 7), Vector3(0, 0.6, -35), true, true): await finish(); return
	# Staged along-lake observer stays inside the real z=-24 world wall. The
	# 4.5m height resolves both transition bands on the unchanged4px ray grid.
	# Same actual raycast/mask, intervals and minimum count; no collider bypass.
	if not await pair("water-continuation-fog", 14.65, Vector3(-112, 4.5, -16), Vector3(110, 0, -16), false, true): await finish(); return
	if not await pair("water-continuation-clear", 9.0, Vector3(-112, 4.5, -16), Vector3(110, 0, -16), true, true): await finish(); return
	var observer := Calibration.new()
	calibration = await observer.run(self, game, apply_variant, check)
	await finish()
func finish() -> void:
	if finishing: return
	finishing = true
	RenderingServer.set_render_loop_enabled(true); Engine.time_scale = 1.0
	if is_instance_valid(game):
		var audio: Node = game.soundscape
		var begin := Time.get_ticks_msec(); var retiring: int = audio.shutdown()
		while not audio.playbacks_retired() and Time.get_ticks_msec() - begin < 1000: await frames(1)
		check("native audio playback ownership retires before shutdown", audio.playbacks_retired(), {"playbacks": retiring, "elapsed_ms": Time.get_ticks_msec() - begin, "soft_wait_not_a_hard_frame_bound": true})
	var unchanged := source_before == Proof.hashes(Proof.SOURCES) and assets_before == Proof.hashes(Proof.ASSETS)
	check("declared exact source and raw assets remain unchanged", unchanged)
	check("all ten real-scene matched pairs completed", pairs.size() == 10, pairs.size())
	check("independent calibration pixels were collected", calibration.get("complete", false), calibration.get("rows", []).size())
	check("whole actual-render attempt respects its wall bound", time_left(), Time.get_ticks_msec() - started)
	var passed := checks.all(func(row): return row.passed)
	var report := {"passed": passed, "checks": checks, "files": files, "image_pairs": pairs,
		"pictures": pictures, "loading": loading, "calibration": calibration,
		"source_hashes": source_before, "asset_hashes": assets_before, "source_unchanged": unchanged,
		"reference_commit": Proof.REFERENCE_COMMIT, "engine": Engine.get_version_info().string,
		"renderer": RenderingServer.get_current_rendering_method(), "display_server": DisplayServer.get_name(),
		"adapter": RenderingServer.get_video_adapter_name(), "resolution": [1280, 720],
		"elapsed_wall_seconds": (Time.get_ticks_msec() - started) / 1000.0,
		"visual_review_required": true, "visual_acceptance": null,
		"scope": "Exact c670 atmosphere/shared-source reference versus weather-only candidate. Actual full scene, real streaming, then disclosed frozen simulation/cameras/weather for image comparison. Original geometry fog is retained. Separate synthetic linear-output distance/color calibration must pass the independent Python verifier. Not an Android, active NPC, audio, physical A35 or steady performance proof."}
	FileAccess.open(output + "/render.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	if is_instance_valid(game): game.queue_free()
	for i in 12: await process_frame
	original_sky = null; original_water = null
	print("OROM_WEATHER_FOG_CAPTURE_OK" if passed else "OROM_WEATHER_FOG_CAPTURE_FAILED")
	quit(0 if passed else 1)
