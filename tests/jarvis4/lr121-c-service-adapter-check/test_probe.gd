extends SceneTree

const Probe = preload("res://availability_probe.gd")
const CURRENT: String = "current_sample"
const FALSE_FIELDS: Array[String] = [
	"quote_enabled", "start_enabled", "appointment_enabled", "payment_enabled", "save_enabled", "live_available"
]
const SAFE_HINTS: Array[String] = ["closed", "no_staff", "hours_unknown", "staff_unknown", "authority_stale"]

var _checked: int = 0
var _failed: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, why: String) -> void:
	_checked += 1
	if not ok:
		_failed.append(why)


func _all_held(x: Dictionary, why: String, readable: bool) -> void:
	for field: String in FALSE_FIELDS:
		_check(typeof(x[field]) == TYPE_BOOL and not x[field], why + ": granted " + field)
	_check(x.source_only and x.service_admission in ["CLOSED", "UNSTAFFED"], why + ": narrowed vs host gate")
	_check(x.c_status_hint in SAFE_HINTS, why + ": cannot route to C available/workshop_ready")
	_check(x.diagnosis_visible == readable, why + ": diagnosis independent")


func _inspect(origin: String, data: Variant, freshness: String = CURRENT, diagnosis: Variant = true) -> Dictionary:
	var out: Dictionary = Probe.project(origin, data, freshness, diagnosis)
	_all_held(out, origin + "/" + freshness, typeof(diagnosis) == TYPE_BOOL and diagnosis)
	return out


