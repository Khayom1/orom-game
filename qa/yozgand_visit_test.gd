extends SceneTree
## Exercise the actual main scene and settings menu. The flat fixture only
## proves input, lifetime and save isolation; production scenery is a separate
## native smoke test with the actual Village map.
var failures := 0
var checks := 0
var game: Node3D
const FIXTURE := "res://qa/fixtures/yozgand/flat_fixture.tscn"

func _initialize() -> void:
	_run.call_deferred()

func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)

func _wait(n: int) -> void:
	for i in n: await physics_frame

func _until_active(visit: CanvasLayer) -> bool:
	for i in 240:
		if visit.active(): return true
		await process_frame
	return false

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _mouse_button(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://game/main.tscn").instantiate()
	game.inspection = true
	root.add_child(game)
	await _wait(20)
	var visit: CanvasLayer = game.yozgand_visit
	var actual := "--actual" in OS.get_cmdline_user_args()
	if not actual: visit.show_scene = FIXTURE
	var high_art := actual and "--high-art" in OS.get_cmdline_user_args()
	var original_scale:float=root.scaling_3d_scale
	var original_msaa:int=root.msaa_3d
	if high_art: game.settings.quality=2
	var original_mode := game.process_mode
	var player: CharacterBody3D = game.player
	var initial_position := player.position
	var save_count: int = game.world_save.saves
	if visit.start_button == null:
		_check("entry is offered when world is packaged", false)
		quit(1)
		return
	_check("startup does not instantiate village", not visit.active() and game.visible and game.process_mode == original_mode)
	_check("test does not use real checkpoint", not game.world_save.enabled)
	_key(KEY_ESCAPE, true); _key(KEY_ESCAPE, false)
	await _wait(2)
	_check("stock settings opened via Escape", game.settings_panel.is_visible_in_tree())
	game.products.lan.state = "hosting"
	visit.start_button.pressed.emit()
	_check("host session rejected before village load", not visit.active() and not visit.busy)
	game.products.lan.state = "connecting"
	visit.start_button.pressed.emit()
	_check("LAN connection in progress rejected", not visit.active() and not visit.busy)
	game.products.lan.state = "offline"
	game.device_benchmark.recording = true
	visit.start_button.pressed.emit()
	_check("active performance benchmark rejected", not visit.active() and not visit.busy)
	game.device_benchmark.recording = false
	game.world_save._pending = {"temporary_test": true}
	visit.start_button.pressed.emit()
	_check("pending checkpoint restore rejected", not visit.active() and not visit.busy)
	game.world_save._pending.clear()
	var button: Button = visit.start_button
	var button_center := button.get_global_rect().get_center()
	_mouse_button(button_center, true); _mouse_button(button_center, false)
	var opened := await _until_active(visit)
	_check("stock settings GUI click opens visit", opened)
	if not opened:
		quit(1)
		return
	if high_art:
		_check("stock High preset resolves visit at native scale",is_equal_approx(visit.viewport.scaling_3d_scale,1.0))
		_check("High visit opts into 4x geometry antialiasing and 8x anisotropy",
			visit.viewport.msaa_3d==Viewport.MSAA_4X and visit.viewport.anisotropic_filtering_level==Viewport.ANISOTROPY_8X)
		_check("visit quality does not modify the main viewport",is_equal_approx(root.scaling_3d_scale,original_scale) and root.msaa_3d==original_msaa)
	var paused_clock: float = game.clock_seconds
	await _wait(24)
	var body: CharacterBody3D = visit.visitor
	_check("visit uses different viewport, world and camera", body.get_world_3d() != player.get_world_3d() and body.get_viewport() == visit.viewport and visit.viewport.get_camera_3d() == body.camera)
	_check("main branch is not processing while visit is", game.process_mode == Node.PROCESS_MODE_DISABLED and not game.visible and body.can_process() and body.is_visible_in_tree())
	var marker := visit.world.get_node("VisitSpawn") as Marker3D
	var delta_from_marker := body.global_position - marker.global_position
	_check("private-world player stands on authored ground near the placed marker", body.is_on_floor() and delta_from_marker.length() < .6)
	_check("main clock remains frozen during visit", game.clock_seconds == paused_clock)
	_check("stock player coordinates/checkpoint remain unchanged", player.position.is_equal_approx(initial_position) and game.world_save.saves == save_count)

	var body_start := body.position
	var forward := Basis(Vector3.UP, body.yaw) * Vector3.FORWARD
	var right := Basis(Vector3.UP, body.yaw) * Vector3.RIGHT
	_key(KEY_W, true)
	await _wait(24)
	_key(KEY_W, false)
	await _wait(6)
	_check("W moves the stock visitor through its own scene", (body.position - body_start).dot(forward) > .5)
	var surface_scale := Vector2(root.size) / Vector2(visit.viewport.size)
	var start: Vector2 = visit.visit_controls.stick_rest() * surface_scale
	body_start = body.position
	_touch(4, start, true)
	_drag(4, start + Vector2(97, 0))
	await _wait(26)
	_touch(4, start + Vector2(97, 0), false)
	await _wait(8)
	_check("real touch/drag moves and release clears visitor joystick", (body.position - body_start).dot(right) > .5 and visit.visit_controls.movement_finger == -1)
	_key(KEY_C, true); _key(KEY_C, false)
	await _wait(5)
	_check("stock camera toggle works inside visit", body.first_person)
	var jump_from := body.position.y
	_key(KEY_SPACE, true); _key(KEY_SPACE, false)
	await _wait(12)
	_check("stock jump works inside visit", body.position.y > jump_from + .35 and body.jump_count > 0)

	_check("play starts without a text overlay or options panel", visit.menu_button.visible and not visit.options_panel.visible and not visit.back_button.is_visible_in_tree())
	var option_point: Vector2 = visit.menu_button.get_global_rect().get_center()
	_touch(4, option_point, true); _touch(4, option_point, false)
	await _wait(8)
	_check("one small menu button reveals return and pauses touch controls", visit.options_panel.visible and visit.visit_controls.menu_open and visit.back_button.is_visible_in_tree())
	var return_point: Vector2 = visit.back_button.get_global_rect().get_center()
	_touch(5, return_point, true); _touch(5, return_point, false)
	await _wait(12)
	_check("touch on dedicated return button destroys visit", not visit.active() and not is_instance_valid(body))
	_check("return restores same player and original world, without writing forced checkpoint", game.visible and game.process_mode == original_mode and game.player == player and absf(player.position.y - initial_position.y) < .15 and Vector2(player.position.x, player.position.z).is_equal_approx(Vector2(initial_position.x, initial_position.z)) and game.world_save.saves == save_count)
	if visit.active(): visit.close_visit()
	# Reopen verifies no main camera/session was replaced by visiting.
	_key(KEY_ESCAPE, true); _key(KEY_ESCAPE, false)
	await _wait(2)
	visit.start_button.pressed.emit()
	if not await _until_active(visit):
		_check("reopen succeeds after cleanup", false)
		quit(1)
		return
	_key(KEY_ESCAPE, true); _key(KEY_ESCAPE, false)
	await _wait(5)
	_check("Escape also returns from a repeated visit", not visit.active() and game.process_mode == original_mode)
	print("YOZGAND_VISIT_QA ", checks - failures, "/", checks)
	quit(1 if failures else 0)
