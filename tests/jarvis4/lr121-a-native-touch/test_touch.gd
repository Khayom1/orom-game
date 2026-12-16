extends SceneTree

const Router := preload("res://touch_router.gd")
const Adapter := preload("res://native_touch_input.gd")
const ROOM := Rect2(0.0, 0.0, 760.0, 420.0)
const MOVE := Vector2(116.0, 335.0)
const LOOK := Vector2(450.0, 105.0)
var _failures: Array[String] = []
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func check(pass_condition: bool, message: String) -> void:
	_checks += 1
	if not pass_condition:
		_failures.append(message)


func _run() -> void:
	_layout()
	_motion()
	_recovery()
	_interleaving_sweep()
	check(change_scene_to_file("res://touch_lab.tscn") == OK, "actual project scene instantiates")
	for attempt in range(8):
		if current_scene != null:
			break
		await process_frame
	if current_scene != null:
		_native_entry(current_scene)
		_native_lifecycle(current_scene)
	else:
		check(false, "actual project scene becomes current")
	if not _failures.is_empty():
		for message in _failures:
			printerr("FAILED: ", message)
		quit(1)
		return
	print("LR121_TOUCH_TESTS PASS ", _checks)
	quit(0)


func _layout() -> void:
	var window := Rect2(-420.0, 100.0, 800.0, 600.0)
	var safe := Rect2(-400.0, 124.0, 760.0, 520.0)
	check(Router.map_safe_rect(Rect2(3.0, 7.0, 400.0, 300.0), window, safe).is_equal_approx(Rect2(13.0, 19.0, 380.0, 260.0)), "physical-to-viewport safe-area transform with offset and scaling")
	check(not Router.map_safe_rect(ROOM, Rect2(), safe).has_area(), "zero pixel window fails closed")
	check(not Router.map_safe_rect(ROOM, window, Rect2(200.0, 900.0, 50.0, 50.0)).has_area(), "disjoint physical rectangles do not invent safe area")
	check(not Router.map_safe_rect(ROOM, window, Rect2(Vector2(INF, 0.0), Vector2.ONE)).has_area(), "nonfinite geometry fails closed")
	for view in [Rect2(0.0, 0.0, 320.0, 640.0), ROOM, Rect2(0.0, 0.0, 1040.0, 380.0)]:
		var router := Router.new()
		check(router.configure(view, view.grow(-22.0)), "layout usable in %s" % view)
		var jump := router.button_rect(Router.Role.JUMP)
		var context := router.button_rect(Router.Role.CONTEXT)
		check(not jump.intersects(context) and router.safe_rect().encloses(jump) and router.safe_rect().encloses(context), "action rectangles bounded and distinct")
		check(jump.size.x >= 56.0 and context.size.y >= 56.0, "minimum fixture tap targets")
		check(not router.press(3, view.position) and not router.press(3, router.safe_rect().end), "reject exterior and half-open edge")
	var tiny := Router.new()
	check(not tiny.configure(ROOM, Rect2(100.0, 10.0, 247.0, 179.0)) and not tiny.press(0, MOVE), "too small denies all touch roles")


