extends RefCounted
## Immutable-by-interface local geometry receipt. No physics bodies or game state are read.

const SCENARIOS := ["open", "wall", "tight", "ceiling", "occupied"]
var _boxes: Array[AABB] = []
var _valid := true


func _init(boxes: Array = []) -> void:
	if boxes.size() > 24:
		_valid = false
		return
	for box in boxes:
		if not box is AABB or not box.position.is_finite() or not box.end.is_finite() or not box.size.is_finite() or box.size.x <= 0.0 or box.size.y <= 0.0 or box.size.z <= 0.0:
			_valid = false
			_boxes.clear()
			return
		_boxes.append(box)


static func scenario_boxes(name: String) -> Array:
	match name:
		"open": return []
		"wall": return [AABB(Vector3(-2.0, 0.03, 2.25), Vector3(4.0, 3.0, 0.28))]
		"tight": return [AABB(Vector3(-1.4, 0.03, 0.64), Vector3(2.8, 3.0, 0.30))]
		"ceiling": return [AABB(Vector3(-0.8, 0.82, -0.8), Vector3(1.6, 0.22, 1.6))]
		"occupied": return [AABB(Vector3(-0.6, 0.15, -0.6), Vector3(1.2, 0.25, 1.2))]
	return [AABB()]


func geometry() -> Array[AABB]:
	return _boxes.duplicate()


func trace(origin: Vector3, finish: Vector3, radius: float) -> Dictionary:
	if not _valid or not origin.is_finite() or not finish.is_finite() or not is_finite(radius) or radius < 0.0 or radius > 3.0:
		return {"ok": false}
	var delta := finish - origin
	var length := delta.length()
	if not is_finite(length) or length > 100.0:
		return {"ok": false}
	var hit := false
	var ratio := 1.0
	for box in _boxes:
		var grown := box.grow(radius)
		if _contains_closed(grown, origin):
			return {"ok": true, "occupied": true, "hit": true, "distance": 0.0}
		var entry := _entry(grown, origin, delta)
		if entry <= ratio:
			ratio = entry
			hit = true
	return {"ok": true, "occupied": false, "hit": hit, "distance": ratio * length}


static func _contains_closed(box: AABB, p: Vector3) -> bool:
	var hi := box.end
	var lo := box.position
	return p.x >= lo.x and p.x <= hi.x and p.y >= lo.y and p.y <= hi.y and p.z >= lo.z and p.z <= hi.z


## Slab intersection on the bounded segment, including tangent and endpoint impacts.
static func _entry(box: AABB, origin: Vector3, delta: Vector3) -> float:
	var entry := 0.0
	var leave := 1.0
	var hi := box.end
	var lo := box.position
	for i in range(3):
		if delta[i] == 0.0:
			if origin[i] < lo[i] or origin[i] > hi[i]:
				return INF
		else:
			var a: float = (lo[i] - origin[i]) / delta[i]
			var b: float = (hi[i] - origin[i]) / delta[i]
			entry = maxf(entry, minf(a, b))
			leave = minf(leave, maxf(a, b))
			if leave < entry:
				return INF
	return entry
