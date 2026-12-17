extends SceneTree
## Native lifecycle events and real input on the shipping scene, with isolated QA storage.
const Scene = preload("res://game/main.tscn")
var game: Node3D
var checks: Array[Dictionary] = []
var actions: Array[StringName] = []

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool) -> void:
	checks.append({"test": label, "passed": passed})
	print(("PASS " if passed else "FAIL ") + label)

func key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func camera_tap() -> void:
	var at: Vector2 = game.controls.action_centers()[&"camera"]
	touch(3, at, true)
	touch(3, at, false)

func check_blocked(label: String) -> void:
	# Give ProductWorld's per-tick input refresh a chance to undo a partial gate.
	await physics_frame
	await physics_frame
	check(label + " keeps control and player disabled", not game.controls.enabled and not game.player.enabled)
	var initial: bool = game.player.first_person
	actions.clear()
	key(true)
	camera_tap()
	check(label + " rejects a new movement key", game.controls.movement().is_zero_approx())
	check(label + " rejects a new camera tap", actions.is_empty() and game.player.first_person == initial)
	key(false)

func check_recovered(label: String) -> void:
	check(label + " restores idle input", game.controls.enabled and game.player.enabled and game.controls.movement().is_zero_approx())
	var initial: bool = game.player.first_person
	actions.clear()
	key(true)
	camera_tap()
	check(label + " accepts fresh input once", game.controls.movement() == Vector2.UP and actions == [&"camera"] and game.player.first_person != initial)
	key(false)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	for i in 20: await physics_frame
	game.controls.action_requested.connect(func(action: StringName): actions.append(action))
	check("offline scene is ready", game.initialized and game.products.lan.state == "offline")
	check_recovered("start")

	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await check_blocked("focused but paused")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check_recovered("resume after focus")

	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await check_blocked("resumed but unfocused")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check_recovered("focus after resume")

	# Window-only loss can miss the terminal touch and key-up events.
	var at: Vector2 = game.controls.viewport_size() * Vector2(0.15, 0.75)
	touch(2, at, true)
	key(true)
	check("stick and key have owners", game.controls.movement_finger == 2 and game.controls.movement() == Vector2.UP)
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check("window loss immediately retires both owners", game.controls.movement_finger == -1 and game.controls.keyboard_keys.is_empty())
	touch(2, at, false)
	key(false)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await check_blocked("window still unfocused")
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	check_recovered("window return")

	game._toggle_settings()
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	check("foreground respects open settings", game.settings_panel.visible and not game.controls.enabled and not game.player.enabled)
	game._toggle_settings()
	check_recovered("settings close")

	game.queue_free()
	await process_frame
	await process_frame
	var passed := checks.all(func(row: Dictionary): return row.passed)
	print("OROM_PRODUCT_FOCUS ", JSON.stringify({"passed": passed, "checks": checks, "engine": Engine.get_version_info().string}))
	quit(0 if passed else 1)