func _motion() -> void:
	var router := Router.new()
	router.configure(ROOM, ROOM)
	var jump := router.button_rect(Router.Role.JUMP).get_center()
	var context := router.button_rect(Router.Role.CONTEXT).get_center()
	check(not router.joystick()["visible"], "joystick absent before a movement claim")
	check(router.press(1, MOVE) and router.joystick()["origin"] == MOVE, "touch-down creates stick at finger")
	check(not router.press(1, jump) and router.role_of(1) == Router.Role.MOVE, "duplicate pressed ID cannot claim jump")
	check(router.press(2, LOOK) and router.press(3, jump) and router.press(4, context), "four independent contacts coexist")
	check(not router.press(5, MOVE) and not router.press(5, LOOK), "second contacts never steal occupied roles")
	var radius: float = router.joystick()["radius"]
	check(router.drag(1, MOVE + Vector2(radius * 0.08, 0), Vector2.ZERO) and router.drain()["move"] == Vector2.ZERO, "radial deadzone")
	for case in [[0.50, false], [0.84, true], [0.76, true], [0.68, false], [0.76, false]]:
		var raw: float = Router.DEADZONE + (1.0 - Router.DEADZONE) * case[0]
		router.drag(1, MOVE + Vector2(radius * raw, 0.0), Vector2.ZERO)
		var sample := router.drain()
		check(is_equal_approx(sample["move"].length(), case[0]) and sample["run"] == case[1], "analog strength/run hysteresis %s" % str(case))
	router.drag(1, LOOK, Vector2(99.0, 67.0))
	check(router.drain()["move"].is_equal_approx((LOOK - MOVE).normalized()) and router.role_of(1) == Router.Role.MOVE, "crossing into camera keeps move ownership and saturates stick")
	check(not router.set_sensitivity(INF) and not router.set_sensitivity(5.0) and router.set_sensitivity(1.5), "sensitivity bounds")
	router.drag(2, MOVE, Vector2(7.0, -5.0))
	router.drag(3, LOOK, Vector2(77.0, -33.0))
	router.finish(3, jump)
	router.finish(4, context)
	var combined := router.drain()
	check(combined["look_px"].is_equal_approx(Vector2(10.5, -7.5)) and combined["jump"] == 1 and combined["context"] == 1, "independent camera delta and two completed tap pulses")
	var after := router.drain()
	check(after["look_px"] == Vector2.ZERO and after["jump"] == 0 and after["context"] == 0 and not after["move"].is_zero_approx(), "only held movement survives drain")
	for burst in range(32):
		router.drag(2, LOOK, Vector2(12000.0, 9000.0))
	check(router.drain()["look_px"].length() <= 1024.001, "camera spikes and a batched burst are bounded")
	check(router.finish(1, MOVE) and router.drain()["move"] == Vector2.ZERO and not router.joystick()["visible"], "release removes invisible joystick and movement")


func _recovery() -> void:
	var router := Router.new()
	router.configure(ROOM, ROOM)
	var jump := router.button_rect(Router.Role.JUMP).get_center()
	var context := router.button_rect(Router.Role.CONTEXT).get_center()
	check(not router.press(-1, MOVE) and not router.press(0, Vector2(NAN, 0.0)), "negative and invalid contact samples rejected")
	router.press(6, jump)
	router.finish(6, jump, true)
	check(not router.finish(6, jump) and router.drain()["jump"] == 0, "canceled jump and late release never activate")
	router.press(6, jump)
	router.finish(6, LOOK)
	check(router.drain()["jump"] == 0, "release outside its button does not activate")
	router.press(8, context)
	router.press(9, LOOK)
	router.set_context_allowed(false)
	check(router.role_of(8) == Router.Role.NONE and router.role_of(9) == Router.Role.LOOK, "context revocation releases only context")
	router.set_context_allowed(true)
	check(not router.press(8, jump) and not router.drag(8, LOOK, Vector2.ONE), "revoked context cannot replay a down even after re-enabling")
	check(router.finish(8, context) and router.drain()["context"] == 0, "late context terminal is consumed without a pulse")
	check(router.press(8, context) and router.finish(8, context), "fresh allowed context accepted")
	router.press(10, MOVE)
	router.drag(10, MOVE + Vector2(85.0, 0.0), Vector2.ZERO)
	router.drag(9, LOOK, Vector2(60.0, 10.0))
	check(router.configure(ROOM, ROOM) and router.owner(Router.Role.MOVE) == 10, "unchanged layout preserves contact ownership")
	router.configure(ROOM, ROOM.grow(-16.0))
	var canceled := router.drain()
	check(router.owner(Router.Role.MOVE) == -1 and router.owner(Router.Role.LOOK) == -1 and canceled["move"] == Vector2.ZERO and canceled["look_px"] == Vector2.ZERO and canceled["context"] == 0, "safe-area reflow flushes all held and pending input")
	check(not router.drag(10, MOVE, Vector2.ONE) and not router.press(10, MOVE), "reflow drops old drag and denies duplicate down while contact is still live")
	check(router.finish(10, MOVE) and not router.finish(10, MOVE) and router.press(10, MOVE), "stale terminal accepted once, a later fresh down may reuse the ID")
	router.cancel_all()
	check(router.press(10, MOVE), "platform stream reset allows ID reuse without a missing release")


