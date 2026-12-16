extends RefCounted
## Local HUD policy for one player. Only proposals leave this object.
## A world adapter must independently authorize and revalidate any real action.

const HOLD_MS := 480
const SAMPLE_MAX_AGE_MS := 120
const PRESS_TIMEOUT_MS := 5000
const CONFIRM_TIMEOUT_MS := 3000

# Closed, illustrative allowlist. The caller cannot supply reach, hold outcomes
# or downgrade a critical action by changing the label or an input flag.
const RULES := {
	"pickup": {"reach": 0.85, "hand": "free", "tap": "pickup", "hold": ""},
	"place": {"reach": 0.85, "hand": "carrying", "tap": "place", "hold": ""},
	"vehicle_enter": {"reach": 2.18, "hand": "free", "tap": "vehicle_enter", "hold": "vehicle_hold"},
	"borrow_vehicle": {"reach": 2.45, "hand": "free", "tap": "borrow_vehicle", "hold": ""},
}
const CRITICAL := ["borrow_vehicle"]
const REQUIRED_FLAGS := [
	"focused", "enabled", "target_alive", "visible", "eye_clear", "hand_clear", "available",
]
const BINDINGS := [
	"target_id", "target_epoch", "focus_epoch", "action", "hand", "held_id",
]

var _captured: Dictionary = {}
var _owner := -1
var _sequence := 0
var _started_ms := 0
var _last_ms := -1
var _last_sample_ms := -1
var _pending := ""
var _released_ms := -1
var _edge_sample_ms := -1


## Availability is a hint, never a claim. Each input edge checks again.
static func inspect(sample: Dictionary, now_ms: int) -> Dictionary:
	var reason := _blocked(sample, now_ms)
	if not reason.is_empty():
		return {"state": "blocked", "reason": reason}
	var rule: Dictionary = RULES[sample.action]
	return {
		"state": "available", "tap": rule.tap, "hold": rule.hold,
		"tap_critical": rule.tap in CRITICAL, "hold_critical": rule.hold in CRITICAL,
	}


static func _blocked(sample: Dictionary, now_ms: int) -> String:
	for key in REQUIRED_FLAGS:
		if typeof(sample.get(key)) != TYPE_BOOL or not sample[key]:
			return key
	for key in ["target_id", "current_target_id", "target_epoch", "current_target_epoch",
			"focus_epoch", "held_id", "sample_ms"]:
		if typeof(sample.get(key)) != TYPE_INT or sample[key] < 0:
			return key
	if sample.target_id == 0 or sample.current_target_id != sample.target_id:
		return "not_current"
	if sample.target_epoch != sample.current_target_epoch:
		return "target_epoch"
	if sample.sample_ms > now_ms or now_ms - sample.sample_ms > SAMPLE_MAX_AGE_MS:
		return "sample_time"
	if typeof(sample.get("action")) != TYPE_STRING or not RULES.has(sample.action):
		return "action"
	if typeof(sample.get("current_action")) != TYPE_STRING or sample.current_action != sample.action:
		return "current_action"
	var rule: Dictionary = RULES[sample.action]
	if typeof(sample.get("hand")) != TYPE_STRING or sample.hand != rule.hand:
		return "hand"
	if (sample.hand == "free") != (sample.held_id == 0):
		return "held_id"
	if typeof(sample.get("distance_m")) not in [TYPE_FLOAT, TYPE_INT]:
		return "distance_m"
	var distance_m: float = sample.distance_m
	if not is_finite(distance_m) or distance_m < 0 or distance_m > rule.reach:
		return "distance_m"
	return ""


func begin(pointer: int, sample: Dictionary, now_ms: int) -> Dictionary:
	if not _captured.is_empty():
		return {"state": "ignored", "reason": "busy"}
	if pointer < 0:
		return {"state": "blocked", "reason": "pointer"}
	var reason := _blocked(sample, now_ms)
	if not reason.is_empty():
		return {"state": "blocked", "reason": reason}
	if sample.sample_ms != now_ms:
		return {"state": "blocked", "reason": "resample_required"}
	for key in BINDINGS:
		_captured[key] = sample[key] # Validated primitives, not an alias to sample.
	_sequence += 1
	_owner = pointer
	_started_ms = now_ms
	_last_ms = now_ms
	_last_sample_ms = sample.sample_ms
	_edge_sample_ms = sample.sample_ms
	return {"state": "pressed", "ticket": _sequence}


