extends Control

const Provider = preload("res://demo_provider.gd")
const Compat = preload("res://compatibility.gd")
const Demo = preload("res://demo_cases.gd")
const NAMES: Dictionary = {
	"open_main":"Дидани сабти асосӣ",
	"review_backup":"Баррасии нусхаи эҳтиётӣ",
	"open_backup":"Намоиши нусхаи эҳтиётӣ",
	"next":"Қадами навбатӣ",
	"cancel":"Бекор кардан",
	"back":"Ба хулоса баргаштан",
}
const COPY: Dictionary = {
	"current":"Версияи сабти асосии намунавӣ мувофиқ аст.",
	"legacy_preview":"Версияи 1 танҳо барои намоиш ба шакли 2 табдил меёбад. Сабт иваз намешавад.",
	"absent":"Сабти асосӣ нест.",
	"unavailable":"Манбаи намунавӣ дастнорас аст. Ин маънои набудани сабтро надорад.",
	"unreadable":"Сабти асосии намунавӣ хонда нашуд.",
	"malformed":"Сохтори сабти намунавӣ нодуруст аст.",
	"identity_mismatch":"Нишонаи ҷой ё нақши сабти намунавӣ ба дархост мувофиқ нест.",
	"unsupported":"Версияи сабти асосӣ дастгирӣ намешавад. Нусха ба ҷойи он худкор кушода намешавад.",
	"backup_review":"Нусха метавонад кӯҳнатар бошад. Танҳо пешнамоиши алоҳида кушода мешавад; сабти асосӣ иваз намешавад.",
	"loading":"Санҷиши марҳилавии маълумоти сохта. Ҷаҳони бозӣ бор намешавад.",
	"display":"Танҳо маълумоти намунавӣ нишон дода мешавад. Ягон ҷо сабт ё барқарор нашуд.",
}
const BACKUP_COPY: Dictionary = {
	"current":"Нусхаи эҳтиётии намунавӣ мувофиқ аст.",
	"legacy_preview":"Нусхаи пешина танҳо барои намоиш мувофиқ аст.",
	"absent":"Нусхаи эҳтиётӣ нест.",
	"unavailable":"Вазъи нусхаи эҳтиётӣ номаълум аст.",
	"unreadable":"Нусхаи эҳтиётӣ хонда нашуд.",
	"malformed":"Сохтори нусхаи эҳтиётӣ нодуруст аст.",
	"identity_mismatch":"Нусха ба ҷой ё нақши дигар тааллуқ дорад. Кушодан мумкин нест.",
	"unsupported":"Версияи нусхаи эҳтиётӣ дастгирӣ намешавад.",
}
const PREF_COPY: Dictionary = {
	"accepted":"Намоиш: танзимоти намунавӣ қабул шуд.",
	"unsupported":"Намоиш: версияи танзимот дастгирӣ намешавад; намуди пешфарз.",
	"malformed":"Намоиш: танзимот нодуруст аст; намуди пешфарз.",
	"absent":"Намоиш: танзимот нест; намуди пешфарз.",
	"unreadable":"Намоиш: танзимот хонда нашуд; намуди пешфарз.",
	"unavailable":"Намоиш: танзимот дастнорас аст; намуди пешфарз.",
}

var _state: Dictionary = {}
var _selection_index: int = -1
var _interrupted: bool = false
var _picker: OptionButton
var _status: Label
var _backup: Label
var _info: Label
var _prefs: Label
var _progress: ProgressBar
var _buttons: Dictionary = {}


func _ready() -> void:
	if _status == null:
		_build()
		visibility_changed.connect(_visibility_changed)
	if _state.is_empty():
		_set_source(Demo.make(Demo.CASES[0]), 0)
	else:
		_render_if_visible()


func _notification(what: int) -> void:
	if what == NOTIFICATION_POST_ENTER_TREE:
		# The existing Control may be added back without another _ready.
		_render_if_visible()


func _exit_tree() -> void:
	_cancel_pending_preview()


func _visibility_changed() -> void:
	if not is_visible_in_tree():
		_cancel_pending_preview()
	else:
		_render_if_visible()


func _cancel_pending_preview() -> void:
	if _state.get("phase", "") in ["backup_review", "loading"]:
		_state = Compat.step(_state, "cancel")
		_interrupted = true


func _widget_active(widget: Control) -> bool:
	if not is_instance_valid(widget) or not widget.is_inside_tree() or not widget.is_visible_in_tree():
		return false
	var part: Node = widget
	while part != null:
		if part.is_queued_for_deletion():
			return false
		part = part.get_parent()
	return true


func inject_demo(source: Provider) -> void:
	# Replacement invalidates any in-flight display and revalidates both
	# domains. No IO, fallback host source or deferred callbacks exist.
	_set_source(source, -1)


