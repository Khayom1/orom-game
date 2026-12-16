extends Control
## Standalone native Control. All records and buttons are fictional previews.

const Model = preload("res://service_model.gd")
const ACTION_ORDER: Array[String] = [
	"open", "next", "retry", "quote", "confirm", "refresh", "back", "cancel", "tick"
]
const ACTION_NAMES: Dictionary = {
	"open": "Дидани маълумоти намуна",
	"next": "Қадами навбатии боркунӣ",
	"retry": "Аз нав санҷидан",
	"quote": "Дидани пешниҳоди хизмат",
	"confirm": "Тасдиқи интихоб дар намуна",
	"refresh": "Нав кардани ҳамин пешниҳод",
	"back": "Бозгашт",
	"cancel": "Бекор кардан",
	"tick": "Вақти намуна: +5 дақиқа",
}
const COPY: Dictionary = {
	"available": "Дар ҷадвали намуна кушода аст ва корманд ҳозир аст.",
	"closed": "Дар ҷадвали намуна баста аст. Пешниҳоди хизмат дода намешавад.",
	"no_staff": "Вақти кор аст, аммо корманд ҳозир нест. Пешниҳоди хизмат дода намешавад.",
	"hours_unknown": "Ҷадвали хизмат тасдиқ нашудааст. Ин хизмат фаъол ҳисоб намешавад.",
	"staff_unknown": "Ҳузури корманд тасдиқ нашудааст. Пешниҳоди хизмат дода намешавад.",
	"loading": "Маълумоти сохта омода мешавад. Барои дидани қадами дигар тугмаро пахш кунед.",
	"lookup_error": "Маълумот дастрас нашуд. Метавонед санҷиши сохтаро такрор кунед.",
	"diagnosis_stale": "Ташхиси кӯҳна барои пешниҳоди хизмат истифода намешавад.",
	"authority_stale": "Муҳлати маълумоти намунавӣ гузашт. Пешниҳоди хизмат баста аст.",
	"parts_hold": "Дастрасии қисм тасдиқ нашудааст. Ташхисро хондан мумкин аст.",
	"quote_expired": "Муҳлати пешниҳод гузашт. Барои идома ҳамин пешниҳодро нав кунед.",
	"proposal_hold": "Пешниҳод дигар дастрас нест.",
	"candidate": "Натиҷаи пешниҳодӣ, на таъмири анҷомшуда. Анҷоми воқеӣ сабти тасдиқшудаи бозиро талаб мекунад.",
	"invalid": "Намуна нодуруст аст. Ягон амал дастрас нест.",
}

var _state: Dictionary = {}
var _picker: OptionButton
var _context: Label
var _phase: Label
var _status: Label
var _detail: Label
var _button_nodes: Dictionary = {}


func _ready() -> void:
	_build()
	_select(0)


func _label(node_name: String, copy: String, size: int, tint: Color) -> Label:
	var item: Label = Label.new()
	item.name = node_name
	item.text = copy
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", tint)
	return item


func _build() -> void:
	var outer: MarginContainer = MarginContainer.new()
	outer.name = "Frame"
	add_child(outer)
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		outer.add_theme_constant_override(edge, 12)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	outer.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	scroll.add_child(column)

	var paper: Color = Color("#ecf7ed")
	var mint: Color = Color("#b4e2c9")
	var amber: Color = Color("#f4d39a")
	column.add_child(_label("Eyebrow", "OROM / LR-121 C    ·    НАМУНАИ ОФЛАЙН", 14, amber))
	column.add_child(_label("Heading", "Устохона ва хизматҳои маҳаллӣ", 27, paper))
	column.add_child(_label("Boundary", "Ҳамаи маълумот сохта аст. Ягон таъмир, пардохт, сабт, тамос ё хизмат оғоз намешавад.", 16, mint))
	column.add_child(_label("ScenarioLabel", "Ҳолати санҷишӣ", 16, paper))
	_picker = OptionButton.new()
	_picker.name = "Scenario"
	_picker.custom_minimum_size.y = 48.0
	_picker.fit_to_longest_item = false
	_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for id: String in Model.IDS:
		_picker.add_item(Model.label(id))
	_picker.item_selected.connect(_select)
	column.add_child(_picker)
	column.add_child(HSeparator.new())
	_context = _label("Context", "", 19, paper)
	_phase = _label("Phase", "", 14, amber)
	_status = _label("Status", "", 18, mint)
	_detail = _label("Detail", "", 16, paper)
	for item: Label in [_context, _phase, _status, _detail]:
		column.add_child(item)
	for action: String in ACTION_ORDER:
		var button: Button = Button.new()
		button.name = "Action_" + action
		button.text = str(ACTION_NAMES[action])
		button.custom_minimum_size.y = 48.0
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(_apply.bind(action))
		_button_nodes[action] = button
		column.add_child(button)


