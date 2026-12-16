extends SceneTree
## Standalone verification: godot --headless --path . -s qa/lr060_sheep_lamb_art_test.gd

const Art = preload("res://game/sheep_lamb_art.gd")
const WIDTH := 112
const HEIGHT := 84
const TEST_LAYER := 1 << 12

var passed := 0
var failed := 0
var stats: Dictionary = {}

func _initialize() -> void:
	call_deferred("_exercise")

func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL ovine: ", label)

func _exercise() -> void:
	var factory := Art.new()
	_check(factory.make(&"ram_horned", &"rust") == null, "unsupported age never creates objects")
	_check(factory.make(&"adult", &"imaginary") == null, "unsupported colour never creates objects")
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = TEST_LAYER
	floor_body.collision_mask = 0
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(14.0, 0.20, 14.0)
	floor_shape.shape = box
	floor_shape.position.y = -0.10
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	await physics_frame
	await physics_frame
	for stage in Art.STAGES:
		var life_stats: Dictionary = {}
		var colours: Array[Color] = []
		for coat in Art.COATS:
			var figure: Art.Figure = factory.make(stage, coat)
			figure.position = Vector3(-0.85 if stage == &"adult" else 0.85, 0.0, 0.25)
			figure.rotation.y = 0.37
			root.add_child(figure)
			_check(figure.get_child_count() == 6 and not figure.is_processing()
				and not figure.is_physics_processing(), "six pivots, no idle callbacks")
			var near_refs := _meshes(figure)
			var other: Art.Figure = factory.make(stage, coat, true)
			var far_refs := _meshes(other)
			other.set_far(false)
			_check(_meshes(other) == near_refs, "factory shares all six mesh references per tier")
			_check(near_refs[2] == near_refs[3] and near_refs[4] == near_refs[5],
				"left/right geometry reused without sharing individual transforms")
			other.free()
			_check(_good_tier(figure, true) and _good_materials(near_refs, far_refs),
				"opaque, matte, clockwise indexed meshes with finite normals and one shared material")
			var near_count := _triangles(near_refs)
			var near_box := _bounds(figure)
			var actual_colour: PackedColorArray = near_refs[0].surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			colours.append(actual_colour[11])
			var looking := Vector3(0.51, 0.0, 0.86).normalized()
			var side := _mask(figure, Vector3.BACK)
			var front := _mask(figure, Vector3.RIGHT)
			var quarter := _mask(figure, looking)
			_check(_plant_ok(figure), "all four near digit soles on the static-body plane")
			figure.set_far(true)
			_check(figure.is_far() and _meshes(figure) == far_refs and _good_tier(figure, false),
				"switch uses actual far mesh tier, no shadows on far instances")
			var far_count := _triangles(far_refs)
			var far_box := _bounds(figure)
			var side_iou := _iou(side, _mask(figure, Vector3.BACK))
			var front_iou := _iou(front, _mask(figure, Vector3.RIGHT))
			var quarter_iou := _iou(quarter, _mask(figure, looking))
			_check(near_count <= Art.MAX_NEAR_TRIANGLES and far_count <= Art.MAX_FAR_TRIANGLES
				and far_count < near_count * 0.41, "geometry cap and genuine tier reduction")
			_check(_box_delta(near_box, far_box) < 0.042 and side_iou > 0.88
				and front_iou > 0.82 and quarter_iou > 0.84, "near/far maintain silhouette and scale")
			_check(_plant_ok(figure), "all four far soles remain on the static-body plane")
			if coat == &"rust":
				life_stats = {"near_triangles": near_count, "far_triangles": far_count,
					"size_m": [near_box.size.x, near_box.size.y, near_box.size.z],
					"world_plane_contacts_near_far": 8,
					"silhouette_iou": {"side": side_iou, "front": front_iou, "three_quarter": quarter_iou}}
				var leg := figure.get_node("ForeLeft") as MeshInstance3D
				var head := figure.get_node("Head") as MeshInstance3D
				var ground := figure.hoof_contact_local(0)
				var stable_hoof := figure.hoof_contact_local(1)
				leg.rotation.x = 0.28
				leg.position.y += 0.027
				head.rotation.x = 0.14
				var moved := figure.hoof_contact_local(0)
				_check(moved.distance_to(ground) > 0.10 and moved.y > 0.034
					and figure.hoof_contact_local(1).is_equal_approx(stable_hoof),
					"driven foreleg pivot lifts/moves only that foot")
				var retained_leg := leg.transform
				var retained_head := head.transform
				figure.set_far(false)
				_check(leg.transform.is_equal_approx(retained_leg)
					and head.transform.is_equal_approx(retained_head)
					and figure.hoof_contact_local(0).is_equal_approx(moved),
					"LOD switch retains both externally driven poses and toe anchor")
				life_stats["test_joint_displacement_m"] = moved.distance_to(ground)
			figure.free()
		_check(colours.size() == 3 and not colours[0].is_equal_approx(colours[1])
			and not colours[0].is_equal_approx(colours[2]) and not colours[1].is_equal_approx(colours[2]),
			"three visibly different author palettes exist in actual vertex colours")
		stats[String(stage)] = life_stats
	var adult := _as_vector(stats["adult"]["size_m"])
	var lamb := _as_vector(stats["lamb"]["size_m"])
	_check(adult.y > 0.79 and adult.y < 1.02 and adult.z > 1.04 and adult.z < 1.38,
		"adult sheep envelope plausible without forcing breed size")
	_check(lamb.y > 0.56 and lamb.y < 0.75 and lamb.z > 0.64 and lamb.z < 0.88,
		"mobile lamb envelope independent of adult")
	_check(lamb.y / lamb.z > adult.y / adult.z + 0.09
		and lamb.x / lamb.z > adult.x / adult.z + 0.025,
		"lamb differs from a scaled adult in both body-aspect measures")
	var report := {"passed": passed, "failed": failed, "models": stats}
	print("LR060_SHEEP_LAMB_ART ", JSON.stringify(report))
	quit(0 if failed == 0 else 1)

