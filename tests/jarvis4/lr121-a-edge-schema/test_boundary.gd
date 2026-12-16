extends SceneTree
## Review witness and schema *oracle* only, not an input adapter.
const NativeTouch = preload("res://native_touch_input.gd")
const Router = preload("res://touch_router.gd")
const Probe = preload("res://interaction_probe.gd")
const KEY := 11

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	await _witness_native_ambiguity()
	_witness_bridge_boundary()
	_witness_dialog_barrier()
	_witness_proposed_schema()
	print("edge-boundary checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func _input_event(position: Vector2, press: bool) -> InputEventScreenTouch:
	var sample := InputEventScreenTouch.new()
	sample.device = 0
	sample.index = KEY
	sample.position = position
	sample.pressed = press
	return sample

func _witness_native_ambiguity() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(390, 780)
	var native := NativeTouch.new()
	root.add_child(native)
	await process_frame
	native.refresh_geometry()
	var key := NativeTouch.contact_key(0, KEY)
	var ctx: Vector2 = native.router.button_rect(Router.Role.CONTEXT).get_center()
	var previous_up := _input_event(ctx, false)
	var actual_new_up := _input_event(ctx, false)
	_check(native.router.ready(), "native fixture needs a usable viewport")
	native._input(_input_event(ctx, true))
	_check(native.router.owner(Router.Role.CONTEXT) == key, "original down was owned")
	native._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not native.router.knows_contact(key), "published lifecycle reset clears old owner/tombstone")
	native._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	native._input(_input_event(ctx, true))
	_check(native.router.owner(Router.Role.CONTEXT) == key, "same OS key accepted after focus return")
	_check(previous_up.device == actual_new_up.device and previous_up.index == actual_new_up.index
		and previous_up.position == actual_new_up.position and previous_up.pressed == actual_new_up.pressed
		and previous_up.canceled == actual_new_up.canceled, "observable attributes used in f6b0717c are identical")
	native._input(previous_up)
	_check(native.router.drain().context == 1, "under the injected ordering the late old up is counted as a tap")
	native._input(actual_new_up)
	_check(native.router.drain().context == 0, "real new up no longer owns the key")
	native.queue_free()
	await process_frame

static func _edge(kind: String, at: int, serial: int, epoch: int) -> Dictionary:
	return {"version": 1, "kind": kind, "role": "context", "contact": KEY,
		"serial": serial, "origin_epoch": epoch, "time_ms": at, "layout_rev": 3,
		"inside": true}

static func _live(at: int, focus_epoch: int) -> Dictionary:
	return {"sample_ms": at, "layout_rev": 3, "focus_rev": focus_epoch,
		"target_id": 11, "current_target_id": 11, "target_rev": 41,
		"current_target_rev": 41, "hand_rev": 51, "held_id": 61,
		"action": "drop", "current_action": "drop", "hand": "carrying", "distance_m": 0.3,
		"focused": true, "available": true, "visible": true, "clear": true, "hand_ready": true}

func _witness_bridge_boundary() -> void:
	var probe := Probe.new()
	_check(probe.edge(_edge("down", 100, 1, 9), _live(100, 9), 100).state == "pinned", "old press")
	_check(probe.revoke().state == "cancelled", "ordered focus barrier clears old proposal")
	_check(probe.edge(_edge("down", 150, 2, 10), _live(150, 10), 150).state == "pinned", "new press")
	_check(probe.edge(_edge("tap", 151, 1, 9), _live(151, 10), 151).state == "ignored",
		"keep the original provenance; old tap is safely rejected")
	var aliased := probe.edge(_edge("tap", 152, 2, 10), _live(152, 10), 152)
	_check(aliased.state == "preview_only" and not aliased.performed,
		"negative witness: synthesizing the active identity at delivery yields an apparent tap")
	_check(probe.edge(_edge("tap", 153, 2, 10), _live(153, 10), 153).state == "ignored",
		"after the mislabeled edge, authentic terminal has nothing to finish")

static func _critical(at: int, epoch: int) -> Dictionary:
	var live := _live(at, epoch)
	live.action = "borrow_vehicle"
	live.current_action = "borrow_vehicle"
	live.hand = "free"
	live.held_id = 0
	return live

