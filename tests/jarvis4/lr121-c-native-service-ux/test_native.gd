extends SceneTree

const Model = preload("res://service_model.gd")
const PreviewScene = preload("res://workshop_civic.tscn")

var _checks: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, note: String) -> void:
	_checks += 1
	if not ok:
		_failures.append(note)


func _sequence(state: Dictionary, events: Array[String]) -> Dictionary:
	var result: Dictionary = state
	for event: String in events:
		result = Model.step(result, event)
	return result


func _model_checks() -> void:
	var original: Dictionary = Model.begin("workshop_ready")
	var detail: Dictionary = _sequence(original, ["open", "next"])
	_check(original.phase == "summary", "actions do not mutate the input state")
	_check(Model.present(detail).detail, "fresh diagnosis is visible")
	_check("quote" in Model.actions(detail), "available workshop enables quote")
	_check(Model.step(original, "confirm") == original, "no direct confirmation")
	var quote: Dictionary = Model.step(detail, "quote")
	_check(quote.expiry == 915 and quote.at == 900, "exact start-before cutoff for the shared evidence")
	_check("refresh" not in Model.actions(quote), "fresh quote has no refresh action")
	var expired: Dictionary = _sequence(quote, ["tick", "tick", "tick"])
	_check(expired.at == expired.expiry and Model.present(expired).status == "quote_expired", "exclusive expiry")
	_check(not Model.present(expired).quote, "expired quote details hidden")
	_check(Model.step(expired, "confirm") == expired, "expiry rejects direct confirm")
	var renewed: Dictionary = Model.step(expired, "refresh")
	_check(renewed.at == 915 and renewed.expiry == 930, "explicit refresh of same fictional quote")
	var candidate: Dictionary = Model.step(renewed, "confirm")
	_check(Model.present(candidate).candidate and candidate.id == quote.id, "inert candidate only")
	_check(Model.step(candidate, "tick") == candidate, "candidate has no implicit progress clock")
	_check(Model.step(candidate, "confirm") == candidate, "candidate cannot confirm twice")
	_check(Model.step(candidate, "save") == candidate, "no candidate save route")
	_check(Model.step(candidate, "back").expiry == -1, "leaving candidate discards quote")
	_check(Model.GOLDEN.minutes == 84 and Model.GOLDEN.pad_sets == 2 and Model.GOLDEN.brake_fluid_units == 1 and Model.GOLDEN.oil_units == 1,
		"fixed J3 duration and quantities")
	_check(Model.GOLDEN.fee_minor_units == null and Model.GOLDEN.revision_before == 17 and Model.GOLDEN.candidate_revision == 18 and Model.GOLDEN.fuel_ml == 28703,
		"no economy; fixed candidate revision and fuel evidence")
	var cutoff: Dictionary = renewed
	for i: int in range(6):
		cutoff = Model.step(cutoff, "tick")
	_check(cutoff.at == 945 and Model.present(cutoff).status == "authority_stale", "authority expires before refresh")
	_check(Model.step(cutoff, "refresh") == cutoff and Model.step(cutoff, "confirm") == cutoff, "no action against stale authority")
	for spec: Array in [["workshop_closed", "closed"], ["workshop_no_staff", "no_staff"],
			["workshop_unknown", "staff_unknown"], ["workshop_parts_hold", "parts_hold"]]:
		var shown: Dictionary = _sequence(Model.begin(spec[0]), ["open", "next"])
		_check(Model.present(shown).status == spec[1], "independent gate: " + spec[0])
		_check(Model.present(shown).detail, "diagnosis remains read-only: " + spec[0])
		_check(Model.step(shown, "quote") == shown, "cannot quote against blocked gate: " + spec[0])
	var stale: Dictionary = _sequence(Model.begin("workshop_stale"), ["open", "next"])
	_check(Model.present(stale).status == "diagnosis_stale" and not Model.present(stale).detail,
		"stale diagnosis cannot leak actionable details")
	var invalid: Dictionary = Model.begin("not-a-real-fixture")
	_check(Model.actions(invalid).is_empty() and Model.present(invalid).status == "invalid", "unsupported fixture fails closed")

	var school: Dictionary = Model.begin("civic_school")
	var err: Dictionary = _sequence(school, ["open", "next"])
	_check(err.phase == "lookup_error", "civic lookup failure visible")
	var cancelled: Dictionary = _sequence(err, ["retry", "cancel"])
	_check(cancelled.phase == "lookup_error" and not cancelled.civic_lookup_done, "cancelled retry does not heal the lookup")
	var failed_again: Dictionary = _sequence(cancelled, ["back", "open", "next"])
	_check(failed_again.phase == "lookup_error", "separate retry stays failed after cancellation")
	var recovered: Dictionary = _sequence(failed_again, ["retry", "next"])
	_check(recovered.phase == "detail" and Model.present(recovered).status == "hours_unknown",
		"successful mock lookup does not assert school operation")
	for id: String in ["civic_bakery", "civic_shop", "civic_clinic", "civic_school"]:
		var civic: Dictionary = _sequence(Model.begin(id), ["open", "next"])
		for blocked: String in ["quote", "confirm", "book", "assign_route", "towing", "pay", "save"]:
			_check(Model.step(civic, blocked) == civic, "civic read-only: %s / %s" % [id, blocked])


