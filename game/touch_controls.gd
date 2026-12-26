extends Control
## One owner per finger. Android touch never falls through to mouse camera input.
signal action_requested(action: StringName)
signal context_pressed

const HOLD_SECONDS := 0.48
var vehicle_mode := false
var driver_controls := false
var phone_focus := false
var swimming_mode := false
var reverse_selected := false
var deferred_presses: Dictionary = {}
var _mouse_action: StringName = &""

var move_vector := Vector2.ZERO
var look_delta := Vector2.ZERO
const DEAD_ZONE := 0.095
const WALK_LIMIT := 0.68
const STICK_RADIUS := 82.0
var movement_finger := -1
var max_touch_count := 0
var look_finger := -1
var action_fingers: Dictionary = {}
var stick_origin := Vector2.ZERO
var stick_position := Vector2.ZERO
var look_position := Vector2.ZERO
var _app_paused := false
var _app_focused := true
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

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	return Vector2(140.0 * factor, s.y - 132.0 * factor)

func set_swimming_mode(active: bool) -> void:
	if swimming_mode == active: return
	swimming_mode = active
	if active:
		# These actions become unavailable in deep water. Retire only their
		# owners; the original swim/look fingers must continue without a lift.
		for owner: int in action_fingers.keys():
			if action_fingers[owner] in [&"jump", &"phone"]:
				_release_finger(owner, true)
		if _mouse_action in [&"jump", &"phone"]: _mouse_action = &""
		feedback.erase(&"jump")
		feedback.erase(&"phone")
	queue_redraw()

func action_centers() -> Dictionary:
	var s := viewport_size()
	var f := control_scale()
	var common := {&"camera": Vector2(s.x-124.0*f,56.0*f), &"settings": Vector2(s.x-52.0*f,56.0*f)}
	if not swimming_mode: common[&"phone"] = Vector2(s.x-196.0*f,56.0*f)
	if phone_focus: return common
	if vehicle_mode:
		common[&"exit_vehicle"] = Vector2(s.x-98.0*f,s.y-225.0*f)
		if driver_controls:
			common[&"accelerate"] = Vector2(s.x-98.0*f,s.y-100.0*f)
			common[&"brake"] = Vector2(s.x-205.0*f,s.y-100.0*f)
			common[&"reverse"] = Vector2(s.x-205.0*f,s.y-225.0*f)
			common[&"horn"] = Vector2(s.x-300.0*f,s.y-100.0*f)
			common[&"lights"] = Vector2(s.x-300.0*f,s.y-225.0*f)
		return common
	if not swimming_mode: common[&"jump"] = Vector2(s.x-98.0*f,s.y-100.0*f)
	common[&"context"] = Vector2(s.x-98.0*f,s.y-222.0*f)
	common[&"secondary"] = Vector2(s.x-190.0*f,s.y-190.0*f)
	return common

var secondary_visible := false
var secondary_label := "Гузоштан"

func _action_at(at: Vector2) -> StringName:
	if not hud_visible:
		return &""
	var centers := action_centers()
	var nearest:=INF
	var hit:StringName=&""
	# Touch targets are deliberately generous. If they overlap, resolve by
	# proximity rather than dictionary order; a tap nearer the phone must
	# not switch the camera merely because its entry was listed first.
	for name: StringName in centers:
		if name == &"context" and context_action.is_empty():
			continue
		if name == &"secondary" and not secondary_visible:
			continue
		var radius: float = (38.0 if name in [&"settings", &"camera", &"phone", &"recovery_drop"] else 45.0) * control_scale()
		var distance:=at.distance_squared_to(centers[name])
		if distance<=radius*radius and distance<nearest:
			nearest=distance
			hit=name
	return hit

func _in_move_region(at: Vector2) -> bool:
	var s := viewport_size()
	return at.x >= 0.0 and at.x < s.x * 0.5 and at.y >= s.y * 0.5 and at.y <= s.y

