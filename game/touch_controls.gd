extends Control
## One owner per finger. Android touch never falls through to mouse camera input.
signal action_requested(action: StringName)

var move_vector := Vector2.ZERO
var look_delta := Vector2.ZERO
var sprint_held := false
var movement_finger := -1
var max_touch_count := 0
var look_finger := -1
var action_fingers: Dictionary = {}
var stick_origin := Vector2.ZERO
var stick_position := Vector2.ZERO
var look_position := Vector2.ZERO
var enabled := true
var hud_visible := true
var context_action: StringName = &""
var context_label := ""
var context_icon := "hand"
var left_handed := false
var touch_scale := 1.0
var mouse_looking := false
var keyboard_keys: Dictionary = {}
var feedback: Dictionary = {}
var _font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = ThemeDB.fallback_font
	set_process_input(true)
	get_viewport().size_changed.connect(reset_input)

func viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size

func control_scale() -> float:
	var s := viewport_size()
	return clampf(minf(s.x / 1280.0, s.y / 720.0), 0.65, 2.0) * touch_scale

func stick_rest() -> Vector2:
	var s := viewport_size()
	var factor := control_scale()
	return Vector2(s.x - 140.0 * factor if left_handed else 140.0 * factor, s.y - 132.0 * factor)

func action_centers() -> Dictionary:
	var s := viewport_size()
	var f := control_scale()
	var right := 98.0 * f if left_handed else s.x - 98.0 * f
	var inner := 190.0 * f if left_handed else s.x - 190.0 * f
	return {&"jump": Vector2(right, s.y - 100.0 * f),
		&"sprint": Vector2(inner, s.y - 72.0 * f),
		&"context": Vector2(right, s.y - 222.0 * f),
		&"secondary": Vector2(inner, s.y - 190.0 * f),
		&"camera": Vector2(s.x - 124.0 * f, 56.0 * f),
		&"settings": Vector2(s.x - 52.0 * f, 56.0 * f)}

var secondary_visible := false
var secondary_label := "Гузоштан"

func _action_at(at: Vector2) -> StringName:
	if not hud_visible:
		return &""
	var centers := action_centers()
	for name: StringName in centers:
		if not hud_visible and name != &"settings":
			continue
		if name == &"context" and context_action.is_empty():
			continue
		if name == &"secondary" and not secondary_visible:
			continue
		var radius: float = (38.0 if name in [&"settings", &"camera"] else 45.0) * control_scale()
		if at.distance_to(centers[name]) <= radius:
			return name
	return &""

func _in_move_region(at: Vector2) -> bool:
	var s := viewport_size()
	var horizontal := at.x > s.x * 0.58 if left_handed else at.x < s.x * 0.42
	return horizontal and at.y > s.y * 0.43

func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not hud_visible and touch.pressed and touch.double_tap:
			reset_input()
			action_requested.emit(&"photo")
			get_viewport().set_input_as_handled()
			return
		if not touch.pressed or touch.canceled:
			_release_finger(touch.index)
		else:
			var action := _action_at(touch.position)
			if not action.is_empty():
				action_fingers[touch.index] = action
				_activate(action)
			elif hud_visible and movement_finger < 0 and _in_move_region(touch.position):
				movement_finger = touch.index
				stick_origin = touch.position
				stick_position = touch.position
			elif look_finger < 0:
				look_finger = touch.index
				look_position = touch.position
		max_touch_count = maxi(max_touch_count, int(movement_finger >= 0) + int(look_finger >= 0) + action_fingers.size())
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == movement_finger:
			stick_position = drag.position
			var offset := (stick_position - stick_origin) / (76.0 * control_scale())
			var magnitude := offset.length()
			move_vector = offset.normalized() * clampf((magnitude - 0.12) / 0.88, 0.0, 1.0) if magnitude > 0.12 else Vector2.ZERO
		elif drag.index == look_finger:
			look_delta += drag.position - look_position
			look_position = drag.position
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mouse := event as InputEventMouseButton
		if not hud_visible and mouse.pressed and mouse.double_click:
			action_requested.emit(&"photo")
			return
		if mouse.button_index == MOUSE_BUTTON_RIGHT:
			mouse_looking = mouse.pressed
		elif mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			var action := _action_at(mouse.position)
			if not action.is_empty():
				_activate(action)
		elif mouse.button_index == MOUSE_BUTTON_LEFT and not mouse.pressed:
			sprint_held = false
	elif event is InputEventMouseMotion and mouse_looking and event.device != InputEvent.DEVICE_ID_EMULATION:
		look_delta += (event as InputEventMouseMotion).relative
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.echo:
			return
		var code := key.physical_keycode if key.physical_keycode else key.keycode
		keyboard_keys[code] = key.pressed
		if key.pressed:
			match code:
				KEY_SPACE: _activate(&"jump")
				KEY_C: _activate(&"camera")
				KEY_E: _activate(&"context")
				KEY_Q: _activate(&"secondary")
				KEY_ESCAPE: _activate(&"settings")
				KEY_F: action_requested.emit(&"photo")
	queue_redraw()

func _activate(action: StringName) -> void:
	feedback[action] = 0.2
	if action == &"sprint":
		sprint_held = true
	elif action == &"context":
		if not context_action.is_empty():
			action_requested.emit(context_action)
	elif action != &"secondary" or secondary_visible:
		action_requested.emit(action)

