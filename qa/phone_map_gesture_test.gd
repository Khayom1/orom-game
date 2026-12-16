extends SceneTree
## Use the real phone ray, screen SubViewport, Maps control and world locations.
## This is a native input test; no screenshots, Android frame or OS claims.
const Phone = preload("res://game/phone.gd")
const Player = preload("res://game/player.gd")
const Climate = preload("res://game/climate.gd")
const BEACH := Vector2(240, 334)
const OTHER := BEACH + Vector2(80, 0)
var phone: Phone
var map: Control
var selected: Array[String] = []
var checks := 0
var failures := 0
var received := 0
var dispatched := 0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, result: bool) -> void:
	checks += 1
	if not result:
		failures += 1
	print("PASS " if result else "FAIL ", label)

func project(point: Vector2) -> Vector2:
	return phone.focus_camera.unproject_position(phone.screen_to_global(map.global_position + point))

func send(event: InputEvent) -> void:
	dispatched += 1
	if phone.handle_input(event):
		received += 1

func touch(id: int, at: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = project(at)
	event.pressed = pressed
	event.canceled = canceled
	send(event)

func drag(id: int, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = project(to)
	send(event)

func mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = project(at)
	event.pressed = down
	send(event)

func reset_route() -> void:
	selected.clear()
	map.destination = "lodge0"
	map.follow = false
	map.zoom = 7.0
	map.center = Vector2(0, 3)

func unchanged() -> bool:
	return map.destination == "lodge0" and selected.is_empty()

func chose_beach() -> bool:
	return map.destination == "beach" and selected == ["beach"]

func run() -> void:
	for path in ["game/phone.gd", "game/phone_ui.gd", "game/phone_map.gd", "qa/phone_map_gesture_test.gd"]:
		print(path, " ", FileAccess.get_sha256("res://" + path))
	var stage := Node3D.new()
	root.add_child(stage)
	var body := Player.new()
	stage.add_child(body)
	body.enabled = false
	phone = Phone.new()
	phone.save_directory = "user://map-gesture-qa-" + str(Time.get_ticks_usec())
	stage.add_child(phone)
	phone.setup(body, Climate.new())
	await process_frame
	phone.toggle()
	phone._update_pose(0.5)
	phone.set_focus(true)
	phone.open_app("maps")
	await process_frame
	map = phone.ui._map
	map.selected.connect(func(id: String): selected.append(id))
	reset_route()
	check("phone projects the real map center", phone.screen_coordinates(project(BEACH)).distance_to(map.global_position + BEACH) < 0.1)
	touch(4, BEACH, true)
	touch(4, BEACH, false)
	check("one deliberate tap selects the beach once and updates the route label", chose_beach() and "Соҳил" in phone.ui._map_distance.text)
	reset_route()
	touch(4, BEACH, true)
	touch(4, BEACH, false, true)
	check("canceled release preserves the route", unchanged())
	reset_route()
	touch(4, BEACH, true)
	touch(4, Vector2(-50, 334), false)
	check("lifting outside the handset never taps the last valid point", unchanged())
	reset_route()
	touch(4, OTHER, true)
	touch(4, BEACH, false)
	check("an unsampled swipe is not a tap", unchanged())
	for first in [true, false]:
		reset_route()
		touch(2, BEACH, true)
		touch(7, OTHER, true)
		if first:
			touch(2, BEACH, false)
		touch(7, OTHER, false)
		if not first:
			touch(2, BEACH, false)
		check("two stationary contacts do not choose a destination, primary first: " + str(first), unchanged())
	reset_route()
	touch(7, OTHER, true)
	drag(7, OTHER + Vector2(35, 0))
	touch(2, BEACH + Vector2(35, 0), true)
	touch(2, BEACH + Vector2(35, 0), false)
	touch(7, OTHER + Vector2(35, 0), false)
	check("a second contact during pan never resets tap eligibility", unchanged() and map.center.distance_to(Vector2(-5, 3)) < 0.05)
	reset_route()
	var fixed := BEACH - Vector2(80, 0)
	var anchor: Vector2 = map.map_to_world(fixed)
	touch(2, fixed, true)
	touch(7, OTHER, true)
	drag(7, OTHER + Vector2(80, 0))
	check("pinch changes scale by the measured distance ratio", absf(map.zoom - 10.5) < 0.02)
	check("pinch keeps the fixed finger on its world position", map.map_to_world(fixed).distance_to(anchor) < 0.05)
	touch(7, OTHER + Vector2(80, 0), false)
	var before: Vector2 = map.center
	drag(2, fixed + Vector2(21, 0))
	touch(2, fixed + Vector2(21, 0), false)
	check("remaining finger pans immediately after pinch", unchanged() and map.center.distance_to(before - Vector2(2, 0)) < 0.05)
	reset_route()
	touch(2, BEACH, true)
	drag(2, BEACH + Vector2(1, 0))
	touch(2, BEACH + Vector2(1, 0), false)
	check("a single pixel of finger jitter still counts as a tap, not a pan", chose_beach() and map.center == Vector2(0, 3))
	reset_route()
	touch(2, BEACH, true)
	for step in range(1, 11):
		drag(2, BEACH + Vector2(step, 0))
	touch(2, BEACH + Vector2(10, 0), false)
	check("a slow touch pan accumulates small steps and never selects", unchanged() and map.center.distance_to(Vector2(-10.0/7.0, 3)) < 0.05)
	reset_route()
	mouse(BEACH, true)
	for step in range(1, 11):
		var motion := InputEventMouseMotion.new()
		motion.position = project(BEACH + Vector2(step, 0))
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		send(motion)
	mouse(BEACH + Vector2(10, 0), false)
	check("a slow mouse pan cannot pick a marker", unchanged() and map.center.distance_to(Vector2(-10.0/7.0, 3)) < 0.05)
	reset_route()
	mouse(BEACH, true)
	mouse(BEACH, false)
	check("a real mouse click still chooses once", chose_beach())
	for reason in ["focus", "pause", "screen"]:
		reset_route()
		touch(2, OTHER, true)
		match reason:
			"focus":
				phone.set_focus(false)
				phone.set_focus(true)
			"pause":
				root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
				root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
			"screen":
				phone.set_screen(false)
				phone.set_screen(true)
		touch(7, BEACH, true)
		drag(7, BEACH + Vector2(35, 0))
		touch(7, BEACH + Vector2(35, 0), false)
		check(reason + " loss drops old contact before the next one-finger pan", unchanged() and map.center.distance_to(Vector2(-5, 3)) < 0.05 and is_equal_approx(map.zoom, 7.0))
		reset_route()
		touch(7, BEACH, true)
		touch(7, BEACH, false)
		check(reason + " resume accepts the next tap exactly once", chose_beach())
	check("all input traveled through the handset controller", received == dispatched and dispatched > 40)
	phone.put_away()
	stage.queue_free()
	await process_frame
	await process_frame
	print("OROM_MAP_GESTURES ", checks - failures, "/", checks, " input=", received, "/", dispatched)
	quit(0 if failures == 0 else 1)
