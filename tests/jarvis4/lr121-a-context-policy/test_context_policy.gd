extends SceneTree

const Policy = preload("res://context_policy.gd")
const POINTER := 7
const FLAGS := ["focused", "enabled", "target_alive", "visible", "eye_clear", "hand_clear", "available"]
var checks := 0
var failures := 0


func _initialize() -> void:
	_test_eligibility()
	_test_all_edges_fail_closed()
	_test_gestures()
	_test_pin_and_cancellation()
	_test_confirmation()
	_test_clocks()
	print("context-policy checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _expect(result: Dictionary, state: String, reason: String = "") -> void:
	_check(result.get("state") == state and (reason.is_empty() or result.get("reason") == reason),
		"expected %s %s, got %s" % [state, reason, result])


func _sample(t: int, action: String = "vehicle_enter", changes: Dictionary = {}) -> Dictionary:
	var sample := {
		"target_id": 41, "current_target_id": 41, "target_epoch": 3, "current_target_epoch": 3,
		"focus_epoch": 6, "action": action, "current_action": action, "sample_ms": t, "distance_m": 0.5,
		"hand": "carrying" if action == "place" else "free",
		"held_id": 23 if action == "place" else 0,
	}
	for flag in FLAGS:
		sample[flag] = true
	sample.merge(changes, true)
	return sample


func _test_eligibility() -> void:
	var before := checks
	var ranges := {"pickup": 0.85, "place": 0.85, "vehicle_enter": 2.18, "borrow_vehicle": 2.45}
	for key in ranges:
		var at_limit := _sample(100, key, {"distance_m": ranges[key]})
		var hint := Policy.inspect(at_limit, 100)
		_expect(hint, "available")
		_check(hint.tap == key and hint.tap_critical == (key == "borrow_vehicle"), "tap classification")
		_check(hint.hold == ("vehicle_hold" if key == "vehicle_enter" else ""), "hold classification")
		at_limit.distance_m += 0.0001
		_expect(Policy.inspect(at_limit, 100), "blocked", "distance_m")
	_expect(Policy.inspect(_sample(120), 240), "available")
	_expect(Policy.inspect(_sample(120), 241), "blocked", "sample_time")
	_expect(Policy.inspect(_sample(100, "place", {"held_id": 0}), 100), "blocked", "held_id")
	_expect(Policy.inspect(_sample(100, "place", {"hand": "free"}), 100), "blocked", "hand")
	_expect(Policy.new().begin(-1, _sample(100), 100), "blocked", "pointer")
	print("eligibility: ", checks - before)


func _reject_at_every_edge(changes: Dictionary, missing: String = "") -> void:
	var policy := Policy.new()
	var bad := _sample(300, "borrow_vehicle", changes)
	if not missing.is_empty():
		bad.erase(missing)
	_expect(Policy.inspect(bad, 300), "blocked")
	_expect(policy.begin(POINTER, bad, 300), "blocked")
	var ticket: int = policy.begin(POINTER, _sample(310, "borrow_vehicle"), 310).ticket
	if not changes.has("sample_ms") and missing != "sample_ms":
		bad.sample_ms = 350
	_expect(policy.release(POINTER, ticket, bad, 350), "cancelled")
	_expect(policy.release(POINTER, ticket, _sample(360, "borrow_vehicle"), 360), "ignored")
	ticket = policy.begin(POINTER, _sample(400, "borrow_vehicle"), 400).ticket
	_expect(policy.release(POINTER, ticket, _sample(420, "borrow_vehicle"), 420), "confirm_needed")
	if not changes.has("sample_ms") and missing != "sample_ms":
		bad.sample_ms = 450
	_expect(policy.confirm(ticket, true, bad, 450), "cancelled")
	_expect(policy.confirm(ticket, true, _sample(460, "borrow_vehicle"), 460), "ignored")


func _test_all_edges_fail_closed() -> void:
	var before := checks
	for key in _sample(300, "borrow_vehicle"):
		_reject_at_every_edge({}, key)
	for key in FLAGS:
		_reject_at_every_edge({key: false})
		_reject_at_every_edge({key: 1})
	for value in [-0.01, 2.451, INF, -INF, NAN, true, "0.2", null]:
		_reject_at_every_edge({"distance_m": value})
	for key in ["target_id", "current_target_id", "target_epoch", "current_target_epoch",
			"focus_epoch", "held_id", "sample_ms"]:
		_reject_at_every_edge({key: -1})
		_reject_at_every_edge({key: 1.0})
	for variant in [
		{"target_id": 0, "current_target_id": 0}, {"current_target_id": 42},
		{"sample_ms": 0}, {"sample_ms": 900}, {"action": "vehicle_hold", "current_action": "vehicle_hold"},
		{"current_action": "vehicle_enter"}, {"current_action": true}, {"current_target_epoch": 4},
		{"action": false}, {"hand": "busy"}, {"hand": true}, {"held_id": 23},
	]:
		_reject_at_every_edge(variant)
	print("invalid evidence across hint, press, release and confirm: ", checks - before)


func _test_gestures() -> void:
	var before := checks
	var policy := Policy.new()
	for duration in [1, 100, 479, 480, 481, 4999]:
		var ticket: int = policy.begin(POINTER, _sample(100), 100).ticket
		var end: int = 100 + duration
		_expect(policy.observe(_sample(end), end), "pressed")
		var result := policy.release(POINTER, ticket, _sample(end), end)
		_expect(result, "proposed")
		_check(result.action == ("vehicle_enter" if duration < 480 else "vehicle_hold"), "wrong intent")
		_check(result.gesture == ("tap" if duration < 480 else "hold"), "wrong gesture")
		_check(result.binding.target_id == 41 and result.sample_ms == end, "missing target proof")
		_expect(policy.release(POINTER, ticket, _sample(end), end), "ignored")
	for action in ["pickup", "place", "borrow_vehicle"]:
		var ticket: int = policy.begin(POINTER, _sample(100, action), 100).ticket
		_expect(policy.release(POINTER, ticket, _sample(580, action), 580), "cancelled", "unsupported_hold")
	for action in ["pickup", "place"]:
		var ticket: int = policy.begin(POINTER, _sample(100, action), 100).ticket
		var result := policy.release(POINTER, ticket, _sample(120, action), 120)
		_expect(result, "proposed")
		_check(result.action == action, "wrong hand action")
	print("tap and hold: ", checks - before)


func _test_pin_and_cancellation() -> void:
	var before := checks
	var policy := Policy.new()
	var original := _sample(100)
	var ticket: int = policy.begin(POINTER, original, 100).ticket
	original.target_id = 72
	original.current_target_id = 72
	_expect(policy.release(POINTER, ticket, original, 105), "cancelled", "changed_target_id")
	var replacement: int = policy.begin(POINTER, _sample(110), 110).ticket
	_expect(policy.begin(99, _sample(120), 120), "ignored", "busy")
	_expect(policy.release(POINTER, ticket, _sample(120), 120), "ignored")
	_expect(policy.release(99, replacement, _sample(120), 120), "ignored")
	_expect(policy.cancel_contact(POINTER, ticket), "ignored")
	_expect(policy.cancel_contact(99, replacement), "ignored")
	_expect(policy.release(POINTER, replacement, _sample(120), 120), "proposed")
	ticket = policy.begin(POINTER, _sample(130), 130).ticket
	_expect(policy.cancel_contact(POINTER, ticket), "cancelled", "contact_cancelled")
	_expect(policy.release(POINTER, ticket, _sample(140), 140), "ignored")
	for change in [
		{"target_id": 42, "current_target_id": 42}, {"target_epoch": 4, "current_target_epoch": 4},
		{"focus_epoch": 7}, {"action": "pickup", "current_action": "pickup"}, {"focused": false},
		{"visible": false}, {"eye_clear": false}, {"hand_clear": false},
		{"distance_m": 3.0}, {"available": false}, {"hand": "busy"},
	]:
		ticket = policy.begin(POINTER, _sample(150), 150).ticket
		_expect(policy.observe(_sample(160, "vehicle_enter", change), 160), "cancelled")
		_expect(policy.release(POINTER, ticket, _sample(180), 180), "ignored")
	ticket = policy.begin(POINTER, _sample(200, "place"), 200).ticket
	var swapped := _sample(210, "place", {"held_id": 24})
	_expect(policy.release(POINTER, ticket, swapped, 210), "cancelled", "changed_held_id")
	ticket = policy.begin(POINTER, _sample(300), 300).ticket
	_expect(policy.cancel(), "cancelled")
	_expect(policy.cancel(), "idle")
	_expect(policy.release(POINTER, ticket, _sample(310), 310), "ignored")
	print("pin, owner and cancellation: ", checks - before)


func _challenge(policy: RefCounted) -> int:
	var ticket: int = policy.begin(POINTER, _sample(100, "borrow_vehicle"), 100).ticket
	_expect(policy.confirm(ticket, true, _sample(110, "borrow_vehicle"), 110), "ignored")
	var sample := _sample(200, "borrow_vehicle", {"critical": false, "label": "pickup"})
	var prompt: Dictionary = policy.release(POINTER, ticket, sample, 200)
	_expect(prompt, "confirm_needed")
	_check(prompt.action == "borrow_vehicle" and prompt.ticket == ticket, "challenge binding")
	return ticket


func _test_confirmation() -> void:
	var before := checks
	var policy := Policy.new()
	var ticket := _challenge(policy)
	_expect(policy.release(POINTER, ticket, _sample(210, "borrow_vehicle"), 210), "ignored")
	_expect(policy.cancel_contact(POINTER, ticket), "ignored")
	_expect(policy.begin(POINTER, _sample(215), 215), "ignored", "busy")
	_expect(policy.confirm(ticket + 1, true, _sample(220, "borrow_vehicle"), 220), "ignored")
	_expect(policy.observe(_sample(300, "borrow_vehicle"), 300), "confirm_needed")
	var result := policy.confirm(ticket, true, _sample(3199, "borrow_vehicle"), 3199)
	_expect(result, "proposed")
	_check(result.action == "borrow_vehicle" and result.gesture == "confirmed", "critical proposal")
	_expect(policy.confirm(ticket, true, _sample(3199, "borrow_vehicle"), 3199), "ignored")
	for no in [false, 1, "yes", null]:
		ticket = _challenge(policy)
		_expect(policy.confirm(ticket, no, _sample(201, "borrow_vehicle"), 201), "cancelled", "declined")
		_expect(policy.confirm(ticket, true, _sample(210, "borrow_vehicle"), 210), "ignored")
	ticket = _challenge(policy)
	_expect(policy.confirm(ticket, true, _sample(3200, "borrow_vehicle"), 3200), "cancelled", "confirm_expired")
	ticket = _challenge(policy)
	_expect(policy.cancel(), "cancelled")
	_expect(policy.confirm(ticket, true, _sample(210, "borrow_vehicle"), 210), "ignored")
	for changes in [{"target_epoch": 4, "current_target_epoch": 4}, {"focus_epoch": 7}, {"target_id": 42, "current_target_id": 42}]:
		ticket = _challenge(policy)
		_expect(policy.confirm(ticket, true, _sample(220, "borrow_vehicle", changes), 220), "cancelled")
	print("critical confirmation: ", checks - before)


func _test_clocks() -> void:
	var before := checks
	var policy := Policy.new()
	var ticket: int = policy.begin(POINTER, _sample(100), 100).ticket
	_expect(policy.release(POINTER, ticket, _sample(100), 110), "cancelled", "resample_required")
	_expect(policy.begin(POINTER, _sample(90), 100), "blocked", "resample_required")
	ticket = policy.begin(POINTER, _sample(100), 100).ticket
	_expect(policy.release(POINTER, ticket, _sample(109), 110), "cancelled", "resample_required")
	ticket = policy.begin(POINTER, _sample(100), 100).ticket
	_expect(policy.release(POINTER, ticket, _sample(5100), 5100), "cancelled", "press_expired")
	ticket = policy.begin(POINTER, _sample(100), 100).ticket
	_expect(policy.observe(_sample(120), 120), "pressed")
	_expect(policy.release(POINTER, ticket, _sample(110), 110), "cancelled", "clock_reversed")
	ticket = policy.begin(POINTER, _sample(100), 100).ticket
	_expect(policy.observe(_sample(120), 120), "pressed")
	_expect(policy.release(POINTER, ticket, _sample(115), 130), "cancelled", "sample_reversed")
	ticket = _challenge(policy)
	_expect(policy.confirm(ticket, true, _sample(200, "borrow_vehicle"), 210), "cancelled", "resample_required")
	ticket = _challenge(policy)
	_expect(policy.confirm(ticket, true, _sample(209, "borrow_vehicle"), 210), "cancelled", "resample_required")
	print("time, freshness and expiry: ", checks - before)
