extends SceneTree
## Synthetic event construction, native Viewport dispatch and intent drain. No render benchmark.

const Router := preload("res://touch_router.gd")
const Adapter := preload("res://native_touch_input.gd")
const WARMUP := 3
const BLOCKS := 12
const ROUNDS := 24
const DRAGS := 8
const LEVELS := [0.05, 0.35, 0.64, 1.0, 0.94, 0.79, 0.50, 0.0]
const EMULATED := InputEvent.DEVICE_ID_EMULATION
var counts := {
	"rounds": 0, "touch_down": 0, "touch_end": 0, "drags": 0,
	"duplicate_down": 0, "unknown_drag": 0, "late_up": 0, "claimed_roles": 0,
	"walk_or_run_samples": 0, "run_samples": 0, "look_samples": 0,
	"jump_taps": 0, "context_taps": 0,
}
var _error := ""
var _state := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_int():
		push_error("Expected one integer seed")
		quit(2)
		return
	var seed := int(args[0])
	if seed < 1 or seed > 2147483647 or change_scene_to_file("res://touch_lab.tscn") != OK:
		push_error("Invalid seed or touch scene failed to load")
		quit(2)
		return
	_state = seed
	for attempt in range(8):
		if current_scene != null:
			break
		await process_frame
	if current_scene == null or not current_scene.router.ready():
		push_error("Native touch lab is not ready")
		quit(2)
		return
	var router = current_scene.router
	var durations: Array[int] = []
	for block in range(WARMUP + BLOCKS):
		var emit_sample := block >= WARMUP
		if block == WARMUP:
			for key in counts:
				counts[key] = 0
		var started := Time.get_ticks_usec()
		for round_index in range(ROUNDS):
			_round(router)
			if not _error.is_empty():
				push_error(_error)
				quit(2)
				return
		if emit_sample:
			durations.append(Time.get_ticks_usec() - started)
	print("LR121_INPUT_SAMPLE " + JSON.stringify({"seed": seed, "counts": counts, "block_usec": durations}))
	quit(0)


func _round(router) -> void:
	_state = (_state * 1664525 + 1013904223) & 0xffffffff
	var word := _state
	var context_enabled := (word & 16) == 0
	var cancel_jump := (word & 512) != 0
	var safe: Rect2 = router.safe_rect()
	var move := safe.position + safe.size * Vector2(0.19, 0.78)
	var look := safe.position + safe.size * Vector2(0.58, 0.23)
	var jump: Vector2 = router.button_rect(Router.Role.JUMP).get_center()
	var context: Vector2 = router.button_rect(Router.Role.CONTEXT).get_center()
	var emulated_id := Adapter.contact_key(EMULATED, 0)
	router.set_context_allowed(context_enabled)
	_touch(0, move, true)
	_touch(0, jump, true)
	_touch(0, look, true, false, EMULATED)
	_touch(2, jump, true)
	_touch(3, context, true)
	counts["rounds"] += 1
	counts["duplicate_down"] += 1
	var observed_roles := [router.role_of(0), router.role_of(emulated_id), router.role_of(2), router.role_of(3)]
	var expected_roles := [Router.Role.MOVE, Router.Role.LOOK, Router.Role.JUMP, Router.Role.CONTEXT if context_enabled else Router.Role.NONE]
	if observed_roles != expected_roles:
		_error = "Wrong native touch role ownership"
		return
	counts["claimed_roles"] += 3 + int(context_enabled)
	var radius: float = router.joystick()["radius"]
	var look_delta := Vector2(float(((word >> 8) & 7) + 1), -3.0)
	for level in LEVELS:
		_drag(0, move + Vector2(float(level) * radius, 0.0), Vector2.ZERO)
		_drag(0, move, look_delta, EMULATED)
		_drag(9, look, Vector2(71.0, 55.0))
		counts["unknown_drag"] += 1
		var sample: Dictionary = router.drain()
		if sample["look_px"] != look_delta or sample["jump"] != 0 or sample["context"] != 0 or router.role_of(9) != Router.Role.NONE:
			_error = "Wrong native aim dispatch or premature action"
			return
		counts["walk_or_run_samples"] += int(not sample["move"].is_zero_approx())
		counts["run_samples"] += int(sample["run"])
		counts["look_samples"] += int(not sample["look_px"].is_zero_approx())
	_touch(2, jump, false, cancel_jump)
	_touch(3, context, false)
	_touch(0, move, false)
	_touch(0, look, false, false, EMULATED)
	_touch(0, look, false, false, EMULATED)
	counts["late_up"] += 1
	var actions: Dictionary = router.drain()
	if actions["jump"] != int(not cancel_jump) or actions["context"] != int(context_enabled) or not actions["move"].is_zero_approx() or router.owner(Router.Role.LOOK) >= 0:
		_error = "Wrong native release/cancel outcome or stale ownership"
		return
	counts["jump_taps"] += actions["jump"]
	counts["context_taps"] += actions["context"]


func _touch(index: int, pos: Vector2, pressed: bool, canceled: bool = false, device: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.device = device
	event.index = index
	event.position = pos
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)
	counts["touch_down" if pressed else "touch_end"] += 1


func _drag(index: int, pos: Vector2, delta: Vector2, device: int = 0) -> void:
	var event := InputEventScreenDrag.new()
	event.device = device
	event.index = index
	event.position = pos
	event.relative = Vector2(240.0, -240.0)
	event.screen_relative = delta
	root.push_input(event, true)
	counts["drags"] += 1
