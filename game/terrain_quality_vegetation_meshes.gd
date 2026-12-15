extends RefCounted
## Original authored broadleaf orchard geometry. No downloaded mesh or texture.
## One transient recipe builds all three indexed wood/leaf LOD pairs; no cache.
## Callers retain existing instances, colliders, materials and LOD policy.
const LEAF_SHADER = preload("res://shaders/terrain_quality_vegetation_leaves.gdshader")
const MID_LEAVES = [0, 2, 3, 5, 7, 8, 11]

static func tree_lods(seed_value: int = 41508) -> Array:
	var recipe := _recipe(seed_value)
	var anchors: PackedVector3Array = recipe.anchors
	var directions: PackedVector3Array = recipe.directions
	var dimensions: PackedVector2Array = recipe.dimensions
	var styles: PackedVector2Array = recipe.styles
	var result: Array = []
	for lod in 3:
		var wood := SurfaceTool.new()
		var leaves := SurfaceTool.new()
		wood.begin(Mesh.PRIMITIVE_TRIANGLES)
		leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
		for branch: Dictionary in recipe.branches:
			var kind: int = branch.kind
			if lod == 2 and kind > 1:
				continue
			var sides: int = [[9, 6, 4], [7, 5, 3], [5, 3, 0], [3, 3, 0], [5, 3, 0]][kind][lod]
			_tube(wood, branch.points, branch.radius, branch.end_radius, sides, branch.tint, kind == 0)
		for i in anchors.size():
			var number := i % 48
			if lod == 1 and number % 12 not in MID_LEAVES:
				continue
			if lod == 2 and number % 4 != 3:
				continue
			_leaf(leaves, anchors[i], directions[i], dimensions[i], styles[i], lod)
		wood.index()
		leaves.index()
		var pair: Array[ArrayMesh] = [wood.commit(), leaves.commit()]
		result.append(pair)
	return result

static func leaf_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = LEAF_SHADER
	material.set_shader_parameter("root_color", Color(.12, .24, .09))
	material.set_shader_parameter("tip_color", Color(.32, .43, .17))
	return material

static func ground_clump() -> ArrayMesh:
	# Two curved, tapered blades / ten triangles, as in the current rural mesh.
	# All ground attachment vertices retain zero flex and the existing grass UVs.
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 2:
		var rotation := Basis(Vector3.UP, .31 + blade * 2.27)
		var height: float = [.32, .22][blade]
		var width: float = [.011, .008][blade]
		var points := PackedVector3Array()
		var uvs := PackedVector2Array()
		for t: float in [0.0, .40, .76]:
			var middle := Vector3(.025 * sin(t * 2.2) * t, height * t, .15 * t * t)
			var half_width := width * (1.0 - t * .75)
			points.append(rotation * (middle + Vector3(-half_width, 0, 0)))
			points.append(rotation * (middle + Vector3(half_width, 0, 0)))
			uvs.append(Vector2(0, t))
			uvs.append(Vector2(1, t))
		points.append(rotation * Vector3(.025, height, .20))
		uvs.append(Vector2(.5, 1))
		var indices := PackedInt32Array([0, 2, 1, 1, 2, 3, 2, 4, 3, 3, 4, 5, 4, 6, 5])
		var normals := _normals(points, indices)
		for index in indices:
			var t := uvs[index].y
			_vertex(builder, points[index], normals[index], uvs[index], Color(t * t, .6, 0, .4 + t * .6))
	builder.index()
	return builder.commit()

