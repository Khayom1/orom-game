extends RefCounted
## Read-only consumer for orientation.json. One visit, no pins in future zones,
## no OS queries, geolocation, teleporting, or implied street access.
const SCHEMA := "OROM.region-orientation.v1"
var _data: Dictionary = {}
var _valid := false

func setup(payload: Dictionary) -> bool:
	_valid = false
	_data = {}
	if str(payload.get("schema")) != SCHEMA:
		return false
	var max_m := float(payload.get("road_length_m", 0.0))
	if not is_finite(max_m) or max_m <= 0.0:
		return false
	var sections: Variant = payload.get("road_sections")
	var pois: Variant = payload.get("points")
	var zones: Variant = payload.get("zones")
	if not sections is Array or not pois is Array or not zones is Array or sections.is_empty():
		return false
	var s := 0.0
	for leg in sections:
		if not leg is Dictionary or absf(float(leg.get("start_m", INF)) - s) > 0.025:
			return false
		var finish := float(leg.get("end_m", -INF))
		if not is_finite(finish) or finish <= s or str(leg.get("title_tg", "")).is_empty():
			return false
		s = finish
	if absf(s - max_m) > 0.025:
		return false
	var ids: Dictionary = {}
	for p in pois:
		if not p is Dictionary or str(p.get("id", "")).is_empty() or ids.has(p.id):
			return false
		if p.get("zone") not in ["panj", "yozgand"] or not _xz(p.get("anchor_xz", [])).is_finite():
			return false
		if p.get("routing_permission") != "orientation_only":
			return false
		ids[p.id] = true
	for zone in zones:
		if not zone is Dictionary or str(zone.get("id", "")).is_empty():
			return false
		if str(zone.get("state")).begins_with("future") and zone.get("anchor_xz") != null:
			return false
	_data = payload.duplicate(true)
	_valid = true
	return true

func road_title_at(station_m: float, arrived: bool = false) -> String:
	if not _valid or not is_finite(station_m):
		return ""
	if arrived:
		return "Шаҳраки Панҷ"
	var station := clampf(station_m, 0.0, float(_data.road_length_m))
	for leg in _data.road_sections:
		if station < float(leg.end_m) and leg.retain_road_ahead:
			return str(leg.title_tg)
	# Final tiny edge is the OSM snap at the arrival, not advance guidance.
	return "Шаҳраки Панҷ"

func points_for(zone_id: String) -> Array:
	var found: Array = []
	if not _valid:
		return found
	for p in _data.points:
		if p.zone == zone_id:
			found.append(p.duplicate(true))
	return found

func gate_for(id: String) -> Vector2:
	if _valid:
		for p in _data.points:
			if p.id == id and p.availability == "visible_in_slice":
				return _xz(p.anchor_xz)
	return Vector2.INF

func _xz(array: Variant) -> Vector2:
	if array is Array and array.size() == 2:
		for n in array:
			if not (n is int or n is float) or not is_finite(float(n)):
				return Vector2.INF
		return Vector2(float(array[0]), float(array[1]))
	return Vector2.INF