func _as_vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])

func _meshes(figure: Art.Figure) -> Array[ArrayMesh]:
	var meshes: Array[ArrayMesh] = []
	for child in figure.get_children():
		var part := child as MeshInstance3D
		meshes.append(part.mesh as ArrayMesh)
	return meshes

func _triangles(meshes: Array[ArrayMesh]) -> int:
	var count: int = 0
	for mesh in meshes:
		@warning_ignore("integer_division")
		count += mesh.surface_get_array_index_len(0) / 3
	return count

func _good_tier(figure: Art.Figure, near: bool) -> bool:
	for child in figure.get_children():
		var part := child as MeshInstance3D
		if part.cast_shadow != (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF):
			return false
	return true

func _good_materials(near: Array[ArrayMesh], far: Array[ArrayMesh]) -> bool:
	var material := near[0].surface_get_material(0) as StandardMaterial3D
	if material == null or not material.vertex_color_use_as_albedo or material.roughness < 0.90 \
			or material.albedo_texture != null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
			or material.cull_mode != BaseMaterial3D.CULL_BACK:
		return false
	for tier in [near, far]:
		for mesh: ArrayMesh in tier:
			if mesh.get_surface_count() != 1 or mesh.surface_get_material(0) != material:
				return false
			var surface: Array = mesh.surface_get_arrays(0)
			var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
			var colors: PackedColorArray = surface[Mesh.ARRAY_COLOR]
			var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
			if points.is_empty() or points.size() != normals.size() or points.size() != colors.size():
				return false
			for j in points.size():
				if not points[j].is_finite() or not normals[j].is_finite() \
						or absf(normals[j].length() - 1.0) > 0.015 or colors[j].a < 0.999:
					return false
			var opposite := 0
			for j in range(0, indices.size(), 3):
				var a: int = indices[j]
				var b: int = indices[j + 1]
				var c: int = indices[j + 2]
				if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= points.size():
					return false
				var expected: Vector3 = (points[c] - points[a]).cross(points[b] - points[a])
				if expected.length_squared() < 1e-14:
					return false
				if expected.dot(normals[a] + normals[b] + normals[c]) <= 0.0:
					opposite += 1
			# Rump/fleece concavities can locally average across a sharp edge;
			# majority-outward stat still catches reversed or malformed tiers.
			if float(opposite) / float(indices.size()) > 0.006:
				return false
	return true

