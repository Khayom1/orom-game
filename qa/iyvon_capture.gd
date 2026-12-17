extends SceneTree
## Arranged inspection cameras in the actual Main scene. Rendering intervals
## include the desktop software driver and exclude gameplay while frozen.
const Scene = preload("res://game/main.tscn")
const Climate = preload("res://game/climate.gd")
const VIEWS = [
	["street", Vector3(-6.8,2.4,-17.3),Vector3(0,1.75,-5.8),9.3],
	["porch", Vector3(-4.85,1.6,-9.5),Vector3(-1.1,1.45,-5.4),9.3],
	["window", Vector3(2.4,1.68,-7.06),Vector3(.3,1.65,-5.15),9.3],
	["inside", Vector3(-3.8,1.65,-4.6),Vector3(1.1,1.05,-1.7),9.3],
	["angle", Vector3(12.3,5.6,-16.4),Vector3(0,1.55,-3.6),9.3],
	["rain", Vector3(-6.8,2.4,-17.3),Vector3(0,1.75,-5.8),12.55],
	["fog", Vector3(-6.8,2.4,-17.3),Vector3(0,1.75,-5.8),53.5],
	["night", Vector3(-5.9,1.72,-13.8),Vector3(-.7,1.75,-5.5),23.0],
	["lamp", Vector3(-3.8,1.65,-4.6),Vector3(1.1,1.05,-1.7),23.0],
]
var game: Node3D
var lens: Camera3D
var house: Node3D
var report := {}

func _initialize() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw

func settle() -> bool:
	game.player.global_position = house.to_global(Vector3(-3.6,.03,-9))
	game.player.reset_motion()
	game._update_rural_observers()
	RenderingServer.set_render_loop_enabled(false)
	var start := Time.get_ticks_msec()
	var quiet := start
	while Time.get_ticks_msec() - start < 90000:
		await process_frame
		var terrain: Dictionary = game.world_stream.diagnostics()
		var world: Dictionary = game.rural_world.diagnostics()
		if not terrain.backdrop_ready or terrain.worker_active or terrain.finalizing or terrain.queued_cells or terrain.queued_unloads or world.decor_pending or not world.sites_building.is_empty():
			quiet = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - quiet > 1500:
			report.load_ms = Time.get_ticks_msec() - start
			game.process_mode = Node.PROCESS_MODE_DISABLED
			Engine.time_scale = 0
			RenderingServer.set_render_loop_enabled(true)
			return true
	RenderingServer.set_render_loop_enabled(true)
	return false

func capture(view: Array) -> bool:
	var label: String = view[0]
	var hour: float = view[3]
	lens.global_position = house.to_global(view[1])
	lens.look_at(house.to_global(view[2]))
	lens.make_current()
	game.climate.elapsed_seconds = (hour - Climate.START_HOUR)*60
	game.clock_seconds = hour*60
	game._update_climate(0)
	game.settlement.set_observer(lens.global_position)
	game.settlement._process(.3)
	game.atmosphere.apply(Climate.sample(hour),lens.global_position,0,false)
	await frames(14)
	var path := "res://build/home-" + label + ".png"
	var photo := root.get_texture().get_image()
	if photo == null or photo.is_empty() or photo.save_png(path) != OK:
		return false
	var intervals := []
	var previous := Time.get_ticks_usec()
	if label in ["street","fog","inside"]:
		for i in 32:
			await frames(1)
			var now := Time.get_ticks_usec()
			intervals.append((now - previous)/1000.0)
			previous = now
	report.views[label] = {
		"hour":hour, "eye":lens.global_position, "target":house.to_global(view[2]),
		"image_sha256":FileAccess.get_sha256(path), "intervals_ms":intervals,
		"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),
	}
	print("OROM_HOME_VIEW ",label)
	return true

func run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.size = Vector2i(960,540)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.settings.quality = 1
	game.settings.adaptive = false
	game.settings.fps = 0
	game._apply_settings()
	game.controls.hud_visible = false
	game.frame_sampling_active = false
	game.player.visible = false
	game.player.set_physics_process(false)
	house = game.settlement.buildings[0]
	lens = Camera3D.new()
	lens.fov = 58
	lens.near = .075
	lens.far = 640
	game.add_child(lens)
	lens.make_current()
	report = {"engine":Engine.get_version_info().string, "adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(), "views":{}, "home":house.name,
		"bake_sha256":FileAccess.get_sha256("res://assets/rural/baked/manifest.json"),
		"settlement_sha256":FileAccess.get_sha256("res://game/settlement.gd")}
	var ok := await settle()
	var view_filter := OS.get_cmdline_user_args()
	if ok:
		for view in VIEWS:
			if not view_filter.is_empty() and not view_filter.has(str(view[0])):
				continue
			if not await capture(view):
				ok = false
				break
	ok = ok and not report.views.is_empty()
	Engine.time_scale = 1
	game.queue_free()
	await frames(4)
	if ok:
		var file := FileAccess.open("res://build/home-render.json",FileAccess.WRITE)
		file.store_string(JSON.stringify(report,"\t")+"\n")
		file.close()
		print("OROM_HOME_RENDER_OK")
	quit(0 if ok else 1)
