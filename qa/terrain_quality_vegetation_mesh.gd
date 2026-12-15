extends SceneTree
## Additive actual Mobile buffer/geometry observation; not art or FPS acceptance.
## Original orchard_lod_test and every other original QA file stay unchanged.
const Candidate = preload("res://game/terrain_quality_vegetation_meshes.gd")
const Previous = preload("res://game/nature.gd")
const PREVIOUS_SHA = "88f45ca7402181f6a7d3f253bc257e73e32915edb7ed9a5f2f695038d5ea457c"
const SOURCES = ["game/terrain_quality_vegetation_meshes.gd", "shaders/terrain_quality_vegetation_leaves.gdshader", "game/rural_world.gd", "game/nature.gd", "game/orchard_lod.gd", "qa/orchard_lod_test.gd", "qa/terrain_quality_vegetation_mesh.gd"]
var checks: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))

func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path: String in SOURCES:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result

func inspect(label: String, mesh: ArrayMesh, validate_geometry: bool) -> Dictionary:
	check(mesh != null and mesh.get_surface_count() == 1, label + " has one native surface")
	if mesh == null or mesh.get_surface_count() != 1:
		return {"triangles": -1, "native_bytes": -1, "format": -1, "vertices": -1}
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var indexed := not indices.is_empty() and indices.size() % 3 == 0
	check(indexed and mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES, label + " retains indexed triangles")
	var complete := normals.size() == vertices.size() and colors.size() == vertices.size() and uvs.size() == vertices.size()
	check(complete, label + " has complete original vertex attributes")
	var native := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var native_bytes := 0
	var buffers: Dictionary = {}
	for key in ["vertex_data", "attribute_data", "skin_data", "index_data", "blend_shape_data"]:
		var data: PackedByteArray = native.get(key, PackedByteArray())
		buffers[key] = data.size()
		native_bytes += data.size()
	check(int(buffers.vertex_data) > 0 and int(buffers.attribute_data) > 0 and int(buffers.index_data) > 0, label + " reads actual nonempty Mobile buffers", buffers)
	check(native.get("lods", []).is_empty() and not native.has("bone_aabbs") and int(buffers.skin_data) == 0 and int(buffers.blend_shape_data) == 0, label + " adds no hidden LOD skin or blend buffers")
	var minimum_area := INF
	if validate_geometry and indexed and complete:
		var finite := true
		var normalized := true
		var valid_indices := true
		var bounds := mesh.get_aabb().grow(.00001)
		for i in vertices.size():
			finite = finite and vertices[i].is_finite() and normals[i].is_finite() and uvs[i].is_finite() and bounds.has_point(vertices[i])
			normalized = normalized and absf(normals[i].length() - 1) < .002
			for value in [colors[i].r, colors[i].g, colors[i].b, colors[i].a]:
				finite = finite and is_finite(value) and value >= 0 and value <= 1
		for index in indices:
			valid_indices = valid_indices and index >= 0 and index < vertices.size()
		check(finite and normalized and valid_indices, label + " has finite bounded geometry and unit normals")
		var winding := true
		if valid_indices:
			for i in range(0, indices.size(), 3):
				var a := indices[i]
				var b := indices[i + 1]
				var c := indices[i + 2]
				var cross := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
				minimum_area = minf(minimum_area, cross.length() * .5)
				winding = winding and cross.dot(normals[a] + normals[b] + normals[c]) > 0
		check(valid_indices and winding and minimum_area > 1e-11, label + " has nondegenerate outward clockwise faces", minimum_area)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(arrays))
	return {"triangles": indices.size() / 3, "vertices": vertices.size(), "format": mesh.surface_get_format(0), "native_bytes": native_bytes, "buffers": buffers, "arrays_sha256": digest.finish().hex_encode(), "aabb": str(mesh.get_aabb()), "minimum_area": minimum_area if is_finite(minimum_area) else null}

func roots(mesh: ArrayMesh) -> Dictionary:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var result: Dictionary = {}
	for i in vertices.size():
		if colors[i].r == 0 and absf(uvs[i].x - .5) < .000001 and absf(uvs[i].y - .09) < .000001:
			result[vertices[i]] = true
	return result

