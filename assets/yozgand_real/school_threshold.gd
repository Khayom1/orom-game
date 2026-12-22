extends Node3D
## A render-only gate threshold in the existing OROM school approach.
## School position is approximate. Concrete, joint and silt placement are game art,
## not a pavement or drainage survey. Follow the existing street and gate exactly.

const FINISH := preload("res://assets/yozgand_real/school_threshold.gdshader")
const AGGREGATE := preload("res://assets/yozgand_real/road_aggregate.webp")
const APPROACH_HALF := .85
const ROAD_SHOULDER := .48 # Existing non-major Streets render shoulder.
const SURFACE_OFFSET := .123 # Above existing .098 visual strip, not a physics step.
const END_RANGE_M := 62.0
const STATION_LIMIT_M := 7.0

func build(site: Dictionary, roads: Array, elevation: Callable) -> Dictionary:
	var result := {"triangles": 0, "draws": 0, "colliders": 0}
	if site.get("id") != "school" or not elevation.is_valid(): return result
	var gate := _xz(site.get("gate", []))
	var join := _xz(site.get("join", []))
	var length_m := gate.distance_to(join)
	if not gate.is_finite() or not join.is_finite() or length_m < 4.0 or length_m > STATION_LIMIT_M: return result
	var direction := (gate - join) / length_m
	var side := Vector2(-direction.y, direction.x)
	var road := _near_road(roads, str(site.get("road_id", "")), join, direction)
	if road.is_empty(): return result
	# Calc road margin per cross-section. Even an oblique future gate cannot paint
	# across the existing vehicle surface. The join itself is an authored foot waypoint.
	var cross: Vector2 = road.outward
	var road_center: Vector2 = road.join
	var start_margin: float = road.half + ROAD_SHOULDER - .035
	var crossing := join.distance_to(road_center)
	if crossing > .46 or direction.dot(cross) < .68: return result
	var start_m := (start_margin - (join - road_center).dot(cross) + absf(side.dot(cross))*APPROACH_HALF) / direction.dot(cross)
	var length_visible := length_m - start_m
	if length_visible < 1.2: return result
	var n := ceili(length_visible / .23)
	var v := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in range(n + 1):
		var s := lerpf(start_m, length_m, float(j) / n)
		for k in range(5):
			var u := (float(k) * .5 - 1.0) * APPROACH_HALF
			var p := join + direction * s + side * u
			var h := float(elevation.call(p.x, p.y))
			if not is_finite(h): return result
			v.append(Vector3(p.x - join.x, h + SURFACE_OFFSET, p.y - join.y))
			normals.append(Vector3.UP)
			uvs.append(Vector2(u, s - start_m))
		if j == 0: continue
		for k in range(4):
			var a := (j - 1) * 5 + k
			# Godot clockwise winding as seen from the top, when side turns from direction.
			indices.append_array(PackedInt32Array([a, a + 5, a + 6, a, a + 6, a + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = FINISH
	material.set_shader_parameter("aggregate_tile", AGGREGATE)
	material.set_shader_parameter("local_origin", join)
	material.set_shader_parameter("length_m", length_visible)
	mesh.surface_set_material(0, material)
	var threshold := MeshInstance3D.new()
	threshold.name = "SiltAndConcrete"
	threshold.mesh = mesh
	threshold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	threshold.visibility_range_end = END_RANGE_M
	threshold.position = Vector3(join.x, 0., join.y)
	add_child(threshold)
	return {"triangles": indices.size() / 3, "draws": 1, "colliders": 0,
		"road_id": str(site.road_id), "start_m_from_join": start_m, "length_m": length_visible,
		"width_m": APPROACH_HALF * 2.0, "end_visibility_m": END_RANGE_M}

func _xz(p: Variant) -> Vector2:
	if p is Array and p.size() == 2: return Vector2(float(p[0]), float(p[1]))
	return Vector2(INF, INF)

func _near_road(roads: Array, id: String, join: Vector2, want_side: Vector2) -> Dictionary:
	for r in roads:
		if not r is Dictionary or str(r.get("id", "")) != id: continue
		if str(r.get("kind", "")) not in ["unclassified", "residential", "tertiary"]: return {}
		var best := INF
		var found := {}
		var pts: Array = r.get("points", [])
		for i in range(pts.size() - 1):
			var a := _xz(pts[i])
			var b := _xz(pts[i + 1])
			if not a.is_finite() or not b.is_finite() or a.distance_squared_to(b) < .04: continue
			var nearest := Geometry2D.get_closest_point_to_segment(join, a, b)
			var d := nearest.distance_squared_to(join)
			if d >= best: continue
			best = d
			var along := (b - a).normalized()
			var outward := Vector2(-along.y, along.x)
			if outward.dot(want_side) < 0.: outward = -outward
			found = {"outward": outward, "join": nearest, "half": clampf(float(r.get("width_m", 4.5)), 1.3, 14.0) * .5}
		return found
	return {}