func _interleaving_sweep() -> void:
	var router := Router.new()
	router.configure(ROOM, ROOM)
	var rng := RandomNumberGenerator.new()
	rng.seed = 18462
	var violations := 0
	for step in range(1600):
		var index := rng.randi_range(0, 8)
		var jump := router.button_rect(Router.Role.JUMP).get_center()
		var context := router.button_rect(Router.Role.CONTEXT).get_center()
		var targets := [MOVE, LOOK, jump, context, Vector2(-50.0, -40.0)]
		var point: Vector2 = targets[rng.randi_range(0, targets.size() - 1)]
		match rng.randi_range(0, 11):
			0, 1, 2, 3: router.press(index, point)
			4, 5: router.drag(index, point, Vector2(41.0, -31.0))
			6, 7: router.finish(index, point)
			8: router.finish(index, point, true)
			9: router.set_context_allowed(not router.context_allowed())
			10: router.configure(ROOM, ROOM.grow(-float(step % 3) * 14.0))
			11: router.cancel_all(step % 2 == 0)
		var assigned: Array[int] = []
		for role in [Router.Role.MOVE, Router.Role.LOOK, Router.Role.JUMP, Router.Role.CONTEXT]:
			var owner_id := router.owner(role)
			if owner_id >= 0:
				if owner_id in assigned or router.role_of(owner_id) != role or not router.knows_contact(owner_id):
					violations += 1
				assigned.append(owner_id)
		for contact in range(9):
			if (router.role_of(contact) != Router.Role.NONE) != (contact in assigned):
				violations += 1
		var intent := router.drain()
		if not intent["move"].is_finite() or intent["move"].length() > 1.0001 or not intent["look_px"].is_finite() or intent["look_px"].length() > 1024.01:
			violations += 1
		if not router.context_allowed() and (intent["context"] != 0 or router.owner(Router.Role.CONTEXT) >= 0):
			violations += 1
		if router.owner(Router.Role.MOVE) < 0 and (intent["run"] or not intent["move"].is_zero_approx() or router.joystick()["visible"]):
			violations += 1
	check(violations == 0, "1,600 deterministic press/drag/release/reflow interleavings preserve one-to-one ownership and output bounds")


