extends Control
## This panel renders mock snapshots. It holds only local preview intent.

const Model = preload("res://dashboard_model.gd")
# LIVE_POLITE is 1 in 4.6 DisplayServer and 4.8 AccessibilityServer.
const LIVE_POLITE := 1
const REASONS := {
	"allowed": "Иҷозат дар намуна",
	"invalid": "Додаҳои намунавӣ нодурустанд",
	"moving": "Нақлиёт дар ҳаракат аст",
	"already_inside": "Ронанда аллакай дарун аст",
	"already_outside": "Ронанда аллакай берун аст",
	"entry_obstructed": "Роҳи даромад баста аст",
	"exit_obstructed": "Роҳи баромад баста аст",
	"unsupported": "Амали ношинос",
}
const AUTHORITY_LABELS := {
	"unknown": "номаълум",
	"not_granted": "дода нашудааст",
	"unavailable": "манбаи намунавӣ дастнорас аст",
	"approved_mock": "танҳо дар намуна дода шудааст",
}

var _snapshot := Model.fixture("parked")
var _intent_state: Dictionary = {}
var _chooser: OptionButton
var _entry: Button
var _exit: Button
var _tow: Button
var _condition: Label
var _entry_status: Label
var _exit_status: Label
var _tow_request: Label
var _tow_authority: Label
var _feedback: Label


func _ready() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 12)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 7)
	margin.add_child(list)
	var heading := _line(list, "Heading", "Ҳолати нақлиёт")
	heading.add_theme_font_size_override("font_size", 23)
	_line(list, "PreviewBanner", "Танҳо намуна. Ягон амали воқеӣ иҷро намешавад.")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 7)
	scroll.add_child(body)
	_line(body, "ScenarioLabel", "Ҳолати намунавиро интихоб кунед")
	var chooser := OptionButton.new()
	chooser.name = "FixturePicker"
	chooser.accessibility_name = "Ҳолати намунавиро интихоб кунед"
	chooser.custom_minimum_size.y = 48
	for id in Model.FIXTURE_IDS:
		chooser.add_item(Model.FIXTURE_LABELS[id])
	chooser.item_selected.connect(func(index: int) -> void:
		if index >= 0 and index < Model.FIXTURE_IDS.size():
			show_preview_snapshot(Model.fixture(Model.FIXTURE_IDS[index]))
	)
	body.add_child(chooser)
	_chooser = chooser
	_condition = _line(body, "Condition")
	_entry_status = _line(body, "EntryStatus")
	_exit_status = _line(body, "ExitStatus")
	_tow_request = _line(body, "TowRequest")
	_tow_authority = _line(body, "TowAuthority")
	_entry = _button(body, "EntryButton", "Санҷиши саворшавӣ", "entry")
	_exit = _button(body, "ExitButton", "Санҷиши фаромадан", "exit")
	_tow = _button(body, "TowButton", "Намунаи дархости кашондан", "tow")
	_feedback = _line(body, "Feedback")
	_feedback.set("accessibility_live", LIVE_POLITE)
	_render_snapshot()


func _line(parent: Node, node_name: String, text: String = "") -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Node, node_name: String, text: String, action: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.accessibility_name = text
	button.custom_minimum_size.y = 48.0
	button.pressed.connect(_try_preview.bind(action))
	parent.add_child(button)
	return button


func show_preview_snapshot(value: Variant) -> void:
	_snapshot = value.duplicate() if Model.validate(value) else {}
	_intent_state.clear()
	if _condition != null:
		_render_snapshot()


func get_preview_snapshot() -> Dictionary:
	return _snapshot.duplicate()


func get_preview_intent() -> Dictionary:
	return _intent_state.duplicate()


func _render_snapshot() -> void:
	var report := Model.assessment(_snapshot)
	_chooser.select(Model.FIXTURE_IDS.find(_snapshot.fixture) if report.valid else -1)
	for button in [_entry, _exit, _tow]:
		button.disabled = not report.valid
	if report.valid:
		_condition.text = "Тормозҳо: %d%% · Бадана: %d%% · Суръат: %d км/соат" % [
			_snapshot.brakes_pct, _snapshot.body_pct, _snapshot.speed_kph]
		_feedback.text = ""
	else:
		_condition.text = "Маълумоти ҳолат дастрас нест."
		_feedback.text = REASONS.invalid
	_entry_status.text = "Саворшавӣ: " + REASONS[report.entry]
	_exit_status.text = "Фаромадан: " + REASONS[report.exit]
	_tow_request.text = "Дархости кашондан: нест"
	_tow_authority.text = "Иҷозати кашондан (намуна): " + AUTHORITY_LABELS[report.tow_authority]


func _try_preview(action: String) -> void:
	var outcome := Model.intent(_snapshot, action)
	_intent_state = outcome
	match outcome.state:
		"draft_only":
			_tow_request.text = "Дархости кашондан: омода шуд, фиристода нашуд"
			_feedback.text = "Ин пешнамоиш аст; нақлиёт кашонда нашуд."
		"preview_only":
			_feedback.text = "Иҷозат дар намуна; саворшавӣ ё фаромадан иҷро нашуд."
		_:
			if action == "tow":
				_tow_request.text = "Дархости кашондан: омода нашуд"
			_feedback.text = "Рад шуд: " + REASONS[outcome.reason]
