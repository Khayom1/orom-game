extends SceneTree
## Headless CPU observer. No custom height, frame cap or simulated FPS.
## Run the same observer on both revisions to compare content and timings.
const Rural = preload("res://game/rural_layout.gd")
const Stream = preload("res://game/world_stream.gd")
const JOBS := [
	["valley", Vector2i(8, 12), 0],
	["workshop", Vector2i(16, 24), 0],
	["shore seam", Vector2i(12, 3), 0],
	["bridge", Vector2i(9, 15), 1],
	["pasture", Vector2i(18, 22), 2],
	["backdrop", Vector2i(-1, -1), 3],
]
const PATHS := ["game/rural_layout.gd", "game/shore.gd", "game/village_layout.gd",
	"game/world_stream.gd", "qa/rural_sampling_profile.gd"]

func _initialize() -> void:
	run.call_deferred()

func hashes() -> Dictionary:
	var result := {}
	for path in PATHS:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result

func worker_pass() -> Array:
	var rows := []
	for definition in JOBS:
		var cell: Vector2i = definition[1]
		var lod: int = definition[2]
		var rect := Rect2(Rural.BOUNDS.position + Vector2(cell) * Stream.CELL_SIZE,
			Vector2.ONE * Stream.CELL_SIZE) if lod != 3 else Rural.BOUNDS
		var result := Stream.MeshBuilder.build({"cell":cell, "serial":1, "rect":rect,
			"lod":lod, "physics":lod == 0, "backdrop":lod == 3, "height":Rural.height})
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(var_to_bytes([result.arrays, result.faces, result.heightmap,
			result.origin, result.physics, result.coverage_skirt_quads]))
		rows.append({"region":definition[0], "vertices":result.vertices,
			"triangles":result.triangles, "worker_main":result.worker_main,
			"mesh_collision_sha256":digest.finish().hex_encode(), "worker_ms":result.worker_ms})
	return rows

func run() -> void:
	var sources := hashes()
	var samples := []
	var packed := []
	var valid := true
	var points := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	# Deterministic near-village physics and decoration query positions.
	for i in 4096:
		var center: Vector2 = Rural.VILLAGES[i % 2].center
		points.append(center + Vector2(rng.randf_range(-150,150), rng.randf_range(-150,150)))
	for block in 4:
		var worker := Thread.new()
		if worker.start(worker_pass) != OK:
			push_error("Cannot start terrain CPU test")
			quit(2)
			return
		var rows: Array = worker.wait_to_finish()
		for row in rows:
			valid = valid and not row.worker_main and row.vertices > 0 and row.triangles > 0
			if block > 0:
				valid = valid and row.mesh_collision_sha256 == packed[0][rows.find(row)].mesh_collision_sha256
		packed.append(rows)
		var timings := {}
		var checksum := 0.0
		var started := Time.get_ticks_usec()
		for point in points:
			checksum += Rural.road_sample(point.x,point.y).x
		timings.road_usec = Time.get_ticks_usec() - started
		started = Time.get_ticks_usec()
		for point in points:
			checksum += Rural.stream_sample(point.x,point.y).x
		timings.stream_usec = Time.get_ticks_usec() - started
		started = Time.get_ticks_usec()
		for point in points:
			checksum += Rural.height(point.x,point.y)
		timings.height_usec = Time.get_ticks_usec() - started
		timings.checksum = checksum
		samples.append(timings)
		valid = valid and is_finite(checksum) and checksum == samples[0].checksum
	valid = valid and sources == hashes()
	var report := {"passed":valid, "sources":sources, "engine":Engine.get_version_info().string,
		"samples":samples, "point_count":points.size(), "mesh_batches":packed,
		"scope":"Native CPU samples and real production terrain mesh builders; no rendering, gameplay FPS or Android result."}
	DirAccess.make_dir_recursive_absolute("res://build")
	var output := FileAccess.open("res://build/rural-sampling-profile.json", FileAccess.WRITE)
	if output == null:
		push_error("Cannot save rural sampling report")
		quit(2)
		return
	output.store_string(JSON.stringify(report, "\t", true, true))
	output.close()
	print("OROM_RURAL_SAMPLING_PROFILE_OK" if valid else "OROM_RURAL_SAMPLING_PROFILE_FAILED")
	quit(0 if valid else 1)
