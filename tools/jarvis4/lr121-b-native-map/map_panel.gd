extends ScrollContainer

const Model := preload("res://map_model.gd")
const Sketch := preload("res://map_sketch.gd")
var model := Model.new()
var column := VBoxContainer.new()
var _filters := GridContainer.new()
var _list := VBoxContainer.new()
var _sketch := Sketch.new()
var _category_keys := {}
var _count := Label.new()
var _notice := Label.new()
var _details := Label.new()
var _open := CheckButton.new()
var _render_rev := 0

func _ready() -> void:
	var margins := MarginContainer.new()
	margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 16)
	add_child(margins)
	margins.add_child(column)
	column.add_theme_constant_override("separation", 9)
	_caption("Харитаи OROM", true)
	_caption("Намуна · Маконҳои сохта · Бе GPS")
	column.add_child(_filters)
	_filters.columns = 2
	_filters.add_theme_constant_override("h_separation", 6)
	_filters.add_theme_constant_override("v_separation", 6)
	_filter_key("all", "Ҳама")
	for kind in Model.CATEGORIES:
		_filter_key(kind, Model.CATEGORIES[kind])
	_open.name = "OnlyOpen"
	_open.text = "Фақат ҷойҳои кушода"
	_style_button(_open)
	_open.toggled.connect(_change_open)
	column.add_child(_open)
	_button(column, "Reset", "Барқарор кардани филтрҳо", _reset)
	_style_line(_count, true)
	column.add_child(_count)
	column.add_child(_sketch)
	_caption("+: бунгоҳ · Мураббаъ: мактаб · Ромб: дӯкон · Доира: боғ")
	_caption("Нишонаро аз рӯйхат интихоб кунед.")
	_style_line(_notice)
	column.add_child(_notice)
	_style_line(_details, true)
	column.add_child(_details)
	_list.name = "Places"
	column.add_child(_list)
	if model.snapshot().revision < 0:
		model.ingest(Model.example(1))
	_render()
	_category_keys.all.grab_focus()

func apply_snapshot(feed: Variant) -> String:
	var result := model.ingest(feed)
	if is_node_ready():
		if result != "ok":
			_notice.text = "Навсозӣ қабул нашуд. Харитаи пешина боқӣ монд."
			_notice.show()
		else:
			var focused := get_viewport().gui_get_focus_owner()
			var id := String(focused.name) if focused and focused.get_parent() == _list else ""
			_render(id)
	return result

func _category(kind: String) -> void:
	model.filter(kind, _open.button_pressed)
	_render()

func _change_open(enabled: bool) -> void:
	model.filter(model.snapshot().category, enabled)
	_render()

func _reset() -> void:
	model.reset_view()
	_render()
	_category_keys.all.grab_focus()

func _choose(id: String, render_rev: int) -> void:
	if render_rev == _render_rev and model.select(id) == "ok":
		_render("Place_" + id)

func _render(focus_place := "") -> void:
	_render_rev += 1
	var s := model.snapshot()
	for kind in _category_keys:
		_category_keys[kind].set_pressed_no_signal(kind == s.category)
	_open.set_pressed_no_signal(s.open_only)
	_notice.hide()
	_details.text = ""
	_details.hide()
	_count.text = "Ҷойҳо: %d" % s.shown.size()
	_sketch.sync(s.shown, s.selected)
	for row in _list.get_children():
		_list.remove_child(row)
		row.queue_free()
	if s.shown.is_empty():
		_notice.text = "Дар ин намуна ҷойе нест." if s.source_count == 0 else "Бо ин филтр ҷойе ёфт нашуд."
		_notice.show()
	for row in s.shown:
		var key: String = "Place_" + row.id
		var description: String = "%s · %s" % [row.title, Model.STATUS[row.status]]
		if row.id == s.selected:
			_details.text = "Интихоб: %s · %s" % [description, Model.CATEGORIES[row.kind]]
			_details.show()
		var button := _button(_list, key, description, _choose.bind(row.id, _render_rev))
		button.toggle_mode = true
		button.set_pressed_no_signal(row.id == s.selected)
		if key == focus_place:
			button.grab_focus()
	if not focus_place.is_empty() and not _list.has_node(focus_place):
		_category_keys[s.category].grab_focus()

func _style_line(label: Label, strong := false) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("a6eadf") if strong else Color("e9f6fc"))
	label.add_theme_font_size_override("font_size", 21 if strong else 16)

func _caption(value: String, strong := false) -> void:
	var label := Label.new()
	_style_line(label, strong)
	label.text = value
	column.add_child(label)

func _style_button(button: BaseButton) -> void:
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size.y = 52.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("a6eadf")
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)

func _button(parent: Container, key: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = key
	button.text = title
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_button(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _filter_key(kind: String, label: String) -> void:
	var button := _button(_filters, "Filter_" + kind, label, _category.bind(kind))
	button.toggle_mode = true
	_category_keys[kind] = button