func _touch(index: int, position: Vector2, pressed: bool, canceled: bool = false, device: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.device = device
	event.index = index
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _drag(index: int, position: Vector2, screen_px: Vector2, device: int = 0) -> void:
	var event := InputEventScreenDrag.new()
	event.device = device
	event.index = index
	event.position = position
	event.relative = Vector2(100.0, -100.0)
	event.screen_relative = screen_px
	root.push_input(event, true)


func _native_entry(lab) -> void:
	var router = lab.router
	check(router.ready(), "boot scene configured a usable headless viewport")
	var emulated := InputEvent.DEVICE_ID_EMULATION
	var emulated_key := Adapter.contact_key(emulated, 0)
	check(emulated_key != Adapter.contact_key(0, 0) and Adapter.contact_key(2, 0) != 0 and Adapter.contact_key(-4, 0) == -1, "native, emulated and invalid device identity domains")
	var safe: Rect2 = router.safe_rect()
	var movement := safe.position + safe.size * Vector2(0.19, 0.78)
	var camera := safe.position + safe.size * Vector2(0.58, 0.23)
	var jump: Vector2 = router.button_rect(Router.Role.JUMP).get_center()
	var context: Vector2 = router.button_rect(Router.Role.CONTEXT).get_center()
	_touch(0, movement, true)
	_touch(0, jump, true)
	_touch(0, camera, true, false, emulated)
	_touch(2, jump, true)
	_touch(3, context, true)
	check(router.role_of(0) == Router.Role.MOVE and router.role_of(emulated_key) == Router.Role.LOOK and router.role_of(2) == Router.Role.JUMP and router.role_of(3) == Router.Role.CONTEXT, "native viewport dispatch retains four roles across duplicate and emulated downs")
	_drag(0, movement + Vector2(router.joystick()["radius"], 0.0), Vector2.ZERO)
	_drag(0, movement, Vector2(8.0, -6.0), emulated)
	_touch(2, jump, false, true)
	_touch(2, jump, false)
	_touch(3, context, false)
	var intent: Dictionary = router.drain()
	check(intent["run"] and intent["look_px"] == Vector2(8.0, -6.0) and intent["jump"] == 0 and intent["context"] == 1, "native adapter consumes unscaled aim delta and canceled/released distinction: %s" % intent)
	_touch(0, movement, false)
	check(router.role_of(0) == Router.Role.NONE and router.role_of(emulated_key) == Router.Role.LOOK, "separate native release cannot steal emulated aim")
	lab.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_drag(0, camera, Vector2(20.0, 0.0), emulated)
	check(router.role_of(emulated_key) == Router.Role.NONE and router.drain()["look_px"] == Vector2.ZERO, "native focus loss flushes and ignores stale drag")
	lab.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_touch(8, movement, true)
	lab.hide()
	_touch(8, jump, true)
	check(router.role_of(8) == Router.Role.NONE, "hidden Control clears and refuses native input")
	_touch(8, movement, false)
	lab.show()
	_touch(8, movement, true)
	check(router.role_of(8) == Router.Role.MOVE, "terminal while hidden permits a later fresh touch")
	lab.set_fixture_input_allowed(false)
	_touch(9, jump, true)
	check(router.role_of(9) == Router.Role.NONE, "modal input gate refuses touch")
	lab.set_fixture_input_allowed(true)
	_touch(8, jump, true)
	check(router.role_of(8) == Router.Role.NONE, "modal return does not rearm a held touch")
	_touch(8, movement, false)
	_touch(9, jump, true)
	_touch(9, jump, false)
	check(router.drain()["jump"] == 1, "fresh native contact after input gate works")


func _blocked_taps(lab, jump: Vector2, context: Vector2, camera: Vector2, reason: String) -> void:
	_touch(4, jump, true)
	_touch(5, context, true)
	_touch(6, camera, true, false, InputEvent.DEVICE_ID_EMULATION)
	_drag(6, camera, Vector2(20.0, -10.0), InputEvent.DEVICE_ID_EMULATION)
	var router = lab.router
	check(router.owner(Router.Role.JUMP) == -1 and router.owner(Router.Role.CONTEXT) == -1 and router.owner(Router.Role.LOOK) == -1, reason + " cannot claim")
	_touch(4, jump, false)
	_touch(5, context, false)
	_touch(6, camera, false, true, InputEvent.DEVICE_ID_EMULATION)
	var sample: Dictionary = router.drain()
	check(sample["jump"] == 0 and sample["context"] == 0 and sample["look_px"] == Vector2.ZERO and sample["move"] == Vector2.ZERO and not sample["run"], reason + " cannot emit: %s" % sample)


func _native_lifecycle(lab) -> void:
	var router = lab.router
	var safe: Rect2 = router.safe_rect()
	var movement := safe.position + safe.size * Vector2(0.19, 0.78)
	var camera := safe.position + safe.size * Vector2(0.58, 0.23)
	var jump: Vector2 = router.button_rect(Router.Role.JUMP).get_center()
	var context: Vector2 = router.button_rect(Router.Role.CONTEXT).get_center()

	_touch(0, movement, true)
	_drag(0, movement + Vector2(router.joystick()["radius"], 0.0), Vector2.ZERO)
	_touch(1, camera, true)
	_drag(1, camera, Vector2(20.0, 4.0))
	_touch(2, jump, true)
	_touch(2, jump, false)
	_touch(3, context, true)
	check(router.role_of(0) == Router.Role.MOVE and router.role_of(3) == Router.Role.CONTEXT, "held contacts before platform pause")
	lab.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var cleared: Dictionary = router.drain()
	check(cleared["move"] == Vector2.ZERO and not cleared["run"] and cleared["look_px"] == Vector2.ZERO and cleared["jump"] == 0, "pause clears queued and held state")
	_touch(0, movement, false)
	_touch(1, camera, false, true)
	_touch(3, context, false)
	_blocked_taps(lab, jump, context, camera, "platform paused before resume")

	lab.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	lab.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_blocked_taps(lab, jump, context, camera, "resume while application unfocused")
	lab.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_blocked_taps(lab, jump, context, camera, "window focus-in is not app focus-in")
	lab.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_touch(4, jump, true)
	_touch(4, jump, false)
	check(router.drain()["jump"] == 1, "fresh same index after paused and unfocused state clears")

	lab.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	lab.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	lab.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_blocked_taps(lab, jump, context, camera, "app focus-in while still paused")
	lab.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	lab.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_blocked_taps(lab, jump, context, camera, "resume before window focus")
	lab.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_blocked_taps(lab, jump, context, camera, "app focus-in is not window focus-in")
	lab.set_fixture_input_allowed(false)
	lab.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_blocked_taps(lab, jump, context, camera, "focus recovery does not lift modal gate")
	lab.set_fixture_input_allowed(true)
	_touch(4, context, true)
	_touch(4, context, false)
	check(router.drain()["context"] == 1, "modal, paused, app and window focus gates all cleared")