func _select(index: int) -> void:
	if index < 0 or index >= Model.IDS.size():
		return
	_picker.select(index)
	_state = Model.begin(Model.IDS[index])
	_render()


func _apply(action: String) -> void:
	if action not in Model.actions(_state):
		return
	_state = Model.step(_state, action)
	_render()
	var view: Dictionary = Model.present(_state)
	if action == "tick" and "tick" in view.actions:
		return
	if not view.actions.is_empty():
		var button: Button = _button_nodes[view.actions[0]]
		button.grab_focus()


func _part_copy() -> String:
	return "%s маҷмӯаи колодка, %s воҳид моеъи тормоз ва %s воҳид равғани муҳаррик." % [
		Model.GOLDEN.pad_sets, Model.GOLDEN.brake_fluid_units, Model.GOLDEN.oil_units
	]


func _render() -> void:
	var view: Dictionary = Model.present(_state)
	_context.text = Model.label(str(_state.id))
	_phase.text = "Вазъи намуна"
	_status.text = str(COPY[view.status])
	_detail.text = ""
	match str(view.phase):
		"loading":
			_phase.text = "Боркунӣ"
		"lookup_error":
			_phase.text = "Хатои санҷиш"
		"detail":
			_phase.text = "Ташхиси намунавӣ" if view.kind == "workshop" else "Маълумоти хизмат"
			if view.detail:
				_detail.text = "Нишондоди намунавӣ аз 10000: тормоз %s, муҳаррик %s.\n" % [
					Model.GOLDEN.brakes_reading, Model.GOLDEN.engine_reading
				]
				_detail.text += "Қисмҳои лозим: " + _part_copy()
			elif view.kind == "civic":
				_detail.text = "Ин маълумоти сохтаи ҷадвалу ҳузури корманд аст, на хизмат ё роҳхат. Ягон навбат ё масир фаъол намешавад."
		"quote":
			_phase.text = "Пешниҳоди намунавӣ"
			if view.quote:
				_status.text = "Ин пешниҳод қисмҳоро банд намекунад."
				_detail.text = "Тормоз ва равған · %s дақиқаи бозӣ.\nҚисмҳои лозим: %s\n" % [
					Model.GOLDEN.minutes, _part_copy()
				]
				_detail.text += "Иқтисоди бозӣ пайваст нест. Нарх номаълум аст; ин маънои ройгон буданро надорад.\n"
				_detail.text += "Танҳо пеш аз дақиқаи %s эътибор дорад." % _state.expiry
		"candidate":
			_phase.text = "Тасдиқи интихоб дар намуна"
			_detail.text = "Далели сохтаи J3: версияи устохона %s → %s, сӯзишворӣ бетағйир (%s мл). Ягон маълумот сабт нашуд." % [
				Model.GOLDEN.revision_before, Model.GOLDEN.candidate_revision, Model.GOLDEN.fuel_ml
			]
	if view.kind == "workshop" and view.phase in ["detail", "quote"]:
		_phase.text += " · дақиқаи намуна %s" % _state.at
	_detail.visible = not _detail.text.is_empty()
	for action: String in ACTION_ORDER:
		var control: Button = _button_nodes[action]
		control.visible = action in view.actions
		control.disabled = not control.visible
