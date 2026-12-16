extends RefCounted

const Provider = preload("res://demo_provider.gd")
const Compat = preload("res://compatibility.gd")
const SLOT: String = "demo-slot-a"
const CASES: Array[String] = [
	"current", "legacy", "future", "empty", "recover", "wrong_backup",
	"offline", "bad_settings", "future_settings", "wrong_main"
]
const TITLES: Dictionary = {
	"current": "Сабти нави намунавӣ",
	"legacy": "Сабти версияи пешина",
	"future": "Версияи навтар, номувофиқ",
	"empty": "Сабт вуҷуд надорад",
	"recover": "Сабти асосӣ хонда нашуд",
	"wrong_backup": "Нусхаи сабти дигар",
	"offline": "Манбаи намунавӣ дастнорас",
	"bad_settings": "Танзимоти намоиш нодуруст",
	"future_settings": "Версияи дигари танзимот",
	"wrong_main": "Сабти асосӣ ба ҷой мувофиқ нест",
}


static func world(role: String = "primary", version: int = 2, slot: String = SLOT) -> Dictionary:
	var data: Dictionary = {"place":"demo-hills", "minute":30} if version == 1 else {
		"location":"demo-shore", "checkpoint_minute":35
	}
	return {"marker":Compat.WORLD_MARKER, "slot":slot, "role":role, "version":version, "world":data}


static func appearance(version: int = 1) -> Dictionary:
	return {"marker":Compat.APPEARANCE_MARKER, "version":version,
		"display":{"font_percent":125, "high_contrast":true}}


static func make(case_id: String) -> Provider:
	var primary: Provider.Reading = Provider.Reading.new(Provider.ReadState.READABLE, world())
	var backup: Provider.Reading = Provider.Reading.new(Provider.ReadState.ABSENT)
	var prefs: Provider.Reading = Provider.Reading.new(Provider.ReadState.READABLE, appearance())
	match case_id:
		"legacy":
			primary = Provider.Reading.new(Provider.ReadState.READABLE, world("primary", 1))
		"future":
			primary = Provider.Reading.new(Provider.ReadState.READABLE, world("primary", 3))
			backup = Provider.Reading.new(Provider.ReadState.READABLE, world("backup"))
		"empty":
			primary = Provider.Reading.new(Provider.ReadState.ABSENT)
		"recover":
			primary = Provider.Reading.new(Provider.ReadState.UNREADABLE)
			backup = Provider.Reading.new(Provider.ReadState.READABLE, world("backup", 1))
		"wrong_backup":
			primary = Provider.Reading.new(Provider.ReadState.UNREADABLE)
			backup = Provider.Reading.new(Provider.ReadState.READABLE, world("backup", 2, "demo-other"))
		"offline":
			primary = Provider.Reading.new(Provider.ReadState.UNAVAILABLE)
			backup = Provider.Reading.new(Provider.ReadState.UNAVAILABLE)
		"bad_settings":
			prefs = Provider.Reading.new(Provider.ReadState.READABLE, world())
		"future_settings":
			prefs = Provider.Reading.new(Provider.ReadState.READABLE, appearance(2))
		"wrong_main":
			primary = Provider.Reading.new(Provider.ReadState.READABLE, world("primary", 2, "demo-other"))
			backup = Provider.Reading.new(Provider.ReadState.READABLE, world("backup"))
		"current":
			pass
		_:
			return null
	return Provider.new(SLOT, primary, backup, prefs)
