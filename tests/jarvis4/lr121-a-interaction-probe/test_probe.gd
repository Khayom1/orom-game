extends SceneTree
const Probe = preload("res://interaction_probe.gd")
const FLAGS := ["focused", "available", "visible", "clear", "hand_ready"]
var checks := 0
var failures := 0

func _initialize() -> void:
	_witness_previews()
	_witness_router_misuse()
	_witness_live_misuse()
	_witness_dialog_misuse()
	print("probe checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(name)

func _expect(value: Dictionary, state: String, reason: String = "") -> void:
	_check(value.state == state and value.performed == false
		and (reason.is_empty() or value.reason == reason),
		"Expected %s / %s, got %s" % [state, reason, value])

# Test double for a router's hit verdict; not a geometry recognizer.
func _edge(kind: String, at: int, serial: int = 1, changes: Dictionary = {}) -> Dictionary:
	var event := {"kind": kind, "role": "context", "contact": 11,
		"serial": serial, "time_ms": at, "layout_rev": 4, "inside": true}
	event.merge(changes, true)
	return event

func _live(at: int, action: String = "drop", changes: Dictionary = {}) -> Dictionary:
	var free := action == "borrow_vehicle"
	var sample := {
		"sample_ms": at, "layout_rev": 4, "focus_rev": 7,
		"target_id": 104, "current_target_id": 104, "target_rev": 25, "current_target_rev": 25,
		"action": action, "current_action": action, "hand": "free" if free else "carrying",
		"hand_rev": 60, "held_id": 0 if free else 43, "distance_m": 0.3,
	}
	for flag in FLAGS:
		sample[flag] = true
	sample.merge(changes, true)
	return sample

func _witness_previews() -> void:
	var before := checks
	for a in ["drop", "pocket"]:
		for duration in [1, 110, 479]:
			var probe := Probe.new()
			var d: float = 0.85 if a == "drop" else 0.45
			var down := _edge("down", 100)
			var live := _live(100, a, {"distance_m": d})
			var untouched: Array = [down.duplicate(), live.duplicate()]
			_expect(probe.edge(down, live, 100), "pinned")
			_check(down == untouched[0] and live == untouched[1], "no upstream mutation")
			var at: int = 100 + duration
			var out := probe.edge(_edge("tap", at), _live(at, a, {"distance_m": d}), at)
			_expect(out, "preview_only")
			_check(out.action == a and out.gesture == "tap" and out.binding.held_id == 43
				and out.binding.hand_rev == 60 and out.sample_ms == at, "live hand binding")
			out.binding.held_id = 1000
			_expect(probe.observe(_live(at + 1, a), at + 1), "idle")
			_expect(probe.edge(_edge("tap", at), _live(at, a), at), "ignored", "not_owner")
		var late := Probe.new()
		_expect(late.edge(_edge("down", 100), _live(100, a), 100), "pinned")
		_expect(late.edge(_edge("tap", 580), _live(580, a), 580), "cancelled", "tap_expired")
		_expect(late.observe(_live(590, a), 590), "idle")
	print("held-object drop/pocket previews: ", checks - before)

func _witness_router_misuse() -> void:
	var before := checks
	var probe := Probe.new()
	for malformed in [
		null, [], {}, 8, {"context_taps": 1}, {"kind": "tap", "context_taps": 1},
		_edge("down", 100, 1, {"role": "jump"}), _edge("down", 100, 1, {"role": "look"}),
		_edge("down", 100, 1, {"inside": 1}), _edge("down", 100, 1, {"contact": "11"}),
		_edge("down", 100, 1, {"serial": 1.0}), _edge("down", 100, 0),
		_edge("down", 100, 1, {"layout_rev": -1}), _edge("down", 100, 1, {"time_ms": 100.0}),
	]:
		_expect(probe.edge(malformed, _live(100), 100), "ignored", "no_context_edge")
	_expect(probe.edge(_edge("tap", 100), _live(100), 100), "ignored", "not_owner")
	_expect(probe.edge(_edge("down", 100, 1, {"inside": false}), _live(100), 100), "blocked", "invalid_down")
	_expect(probe.edge(_edge("down", 101, 1), _live(101), 101), "ignored", "replayed_serial")
	_expect(probe.edge(_edge("down", 100, 2), _live(102), 102), "blocked", "invalid_down")
	_expect(probe.edge(_edge("down", 105, 3, {"layout_rev": 3}), _live(105), 105), "blocked", "stale_hit_geometry")
	_expect(probe.edge(_edge("down", 110, 4), _live(110), 110), "pinned")
	_expect(probe.edge(_edge("down", 111, 5, {"contact": 12}), _live(111), 111), "ignored", "occupied")
	_expect(probe.edge(_edge("tap", 112, 4, {"contact": 12}), _live(112), 112), "ignored", "not_owner")
	_expect(probe.edge(_edge("cancel", 112, 3), null, 112), "ignored", "not_owner")
	_expect(probe.edge(_edge("confirm", 112, 4), _live(112), 112), "ignored", "unknown_edge")
	_expect(probe.edge(_edge("cancel", 113, 4), null, 113), "cancelled", "touch_cancel")
	_expect(probe.edge(_edge("tap", 120, 4), _live(120), 120), "ignored", "not_owner")
	_expect(probe.edge(_edge("down", 120, 5), _live(120), 120), "ignored", "replayed_serial")
	_expect(probe.edge(_edge("down", 120, 6), _live(120), 120), "pinned")
	_expect(probe.edge(_edge("tap", 130, 6, {"inside": false}), _live(130), 130), "cancelled", "stale_hit_geometry")
	_expect(probe.edge(_edge("down", 140, 7), _live(140), 140), "pinned")
	_expect(probe.edge(_edge("tap", 150, 7, {"layout_rev": 5}), _live(150), 150), "cancelled", "stale_hit_geometry")
	_expect(probe.edge(_edge("down", 160, 8), _live(160), 160), "pinned")
	_expect(probe.observe(_live(161, "drop", {"layout_rev": 5}), 161), "cancelled", "changed_layout_rev")
	_expect(probe.edge(_edge("tap", 170, 8), _live(170), 170), "ignored", "not_owner")
	_expect(probe.edge(_edge("down", 180, 9), _live(180), 180), "pinned")
	_expect(probe.revoke(), "cancelled", "interrupted")
	_expect(probe.edge(_edge("tap", 190, 9), _live(190), 190), "ignored", "not_owner")
	_expect(probe.edge(_edge("down", 200, 10), _live(200), 200), "pinned")
	_expect(probe.observe(_live(680), 680), "cancelled", "tap_expired")
	_expect(probe.edge(_edge("down", 700, 11), _live(700), 700), "pinned")
	_expect(probe.edge(_edge("down", 1179, 12), _live(1179), 1179), "ignored", "occupied")
	_expect(probe.edge(_edge("down", 1180, 13), _live(1180), 1180), "pinned")
	_expect(probe.edge(_edge("tap", 1181, 11), _live(1181), 1181), "ignored", "not_owner")
	_expect(probe.edge(_edge("cancel", 1181, 11), null, 1181), "ignored", "not_owner")
	_expect(probe.edge(_edge("tap", 1182, 13), _live(1182), 1182), "preview_only")
	print("typed edges, one owner, interruption and layout: ", checks - before)

func _witness_live_misuse() -> void:
	var before := checks
	var invalid: Array = [
		{"distance_m": 0.851}, {"distance_m": NAN}, {"distance_m": INF}, {"distance_m": -1},
		{"distance_m": true}, {"distance_m": "0.3"}, {"sample_ms": 0},
		{"sample_ms": 300}, {"sample_ms": 100.0}, {"held_id": 0}, {"hand": "pocketing"},
		{"hand_rev": false}, {"target_id": 0}, {"current_target_id": 105},
		{"target_rev": -1}, {"current_target_rev": 26}, {"current_action": "pocket"},
		{"action": "real_tow", "current_action": "real_tow"}, {"focus_rev": -1},
	]
	for flag in FLAGS:
		invalid.append({flag: 1})
		invalid.append({flag: false})
	for change: Dictionary in invalid:
		var probe := Probe.new()
		var bad := _live(200, "drop", change)
		_expect(probe.edge(_edge("down", 200), bad, 200), "blocked")
		_expect(probe.edge(_edge("down", 205, 2), _live(205), 205), "pinned")
		if not change.has("sample_ms"):
			bad.sample_ms = 220
		_expect(probe.edge(_edge("tap", 220, 2), bad, 220), "cancelled")
		_expect(probe.edge(_edge("tap", 225, 2), _live(225), 225), "ignored")
	for key in _live(100):
		var probe := Probe.new()
		var missing := _live(100)
		missing.erase(key)
		_expect(probe.edge(_edge("down", 100), missing, 100), "blocked")
	for replacement in [
		{"target_id": 102, "current_target_id": 102}, {"target_rev": 26, "current_target_rev": 26},
		{"hand_rev": 61}, {"held_id": 44}, {"focus_rev": 8}, {"distance_m": 1.0},
		{"action": "drop", "current_action": "drop"}, {"hand_ready": false},
	]:
		var probe := Probe.new()
		_expect(probe.edge(_edge("down", 100), _live(100, "pocket"), 100), "pinned")
		_expect(probe.observe(_live(110, "pocket", replacement), 110), "cancelled")
		_expect(probe.edge(_edge("tap", 120), _live(120, "pocket"), 120), "ignored")
		_expect(probe.observe(_live(125, "pocket"), 125), "idle")
	var probe := Probe.new()
	_expect(probe.edge(_edge("down", 100), _live(100, "pocket", {"distance_m": 0.451}), 100),
		"blocked", "distance_m")
	_expect(probe.edge(_edge("down", 110, 2), _live(110), 110), "pinned")
	_expect(probe.observe(_live(109), 115), "cancelled", "sample_reversed")
	_expect(probe.edge(_edge("down", 120, 3), _live(119), 120), "blocked", "fresh_sample_required")
	_expect(probe.edge(_edge("down", 130, 4), _live(130), 130), "pinned")
	_expect(probe.observe(_live(150), 150), "pinned")
	_expect(probe.edge(_edge("tap", 140, 4), _live(140), 140), "cancelled", "time_reversed")
	print("stale radius, identity, hand and live evidence: ", checks - before)

func _pending(probe: RefCounted) -> void:
	_expect(probe.edge(_edge("down", 100), _live(100, "borrow_vehicle"), 100), "pinned")
	_expect(probe.dialog(1, true, _live(105, "borrow_vehicle"), 105), "ignored", "no_matching_dialog")
	var current := _live(110, "borrow_vehicle", {"critical": false, "label": "drop"})
	var result: Dictionary = probe.edge(_edge("tap", 110), current, 110)
	_expect(result, "confirm_needed")
	_check(result.ticket == 1 and result.action == "borrow_vehicle", "critical can't be relabeled")

func _witness_dialog_misuse() -> void:
	var before := checks
	var probe := Probe.new()
	_pending(probe)
	_expect(probe.edge(_edge("tap", 115), _live(115, "borrow_vehicle"), 115), "ignored", "not_owner")
	_expect(probe.edge(_edge("cancel", 115), null, 115), "ignored", "not_owner")
	_expect(probe.dialog(2, true, _live(120, "borrow_vehicle"), 120), "ignored", "no_matching_dialog")
	_expect(probe.observe(_live(120, "borrow_vehicle"), 120), "waiting_dialog")
	var confirmed := probe.dialog(1, true, _live(3109, "borrow_vehicle"), 3109)
	_expect(confirmed, "preview_only")
	_check(confirmed.gesture == "confirmed" and confirmed.action == "borrow_vehicle", "not execution")
	_expect(probe.dialog(1, true, _live(3110, "borrow_vehicle"), 3110), "ignored", "no_matching_dialog")
	for reject in [false, null, "yes", 1]:
		probe = Probe.new()
		_pending(probe)
		_expect(probe.dialog(1, reject, _live(120, "borrow_vehicle"), 120), "cancelled", "declined")
		_expect(probe.dialog(1, true, _live(125, "borrow_vehicle"), 125), "ignored")
	for changed in [
		{"hand_rev": 61}, {"layout_rev": 5}, {"focus_rev": 8}, {"sample_ms": 119},
		{"hand": "pocketing"}, {"current_target_id": 500}, {"current_target_rev": 26},
	]:
		probe = Probe.new()
		_pending(probe)
		_expect(probe.dialog(1, true, _live(120, "borrow_vehicle", changed), 120), "cancelled")
		_expect(probe.dialog(1, true, _live(125, "borrow_vehicle"), 125), "ignored")
	probe = Probe.new()
	_pending(probe)
	_expect(probe.dialog(1, true, _live(3110, "borrow_vehicle"), 3110), "cancelled", "dialog_expired")
	probe = Probe.new()
	_pending(probe)
	_expect(probe.dialog(1, true, _live(110, "borrow_vehicle"), 110), "cancelled", "invalid_dialog_time")
	probe = Probe.new()
	_pending(probe)
	_expect(probe.observe(_live(115, "borrow_vehicle", {"focused": false}), 115), "cancelled")
	_expect(probe.dialog(1, true, _live(120, "borrow_vehicle"), 120), "ignored")
	probe = Probe.new()
	_pending(probe)
	_expect(probe.edge(_edge("down", 3109, 2), _live(3109), 3109), "ignored", "occupied")
	_expect(probe.edge(_edge("down", 3110, 3), _live(3110), 3110), "pinned")
	_expect(probe.dialog(1, true, _live(3111, "borrow_vehicle"), 3111), "ignored", "no_matching_dialog")
	_expect(probe.edge(_edge("tap", 3112, 3), _live(3112), 3112), "preview_only")
	print("critical dialog separation and negative paths: ", checks - before)
