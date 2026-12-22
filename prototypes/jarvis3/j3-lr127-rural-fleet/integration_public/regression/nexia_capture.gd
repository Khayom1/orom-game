extends SceneTree
## Matched original yard HUD captures under real W/E/Tab input events.
const Demo := preload("res://runtime/stage/driver_demo.tscn")
var game: Node3D

func _initialize() -> void:
	run.call_deferred()

func send_key(code: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: int) -> void:
	send_key(code,true)
	for i in 4:
		await physics_frame
	send_key(code,false)
	for i in 4:
		await physics_frame

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or DisplayServer.get_name()=="headless" or Engine.physics_ticks_per_second!=60:
		quit(2)
		return
	root.size = Vector2i(1152,648)
	game = Demo.instantiate()
	root.add_child(game)
	RenderingServer.set_render_loop_enabled(false)
	for i in 145:
		await physics_frame
	for i in 7:
		await tap(KEY_TAB)
	for i in 70:
		await physics_frame
	await tap(KEY_E)
	var car: RigidBody3D = game.cars[game.index]
	if car.model_key != "daewoo_nexia" or game.seat.occupied() != car:
		quit(2)
		return
	var report := {"manifest":FileAccess.get_sha256("res://integration-manifest.json"),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"views":{}}
	send_key(KEY_W,true)
	for tick in range(1,601):
		if tick == 361:
			send_key(KEY_W,false)
			send_key(KEY_SPACE,true)
		await physics_frame
		if tick in [155,185,360,600]:
			RenderingServer.set_render_loop_enabled(true)
			await RenderingServer.frame_post_draw
			var o: Dictionary = game.adapter.observe(car)
			var fn := args[0].path_join("nexia-%03d.png" % tick)
			var img := root.get_texture().get_image()
			if img == null or img.is_empty() or img.save_png(fn)!=OK or not o.hold.is_empty():
				quit(1)
				return
			report.views[str(tick)] = {"sha256":FileAccess.get_sha256(fn),"gear":o.gear,"kmh":o.forward_speed_m_s*3.6,"rpm":o.engine_rpm,"sample":o.sample,"hud":game.hud.text}
			RenderingServer.set_render_loop_enabled(false)
	send_key(KEY_SPACE,false)
	RenderingServer.set_render_loop_enabled(true)
	var file := FileAccess.open(args[0].path_join("nexia.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t")+"\n")
	file.close()
	game.queue_free()
	await process_frame
	await process_frame
	quit(0)
