extends RefCounted
## Typed, injected, in-memory snapshot boundary. No storage methods exist here.

enum ReadState { ABSENT, READABLE, UNREADABLE, UNAVAILABLE }


class Reading:
	extends RefCounted
	var state: int
	var _payload: Variant

	func _init(read_state: int, payload: Variant = null) -> void:
		state = read_state
		_payload = _copy(payload)

	func _copy(value: Variant) -> Variant:
		if value is Dictionary or value is Array:
			return value.duplicate(true)
		return value

	func payload_copy() -> Variant:
		return _copy(_payload)


var _slot: String
var _main: Reading
var _backup: Reading
var _appearance: Reading


func _init(slot: String, main: Reading, backup: Reading, appearance: Reading) -> void:
	_slot = slot
	_main = _clone(main)
	_backup = _clone(backup)
	_appearance = _clone(appearance)


func _clone(reading: Reading) -> Reading:
	return Reading.new(reading.state, reading.payload_copy()) if reading != null else Reading.new(ReadState.UNAVAILABLE)


func expected_slot() -> String:
	return _slot


func main_snapshot() -> Reading:
	return _clone(_main)


func backup_snapshot() -> Reading:
	return _clone(_backup)


func appearance_settings() -> Reading:
	return _clone(_appearance)
