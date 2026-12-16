extends RefCounted
## Contact uses the immutable imported skin, never a bone-origin stand-in.
## Godot4.6: Skin bind indices map ARRAY_BONES to named Skeleton3D bones;
## get_bone_global_pose is skeleton-local, not a world transform.
## https://docs.godotengine.org/en/4.6/classes/class_resourceimporterscene.html#class-resourceimporterscene-property-skins-use-named-skins
## https://docs.godotengine.org/en/4.6/classes/class_skeleton3d.html#class-skeleton3d-method-get-bone-global-pose
## The imported mesh/skeleton frames must coincide. World skin position is
## skeleton.global_transform * sum(pose * bind * vertex * weight). No extra
## mesh transform or manual centimetre conversion is applied.

const SOURCE_ASSET := "res://assets/wildlife/sparrow.glb"
const SOURCE_SHA256 := "7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947"
const REST_TOLERANCE_M := 0.00005
const CONTACT_TOLERANCE_M := 0.002
const FOOTPRINT_MATCH_M := 0.003
const REACH_TOLERANCE_M := 0.0005
const CENTRE_MAX_AGE := 0.65
const FOOTPRINT_MAX_AGE := 0.75
const MAX_RAYS_PER_FRAME := 2
const MIN_NORMAL_UP := 0.819152 #35degrees; steeper surfaces are not a landing.
const SIDES := ["L", "R"]
const ANCHORS := {
	"L0": ["sparrow L Toe01", Vector3(-0.026678976, 0.000000124, -0.021397100)],
	"L1": ["sparrow L Toe11", Vector3(-0.017893143, 0.000343915, -0.032587113)],
	"L2": ["sparrow L Toe21", Vector3(-0.007239498, 0.000244799, -0.024408780)],
	"L3": ["sparrow L Toe31", Vector3(-0.003748200, 0.001046335, 0.011005448)],
	"R0": ["sparrow R Toe01", Vector3(0.026678987, 0.000000081, -0.021397088)],
	"R1": ["sparrow R Toe11", Vector3(0.017893159, 0.000343863, -0.032587108)],
	"R2": ["sparrow R Toe21", Vector3(0.007239507, 0.000244758, -0.024408783)],
	"R3": ["sparrow R Toe31", Vector3(0.003748198, 0.001046320, 0.011005454)],
	"upper": ["sparrow Head", Vector3(0.000000018, 0.118632964, -0.097606826)],
	"lower": ["sparrow Mouth", Vector3(0.000000017, 0.114633290, -0.096164390)],
	"underside": ["sparrow Mouth", Vector3(0.000000016, 0.112604050, -0.088755964)]
}

static var _source_hash_status := 0
var _bird: Node3D
var _rig: Skeleton3D
var _mesh: MeshInstance3D
var _mode := "unavailable"
var _reason := "not_configured"
var _markers: Dictionary = {}
var _pads: Dictionary = {"L": [], "R": []}
var _lower_legs: Dictionary = {"L": [], "R": []}
var _legs: Dictionary = {}
var _foot_centres: Dictionary = {}
var _calibration: Dictionary = {}
var _support: Dictionary = {}
var _footprint: Dictionary = {}
var _probe_transform := Transform3D.IDENTITY
var _generation_transform := Transform3D.IDENTITY
var _have_probe_transform := false
var _phase := 0
var _footprint_finalized := false
var _support_generation := 0
var _last_solve_generation := -1
var _last_solve_time := -INF
var _last_reach_error := INF
var _last_reachable := false
var _last_queries := 0
var _query_total := 0
var _query_frame := -1
var _queries_this_frame := 0
var _max_queries_this_frame := 0
var _solves_total := 0
var _invalidations := 0
var _ray := PhysicsRayQueryParameters3D.new()


