extends Control
## Standalone demonstration of mock capture metadata; does not invoke a capture backend.

const Model = preload("res://capture_model.gd")
const LIVE_POLITE := 1
const MESSAGE := {
	"request_issued": "Дархости намунавӣ омода аст.",
	"capture_added": "Тавсифи намунавӣ ба галерея илова шуд.",
	"capture_canceled": "Дархост бекор шуд.",
	"failure_recorded": "Сабти намунавӣ муваффақ нашуд; дубора кӯшиш кунед.",
	"entry_removed": "Тавсифи интихобшуда хориҷ шуд.",
	"gallery_full": "Галерея пур аст. Аввал як тавсифро хориҷ кунед.",
	"capture_pending": "Дархости дигар ҳоло дар интизор аст.",
	"unknown_fixture": "Намуна шинохта нашуд.",
	"stale_callback": "Натиҷаи кӯҳна ё такрорӣ қабул нашуд.",
	"stale_cancel": "Дархости мувофиқ барои бекоркунӣ нест.",
	"wrong_descriptor": "Тавсиф ба дархост мувофиқ нест.",
	"invalid_callback": "Натиҷаи намунавӣ нодуруст аст.",
	"missing_entry": "Тавсиф ёфт нашуд.",
	"invalid_action": "Амали ношинос.",
	"invalid_state": "Ҳолати намунавӣ дастнорас аст.",
	"generation_exhausted": "Намунаи нав оғоз кунед.",
}

var _state: Dictionary = {}
var _picker: OptionButton
var _request: Button
var _complete: Button
var _fail: Button
var _cancel: Button
var _status: Label
var _gallery_title: Label
var _gallery: VBoxContainer
var _lifecycle_canceled := false


func _enter_tree() -> void:
	# _ready is not called on a normal reattachment of the same node.
	_sync_lifecycle_view.call_deferred()


func _exit_tree() -> void:
	_cancel_for_lifecycle()


func _ready() -> void:
	_state = Model.initial("scene-%d" % get_instance_id())
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 12)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)
	_line(layout, "Heading", "Сабт ва галереяи намунавӣ").add_theme_font_size_override("font_size", 22)
	_line(layout, "Banner", "Ин танҳо тавсиф аст. Камера ва тасвири воқеӣ истифода намешаванд.")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 7)
	scroll.add_child(controls)
	_line(controls, "FixtureLabel", "Намунаро интихоб кунед")
	_picker = OptionButton.new()
	_picker.name = "CaptureFixture"
	_picker.accessibility_name = "Намунаро интихоб кунед"
	_picker.custom_minimum_size.y = 48
	for fixture in Model.FIXTURE_IDS:
		_picker.add_item(Model.descriptor(fixture).caption)
	controls.add_child(_picker)
	_request = _button(controls, "RequestButton", "Дархости сабти намунавӣ")
	_request.pressed.connect(func() -> void:
		if _picker.selected >= 0:
			_run("request", Model.FIXTURE_IDS[_picker.selected])
	)
	_complete = _button(controls, "CompleteButton", "Натиҷаи намунавии дуруст")
	_complete.pressed.connect(func() -> void:
		receive_demo_callback(Model.demo_callback(_state.pending))
	)
	_fail = _button(controls, "FailButton", "Натиҷаи намунавии хато")
	_fail.pressed.connect(func() -> void:
		receive_demo_callback(Model.demo_callback(_state.pending, "capture_unavailable"))
	)
	_cancel = _button(controls, "CancelButton", "Бекоркунии дархост")
	_cancel.pressed.connect(func() -> void:
		_run("cancel", _state.pending)
	)
	_status = _line(controls, "Status", "")
	_status.set("accessibility_live", LIVE_POLITE)
	_gallery_title = _line(controls, "GalleryHeading", "")
	_gallery_title.focus_mode = Control.FOCUS_ALL
	_gallery = VBoxContainer.new()
	_gallery.name = "GalleryRows"
	controls.add_child(_gallery)
	visibility_changed.connect(_on_visibility_changed)
	_refresh()


func _line(parent: Node, node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Node, node_name: String, text: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.accessibility_name = text
	button.custom_minimum_size.y = 48
	parent.add_child(button)
	return button


func get_preview_snapshot() -> Dictionary:
	return _state.duplicate(true)


func _live_view() -> bool:
	return (not is_queued_for_deletion() and is_inside_tree() and is_visible_in_tree()
		and is_instance_valid(_status) and _status.is_inside_tree())


func _cancel_for_lifecycle() -> void:
	if _state.is_empty() or _state.pending.is_empty():
		return
	var canceled := Model.transition(_state, "cancel", _state.pending)
	if canceled.changed:
		_state = canceled.state
		_lifecycle_canceled = true


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_cancel_for_lifecycle()
	else:
		_sync_lifecycle_view()


func _sync_lifecycle_view() -> void:
	if _live_view() and _lifecycle_canceled:
		_lifecycle_canceled = false
		_refresh()
		_status.text = "Дархост бекор шуд: намоиш дигар фаъол набуд."


func _focus_if_live(control: Control) -> void:
	if (_live_view() and is_instance_valid(control) and control.is_inside_tree()
			and control.is_visible_in_tree() and not control.is_queued_for_deletion()):
		control.grab_focus()


func receive_demo_callback(value: Variant) -> void:
	_run("complete", value)


func _run(action: String, value: Variant) -> void:
	if not _live_view():
		return
	# A reattached view may receive a fresh signal before the deferred repaint.
	_sync_lifecycle_view()
	var result := Model.transition(_state, action, value)
	_status.text = MESSAGE[result.code]
	if not result.changed:
		return
	_state = result.state
	_refresh()
	match result.code:
		"request_issued":
			_focus_if_live(_complete)
		"entry_removed":
			_focus_if_live(_gallery_title)
		_:
			if _request.disabled:
				_focus_if_live(_gallery_title)
			else:
				_focus_if_live(_request)


func _refresh() -> void:
	var waiting: bool = not _state.pending.is_empty()
	var full: bool = _state.gallery.size() == Model.CAPACITY
	_picker.disabled = waiting
	_request.disabled = waiting or full
	_complete.disabled = not waiting
	_fail.disabled = not waiting
	_cancel.disabled = not waiting
	_gallery_title.text = "Галереяи намунавӣ: %d аз %d" % [_state.gallery.size(), Model.CAPACITY]
	for old in _gallery.get_children():
		_gallery.remove_child(old)
		old.queue_free()
	if _state.gallery.is_empty():
		_line(_gallery, "EmptyGallery", "Ҳоло ягон тавсиф нест.")
	for item in _state.gallery:
		var row := VBoxContainer.new()
		row.name = "GalleryEntry_" + str(item.token.generation)
		_gallery.add_child(row)
		_line(row, "Descriptor", "%s · %d × %d" % [item.descriptor.caption,
			item.descriptor.width, item.descriptor.height])
		var remove := _button(row, "Remove", "Хориҷ кардан")
		remove.accessibility_name = "Хориҷ кардан: " + item.descriptor.caption + " · " + str(item.token.generation)
		remove.pressed.connect(func() -> void:
			if remove.is_inside_tree():
				_run("remove", item.entry_id)
		)
