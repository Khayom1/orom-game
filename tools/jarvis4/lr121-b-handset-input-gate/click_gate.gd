extends RefCounted
## Accepts already-projected points for ONE declared target. No raw event routing.

class Permit extends RefCounted:
	pass

var _permit: Permit
var _contact := -1
var _target := Rect2()
var _available := false

func configure(available: bool, viewport_rect: Rect2, target_rect: Rect2) -> void:
	var next := Rect2()
	if _valid_rect(viewport_rect) and _valid_rect(target_rect):
		next = viewport_rect.intersection(target_rect)
	var enabled := available and _valid_rect(next)
	if not enabled or _available != enabled or _target != next:
		invalidate()
	_available = enabled
	_target = next

## Required for focus loss or a new app/overlay/target even if its rectangle is unchanged.
func invalidate() -> void:
	_permit = null
	_contact = -1

func begin(contact: int, point: Vector2, canceled := false) -> Permit:
	if canceled or contact < 0 or _permit != null or not _allows(point):
		return null
	_permit = Permit.new()
	_contact = contact
	return _permit

func move(permit: Permit, contact: int, point: Vector2, canceled := false) -> bool:
	if not _matches(permit, contact):
		return false
	if canceled or not _allows(point):
		invalidate()
		return false
	return true

func finish(permit: Permit, contact: int, point: Vector2, canceled := false) -> bool:
	if not _matches(permit, contact):
		return false
	# Retire before acknowledging success, so a duplicate or a reentrant terminal is inert.
	invalidate()
	return not canceled and _allows(point)

func _allows(point: Vector2) -> bool:
	return _available and point.is_finite() and _target.has_point(point)

func _matches(permit: Permit, contact: int) -> bool:
	return permit != null and _permit == permit and _contact == contact

static func _valid_rect(rect: Rect2) -> bool:
	return rect.position.is_finite() and rect.size.is_finite() and rect.end.is_finite() and rect.has_area()