func configure(bird: Node3D, model: Node3D, rig: Skeleton3D) -> bool:
	_bird = bird
	_rig = rig
	_mode = "unavailable"
	_markers.clear()
	_pads = {"L": [], "R": []}
	_lower_legs = {"L": [], "R": []}
	_legs.clear()
	_foot_centres.clear()
	_have_probe_transform = false
	invalidate("configure")
	_ray.collision_mask = 1
	_ray.collide_with_bodies = true
	_ray.collide_with_areas = false
	if _bird == null or not _bird.is_inside_tree():
		return _configuration_failed("bird_not_in_world")
	if model == null and rig == null:
		# Only deliberately assetless fixtures retain logical support. A missing
		# requested import must stay unavailable, never masquerade as that mode.
		if _bird.get("visuals_enabled") != false:
			return _configuration_failed("requested_visual_model_unavailable")
		_mode = "logical"
		for side: String in SIDES:
			var center := Vector3.ZERO
			var minimum_y := INF
			for digit in range(4):
				var point: Vector3 = ANCHORS[side + str(digit)][1]
				center += point * 0.25
				minimum_y = minf(minimum_y, point.y)
			center.y = minimum_y
			_foot_centres[side] = center
		_reason = "logical_support_only"
		_calibration = {"calibrated": false, "mode": _mode, "pinned_source_sha256": SOURCE_SHA256}
		return true
	if rig == null or model == null:
		return _configuration_failed("visual_model_without_rig")
	_mesh = _find_skin_mesh(model)
	if _mesh == null or _mesh.skin == null or not (_mesh.mesh is ArrayMesh):
		return _configuration_failed("named_skin_mesh_missing")
	if not (_rig.global_transform.affine_inverse() * _mesh.global_transform).is_equal_approx(Transform3D.IDENTITY):
		return _configuration_failed("mesh_skeleton_frames_differ")
	if _source_hash_status == 0:
		# Exported PCKs may omit the source GLB. Imported rest validation below
		# remains mandatory; the source hash is never claimed verified if absent.
		_source_hash_status = 2
		if FileAccess.file_exists(SOURCE_ASSET):
			_source_hash_status = 1 if FileAccess.get_sha256(SOURCE_ASSET) == SOURCE_SHA256 else -1
	if _source_hash_status < 0:
		return _configuration_failed("pinned_source_hash_changed")
	if not _calibrate_imported_skin():
		return false
	_mode = "skin"
	_reason = "configured"
	return true


func _configuration_failed(reason: String) -> bool:
	_mode = "unavailable"
	_reason = reason
	_calibration = {"calibrated": false, "reason": reason, "pinned_source_sha256": SOURCE_SHA256}
	return false


func _find_skin_mesh(model: Node) -> MeshInstance3D:
	var pending: Array[Node] = [model]
	var visited := 0
	while not pending.is_empty() and visited < 96:
		var node: Node = pending.pop_back()
		visited += 1
		if node is MeshInstance3D:
			var candidate := node as MeshInstance3D
			if candidate.skin != null and candidate.get_node_or_null(candidate.skeleton) == _rig:
				return candidate
		for child in node.get_children():
			pending.append(child)
	return null


