extends "res://qa/weather_fog_quality_capture.gd"
## Separate shader-cost witness. The original47/131 gates are not extended,
## replaced or timed by this observer. Cameras/frozen simulation are disclosed.
const Air = preload("res://qa/water_air_quality_common.gd")
const SAMPLE_FRAMES := 60
var passes: Array[Dictionary] = []
var common_haze := Vector4.ZERO
var reference: Shader

func time_left() -> bool:
	return Time.get_ticks_msec() - started < 300000
func progress() -> void:
	if output.is_empty(): return
	FileAccess.open(output + "/water-profile-progress.json", FileAccess.WRITE).store_string(JSON.stringify({
		"status": "RUNNING_OR_INTERRUPTED_NOT_ACCEPTED", "checks": checks,
		"passes": passes, "pictures": pictures, "loading": loading,
		"source_hashes": source_before, "asset_hashes": assets_before}, "\t"))
func use_water(candidate: bool) -> void:
	game.water_material.shader = CURRENT_WATER if candidate else reference
	for key: String in saved_water: game.water_material.set_shader_parameter(key, saved_water[key])
	game.water_material.set_shader_parameter("weather_haze", common_haze)
func measure(view: String, pass_index: int, candidate: bool) -> bool:
	use_water(candidate)
	var label := "%s-%d-%s" % [view, pass_index, "after" if candidate else "before"]
	var identity := state_identity()
	var material_id: int = game.water_material.get_instance_id()
	var picture := await photo("water-profile-" + label)
	if picture.is_empty() or not bool(picture.row.settling.ready): return false
	var start_us := Time.get_ticks_usec()
	var previous_us := start_us
	var start_draw := Engine.get_frames_drawn()
	var cap_before := Engine.max_fps
	var intervals: Array[int] = []
	var draw_counts: Array[int] = []
	var actual_caps: Array[int] = []
	var resources: Array[Dictionary] = []
	for i in SAMPLE_FRAMES:
		await frames(1)
		var now := Time.get_ticks_usec()
		intervals.append(now - previous_us); previous_us = now
		draw_counts.append(Engine.get_frames_drawn())
		actual_caps.append(Engine.max_fps)
		resources.append(Proof.stats())
		if not time_left(): break
	var complete := intervals.size() == SAMPLE_FRAMES and intervals.all(func(value): return value > 0)
	check(label + " records60 actual ordinary draw intervals", complete, {"frames": intervals.size(), "elapsed_us": previous_us - start_us})
	check(label + " remains explicitly uncapped throughout measurement", cap_before == 0 and Engine.max_fps == 0 and actual_caps.all(func(value): return value == 0))
	check(label + " keeps the exact scene optical and material identity", identity == state_identity() and material_id == game.water_material.get_instance_id() and game.water_material.get_shader_parameter("weather_haze") == common_haze)
	passes.append({"view": view, "pass": pass_index, "candidate": candidate,
		"photo": picture.row, "optical": identity, "material_id": material_id,
		"common_haze": [common_haze.x, common_haze.y, common_haze.z, common_haze.w],
		"sample_frames": intervals.size(), "frame_intervals_us": intervals,
		"start_us": start_us, "end_us": previous_us, "elapsed_us": previous_us - start_us,
		"draw_index_before": start_draw, "draw_indices": draw_counts,
		"engine_max_fps_before": cap_before, "engine_max_fps_after": Engine.max_fps, "engine_max_fps_samples": actual_caps,
		"resources": resources, "fixed_fps": false, "movie_path": Engine.get_write_movie_path()})
	progress()
	return complete and time_left()
