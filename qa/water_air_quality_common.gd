extends RefCounted
## Source-bound support for the separate water-to-eye optical witness.
const BEFORE_SHA := "920863e89024aca4b34e1d30e51307053036f5c3849d84540a71889d06149c3b"
const AFTER_SHA := "b41544b21d79e32f93c811703aec39e213bfb0b3e1d0e8c913eea5ad80f150fd"
const BEFORE_BLOCK := "    float air = 1.0 - exp(-distance_to_eye * (0.0018 + mist * 0.061 + rain * 0.011));\n    color = mix(color, lake_horizon() * 0.79, air);\n"
const AFTER_BLOCK := "    // Clear weather retains the original operation order and skips all\n    // weather blending. Both controls are constant across the water draw.\n    if (mist == 0.0 && rain == 0.0) {\n        float air = 1.0 - exp(-distance_to_eye * (0.0018 + mist * 0.061 + rain * 0.011));\n        color = mix(color, lake_horizon() * 0.79, air);\n    } else {\n        float clear_air = 1.0 - exp(-distance_to_eye * 0.0018);\n        color = mix(color, lake_horizon() * 0.79, clear_air);\n        if (weather_haze.a > 0.0) {\n            float weather_extinction = max(0.0, mist * 0.071 + rain * 0.012);\n            float weather_air = 1.0 - exp(-distance_to_eye * weather_extinction);\n            color = mix(color, weather_haze.rgb, weather_air);\n        }\n    }\n"
const COLORS := [Vector3(0.04, 0.08, 0.12), Vector3(0.40, 0.50, 0.65)]
const HORIZON := Vector3(0.30, 0.45, 0.60)
const HAZE := Vector3(0.20, 0.25, 0.30)
const DISTANCES := [25.0, 95.0, 150.0, 205.0]
const CASES := [
	{"id": "reference-clear", "candidate": false, "mist": 0.0, "rain": 0.0, "alpha": 0.0},
	{"id": "candidate-clear", "candidate": true, "mist": 0.0, "rain": 0.0, "alpha": 0.0},
	{"id": "mist-thin", "candidate": true, "mist": 0.002, "rain": 0.0, "alpha": 1.0},
	{"id": "mist-dense", "candidate": true, "mist": 0.37, "rain": 0.0, "alpha": 1.0},
	{"id": "rain", "candidate": true, "mist": 0.0, "rain": 0.02, "alpha": 1.0},
	{"id": "disabled", "candidate": true, "mist": 0.37, "rain": 0.02, "alpha": 0.0},
	{"id": "alpha-tiny", "candidate": true, "mist": 0.002, "rain": 0.0, "alpha": 0.0001},
	{"id": "clear-return", "candidate": true, "mist": 0.0, "rain": 0.0, "alpha": 0.0}]
const SOURCES := ["shaders/water.gdshader", "shaders/lake_sky.gdshaderinc",
	"shaders/shore.gdshaderinc", "shaders/lake_motion.gdshaderinc", "game/atmosphere.gd",
	"game/climate.gd", "game/main.gd", "game/shore.gd", "game/world_stream.gd",
	"qa/fixtures/weather_fog_c670/water.gdshader", "qa/fixtures/weather_fog_c670/source.json",
	"qa/water_air_quality_common.gd", "qa/water_air_quality_calibration.gd", "qa/water_air_quality_profile.gd",
	"qa/weather_fog_quality_capture.gd", "qa/weather_fog_quality_common.gd",
	"tools/test_water_air_quality.py", "tools/test_weather_fog_quality.py",
	"tools/night_sky_quality_probe.py", "tests/test_water_air_quality.py"]

static func output_directory() -> String:
	var attempt := "manual"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--water-air-attempt="): attempt = argument.trim_prefix("--water-air-attempt=")
	var regex := RegEx.new()
	regex.compile("^[a-z0-9][a-z0-9_-]{0,47}$")
	return "res://build/water-air/" + attempt if regex.search(attempt) != null else ""

static func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCES: result[path] = FileAccess.get_sha256("res://" + path)
	return result

static func source_pair() -> Dictionary:
	var before := FileAccess.get_file_as_string("res://qa/fixtures/weather_fog_c670/water.gdshader")
	var after := FileAccess.get_file_as_string("res://shaders/water.gdshader")
	if before.sha256_text() != BEFORE_SHA or after.sha256_text() != AFTER_SHA:
		return {"valid": false, "reason": "Unknown water caller identity"}
	if before.count(BEFORE_BLOCK) != 1 or after.count(AFTER_BLOCK) != 1 or after.contains(BEFORE_BLOCK):
		return {"valid": false, "reason": "Missing or duplicate exact air term"}
	if after.replace(AFTER_BLOCK, BEFORE_BLOCK) != before:
		return {"valid": false, "reason": "Unrelated water source changed"}
	return {"valid": true, "before": before, "after": after,
		"before_sha256": BEFORE_SHA, "after_sha256": AFTER_SHA,
		"before_block_sha256": BEFORE_BLOCK.sha256_text(), "after_block_sha256": AFTER_BLOCK.sha256_text()}

static func calibration_shader(candidate: bool) -> Shader:
	var pair := source_pair()
	if not bool(pair.valid): return null
	var block: String = AFTER_BLOCK if candidate else BEFORE_BLOCK
	var shader := Shader.new()
	# The synthetic two-color card supplies known incident radiance and a real
	# surface-to-eye distance. Only the hash-checked production air term is
	# inserted verbatim; independent Python arithmetic predicts its PNG output.
	shader.code = "shader_type spatial;\nrender_mode unshaded,cull_disabled,fog_disabled;\nuniform vec3 probe_color;\nuniform vec3 known_horizon;\nuniform vec4 weather_haze;\nuniform float mist;\nuniform float rain;\nvarying vec3 world_pos;\nvec3 lake_horizon(){return known_horizon;}\nvoid vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}\nvoid fragment(){\n    vec3 color=probe_color;\n    float distance_to_eye=length(CAMERA_POSITION_WORLD-world_pos);\n" + block + "    ALBEDO=color;\n}\n"
	return shader

static func reference_water_shader() -> Shader:
	var pair := source_pair()
	if not bool(pair.valid): return null
	var shader := Shader.new()
	# This is the exact water caller present in20b, with the same CURRENT
	# shared sky include as the candidate. Only surface air differs in ABBA.
	shader.code = str(pair.before)
	return shader
