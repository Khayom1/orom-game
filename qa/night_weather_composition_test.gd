extends SceneTree
## Native exact-source composition and real ShaderMaterial parameter tests.
## No scene rendering, optical/visual approval or device-performance claim.
const Proof = preload("res://qa/night_weather_composition.gd")
const SOURCES := ["qa/night_weather_composition.gd", "qa/night_weather_composition_test.gd",
	"qa/night_sky_quality_capture.gd", "qa/night_sky_quality_deband_capture.gd",
	"qa/night_sky_quality_before.gdshaderinc", "qa/night_sky_quality_stars_only.gdshaderinc",
	"qa/fixtures/weather_fog_c670/lake_sky.gdshaderinc", "shaders/lake_sky.gdshaderinc",
	"shaders/panorama.gdshader", "shaders/water.gdshader"]
var checks: Array[Dictionary] = []
var source_before: Dictionary = {}

func _initialize() -> void: run.call_deferred()
func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCES: result[path] = FileAccess.get_sha256("res://" + path)
	return result
func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))
func run() -> void:
	source_before = hashes()
	var current := FileAccess.get_file_as_string("res://shaders/lake_sky.gdshaderinc")
	var prior := FileAccess.get_file_as_string("res://qa/fixtures/weather_fog_c670/lake_sky.gdshaderinc")
	var refs := ["res://qa/night_sky_quality_before.gdshaderinc", "res://qa/night_sky_quality_stars_only.gdshaderinc"]
	var compositions: Array[Dictionary] = []
	for path: String in refs:
		var raw := FileAccess.get_file_as_string(path)
		var expected := FileAccess.get_sha256(path)
		var composed := Proof.compose(raw, current, expected)
		check(path + " preserves the exact raw reference and composes only authorized weather", bool(composed.valid) and composed.active and composed.reference_sha256 == expected, Proof.metadata(composed))
		if not composed.valid: continue
		compositions.append(composed)
		check(path + " reverses to every original byte", str(composed.include_code).replace(Proof.UNIFORM, "").replace(Proof.NEW_RETURN, Proof.OLD_RETURN) == raw)
		check(path + " matches the complete predeclared composed include digest", composed.compiled_include_sha256 == Proof.REFERENCES[expected])
		check(path + " exposes hashes but never writes an altered reference file", not Proof.metadata(composed).has("include_code") and FileAccess.get_file_as_string(path) == raw)
		var legacy := Proof.compose(raw, prior, expected)
		check(path + " keeps original c670 night-only regression bytes uncomposed", legacy.valid and not legacy.active and legacy.include_code == raw)
		check(path + " rejects modified reference bytes even with an original claimed hash", not Proof.compose(raw + "\n", current, expected).valid)
		check(path + " rejects a missing original mix", not Proof.compose(raw.replace(Proof.OLD_RETURN, ""), current, expected).valid)
		check(path + " rejects duplicate original mix", not Proof.compose(raw.replace(Proof.OLD_RETURN, Proof.OLD_RETURN + Proof.OLD_RETURN), current, expected).valid)
		check(path + " rejects double composition", not Proof.compose(composed.include_code, current, expected).valid)
	var original := FileAccess.get_file_as_string(refs[0])
	var original_sha := FileAccess.get_sha256(refs[0])
	for row in [
		{"id": "unknown current byte", "source": current + "\n// unreviewed\n"},
		{"id": "missing uniform", "source": current.replace(Proof.UNIFORM, "")},
		{"id": "duplicate uniform", "source": current.replace(Proof.UNIFORM, Proof.UNIFORM + Proof.UNIFORM)},
		{"id": "missing final mix", "source": current.replace(Proof.NEW_RETURN, "")},
		{"id": "duplicate final mix", "source": current.replace(Proof.NEW_RETURN, Proof.NEW_RETURN + Proof.NEW_RETURN)},
		{"id": "changed default", "source": current.replace("weather_haze = vec4(0.0)", "weather_haze = vec4(0.1)")},
		{"id": "unrelated star change", "source": current.replace("NIGHT_STAR_GRID = 128.0", "NIGHT_STAR_GRID = 64.0")}]:
		check("rejects " + str(row.id) + " before constructing a shader", row.source != current and not Proof.compose(original, row.source, original_sha).valid)
	check("rejects an unknown original reference identity", not Proof.compose(original, current, "0".repeat(64)).valid)
	if not compositions.is_empty():
		var composition := compositions[0]
		var sky_caller := FileAccess.get_file_as_string("res://shaders/panorama.gdshader")
		var water_caller := FileAccess.get_file_as_string("res://shaders/water.gdshader")
		check("rejects missing include site instead of silently rendering another source", Proof.reference_shader(sky_caller.replace(Proof.INCLUDE, ""), composition) == null)
		check("rejects duplicate include site", Proof.reference_shader(sky_caller + Proof.INCLUDE, composition) == null)
		var tampered := composition.duplicate(true)
		tampered.include_code += "\n"
		check("rejects a post-validation include mutation", Proof.reference_shader(sky_caller, tampered) == null)
		var sky := ShaderMaterial.new()
		var water := ShaderMaterial.new()
		sky.shader = Proof.reference_shader(sky_caller, composition)
		water.shader = Proof.reference_shader(water_caller, composition)
		var expected := Vector4(0.013, 0.027, 0.051, 0.999915)
		var contract := Proof.validate_optics(expected, expected, expected)
		var restored := Proof.restore(sky, water, contract)
		check("actual reference sky and water materials retain identical nonzero weather", restored.valid and restored.value == expected and Proof.observe(sky, water, true).valid)
		sky.shader = load("res://shaders/panorama.gdshader")
		water.shader = load("res://shaders/water.gdshader")
		restored = Proof.restore(sky, water, contract)
		check("switching to actual candidate shaders restores the same recorded optical input", restored.valid and restored.value == expected and restored.rgba == contract.rgba)
		water.set_shader_parameter("weather_haze", Vector4(0.013, 0.027, 0.051, 0.0))
		check("an accidentally lost water opacity is rejected", not Proof.observe(sky, water, true).valid)
		var clear := Proof.validate_optics(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO)
		check("both materials return to exactly zero clear-weather input", Proof.restore(sky, water, clear).valid and sky.get_shader_parameter("weather_haze") == Vector4.ZERO and water.get_shader_parameter("weather_haze") == Vector4.ZERO)
		check("missing or invalid captured contract cannot silently reset weather", not Proof.restore(sky, water, {}).valid and not Proof.restore(sky, water, {"valid": true, "active": true}).valid)
		sky.shader = null; water.shader = null
	for row in [
		{"id": "missing uniform", "sky": null, "water": Vector4.ZERO, "expected": Vector4.ZERO},
		{"id": "wrong uniform type", "sky": Vector3.ZERO, "water": Vector4.ZERO, "expected": Vector4.ZERO},
		{"id": "nonfinite channel", "sky": Vector4(NAN, 0, 0, 0), "water": Vector4.ZERO, "expected": Vector4.ZERO},
		{"id": "negative radiance", "sky": Vector4(-0.1, 0, 0, 0), "water": Vector4.ZERO, "expected": Vector4.ZERO},
		{"id": "opacity outside range", "sky": Vector4(0, 0, 0, 1.1), "water": Vector4.ZERO, "expected": Vector4.ZERO},
		{"id": "sky-water mismatch", "sky": Vector4.ZERO, "water": Vector4.ONE, "expected": Vector4.ZERO},
		{"id": "common wrong value", "sky": Vector4.ONE, "water": Vector4.ONE, "expected": Vector4.ZERO}]:
		check("optical parity rejects " + str(row.id), not Proof.validate_optics(row.sky, row.water, row.expected).valid)
	check("all raw references helper and comparison sources remain unchanged", source_before == hashes())
	var passed := checks.all(func(row): return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/night-weather-composition.json", FileAccess.WRITE).store_string(JSON.stringify({"passed": passed, "checks": checks,
		"source_hashes": source_before, "source_unchanged": source_before == hashes(),
		"engine": Engine.get_version_info().string,
		"scope": "Native exact-source composition and real material uniform lifecycle only. Not a rendered weather/night comparison or visual acceptance."}, "\t"))
	compositions.clear()
	for i in 4: await process_frame
	print("OROM_NIGHT_WEATHER_COMPOSITION_OK" if passed else "OROM_NIGHT_WEATHER_COMPOSITION_FAILED")
	quit(0 if passed else 1)
