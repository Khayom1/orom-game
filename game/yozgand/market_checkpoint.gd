extends Node
## Solo only. Independent from archives, multiplayer tickets and phone files.
## This stores a small, versioned ledger, never a scene, object or path from disk.
const SAVE_PATH := "user://yozgand-panj-market-v1.json"
const VERSION := 1
const CAP := 1000000000000 # milliseconds of active play; also keeps JSON integers exact
const INTERVAL := 20.
const KEYS := ["version", "elapsed_ms", "docket_day", "last_completion_day", "payments"]
const Day := preload("res://game/yozgand/market_day.gd")

var _clock: RefCounted
var _path := SAVE_PATH
var _prior: Dictionary = {}
var _remaining := INTERVAL
var _armed := false

func setup(clock: RefCounted, path: String = SAVE_PATH) -> void:
	_clock = clock
	_path = path
	var saved := read_file(_path)
	if not saved.is_empty():
		_clock.elapsed = float(saved.elapsed_ms) / 1000.
		_clock.docket_day = saved.docket_day
		_clock.last_completion_day = saved.last_completion_day
		_clock.payments = saved.payments
	_prior = _current()
	_armed = true

func _current() -> Dictionary:
	if not is_instance_valid(_clock) or not is_finite(_clock.elapsed): return {}
	return validated({
		"version": VERSION,
		"elapsed_ms": roundi(_clock.elapsed * 1000.),
		"docket_day": _clock.docket_day,
		"last_completion_day": _clock.last_completion_day,
		"payments": _clock.payments,
	})

func flush() -> bool:
	if not _armed: return false
	var next := _current()
	if next.is_empty(): return false
	if next == _prior: return true
	if not write_file(_path, next): return false
	_prior = next
	return true

func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0.:
		_remaining = INTERVAL
		flush()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		flush()

func _exit_tree() -> void:
	flush()

static func _fits(value: Variant, lo: int, hi: int) -> bool:
	if not (value is int or value is float): return false
	var f := float(value)
	return is_finite(f) and f >= lo and f <= hi and f == floorf(f)

static func validated(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() != KEYS.size(): return {}
	for k: String in KEYS:
		if not raw.has(k): return {}
	if not _fits(raw.version, VERSION, VERSION) or not _fits(raw.elapsed_ms, 0, CAP): return {}
	@warning_ignore("integer_division")
	var day := (Day.START + int(raw.elapsed_ms) / 1000) / Day.DAY
	if not _fits(raw.docket_day, -1, day) or not _fits(raw.last_completion_day, -1, day): return {}
	if not _fits(raw.payments, 0, int(raw.last_completion_day) + 1): return {}
	var count := int(raw.payments)
	var completed := int(raw.last_completion_day)
	var docket := int(raw.docket_day)
	if (completed == -1) != (count == 0) or (docket != -1 and docket <= completed): return {}
	return {"version":VERSION, "elapsed_ms":int(raw.elapsed_ms), "docket_day":docket,
		"last_completion_day":completed, "payments":count}

static func read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 2 or file.get_length() > 1024: return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK: return {}
	return validated(json.data)

static func write_file(path: String, raw: Dictionary) -> bool:
	var data := validated(raw)
	if data.is_empty(): return false
	var temp := path + ".pending"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null: return false
	var complete := file.store_string(JSON.stringify(data))
	file.flush()
	complete = complete and file.get_error() == OK
	file.close()
	# Keep previous save on partial write or rename failure.
	if complete:
		complete = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),
			ProjectSettings.globalize_path(path)) == OK
	if not complete: DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
	return complete
