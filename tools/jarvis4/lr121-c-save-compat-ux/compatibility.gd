extends RefCounted
## The schemas and migration are fictional. The output is only a UI projection.

const Provider = preload("res://demo_provider.gd")
const WORLD_MARKER: String = "orom.j4.fictional-world"
const APPEARANCE_MARKER: String = "orom.j4.fictional-appearance"
const LOCATIONS: Dictionary = {"demo-shore": "Соҳили намунавӣ", "demo-hills": "Теппаҳои намунавӣ"}
const READY: Array[String] = ["current", "legacy_preview"]
const RECOVERABLE: Array[String] = ["absent", "unreadable", "malformed"]
const APPEARANCE_DEFAULT: Dictionary = {"font_percent": 100, "high_contrast": false}


static func _row(input: Variant, fields: Array[String]) -> bool:
	if typeof(input) != TYPE_DICTIONARY or input.size() != fields.size():
		return false
	for field: String in fields:
		if not input.has(field):
			return false
	return true


static func _same_string(value: Variant, expected: String) -> bool:
	return typeof(value) == TYPE_STRING and value == expected


static func _slot_valid(slot: String) -> bool:
	if not slot.begins_with("demo-") or slot.length() < 6 or slot.length() > 32:
		return false
	for i: int in range(5, slot.length()):
		var code: int = slot.unicode_at(i)
		if not (code == 45 or (code >= 48 and code <= 57) or (code >= 97 and code <= 122)):
			return false
	return true


static func _read_status(reading: Provider.Reading) -> String:
	if reading == null:
		return "unavailable"
	match reading.state:
		Provider.ReadState.ABSENT:
			return "absent"
		Provider.ReadState.UNAVAILABLE:
			return "unavailable"
		Provider.ReadState.UNREADABLE:
			return "unreadable"
		Provider.ReadState.READABLE:
			return "readable"
	return "unavailable"


static func _world(reading: Provider.Reading, slot: String, role: String) -> Dictionary:
	var status: String = _read_status(reading)
	if status != "readable":
		return {"status": status}
	var data: Variant = reading.payload_copy()
	if not _row(data, ["marker", "slot", "role", "version", "world"]):
		return {"status": "malformed"}
	if not _same_string(data.marker, WORLD_MARKER) or typeof(data.version) != TYPE_INT:
		return {"status": "malformed"}
	if not _same_string(data.slot, slot) or not _same_string(data.role, role):
		return {"status": "identity_mismatch"}
	if data.version not in [1, 2]:
		return {"status": "unsupported"}
	var place: Variant
	var minute: Variant
	if data.version == 1:
		if not _row(data.world, ["place", "minute"]):
			return {"status": "malformed"}
		place = data.world.place
		minute = data.world.minute
	else:
		if not _row(data.world, ["location", "checkpoint_minute"]):
			return {"status": "malformed"}
		place = data.world.location
		minute = data.world.checkpoint_minute
	if typeof(place) != TYPE_STRING or not LOCATIONS.has(place) or typeof(minute) != TYPE_INT or minute < 0 or minute >= 1440:
		return {"status": "malformed"}
	return {
		"status": "legacy_preview" if data.version == 1 else "current",
		"source_version": data.version, "display_version": 2,
		"preview": {"location": str(LOCATIONS[place]), "checkpoint_minute": minute},
	}


static func _appearance(reading: Provider.Reading) -> Dictionary:
	var read_status: String = _read_status(reading)
	if read_status != "readable":
		return {"status": read_status, "settings": APPEARANCE_DEFAULT.duplicate()}
	var data: Variant = reading.payload_copy()
	if not _row(data, ["marker", "version", "display"]):
		return {"status": "malformed", "settings": APPEARANCE_DEFAULT.duplicate()}
	if not _same_string(data.marker, APPEARANCE_MARKER) or typeof(data.version) != TYPE_INT:
		return {"status": "malformed", "settings": APPEARANCE_DEFAULT.duplicate()}
	if data.version != 1:
		return {"status": "unsupported", "settings": APPEARANCE_DEFAULT.duplicate()}
	if not _row(data.display, ["font_percent", "high_contrast"]) or typeof(data.display.font_percent) != TYPE_INT or (
		data.display.font_percent not in [100, 125, 150]
	) or typeof(data.display.high_contrast) != TYPE_BOOL:
		return {"status": "malformed", "settings": APPEARANCE_DEFAULT.duplicate()}
	return {"status": "accepted", "settings": data.display.duplicate()}


static func begin(source: Provider) -> Dictionary:
	if source == null:
		return {"phase":"summary", "step":0, "selected":"", "main":{"status":"unavailable"},
			"backup":{"status":"unavailable"}, "appearance":_appearance(null)}
	var slot: String = source.expected_slot()
	var main: Dictionary = {"status": "identity_mismatch"}
	var backup: Dictionary = {"status": "identity_mismatch"}
	if _slot_valid(slot):
		main = _world(source.main_snapshot(), slot, "primary")
		backup = _world(source.backup_snapshot(), slot, "backup")
	return {"phase":"summary", "step":0, "selected":"", "main":main, "backup":backup,
		"appearance":_appearance(source.appearance_settings())}


static func view(state: Dictionary) -> Dictionary:
	var actions: Array[String] = []
	var status: String = state.main.status
	var record: Dictionary = {}
	match str(state.phase):
		"summary":
			if state.main.status in READY:
				actions = ["open_main"]
			elif state.main.status in RECOVERABLE and state.backup.status in READY:
				actions = ["review_backup"]
		"backup_review":
			status = "backup_review"
			actions = ["open_backup", "cancel"]
		"loading":
			status = "loading"
			actions = ["next", "cancel"]
		"display":
			status = "display"
			record = (state.main if state.selected == "primary" else state.backup).duplicate(true)
			actions = ["back"]
	return {"phase":state.phase, "status":status, "step":state.step, "record":record,
		"selected":state.selected, "backup_status":state.backup.status,
		"appearance":state.appearance.duplicate(true), "actions":actions}


static func step(state: Dictionary, action: String) -> Dictionary:
	if action not in view(state).actions:
		return state
	var next: Dictionary = state.duplicate()
	match action:
		"open_main", "open_backup":
			next.selected = "primary" if action == "open_main" else "backup"
			next.phase = "loading"
			next.step = 1
		"review_backup":
			next.phase = "backup_review"
		"cancel", "back":
			next.phase = "summary"
			next.step = 0
			next.selected = ""
		"next":
			if state.step == 1:
				next.step = 2
			else:
				next.phase = "display"
				next.step = 0
	return next
