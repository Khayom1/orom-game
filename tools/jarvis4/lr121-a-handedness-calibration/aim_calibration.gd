extends RefCounted
## Stateless camera consumer contract apart from local calibration revision and receipt ordering.

const MIN_GAIN := 0.25
const MAX_GAIN := 2.5
const BASE_RAD_PER_PX := 0.006
const MAX_RAW_AXIS := 4096.0
const RAW_SPACE := "raw_screen_px"
const CALIBRATED_SPACE := "calibrated_radians"
var _gain := 1.0
var _revision := 0
var _last_applied := -1


func gain() -> float:
	return _gain


func revision() -> int:
	return _revision


func set_gain(value: float) -> bool:
	if not is_finite(value) or value < MIN_GAIN or value > MAX_GAIN:
		return false
	if _gain != value:
		_gain = value
		_revision += 1
	return true


static func raw_packet(delta: Vector2, sequence: int, calibration_revision: int) -> Dictionary:
	return {"space": RAW_SPACE, "delta": delta, "sequence": sequence, "revision": calibration_revision}


func calibrate(packet: Variant) -> Dictionary:
	if not packet is Dictionary:
		return _refuse("invalid_packet")
	var space: Variant = packet.get("space")
	if not space is String:
		return _refuse("invalid_packet")
	if space != RAW_SPACE:
		return _refuse("not_raw_screen_pixels")
	var sequence: Variant = packet.get("sequence")
	var revision_value: Variant = packet.get("revision")
	var delta: Variant = packet.get("delta")
	if not sequence is int or not revision_value is int or not delta is Vector2:
		return _refuse("invalid_packet")
	if sequence < 0 or revision_value < 0 or not delta.is_finite() or absf(delta.x) > MAX_RAW_AXIS or absf(delta.y) > MAX_RAW_AXIS:
		return _refuse("invalid_sample")
	if revision_value != _revision:
		return _refuse("stale_calibration")
	if sequence <= _last_applied:
		return _refuse("replayed_sample")
	_last_applied = sequence
	return {
		"accepted": true, "space": CALIBRATED_SPACE, "sequence": sequence,
		"revision": revision_value, "rotation": delta * (BASE_RAD_PER_PX * _gain),
	}


static func _refuse(reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason}
