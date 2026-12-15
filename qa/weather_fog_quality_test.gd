extends SceneTree
## Native parity/privacy/resource contract; actual optical proof is a separate Mobile gate.
const Current = preload("res://game/atmosphere.gd")
const Previous = preload("res://qa/fixtures/weather_fog_c670/atmosphere.gd")
const Climate = preload("res://game/climate.gd")
const Proof = preload("res://qa/weather_fog_quality_common.gd")
var checks: Array[Dictionary] = []
var source_before: Dictionary
var container: Node3D
var output := ""

func _initialize() -> void: run.call_deferred()
func check(label: String, ok: bool, detail: Variant = "") -> bool:
	checks.append({"test": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))
	return ok
func apparatus(script: Script, previous: bool) -> Dictionary:
	var env := Environment.new()
	env.fog_enabled = true
	env.sky = Sky.new()
	var sun := DirectionalLight3D.new()
	container.add_child(sun)
	var sky := ShaderMaterial.new()
	sky.shader = Proof.reference_shader("panorama") if previous else load("res://shaders/panorama.gdshader")
	env.sky.sky_material = sky
	var water := ShaderMaterial.new()
	water.shader = Proof.reference_shader("water") if previous else load("res://shaders/water.gdshader")
	var earth := ShaderMaterial.new()
	earth.shader = load("res://shaders/terrain.gdshader")
	var atmosphere: Node3D = script.new()
	container.add_child(atmosphere)
	atmosphere.setup(env, sun, sky, water, earth)
	return {"env": env, "sun": sun, "sky": sky, "water": water, "earth": earth, "atmosphere": atmosphere}
func run() -> void:
	output = Proof.output_directory()
	if output.is_empty(): quit(2); return
	DirAccess.make_dir_recursive_absolute(output)
	if FileAccess.file_exists(output + "/native.json"):
		push_error("Refusing to overwrite prior weather-fog native evidence"); quit(2); return
	source_before = Proof.hashes(Proof.SOURCES)
	check("all declared source files are present", source_before.values().all(func(value): return str(value).length() == 64))
	check("all immutable c670 reference files retain their actual Git-source hashes", Proof.references_valid())
	container = Node3D.new(); root.add_child(container)
	var before := apparatus(Previous, true)
	var after := apparatus(Current, false)
	var cases := [{"id": "clear-day", "hour": 9.0}, {"id": "clear-dusk", "hour": 18.5},
		{"id": "clear-night", "hour": 22.6}, {"id": "actual-fog", "hour": 14.65},
		{"id": "actual-rain", "hour": 12.5}]
	for row in cases:
		var state := Climate.sample(row.hour)
		for eye in [Vector3(0, 2.1, 7), Vector3(-250, 35.62, 760)]:
			before.atmosphere.apply(state, eye, 0.0, false)
			after.atmosphere.apply(state, eye, 0.0, false)
			var a := Proof.optics(before.env, before.sun)
			var b := Proof.optics(after.env, after.sun)
			check(str(row.id) + " retains every geometry-fog/light/exposure setting at " + str(eye.z), a == b, b)
			var equal := true
			for key: String in Proof.SKY_PARAMETERS:
				equal = equal and before.sky.get_shader_parameter(key) == after.sky.get_shader_parameter(key)
			for key: String in Proof.WATER_PARAMETERS:
				equal = equal and before.water.get_shader_parameter(key) == after.water.get_shader_parameter(key)
			check(str(row.id) + " retains every existing sky/water input at " + str(eye.z), equal)
			var haze: Vector4 = after.sky.get_shader_parameter("weather_haze")
			check(str(row.id) + " supplies identical finite sky and actual water weather input", haze == after.water.get_shader_parameter("weather_haze") and is_finite(haze.x) and is_finite(haze.y) and is_finite(haze.z) and is_finite(haze.w) and haze.w >= 0.0 and haze.w <= 1.0, str(haze))
			if state.fog == 0.0 and state.rain == 0.0:
				check(str(row.id) + " has exactly zero additional clear-weather opacity", haze.w == 0.0, str(haze))
			else:
				check(str(row.id) + " actually attenuates the horizon without reducing geometry fog", haze.w > 0.0 and before.env.fog_density == after.env.fog_density)
	var original_nodes: int = after.atmosphere.get_child_count()
	var state := Climate.sample(9.0)
	var opacities: Array[float] = []
	for mist in [0.0, 0.0002, 0.0005, 0.001, 0.005, 0.02, 0.37]:
		state.fog = mist
		after.atmosphere.apply(state, Vector3(0, 2, 7), 0.0, false)
		opacities.append(after.sky.get_shader_parameter("weather_haze").w)
	var ordered := true
	for i in range(1, opacities.size()): ordered = ordered and opacities[i] > opacities[i - 1]
	check("weather fades continuously and monotonically without a visibility switch", ordered, opacities)
	after.env.fog_enabled = false
	after.atmosphere.apply(Climate.sample(14.65), Vector3.ZERO, 0.0, false)
	check("explicitly disabled Environment fog adds no hidden sky-only weather extinction", after.sky.get_shader_parameter("weather_haze").w == 0.0)
	after.env.fog_enabled = true
	after.atmosphere.apply(Climate.sample(9.0), Vector3.ZERO, 0.0, false)
	check("weather removal restores clear input and allocates no new scene child", after.sky.get_shader_parameter("weather_haze").w == 0.0 and after.atmosphere.get_child_count() == original_nodes)
	check("engine sky fog stays disabled to avoid double extinction", before.env.fog_sky_affect == 0.0 and after.env.fog_sky_affect == 0.0)
	check("declared reference and candidate sources remain unchanged", source_before == Proof.hashes(Proof.SOURCES))
	var passed := checks.all(func(row): return row.passed)
	var report := {"passed": passed, "checks": checks, "source_hashes": source_before,
		"source_unchanged": source_before == Proof.hashes(Proof.SOURCES), "reference_commit": Proof.REFERENCE_COMMIT,
		"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(),
		"scope": "Native state/resource parity only. Not a shader-render, color-distance, visual, timing, Android or physical-device proof."}
	FileAccess.open(output + "/native.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	container.queue_free()
	before.clear(); after.clear()
	for i in 5: await process_frame
	print("OROM_WEATHER_FOG_NATIVE_OK" if passed else "OROM_WEATHER_FOG_NATIVE_FAILED")
	quit(0 if passed else 1)
