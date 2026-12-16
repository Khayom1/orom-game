extends Control
## Lab-only native dispatch witness. No scene-to-handset or touch/gesture connector.

const Gate := preload("res://click_gate.gd")
var gate := Gate.new()
var surface := SubViewport.new()
var target := Button.new()
var counter := Label.new()
var clicks := 0
var _route_available := true

func _ready() -> void:
	var margins := MarginContainer.new()
	add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 16)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margins.add_child(layout)
	var banner := Label.new()
	banner.text = "OROM · Озмоиши пахши телефон"
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(banner)
	surface.size = Vector2i(260, 100)
	surface.handle_input_locally = true
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(surface)
	target.name = "NativeTarget"
	target.text = "Тугмаи намунавӣ"
	target.position = Vector2(20, 22)
	target.size = Vector2(220, 56)
	target.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	target.focus_mode = Control.FOCUS_NONE
	target.pressed.connect(_on_click)
	target.tree_exiting.connect(gate.invalidate)
	target.tree_entered.connect(_refresh)
	surface.add_child(target)
	surface.notify_mouse_entered()
	var view := TextureRect.new()
	view.texture = surface.get_texture()
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.custom_minimum_size.y = 120
	layout.add_child(view)
	layout.add_child(counter)
	counter.text = "Пахши қабулшуда: 0"
	for case in ["valid", "cancel", "outside", "reopen"]:
		var button := Button.new()
		button.text = {"valid": "Санҷиши дуруст", "cancel": "Бекор кардан",
			"outside": "Берун аз тугма", "reopen": "Пӯшидан ва боз кушодан"}[case]
		button.custom_minimum_size.y = 52
		button.pressed.connect(_run_case.bind(case))
		layout.add_child(button)
	target.visibility_changed.connect(_refresh)
	target.item_rect_changed.connect(_refresh)
	surface.size_changed.connect(_refresh)
	visibility_changed.connect(_refresh)
	_refresh()

func _exit_tree() -> void:
	gate.invalidate()

func set_route_available(value: bool) -> void:
	_route_available = value
	_refresh()

## The host must change these two native policies through these gateways. Neither
## native property supplies a reliable change signal while a tap is only preflighted.
func set_target_enabled(enabled: bool) -> void:
	var disabled := not enabled
	if is_instance_valid(target) and target.disabled != disabled:
		gate.invalidate()
		target.disabled = disabled
	_refresh()

func set_target_action_mode(mode: BaseButton.ActionMode) -> void:
	if is_instance_valid(target) and target.action_mode != mode:
		gate.invalidate()
		target.action_mode = mode
	_refresh()

func replace_route() -> void:
	# Used by an explicit page/target switch even when the hit rect is unchanged.
	gate.invalidate()
	_refresh()

func _refresh() -> void:
	if not is_instance_valid(target) or not is_instance_valid(surface):
		gate.configure(false, Rect2(), Rect2())
		return
	var active := _route_available and is_inside_tree() and is_visible_in_tree()
	active = active and target.is_inside_tree() and target.get_parent() == surface
	active = active and not (is_queued_for_deletion() or surface.is_queued_for_deletion() or target.is_queued_for_deletion())
	active = active and target.is_visible_in_tree() and not target.disabled
	active = active and target.action_mode == BaseButton.ACTION_MODE_BUTTON_RELEASE
	gate.configure(active, Rect2(Vector2.ZERO, Vector2(surface.size)), target.get_global_rect())

func begin(contact: int, point: Vector2, canceled := false) -> Gate.Permit:
	_refresh()
	return gate.begin(contact, point, canceled)

func move(permit: Gate.Permit, contact: int, point: Vector2, canceled := false) -> bool:
	_refresh()
	return gate.move(permit, contact, point, canceled)

func finish(permit: Gate.Permit, contact: int, point: Vector2, canceled := false) -> bool:
	_refresh()
	if not gate.finish(permit, contact, point, canceled):
		return false
	# The native BaseButton sees a balanced pair only for a committed synthetic tap.
	# This lab has one destination. No real overlay, keyboard or drag path is hooked.
	surface.push_input(_mouse(point, true), true)
	surface.push_input(_mouse(point, false), true)
	return true

static func _mouse(point: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	return event

func _on_click() -> void:
	clicks += 1
	counter.text = "Пахши қабулшуда: %d" % clicks

func _run_case(kind: String) -> void:
	var point := target.get_global_rect().get_center()
	var permit := begin(0, point)
	match kind:
		"valid":
			finish(permit, 0, point)
		"cancel":
			finish(permit, 0, point, true)
		"outside":
			finish(permit, 0, Vector2(-1, -1))
		"reopen":
			set_route_available(false)
			set_route_available(true)
			finish(permit, 0, point)
