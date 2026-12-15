extends RefCounted
## Exact-source support for the weather-only optical continuity observers.
const REFERENCE_COMMIT := "c670d0ac1ce588bbc58f3b82781f8aa2d5dd8158"
const FIXTURES := "res://qa/fixtures/weather_fog_c670/"
const SOURCES := [
	"game/main.gd", "game/atmosphere.gd", "game/climate.gd", "game/shore.gd",
	"game/world_stream.gd", "game/rural_world.gd", "game/rural_layout.gd",
	"game/audio_manager.gd", "shaders/lake_sky.gdshaderinc",
	"shaders/lake_motion.gdshaderinc", "shaders/shore.gdshaderinc",
	"shaders/panorama.gdshader", "shaders/water.gdshader", "shaders/terrain.gdshader",
	"shaders/rural_terrain.gdshader", "shaders/rain.gdshader",
	"qa/fixtures/weather_fog_c670/atmosphere.gd",
	"qa/fixtures/weather_fog_c670/lake_sky.gdshaderinc",
	"qa/fixtures/weather_fog_c670/panorama.gdshader",
	"qa/fixtures/weather_fog_c670/water.gdshader", "qa/fixtures/weather_fog_c670/source.json",
	"qa/weather_fog_quality_common.gd", "qa/weather_fog_quality_test.gd",
	"qa/weather_fog_quality_capture.gd", "qa/weather_fog_quality_calibration.gd",
	"tools/test_weather_fog_quality.py", "tools/night_sky_quality_probe.py"]
const ASSETS := ["assets/surfaces/cloud_field.png", "assets/surfaces/distant_ridges.png",
	"assets/visual/lighting.hdr", "assets/surfaces/coast_sand_02.jpg"]
const SKY_PARAMETERS := ["field", "ridges", "dir_to_sun", "sky_state", "drift", "mist", "light_probe"]
const WATER_PARAMETERS := ["field", "ridges", "dir_to_sun", "sky_state", "drift", "mist",
	"bed", "rain", "clock_seconds", "breeze", "impulse_0", "impulse_1", "impulse_2",
	"impulse_3", "impulse_4", "impulse_5", "impulse_6", "impulse_7"]
# Exact Godot4.6.3 declared-uniform layout, independently reconstructed from
# pinned shader bytes by the Python verifier. This is not an allocation tolerance.
# The new vec4 adds16B to sky; water also realigns rain/following impulse vec4s.
const UNIFORM_BUFFER_BYTES := {"panorama_before": 48, "panorama_after": 64,
	"water_before": 192, "water_after": 224, "exact_delta": 48}

static func output_directory() -> String:
	var attempt := "manual"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--weather-fog-attempt="):
			attempt = argument.trim_prefix("--weather-fog-attempt=")
	var pattern := RegEx.new()
	pattern.compile("^[a-z0-9][a-z0-9_-]{0,47}$")
	if pattern.search(attempt) == null:
		push_error("Invalid weather-fog evidence attempt name")
		return ""
	return "res://build/weather-fog/" + attempt

static func hashes(paths: Array) -> Dictionary:
	var result: Dictionary = {}
	for path: String in paths:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result

static func references_valid() -> bool:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + "source.json"))
	if not manifest is Dictionary or manifest.get("reference_commit", "") != REFERENCE_COMMIT:
		return false
	for source: String in manifest.source_files:
		var row: Dictionary = manifest.source_files[source]
		if FileAccess.get_sha256("res://" + str(row.fixture)) != str(row.sha256):
			return false
	return true

static func reference_shader(kind: String) -> Shader:
	assert(kind in ["panorama", "water"])
	var original := FileAccess.get_file_as_string(FIXTURES + kind + ".gdshader")
	assert(original.count("res://shaders/lake_sky.gdshaderinc") == 1)
	var shader := Shader.new()
	# The fixture remains byte-exact. Only its include URI is resolved to the
	# other byte-exact immutable file; no previous function is reconstructed.
	shader.code = original.replace("res://shaders/lake_sky.gdshaderinc", FIXTURES + "lake_sky.gdshaderinc")
	return shader

static func optics(env: Environment, sun: DirectionalLight3D) -> Dictionary:
	return {"fog_enabled": env.fog_enabled, "fog_density": env.fog_density,
		"fog_height": env.fog_height, "fog_height_density": env.fog_height_density,
		"fog_mode": env.fog_mode, "fog_aerial_perspective": env.fog_aerial_perspective,
		"fog_sun_scatter": env.fog_sun_scatter, "fog_sky_affect": env.fog_sky_affect,
		"fog_color": [env.fog_light_color.r, env.fog_light_color.g, env.fog_light_color.b],
		"fog_energy": env.fog_light_energy, "sun_transform": str(sun.global_transform),
		"sun_energy": sun.light_energy, "sun_color": str(sun.light_color),
		"sun_shadow": sun.shadow_enabled, "exposure": env.tonemap_exposure,
		"tonemap": env.tonemap_mode, "white": env.tonemap_white,
		"ambient_energy": env.ambient_light_energy, "ambient_color": str(env.ambient_light_color),
		"reflection_source": env.reflected_light_source}

static func stats() -> Dictionary:
	return {"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"texture_bytes": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
		"buffer_bytes": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),
		"video_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)}

static func image_difference(first: Image, second: Image) -> Dictionary:
	if first.get_size() != second.get_size() or first.get_format() != second.get_format():
		return {"valid": false}
	var a := first.get_data()
	var b := second.get_data()
	var largest := 0
	var changed := 0
	var total := 0.0
	for i in a.size():
		var delta := absi(int(a[i]) - int(b[i]))
		largest = maxi(largest, delta)
		total += delta
		if delta > 0: changed += 1
	return {"valid": true, "maximum_channel_delta": largest,
		"changed_channels": changed, "mean_channel_delta": total / maxf(a.size(), 1.0)}