func _release_finger(index: int) -> void:
	if index == movement_finger:
		movement_finger = -1
		move_vector = Vector2.ZERO
	if index == look_finger:
		look_finger = -1
	if action_fingers.has(index):
		if action_fingers[index] == &"sprint":
			sprint_held = false
		action_fingers.erase(index)

func movement() -> Vector2:
	var keyboard := Vector2(float(keyboard_keys.get(KEY_D, false)) - float(keyboard_keys.get(KEY_A, false)), float(keyboard_keys.get(KEY_S, false)) - float(keyboard_keys.get(KEY_W, false)))
	return keyboard.normalized() if keyboard.length_squared() > 0.0 else move_vector

func running() -> bool:
	return sprint_held or bool(keyboard_keys.get(KEY_SHIFT, false))

func consume_look() -> Vector2:
	var result := look_delta
	look_delta = Vector2.ZERO
	return result

func reset_input() -> void:
	movement_finger = -1
	look_finger = -1
	move_vector = Vector2.ZERO
	look_delta = Vector2.ZERO
	sprint_held = false
	mouse_looking = false
	action_fingers.clear()
	keyboard_keys.clear()
	queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		reset_input()

func _process(delta: float) -> void:
	if not feedback.is_empty():
		for action: StringName in feedback.keys():
			feedback[action] -= delta
			if feedback[action] <= 0.0:
				feedback.erase(action)
		queue_redraw()

func _draw() -> void:
	if not enabled or not hud_visible:
		return
	var f := control_scale()
	var ink := Color(0.94, 0.96, 0.90, 0.85)
	var glass := Color(0.04, 0.10, 0.12, 0.25)
	if hud_visible:
		var origin := stick_origin if movement_finger >= 0 else stick_rest()
		draw_circle(origin, 76.0 * f, glass)
		draw_arc(origin, 76.0 * f, 0.0, TAU, 56, Color(0.95, 0.96, 0.90, 0.28), 1.5 * f, true)
		var knob := origin + move_vector * 52.0 * f
		draw_circle(knob, 28.0 * f, Color(0.94, 0.96, 0.90, 0.14))
		draw_arc(knob, 28.0 * f, 0.0, TAU, 32, ink * Color(1, 1, 1, 0.55), 2.0 * f, true)
	var centers := action_centers()
	for action: StringName in centers:
		if not hud_visible and action != &"settings":
			continue
		if action == &"context" and context_action.is_empty():
			continue
		if action == &"secondary" and not secondary_visible:
			continue
		var c: Vector2 = centers[action]
		var r := (27.0 if action in [&"settings", &"camera"] else 36.0) * f
		draw_circle(c, r, Color(0.62, 0.76, 0.70, 0.36) if feedback.has(action) else glass)
		draw_arc(c, r, 0, TAU, 36, Color(0.95, 0.96, 0.90, 0.22), f, true)
		_draw_icon(action, c, f, ink)
		if action in [&"context", &"secondary"] and _font != null:
			var label := context_label if action == &"context" else secondary_label
			var font_size := int(17.0 * f)
			var width := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(_font, c + Vector2(-width * 0.5, 58.0 * f), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)

func _draw_icon(action: StringName, c: Vector2, s: float, color: Color) -> void:
	var w := 2.2 * s
	match action:
		&"jump":
			draw_line(c + Vector2(0, 14) * s, c + Vector2(0, -14) * s, color, w, true)
			draw_polyline(PackedVector2Array([c + Vector2(-12, -2)*s, c + Vector2(0,-14)*s, c + Vector2(12,-2)*s]), color, w, true)
		&"sprint":
			draw_polyline(PackedVector2Array([c+Vector2(-12,12)*s,c+Vector2(0,0)*s,c+Vector2(-12,-12)*s]),color,w,true)
			draw_polyline(PackedVector2Array([c+Vector2(0,12)*s,c+Vector2(12,0)*s,c+Vector2(0,-12)*s]),color,w,true)
		&"camera":
			draw_rect(Rect2(c + Vector2(-16,-10)*s,Vector2(32,23)*s),color,false,w)
			draw_arc(c + Vector2(0,1)*s,7*s,0,TAU,24,color,w,true)
			draw_line(c+Vector2(-7,-14)*s,c+Vector2(7,-14)*s,color,w,true)
		&"settings":
			for y in [-10,0,10]:
				draw_line(c+Vector2(-14,y)*s,c+Vector2(14,y)*s,color,w,true)
				draw_circle(c+Vector2(-6 if y==0 else 6,y)*s,3*s,color)
		&"secondary":
			draw_line(c+Vector2(0,-12)*s,c+Vector2(0,10)*s,color,w,true)
			draw_polyline(PackedVector2Array([c+Vector2(-8,4)*s,c+Vector2(0,12)*s,c+Vector2(8,4)*s]),color,w,true)
			draw_line(c+Vector2(-14,17)*s,c+Vector2(14,17)*s,color,w,true)
		&"context":
			if context_icon == "talk":
				draw_arc(c,15*s,-PI,PI*0.70,28,color,w,true)
				draw_polyline(PackedVector2Array([c+Vector2(-8,13)*s,c+Vector2(-13,19)*s,c+Vector2(-12,8)*s]),color,w,true)
			else:
				draw_arc(c,14*s,0,TAU,32,color,w,true)
				draw_line(c+Vector2(-7,0)*s,c+Vector2(7,0)*s,color,w,true)
				draw_line(c+Vector2(0,-7)*s,c+Vector2(0,7)*s,color,w,true)