func run() -> void:
	started = Time.get_ticks_msec(); root.size = Vector2i(1280, 720)
	output = Air.output_directory()
	if output.is_empty(): quit(2); return
	DirAccess.make_dir_recursive_absolute(output)
	if FileAccess.file_exists(output + "/water-profile.json") or FileAccess.file_exists(output + "/water-profile-progress.json"):
		push_error("Refusing to overwrite water profile evidence"); quit(2); return
	if not check("actual Mobile ordinary rendering is required", RenderingServer.get_current_rendering_method() == "mobile" and DisplayServer.get_name() != "headless" and Engine.get_write_movie_path().is_empty() and not OS.get_cmdline_args().has("--fixed-fps")): await finish(); return
	source_before = Air.hashes(); assets_before = Proof.hashes(Proof.ASSETS)
	if not check("all declared source and raw inputs exist", Air.source_pair().valid and source_before.values().all(func(value): return str(value).length() == 64) and assets_before.values().all(func(value): return str(value).length() == 64)): await finish(); return
	reference = Air.reference_water_shader()
	if not check("reference is the actual previous full water caller", reference != null and reference.code.sha256_text() == Air.BEFORE_SHA): await finish(); return
	game = Scene.instantiate(); game.inspection = true; root.add_child(game)
	game.settings.quality = 1; game.settings.adaptive = false; game.settings.fps = 0; game._apply_settings()
	# The shipping selector0 means30FPS. Only this disclosed shader experiment
	# overrides the real engine cap after applying the identical scene settings.
	Engine.max_fps = 0
	game.frame_sampling_active = false; game.controls.hud_visible = false; game.set_process(false)
	game.player.enabled = false; game.player.visible = false; game.player.set_physics_process(false)
	game.rural_life.delivery.enabled = false
	lens = Camera3D.new(); lens.fov = 65.0; lens.near = 0.075; lens.far = 850.0; game.add_child(lens)
	lens.global_position = Vector3(0, 2.1, 7); lens.look_at(Vector3(0, 0.6, -35)); lens.make_current()
	if not await settle_world(Vector3(0, Shore.height(0, 7) + 0.05, 7), "water-profile-shore"): await finish(); return
	check("frozen shader comparison is uncapped and excludes adaptive feedback", Engine.max_fps == 0 and not game.frame_sampling_active and not game.settings.adaptive)
	for view: Dictionary in [
		{"id": "shore-fog", "eye": Vector3(0, 2.1, 7), "target": Vector3(0, 0.6, -35)},
		{"id": "continuation-fog", "eye": Vector3(-112, 4.5, -16), "target": Vector3(110, 0, -16)}]:
		lens.global_position = view.eye; lens.look_at(view.target)
		var state := prepare_climate(14.65)
		check(str(view.id) + " uses actual climate fog0.37", absf(float(state.fog) - 0.37) < 0.000001 and float(state.rain) == 0.0)
		common_haze = game.water_material.get_shader_parameter("weather_haze")
		if not check(str(view.id) + " has identical nonzero actual sky/water haze", common_haze == game.sky_material.get_shader_parameter("weather_haze") and common_haze.w > 0.0): await finish(); return
		# Warm both compiled full water pipelines before any ABBA interval.
		for candidate: bool in [false, true]:
			use_water(candidate); await frames(24)
		for index in 4:
			if not await measure(str(view.id), index, index in [1, 2]): await finish(); return
	await finish()
func finish() -> void:
	if finishing: return
	finishing = true
	RenderingServer.set_render_loop_enabled(true); Engine.time_scale = 1.0
	if is_instance_valid(game):
		var audio: Node = game.soundscape
		var begin := Time.get_ticks_msec(); var retiring: int = audio.shutdown()
		while not audio.playbacks_retired() and Time.get_ticks_msec() - begin < 1000: await frames(1)
		check("native audio ownership retires before world teardown", audio.playbacks_retired(), {"playbacks": retiring, "elapsed_ms": Time.get_ticks_msec() - begin, "soft_wait_not_hard_frame_bound": true})
	var unchanged := source_before == Air.hashes() and assets_before == Proof.hashes(Proof.ASSETS)
	check("all declared source and prepared raw inputs remain unchanged", unchanged)
	check("both original water views complete the full60-frame ABBA", passes.size() == 8, passes.size())
	check("separate shader profile respects its300s wall bound", time_left(), Time.get_ticks_msec() - started)
	check("shader experiment remains explicitly uncapped at teardown", Engine.max_fps == 0, Engine.max_fps)
	var passed := checks.all(func(row): return row.passed)
	var result := {"passed": passed, "checks": checks, "passes": passes, "pictures": pictures, "loading": loading,
		"source_hashes": source_before, "asset_hashes": assets_before, "source_unchanged": unchanged,
		"before_water_sha256": Air.BEFORE_SHA, "after_water_sha256": Air.AFTER_SHA,
		"renderer": RenderingServer.get_current_rendering_method(), "display_server": DisplayServer.get_name(),
		"engine": Engine.get_version_info().string, "adapter": RenderingServer.get_video_adapter_name(),
		"resolution": [1280, 720], "elapsed_wall_seconds": (Time.get_ticks_msec() - started) / 1000.0,
		"engine_max_fps": Engine.max_fps,
		"scope": "Actual full main-scene Mobile ABBA of only previous versus corrected water air, same current sky/weather on both sides. Two staged existing shore/continuation cameras after real world loading; simulation frozen and inspection mode excludes active gameplay, persistence and audio. Raw actual60-frame intervals and counters are measured, never inferred from a cap. No invented timing pass threshold, physical A35 claim, or substitution for original47/131 and Night42/58 regressions."}
	FileAccess.open(output + "/water-profile.json", FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	if is_instance_valid(game): game.queue_free()
	game = null; reference = null
	for i in 12: await process_frame
	print("OROM_WATER_AIR_PROFILE_OK" if passed else "OROM_WATER_AIR_PROFILE_FAILED")
	quit(0 if passed else 1)
