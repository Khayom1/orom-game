extends SceneTree
## Actual published J4 bridge with mock startup scalars, not a native startup path.
const Probe = preload("res://interaction_probe.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_startup_boundary()
	_critical_rollback()
	print("LR124_CONTINUE_NATIVE_FIXTURE_PASS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func _edge(kind: String, current_ms: int, serial: int, source_epoch: int) -> Dictionary:
	return {"kind": kind, "serial": serial, "time_ms": current_ms, "origin_epoch": source_epoch,
		"role": "context", "layout_rev": 9, "inside": true, "contact": 17}

func _live(at: int, focus_epoch: int, action: String = "drop") -> Dictionary:
	var carrying := action == "drop"
	return {"sample_ms": at, "layout_rev": 9, "focus_rev": focus_epoch,
		"target_id": 44, "current_target_id": 44, "target_rev": 71, "current_target_rev": 71,
		"action": action, "current_action": action, "hand_rev": 58, "held_id": 12 if carrying else 0,
		"hand": "carrying" if carrying else "free", "distance_m": 0.2, "visible": true, "clear": true,
		"available": true, "hand_ready": true, "focused": true}

# Test-envelope scalar, not a replacement J2 lease, guard, checkpoint or menu.
func _mock_open(admitted: bool, exact_ack: bool, drained: bool, live_guard: bool,
		writer_held: bool, current_epoch: int, origin_epoch: int) -> bool:
	return admitted and exact_ack and drained and live_guard and writer_held and current_epoch == origin_epoch


func _startup_boundary() -> void:
	var probe := Probe.new()
	var hold_down := _edge("down", 100, 1, 3)
	_check(not _mock_open(false, true, true, true, true, 3, hold_down.origin_epoch),
		"held admission wins over truthful gesture")
	_check(probe.observe(_live(101, 3), 101).state == "idle", "nothing entered published J4 route")
	_check(not _mock_open(true, false, true, true, true, 3, hold_down.origin_epoch),
		"admitted without exact menu ack still held")
	_check(not _mock_open(true, true, false, true, true, 3, hold_down.origin_epoch),
		"ack without separate drain still held")
	_check(not _mock_open(true, true, true, true, false, 3, hold_down.origin_epoch),
		"ordinary writer may not open the fixture route")
	var fresh_down := _edge("down", 105, 2, 4)
	_check(_mock_open(true, true, true, true, true, 4, fresh_down.origin_epoch), "fresh synthetic control")
	_check(probe.edge(fresh_down, _live(105, 4), 105).state == "pinned", "published bridge accepted fresh down")
	var old_up := _edge("tap", 106, 1, 3)
	_check(not _mock_open(true, true, true, true, true, 4, old_up.origin_epoch), "old up cannot cross lift")
	_check(probe.edge(old_up, _live(106, 4), 106).state == "ignored",
		"original serial also fails closed in existing J4 probe")
	var next := probe.edge(_edge("tap", 107, 2, 4), _live(107, 4), 107)
	_check(next.state == "preview_only" and not next.performed, "only fresh local preview; no action")
	_check(probe.edge(_edge("tap", 110, 2, 4), _live(110, 4), 110).state == "ignored", "tap cannot replay")

	# Negative control for improper adapter behavior: a route can be tricked
	# by erasing the old origin and substituting a newly issued token.
	probe = Probe.new()
	_check(probe.edge(_edge("down", 120, 9, 4), _live(120, 4), 120).state == "pinned", "new attribution witness starts pinned")
	var provenance_lost := probe.edge(_edge("tap", 121, 9, 4), _live(121, 4), 121)
	_check(provenance_lost.state == "preview_only" and not provenance_lost.performed,
		"rebasing would fake a local preview; not a native or authorized edge")


func _critical_rollback() -> void:
	var action := "borrow_vehicle"
	var probe := Probe.new()
	_check(probe.edge(_edge("down", 100, 10, 8), _live(100, 8, action), 100).state == "pinned", "critical mock down")
	_check(probe.edge(_edge("tap", 110, 10, 8), _live(110, 8, action), 110).state == "confirm_needed", "tap alone not approval")
	_check(not _mock_open(true, true, true, false, true, 8, 8), "external live guard can independently expire")
	_check(probe.revoke().state == "cancelled", "revocation clears pending local dialog")
	_check(probe.dialog(10, true, _live(120, 9, action), 120).state == "ignored", "old affirmative can't survive rollback")
	_check(probe.edge(_edge("down", 122, 11, 9), _live(122, 9, action), 122).state == "pinned", "fresh back-in proof")
	_check(probe.edge(_edge("tap", 125, 11, 9), _live(125, 9, action), 125).state == "confirm_needed", "fresh confirmation required")
	_check(probe.dialog(10, true, _live(126, 9, action), 126).state == "ignored", "old dialog cannot answer new request")
	var positive := probe.dialog(11, true, _live(128, 9, action), 128)
	_check(positive.state == "preview_only" and not positive.performed, "fresh affirmative still yields no effect")
