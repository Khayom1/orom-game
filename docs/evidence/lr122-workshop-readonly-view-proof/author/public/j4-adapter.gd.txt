extends RefCounted
## Read-only presentation probe. This deliberately has no host admission path.

const STOCK_LAYOUT: String = "stock_layout"
const STOCK_GENERIC: String = "stock_generic_status"
const J2_SOURCE: String = "j2_workshop_source_only"
const J2_SCHEMA: String = "orom.lr119.workshop-availability-source-only/1"
const J2_FIELDS: Array[String] = [
	"schema", "scope", "site_id", "service_id", "access_state", "status", "reason",
	"mechanic_state", "scheduled", "closing_exclusive", "live_availability_verified",
	"price_or_quote_available", "appointment_authorized", "repair_authorized", "payment_authorized"
]
const NO_GRANTS: Array[String] = [
	"live_availability_verified", "price_or_quote_available", "appointment_authorized",
	"repair_authorized", "payment_authorized"
]
const AUTHORED: Dictionary = {
	"bogiston": "bakery", "chashmasor": "workshop", "sarband": "teahouse"
}
const TAJIK: Dictionary = {
	"authored_only": "Танҳо ҷойи хизмат дар манбаъ нишон дода шудааст; фаъолияти он тасдиқ нашудааст.",
	"generic_staff_signal": "Нишонаи умумии корманд дар намуна ҳаст; корманди ин хизмат тасдиқ нашудааст.",
	"staffed_source_only": "Дар санҷиши манбаъ усто назди ҷойи кор аст; хизмат дар бозии воқеӣ тасдиқ нашудааст.",
	"no_staff": "Дар вақти намунавии кор корманди ин хизмат ҳозир нест.",
	"closed": "Аз рӯи ҷадвали намуна хизмат баста аст.",
	"stale": "Муҳлати эътибори маълумоти намуна гузашт.",
	"unknown": "Вазъи воқеии хизмат тасдиқ нашудааст.",
}


static func _row(value: Variant, keys: Array[String]) -> bool:
	if typeof(value) != TYPE_DICTIONARY or value.size() != keys.size():
		return false
	for key: String in keys:
		if not value.has(key):
			return false
	return true


static func _result(code: String, diagnostic_visible: bool) -> Dictionary:
	var c_status: String = "staff_unknown"
	var admission: String = "CLOSED"
	if code == "closed":
		c_status = "closed"
	elif code == "no_staff":
		c_status = "no_staff"
		admission = "UNSTAFFED"
	elif code == "stale":
		c_status = "authority_stale"
	elif code == "unknown" or code == "authored_only":
		c_status = "hours_unknown"
	return {
		"observed_code": code, "c_status_hint": c_status, "operator_message_tg": TAJIK.get(code, TAJIK.unknown),
		"source_only": true, "service_admission": admission, "diagnosis_visible": diagnostic_visible,
		"quote_enabled": false, "start_enabled": false, "appointment_enabled": false,
		"payment_enabled": false, "save_enabled": false, "live_available": false,
	}


static func _type_is_bool(value: Variant) -> bool:
	return typeof(value) == TYPE_BOOL


static func _known_layout(row: Dictionary) -> bool:
	return typeof(row.site_id) == TYPE_STRING and typeof(row.kind) == TYPE_STRING and (
		AUTHORED.has(row.site_id) and AUTHORED[row.site_id] == row.kind
	)


static func _stock_status(data: Variant) -> String:
	var fields: Array[String] = ["site_id", "kind", "scheduled", "staff_present", "open", "reason"]
	if not _row(data, fields) or not _known_layout(data):
		return "unknown"
	if not _type_is_bool(data.scheduled) or not _type_is_bool(data.staff_present) or not _type_is_bool(data.open) or typeof(data.reason) != TYPE_STRING:
		return "unknown"
	if data.open != (data.scheduled and data.staff_present):
		return "unknown"
	if not data.scheduled and data.reason == "closed_hours":
		return "closed"
	if data.scheduled and not data.staff_present and data.reason == "staff_away":
		return "no_staff"
	if data.open and data.reason == "ready":
		return "generic_staff_signal"
	return "unknown"


static func _j2_status(data: Variant) -> String:
	if not _row(data, J2_FIELDS):
		return "unknown"
	for key: String in ["schema", "scope", "site_id", "service_id", "access_state", "status", "reason", "mechanic_state"]:
		if typeof(data[key]) != TYPE_STRING:
			return "unknown"
	if data.schema != J2_SCHEMA or data.scope != "source_only_synthetic" or data.site_id != "chashmasor":
		return "unknown"
	if data.service_id != "chashmasor_workshop_inquiry" or not _type_is_bool(data.scheduled):
		return "unknown"
	if not _type_is_bool(data.closing_exclusive) or not data.closing_exclusive:
		return "unknown"
	for key: String in NO_GRANTS:
		if not _type_is_bool(data[key]) or data[key]:
			return "unknown"
	if data.reason == "stale_or_changed_snapshot" and data.status == "held":
		return "stale"
	if not data.scheduled:
		return "closed" if data.status == "held" and data.reason == "closed_hours" else "unknown"
	if data.status == "held":
		if data.reason == "tea_host_only_not_mechanic" and data.mechanic_state == "on_break":
			return "no_staff"
		if data.reason in ["on_break", "travelling_to_work", "not_at_assigned_work", "outside_work_anchor"] and data.mechanic_state == data.reason:
			return "no_staff"
		return "unknown"
	if data.status == "synthetic_inquiry_candidate_only" and data.reason == "current_synthetic_workshop_inquiry_candidate":
		if data.mechanic_state == "at_assigned_work_anchor" and data.access_state == "counter_access_in_fixture":
			return "staffed_source_only"
	return "unknown"


static func project(origin: String, data: Variant, freshness: String, diagnosis: Variant) -> Dictionary:
	# A true diagnosis display flag is a separate, pre-existing UI fact.
	# It is never an authorization signal and is not inferred here.
	var keep_diagnosis: bool = _type_is_bool(diagnosis) and diagnosis
	if origin not in [STOCK_LAYOUT, STOCK_GENERIC, J2_SOURCE]:
		return _result("unknown", keep_diagnosis)
	if freshness == "stale":
		return _result("stale", keep_diagnosis)
	if freshness != "current_sample":
		return _result("unknown", keep_diagnosis)
	var status: String = "unknown"
	match origin:
		STOCK_LAYOUT:
			if _row(data, ["site_id", "kind"]) and _known_layout(data):
				status = "authored_only"
		STOCK_GENERIC:
			status = _stock_status(data)
		J2_SOURCE:
			status = _j2_status(data)
	return _result(status, keep_diagnosis)
