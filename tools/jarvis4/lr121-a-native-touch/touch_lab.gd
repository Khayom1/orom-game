extends "res://native_touch_input.gd"
## Local visual witness for movement intent. This is not character physics or a gameplay camera.

const NIGHT := Color("#142832")
const TILE := Color("#203d46")
const INK := Color("#e8f7ea")
const MINT := Color("#a5efc9")
const GOLD := Color("#ffdb9e")
const STOP := Color("#78958a")
var _marker := Vector2.ZERO
var _heading := -PI * 0.5
var _jump_age := 0.0
var _jump_count := 0
var _context_count := 0
var _pace := "Ором"


func _process(delta: float) -> void:
	var intent: Dictionary = router.drain()
	var stick: Vector2 = intent["move"]
	var look: Vector2 = intent["look_px"]
	var pace := "Давидан" if intent["run"] else ("Қадамзанӣ" if not stick.is_zero_approx() else "Ором")
	var safe: Rect2 = router.safe_rect()
	if not safe.has_area():
		return
	if not safe.has_point(_marker):
		_marker = safe.get_center()
		queue_redraw()
	if not stick.is_zero_approx():
		_marker += stick * (190.0 if intent["run"] else 108.0) * delta
		if not safe.has_point(_marker):
			var interior := safe.grow(-12.0)
			_marker = _marker.clamp(interior.position, interior.end)
	if not look.is_zero_approx():
		_heading = wrapf(_heading + look.x * 0.007, -PI, PI)
	if intent["jump"] > 0:
		_jump_count += intent["jump"]
		_jump_age = 0.38
	if intent["context"] > 0:
		_context_count += intent["context"]
	if _jump_age > 0.0 or not stick.is_zero_approx() or not look.is_zero_approx() or intent["context"] > 0 or pace != _pace:
		_jump_age = maxf(0.0, _jump_age - delta)
		_pace = pace
		queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.is_echo():
		return
	if event is InputEventKey and event.keycode == KEY_C:
		router.set_context_allowed(not router.context_allowed())
		queue_redraw()
	elif event is InputEventKey and event.keycode == KEY_ESCAPE:
		router.cancel_all(true)
		queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect()
	draw_rect(vp, NIGHT)
	var safe: Rect2 = router.safe_rect()
	var font := ThemeDB.fallback_font
	if not router.ready():
		draw_string(font, Vector2(14.0, 27.0), "Ҷойи бехатар барои идора кофӣ нест.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
		return
	draw_rect(safe.grow(-3.0), Color("#567b71"), false, 1.0)
	var center := safe.get_center()
	draw_arc(center, minf(safe.size.x, safe.size.y) * 0.27, 0.0, TAU, 56, TILE, 2.0, true)
	if safe.has_point(_marker):
		var lift := sin(_jump_age / 0.38 * PI) * 26.0
		var marker := _marker - Vector2(0.0, lift)
		draw_circle(_marker, 15.0, TILE, true, -1.0, true)
		draw_circle(marker, 11.0, MINT, true, -1.0, true)
		draw_line(marker, marker + Vector2.from_angle(_heading) * 28.0, GOLD, 3.0, true)

	var stick: Dictionary = router.joystick()
	if stick["visible"]:
		var origin: Vector2 = stick["origin"]
		draw_circle(origin, stick["radius"], MINT, false, 2.0, true)
		draw_circle(origin + Vector2(stick["offset"]), 12.0, MINT, true, -1.0, true)
	_draw_button(Router.Role.JUMP, "Ҷаҳиш", true)
	_draw_button(Router.Role.CONTEXT, "Амал", router.context_allowed())
	var top := safe.position + Vector2(12.0, 21.0)
	draw_string(font, top, "OROM / Озмоиши ламс", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MINT)
	draw_string(font, top + Vector2(0.0, 22.0), "%s · Ҷаҳиш: %d · Амал: %d" % [_pace, _jump_count, _context_count], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	draw_string(font, top + Vector2(0.0, 41.0), "Поёни чап: ҳаракат · Болои экран: нигоҳ", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)


func _draw_button(role: int, caption: String, allowed: bool) -> void:
	var box: Rect2 = router.button_rect(role)
	var tone := GOLD if router.owner(role) >= 0 else (MINT if allowed else STOP)
	draw_rect(box, TILE)
	draw_rect(box, tone, false, 2.0)
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(font, box.get_center() + Vector2(-width * 0.5, 5.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tone)
