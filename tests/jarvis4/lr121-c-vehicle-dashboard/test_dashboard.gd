extends SceneTree

const Model = preload("res://dashboard_model.gd")
const Dashboard = preload("res://vehicle_dashboard.tscn")
const EXPECTED := {
	"parked": ["allowed", "already_outside", "not_granted", "draft_only", "not_sent"],
	"moving": ["moving", "moving", "unavailable", "blocked", "moving"],
	"blocked": ["already_inside", "exit_obstructed", "not_granted", "blocked", "already_inside"],
	"safe_exit": ["already_inside", "allowed", "unknown", "blocked", "already_inside"],
	"mock_granted": ["entry_obstructed", "already_outside", "approved_mock", "draft_only", "not_sent"],
}
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, name: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(name)


func _run() -> void:
	_model_cases()
	await _scene_cases()
	if _failures:
		print("LR121_CX_FAIL checks=%d failures=%d" % [_checks, _failures])
	else:
		print("LR121_CX_PASS checks=%d engine=%s" % [_checks, Engine.get_version_info().string])
	quit(1 if _failures else 0)


func _model_cases() -> void:
	for id in Model.FIXTURE_IDS:
		var snapshot := Model.fixture(id)
		var before := snapshot.duplicate()
		var expected: Array = EXPECTED[id]
		var report := Model.assessment(snapshot)
		_check(report.valid and report.entry == expected[0] and report.exit == expected[1],
			"entry and exit rules " + id)
		var tow := Model.intent(snapshot, "tow")
		_check(tow.tow_authority == expected[2] and tow.state == expected[3] and tow.reason == expected[4],
			"tow intent never equates with authority " + id)
		_check(tow == Model.intent(snapshot, "tow"), "repeat preview is deterministic " + id)
		for action in ["entry", "exit", "tow", "unsafe_unknown_action"]:
			var result := Model.intent(snapshot, action)
			_check(not result.performed and result.tow_authority == report.tow_authority,
				"no action/authority mutation " + id + " " + action)
			_check(snapshot == before, "input remains read-only " + id + " " + action)
		_check(Model.intent(snapshot, "entry").state == ("preview_only" if report.entry == "allowed" else "blocked"),
			"entry gate " + id)
		_check(Model.intent(snapshot, "exit").state == ("preview_only" if report.exit == "allowed" else "blocked"),
			"exit gate " + id)
	var base := Model.fixture("parked")
	for alteration in [
		{"version": 2}, {"version": 1.0}, {"source": "runtime"}, {"fixture": "missing"},
		{"speed_kph": -1}, {"speed_kph": 251}, {"brakes_pct": 101}, {"body_pct": "94"},
		{"position": "unknown"}, {"entry_clear": 1}, {"exit_clear": null},
		{"tow_authority": "approved"}, {"extra": "synthetic"},
	]:
		var invalid := base.duplicate()
		invalid.merge(alteration, true)
		var denied := Model.intent(invalid, "tow")
		_check(not Model.validate(invalid) and denied.state == "blocked" and not denied.performed,
			"invalid snapshot fails closed " + str(alteration))
	var missing := base.duplicate()
	missing.erase("exit_clear")
	for invalid in [null, 1, [], {}, missing]:
		_check(not Model.assessment(invalid).valid and Model.intent(invalid, "entry").reason == "invalid",
			"bad shape rejected " + str(invalid))
	base.brakes_pct = 0
	_check(Model.fixture("parked").brakes_pct == 82, "fixture returns copy")


func _node(scene: Node, node_name: String) -> Node:
	return scene.find_child(node_name, true, false)


func _text(scene: Node, node_name: String) -> String:
	return (_node(scene, node_name) as Label).text


func _press(scene: Node, node_name: String) -> void:
	var button := _node(scene, node_name) as Button
	_check(not button.disabled and button.custom_minimum_size.y >= 48, "available touch-sized action " + node_name)
	button.pressed.emit()


func _select(scene: Node, index: int) -> void:
	# Emit the actual OptionButton selection signal; no hardware input is implied.
	(_node(scene, "FixturePicker") as OptionButton).item_selected.emit(index)


