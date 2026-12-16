extends SceneTree
## LR-042: compare *configuration* on prepared old and new sources. No display or GPU claims.
## Copy the same file into build/ of each prepared root and run
## godot --headless --audio-driver Dummy --path . --script res://build/lr042_visual.gd
const Scene = preload("res://game/main.tscn")
const INPUTS = [
	"game/main.gd", "game/player.gd", "game/climate.gd", "game/atmosphere.gd",
	"game/render_budget.gd", "shaders/lake_sky.gdshaderinc", "shaders/water.gdshader",
	"project.godot"
]
var game: Node3D
var errors: Array[String] = []
var haze_atlas: bool

func _initialize() -> void:
	run.call_deferred()

func details() -> Dictionary:
	var cam: Camera3D = game.camera
	var env: Environment = game.world_environment.environment
	var scale3: float = root.scaling_3d_scale
	var s: Vector2i = root.size
	var frame := {
		"surface": [s.x,s.y], "initial_scale": scale3,
		"estimated_3d": [int(s.x * scale3),int(s.y * scale3)],
		"quality": int(game.settings.quality), "adaptive": bool(game.settings.adaptive),
		"shadow_distance_m": game.sun.directional_shadow_max_distance,
		"msaa_mode": root.msaa_3d, "scaling_mode": root.scaling_3d_mode,
		"camera": {"position":str(cam.global_position),"direction":str(-cam.global_basis.z),
			"fov":cam.fov,"near":cam.near,"far":cam.far,"current":root.get_camera_3d()==cam},
		"fog_geometry_enabled": env.fog_enabled
	}
	return frame

func optics() -> Dictionary:
	var env: Environment = game.world_environment.environment
	var mist: float = game.sky_material.get_shader_parameter("mist")
	var water_mist: float = game.water_material.get_shader_parameter("mist")
	var rain: float = game.water_material.get_shader_parameter("rain")
	var alpha := mist
	var zenith := 0.0
	if haze_atlas:
		var haze: Vector4 = game.sky_material.get_shader_parameter("weather_haze")
		var reflection: Vector4 = game.water_material.get_shader_parameter("weather_haze")
		alpha = haze.w
		zenith = haze.w
		if not haze.is_equal_approx(reflection):
			errors.append("sky/reflection haze disagreement")
	if not is_equal_approx(mist, water_mist):
		errors.append("sky/reflection mist disagreement")
	return {
		"foreground_s":game.climate.elapsed_seconds, "hour":game.climate.conditions.hour,
		"mist":mist, "rain":rain, "geometry_fog_density":env.fog_density,
		"fog_sky_affect":env.fog_sky_affect, "horizon_blend_weight":alpha,
		"zenith_blend_weight":zenith, "description":game.climate.conditions.description
	}

func run() -> void:
	root.size=Vector2i(2340,1080)
	await process_frame
	var hashes := {}
	for path in INPUTS:
		if FileAccess.file_exists("res://"+path):
			hashes[path] = FileAccess.get_sha256("res://"+path)
	haze_atlas = FileAccess.get_file_as_string("res://shaders/lake_sky.gdshaderinc").contains("weather_haze")
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	# This sample precedes every frame. No saved preferences, movement, camera or weather changes.
	var startup := details()
	var weather := [optics()]
	if not startup.camera.current or startup.quality != 1 or not startup.adaptive:
		errors.append("unexpected default scene")
	if root.size != Vector2i(2340,1080):
		errors.append("requested and actual Godot window differ")
	game.set_process(false)
	for i in range(12):
		await physics_frame
		await process_frame
	var settled := details()
	for seconds in [6.0,12.0,18.0,48.0,258.0,387.0,864.0]:
		game.climate.elapsed_seconds = seconds
		game._update_climate(0.0)
		weather.append(optics())
	game._setting_changed(&"adaptive",false)
	var manual := details()
	game._setting_changed(&"quality",2)
	var high := details()
	game._setting_changed(&"quality",1)
	game._setting_changed(&"adaptive",true)
	var restored := details()
	root.size = Vector2i(1280,720)
	game._setting_changed(&"adaptive",true)
	var smaller := details()
	if not is_equal_approx(manual.initial_scale,0.85) or not is_equal_approx(high.initial_scale,1.0):
		errors.append("manual ceilings changed")
	if not is_equal_approx(smaller.initial_scale,0.85) or not is_equal_approx(startup.initial_scale,restored.initial_scale):
		errors.append("resolution/restore mismatch")
	var report := {"scope":"headless stock startup settings and sampled shader uniforms; no raster, no phone timing",
		"hashes":hashes, "engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),
		"startup":startup, "settled":settled, "weather":weather, "balanced_manual":manual, "high_manual":high,
		"restored":restored, "auto_small":smaller,"errors":errors}
	var out := FileAccess.open("res://build/lr042_visual.json",FileAccess.WRITE)
	out.store_string(JSON.stringify(report,"\t",true,true)+"\n")
	out.close()
	game.world_stream.shutdown()
	game.queue_free()
	for i in range(8):
		await process_frame
	print("LR042_VISUAL_OBSERVATION ",errors)
	quit(0 if errors.is_empty() else 1)