func _input(event: InputEvent) -> void:
	if not enabled or _app_paused or not _app_focused:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not hud_visible and touch.pressed and touch.double_tap:
			reset_input()
			action_requested.emit(&"photo")
			get_viewport().set_input_as_handled()
			return
		if not touch.pressed or touch.canceled:
			_release_finger(touch.index, touch.canceled)
		else:
			var action := _action_at(touch.position)
			if not action.is_empty():
				action_fingers[touch.index] = action
				_begin_action(action, touch.index)
			elif phone_focus:
				return
			elif hud_visible and _in_move_region(touch.position):
				# A second finger on the movement side must not steal the look channel.
				if movement_finger < 0:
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
		if phone_focus and not action_fingers.has(drag.index): return
		if drag.index == movement_finger:
			stick_position = drag.position
			var offset := (stick_position - stick_origin) / (STICK_RADIUS * control_scale())
			var magnitude := offset.length()
			move_vector = offset.normalized() * clampf(inverse_lerp(DEAD_ZONE, 1.0, magnitude), 0.0, 1.0)
		elif drag.index == look_finger:
			look_delta += drag.position - look_position
			look_position = drag.position
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mouse := event as InputEventMouseButton
		if not hud_visible and mouse.pressed and mouse.double_click:
			action_requested.emit(&"photo")
			return
		if mouse.button_index == MOUSE_BUTTON_RIGHT and not phone_focus:
			mouse_looking = mouse.pressed
		elif mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_mouse_action = _action_at(mouse.position)
				if not _mouse_action.is_empty():
					action_fingers[-2] = _mouse_action
					_begin_action(_mouse_action,-2)
					get_viewport().set_input_as_handled()
			else:
				_release_finger(-2)
				_mouse_action = &""
	elif event is InputEventMouseMotion and mouse_looking and event.device != InputEvent.DEVICE_ID_EMULATION:
		look_delta += (event as InputEventMouseMotion).relative
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.echo:
			return
		var code := key.physical_keycode if key.physical_keycode else key.keycode
		if phone_focus and code not in [KEY_P,KEY_C,KEY_ESCAPE]: return
		keyboard_keys[code] = key.pressed
		if code == KEY_E and not key.pressed: _release_finger(-3)
		if key.pressed:
			match code:
				KEY_SPACE:
					if not vehicle_mode: _activate(&"jump")
				KEY_C: _activate(&"camera")
				KEY_P: _activate(&"phone")
				KEY_H:
					if vehicle_mode: _activate(&"horn")
				KEY_L:
					if vehicle_mode: _activate(&"lights")
				KEY_R:
					if vehicle_mode: _activate(&"reverse")
				KEY_E:
					if vehicle_mode: _activate(&"exit_vehicle")
					else: _begin_action(&"context", -3)
				KEY_Q: _activate(&"secondary")
				KEY_ESCAPE:
					_activate(&"settings")
					# Opening the panel must consume this same key; otherwise its
					# newly active unhandled-key handler immediately closes it.
					get_viewport().set_input_as_handled()
				KEY_F: action_requested.emit(&"photo")
	queue_redraw()

func _begin_action(action: StringName, owner: int) -> void:
	if action == &"context" and context_action == &"vehicle_enter":
		# One captured target per press: releasing a hold can never enter a seat.
		if not deferred_presses.is_empty(): return
		context_pressed.emit()
		deferred_presses[owner] = {"elapsed":0.0,"fired":false,"kind":context_action}
		feedback[action] = HOLD_SECONDS
	else:
		_activate(action)

func drive_input() -> Vector3:
	if not enabled or not vehicle_mode or not driver_controls or phone_focus: return Vector3.ZERO
	var throttle := float(&"accelerate" in action_fingers.values() or keyboard_keys.get(KEY_W,false))
	var reverse_key: bool = keyboard_keys.get(KEY_S,false)
	if reverse_key: throttle = -1.0
	elif reverse_selected: throttle = -throttle
	var brake := float(&"brake" in action_fingers.values() or keyboard_keys.get(KEY_SPACE,false))
	var steering := clampf(movement().x,-1.0,1.0)
	return Vector3(throttle,steering,brake)

func _activate(action: StringName) -> void:
	if swimming_mode and action in [&"jump", &"phone"]: return
	feedback[action] = 0.2
	if action == &"reverse": reverse_selected = not reverse_selected
	if action in [&"accelerate",&"brake"]: return
	if action == &"context":
		if not context_action.is_empty():
			action_requested.emit(context_action)
	elif action != &"secondary" or secondary_visible:
		action_requested.emit(action)

func _release_finger(index: int, canceled: bool = false) -> void:
	if deferred_presses.has(index):
		var press: Dictionary = deferred_presses[index]
		deferred_presses.erase(index)
		if not canceled and not press.fired:
			action_requested.emit(press.kind)
	if index == movement_finger:
		movement_finger = -1
		move_vector = Vector2.ZERO
	if index == look_finger:
		look_finger = -1
	action_fingers.erase(index)

func _keys() -> Vector2:
	return Vector2(float(keyboard_keys.get(KEY_D, false)) - float(keyboard_keys.get(KEY_A, false)), float(keyboard_keys.get(KEY_S, false)) - float(keyboard_keys.get(KEY_W, false)))

func movement() -> Vector2:
	var keyboard := _keys()
	return keyboard.normalized() if keyboard.length_squared() > 0.0 else move_vector