func run() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
	if output.is_empty() or not output.is_absolute_path() or FileAccess.file_exists(output):
		push_error("Fresh absolute --output report path is required")
		quit(2)
		return
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "mobile":
		push_error("Actual Mobile/Vulkan buffers are required; dummy headless is not evidence")
		quit(2)
		return
	var before := hashes()
	check(before["game/nature.gd"] == PREVIOUS_SHA, "Reference is the unchanged original published Nature source", before["game/nature.gd"])
	if before["game/nature.gd"] != PREVIOUS_SHA:
		quit(2)
		return
	var previous := Previous.new()
	previous.tree_leaf_width = 2.3
	previous.tree_leaf_length = 1.55
	var reference: Array = []
	var started := Time.get_ticks_usec()
	for detail in [2, 1, 0]:
		previous.tree_detail = detail
		reference.append(previous._tree_mesh(41508))
	var original_build_us := Time.get_ticks_usec() - started
	var old_grass: ArrayMesh = previous._grass_mesh()
	previous.free()
	started = Time.get_ticks_usec()
	var candidate := Candidate.tree_lods(41508)
	var candidate_build_us := Time.get_ticks_usec() - started
	var observations: Array[Dictionary] = []
	var candidate_bytes := 0
	var reference_bytes := 0
	check(candidate.size() == 3 and candidate.all(func(pair): return pair.size() == 2), "Three LODs retain exactly six wood/leaf mesh resources")
	for lod in 3:
		var current: Array[Dictionary] = []
		var control: Array[Dictionary] = []
		for layer in 2:
			current.append(inspect("candidate LOD%d layer%d" % [lod, layer], candidate[lod][layer], true))
			control.append(inspect("reference LOD%d layer%d" % [lod, layer], reference[lod][layer], false))
			check(current[-1].format == control[-1].format, "LOD%d layer%d keeps the original native format" % [lod, layer])
		var now_bytes: int = current[0].native_bytes + current[1].native_bytes
		var old_bytes: int = control[0].native_bytes + control[1].native_bytes
		var now_triangles: int = current[0].triangles + current[1].triangles
		var old_triangles: int = control[0].triangles + control[1].triangles
		check(now_bytes > 0 and now_bytes <= old_bytes, "LOD%d stays within original actual native buffer bytes" % lod, {"before": old_bytes, "after": now_bytes})
		check(now_triangles > 0 and now_triangles <= old_triangles, "LOD%d stays within original submitted triangle budget" % lod, {"before": old_triangles, "after": now_triangles})
		candidate_bytes += now_bytes
		reference_bytes += old_bytes
		observations.append({"lod": lod, "candidate": current, "reference": control})
	var root_sets: Array[Dictionary] = [roots(candidate[0][1]), roots(candidate[1][1]), roots(candidate[2][1])]
	check(root_sets[0].size() == 2688 and root_sets[1].size() == 1568 and root_sets[2].size() == 672, "Every visible leaf has a zero-flex attachment at every LOD", root_sets.map(func(value): return value.size()))
	check(root_sets[1].keys().all(func(at): return root_sets[0].has(at)) and root_sets[2].keys().all(func(at): return root_sets[1].has(at)), "Every retained coarse leaf root matches an exact finer LOD root")
	var replay := Candidate.tree_lods(41508)
	var identical := true
	for lod in 3:
		for layer in 2:
			identical = identical and var_to_bytes(candidate[lod][layer].surface_get_arrays(0)) == var_to_bytes(replay[lod][layer].surface_get_arrays(0))
	check(identical, "Regenerating the seed preserves all six native geometry arrays")
	var grass := Candidate.ground_clump()
	var grass_now := inspect("candidate ground clump", grass, true)
	var grass_old := inspect("reference ground clump", old_grass, false)
	check(grass_now.triangles == grass_old.triangles and grass_now.native_bytes <= grass_old.native_bytes and grass_now.format == grass_old.format, "Ground vegetation retains its original triangle format and byte budget", {"before": grass_old, "after": grass_now})
	var grass_arrays := grass.surface_get_arrays(0)
	var grass_vertices: PackedVector3Array = grass_arrays[Mesh.ARRAY_VERTEX]
	var grass_colors: PackedColorArray = grass_arrays[Mesh.ARRAY_COLOR]
	var grass_uv: PackedVector2Array = grass_arrays[Mesh.ARRAY_TEX_UV]
	var pinned := true
	var ground_roots := 0
	for i in grass_vertices.size():
		if absf(grass_vertices[i].y) < .000001:
			ground_roots += 1
			pinned = pinned and grass_colors[i].r == 0 and grass_uv[i].y == 0
	check(pinned and ground_roots == 4, "All four ground blade attachment vertices retain zero wind/contact weight")
	var unchanged := before == hashes()
	check(unchanged, "Source remains unchanged during native observation")
	var passed := checks.all(func(row): return row.passed)
	var report := {"passed": passed, "checks": checks, "source_hashes": before, "source_unchanged": unchanged, "meshes": observations, "native_buffer_bytes": {"before": reference_bytes, "after": candidate_bytes}, "creation_us_observation_only": {"before": original_build_us, "after": candidate_build_us}, "grass": {"before": grass_old, "after": grass_now}, "engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(), "physical_A35": false, "shader_executed": false, "scope": "Actual native arrays and buffer payloads. This is not allocator/process peak RAM, actual walking/LOD visual acceptance, shader execution, whole-scene frame cost or phone FPS. Original orchard and gameplay gates remain mandatory."}
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Cannot create evidence report: " + output)
		quit(2)
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.flush()
	file.close()
	print("OROM_TERRAIN_QUALITY_VEGETATION_MESH_" + ("OK " if passed else "FAILED ") + str(checks.size()))
	quit(0 if passed else 1)