func _witness_dialog_barrier() -> void:
	var probe := Probe.new()
	_check(probe.edge(_edge("down", 100, 1, 9), _critical(100, 9), 100).state == "pinned", "critical down")
	_check(probe.edge(_edge("tap", 111, 1, 9), _critical(111, 9), 111).state == "confirm_needed",
		"terminal dropped router ownership but dialog remains")
	_check(probe.revoke().state == "cancelled", "global barrier revokes dialog without needing an active finger")
	_check(probe.dialog(1, true, _critical(115, 10), 115).state == "ignored", "old dialog answer cannot cross barrier")
	_check(probe.edge(_edge("down", 120, 1, 10), _critical(120, 10), 120).state == "ignored",
		"epoch transition does not reset serial highwater")
	_check(probe.edge(_edge("down", 121, 2, 10), _critical(121, 10), 121).state == "pinned", "new owned tap")
	_check(probe.edge(_edge("tap", 122, 2, 10), _critical(122, 10), 122).state == "confirm_needed", "new dialog")
	_check(probe.dialog(1, true, _critical(123, 10), 123).state == "ignored", "stale prior dialog cannot affect next")
	var current := probe.dialog(2, true, _critical(124, 10), 124)
	_check(current.state == "preview_only" and not current.performed, "only current explicit choice previews")

## Spec oracle for a terminal. 'origin' is a test-double return from a vetted
## ingress, not a field supplied by the event and never a lookup by active key.
static func _allows_terminal(record: Variant, claim: Dictionary, origin: Variant,
		active_epoch: int, received_at: int) -> bool:
	if typeof(record) != TYPE_DICTIONARY or typeof(origin) != TYPE_DICTIONARY:
		return false
	if typeof(record.get("version")) != TYPE_INT or record.version != 1:
		return false
	if typeof(record.get("role")) != TYPE_STRING or record.role != "context":
		return false
	if typeof(record.get("kind")) != TYPE_STRING or record.kind != "tap":
		return false
	if typeof(record.get("inside")) != TYPE_BOOL or not record.inside:
		return false
	for key in ["origin_epoch", "serial", "contact", "layout_rev"]:
		if typeof(record.get(key)) != TYPE_INT or record[key] != claim[key]:
			return false
	for key in ["origin_epoch", "serial", "contact"]:
		if typeof(origin.get(key)) != TYPE_INT or origin[key] != claim[key]:
			return false
	if record.origin_epoch != active_epoch:
		return false
	return typeof(record.get("time_ms")) == TYPE_INT and record.time_ms == received_at 		and received_at > claim.time_ms

func _witness_proposed_schema() -> void:
	var active := _edge("down", 150, 2, 10)
	var tap := _edge("tap", 152, 2, 10)
	var old_tap := _edge("tap", 152, 1, 9)
	var origin := {"origin_epoch": 10, "serial": 2, "contact": KEY}
	var old_origin := {"origin_epoch": 9, "serial": 1, "contact": KEY}
	_check(_allows_terminal(tap, active, origin, 10, 152), "genuinely owned fresh edge is a positive control")
	_check(not _allows_terminal(old_tap, active, old_origin, 10, 152), "truthful delayed old receipt denied")
	_check(not _allows_terminal(tap, active, null, 10, 152), "unknown origin cannot inherit active claim")
	_check(not _allows_terminal(tap, active, old_origin, 10, 152), "rewrapped old receipt denied")
	_check(not _allows_terminal(tap, active, origin, 11, 152), "global barrier invalidates the old scope")
	_check(not _allows_terminal(tap, active, origin, 10, 153), "terminal received later than advertised")
	_check(not _allows_terminal({"context": 1}, active, origin, 10, 152), "aggregate output has no edge proof")
	for key in tap:
		var missing := tap.duplicate()
		missing.erase(key)
		_check(not _allows_terminal(missing, active, origin, 10, 152), "missing " + key)
	for change in [
		{"kind": "cancel"}, {"kind": "confirm"}, {"version": true}, {"version": 2},
		{"role": "jump"}, {"inside": 1}, {"inside": false}, {"origin_epoch": 10.0},
		{"serial": 2.0}, {"layout_rev": 2}, {"contact": KEY + 1}, {"time_ms": 152.0},
		{"role": &"context"}, {"kind": &"tap"},
	]:
		var bad := tap.duplicate()
		bad.merge(change, true)
		_check(not _allows_terminal(bad, active, origin, 10, 152), "invalid " + str(change))
