extends SceneTree
## Capture the playable coast under the same four clock presets.
## Pass an existing output directory after Godot's -- separator.

const Coast = preload("res://game/main.tscn")
const PRESETS := {"clear": 8.5, "rain": 12.54, "night": 22.6, "fog": 53.68}
var game: Node3D

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var output := args[0]
	seed(49152)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(640, 360)
	game = Coast.instantiate()
	game.inspection = true
	root.add_child(game)
	game.settings.quality = 1
	game.settings.adaptive = false
	game.settings.fps = 0
	game._apply_settings()
	game.set_process(false)
	game.controls.hud_visible = false
	game.player.global_position = Vector3(0, game._shore_height(0, 7) + .06, 7)
	game.player.yaw = -.41
	game.player.pitch = -.108
	for tick in 12:
		await physics_frame
	game.player.set_physics_process(false)
	paused = true
	var report := {
		"engine": Engine.get_version_info().string,
		"adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"size": [root.size.x, root.size.y],
		"cases": {},
	}
	for name: String in PRESETS:
		var hour: float = PRESETS[name]
		game.climate.elapsed_seconds = (hour - game.Climate.START_HOUR) * 60.0
		game.clock_seconds = hour * 60.0
		game.water_material.set_shader_parameter("clock_seconds", game.clock_seconds)
		game._update_climate(0.0)
		for frame in 5:
			await draw_frame()
		var image := root.get_texture().get_image()
		if image == null or image.save_png(output.path_join(name + ".png")) != OK:
			push_error("Could not capture " + name)
			quit(2)
			return
		var previous := Time.get_ticks_usec()
		var intervals: Array[float] = []
		for frame in 12:
			await draw_frame()
			var now := Time.get_ticks_usec()
			intervals.append(float(now - previous) / 1000.0)
			previous = now
		var state: Dictionary = game.climate.conditions
		report.cases[name] = {"interval_ms": intervals, "rain": state.rain, "fog": state.fog}
		print("OROM_COAST_CAPTURE ", name, " ", state.rain, " ", state.fog)
	var out := FileAccess.open(output.path_join("replay.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(report, "\t"))
	out.close()
	paused = false
	game.soundscape.shutdown()
	for frame in 8:
		if game.soundscape.playbacks_retired():
			break
		await process_frame
	game.queue_free()
	await process_frame
	await process_frame
	print("OROM_COAST_REPLAY_OK")
	quit()

func draw_frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw
