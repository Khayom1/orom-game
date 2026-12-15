extends Node3D
const Shore = preload("res://game/shore.gd")
## Authored organic geometry, batched grass and a short recovering GPU foot trail.
## This generator is original OROM code; its sole texture input is licensed soil.
const FoliageShader = preload("res://shaders/foliage.gdshader")
const TerrainShader = preload("res://shaders/terrain.gdshader")
const VISUAL := "res://assets/visual/"
var tree_leaf_width:=1.0
var tree_leaf_length:=1.0
var tree_detail:=2
var _height: Callable
var _player: CharacterBody3D
var _grass_material: ShaderMaterial
var _leaf_material: ShaderMaterial
var _bark_material: StandardMaterial3D
var _patches: Array[MultiMeshInstance3D] = []
var _trees: Array[MeshInstance3D] = []
var _trail_points: Array[Vector3] = []
var _trail_ages: Array[float] = []
var _trail_cursor := 0
var _trail_clock := 0.0
var _update_clock := 0.0
var _last_player := Vector3.ZERO
var _wind := 0.65
var _quality := 1
var grass_instances := 0
var grass_clearance := INF
var tree_count := 0
var reed_instances := 0

func setup(terrain_height: Callable, player: CharacterBody3D) -> void:
	_height = terrain_height
	_player = player
	_last_player = player.global_position
	for i in 6:
		_trail_points.append(Vector3(0, -1000, 0))
		_trail_ages.append(10.0)
	_create_materials()
	_create_grass()
	_create_trees()
	_create_reeds()
	set_quality(_quality)

func create_terrain_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TerrainShader
	material.set_shader_parameter("soil_albedo", load(VISUAL + "ground_diff.jpg"))
	material.set_shader_parameter("soil_normal", load(VISUAL + "ground_normal.jpg"))
	material.set_shader_parameter("soil_roughness", load(VISUAL + "ground_rough.jpg"))
	return material

func _create_materials() -> void:
	_grass_material = ShaderMaterial.new()
	_grass_material.shader = FoliageShader
	_grass_material.set_shader_parameter("grass_mode", true)
	_grass_material.set_shader_parameter("root_color", Color(0.28, 0.36, 0.13))
	_grass_material.set_shader_parameter("tip_color", Color(0.60, 0.55, 0.29))
	_leaf_material = ShaderMaterial.new()
	_leaf_material.shader = FoliageShader
	_leaf_material.set_shader_parameter("grass_mode", false)
	_leaf_material.set_shader_parameter("root_color", Color(0.19, 0.30, 0.12))
	_leaf_material.set_shader_parameter("tip_color", Color(0.47, 0.54, 0.23))
	_bark_material = StandardMaterial3D.new()
	_bark_material.albedo_texture = load(VISUAL + "ground_diff.jpg") as Texture2D
	_bark_material.albedo_color = Color(0.30, 0.27, 0.20)
	_bark_material.vertex_color_use_as_albedo = true
	_bark_material.roughness = 0.97
	_bark_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

func _height_at(x: float, z: float) -> float:
	return float(_height.call(x, z))

func _vertex(builder: SurfaceTool, at: Vector3, normal: Vector3, uv: Vector2, color: Color) -> void:
	builder.set_normal(normal)
	builder.set_uv(uv)
	builder.set_color(color)
	builder.add_vertex(at)

func _triangle(builder: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color = Color.WHITE) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(builder, a, normal, Vector2(0, 0), color)
	_vertex(builder, b, normal, Vector2(1, 0), color)
	_vertex(builder, c, normal, Vector2(0.5, 1), color)

func _grass_mesh() -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 2:
		var rotation := Basis(Vector3.UP, float(blade) * 1.72 + 0.2)
		var height := 0.32 if blade == 0 else 0.22
		var width := 0.011 if blade == 0 else 0.008
		var points: Array[Vector3] = []
		var uvs: Array[Vector2] = []
		var colors: Array[Color] = []
		for t: float in [0.0, 0.40, 0.76]:
			var middle := Vector3(0.0, height * t, t * t * 0.15)
			var half := width * (1.0 - t * 0.75)
			points.append(rotation * (middle + Vector3(-half, 0, 0)))
			points.append(rotation * (middle + Vector3(half, 0, 0)))
			uvs.append(Vector2(0, t))
			uvs.append(Vector2(1, t))
			colors.append(Color(t * t, 0.6, 0, 0.4 + t * 0.6))
			colors.append(Color(t * t, 0.6, 0, 0.4 + t * 0.6))
		points.append(rotation * Vector3(0.025, height, 0.20))
		uvs.append(Vector2(0.5, 1.0))
		colors.append(Color(1, 0.6, 0, 1))
		var normal := rotation * Vector3(0, 0.65, 1).normalized()
		for index in [0, 2, 1, 1, 2, 3, 2, 4, 3, 3, 4, 5, 4, 6, 5]:
			_vertex(builder, points[index], normal, uvs[index], colors[index])
	builder.index()
	return builder.commit()

func _create_grass() -> void:
	var mesh := _grass_mesh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 512991
	# Twenty bounded patches can cull independently; 4000 clumps = 40000 triangles.
	var row_counts := [255, 285, 150, 80]
	for row in 4:
		for column in 5:
			var count: int = row_counts[row]
			var center := Vector3(-24.0 + column * 12.0, 0, 10.0 + row * 8.0)
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_custom_data = true
			batch.mesh = mesh
			batch.instance_count = count
			var used := 0
			for i in count:
				var x := center.x
				var z := center.z
				var found := false
				for attempt in 12:
					x = center.x + rng.randf_range(-5.95, 5.95)
					z = center.z + rng.randf_range(-3.9, 3.9)
					var trail_x := sin(z * 0.22) * 2.0
					if absf(x - trail_x) > 1.65 + rng.randf_range(0, 0.28) and z > Shore.waterline(x) + 6.98 + rng.randf_range(0.0, 1.05) and not Shore.open_ground(x,z):
						found = true
						break
				if not found: continue
				var scale_y := rng.randf_range(0.70, 1.38)
				grass_clearance = minf(grass_clearance, z-Shore.waterline(x))
				var transform := Transform3D(Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3(rng.randf_range(0.75, 1.2), scale_y, rng.randf_range(0.75, 1.2))), Vector3(x - center.x, _height_at(x, z) - 0.025, z - center.z))
				batch.set_instance_transform(used, transform)
				batch.set_instance_custom_data(used, Color(rng.randf(), rng.randf(), 0, 1))
				used += 1
			if used == 0: continue
			batch.visible_instance_count = used
			var patch := MultiMeshInstance3D.new()
			patch.name = "Meadow_%d_%d" % [column, row]
			patch.position = center
			patch.multimesh = batch
			patch.set_meta("valid_clumps", used)
			patch.material_override = _grass_material
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			patch.extra_cull_margin = 0.8
			add_child(patch)
			_patches.append(patch)
			grass_instances += used
			patch.multimesh.custom_aabb = AABB(Vector3(-6.5,-1.0,-4.6),Vector3(13,10,9.2))

func _branch(builder: SurfaceTool, points: Array[Vector3], start_radius: float, end_radius: float, sides: int, color: Color) -> void:
	var distance_along := 0.0
	var axes: Array[Vector3] = []
	var cross_axes: Array[Vector3] = []
	for i in points.size():
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 1, points.size() - 1)]
		var direction := (after - before).normalized()
		var axis := direction.cross(Vector3.FORWARD).normalized()
		if axis.length_squared() < 0.1:
			axis = direction.cross(Vector3.RIGHT).normalized()
		axes.append(axis)
		cross_axes.append(direction.cross(axis).normalized())
	for segment in range(points.size() - 1):
		var start := points[segment]
		var end := points[segment + 1]
		var progress := float(segment) / float(points.size() - 1)
		var next_progress := float(segment + 1) / float(points.size() - 1)
		var radius_a := lerpf(start_radius, end_radius, pow(progress, 0.8))
		var radius_b := lerpf(start_radius, end_radius, pow(next_progress, 0.8))
		var length := start.distance_to(end)
		for side in sides:
			var angle_a := TAU * float(side) / sides
			var angle_b := TAU * float(side + 1) / sides
			var normal_a := axes[segment] * cos(angle_a) + cross_axes[segment] * sin(angle_a)
			var normal_b := axes[segment] * cos(angle_b) + cross_axes[segment] * sin(angle_b)
			var normal_c := axes[segment + 1] * cos(angle_a) + cross_axes[segment + 1] * sin(angle_a)
			var normal_d := axes[segment + 1] * cos(angle_b) + cross_axes[segment + 1] * sin(angle_b)
			var a := start + normal_a * radius_a
			var b := start + normal_b * radius_a
			var c := end + normal_c * radius_b
			var d := end + normal_d * radius_b
			var tint := color * (0.92 + 0.08 * sin(angle_a * 3 + progress * 8))
			_vertex(builder, a, normal_a, Vector2(float(side) / sides, distance_along * 0.7), tint)
			_vertex(builder, c, normal_c, Vector2(float(side) / sides, (distance_along + length) * 0.7), tint)
			_vertex(builder, b, normal_b, Vector2(float(side + 1) / sides, distance_along * 0.7), tint)
			_vertex(builder, b, normal_b, Vector2(float(side + 1) / sides, distance_along * 0.7), tint)
			_vertex(builder, c, normal_c, Vector2(float(side) / sides, (distance_along + length) * 0.7), tint)
			_vertex(builder, d, normal_d, Vector2(float(side + 1) / sides, (distance_along + length) * 0.7), tint)
		distance_along += length

func _leaf(builder: SurfaceTool, at: Vector3, direction: Vector3, length: float, width: float, hue: float) -> void:
	var forward := direction.normalized()
	var side := forward.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.1:
		side = Vector3.RIGHT
	var normal := side.cross(forward).normalized()
	# Folded, pointed leaf with an actual central ridge, not a transparent card.
	var points: Array[Vector3] = [at, at + forward * length * 0.38 - side * width,
		at + forward * length * 0.92 - side * width * 0.25,
		at + forward * length + normal * 0.008,
		at + forward * length * 0.80 + side * width * 0.53,
		at + forward * length * 0.29 + side * width * 0.88,
		at + forward * length * 0.52 + normal * width * 0.20]
	var uv: Array[Vector2] = [Vector2(0.5,0),Vector2(0,0.38),Vector2(0.1,0.92),Vector2(0.5,1),Vector2(1,0.80),Vector2(1,0.29),Vector2(0.5,0.52)]
	var edge_ids:Array=[0,1,2,3,4,5] if tree_detail==2 else [0,1,3,5]
	if tree_detail==0:
		for index in [0,1,3,0,3,5]:
			var t:=uv[index].y
			_vertex(builder,points[index],normal,uv[index],Color(.1+t*.9,hue,0,.70+t*.3))
		return
	for edge in edge_ids.size():
		for index in [edge_ids[edge],edge_ids[(edge+1)%edge_ids.size()],6]:
			var t := uv[index].y
			_vertex(builder, points[index], normal, uv[index], Color(0.1 + t * 0.9, hue, 0, 0.70 + t * 0.3))

func _leafy_twig(wood: SurfaceTool, leaves: SurfaceTool, start: Vector3, direction: Vector3, length: float, rng: RandomNumberGenerator) -> void:
	var forward := direction.normalized()
	var points: Array[Vector3] = [start, start + forward * length * 0.36 + Vector3.UP * 0.1,
		start + forward * length * 0.73, start + forward * length - Vector3.UP * length * 0.20]
	if tree_detail>0:_branch(wood, points, 0.018, 0.0025, 5 if tree_detail==2 else 3, Color(0.87, 0.92, 0.79))
	var side := forward.cross(Vector3.UP).normalized()
	for j in 8:
		var t := 0.12 + j * 0.105
		var anchor := start + forward * length * t - Vector3.UP * length * 0.2 * t * t
		for sign_value: float in [-1.0, 1.0]:
			var leaf_direction := (forward * 0.35 + side * sign_value + Vector3.UP * rng.randf_range(-0.65, 0.45)).normalized()
			# Consume the same random sequence at every LOD so branch positions,
			# lean and silhouette stay aligned. Simplify actual leaf geometry only.
			var leaf_length:=rng.randf_range(0.18,0.31)*tree_leaf_length
			var leaf_width:=rng.randf_range(0.045,0.075)*tree_leaf_width
			var hue:=rng.randf_range(0.15,0.95)
			if tree_detail==2 or j%(2 if tree_detail==1 else 3)==0:
				var footprint:=1.0 if tree_detail==2 else 1.32
				_leaf(leaves,anchor,leaf_direction,leaf_length*footprint,leaf_width*footprint,hue)
	_leaf(leaves, points[-1], forward - Vector3.UP * 0.2, 0.24*tree_leaf_length, 0.055*tree_leaf_width, rng.randf())

func _tree_mesh(seed_value: int) -> Array[ArrayMesh]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wood := SurfaceTool.new()
	var leaves := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height := rng.randf_range(4.6, 5.5)
	var lean := Vector3(rng.randf_range(-0.45, 0.45), 0, rng.randf_range(-0.3, 0.3))
	var trunk: Array[Vector3] = []
	for i in 10:
		var t := float(i) / 9.0
		trunk.append(Vector3(sin(t * 5.0) * 0.10, t * height, cos(t * 4.0) * 0.08) + lean * t * t)
	_branch(wood, trunk, 0.27, 0.025, [4,6,9][tree_detail], Color(0.85, 0.83, 0.75))
	# Uneven buttress roots join the ground without a visible cylinder base.
	for root_index in 5:
		var angle := root_index * 1.256 + rng.randf_range(-0.2, 0.2)
		var direction := Vector3(cos(angle), 0, sin(angle))
		var root_points: Array[Vector3] = [Vector3(0, 0.34, 0), direction * 0.35 + Vector3.UP * 0.10, direction * rng.randf_range(0.65, 0.95) - Vector3.UP * 0.03]
		if tree_detail>0:_branch(wood, root_points, 0.15, 0.018, 7 if tree_detail==2 else 4, Color(0.72, 0.74, 0.66))
	for branch_index in 11:
		var angle := branch_index * 2.399 + rng.randf_range(-0.4, 0.4)
		var t := 0.34 + branch_index * 0.049
		var start := Vector3(sin(t * 5) * 0.1, t * height, cos(t * 4) * 0.08) + lean * t * t
		var direction := Vector3(cos(angle), 0, sin(angle))
		var length := rng.randf_range(2.0, 3.0) * (1.15 - t * 0.45)
		var points: Array[Vector3] = []
		for k in 6:
			var s := float(k) / 5.0
			points.append(start + direction * length * s + Vector3.UP * (sin(s * 2.1) * length * 0.42 - s * s * 0.25))
		_branch(wood, points, 0.095 * (1.1 - t * 0.5), 0.009, [3,4,7][tree_detail], Color(0.93, 0.91, 0.80))
		for fork in 4:
			var along := 0.35 + fork * 0.19
			var anchor := start + direction * length * along + Vector3.UP * (sin(along * 2.1) * length * 0.42 - along * along * 0.25)
			var branch_side := direction.rotated(Vector3.UP, (0.8 if fork % 2 == 0 else -0.8))
			for twig_index in 2:
				var heading := (branch_side + direction * twig_index * 0.45 + Vector3.UP * rng.randf_range(-0.2, 0.35)).normalized()
				_leafy_twig(wood, leaves, anchor, heading, rng.randf_range(0.65, 1.15), rng)
	wood.index()
	leaves.index()
	return [wood.commit(), leaves.commit()]

func _create_trees() -> void:
	var variants: Array = [_tree_mesh(4517), _tree_mesh(9043), _tree_mesh(11779)]
	var placements := [Vector4(-21.5, 18, 1.05, 0.3), Vector4(18, 20, 1.15, -1.1),
		Vector4(-24, 28, 1.2, 2.2), Vector4(9, 30, 0.9, 0.8), Vector4(25, 9, 1.0, -2.0),
		Vector4(-10, 8.6, 0.31, 1.1), Vector4(13.5, 8.9, 0.36, -0.6), Vector4(-19, 8, 0.38, 2.7)]
	for i in placements.size():
		var placement: Vector4 = placements[i]
		var tree := Node3D.new()
		tree.name = "Willow_%d" % i if i < 5 else "ShoreShrub_%d" % i
		tree.position = Vector3(placement.x, _height_at(placement.x, placement.y) - 0.05, placement.y)
		tree.rotation.y = placement.w
		tree.scale = Vector3.ONE * placement.z
		add_child(tree)
		for layer in 2:
			var visual := MeshInstance3D.new()
			visual.name = "Bark" if layer == 0 else "Leaves"
			visual.mesh = variants[i % variants.size()][layer]
			visual.material_override = _bark_material if layer == 0 else _leaf_material
			visual.extra_cull_margin = 0.18
			tree.add_child(visual)
			_trees.append(visual)
		# Only the substantial trunk collides; leaves never allocate physics bodies.
		if i < 5:
			var body := StaticBody3D.new()
			var collision := CollisionShape3D.new()
			var shape := CylinderShape3D.new()
			shape.radius = 0.29
			shape.height = 2.8
			collision.shape = shape
			collision.position.y = 1.4
			body.add_child(collision)
			tree.add_child(body)
		tree_count += 1