## Feed changes while pressed AND during the confirmation dialog. A transient
## invalidation is terminal, even if the same target comes back into view.
func observe(sample: Dictionary, now_ms: int) -> Dictionary:
	if _captured.is_empty():
		return {"state": "idle"}
	if now_ms < _last_ms:
		return _stop("clock_reversed")
	var reason := _blocked(sample, now_ms)
	if not reason.is_empty():
		return _stop(reason)
	if sample.sample_ms < _last_sample_ms:
		return _stop("sample_reversed")
	for key in BINDINGS:
		if sample[key] != _captured[key]:
			return _stop("changed_" + key)
	_last_ms = now_ms
	_last_sample_ms = sample.sample_ms
	if not _pending.is_empty():
		if now_ms - _released_ms >= CONFIRM_TIMEOUT_MS:
			return _stop("confirm_expired")
		return {"state": "confirm_needed", "ticket": _sequence, "action": _pending}
	var elapsed := now_ms - _started_ms
	if elapsed >= PRESS_TIMEOUT_MS:
		return _stop("press_expired")
	return {"state": "pressed", "ticket": _sequence, "held_ms": elapsed}


func release(pointer: int, ticket: int, sample: Dictionary, now_ms: int) -> Dictionary:
	if _captured.is_empty() or pointer != _owner or ticket != _sequence or not _pending.is_empty():
		return {"state": "ignored"}
	var check := observe(sample, now_ms)
	if check.state != "pressed":
		return check
	if sample.sample_ms <= _edge_sample_ms or sample.sample_ms != now_ms:
		return _stop("resample_required")
	var rule: Dictionary = RULES[_captured.action]
	var long_press: bool = check.held_ms >= HOLD_MS
	var intent: String = rule.hold if long_press else rule.tap
	if intent.is_empty():
		return _stop("unsupported_hold") # Never fall back to the short action.
	if intent in CRITICAL:
		_pending = intent
		_released_ms = now_ms
		_edge_sample_ms = sample.sample_ms
		return {"state": "confirm_needed", "ticket": _sequence, "action": intent}
	return _proposal(intent, "hold" if long_press else "tap")


## Only a separate explicit affirmative input can answer a pending challenge.
func confirm(ticket: int, affirmative: Variant, sample: Dictionary, now_ms: int) -> Dictionary:
	if _pending.is_empty() or ticket != _sequence:
		return {"state": "ignored"}
	if typeof(affirmative) != TYPE_BOOL or not affirmative:
		return _stop("declined")
	var check := observe(sample, now_ms)
	if check.state != "confirm_needed":
		return check
	if sample.sample_ms <= _edge_sample_ms or sample.sample_ms != now_ms:
		return _stop("resample_required")
	return _proposal(_pending, "confirmed")


## A delayed cancel from a recycled finger ID must not abort a newer claim.
func cancel_contact(pointer: int, ticket: int) -> Dictionary:
	if _captured.is_empty() or pointer != _owner or ticket != _sequence or not _pending.is_empty():
		return {"state": "ignored"}
	return _stop("contact_cancelled")


## Focus lost, viewport changes, or dialog dismissed. Not a per-finger cancel.
func cancel() -> Dictionary:
	if _captured.is_empty():
		return {"state": "idle"}
	return _stop("cancelled")


func _clear() -> void:
	_captured.clear()
	_owner = -1
	_pending = ""


func _stop(reason: String) -> Dictionary:
	_clear()
	return {"state": "cancelled", "reason": reason}


func _proposal(intent: String, gesture: String) -> Dictionary:
	var result := {
		"state": "proposed", "action": intent, "gesture": gesture,
		"ticket": _sequence, "binding": _captured.duplicate(), "sample_ms": _last_sample_ms,
	}
	_clear()
	return result
