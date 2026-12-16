extends RefCounted
## Gesture intent only. No bindings, Player, persistence or world-state mutations.

enum Role { NONE, MOVE, LOOK, JUMP, CONTEXT }
const MIN_SAFE := Vector2(248.0, 180.0)
const DEADZONE := 0.14
const RUN_ON := 0.82
const RUN_OFF := 0.72
const DEFAULT_SENSITIVITY := 1.0

var _safe := Rect2()
var _move_area := Rect2()
var _buttons: Dictionary = {}
var _viewport := Rect2()
var _owner_by_role: Dictionary = {}
var _role_by_index: Dictionary = {}
var _awaiting_up: Dictionary = {}
var _radius := 56.0
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _move := Vector2.ZERO
var _running := false
var _look_delta := Vector2.ZERO
var _jump_taps := 0
var _context_taps := 0
var _context_allowed := true
var _sensitivity := DEFAULT_SENSITIVITY


## Converts an OS screen safe area to viewport-local units. No intersection is unusable.
static func map_safe_rect(viewport: Rect2, window_pixels: Rect2, safe_pixels: Rect2) -> Rect2:
	if not _valid_rect(viewport) or not _valid_rect(window_pixels) or not _valid_rect(safe_pixels):
		return Rect2()
	var clip := window_pixels.intersection(safe_pixels)
	if not clip.has_area():
		return Rect2()
	var offset_frac := (clip.position - window_pixels.position) / window_pixels.size
	var size_frac := clip.size / window_pixels.size
	var mapped := Rect2(viewport.position + offset_frac * viewport.size, size_frac * viewport.size)
	return mapped if _valid_rect(mapped) else Rect2()


static func _valid_rect(rect: Rect2) -> bool:
	return rect.position.is_finite() and rect.size.is_finite() and rect.end.is_finite() and rect.size.x > 0.0 and rect.size.y > 0.0


## A real layout change ends current gestures. Repeating identical geometry does not.
func configure(viewport: Rect2, reported_safe: Rect2) -> bool:
	var clipped := Rect2()
	if _valid_rect(viewport) and _valid_rect(reported_safe):
		clipped = viewport.intersection(reported_safe)
	if viewport == _viewport and clipped == _safe:
		return ready()
	cancel_all(true)
	_viewport = viewport
	_safe = clipped
	_move_area = Rect2()
	_buttons.clear()
	if not ready():
		return false
	var min_axis := minf(_safe.size.x, _safe.size.y)
	var size := clampf(min_axis * 0.19, 56.0, 88.0)
	_radius = clampf(min_axis * 0.16, 48.0, 88.0)
	var offset := Vector2(12.0, 12.0)
	var corner := _safe.end - offset - Vector2(size, size)
	_move_area = Rect2(_safe.position + Vector2(0.0, _safe.size.y * 0.45), Vector2(_safe.size.x * 0.47, _safe.size.y * 0.55))
	_buttons[Role.JUMP] = Rect2(corner, Vector2(size, size))
	_buttons[Role.CONTEXT] = Rect2(corner - Vector2(0.0, size + offset.y), Vector2(size, size))
	return true


func ready() -> bool:
	return _safe.size.x >= MIN_SAFE.x and _safe.size.y >= MIN_SAFE.y


func safe_rect() -> Rect2:
	return _safe


func button_rect(role: int) -> Rect2:
	return _buttons.get(role, Rect2())


func role_of(index: int) -> int:
	return _role_by_index.get(index, Role.NONE)


func owner(role: int) -> int:
	return _owner_by_role.get(role, -1)


func knows_contact(index: int) -> bool:
	return _role_by_index.has(index) or _awaiting_up.has(index)


func joystick() -> Dictionary:
	return {"visible": owner(Role.MOVE) >= 0, "origin": _origin, "offset": _knob, "radius": _radius}


func set_sensitivity(value: float) -> bool:
	if not is_finite(value) or value < 0.25 or value > 2.5:
		return false
	_sensitivity = value
	return true


func set_context_allowed(allowed: bool) -> void:
	_context_allowed = allowed
	if not allowed:
		_context_taps = 0
		var context_id := owner(Role.CONTEXT)
		if context_id >= 0:
			finish(context_id, Vector2.ZERO, true)
			_awaiting_up[context_id] = true


func context_allowed() -> bool:
	return _context_allowed


func press(index: int, position: Vector2) -> bool:
	if index < 0 or not ready() or not position.is_finite() or not _safe.has_point(position):
		return false
	if knows_contact(index):
		return false
	var role := Role.LOOK
	if button_rect(Role.JUMP).has_point(position):
		role = Role.JUMP
	elif button_rect(Role.CONTEXT).has_point(position):
		if not _context_allowed:
			return false
		role = Role.CONTEXT
	elif _move_area.has_point(position):
		role = Role.MOVE
	if owner(role) >= 0:
		return false
	_role_by_index[index] = role
	_owner_by_role[role] = index
	if role == Role.MOVE:
		_origin = position
		_knob = Vector2.ZERO
	return true


func drag(index: int, position: Vector2, screen_delta: Vector2) -> bool:
	var role := role_of(index)
	if role == Role.NONE or not position.is_finite() or not screen_delta.is_finite():
		return false
	match role:
		Role.MOVE:
			_knob = (position - _origin).limit_length(_radius)
			var strength := clampf((_knob.length() / _radius - DEADZONE) / (1.0 - DEADZONE), 0.0, 1.0)
			_move = _knob.normalized() * strength if strength > 0.0 else Vector2.ZERO
			_running = strength >= (RUN_OFF if _running else RUN_ON)
		Role.LOOK:
			_look_delta = (_look_delta + screen_delta.limit_length(240.0) * _sensitivity).limit_length(1024.0)
	return true


func finish(index: int, position: Vector2, canceled: bool = false) -> bool:
	if _awaiting_up.erase(index):
		return true
	var role := role_of(index)
	if role == Role.NONE:
		return false
	_role_by_index.erase(index)
	_owner_by_role.erase(role)
	match role:
		Role.MOVE:
			_reset_move()
		Role.LOOK:
			if canceled:
				_look_delta = Vector2.ZERO
		Role.JUMP:
			if not canceled and position.is_finite() and button_rect(role).has_point(position):
				_jump_taps = mini(_jump_taps + 1, 8)
		Role.CONTEXT:
			if not canceled and _context_allowed and position.is_finite() and button_rect(role).has_point(position):
				_context_taps = mini(_context_taps + 1, 8)
	return true


func _reset_move() -> void:
	_origin = Vector2.ZERO
	_knob = Vector2.ZERO
	_move = Vector2.ZERO
	_running = false


## Internal revocation can still receive a terminal event. Platform focus loss resets the
## stream instead: its old terminal events may be absent and a new press may reuse an ID.
func cancel_all(await_terminal: bool = false) -> void:
	if await_terminal:
		for index in _role_by_index:
			_awaiting_up[index] = true
	else:
		_awaiting_up.clear()
	_role_by_index.clear()
	_owner_by_role.clear()
	_reset_move()
	_look_delta = Vector2.ZERO
	_jump_taps = 0
	_context_taps = 0


## Movement persists while held. Relative aim and completed button taps drain exactly once.
func drain() -> Dictionary:
	var result := {"move": _move, "run": _running, "look_px": _look_delta, "jump": _jump_taps, "context": _context_taps}
	_look_delta = Vector2.ZERO
	_jump_taps = 0
	_context_taps = 0
	return result
