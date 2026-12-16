extends RefCounted
## Display-only state machine. No game APIs, actual stock, fees, clock or saves.

const IDS: Array[String] = [
	"workshop_ready", "workshop_closed", "workshop_no_staff", "workshop_unknown",
	"workshop_parts_hold", "workshop_stale", "civic_bakery", "civic_shop",
	"civic_clinic", "civic_school"
]
const FIXTURES: Dictionary = {
	"workshop_ready": ["Устохона · тормоз ва равған", "workshop", "open", "present", true, true],
	"workshop_closed": ["Устохона · баста", "workshop", "closed", "present", true, true],
	"workshop_no_staff": ["Устохона · усто нест", "workshop", "open", "absent", true, true],
	"workshop_unknown": ["Устохона · ҳузур тасдиқ нашудааст", "workshop", "open", "unknown", true, true],
	"workshop_parts_hold": ["Устохона · қисм тасдиқ нашудааст", "workshop", "open", "present", true, false],
	"workshop_stale": ["Устохона · ташхиси кӯҳна", "workshop", "open", "present", false, true],
	"civic_bakery": ["Нонвойхона · намунаи кушода", "civic", "open", "present", false, false],
	"civic_shop": ["Дӯкон · корманд нест", "civic", "open", "absent", false, false],
	"civic_clinic": ["Дармонгоҳ · тасдиқ нашудааст", "civic", "unknown", "unknown", false, false],
	"civic_school": ["Мактаб · хатои маълумот", "civic", "unknown", "unknown", false, false],
}
const GOLDEN: Dictionary = {
	"minutes": 84,
	"pad_sets": 2,
	"brake_fluid_units": 1,
	"oil_units": 1,
	"fee_minor_units": null,
	"revision_before": 17,
	"candidate_revision": 18,
	"fuel_ml": 28703,
	"brakes_reading": 2400,
	"engine_reading": 7800,
}
const CLOCK_START: int = 900
const CLOCK_STEP: int = 5
const QUOTE_LIFE: int = 15
const AUTHORITY_CUTOFF: int = 945
const CLOCK_LIMIT: int = 950


static func label(fixture_id: String) -> String:
	return str(FIXTURES.get(fixture_id, ["Намунаи номаълум"])[0])


static func begin(fixture_id: String) -> Dictionary:
	var known: bool = FIXTURES.has(fixture_id)
	return {
		"id": fixture_id if known else "",
		"phase": "summary" if known else "invalid",
		"at": CLOCK_START,
		"expiry": -1,
		"retry_pending": false,
		"civic_lookup_done": false,
	}


static func gate(state: Dictionary) -> String:
	var row: Array = FIXTURES.get(str(state.get("id", "")), [])
	if row.is_empty():
		return "invalid"
	if int(state.at) >= AUTHORITY_CUTOFF:
		return "authority_stale"
	if row[2] == "closed":
		return "closed"
	if row[2] != "open":
		return "hours_unknown"
	if row[3] == "absent":
		return "no_staff"
	if row[3] != "present":
		return "staff_unknown"
	return "available"


static func _diagnosis(state: Dictionary, row: Array) -> bool:
	return row[4] and int(state.at) < AUTHORITY_CUTOFF


static func _eligible(state: Dictionary, row: Array) -> bool:
	return row[1] == "workshop" and gate(state) == "available" and _diagnosis(state, row) and row[5]


static func actions(state: Dictionary) -> Array[String]:
	var row: Array = FIXTURES.get(str(state.get("id", "")), [])
	var result: Array[String] = []
	if row.is_empty():
		return result
	match str(state.phase):
		"summary":
			result = ["open"]
		"loading":
			result = ["next", "cancel"]
		"lookup_error":
			result = ["retry", "back"]
		"detail":
			result = ["back"]
			if _eligible(state, row):
				result.push_front("quote")
		"quote":
			result = ["back"]
			if _eligible(state, row):
				if int(state.at) < int(state.expiry):
					result.push_front("confirm")
				else:
					result.push_front("refresh")
		"candidate":
			result = ["back"]
	if row[1] == "workshop" and str(state.phase) in ["detail", "quote"] and int(state.at) < CLOCK_LIMIT:
		result.append("tick")
	return result


static func present(state: Dictionary) -> Dictionary:
	var row: Array = FIXTURES.get(str(state.get("id", "")), [])
	if row.is_empty():
		return {"kind": "invalid", "status": "invalid", "phase": "invalid", "detail": false,
			"quote": false, "candidate": false, "actions": [], "parts_known": false}
	var phase: String = str(state.phase)
	var status: String = gate(state)
	var detail: bool = row[1] == "workshop" and phase == "detail" and _diagnosis(state, row)
	var quote_visible: bool = phase == "quote" and "confirm" in actions(state)
	if phase == "loading":
		status = "loading"
	elif phase == "lookup_error":
		status = "lookup_error"
	elif phase == "detail" and row[1] == "workshop" and status == "available":
		if not detail:
			status = "diagnosis_stale"
		elif not row[5]:
			status = "parts_hold"
	elif phase == "quote" and status == "available" and not quote_visible:
		status = "quote_expired" if int(state.at) >= int(state.expiry) else "proposal_hold"
	elif phase == "candidate":
		status = "candidate"
	return {"kind": str(row[1]), "status": status, "phase": phase, "detail": detail,
		"quote": quote_visible, "candidate": phase == "candidate",
		"actions": actions(state), "parts_known": row[5]}


static func step(state: Dictionary, action: String) -> Dictionary:
	if action not in actions(state):
		return state
	var updated: Dictionary = state.duplicate()
	match action:
		"open":
			updated.phase = "loading"
		"next":
			# A completed retry can refresh only the fictional lookup. It never
			# changes unknown opening/staff authority or turns school on.
			if state.id == "civic_school" and not state.civic_lookup_done and not state.retry_pending:
				updated.phase = "lookup_error"
			else:
				updated.phase = "detail"
				if state.retry_pending:
					updated.civic_lookup_done = true
			updated.retry_pending = false
		"cancel":
			updated.phase = "lookup_error" if state.retry_pending else "summary"
			updated.retry_pending = false
		"retry":
			updated.phase = "loading"
			updated.retry_pending = true
		"back":
			updated.phase = "detail" if state.phase == "quote" else "summary"
			updated.expiry = -1
		"tick":
			updated.at = mini(CLOCK_LIMIT, int(state.at) + CLOCK_STEP)
		"quote", "refresh":
			updated.phase = "quote"
			updated.expiry = mini(AUTHORITY_CUTOFF, int(state.at) + QUOTE_LIFE)
		"confirm":
			updated.phase = "candidate"
	return updated
