extends Control
## Synthetic geometry witness, not a Player controller or mobile inset provider.

signal hit_named(target: String)
signal raw_aim(delta: Vector2)
const Layout := preload("res://safe_layout.gd")
const TITLES := {"move": "Ҳаракат", "aim": "Нигоҳ", "jump": "Ҷаҳиш", "use": "Амал"}
const FRAMES := [
	[Rect2(10, 20, 980, 600), Rect2(10, 20, 980, 600), Rect2(10, 20, 980, 600)],
	[Rect2(-40, 32, 600, 1000), Rect2(-16, 60, 552, 944), Rect2(26, 74, 496, 880)],
	[Rect2(112, -22, 1168, 540), Rect2(146, 0, 1100, 500), Rect2(205, 15, 1010, 453)],
	[Rect2(0, 0, 800, 500), Rect2(40, 24, 720, 452), Rect2(150, 80, 120, 190)],
]
var _mirrored := false
var _profile := 0
var _safe := Rect2()
var _zones: Dictionary = {}
var _last_hit := ""


func _ready() -> void:
	resized.connect(_reflow)
	_reflow()


func set_mirrored(value: bool) -> void:
	_mirrored = value
	_reflow()


func set_profile(index: int) -> bool:
	if index < 0 or index >= FRAMES.size():
		return false
	_profile = index
	_reflow()
	return true


func snapshot() -> Dictionary:
	return {"safe": _safe, "zones": _zones.duplicate(), "mirrored": _mirrored, "hit": _last_hit}


func _reflow() -> void:
	var frames: Array = FRAMES[_profile]
	_safe = Layout.project(frames[0], frames[1], frames[2], Rect2(Vector2.ZERO, size))
	_zones = Layout.zones(_safe, _mirrored)
	_last_hit = ""
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_press(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_press(event.position)
	elif event is InputEventScreenDrag:
		_sample(event.position, event.screen_relative)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_sample(event.position, event.screen_relative)


func _press(at: Vector2) -> void:
	_last_hit = Layout.hit(_zones, at)
	hit_named.emit(_last_hit)
	queue_redraw()
	if not _last_hit.is_empty():
		accept_event()


func _sample(at: Vector2, raw_screen_delta: Vector2) -> void:
	if Layout.hit(_zones, at) == "aim":
		raw_aim.emit(raw_screen_delta)
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101d2d"))
	var font := ThemeDB.fallback_font
	if _safe.has_area():
		draw_rect(_safe, Color("#263750"))
		draw_rect(_safe, Color("#b5cfea"), false, 2.0)
	if _zones.is_empty():
		draw_string(font, Vector2(12, 27), "Ҷойи бехатар барои тугмаҳо намерасад.", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f7ece1"))
		return
	for key in Layout.TARGETS:
		var rect: Rect2 = _zones[key]
		var tone := Color("#f6c878") if key == _last_hit else Color("#b7efdd")
		draw_rect(rect, Color("#244d55"))
		draw_rect(rect, tone, false, 2.0)
		var label: String = TITLES[key]
		var text_size := 12 if rect.size.x < 54.0 else 15
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
		draw_string(font, rect.get_center() + Vector2(-width * 0.5, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, tone)
