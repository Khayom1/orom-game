extends SceneTree
## Independent exhaustive reference for the pre-index road/stream contract.
## Exact equality, including the winning segment's height and road width.
const Rural = preload("res://game/rural_layout.gd")

func _initialize() -> void:
	run.call_deferred()

func project(p: Vector2, a: Vector3, b: Vector3) -> Vector2:
	var start := Vector2(a.x, a.z)
	var span := Vector2(b.x - a.x, b.z - a.z)
	var t := clampf((p - start).dot(span) / maxf(span.length_squared(), 0.001), 0.0, 1.0)
	return Vector2(p.distance_to(start + span * t), t)

func reference_road(p: Vector2) -> Vector3:
	var sample := Vector3(100000.0, 0.0, Rural.ROAD_HALF_WIDTH)
	for route in Rural.BASE_ROADS:
		var points: Array = route.points
		for i in range(points.size() - 1):
			var hit := project(p, points[i], points[i + 1])
			if hit.x < sample.x:
				sample = Vector3(hit.x, lerpf(points[i].y, points[i + 1].y, hit.y), route.width)
	for village in Rural.VILLAGES:
		var c: Vector2 = village.center
		var loop := absf(Vector2(p.x - c.x, maxf(absf(p.y - c.y) - 26.0, 0.0)).length() - 12.0)
		if loop < sample.x:
			sample = Vector3(loop, float(village.level), 3.0)
	if p.y>Rural.RIDGE_ENTRY_Z and Rural.RIDGE_BOUNDS.has_point(p):
		var reach:=minf(sample.x,8.0)
		for route in Rural.RIDGE_ROADS:
			var points: Array=route.points
			for i in range(points.size()-1):
				var hit:=project(p,points[i],points[i+1])
				if hit.x<reach:
					reach=hit.x
					sample=Vector3(hit.x,lerpf(points[i].y,points[i+1].y,hit.y),route.width)
	if Rural.HIGHLAND_PATH_BOUNDS.has_point(p) and sample.x>=sample.z:
		var reach:=minf(sample.x,4.5)
		for route in Rural.HIGHLAND_ROADS:
			for i in range(route.points.size()-1):
				var hit:=project(p,route.points[i],route.points[i+1])
				if hit.x<reach:
					reach=hit.x
					sample=Vector3(hit.x,lerpf(route.points[i].y,route.points[i+1].y,hit.y),route.width)
	return sample

func reference_stream(p: Vector2) -> Vector2:
	var sample := Vector2(100000.0, 0.0)
	for i in range(Rural.STREAM.size() - 1):
		var a: Vector3 = Rural.STREAM[i]
		var b: Vector3 = Rural.STREAM[i + 1]
		var hit := project(p, a, b)
		if hit.x < sample.x:
			sample = Vector2(hit.x, lerpf(a.y, b.y, hit.y))
	return sample

func verify(points: PackedVector2Array) -> bool:
	for p in points:
		var road := reference_road(p)
		var channel := reference_stream(p)
		var expected := channel.y if channel.x <= Rural.STREAM_HALF_WIDTH else -INF
		if p.x >= -280 and p.x <= 280 and p.y >= -280 and p.y <= 5:
			expected = 0.0
		if road != Rural.road_sample(p.x, p.y) or channel != Rural.stream_sample(p.x, p.y) \
				or expected != Rural.water_height(p.x, p.y):
			printerr("Exhaustive mismatch at ", p, ", expected ", road, " / ", channel, " / ", expected)
			return false
	return true

func check_index(cells: Array, segment_count: int) -> bool:
	if not cells.is_read_only() or cells.size() != Rural._COLS * Rural._ROWS + 1:
		return false
	if cells.back().size() != segment_count:
		return false
	var visits := 0
	for cell in cells:
		if not cell.is_read_only() or cell.is_empty():
			return false
		for segment in cell:
			if not segment.is_read_only():
				return false
		visits += cell.size()
	visits -= segment_count
	print("Retained ", visits, " of ", (cells.size() - 1) * segment_count, " segment references")
	return visits < (cells.size() - 1) * segment_count

func run() -> void:
	var road_count := 0
	var points := PackedVector2Array()
	for route in Rural.BASE_ROADS:
		road_count += route.points.size() - 1
		for point in route.points:
			points.append(Vector2(point.x, point.z))
	for village in Rural.VILLAGES:
		for x in [-12, -6, 0, 6, 12]: # includes equal-distance through-road / loop
			for z in [-38, -26, 0, 26, 38]:
				points.append(village.center + Vector2(x, z))
	for bridge in Rural.BRIDGES:
		points.append(Vector2(bridge.center.x, bridge.center.z))
	for i in range(Rural.STREAM.size() - 1):
		var a := Vector2(Rural.STREAM[i].x, Rural.STREAM[i].z)
		var b := Vector2(Rural.STREAM[i + 1].x, Rural.STREAM[i + 1].z)
		points.append(a)
		points.append(b)
		for side in [-1.0, 1.0]:
			for offset in [-0.001, 0.0, 0.001]:
				var normal := (b - a).orthogonal().normalized()
				points.append((a + b) * 0.5 + normal * (Rural.STREAM_HALF_WIDTH + offset) * side)
	# Probe both sides of every corner, including first/last cells and outside.
	for row in range(Rural._ROWS + 1):
		for col in range(Rural._COLS + 1):
			var p := Rural.BOUNDS.position + Vector2(col, row) * Rural._CELL
			for dx in [-0.00006103515625, 0.0, 0.00006103515625]:
				for dz in [-0.0001220703125, 0.0, 0.0001220703125]:
					points.append(p + Vector2(dx, dz))
	points.append_array(PackedVector2Array([Vector2(1e18, -1e18), Vector2(90000, 1000),
		Vector2(-4000, 6000), Vector2(-9000, -20000), Vector2(240, 5)]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3319
	for i in 10000:
		points.append(Vector2(rng.randf_range(-850, 850), rng.randf_range(-80, 2100)))
	for route in Rural.HIGHLAND_ROADS:
		for point in route.points:
			for offset in [-4.501,-1.65,0.0,1.65,4.501]:
				points.append(Vector2(point.x+offset,point.z))
	var ridge_count:=0
	for route in Rural.RIDGE_ROADS:
		ridge_count+=route.points.size()-1
		for point in route.points:
			points.append(Vector2(point.x,point.z))
	var valid := check_index(Rural._road_cells, road_count)
	valid=check_index(Rural._ridge_cells,ridge_count) and valid
	valid = check_index(Rural._stream_cells, Rural.STREAM.size() - 1) and valid
	var worker := Thread.new()
	if worker.start(verify.bind(points)) != OK:
		push_error("Cannot start parallel layout test")
		quit(2)
		return
	var main_ok := verify(points)
	var worker_ok: bool = worker.wait_to_finish()
	valid = valid and main_ok and worker_ok
	print("Compared ", points.size(), " exact road/stream/water probes on main and worker")
	print("OROM_RURAL_SAMPLING_OK" if valid else "OROM_RURAL_SAMPLING_FAILED")
	quit(0 if valid else 1)
