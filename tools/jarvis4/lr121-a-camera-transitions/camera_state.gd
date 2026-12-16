extends RefCounted
## Intent state and bounded placement math. Never obtains or writes a Camera3D.

enum Mode { FIRST, THIRD, PHONE }
enum Request { INVALID, STALE, UNCHANGED, BLOCKED, PENDING }
const RADIUS := 0.22
const WALL_MARGIN := 0.055
const MIN_EYE := 0.60
const MIN_THIRD := 0.64
const MAX_PITCH := 1.18

var _mode := Mode.THIRD
var _return_mode := Mode.THIRD
var _requested := Mode.THIRD
var _last_serial := -1
var _pending_serial := -1
var _phone_allowed := true


func mode() -> int:
	return _mode


func pending_serial() -> int:
	return _pending_serial


## A newer valid intent supersedes a pending one, even when it is a no-op.
func request(target: int, serial: int) -> int:
	if target < Mode.FIRST or target > Mode.PHONE or serial < 0:
		return Request.INVALID
	if serial <= _last_serial:
		return Request.STALE
	_last_serial = serial
	_pending_serial = -1
	if target == Mode.PHONE and not _phone_allowed:
		return Request.BLOCKED
	if target == _mode:
		return Request.UNCHANGED
	_requested = target
	_pending_serial = serial
	return Request.PENDING


func close_phone(serial: int) -> int:
	# Also cancels an in-flight phone opening without changing the current view.
	return request(_return_mode if _mode == Mode.PHONE else _mode, serial)


func commit(serial: int) -> bool:
	if _pending_serial < 0 or serial != _pending_serial:
		return false
	_pending_serial = -1
	if _requested == Mode.PHONE:
		if not _phone_allowed:
			return false
		_return_mode = _mode
	_mode = _requested
	return true


func set_phone_allowed(allowed: bool) -> void:
	_phone_allowed = allowed
	if not allowed:
		if _pending_serial >= 0 and _requested == Mode.PHONE:
			_pending_serial = -1
		if _mode == Mode.PHONE:
			_mode = _return_mode
			_pending_serial = -1


## Probe returns {ok, occupied, hit, distance}. Both casts are read-only.
func solve(anchor: Vector3, yaw: float, pitch: float, probe: Callable) -> Dictionary:
	if not anchor.is_finite() or not is_finite(yaw) or not is_finite(pitch) or not probe.is_valid():
		return _hidden("invalid_input")
	yaw = wrapf(yaw, -PI, PI)
	pitch = clampf(pitch, -MAX_PITCH, MAX_PITCH)
	var forward := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var eye_offset := Vector3.UP * (1.44 if _mode == Mode.PHONE else 1.56)
	var head := _cast(anchor, eye_offset, probe)
	if not head["ok"]:
		return _hidden("eye_" + String(head["reason"]))
	if head["distance"] < MIN_EYE:
		return _hidden("eye_clearance")
	var position := anchor + Vector3.UP * float(head["distance"])
	var clipped: bool = head["hit"]
	var effective := _mode
	var reason := "clamped" if clipped else "clear"
	if _mode == Mode.THIRD:
		var boom_offset := -forward * 4.1 + Vector3.UP * 0.38
		var arm := _cast(position, boom_offset, probe)
		if not arm["ok"]:
			return _hidden("arm_" + String(arm["reason"]))
		if arm["distance"] < MIN_THIRD:
			effective = Mode.FIRST
			clipped = true
			reason = "third_fallback"
		else:
			position += boom_offset.normalized() * float(arm["distance"])
			clipped = clipped or arm["hit"]
			reason = "clamped" if clipped else "clear"
	return {
		"visible": true, "mode": _mode, "effective": effective, "reason": reason,
		"position": position, "forward": forward, "clipped": clipped,
		"fov": [76.0, 68.0, 54.0][effective],
	}


func _cast(origin: Vector3, offset: Vector3, probe: Callable) -> Dictionary:
	var length := offset.length()
	var raw: Variant = probe.call(origin, origin + offset, RADIUS)
	if not raw is Dictionary:
		return {"ok": false, "reason": "probe_error"}
	var ok: Variant = raw.get("ok")
	# Comparing a non-boolean Variant to true can raise inside GDScript.
	if not ok is bool or not ok or not raw.get("hit") is bool or not raw.get("occupied") is bool:
		return {"ok": false, "reason": "probe_error"}
	if raw["occupied"]:
		return {"ok": false, "reason": "occupied"}
	var distance: Variant = raw.get("distance")
	if not (distance is float or distance is int) or not is_finite(distance) or distance < 0.0 or distance > length + 0.00001:
		return {"ok": false, "reason": "probe_error"}
	var hit: bool = raw["hit"]
	if not hit and not is_equal_approx(float(distance), length):
		return {"ok": false, "reason": "probe_error"}
	var stop := maxf(0.0, minf(float(distance), length) - WALL_MARGIN) if hit else length
	return {"ok": true, "distance": stop, "hit": hit}


func _hidden(reason: String) -> Dictionary:
	return {"visible": false, "mode": _mode, "reason": reason}
