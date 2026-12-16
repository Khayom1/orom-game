extends RefCounted
## Suggested read-only presentation port, not an accepted J2 feed or routing interface.

const CATEGORIES := {"clinic": "Бунгоҳ", "school": "Мактаб", "shop": "Дӯкон", "park": "Боғ"}
const STATUS := {"open": "Кушода", "closed": "Баста", "unknown": "Номаълум"}
const MAX_PLACES := 24
const SCHEMA := 1

var _source := {"revision": -1, "places": []}
var _category := "all"
var _open_only := false
var _selected := ""

static func example(revision: int, empty := false) -> Dictionary:
	return {"schema": SCHEMA, "revision": revision, "places": [] if empty else [
		{"id": "white", "title": "Бунгоҳи Сафед", "kind": "clinic", "status": "open", "point": Vector2(0.22, 0.73)},
		{"id": "orchard", "title": "Мактаби Боғӣ", "kind": "school", "status": "closed", "point": Vector2(0.46, 0.26)},
		{"id": "amber", "title": "Дӯкони Зард", "kind": "shop", "status": "open", "point": Vector2(0.76, 0.48)},
		{"id": "quiet", "title": "Боғи Хомӯш", "kind": "park", "status": "unknown", "point": Vector2(0.76, 0.82)},
	]}

func ingest(incoming: Variant) -> String:
	if typeof(incoming) != TYPE_DICTIONARY or incoming.size() != 3:
		return "bad_source"
	if typeof(incoming.get("schema")) != TYPE_INT or incoming.schema != SCHEMA:
		return "bad_schema"
	if typeof(incoming.get("revision")) != TYPE_INT or incoming.revision < 0:
		return "bad_revision"
	if incoming.revision <= _source.revision:
		return "stale"
	if typeof(incoming.get("places")) != TYPE_ARRAY or incoming.places.size() > MAX_PLACES:
		return "bad_places"
	var ids := {}
	for row in incoming.places:
		if not _valid_row(row) or ids.has(row.id):
			return "bad_place"
		ids[row.id] = true
	_source = incoming.duplicate(true)
	_clamp_selection()
	return "ok"

static func _valid_row(row: Variant) -> bool:
	if typeof(row) != TYPE_DICTIONARY or row.size() != 5:
		return false
	var id: Variant = row.get("id")
	var title: Variant = row.get("title")
	var point: Variant = row.get("point")
	if typeof(id) != TYPE_STRING or id.length() > 24 or not id.is_valid_ascii_identifier():
		return false
	if typeof(title) != TYPE_STRING or title.is_empty() or title.length() > 36 or title != title.strip_edges():
		return false
	for codepoint in title.to_utf32_buffer().to_int32_array():
		if codepoint < 32 or codepoint == 127 or codepoint in [0x2028, 0x2029]:
			return false
	if typeof(row.get("kind")) != TYPE_STRING or not CATEGORIES.has(row.kind):
		return false
	if typeof(row.get("status")) != TYPE_STRING or not STATUS.has(row.status):
		return false
	return typeof(point) == TYPE_VECTOR2 and point.is_finite() and point.x >= 0.0 and point.x <= 1.0 and point.y >= 0.0 and point.y <= 1.0

func filter(kind: Variant, only_open: Variant) -> String:
	if typeof(kind) != TYPE_STRING or (kind != "all" and not CATEGORIES.has(kind)) or typeof(only_open) != TYPE_BOOL:
		return "bad_filter"
	_category = kind
	_open_only = only_open
	_clamp_selection()
	return "ok"

func select(id: Variant) -> String:
	if typeof(id) != TYPE_STRING:
		return "not_visible"
	for row in _visible():
		if row.id == id:
			_selected = id
			return "ok"
	return "not_visible"

func reset_view() -> void:
	_category = "all"
	_open_only = false
	_selected = ""

func snapshot() -> Dictionary:
	var shown := _visible()
	return {"category": _category, "open_only": _open_only, "selected": _selected,
		"revision": _source.revision, "source_count": _source.places.size(), "shown": shown,
	}.duplicate(true)

func _visible() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for row in _source.places:
		if (_category == "all" or row.kind == _category) and (not _open_only or row.status == "open"):
			found.append(row)
	return found

func _clamp_selection() -> void:
	if _selected.is_empty():
		return
	for row in _visible():
		if row.id == _selected:
			return
	_selected = ""

static func map_point(point: Vector2, rect: Rect2) -> Vector2:
	# Diagram proportions, not a world/geolocation transform.
	var inside := rect.grow(-20.0)
	return inside.position + inside.size * point if inside.has_area() else rect.get_center()
