extends RefCounted
## Offline navigation and typed in-memory preferences. No service or persistence adapters.

const DOCK := ["map", "messages", "camera", "settings"]
const FOLDERS := {
	"media": ["gallery", "music"],
	"utilities": ["contacts", "calls", "weather", "clock"],
}
const FOLDER_LABELS := {"media": "Расонаҳо", "utilities": "Абзорҳо"}
const APP_LABELS := {
	"map": "Харита", "messages": "Паёмҳо", "camera": "Камера", "settings": "Танзимот",
	"gallery": "Галерея", "music": "Мусиқӣ", "contacts": "Тамосҳо",
	"calls": "Зангҳо", "weather": "Обу ҳаво", "clock": "Соат",
}
const SCHEMA_VERSION := 1


static func initial() -> Dictionary:
	return {"folder": "", "app": "", "quick": false, "volume": 50,
		"quiet": false, "reduce_motion": false}


static func page(state: Dictionary) -> String:
	if state.quick:
		return "quick"
	if state.app != "":
		return "app"
	if state.folder != "":
		return "folder"
	return "home"


static func transition(current: Dictionary, action: String, value: Variant = null) -> Dictionary:
	var next := current.duplicate()
	match action:
		"open_folder":
			if page(current) != "home" or typeof(value) != TYPE_STRING or not FOLDERS.has(value):
				return current
			next.folder = value
		"open_app":
			if typeof(value) != TYPE_STRING or not APP_LABELS.has(value):
				return current
			if page(current) == "home" and value in DOCK:
				next.app = value
			elif page(current) == "folder" and value in FOLDERS[current.folder]:
				next.app = value
			else:
				return current
		"quick":
			next.quick = true
		"back":
			if current.quick:
				next.quick = false
			elif current.app != "":
				next.app = ""
			elif current.folder != "":
				next.folder = ""
		"home":
			next.quick = false
			next.app = ""
			next.folder = ""
		"set_volume":
			if not current.quick or typeof(value) != TYPE_INT or value < 0 or value > 100:
				return current
			next.volume = value
		"set_quiet", "set_motion":
			if not current.quick or typeof(value) != TYPE_BOOL:
				return current
			next["quiet" if action == "set_quiet" else "reduce_motion"] = value
		_:
			return current
	return next


static func preferences(state: Dictionary) -> Dictionary:
	return {"version": SCHEMA_VERSION, "volume": state.volume,
		"quiet": state.quiet, "reduce_motion": state.reduce_motion}


static func parse_preferences_fixture(value: Variant) -> Dictionary:
	## In-memory Dictionary contract only, not a JSON decoder or save loader.
	if typeof(value) != TYPE_DICTIONARY or value.size() != 4:
		return {"ok": false, "reason": "shape"}
	for key in ["version", "volume", "quiet", "reduce_motion"]:
		if not value.has(key):
			return {"ok": false, "reason": "shape"}
	if typeof(value.version) != TYPE_INT or value.version != SCHEMA_VERSION:
		return {"ok": false, "reason": "version"}
	if typeof(value.volume) != TYPE_INT or value.volume < 0 or value.volume > 100:
		return {"ok": false, "reason": "volume"}
	if typeof(value.quiet) != TYPE_BOOL or typeof(value.reduce_motion) != TYPE_BOOL:
		return {"ok": false, "reason": "flags"}
	return {"ok": true, "preferences": {"version": value.version, "volume": value.volume,
		"quiet": value.quiet, "reduce_motion": value.reduce_motion}}
