extends SceneTree
## Verify one bounded session cache against original per-instance transforms
## and colors for the entire authored roadside recipe, on the real district.
const World = preload("res://game/yozgand/yozgand_real.tscn")
var checked := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		printerr("CORRIDOR_BUFFER_FAIL ", reason)

func _reference(route: Node3D, layer: Node3D, cell: Vector2i, kind: int, rows: Array) -> Dictionary:
	var center: Vector2 = layer._center(cell)
	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var low := INF
	var high := -INF
	for i in rows.size():
		var row: Array = rows[i]
		var p := Vector2(row[1], row[2])
		var y: float = route.base_height(p) - .035
		low = minf(low,y)
		high = maxf(high,y)
		var size := float(row[3]) * .01
		var q := float(row[5]) / 16.0
		var xz := p - center
		var basis := Basis(Vector3.UP, float(row[4]) * .01).scaled_local(Vector3(size, size * (.84 + q * .34), size))
		transforms.append(Transform3D(basis, Vector3(xz.x,y,xz.y)))
		var a := Color(.88,.89,.81) if kind < 2 else Color(.62,.65,.59)
		var b := Color(.97,1.,.99) if kind < 2 else Color(1.,.98,.9)
		colors.append(a.lerp(b, q))
	var half: float = layer.CELL * .5 + 6.
	return {"transforms":transforms,"colors":colors,"bounds":AABB(Vector3(-half,low-1.,-half),Vector3(half*2.,high-low+15.,half*2.))}

func _run() -> void:
	var world:=World.instantiate() as Node3D
	root.add_child(world)
	var route: Node3D = world.corridor
	var layer: Node3D = world.route_context.landscape
	var count := 0
	var batches: Array[Array] = []
	for cell: Vector2i in layer.spots:
		for kind in 5:
			var rows: Array = layer.spots[cell][kind]
			if rows.is_empty(): continue
			batches.append([cell,kind,rows])
			count += rows.size()
			var payload: Dictionary = layer._instance_payload(cell,kind,rows)
			var prior = _reference(route,layer,cell,kind,rows)
			_check(payload.transforms.size() == rows.size() and payload.transforms == prior.transforms and payload.colors == prior.colors and payload.bounds == prior.bounds,"authored buffer/color/bounds %s/%s" % [cell,kind])
	_check(count > 1500 and layer._instance_height_queries == count, "every authored instance samples height once")
	var hits: int = layer._instance_cache_hits
	var original: Array[int] = []
	var cached: Array[int] = []
	for batch in 7:
		for order in 2:
			var warm := (batch+order)%2 == 1
			var start := Time.get_ticks_usec()
			for row in batches:
				if warm: layer._instance_payload(row[0],row[1],row[2])
				else: _reference(route,layer,row[0],row[1],row[2])
			(cached if warm else original).append(Time.get_ticks_usec()-start)
	original.sort()
	cached.sort()
	_check(layer._instance_cache_hits - hits == batches.size()*7 and layer._instance_height_queries == count,"warm replay avoids all repeat height queries")
	_check(layer._instance_payloads.size() == batches.size() and count*16*4 < 120000,"bounded authored CPU cache, no extra scene instances")
	print("CORRIDOR_BUFFER_PROOF ", checked - failed, "/", checked, " instances=", count, " batches=",batches.size()," transform_color_payload_bytes_excludes_array_overhead=",count*64," old_median_us=",original[3]," warm_lookup_median_us=",cached[3]," renderer=",RenderingServer.get_current_rendering_method())
	quit(1 if failed else 0)
