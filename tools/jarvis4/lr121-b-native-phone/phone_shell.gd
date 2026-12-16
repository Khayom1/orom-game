extends Control
## Standalone mock phone shell. App cards do not call game or device services.

const Model = preload("res://phone_model.gd")
const MOCK_ONLY := "Ин танҳо намуна аст. Ба телефони шумо пайваст нест."
const VOLUME_LABEL := "Садои намунавӣ"
const TARGET_HEIGHT := 48.0

var _state := Model.initial()
var _heading: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _back_button: Button
var _quick_button: Button
var _quick_return_name := "QuickButton"


func _ready() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 12)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)

	var banner := _label(layout, "PreviewBanner", MOCK_ONLY)
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bar := HBoxContainer.new()
	layout.add_child(bar)
	_button(bar, "HomeButton", "Асосӣ", "home")
	_back_button = _button(bar, "BackButton", "Бозгашт", "back")
	_quick_button = _button(bar, "QuickButton", "Зуд", "quick")
	_quick_button.accessibility_name = "Танзимоти зуд"

	_heading = _label(layout, "ScreenHeading", "")
	_heading.add_theme_font_size_override("font_size", 24)
	_heading.focus_mode = Control.FOCUS_ALL
	_scroll = ScrollContainer.new()
	_scroll.name = "ScreenScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body)
	_draw()


func _label(parent: Node, node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	parent.add_child(label)
	return label


func _button(parent: Node, node_name: String, text: String, action: String,
		value: Variant = null) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.accessibility_name = text
	button.custom_minimum_size.y = TARGET_HEIGHT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void:
		if button.is_inside_tree():
			_navigate(action, value)
	)
	parent.add_child(button)
	return button


func get_preview_snapshot() -> Dictionary:
	return _state.duplicate()


func _navigate(action: String, value: Variant = null) -> void:
	var previous := _state
	var next := Model.transition(previous, action, value)
	if next == previous:
		return
	_state = next
	if action == "quick":
		_quick_return_name = "AppQuickButton" if value == "app" else "QuickButton"
	_draw()
	if action == "back":
		if previous.quick:
			var origin := _body.find_child(_quick_return_name, true, false) as Control
			(origin if origin != null else _quick_button).grab_focus()
			return
		var returned_to: Control
		if previous.app != "":
			returned_to = _body.find_child("App_" + previous.app, true, false) as Control
		elif previous.folder != "":
			returned_to = _body.find_child("Folder_" + previous.folder, true, false) as Control
		if returned_to != null:
			returned_to.grab_focus()
			return
	_heading.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if Model.page(_state) != "home":
			_navigate("back")
			get_viewport().set_input_as_handled()


func _draw() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	var page := Model.page(_state)
	_back_button.disabled = page == "home"
	match page:
		"home":
			_heading.text = "Асосӣ"
			_label(_body, "FolderHeading", "Ҷузвдонҳо")
			var folders := _grid("Folders")
			for key in Model.FOLDERS:
				_button(folders, "Folder_" + key, Model.FOLDER_LABELS[key], "open_folder", key)
			_label(_body, "DockHeading", "Навори зуд")
			_draw_apps(_grid("Dock"), Model.DOCK)
		"folder":
			_heading.text = Model.FOLDER_LABELS[_state.folder]
			_draw_apps(_grid("FolderApps"), Model.FOLDERS[_state.folder])
		"app":
			_heading.text = Model.APP_LABELS[_state.app]
			if _state.app == "settings":
				var note := _label(_body, "MockAppNote", "Ин танзимот танҳо ба намуна дахл доранд.")
				note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_button(_body, "AppQuickButton", "Танзимоти зуд", "quick", "app")
			else:
				var note := _label(_body, "MockAppNote",
					"Барномаи намунавӣ. Дар ин намоиш дастрас нест.")
				note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		"quick":
			_heading.text = "Танзимоти зуд"
			_draw_quick_preferences()
	_heading.accessibility_name = _heading.text


func _grid(node_name: String) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = node_name
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	return grid


func _draw_apps(grid: GridContainer, keys: Array) -> void:
	for key in keys:
		_button(grid, "App_" + key, Model.APP_LABELS[key], "open_app", key)


func _draw_quick_preferences() -> void:
	var label := _label(_body, "VolumeLabel", VOLUME_LABEL)
	var volume := HSlider.new()
	volume.name = "VolumeSlider"
	volume.accessibility_name = VOLUME_LABEL
	volume.min_value = 0
	volume.max_value = 100
	volume.step = 1
	volume.custom_minimum_size.y = TARGET_HEIGHT
	volume.value = _state.volume
	_body.add_child(volume)
	volume.accessibility_labeled_by_nodes = [volume.get_path_to(label)]
	var amount := _label(_body, "VolumeValue", "%d%%" % _state.volume)
	volume.value_changed.connect(func(value: float) -> void:
		if not volume.is_inside_tree():
			return
		_state = Model.transition(_state, "set_volume", int(value))
		volume.set_value_no_signal(_state.volume)
		amount.text = "%d%%" % _state.volume
	)

	_toggle("QuietToggle", "Огоҳиномаҳои намунавӣ хомӯш", "set_quiet", _state.quiet)
	_toggle("MotionToggle", "Ҳаракати камтар (намуна)", "set_motion", _state.reduce_motion)


func _toggle(node_name: String, text: String, action: String, enabled: bool) -> void:
	var toggle := CheckButton.new()
	toggle.name = node_name
	toggle.text = text
	toggle.accessibility_name = text
	toggle.custom_minimum_size.y = TARGET_HEIGHT
	toggle.button_pressed = enabled
	toggle.toggled.connect(func(value: bool) -> void:
		if not toggle.is_inside_tree():
			return
		_state = Model.transition(_state, action, value)
	)
	_body.add_child(toggle)
