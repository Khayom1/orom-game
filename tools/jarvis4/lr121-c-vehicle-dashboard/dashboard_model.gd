extends RefCounted
## Pure, synthetic-only decisions. A preview intent can never perform or authorize an action.

const SOURCE := "orom.synthetic.vehicle.dashboard"
const VERSION := 1
const FIXTURE_IDS := ["parked", "moving", "blocked", "safe_exit", "mock_granted"]
const FIXTURE_LABELS := {
	"parked": "Дар истгоҳ, бе ронанда",
	"moving": "Дар ҳаракат, бо ронанда",
	"blocked": "Монеа дар назди дар",
	"safe_exit": "Истода, баромад озод",
	"mock_granted": "Иҷозати шартӣ (намуна)",
}
const SNAPSHOTS := {
	"parked": [0, "outside", true, true, 82, 94, "not_granted"],
	"moving": [42, "seated", true, true, 73, 89, "unavailable"],
	"blocked": [0, "seated", false, false, 28, 45, "not_granted"],
	"safe_exit": [0, "seated", true, true, 65, 77, "unknown"],
	"mock_granted": [0, "outside", false, true, 18, 38, "approved_mock"],
}
const AUTHORITY := ["unknown", "not_granted", "unavailable", "approved_mock"]
const FIELDS := ["version", "source", "fixture", "speed_kph", "position",
	"entry_clear", "exit_clear", "brakes_pct", "body_pct", "tow_authority"]


static func fixture(id: String) -> Dictionary:
	if not SNAPSHOTS.has(id):
		return {}
	var row: Array = SNAPSHOTS[id]
	return {"version": VERSION, "source": SOURCE, "fixture": id, "speed_kph": row[0],
		"position": row[1], "entry_clear": row[2], "exit_clear": row[3],
		"brakes_pct": row[4], "body_pct": row[5], "tow_authority": row[6]}


static func validate(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY or value.size() != FIELDS.size():
		return false
	for key in FIELDS:
		if not value.has(key):
			return false
	if typeof(value.version) != TYPE_INT or value.version != VERSION:
		return false
	if typeof(value.source) != TYPE_STRING or value.source != SOURCE:
		return false
	if typeof(value.fixture) != TYPE_STRING or value.fixture not in FIXTURE_IDS:
		return false
	if typeof(value.position) != TYPE_STRING or value.position not in ["outside", "seated"]:
		return false
	if typeof(value.tow_authority) != TYPE_STRING or value.tow_authority not in AUTHORITY:
		return false
	if typeof(value.entry_clear) != TYPE_BOOL or typeof(value.exit_clear) != TYPE_BOOL:
		return false
	return (_bounded_int(value.speed_kph, 250) and _bounded_int(value.brakes_pct, 100)
		and _bounded_int(value.body_pct, 100))


static func _bounded_int(value: Variant, maximum: int) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value <= maximum


static func _access(value: Dictionary, enter: bool) -> String:
	if value.speed_kph != 0:
		return "moving"
	if enter and value.position != "outside":
		return "already_inside"
	if not enter and value.position != "seated":
		return "already_outside"
	if enter and not value.entry_clear:
		return "entry_obstructed"
	if not enter and not value.exit_clear:
		return "exit_obstructed"
	return "allowed"


static func assessment(value: Variant) -> Dictionary:
	if not validate(value):
		return {"valid": false, "entry": "invalid", "exit": "invalid",
			"tow_authority": "unknown"}
	return {"valid": true, "entry": _access(value, true), "exit": _access(value, false),
		"tow_authority": value.tow_authority}


static func intent(value: Variant, action: String) -> Dictionary:
	var report := assessment(value)
	var outcome := {"action": action, "state": "blocked", "reason": "invalid",
		"tow_authority": report.tow_authority, "performed": false}
	if not report.valid:
		return outcome
	match action:
		"entry", "exit":
			outcome.reason = report[action]
			if outcome.reason == "allowed":
				outcome.state = "preview_only"
		"tow":
			if value.speed_kph != 0:
				outcome.reason = "moving"
			elif value.position != "outside":
				outcome.reason = "already_inside"
			else:
				outcome.state = "draft_only"
				outcome.reason = "not_sent"
		_:
			outcome.reason = "unsupported"
	return outcome
