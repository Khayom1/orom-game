extends RefCounted
## Inert provider snapshots and a caller-injected synthetic minute; never queries real services.

const VERSION := 1
const LIMIT_TICK := 10079
const EXPIRY := {"weather": 30, "clock": 5, "music": 60}
const SOURCE := {
	"weather": "orom.synthetic.weather", "clock": "orom.synthetic.clock", "music": "orom.synthetic.music",
}
const CONDITIONS := ["clear", "cloudy", "rain"]
const CATALOG := {
	"ridge": {"title": "Боди кӯҳ", "duration": 104},
	"river": {"title": "Оҳанги дарё", "duration": 87},
	"garden": {"title": "Субҳи боғ", "duration": 126},
}
const CASE_IDS := ["morning", "midnight", "mixed", "invalid"]
const CASE_LABELS := {
	"morning": "Субҳи намунавӣ", "midnight": "Наздики нисфи шаб",
	"mixed": "Додаҳои қисман дастрас", "invalid": "Додаҳои номуътабар",
}


static func _sample(kind: String, observed_at: int, payload: Dictionary) -> Dictionary:
	return {"version": VERSION, "source": SOURCE[kind], "observed_at": observed_at, "payload": payload}


static func fixture(id: String) -> Dictionary:
	match id:
		"morning":
			return {"tick": 540, "sources": {
				"weather": _sample("weather", 540, {"condition": "clear", "temperature": 24}),
				"clock": _sample("clock", 540, {"day": 1, "minute": 540}),
				"music": _sample("music", 540, {"track_ids": ["ridge", "river", "garden"]}),
			}}
		"midnight":
			return {"tick": 1439, "sources": {
				"weather": _sample("weather", 1410, {"condition": "rain", "temperature": -2}),
				"clock": _sample("clock", 1439, {"day": 1, "minute": 1439}),
				"music": _sample("music", 1437, {"track_ids": ["river", "garden"]}),
			}}
		"mixed":
			return {"tick": 540, "sources": {
				"weather": _sample("weather", 508, {"condition": "cloudy", "temperature": 11}),
				"clock": _sample("clock", 540, {"day": 1, "minute": 540}),
			}}
		"invalid":
			return {"tick": 620, "sources": {
				"weather": _sample("weather", 621, {"condition": "rain", "temperature": 17}),
				"music": _sample("music", 620, {"track_ids": ["ridge", "ridge"]}),
			}}
	return {}


static func _exact_keys(value: Variant, keys: Array) -> bool:
	if typeof(value) != TYPE_DICTIONARY or value.size() != keys.size():
		return false
	for key in keys:
		if not value.has(key):
			return false
	return true


static func _bounded(value: Variant, minimum: int, maximum: int) -> bool:
	return typeof(value) == TYPE_INT and value >= minimum and value <= maximum


static func valid_tick(tick: Variant) -> bool:
	return _bounded(tick, 0, LIMIT_TICK)


static func _valid_payload(kind: String, value: Variant) -> bool:
	match kind:
		"weather":
			return (_exact_keys(value, ["condition", "temperature"]) and typeof(value.condition) == TYPE_STRING
				and value.condition in CONDITIONS and _bounded(value.temperature, -60, 60))
		"clock":
			return (_exact_keys(value, ["day", "minute"]) and _bounded(value.day, 1, 999)
				and _bounded(value.minute, 0, 1439))
		"music":
			if (not _exact_keys(value, ["track_ids"]) or typeof(value.track_ids) != TYPE_ARRAY
					or value.track_ids.is_empty() or value.track_ids.size() > CATALOG.size()):
				return false
			var seen: Dictionary = {}
			for id in value.track_ids:
				if typeof(id) != TYPE_STRING or not CATALOG.has(id) or seen.has(id):
					return false
				seen[id] = true
			return true
	return false


static func read_widget(kind: String, value: Variant, tick: Variant) -> Dictionary:
	if not EXPIRY.has(kind) or not valid_tick(tick):
		return {"status": "invalid"}
	if value == null:
		return {"status": "missing"}
	if (not _exact_keys(value, ["version", "source", "observed_at", "payload"])
			or typeof(value.version) != TYPE_INT or value.version != VERSION
			or typeof(value.source) != TYPE_STRING or value.source != SOURCE[kind]
			or not valid_tick(value.observed_at) or not _valid_payload(kind, value.payload)):
		return {"status": "invalid"}
	var age: int = tick - value.observed_at
	if age < 0:
		return {"status": "future"}
	if age >= EXPIRY[kind]:
		return {"status": "stale"}
	if kind == "clock":
		var elapsed: int = value.payload.minute + age
		@warning_ignore("integer_division")
		var days: int = elapsed / 1440
		var minute_of_day: int = elapsed % 1440
		@warning_ignore("integer_division")
		var hours: int = minute_of_day / 60
		return {"status": "ready", "data": {"day": value.payload.day + days,
			"time": "%02d:%02d" % [hours, minute_of_day % 60]}}
	return {"status": "ready", "data": value.payload.duplicate(true)}


static func project(sources: Variant, tick: Variant) -> Dictionary:
	if typeof(sources) != TYPE_DICTIONARY:
		return {"weather": {"status": "invalid"}, "clock": {"status": "invalid"}, "music": {"status": "invalid"}}
	var result: Dictionary = {}
	for kind in EXPIRY:
		result[kind] = read_widget(kind, sources.get(kind), tick)
	return result


static func choose_track(music: Dictionary, index: Variant, delta: Variant = 0) -> Dictionary:
	if (music.get("status") != "ready" or not _valid_payload("music", music.get("data"))
			or not _bounded(index, 0, CATALOG.size() - 1)
			or not _bounded(delta, -1, 1) or index >= music.data.track_ids.size()):
		return {"available": false}
	var count: int = music.data.track_ids.size()
	var chosen: int = (index + delta + count) % count
	var id: String = music.data.track_ids[chosen]
	return {"available": true, "index": chosen, "count": count,
		"title": CATALOG[id].title, "duration": CATALOG[id].duration}
