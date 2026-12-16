extends RefCounted
## Independent placement and hit geometry. This owns no contact lifecycle.

const MIN_SAFE := Vector2(248.0, 226.0)
const MIN_TARGET := 48.0
const TARGETS := ["move", "aim", "jump", "use"]


static func _rect_ok(rect: Rect2) -> bool:
	return rect.position.is_finite() and rect.end.is_finite() and rect.size.is_finite() and rect.size.x > 0.0 and rect.size.y > 0.0


## Window, fitted content and platform safety are already in the same screen axes.
## Letterbox strips do not map into the logical viewport or become interactive.
static func project(window_screen: Rect2, content_screen: Rect2, os_safe_screen: Rect2, logical: Rect2) -> Rect2:
	if not _rect_ok(window_screen) or not _rect_ok(content_screen) or not _rect_ok(os_safe_screen) or not _rect_ok(logical):
		return Rect2()
	if not window_screen.encloses(content_screen):
		return Rect2()
	var clipped := content_screen.intersection(os_safe_screen)
	if not clipped.has_area():
		return Rect2()
	var origin_frac := (clipped.position - content_screen.position) / content_screen.size
	var size_frac := clipped.size / content_screen.size
	var projected := Rect2(logical.position + origin_frac * logical.size, size_frac * logical.size)
	return projected.intersection(logical) if _rect_ok(projected) else Rect2()


static func mirror(box: Rect2, safe: Rect2) -> Rect2:
	return Rect2(Vector2(safe.position.x + (safe.end.x - box.end.x), box.position.y), box.size)


static func zones(safe: Rect2, mirrored: bool) -> Dictionary:
	if not _rect_ok(safe) or safe.size.x < MIN_SAFE.x or safe.size.y < MIN_SAFE.y:
		return {}
	var gap := 12.0
	var side := clampf(minf(safe.size.x, safe.size.y) * 0.22, MIN_TARGET, 88.0)
	# Whole-unit pad height ensures stacked controls and the top-band aim pad stay distinct.
	side = floorf(side)
	var bottom := safe.end.y - gap - side
	var action_x := safe.end.x - gap - side
	var aim_width := floorf(safe.size.x * 0.44)
	var aim_height := floorf(clampf(safe.size.y * 0.23, MIN_TARGET, 98.0))
	var result := {
		"move": Rect2(safe.position.x + gap, bottom, side, side),
		"aim": Rect2(safe.end.x - gap - aim_width, safe.position.y + gap, aim_width, aim_height),
		"jump": Rect2(action_x, bottom, side, side),
		"use": Rect2(action_x, bottom - side - gap, side, side),
	}
	if mirrored:
		for key in TARGETS:
			result[key] = mirror(result[key], safe)
	for i in range(TARGETS.size()):
		var box: Rect2 = result[TARGETS[i]]
		if not safe.encloses(box):
			return {}
		for j in range(i):
			if box.intersects(result[TARGETS[j]]):
				return {}
	return result


static func hit(boxes: Dictionary, point: Vector2) -> String:
	if not point.is_finite():
		return ""
	for key in TARGETS:
		var rect: Variant = boxes.get(key)
		if rect is Rect2 and rect.has_point(point):
			return key
	return ""