func _calibrate_imported_skin() -> bool:
	var skin: Skin = _mesh.skin
	var imported_mesh := _mesh.mesh as ArrayMesh
	if skin.get_bind_count() != 41 or _rig.get_bone_count() != 41 or imported_mesh.get_surface_count() != 1:
		return _configuration_failed("immutable_rig_or_surface_count_changed")
	var bind_bones: Array[int] = []
	var bind_poses: Array[Transform3D] = []
	for bind_index in range(skin.get_bind_count()):
		var bone_name := String(skin.get_bind_name(bind_index))
		var bone := _rig.find_bone(bone_name)
		if bone_name.is_empty() or bone < 0:
			return _configuration_failed("named_bind_not_resolved")
		bind_bones.append(bone)
		bind_poses.append(skin.get_bind_pose(bind_index))
	var arrays: Array = imported_mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bone_indices: Variant = arrays[Mesh.ARRAY_BONES]
	var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
	if vertices.size() != 840 or indices.size() != 1242 * 3:
		return _configuration_failed("immutable_imported_geometry_count_changed")
	var influences := 8 if (imported_mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	if bone_indices.size() != vertices.size() * influences or weights.size() != bone_indices.size():
		return _configuration_failed("imported_weight_array_size")
	var referenced: Dictionary = {}
	for index in indices:
		if index < 0 or index >= vertices.size():
			return _configuration_failed("imported_index_out_of_bounds")
		referenced[index] = true
	var rigid: Dictionary = {}
	var rest_bounds := AABB()
	var first := true
	var source_vertices_scanned := 0
	var skeleton_to_bird := _bird.global_transform.affine_inverse() * _rig.global_transform
	for vertex_index in referenced:
		var links: Array[Dictionary] = []
		var rest := Vector3.ZERO
		var sum_weight := 0.0
		var pad_sides: Dictionary = {}
		var lower_leg_sides: Dictionary = {}
		for slot in range(influences):
			var offset: int = int(vertex_index) * influences + slot
			var weight := float(weights[offset])
			if weight <= 0.0:
				continue
			var bind_index := int(bone_indices[offset])
			if bind_index < 0 or bind_index >= bind_bones.size() or not is_finite(weight):
				return _configuration_failed("invalid_imported_weight")
			var bone: int = bind_bones[bind_index]
			var local: Vector3 = bind_poses[bind_index] * vertices[int(vertex_index)]
			links.append({"bone": bone, "local": local, "weight": weight})
			rest += (_rig.get_bone_global_rest(bone) * local) * weight
			sum_weight += weight
			var name := _rig.get_bone_name(bone)
			for side: String in SIDES:
				if name.begins_with("sparrow " + side + " Toe") or name == "sparrow " + side + " Foot":
					pad_sides[side] = true
				if name == "sparrow " + side + " Calf" or name == "sparrow " + side + " HorseLink":
					lower_leg_sides[side] = true
		rest = skeleton_to_bird * rest
		if not rest.is_finite() or absf(sum_weight - 1.0) > 0.001:
			return _configuration_failed("nonfinite_or_unweighted_imported_vertex")
		var record := {"surface": 0, "vertex": int(vertex_index), "links": links, "rest": rest}
		if links.size() == 1 and absf(float(links[0].weight) - 1.0) < 0.000001:
			var name := String(_rig.get_bone_name(int(links[0].bone)))
			if not rigid.has(name):
				rigid[name] = []
			rigid[name].append(record)
		for side in pad_sides:
			_pads[side].append(record)
		for side in lower_leg_sides:
			_lower_legs[side].append(record)
		rest_bounds = AABB(rest, Vector3.ZERO) if first else rest_bounds.expand(rest)
		first = false
		source_vertices_scanned += 1
	var maximum_marker_error := 0.0
	for label in ANCHORS:
		var name: String = ANCHORS[label][0]
		var expected: Vector3 = ANCHORS[label][1]
		var closest: Dictionary = {}
		var distance := INF
		for value in rigid.get(name, []):
			var candidate: Dictionary = value
			var error: float = (candidate.rest as Vector3).distance_to(expected)
			if error < distance:
				distance = error
				closest = candidate
		if closest.is_empty() or distance > REST_TOLERANCE_M:
			return _configuration_failed("actual_rigid_anchor_mismatch_" + String(label))
		_markers[label] = closest
		maximum_marker_error = maxf(maximum_marker_error, distance)
	var expected_min := Vector3(-0.029981044, 0.000000081, -0.097606826)
	var expected_max := Vector3(0.029981060, 0.138717679, 0.148584373)
	if rest_bounds.position.distance_to(expected_min) > REST_TOLERANCE_M or rest_bounds.end.distance_to(expected_max) > REST_TOLERANCE_M:
		return _configuration_failed("rest_envelope_or_unit_transform_changed")
	for side: String in SIDES:
		var chain: Array[int] = []
		var rotations: Array[Quaternion] = []
		for suffix in ["Thigh", "Calf", "HorseLink", "Foot"]:
			var bone := _rig.find_bone("sparrow " + side + " " + suffix)
			if bone < 0 or (not chain.is_empty() and _rig.get_bone_parent(bone) != chain[-1]):
				return _configuration_failed("leg_chain_changed_" + side)
			chain.append(bone)
			rotations.append(_rig.get_bone_pose_rotation(bone))
		var toes: Dictionary = {}
		for digit in range(4):
			for suffix in ["Toe" + str(digit), "Toe" + str(digit) + "1"]:
				var bone := _rig.find_bone("sparrow " + side + " " + suffix)
				if bone < 0:
					return _configuration_failed("toe_chain_changed_" + side)
				toes[bone] = _rig.get_bone_pose_rotation(bone)
		var center := Vector3.ZERO
		var minimum_y := INF
		for digit in range(4):
			var point: Vector3 = _markers[side + str(digit)].rest
			center += point * 0.25
			minimum_y = minf(minimum_y, point.y)
		center.y = minimum_y
		_foot_centres[side] = center
		var foot_rest: Transform3D = skeleton_to_bird * _rig.get_bone_global_rest(chain[3])
		var thigh_rest: Transform3D = skeleton_to_bird * _rig.get_bone_global_rest(chain[0])
		var calf_rest: Transform3D = skeleton_to_bird * _rig.get_bone_global_rest(chain[1])
		_legs[side] = {"chain": chain, "rotations": rotations, "toes": toes,
			"foot_rest": foot_rest, "bend_rest": calf_rest.origin - thigh_rest.origin,
			"reach_error": INF}
	_calibration = {"calibrated": true, "pinned_source_sha256": SOURCE_SHA256,
		"source_hash_verified": _source_hash_status == 1, "source_glb_packaged": _source_hash_status != 2,
		"vertices_scanned_once": source_vertices_scanned, "skin_binds": skin.get_bind_count(),
		"skeleton_bones": _rig.get_bone_count(), "triangles": int(indices.size() / 3.0),
		"maximum_marker_error_m": maximum_marker_error, "rest_bounds": rest_bounds,
		"skeleton_to_bird_scale": skeleton_to_bird.basis.get_scale(),
		"left_pad_vertices": _pads.L.size(), "right_pad_vertices": _pads.R.size(),
		"left_lower_leg_vertices": _lower_legs.L.size(), "right_lower_leg_vertices": _lower_legs.R.size(),
		"bend_pole": "imported_calf_minus_thigh_in_support_frame",
		"formula": "skeleton_world * weighted(bone_pose * named_inverse_bind * mesh_vertex)"}
	return true


func invalidate(reason: String) -> void:
	_support.clear()
	_footprint.clear()
	_footprint_finalized = false
	_phase = 0
	_support_generation += 1
	_last_solve_generation = -1
	_last_reachable = false
	_last_reach_error = INF
	_reason = reason
	_invalidations += 1


func _surface_basis(source: Basis, normal: Vector3) -> Basis:
	# Preserve horizontal azimuth. Repeated orthogonal projection of the
	# horizontal forward onto a slope would drift the heading toward contour.
	var forward := Vector3(-source.z.x, 0.0, -source.z.z)
	if forward.length_squared() < 0.000001:
		forward = Vector3.FORWARD
	# Support normals already satisfy MIN_NORMAL_UP; UP is used for flattening.
	forward.y = -(normal.x * forward.x + normal.z * forward.z) / normal.y
	forward = forward.normalized()
	return Basis(forward.cross(normal).normalized(), normal, -forward).orthonormalized()


func _record_valid(record: Dictionary, now: float, max_age: float) -> bool:
	if record.is_empty() or now < float(record.time) or now - float(record.time) > max_age:
		return false
	var collider: Object = (record.collider as WeakRef).get_ref()
	if not is_instance_valid(collider) or collider.get_instance_id() != int(record.collider_id):
		return false
	if collider is Node and (collider as Node).is_queued_for_deletion():
		return false
	if collider is Node3D:
		if not (collider as Node3D).is_inside_tree() or not (collider as Node3D).global_transform.is_equal_approx(record.collider_transform):
			return false
	if collider is CollisionObject3D and ((collider as CollisionObject3D).collision_layer & 1) == 0:
		return false
	if record.has("shape_owner"):
		var owner: Object = (record.shape_owner as WeakRef).get_ref()
		if not is_instance_valid(owner):
			return false
		if owner is Node and ((owner as Node).is_queued_for_deletion() or not (owner as Node).is_inside_tree()):
			return false
		if owner is Node3D and not (owner as Node3D).global_transform.is_equal_approx(record.owner_transform):
			return false
		if owner is CollisionShape3D:
			var shape_node := owner as CollisionShape3D
			if shape_node.disabled or shape_node.shape == null or shape_node.shape.get_instance_id() != int(record.shape_resource_id):
				return false
	return true


func _support_valid(now: float) -> bool:
	return _record_valid(_support.get("L", {}), now, CENTRE_MAX_AGE) and _record_valid(_support.get("R", {}), now, CENTRE_MAX_AGE)


func _footprint_ready(now: float) -> bool:
	if not _footprint_finalized or not _support_valid(now) or _footprint.size() != 8:
		return false
	for side: String in SIDES:
		for digit in range(4):
			var record: Dictionary = _footprint.get(side + str(digit), {})
			if not _record_valid(record, now, FOOTPRINT_MAX_AGE) or int(record.collider_id) != int(_support[side].collider_id):
				return false
	return true


func _query_support(point: Vector3, now: float) -> Dictionary:
	if _queries_this_frame >= MAX_RAYS_PER_FRAME:
		return {}
	_ray.from = point + Vector3.UP * 0.09
	_ray.to = point - Vector3.UP * 0.16
	var hit: Dictionary = _bird.get_world_3d().direct_space_state.intersect_ray(_ray)
	_queries_this_frame += 1
	_last_queries += 1
	_query_total += 1
	_max_queries_this_frame = maxi(_max_queries_this_frame, _queries_this_frame)
	if hit.is_empty():
		return {}
	var normal: Vector3 = hit.normal
	var collider: Object = hit.collider
	if not normal.is_finite() or normal.dot(Vector3.UP) < MIN_NORMAL_UP or not is_instance_valid(collider):
		return {}
	var record := {"point": hit.position, "normal": normal.normalized(), "time": now,
		"collider": weakref(collider), "collider_id": collider.get_instance_id(), "shape": int(hit.shape),
		"collider_transform": (collider as Node3D).global_transform if collider is Node3D else Transform3D.IDENTITY,
		"cast_point": point}
	# A lodge keeps one StaticBody while an individual rail shape can vanish.
	# Retaining only the body's instance ID would falsely preserve that support.
	if collider is CollisionObject3D:
		var body := collider as CollisionObject3D
		var owner_id := body.shape_find_owner(int(hit.shape))
		var owner: Object = body.shape_owner_get_owner(owner_id)
		if not is_instance_valid(owner):
			return {}
		record.shape_owner = weakref(owner)
		record.owner_transform = (owner as Node3D).global_transform if owner is Node3D else Transform3D.IDENTITY
		if owner is CollisionShape3D:
			var shape_node := owner as CollisionShape3D
			if shape_node.shape == null or shape_node.disabled:
				return {}
			record.shape_resource_id = shape_node.shape.get_instance_id()
	return record


func probe_support(at: Transform3D, now: float, require_footprint := false) -> Dictionary:
	_last_queries = 0
	if _mode == "unavailable" or not is_instance_valid(_bird) or not _bird.is_inside_tree() or not is_finite(now):
		return _support_report(now)
	if not at.origin.is_finite() or not at.basis.is_finite():
		invalidate("nonfinite_probe_transform")
		return _support_report(now)
	var frame := Engine.get_process_frames()
	if frame != _query_frame:
		_query_frame = frame
		_queries_this_frame = 0
	var heading := _surface_basis(at.basis, Vector3.UP)
	var next_probe := Transform3D(heading, at.origin)
	if _have_probe_transform:
		var shift := next_probe.origin - _generation_transform.origin
		# A bounded crouch changes hip height, not the support footprint. The
		# actual solved toes/reach still decide contact; abrupt lifts invalidate.
		if Vector2(shift.x, shift.z).length() > 0.003 or absf(shift.y) > 0.06 or next_probe.basis.z.distance_to(_generation_transform.basis.z) > 0.025:
			invalidate("probe_target_moved")
			_generation_transform = next_probe
	else:
		_generation_transform = next_probe
	_probe_transform = next_probe
	_have_probe_transform = true
	for side: String in SIDES:
		if _support.has(side) and not _record_valid(_support[side], now, CENTRE_MAX_AGE):
			invalidate("support_missing_moved_or_stale")
			break
	if _queries_this_frame >= MAX_RAYS_PER_FRAME:
		return _support_report(now)
	if not require_footprint:
		_phase = 0
	if _phase == 0 or _phase == 5:
		var completing := _phase == 5
		var next_support: Dictionary = {}
		var patch_changed := false
		for side: String in SIDES:
			var point: Vector3 = _probe_transform * (_foot_centres[side] as Vector3)
			var hit := _query_support(point, now)
			var previous: Dictionary = _support.get(side, {})
			if hit.is_empty():
				invalidate("centre_has_no_safe_support")
				return _support_report(now)
			if not previous.is_empty() and (int(previous.collider_id) != int(hit.collider_id) or (previous.normal as Vector3).dot(hit.normal) < 0.995 or (previous.point as Vector3).distance_to(hit.point) > 0.003):
				patch_changed = true
			next_support[side] = hit
		if patch_changed:
			invalidate("support_patch_changed")
		_support = next_support
		if require_footprint:
			if completing and not patch_changed:
				_footprint_finalized = _footprint.size() == 8
				_phase = 0
			else:
				_phase = 1
	elif _support_valid(now):
		var first_tip := (_phase - 1) * 2
		for tip in range(first_tip, first_tip + 2):
			var side: String = SIDES[0 if tip < 4 else 1]
			var digit := tip % 4
			var label := side + str(digit)
			var hit := _query_support(_tip_target(side, digit), now)
			if hit.is_empty() or int(hit.collider_id) != int(_support[side].collider_id) or (hit.normal as Vector3).dot(_support[side].normal) < 0.995:
				invalidate("toe_footprint_not_on_support")
				return _support_report(now)
			var plane_error: float = absf(((hit.point as Vector3) - (_support[side].point as Vector3)).dot(_support[side].normal))
			if plane_error > CONTACT_TOLERANCE_M:
				invalidate("toe_footprint_on_different_height")
				return _support_report(now)
			_footprint[label] = hit
		_phase += 1
	_reason = "support_probed" if _support_valid(now) else "support_incomplete"
	return _support_report(now)


func _tip_target(side: String, digit: int) -> Vector3:
	var point: Vector3 = _markers[side + str(digit)].rest if _mode == "skin" else ANCHORS[side + str(digit)][1]
	var support: Dictionary = _support[side]
	return support.point + _surface_basis(_probe_transform.basis, support.normal) * (point - (_foot_centres[side] as Vector3))


func _support_report(now: float) -> Dictionary:
	var supported := _support_valid(now)
	var root_y: float = _probe_transform.origin.y
	var normal := Vector3.UP
	if supported:
		root_y = 0.0
		normal = ((_support.L.normal as Vector3) + (_support.R.normal as Vector3)).normalized()
		for side: String in SIDES:
			var support: Dictionary = _support[side]
			var frame := _surface_basis(_probe_transform.basis, support.normal)
			root_y += ((support.point as Vector3).y - (frame * (_foot_centres[side] as Vector3)).y) * 0.5
	return {"supported": supported, "footprint_ready": _footprint_ready(now), "root_y": root_y,
		"normal": normal, "mode": _mode, "reason": _reason, "queries": _last_queries,
		"query_total": _query_total, "support_generation": _support_generation}


func _bone_world(bone: int) -> Transform3D:
	return _rig.global_transform * _rig.get_bone_global_pose(bone)


func _set_world_rotation(bone: int, desired: Basis) -> void:
	var parent := _rig.get_bone_parent(bone)
	var parent_frame: Basis = _rig.global_basis.orthonormalized() if parent < 0 else _bone_world(parent).basis.orthonormalized()
	_rig.set_bone_pose_rotation(bone, (parent_frame.inverse() * desired.orthonormalized()).get_rotation_quaternion().normalized())


func _turn_bone_towards(bone: int, from: Vector3, to: Vector3) -> void:
	if from.length_squared() < 0.0000000001 or to.length_squared() < 0.0000000001:
		return
	var rotation := Quaternion(from.normalized(), to.normalized())
	_set_world_rotation(bone, Basis(rotation) * _bone_world(bone).basis.orthonormalized())


func solve_stance(now: float) -> Dictionary:
	_last_reachable = false
	_last_reach_error = INF
	if not _support_valid(now):
		return {"solved": false, "reachable": false, "max_reach_error_m": INF, "mode": _mode, "reason": "support_not_valid"}
	if _mode == "logical":
		_last_solve_generation = _support_generation
		_last_solve_time = now
		return {"solved": false, "reachable": false, "max_reach_error_m": INF, "mode": _mode, "reason": "logical_support_only"}
	if _mode != "skin" or not is_instance_valid(_rig) or not is_instance_valid(_mesh) or _rig.get_bone_count() != 41:
		return {"solved": false, "reachable": false, "max_reach_error_m": INF, "mode": _mode, "reason": "skin_unavailable"}
	if not (_rig.global_transform.affine_inverse() * _mesh.global_transform).is_equal_approx(Transform3D.IDENTITY):
		return {"solved": false, "reachable": false, "max_reach_error_m": INF, "mode": _mode, "reason": "mesh_skeleton_frames_changed"}
	var maximum := 0.0
	for side: String in SIDES:
		var leg: Dictionary = _legs[side]
		var chain: Array = leg.chain
		# Retain HorseLink's authored bend. Only rotations are changed; the
		# effective Calf→Foot link includes that existing articulation.
		for index in range(4):
			_rig.set_bone_pose_rotation(int(chain[index]), leg.rotations[index])
		for toe in leg.toes:
			_rig.set_bone_pose_rotation(int(toe), leg.toes[toe])
		var support: Dictionary = _support[side]
		var frame := _surface_basis(_probe_transform.basis, support.normal)
		var rest_foot: Transform3D = leg.foot_rest
		var target: Vector3 = support.point + frame * (rest_foot.origin - (_foot_centres[side] as Vector3))
		var hip := _bone_world(int(chain[0])).origin
		var knee := _bone_world(int(chain[1])).origin
		var ankle := _bone_world(int(chain[3])).origin
		var upper := hip.distance_to(knee)
		var lower := knee.distance_to(ankle)
		var offset := target - hip
		var distance := offset.length()
		if upper < 0.001 or lower < 0.001 or distance < 0.000001 or not target.is_finite():
			return {"solved": false, "reachable": false, "max_reach_error_m": INF, "mode": _mode, "reason": "degenerate_leg_target"}
		var direction := offset / distance
		var bounded := clampf(distance, absf(upper - lower) + 0.00005, upper + lower - 0.00005)
		# A breast lean must not rotate the preferred knee half-plane under the
		# soil. Keep the imported anatomical pole in the actual support frame;
		# the hip/ankle targets still determine reach and the final articulation.
		var bend: Vector3 = frame * (leg.bend_rest as Vector3)
		bend -= direction * bend.dot(direction)
		if bend.length_squared() < 0.00000001:
			bend = -_probe_transform.basis.z
			bend -= direction * bend.dot(direction)
		if bend.length_squared() < 0.00000001:
			return {"solved": false, "reachable": false, "max_reach_error_m": INF, "mode": _mode, "reason": "leg_bend_undefined"}
		var along := (upper * upper - lower * lower + bounded * bounded) / (2.0 * bounded)
		var height := sqrt(maxf(0.0, upper * upper - along * along))
		var desired_knee := hip + direction * along + bend.normalized() * height
		_turn_bone_towards(int(chain[0]), knee - hip, desired_knee - hip)
		knee = _bone_world(int(chain[1])).origin
		ankle = _bone_world(int(chain[3])).origin
		_turn_bone_towards(int(chain[1]), ankle - knee, hip + direction * bounded - knee)
		_set_world_rotation(int(chain[3]), frame * rest_foot.basis.orthonormalized())
		var reach_error := _bone_world(int(chain[3])).origin.distance_to(target)
		leg.reach_error = maxf(reach_error, absf(distance - bounded))
		maximum = maxf(maximum, float(leg.reach_error))
		_solves_total += 1
	_last_reach_error = maximum
	_last_reachable = maximum <= REACH_TOLERANCE_M
	_last_solve_generation = _support_generation
	_last_solve_time = now
	return {"solved": true, "reachable": _last_reachable, "max_reach_error_m": maximum,
		"mode": _mode, "reason": "solved" if _last_reachable else "target_out_of_leg_reach"}


func _vertex_world(record: Dictionary) -> Vector3:
	var point := Vector3.ZERO
	for value in record.links:
		var link: Dictionary = value
		point += (_rig.get_bone_global_pose(int(link.bone)) * (link.local as Vector3)) * float(link.weight)
	return _rig.global_transform * point


func contact_snapshot(now: float, include_pads := false) -> Dictionary:
	var result := _support_report(now)
	result.calibrated = _mode == "skin" and is_instance_valid(_rig) and is_instance_valid(_mesh)
	result.contact_valid = false
	result.feet = []
	result.bill = {"valid": false}
	result.max_reach_error_m = _last_reach_error
	if not bool(result.calibrated):
		return result
	if _rig.get_bone_count() != 41 or not (_rig.global_transform.affine_inverse() * _mesh.global_transform).is_equal_approx(Transform3D.IDENTITY):
		result.calibrated = false
		result.reason = "imported_rig_or_mesh_frame_changed"
		return result
	var valid: bool = bool(result.supported) and bool(result.footprint_ready) and _last_reachable and _last_solve_generation == _support_generation and now >= _last_solve_time and now - _last_solve_time <= 0.2
	var pad_minimum := INF
	var lower_leg_minimum := INF
	for side: String in SIDES:
		var support: Dictionary = _support.get(side, {})
		var normal: Vector3 = support.get("normal", Vector3.UP)
		var plane: Vector3 = support.get("point", Vector3.ZERO)
		var points: Array[Vector3] = []
		var minimum := INF
		var maximum := -INF
		var mismatch := 0.0
		for digit in range(4):
			var point := _vertex_world(_markers[side + str(digit)])
			points.append(point)
			var clearance := (point - plane).dot(normal)
			var record: Dictionary = _footprint.get(side + str(digit), {})
			if record.is_empty():
				mismatch = INF
			else:
				var checked: Vector3 = record.point
				clearance = (point - checked).dot(record.normal)
				mismatch = maxf(mismatch, Vector2(point.x - checked.x, point.z - checked.z).length())
			minimum = minf(minimum, clearance)
			maximum = maxf(maximum, clearance)
		valid = valid and minimum >= -CONTACT_TOLERANCE_M and maximum <= CONTACT_TOLERANCE_M and mismatch <= FOOTPRINT_MATCH_M
		var foot := {"side": side, "toe_points": points, "support_point": plane, "normal": normal,
			"collider_id": int(support.get("collider_id", 0)), "support_age": now - float(support.get("time", -INF)),
			"reach_error_m": float(_legs[side].reach_error), "min_clearance_m": minimum,
			"max_clearance_m": maximum, "footprint_match_m": mismatch}
		if include_pads:
			var pad_points: Array[Vector3] = []
			var local_minimum := INF
			for record in _pads[side]:
				var point := _vertex_world(record)
				pad_points.append(point)
				local_minimum = minf(local_minimum, (point - plane).dot(normal))
			foot.pad_points = pad_points
			foot.pad_min_clearance_m = local_minimum
			pad_minimum = minf(pad_minimum, local_minimum)
			# Optional QA readback only, separate from sole/pad acceptance. These
			# weighted Calf/HorseLink vertices can reveal a bad bend despite exact
			# ankle and toe targets. No extra rays or routine mesh scan is added.
			var lower_leg_points: Array[Vector3] = []
			var lower_minimum := INF
			for record in _lower_legs[side]:
				var point := _vertex_world(record)
				lower_leg_points.append(point)
				lower_minimum = minf(lower_minimum, (point - plane).dot(normal))
			foot.lower_leg_points = lower_leg_points
			foot.lower_leg_min_clearance_m = lower_minimum
			lower_leg_minimum = minf(lower_leg_minimum, lower_minimum)
		result.feet.append(foot)
	result.bill = {"valid": true, "upper": _vertex_world(_markers.upper),
		"lower": _vertex_world(_markers.lower), "underside": _vertex_world(_markers.underside)}
	result.contact_valid = valid
	if include_pads:
		result.pad_min_clearance_m = pad_minimum
		result.lower_leg_min_clearance_m = lower_leg_minimum
	return result


func diagnostics() -> Dictionary:
	return {"mode": _mode, "reason": _reason, "calibration": _calibration.duplicate(true),
		"query_total": _query_total, "queries_this_frame": _queries_this_frame,
		"max_queries_per_frame": _max_queries_this_frame, "solves_total": _solves_total,
		"invalidations": _invalidations, "support_generation": _support_generation, "footprint_phase": _phase,
		"centre_max_age_s": CENTRE_MAX_AGE, "footprint_max_age_s": FOOTPRINT_MAX_AGE,
		"contact_tolerance_m": CONTACT_TOLERANCE_M, "footprint_match_m": FOOTPRINT_MATCH_M,
		"reach_tolerance_m": REACH_TOLERANCE_M, "last_reach_error_m": _last_reach_error}
