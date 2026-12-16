extends RefCounted
## Read-only bridge rehearsal over test-double evidence, not a gameplay adapter.
## No calls to the router, world, hand, inventory, animation or permission APIs.

const ContextDouble = preload("res://context_double.gd")
const TAP_LIMIT_MS := 480
const CONFIRM_LIMIT_MS := 3000
const BINDINGS := ["layout_rev", "focus_rev", "target_id", "target_rev", "action",
	"hand", "hand_rev", "held_id"]

var _claim: Dictionary = {}
var _binding: Dictionary = {}
var _last_serial := 0
var _last_time := -1
var _last_sample := -1
var _released_at := -1


## The router double returns edge-specific ownership, never a batch of taps.
func edge(event: Variant, live: Variant, now_ms: int) -> Dictionary:
	if not _is_event(event):
		return _result("ignored", "no_context_edge")
	match event.kind:
		"down":
			return _down(event, live, now_ms)
		"tap", "cancel":
			return _terminal(event, live, now_ms)
	return _result("ignored", "unknown_edge")


func _down(event: Dictionary, live: Variant, now_ms: int) -> Dictionary:
	if event.serial <= _last_serial:
		return _result("ignored", "replayed_serial")
	_last_serial = event.serial
	if event.time_ms != now_ms or not event.inside:
		return _result("blocked", "invalid_down")
	if now_ms < _last_time:
		return _result("blocked", "time_reversed")
	if not _claim.is_empty():
		if _deadline_reason(now_ms).is_empty():
			return _result("ignored", "occupied")
		# A missing terminal can't wedge the bridge. Retire the old claim
		# before considering this independent, freshly sampled down.
		_clear()
	var reason := ContextDouble.blocked(live, now_ms, true)
	if not reason.is_empty():
		return _result("blocked", reason)
	if event.layout_rev != live.layout_rev:
		return _result("blocked", "stale_hit_geometry")
	_claim = {"contact": event.contact, "serial": event.serial, "at": event.time_ms}
	for key in BINDINGS:
		_binding[key] = live[key]
	_last_time = now_ms
	_last_sample = live.sample_ms
	_released_at = -1
	return _result("pinned")


func _terminal(event: Dictionary, live: Variant, now_ms: int) -> Dictionary:
	if _claim.is_empty() or _released_at >= 0 or event.contact != _claim.contact or event.serial != _claim.serial:
		return _result("ignored", "not_owner")
	if event.kind == "cancel":
		return _stop("touch_cancel")
	if event.layout_rev != _binding.layout_rev or not event.inside:
		return _stop("stale_hit_geometry")
	if event.time_ms != now_ms or now_ms <= _claim.at:
		return _stop("invalid_tap_time")
	var reason := _still_valid(live, now_ms, true)
	if not reason.is_empty():
		return _stop(reason)
	if ContextDouble.needs_dialog(_binding.action):
		_released_at = now_ms
		var prompt := _result("confirm_needed")
		prompt.ticket = _claim.serial
		prompt.action = _binding.action
		return prompt
	return _preview("tap")


## A dialog decision is separate from router edges. A tap never confirms itself.
func dialog(ticket: int, affirmative: Variant, live: Variant, now_ms: int) -> Dictionary:
	if _claim.is_empty() or _released_at < 0 or ticket != _claim.serial:
		return _result("ignored", "no_matching_dialog")
	if typeof(affirmative) != TYPE_BOOL or not affirmative:
		return _stop("declined")
	if now_ms <= _released_at:
		return _stop("invalid_dialog_time")
	var reason := _still_valid(live, now_ms, true)
	if not reason.is_empty():
		return _stop(reason)
	return _preview("confirmed")


## A world/layout observation can invalidate an existing claim, never advance it.
func observe(live: Variant, now_ms: int) -> Dictionary:
	if _claim.is_empty():
		return _result("idle")
	var reason := _still_valid(live, now_ms, false)
	if not reason.is_empty():
		return _stop(reason)
	return _result("waiting_dialog" if _released_at >= 0 else "pinned")


## Interruptions (overlay, focus loss, resize or stream reset) revoke all local intent.
func revoke() -> Dictionary:
	return _result("idle") if _claim.is_empty() else _stop("interrupted")


func _still_valid(live: Variant, now_ms: int, fresh: bool) -> String:
	if now_ms < _last_time:
		return "time_reversed"
	var reason := _deadline_reason(now_ms)
	if not reason.is_empty():
		return reason
	reason = ContextDouble.blocked(live, now_ms, fresh)
	if not reason.is_empty():
		return reason
	if live.sample_ms < _last_sample:
		return "sample_reversed"
	for key in BINDINGS:
		if live[key] != _binding[key]:
			return "changed_" + key
	_last_time = now_ms
	_last_sample = live.sample_ms
	return ""


func _deadline_reason(now_ms: int) -> String:
	if _released_at < 0 and now_ms - int(_claim.at) >= TAP_LIMIT_MS:
		return "tap_expired"
	if _released_at >= 0 and now_ms - _released_at >= CONFIRM_LIMIT_MS:
		return "dialog_expired"
	return ""


static func _is_event(event: Variant) -> bool:
	if typeof(event) != TYPE_DICTIONARY:
		return false
	if typeof(event.get("kind")) != TYPE_STRING or typeof(event.get("role")) != TYPE_STRING:
		return false
	if event.role != "context" or typeof(event.get("inside")) != TYPE_BOOL:
		return false
	for key in ["serial", "contact", "layout_rev", "time_ms"]:
		if typeof(event.get(key)) != TYPE_INT or event[key] < 0:
			return false
	return event.serial > 0


static func _result(state: String, reason: String = "") -> Dictionary:
	return {"state": state, "reason": reason, "performed": false}


func _stop(reason: String) -> Dictionary:
	_clear()
	return _result("cancelled", reason)


func _clear() -> void:
	_claim.clear()
	_binding.clear()
	_released_at = -1


func _preview(gesture: String) -> Dictionary:
	var hint := _result("preview_only")
	hint.binding = _binding.duplicate()
	hint.action = _binding.action
	hint.gesture = gesture
	hint.sample_ms = _last_sample
	_clear()
	return hint