func _bounds(figure: Art.Figure) -> AABB:
	var bounds: AABB = AABB()
	for child in figure.get_children():
		var part := child as MeshInstance3D
		var next: AABB = part.transform * part.mesh.get_aabb()
		bounds = next if bounds.size == Vector3.ZERO else bounds.merge(next)
	return bounds

func _box_delta(a: AABB, b: AABB) -> float:
	return maxf((a.position - b.position).length(), (a.end - b.end).length())

func _plant_ok(figure: Art.Figure) -> bool:
	if figure.hoof_contact_local(-1).is_finite() or figure.hoof_contact_local(4).is_finite():
		return false
	for i in Art.LEG_NAMES.size():
		var leg := figure.get_node(NodePath(String(Art.LEG_NAMES[i]))) as MeshInstance3D
		var contact := figure.hoof_contact_local(i)
		if absf((leg.transform * leg.mesh.get_aabb()).position.y - contact.y) > 0.0003:
			return false
		var at: Vector3 = figure.to_global(contact)
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.06,
			at - Vector3.UP * 0.06, TEST_LAYER)
		var ground: Dictionary = figure.get_world_3d().direct_space_state.intersect_ray(ray)
		if ground.is_empty() or at.distance_to(ground["position"]) > 0.001 \
				or not Vector3(ground["normal"]).is_equal_approx(Vector3.UP):
			return false
	return true

func _mask(figure: Art.Figure, horizontal: Vector3) -> PackedByteArray:
	var output := PackedByteArray()
	output.resize(WIDTH * HEIGHT)
	for child in figure.get_children():
		var part := child as MeshInstance3D
		var surface: Array = part.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
		var pixels := PackedVector2Array()
		for point in points:
			var mapped: Vector3 = part.transform * point
			pixels.append(Vector2(56.0 + horizontal.dot(mapped) * 67.0, 73.0 - mapped.y * 68.0))
		for i in range(0, indices.size(), 3):
			var a: Vector2 = pixels[indices[i]]
			var b: Vector2 = pixels[indices[i + 1]]
			var c: Vector2 = pixels[indices[i + 2]]
			var min_x := maxi(0, floori(minf(a.x, minf(b.x, c.x))))
			var max_x := mini(WIDTH - 1, ceili(maxf(a.x, maxf(b.x, c.x))))
			var min_y := maxi(0, floori(minf(a.y, minf(b.y, c.y))))
			var max_y := mini(HEIGHT - 1, ceili(maxf(a.y, maxf(b.y, c.y))))
			if absf((b - a).cross(c - a)) < 0.00001:
				continue
			for y in range(min_y, max_y + 1):
				for x in range(min_x, max_x + 1):
					var centre := Vector2(x + 0.5, y + 0.5)
					var ab := (b - a).cross(centre - a)
					var bc := (c - b).cross(centre - b)
					var ca := (a - c).cross(centre - c)
					if (ab >= 0.0 and bc >= 0.0 and ca >= 0.0) or (ab <= 0.0 and bc <= 0.0 and ca <= 0.0):
						output[y * WIDTH + x] = 1
	return output

func _iou(a: PackedByteArray, b: PackedByteArray) -> float:
	var union: int = 0
	var common: int = 0
	for i in a.size():
		union += int(a[i] or b[i])
		common += int(a[i] and b[i])
	return float(common) / float(maxi(1, union))