func travel_speed(walk: float, run: float) -> float:
	if not _keys().is_zero_approx():
		return run if keyboard_keys.get(KEY_SHIFT, false) else walk
	var strength := minf(move_vector.length(), 1.0)
	# The thumb crosses the walking threshold without an abrupt speed change.
	if strength <= WALK_LIMIT:
		return walk * strength / WALK_LIMIT
	return lerpf(walk, run, smoothstep(WALK_LIMIT, 1.0, strength))

func running() -> bool:
	return travel_speed(1.0, 2.0) > 1.2

func consume_look() -> Vector2:
	var result := look_delta
	look_delta = Vector2.ZERO
	return result

func reset_input() -> void:
	movement_finger = -1
	look_finger = -1
	move_vector = Vector2.ZERO
	look_delta = Vector2.ZERO
	stick_origin = Vector2.ZERO
	stick_position = Vector2.ZERO
	mouse_looking = false
	action_fingers.clear()
	deferred_presses.clear()
	_mouse_action = &""
	keyboard_keys.clear()
	queue_redraw()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT: _app_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN: _app_focused = true
		NOTIFICATION_APPLICATION_PAUSED: _app_paused = true
		NOTIFICATION_APPLICATION_RESUMED: _app_paused = false
		_: return
	if not _app_focused or _app_paused: reset_input()

func _process(delta: float) -> void:
	for owner in deferred_presses.keys():
		var press: Dictionary = deferred_presses[owner]
		press.elapsed += delta
		if not press.fired and press.elapsed >= HOLD_SECONDS:
			press.fired = true
			action_requested.emit(&"vehicle_hold")
		queue_redraw()
	if not feedback.is_empty():
		for action: StringName in feedback.keys():
			feedback[action] -= delta
			if feedback[action] <= 0.0:
				feedback.erase(action)
		queue_redraw()

func _action_chrome(_action:StringName)->bool:
	return true

func _draw() -> void:
	if not enabled or not hud_visible:
		return
	var f := control_scale()
	var ink := Color(0.94, 0.96, 0.90, 0.85)
	var glass := Color(0.04, 0.10, 0.12, 0.25)
	if movement_finger >= 0 and not phone_focus:
		var origin := stick_origin
		draw_circle(origin, STICK_RADIUS * f, glass)
		draw_arc(origin, STICK_RADIUS * f, 0.0, TAU, 56, Color(0.95, 0.96, 0.90, 0.28), 1.5 * f, true)
		var knob := origin + move_vector * 54.0 * f
		if move_vector.length() > WALK_LIMIT:
			var angle := move_vector.angle()
			draw_arc(origin, STICK_RADIUS * f, angle - 0.66, angle + 0.66, 24, Color(0.6, 1.0, 0.86, 0.85), 3.5 * f, true)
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
		var r := (27.0 if action in [&"settings", &"camera", &"phone", &"recovery_drop"] else 36.0) * f
		if not _action_chrome(action):continue
		draw_circle(c, r, Color(0.62, 0.76, 0.70, 0.36) if feedback.has(action) else glass)
		draw_arc(c, r, 0, TAU, 36, Color(0.95, 0.96, 0.90, 0.22), f, true)
		_draw_icon(action, c, f, ink)
		if action == &"context" and not deferred_presses.is_empty():
			var progress: float = minf(deferred_presses.values()[0].elapsed/HOLD_SECONDS,1.0)
			draw_arc(c,r+5*f,-PI/2,-PI/2+TAU*progress,40,Color(0.6,1.0,0.86),3*f,true)