func _run() -> void:
	var local: String = get_script().resource_path.get_base_dir().path_join("evidence_fixture.json")
	var read_result: Variant = JSON.parse_string(FileAccess.get_file_as_string(local))
	if not read_result is Dictionary:
		printerr("No fixture-only evidence loaded: " + local)
		quit(2)
		return
	var file: Dictionary = read_result
	var generic: Dictionary = file.tea_only_generic
	var tea: Dictionary = file.tea_only_j2
	var staffed: Dictionary = file.nominal_j2
	var before: String = JSON.stringify(file)
	_check(generic.open and generic.scheduled and generic.staff_present, "exact generic false-positive witness")
	var generic_out: Dictionary = _inspect(Probe.STOCK_GENERIC, generic)
	_check(generic_out.observed_code == "generic_staff_signal" and generic_out.c_status_hint == "staff_unknown",
		"stock tea-host/open booleans cannot mint mechanic authority")
	var tea_out: Dictionary = _inspect(Probe.J2_SOURCE, tea)
	_check(tea_out.observed_code == "no_staff" and tea_out.c_status_hint == "no_staff" and tea_out.service_admission == "UNSTAFFED",
		"known hours without mechanic remain distinct")
	var nominal_out: Dictionary = _inspect(Probe.J2_SOURCE, staffed)
	_check(nominal_out.observed_code == "staffed_source_only" and nominal_out.c_status_hint == "staff_unknown",
		"J2 nominal source-only mechanics are informative, not an active service")
	var unknown: Dictionary = _inspect(Probe.J2_SOURCE, {})
	_check(unknown.observed_code == "unknown" and unknown.c_status_hint == "hours_unknown",
		"no evidence is visibly unknown but operationally closed")

	var closed: Dictionary = generic.duplicate()
	closed.scheduled = false
	closed.open = false
	closed.reason = "closed_hours"
	var shut: Dictionary = _inspect(Probe.STOCK_GENERIC, closed)
	_check(shut.observed_code == "closed" and shut.c_status_hint == "closed" and shut.service_admission == "CLOSED",
		"explicit schedule closure distinct from absent evidence")
	var j2_closed: Dictionary = tea.duplicate()
	j2_closed.scheduled = false
	j2_closed.reason = "closed_hours"
	_check(_inspect(Probe.J2_SOURCE, j2_closed).observed_code == "closed", "synthetic J2 cutoff-derived vector")
	for entry: Array in [["bogiston", "bakery"], ["chashmasor", "workshop"], ["sarband", "teahouse"]]:
		var layout: Dictionary = _inspect(Probe.STOCK_LAYOUT, {"site_id": entry[0], "kind": entry[1]})
		_check(layout.observed_code == "authored_only", "authored role is not a staffed service")
	for entry: Array in [["bogiston", "clinic"], ["chashmasor", "school"], ["elsewhere", "station"]]:
		var no_site: Dictionary = _inspect(Probe.STOCK_LAYOUT, {"site_id": entry[0], "kind": entry[1]})
		_check(no_site.observed_code == "unknown", "no finding of active clinic/school/station from selected baseline")
	var stale: Dictionary = _inspect(Probe.J2_SOURCE, staffed, "stale")
	_check(stale.observed_code == "stale" and stale.c_status_hint == "authority_stale", "stale fact cannot promote readiness")
	var source_stale: Dictionary = tea.duplicate()
	source_stale.reason = "stale_or_changed_snapshot"
	_check(_inspect(Probe.J2_SOURCE, source_stale).observed_code == "stale", "published stale reason stays distinct")
	_check(_inspect(Probe.STOCK_GENERIC, generic, CURRENT, false).diagnosis_visible == false,
		"do not manufacture diagnosis when none is supplied")
	_check(_inspect(Probe.J2_SOURCE, tea, CURRENT, "true").diagnosis_visible == false,
		"string diagnosis flag rejected")
	for key: String in Probe.NO_GRANTS:
		for v: Variant in [true, 1, "true", "false", null]:
			var forged: Dictionary = staffed.duplicate()
			forged[key] = v
			_check(_inspect(Probe.J2_SOURCE, forged).observed_code == "unknown", "false grant-type and claim rejected: " + key)
	var unknown_extra: Dictionary = staffed.duplicate()
	unknown_extra["host_ready"] = true
	_check(_inspect(Probe.J2_SOURCE, unknown_extra).observed_code == "unknown", "new authority field is not silently accepted")
	var stock_as_j2: Dictionary = _inspect(Probe.J2_SOURCE, generic)
	_check(stock_as_j2.observed_code == "unknown", "stock generic dictionary cannot masquerade as J2 role evidence")

	for schedule: bool in [true, false]:
		for staffed_signal: bool in [true, false]:
			for open_signal: bool in [true, false]:
				for reason: String in ["ready", "closed_hours", "staff_away", "unknown_site"]:
					var synthetic: Dictionary = generic.duplicate()
					synthetic.scheduled = schedule
					synthetic.staff_present = staffed_signal
					synthetic.open = open_signal
					synthetic.reason = reason
					var x: Dictionary = _inspect(Probe.STOCK_GENERIC, synthetic)
					var expected: String = "unknown"
					if open_signal == (schedule and staffed_signal):
						if not schedule and reason == "closed_hours":
							expected = "closed"
						elif schedule and not staffed_signal and reason == "staff_away":
							expected = "no_staff"
						elif open_signal and reason == "ready":
							expected = "generic_staff_signal"
					_check(x.observed_code == expected, "stock truth table")
	for origin: String in [Probe.STOCK_LAYOUT, Probe.STOCK_GENERIC, Probe.J2_SOURCE, "future_host_api"]:
		for freshness: String in [CURRENT, "stale", "unknown", "future", "live"]:
			for payload: Variant in [null, {}, [], tea, generic, staffed, "bad", {"open":true}]:
				_inspect(origin, payload, freshness)
	for value: Variant in [[], {}, null, 1, true, "fake", "on_break", "at_assigned_work_anchor"]:
		var malformed: Dictionary = staffed.duplicate()
		malformed.mechanic_state = value
		var wrong: Dictionary = _inspect(Probe.J2_SOURCE, malformed)
		if typeof(value) == TYPE_STRING and value == "at_assigned_work_anchor":
			_check(wrong.observed_code == "staffed_source_only", "matching nominal state")
		else:
			_check(wrong.observed_code == "unknown", "no physical inference on malformed or mismatched staff")
	_check(JSON.stringify(file) == before, "source and node fixture records are not mutated")
	for why: String in _failed:
		printerr("FAIL: " + why)
	print("LR121-C readiness probe: %d passed / %d failed; Godot %s; display %s" % [
		_checked - _failed.size(), _failed.size(), Engine.get_version_info().string, DisplayServer.get_name()
	])
	quit(0 if _failed.is_empty() else 1)