func _scene_cases() -> void:
	var scene := Dashboard.instantiate()
	root.add_child(scene)
	await process_frame
	_check(_text(scene, "Heading") == "Ҳолати нақлиёт", "native Tajik heading")
	_check(int(_node(scene, "Feedback").get("accessibility_live")) == 1, "native polite feedback region")
	_check(_node(scene, "FixturePicker").item_count == 5, "five native picker items")
	_check("82%" in _text(scene, "Condition") and "94%" in _text(scene, "Condition"),
		"read-only indicators from initial snapshot")
	_check("Иҷозат" in _text(scene, "EntryStatus") and "аллакай берун" in _text(scene, "ExitStatus"),
		"allowed and blocked are visible at the same time")
	_check(_node(scene, "TowButton").accessibility_name == "Намунаи дархости кашондан",
		"stable accessible name")
	_press(scene, "EntryButton")
	_check("иҷро нашуд" in _text(scene, "Feedback") and scene.get_preview_snapshot().position == "outside",
		"entry button displays preview, does not seat")
	_press(scene, "TowButton")
	_check("фиристода нашуд" in _text(scene, "TowRequest"), "local draft is visibly unsent")
	_check("дода нашудааст" in _text(scene, "TowAuthority"), "draft cannot grant authority")
	_check(not scene.get_preview_intent().performed, "tow button never performs action")
	_select(scene, 1)
	_check("42" in _text(scene, "Condition") and "ҳаракат" in _text(scene, "ExitStatus"),
		"moving fixture switched")
	_check(_text(scene, "TowRequest").ends_with("нест") and scene.get_preview_intent().is_empty(),
		"changing fixture clears pending preview")
	_press(scene, "ExitButton")
	_check("Рад шуд" in _text(scene, "Feedback"), "moving exit denied visibly")
	_press(scene, "TowButton")
	_check("омода нашуд" in _text(scene, "TowRequest") and
		"дастнорас" in _text(scene, "TowAuthority"), "moving draft blocked independently from authority")
	_select(scene, 2)
	_check("Роҳи баромад баста" in _text(scene, "ExitStatus"), "stationary blocked exit is distinct")
	_select(scene, 3)
	_press(scene, "ExitButton")
	_check("иҷро нашуд" in _text(scene, "Feedback") and scene.get_preview_snapshot().position == "seated",
		"allowed exit preview does not change occupant")
	_select(scene, 4)
	_check("танҳо дар намуна" in _text(scene, "TowAuthority") and _text(scene, "TowRequest").ends_with("нест"),
		"mock authority can be visible with no request")
	_press(scene, "TowButton")
	_check("фиристода нашуд" in _text(scene, "TowRequest") and not scene.get_preview_intent().performed,
		"mock authority cannot convert the request into execution")
	scene.show_preview_snapshot({"version": 1, "source": "runtime"})
	_check(_node(scene, "TowButton").disabled and _node(scene, "EntryButton").disabled and
		_node(scene, "ExitButton").disabled, "invalid source disables all actions")
	_check("дастрас нест" in _text(scene, "Condition") and _node(scene, "FixturePicker").selected == -1,
		"invalid snapshot explicitly clears indicators and selected fixture")
	(_node(scene, "TowButton") as Button).pressed.emit()
	_check(scene.get_preview_intent().state == "blocked" and not scene.get_preview_intent().performed,
		"injected signal cannot bypass disabled invalid snapshot")
	_select(scene, 0)
	_check(not _node(scene, "TowButton").disabled, "valid fixture recovers after invalid snapshot")
	var candidate := Model.fixture("parked")
	scene.show_preview_snapshot(candidate)
	candidate.brakes_pct = 0
	var readback: Dictionary = scene.get_preview_snapshot()
	readback.body_pct = 1
	_check(scene.get_preview_snapshot().brakes_pct == 82 and scene.get_preview_snapshot().body_pct == 94,
		"neither caller data nor returned snapshot can mutate the dashboard")
	scene.queue_free()
	await process_frame