func _native_button(preview: Control, name: String) -> Button:
	return preview.find_child("Action_" + name, true, false) as Button


func _press(preview: Control, name: String) -> void:
	var button: Button = _native_button(preview, name)
	var available: bool = is_instance_valid(button) and button.visible and not button.disabled
	_check(available, "native button enabled: " + name)
	if available:
		button.pressed.emit()


func _run() -> void:
	_model_checks()
	var preview: Control = PreviewScene.instantiate() as Control
	root.add_child(preview)
	await process_frame
	var chooser: OptionButton = preview.find_child("Scenario", true, false) as OptionButton
	var status: Label = preview.find_child("Status", true, false) as Label
	var detail: Label = preview.find_child("Detail", true, false) as Label
	_check(chooser != null and status != null and detail != null, "actual native scene mounts the named nodes")
	if chooser != null and status != null and detail != null:
		_check(chooser.item_count == Model.IDS.size(), "all fixture choices are wired through native OptionButton")
		_check(chooser.custom_minimum_size.y >= 48.0, "selector minimum height")
		for action: String in ["open", "next", "quote", "confirm", "refresh", "back", "tick", "retry", "cancel"]:
			_check(_native_button(preview, action).custom_minimum_size.y >= 48.0, "button minimum height: " + action)
		var font: Font = status.get_theme_font("font")
		for glyph: String in ["ӯ", "ҷ", "ҳ", "қ", "ғ", "ӣ"]:
			_check(font.has_char(glyph.unicode_at(0)), "theme font covers Tajik glyph: " + glyph)
		_press(preview, "open")
		_check("Маълумоти сохта" in status.text, "native loading status")
		_press(preview, "next")
		_check("2400" in detail.text, "native diagnosis from presentation record")
		_press(preview, "quote")
		_check("қисмҳоро банд намекунад" in status.text, "quote does not reserve parts")
		_check("84" in detail.text and "915" in detail.text and "ройгон буданро надорад" in detail.text,
			"native quote renders estimate, cutoff and no-economy distinction")
		for i: int in range(3):
			_press(preview, "tick")
		_check("Муҳлати пешниҳод гузашт" in status.text, "native stale quote status")
		_check(not _native_button(preview, "confirm").visible and _native_button(preview, "confirm").disabled,
			"expired native confirm hidden and disabled")
		_native_button(preview, "confirm").pressed.emit()
		_check("Муҳлати пешниҳод гузашт" in status.text, "native forced signal still passes fail-closed model gate")
		_press(preview, "refresh")
		_check("930" in detail.text, "explicit native quote refresh advances cutoff")
		_press(preview, "confirm")
		_check("на таъмири анҷомшуда" in status.text and "17 → 18" in detail.text and "28703" in detail.text,
			"candidate evidence is display-only in actual Control scene")
		chooser.item_selected.emit(Model.IDS.find("workshop_closed"))
		_press(preview, "open")
		_press(preview, "next")
		_check("баста аст" in status.text and "2400" in detail.text, "native closed shop retains diagnosis")
		_check(not _native_button(preview, "quote").visible, "closed shop has no quote button")
		chooser.item_selected.emit(Model.IDS.find("civic_school"))
		_press(preview, "open")
		_press(preview, "next")
		_check("дастрас нашуд" in status.text, "native civic loading error")
		_press(preview, "retry")
		_press(preview, "cancel")
		_check("дастрас нашуд" in status.text, "native cancelled retry returns to failure")
		_press(preview, "retry")
		_press(preview, "next")
		_check("тасдиқ нашудааст" in status.text, "native retry still does not declare active school")
		_check(not _native_button(preview, "quote").visible, "civic detail cannot start workshop flow")
	await process_frame
	for failure: String in _failures:
		printerr("FAIL: " + failure)
	print("LR121-C native isolated checks: %d passed / %d failed; Godot %s; display %s" % [
		_checks - _failures.size(), _failures.size(), Engine.get_version_info().string, DisplayServer.get_name()
	])
	quit(0 if _failures.is_empty() else 1)