func _set_source(source: Provider, selection_index: int) -> void:
	_state = Compat.begin(source)
	_selection_index = selection_index
	_interrupted = false
	_render_if_visible()


func _render_if_visible() -> void:
	if _status != null and not _state.is_empty() and _widget_active(self):
		_render()


func _label(node_name: String, text_value: String, size: int) -> Label:
	var item: Label = Label.new()
	item.name = node_name
	item.text = text_value
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", Color("#e9f4ec"))
	return item


func _build() -> void:
	var margin: MarginContainer = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left","margin_right","margin_top","margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	margin.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	scroll.add_child(column)
	column.add_child(_label("Heading","Намоиши мутобиқати сабт", 26))
	column.add_child(_label("Boundary","OROM / LR-121 C · Танҳо маълумоти сохта. Сабти бозӣ хонда ё иваз намешавад.", 16))
	column.add_child(_label("PickLabel","Ҳолати санҷишӣ", 16))
	_picker = OptionButton.new()
	_picker.name = "Scenario"
	_picker.custom_minimum_size.y = 48
	_picker.fit_to_longest_item = false
	_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for id: String in Demo.CASES:
		_picker.add_item(Demo.TITLES[id])
	_picker.item_selected.connect(_choose)
	column.add_child(_picker)
	_status = _label("Status","",20)
	_backup = _label("Backup","",16)
	_info = _label("Info","",16)
	_prefs = _label("Appearance","",16)
	_progress = ProgressBar.new()
	_progress.name = "Progress"
	_progress.max_value = 2
	_progress.show_percentage = false
	for control: Control in [_status, _backup, _info, _progress]:
		column.add_child(control)
	for action: String in ["open_main","review_backup","open_backup","next","cancel","back"]:
		var button: Button = Button.new()
		button.name = "Action_" + action
		button.text = NAMES[action]
		button.custom_minimum_size.y = 48
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(_apply.bind(action))
		_buttons[action] = button
		column.add_child(button)
	column.add_child(HSeparator.new())
	column.add_child(_prefs)


func _choose(index: int) -> void:
	if not _widget_active(_picker) or _picker.disabled:
		return
	if index >= 0 and index < Demo.CASES.size():
		_set_source(Demo.make(Demo.CASES[index]), index)


func _apply(action: String) -> void:
	var source_button: Button = _buttons.get(action)
	if not _widget_active(source_button) or source_button.disabled:
		return
	if action not in Compat.view(_state).actions:
		return
	_interrupted = false
	_state = Compat.step(_state, action)
	_render_if_visible()
	var actions: Array[String] = Compat.view(_state).actions
	if not actions.is_empty():
		var button: Button = _buttons[actions[0]]
		if _widget_active(button) and not button.disabled:
			button.grab_focus()


func _render() -> void:
	var view: Dictionary = Compat.view(_state)
	_picker.select(_selection_index)
	_status.text = COPY[view.status]
	if _interrupted:
		_status.text += " Намоиши нотамом бекор шуд; метавонед онро аз нав оғоз кунед."
	_backup.text = BACKUP_COPY[view.backup_status]
	if view.phase == "summary" and view.status in ["unavailable", "identity_mismatch", "unsupported"] and view.backup_status in Compat.READY:
		_backup.text += " Дар ин ҳолат намоиши нусха баста аст."
	_backup.visible = view.phase == "backup_review" or (view.phase == "summary" and view.status not in Compat.READY)
	_progress.visible = view.phase == "loading"
	_progress.value = view.step
	_info.text = ""
	if view.phase == "loading":
		_info.text = "Қадам %d аз 2." % view.step
	elif view.phase == "display":
		var source_label: String = "Нусхаи эҳтиётии намунавӣ" if view.selected == "backup" else "Сабти асосии намунавӣ"
		_info.text = "%s · %s · дақиқаи сохта %d.\nВерсияи манбаъ: %d; шакли намоиш: %d." % [
			source_label, view.record.preview.location, view.record.preview.checkpoint_minute,
			view.record.source_version, view.record.display_version
		]
	_info.visible = not _info.text.is_empty()
	var display: Dictionary = view.appearance.settings
	var font_percent: int = display.font_percent
	_prefs.text = "%s Андозаи матн: %d%%. Танзимоти намоиш ба маълумоти ҷаҳон вобаста нест." % [
		PREF_COPY[view.appearance.status], font_percent
	]
	_info.add_theme_font_size_override("font_size", roundi(16.0 * font_percent / 100.0))
	_info.add_theme_color_override("font_color", Color.WHITE if display.high_contrast else Color("#e9f4ec"))
	for action: String in _buttons:
		var button: Button = _buttons[action]
		button.visible = action in view.actions
		button.disabled = not button.visible