func _draw_icon(action: StringName, c: Vector2, s: float, color: Color) -> void:
	var w := 2.2 * s
	match action:
		&"phone":
			draw_style_box(_phone_outline(),Rect2(c+Vector2(-10,-17)*s,Vector2(20,34)*s))
			draw_line(c+Vector2(-4,12)*s,c+Vector2(4,12)*s,color,w,true)
		&"accelerate":
			_path(c,s,color,[Vector2(-12,9),Vector2(0,-9),Vector2(12,9)])
			_path(c+Vector2(0,-8)*s,s,color,[Vector2(-12,9),Vector2(0,-9),Vector2(12,9)])
		&"brake":
			for x in [-6,6]: draw_rect(Rect2(c+Vector2(x-3,-14)*s,Vector2(6,28)*s),color)
		&"reverse":
			draw_string(ThemeDB.fallback_font,c+Vector2(-8,8)*s,"R" if reverse_selected else "D",HORIZONTAL_ALIGNMENT_LEFT,-1,23*s,color)
		&"exit_vehicle":
			_path(c,s,color,[Vector2(-3,-16),Vector2(-14,-16),Vector2(-14,16),Vector2(-3,16)])
			_path(c,s,color,[Vector2(5,-9),Vector2(14,0),Vector2(5,9)])
			draw_line(c+Vector2(-5,0)*s,c+Vector2(14,0)*s,color,w,true)
		&"horn":
			_path(c,s,color,[Vector2(-15,-6),Vector2(-5,-6),Vector2(8,-14),Vector2(8,14),Vector2(-5,6),Vector2(-15,6),Vector2(-15,-6)])
			draw_arc(c+Vector2(8,0)*s,13*s,-0.6,0.6,16,color,w,true)
		&"lights":
			draw_arc(c+Vector2(1,0)*s,13*s,PI/2,PI*1.5,24,color,w,true)
			draw_line(c+Vector2(1,-13)*s,c+Vector2(1,13)*s,color,w,true)
			for y in [-9,0,9]: draw_line(c+Vector2(6,y)*s,c+Vector2(17,y)*s,color,w,true)
		&"jump":
			draw_line(c + Vector2(0, 14) * s, c + Vector2(0, -14) * s, color, w, true)
			draw_polyline(PackedVector2Array([c + Vector2(-12, -2)*s, c + Vector2(0,-14)*s, c + Vector2(12,-2)*s]), color, w, true)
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
			if context_action == &"borrow_vehicle":
				draw_arc(c+Vector2(-8,-7)*s,8*s,0,TAU,24,color,w,true)
				_path(c,s,color,[Vector2(-2,-1),Vector2(13,14),Vector2(18,9)])
				draw_line(c+Vector2(8,9)*s,c+Vector2(13,4)*s,color,w,true)
			elif context_action == &"talk":
				draw_arc(c,15*s,-PI,PI*0.70,28,color,w,true)
				draw_polyline(PackedVector2Array([c+Vector2(-8,13)*s,c+Vector2(-13,19)*s,c+Vector2(-12,8)*s]),color,w,true)
				for x in [-6, 0, 6]: draw_circle(c+Vector2(x,0)*s,1.5*s,color)
			elif context_action == &"observe":
				for side in [-1, 1]:
					draw_arc(c+Vector2(0,side*10)*s,21*s,(-2.58 if side>0 else 0.56),(-0.56 if side>0 else 2.58),24,color,w,true)
				draw_circle(c,5*s,color)
			elif context_action in [&"sit", &"stand", &"vehicle_enter"]:
				_path(c,s,color,[Vector2(-13,-15),Vector2(-10,6),Vector2(13,6),Vector2(13,16)])
				draw_line(c+Vector2(-10,6)*s,c+Vector2(-10,16)*s,color,w,true)
				var sign_y := -1 if context_action == &"stand" else 1
				var tip := c + Vector2(4,-8)*s
				_path(tip,s,color,[Vector2(-6,-2*sign_y),Vector2(0,4*sign_y),Vector2(6,-2*sign_y)])
			elif context_action in [&"door_open", &"door_close"]:
				_path(c,s,color,[Vector2(-13,15),Vector2(-13,-15),Vector2(10,-15),Vector2(10,15)])
				draw_rect(Rect2(c+Vector2(-10,-12)*s,Vector2(10,26)*s),color,false,w)
				var sign_x := 1 if context_action == &"door_open" else -1
				_path(c+Vector2(11,0)*s,s,color,[Vector2(-4*sign_x,-6),Vector2(2*sign_x,0),Vector2(-4*sign_x,6)])
			elif context_action == &"water":
				_path(c,s,color,[Vector2(-10,4),Vector2(0,-15),Vector2(10,4)])
				draw_arc(c+Vector2(0,4)*s,10*s,0,PI,24,color,w,true)
			elif context_action == &"throw":
				draw_circle(c+Vector2(-12,10)*s,4.5*s,color)
				draw_arc(c+Vector2(4,9)*s,17*s,-2.92,-1.05,24,color,w,true)
				_path(c,s,color,[Vector2(8,-13),Vector2(15,-5),Vector2(5,-3)])
			else:
				draw_circle(c+Vector2(0,-9)*s,5*s,color)
				_path(c,s,color,[Vector2(-16,5),Vector2(-8,4),Vector2(1,6),Vector2(14,1),Vector2(16,4),Vector2(4,13),Vector2(-16,12)])

func _path(c: Vector2, scale_factor: float, color: Color, points: Array) -> void:
	var path := PackedVector2Array()
	for point: Vector2 in points: path.append(c + point * scale_factor)
	draw_polyline(path, color, 2.2 * scale_factor, true)

func _phone_outline() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = Color(0.94,0.96,0.90,0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	return style