static func _recipe(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var branches: Array[Dictionary] = []
	var anchors := PackedVector3Array()
	var directions := PackedVector3Array()
	var dimensions := PackedVector2Array()
	var styles := PackedVector2Array()
	var height := rng.randf_range(2.85, 3.05)
	var lean := Vector3(rng.randf_range(-.09, .09), 0, rng.randf_range(-.07, .07))
	var trunk: Array[Vector3] = []
	for t: float in [0.0, .18, .46, .73, 1.0]:
		trunk.append(Vector3(sin(t * 4.1) * .035, height * t - .06, sin(t * 3.3) * .028) + lean * t)
	branches.append(_branch_record(trunk, .23, .115, 0, Color(.84, .83, .76)))
	for root_index in 4:
		var angle := root_index * TAU / 4.0 + rng.randf_range(-.17, .17)
		var outward := Vector3(cos(angle), 0, sin(angle))
		var points: Array[Vector3] = [trunk[0] + Vector3.UP * .28, outward * .22 + Vector3.UP * .06, outward * rng.randf_range(.39, .49) - Vector3.UP * .18]
		branches.append(_branch_record(points, .105, 0, 4, Color(.73, .75, .68)))
	for scaffold in 4:
		var angle := .25 + scaffold * 1.57 + rng.randf_range(-.18, .18)
		var direction := Vector3(cos(angle), 0, sin(angle))
		# Every child starts on its parent's actual piecewise-linear centreline.
		var start := _along(trunk, .62 + scaffold * .095)
		var reach := rng.randf_range(1.35, 1.65)
		var rise := rng.randf_range(1.24, 1.53)
		var scaffold_points: Array[Vector3] = []
		for t: float in [0.0, .25, .50, .75, 1.0]:
			scaffold_points.append(start + direction * reach * t + Vector3.UP * rise * (t * 1.24 - .24 * t * t))
		branches.append(_branch_record(scaffold_points, .092, 0, 1, Color(.90, .89, .80)))
		for secondary in 7:
			var t := .27 + secondary * .105
			var anchor := _along(scaffold_points, t)
			var turn := (-.78 if secondary % 2 == 0 else .78) + rng.randf_range(-.18, .18)
			var heading := direction.rotated(Vector3.UP, turn)
			var length := rng.randf_range(.62, 1.02) * (1.13 - t * .23)
			var lift := rng.randf_range(.18, .46)
			var secondary_points: Array[Vector3] = [anchor, anchor + heading * length * .50 + Vector3.UP * lift * .64, anchor + heading * length + Vector3.UP * lift]
			branches.append(_branch_record(secondary_points, .030, 0, 2, Color(.90, .93, .81)))
			for shoot in 2:
				var shoot_start := _along(secondary_points, .44 + shoot * .41)
				var shoot_heading := (heading.rotated(Vector3.UP, (-.52 if shoot == 0 else .47)) + Vector3.UP * rng.randf_range(.06, .38)).normalized()
				var shoot_length := rng.randf_range(.65, .96)
				var shoot_points: Array[Vector3] = [shoot_start, shoot_start + shoot_heading * shoot_length * .5 + Vector3.UP * .035, shoot_start + shoot_heading * shoot_length]
				branches.append(_branch_record(shoot_points, .010, 0, 3, Color(.84, .92, .76)))
				var side := shoot_heading.cross(Vector3.UP).normalized()
				var up := side.cross(shoot_heading).normalized()
				var phase := rng.randf_range(-PI, PI)
				for number in 48:
					var along := .08 + float(number) / 47.0 * .90
					var azimuth := phase + number * 2.39996323
					var outward := side * cos(azimuth) + up * sin(azimuth)
					var leaf_direction := (shoot_heading * .27 + outward + Vector3.UP * .20).normalized()
					var leaf_length := rng.randf_range(.072, .128)
					anchors.append(_along(shoot_points, along))
					directions.append(leaf_direction)
					dimensions.append(Vector2(leaf_length, leaf_length * rng.randf_range(.64, .79)))
					styles.append(Vector2(rng.randf_range(.15, .95), rng.randf_range(.08, .16)))
	return {"branches": branches, "anchors": anchors, "directions": directions, "dimensions": dimensions, "styles": styles}

static func _branch_record(points: Array[Vector3], radius: float, end_radius: float, kind: int, tint: Color) -> Dictionary:
	return {"points": points, "radius": radius, "end_radius": end_radius, "kind": kind, "tint": tint}

static func _along(points: Array[Vector3], t: float) -> Vector3:
	var segment := clampf(t, 0, 1) * (points.size() - 1)
	var index := mini(int(segment), points.size() - 2)
	return points[index].lerp(points[index + 1], segment - index)

static func _tube(builder: SurfaceTool, points: Array[Vector3], radius: float, end_radius: float, sides: int, tint: Color, cap: bool) -> void:
	var rings: Array[Dictionary] = []
	var distance := 0.0
	for i in points.size():
		if i > 0:
			distance += points[i].distance_to(points[i - 1])
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var axis := tangent.cross(Vector3.FORWARD).normalized()
		if axis.length_squared() < .1:
			axis = tangent.cross(Vector3.RIGHT).normalized()
		var cross_axis := tangent.cross(axis).normalized()
		var t := float(i) / (points.size() - 1)
		var r := lerpf(radius, end_radius, pow(t, .78))
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		for side in sides + 1:
			var angle := TAU * float(side) / sides
			var normal := axis * cos(angle) + cross_axis * sin(angle)
			vertices.append(points[i] + normal * r)
			normals.append(normal)
			var shade := .93 + .07 * sin(angle * 3.0 + t * 4.0)
			colors.append(Color(tint.r * shade, tint.g * shade, tint.b * shade, 1))
		rings.append({"vertices": vertices, "normals": normals, "colors": colors, "v": distance * .7})
	for segment in points.size() - 1:
		var lower: Dictionary = rings[segment]
		var upper: Dictionary = rings[segment + 1]
		var cone := end_radius == 0.0 and segment == points.size() - 2
		for side in sides:
			var u0 := float(side) / sides
			var u1 := float(side + 1) / sides
			_vertex(builder, lower.vertices[side], lower.normals[side], Vector2(u0, lower.v), lower.colors[side])
			_vertex(builder, upper.vertices[side], upper.normals[side], Vector2(u0, upper.v), upper.colors[side])
			_vertex(builder, lower.vertices[side + 1], lower.normals[side + 1], Vector2(u1, lower.v), lower.colors[side + 1])
			if not cone:
				_vertex(builder, lower.vertices[side + 1], lower.normals[side + 1], Vector2(u1, lower.v), lower.colors[side + 1])
				_vertex(builder, upper.vertices[side], upper.normals[side], Vector2(u0, upper.v), upper.colors[side])
				_vertex(builder, upper.vertices[side + 1], upper.normals[side + 1], Vector2(u1, upper.v), upper.colors[side + 1])
	if cap:
		var ring: Dictionary = rings[-1]
		var normal := (points[-1] - points[-2]).normalized()
		for side in sides:
			_vertex(builder, points[-1], normal, Vector2(.5, .5), tint)
			_vertex(builder, ring.vertices[side + 1], normal, Vector2(1, 0), tint)
			_vertex(builder, ring.vertices[side], normal, Vector2(0, 0), tint)

static func _leaf(builder: SurfaceTool, at: Vector3, forward: Vector3, dimensions: Vector2, style: Vector2, lod: int) -> void:
	var side := forward.cross(Vector3.UP).normalized()
	if side.length_squared() < .1:
		side = Vector3.RIGHT
	var normal := side.cross(forward).normalized()
	var footprint: float = [1.0, 1.55, 2.3][lod]
	var outline := PackedVector2Array([Vector2(0, 0), Vector2(-.44, -.09), Vector2(-.5, .43), Vector2(0, .91), Vector2(.5, .43), Vector2(.44, -.09)])
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5])
	if lod > 0:
		outline = PackedVector2Array([Vector2(0, 0), Vector2(-.5, .43), Vector2(0, .91), Vector2(.5, .43)])
		indices = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	for uv in outline:
		var flex := clampf(uv.y / .91, 0, 1)
		# Base is the real shoot attachment. Both basal lobes are pinned too.
		var fold := -absf(uv.x) * dimensions.y * style.y + sin(flex * PI) * dimensions.x * .035
		points.append(at + (forward * dimensions.x * uv.y + side * dimensions.y * uv.x + normal * fold) * footprint)
		uvs.append(Vector2(uv.x + .5, uv.y + .09))
		# B carries original leaf size, so wind does not jump with LOD proxies.
		colors.append(Color(flex, style.x, dimensions.x / .128, .80 + flex * .20))
	var normals := _normals(points, indices)
	for index in indices:
		_vertex(builder, points[index], normals[index], uvs[index], colors[index])

static func _normals(points: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(points.size())
	result.fill(Vector3.ZERO)
	for offset in range(0, indices.size(), 3):
		var a := indices[offset]
		var b := indices[offset + 1]
		var c := indices[offset + 2]
		var normal := (points[c] - points[a]).cross(points[b] - points[a])
		result[a] += normal
		result[b] += normal
		result[c] += normal
	for i in result.size():
		result[i] = result[i].normalized()
	return result

static func _vertex(builder: SurfaceTool, at: Vector3, normal: Vector3, uv: Vector2, color: Color) -> void:
	builder.set_normal(normal)
	builder.set_uv(uv)
	builder.set_color(color)
	builder.add_vertex(at)
