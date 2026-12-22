extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game: Node3D = load("res://game/main.tscn").instantiate()
	game.inspection = true
	root.add_child(game)
	await process_frame
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await process_frame
	if not game.settings_panel.visible or game.yozgand_visit.start_button == null:
		quit(2)
		return
	var button: Button = game.yozgand_visit.start_button
	var center := button.get_global_rect().get_center()
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = center
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		Input.parse_input_event(click)
		Input.flush_buffered_events()
	for i in 330:
		if game.yozgand_visit.active(): break
		await process_frame
	if not game.yozgand_visit.active():
		quit(3)
		return
	for i in 20: await physics_frame
	var body: CharacterBody3D = game.yozgand_visit.visitor
	if not body.is_on_floor():
		quit(4)
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := OS.get_environment("OROM_VISIT_CAPTURE")
	var result := image.save_png(path)
	print("REAL_YOZGAND_ENTRY_CAPTURE ", result, " ", image.get_size(), " ", body.global_position)
	quit(0 if result == OK else 5)