func _create_reeds() -> void:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 3:
		var direction := Basis(Vector3.UP, blade * 2.1)
		var height := 0.75 + blade * 0.13
		var points: Array[Vector3] = [Vector3(-0.018,0,0),Vector3(0.018,0,0),
			Vector3(-0.026,height*0.46,0.1),Vector3(0.026,height*0.46,0.1),Vector3(0,height,0.32)]
		var uv: Array[Vector2] = [Vector2(0,0),Vector2(1,0),Vector2(0,0.5),Vector2(1,0.5),Vector2(0.5,1)]
		for index in [0,2,1,1,2,3,2,4,3]:
			_vertex(builder, direction * points[index], direction * Vector3.BACK, uv[index], Color(uv[index].y * 0.65, 0.5, 0, 0.6 + uv[index].y * 0.4))
	builder.index()
	var reeds := MultiMesh.new()
	reeds.transform_format = MultiMesh.TRANSFORM_3D
	reeds.use_custom_data = true
	reeds.mesh = builder.commit()
	reeds.instance_count = 72
	var rng := RandomNumberGenerator.new()
	rng.seed = 8741
	for i in 72:
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * (rng.randf_range(17.5, 22.0) if i%3 else rng.randf_range(8.1, 9.6))
		var z := Shore.waterline(x) + rng.randf_range(-0.48, 0.9)
		var size := rng.randf_range(0.65, 1.1)
		reeds.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3.ONE * size), Vector3(x, _height_at(x,z), z)))
		reeds.set_instance_custom_data(i, Color(rng.randf(), 0.5, 0, 1))
	var patch := MultiMeshInstance3D.new()
	patch.name = "LakeshoreReeds"
	patch.multimesh = reeds
	patch.material_override = _grass_material
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.extra_cull_margin = 0.8
	add_child(patch)
	_patches.append(patch)
	reed_instances = 72

func set_quality(index: int) -> void:
	_quality = clampi(index, 0, 2)
	var densities := [0.60, 0.85, 1.0]
	var distances := [25.0, 36.0, 48.0]
	for patch in _patches:
		patch.multimesh.visible_instance_count = int(patch.get_meta("valid_clumps",patch.multimesh.instance_count) * densities[_quality])
		patch.visibility_range_end = distances[_quality]
		patch.visibility_range_end_margin = 3.0
	for tree in _trees:
		tree.visibility_range_end = [44.0, 62.0, 80.0][_quality]
		tree.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _quality == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func set_wind(strength: float) -> void:
	_wind = clampf(strength, 0.0, 1.8)
	if _grass_material:
		_grass_material.set_shader_parameter("wind_strength", _wind)
		_leaf_material.set_shader_parameter("wind_strength", _wind)

func _process(delta: float) -> void:
	if not is_instance_valid(_player) or _grass_material == null:
		return
	_update_clock += delta
	_trail_clock += delta
	for i in _trail_ages.size():
		_trail_ages[i] += delta
	if _update_clock < 0.05:
		return
	_update_clock = 0.0
	var here := _player.global_position
	var direction := here - _last_player
	if _trail_clock >= 0.18 and Vector2(direction.x, direction.z).length() > 0.16:
		_trail_clock = 0.0
		_trail_points[_trail_cursor] = here
		_trail_ages[_trail_cursor] = 0.0
		_trail_cursor = (_trail_cursor + 1) % 6
		_last_player = here
		_grass_material.set_shader_parameter("walking_direction", Vector2(direction.x, direction.z).normalized())
	_grass_material.set_shader_parameter("player_position", here)
	for i in 6:
		var point := _trail_points[i]
		var amount := maxf(0.0, 1.0 - _trail_ages[i] / 2.4)
		_grass_material.set_shader_parameter("trail_%d" % i, Vector4(point.x, point.y, point.z, amount * amount))

func debug_snapshot() -> Dictionary:
	var visible_grass := 0
	for patch in _patches:
		visible_grass += patch.multimesh.visible_instance_count
	return {"grass_clumps": grass_instances, "grass_triangles_full": grass_instances * 10,
		"reed_clumps": reed_instances, "trees_and_shrubs": tree_count,
		"vegetation_batches": _patches.size() + _trees.size(),
		"visible_clumps": visible_grass, "quality": _quality,
		"per_blade_physics_bodies": 0, "trail_samples": _trail_points.size()}
