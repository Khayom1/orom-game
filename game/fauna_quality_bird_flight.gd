extends RefCounted
## A flight sampler and bounded body/head query, with no clock, AI or authority.
## The caller owns elapsed time, goals, arrival, replanning and replica policy.
## Queries use the real physics space; they do not move or register a body.
## Godot cast_motion ignores initial overlap and has no angular sweep:
## https://docs.godotengine.org/en/4.6/classes/class_physicsdirectspacestate3d.html
## https://docs.godotengine.org/en/4.6/classes/class_capsuleshape3d.html

const COLLISION_MASK: int = 1 | 2 | 4 | 8 | 16
const MAX_SWEEPS: int = 2
const MAX_OVERLAPS: int = 4
const MAX_CONTACT_QUERIES: int = 1
const QUERY_MARGIN: float = 0.001
const MODEL_SHA256: String = "7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947"
# Segment endpoints are hemisphere centres, in the authored bird-root frame.
# This union encloses all 625 pinned rest vertices with no leg-bone influence,
# including folded wings, tail, neck, head and bill. The closest rest vertex
# is 0.0005927 m inside. The 215 leg-influenced vertices are NOT the envelope.
# Rest mesh is ~.060 x .139 x .246 m; conservative capsule width is .082 m.
# Animated toes and feather excursions require separate contact/pose checks.
const BODY_A: Vector3 = Vector3(0.0, 0.043, 0.135)
const BODY_B: Vector3 = Vector3(0.0, 0.058, -0.016)
const BODY_RADIUS: float = 0.041
const HEAD_A: Vector3 = Vector3(0.0, 0.085, -0.028)
const HEAD_B: Vector3 = Vector3(0.0, 0.117, -0.068)
const HEAD_RADIUS: float = 0.034

var _shapes: Array[CapsuleShape3D] = []
var _yaw_shapes: Array[BoxShape3D] = []
var _queries: Array[PhysicsShapeQueryParameters3D] = []
var _local: Array[Transform3D] = []
var _starts: Array[Vector3] = []
var _ends: Array[Vector3] = []
var _radii: Array[float] = [BODY_RADIUS, HEAD_RADIUS]
var _lengths: Array[float] = []
var _root_radii: Array[float] = []
var _padding: Array[float] = [-1.0, -1.0]

func _init() -> void:
	_add_capsule(BODY_A, BODY_B, BODY_RADIUS)
	_add_capsule(HEAD_A, HEAD_B, HEAD_RADIUS)

func _add_capsule(a: Vector3, b: Vector3, radius: float) -> void:
	var axis: Vector3 = (b - a).normalized()
	# Both calibrated segments lie in YZ, so this is a proper orthonormal basis.
	_local.append(Transform3D(Basis(Vector3.RIGHT, axis, Vector3.RIGHT.cross(axis)), (a + b) * 0.5))
	_starts.append(a); _ends.append(b)
	_lengths.append(a.distance_to(b))
	_root_radii.append(maxf(a.length(), b.length()) + radius)
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape # Hold the resource; never create/free a RID per step.
	query.collision_mask = COLLISION_MASK
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.margin = QUERY_MARGIN
	_shapes.append(shape)
	_yaw_shapes.append(BoxShape3D.new())
	_queries.append(query)

static func sample(start: Vector3, finish: Vector3, elapsed: float, duration: float, height: float) -> Dictionary:
	var result: Dictionary = {"valid": false, "reason": "invalid_curve", "position": start if start.is_finite() else Vector3.ZERO,
		"velocity": Vector3.ZERO, "acceleration": Vector3.ZERO, "tangent": Vector3.ZERO, "progress": 0.0, "phase": "invalid"}
	if not start.is_finite() or not finish.is_finite() or not is_finite(elapsed) or not is_finite(duration) or not is_finite(height) or duration <= 0.0 or height < 0.0:
		return result
	var u: float = clampf(elapsed / duration, 0.0, 1.0)
	result.progress = u
	if elapsed <= 0.0 or elapsed >= duration:
		result.valid = true
		result.reason = "endpoint"
		result.position = start if elapsed <= 0.0 else finish
		result.phase = "takeoff" if elapsed <= 0.0 else "arrived"
		return result
	# Quintic chord plus a C2 arch. Both first and second derivatives vanish
	# at either endpoint; the arch reaches exactly height at u=.5. Unlike the
	# old sin(PI*u), takeoff/landing have no instantaneous vertical speed jump.
	var u2: float = u * u
	var u3: float = u2 * u
	var ease: float = u3 * (10.0 + u * (-15.0 + 6.0 * u))
	var ease_d: float = 30.0 * u2 * (u - 1.0) * (u - 1.0)
	var ease_dd: float = 60.0 * u * (2.0 * u2 - 3.0 * u + 1.0)
	var v: float = 2.0 * u - 1.0
	var v2: float = v * v
	var v3: float = v2 * v
	var arch_base: float = 1.0 - v2 * v2
	var arch: float = arch_base * arch_base * arch_base
	var arch_d: float = -24.0 * v3 * arch_base * arch_base
	var arch_dd: float = -144.0 * v2 * arch_base * arch_base + 384.0 * v3 * v3 * arch_base
	var chord: Vector3 = finish - start
	var position: Vector3 = start + chord * ease + Vector3.UP * height * arch
	var velocity: Vector3 = (chord * ease_d + Vector3.UP * height * arch_d) / duration
	var acceleration: Vector3 = (chord * ease_dd + Vector3.UP * height * arch_dd) / (duration * duration)
	if not position.is_finite() or not velocity.is_finite() or not acceleration.is_finite() or not is_finite(velocity.length_squared()):
		result.reason = "nonfinite_curve"
		return result
	result.valid = true
	result.reason = "curve"
	result.position = position
	result.velocity = velocity
	result.acceleration = acceleration
	result.tangent = velocity.normalized() if velocity.length_squared() > 0.0 else Vector3.ZERO
	result.phase = "takeoff" if u < 0.18 else ("climb" if u < 0.44 else ("cruise" if u < 0.56 else ("descent" if u < 0.82 else "landing")))
	return result

static func _rigid_finite(value: Transform3D) -> bool:
	var b: Basis = value.basis
	return value.origin.is_finite() and b.is_finite() and absf(b.x.length_squared() - 1.0) < 0.0001 and absf(b.y.length_squared() - 1.0) < 0.0001 and absf(b.z.length_squared() - 1.0) < 0.0001 and absf(b.x.dot(b.y)) < 0.0001 and absf(b.x.dot(b.z)) < 0.0001 and absf(b.y.dot(b.z)) < 0.0001 and b.determinant() > 0.9998

func _prepare(index: int, root_transform: Transform3D, motion: Vector3, exclude: Array[RID], padding: float) -> PhysicsShapeQueryParameters3D:
	if _padding[index] != padding:
		# Increasing full height by 2*padding preserves the capsule's segment.
		_shapes[index].height = _lengths[index] + 2.0 * (_radii[index] + padding)
		_shapes[index].radius = _radii[index] + padding
		_padding[index] = padding
	var query: PhysicsShapeQueryParameters3D = _queries[index]
	query.shape = _shapes[index]
	query.transform = root_transform * _local[index]
	query.motion = motion
	query.exclude = exclude
	return query

func _prepare_yaw(index: int, root_transform: Transform3D, motion: Vector3, exclude: Array[RID], padding: float) -> PhysicsShapeQueryParameters3D:
	# Upright yaw rotates the capsule's two sphere centres horizontally. Each
	# centre stays within its yaw chord bound; the spheres themselves are
	# rotationally symmetric. This box encloses the whole capsule and turn,
	# without the artificial downward expansion of a spherical rotation pad.
	var a: Vector3 = root_transform.basis * _starts[index]
	var b: Vector3 = root_transform.basis * _ends[index]
	var size: Vector3 = (b - a).abs() + Vector3.ONE * (2.0 * _radii[index]) + Vector3(padding, 0.0, padding) * 2.0
	if _yaw_shapes[index].size != size: _yaw_shapes[index].size = size
	var query: PhysicsShapeQueryParameters3D = _queries[index]
	query.shape = _yaw_shapes[index]
	query.transform = Transform3D(Basis.IDENTITY, root_transform.origin + (a + b) * 0.5)
	query.motion = motion
	query.exclude = exclude
	return query

func _motion_query(index: int, root_transform: Transform3D, motion: Vector3, exclude: Array[RID], padding: float, yaw_box: bool) -> PhysicsShapeQueryParameters3D:
	return _prepare_yaw(index, root_transform, motion, exclude, padding) if yaw_box else _prepare(index, root_transform, motion, exclude, padding)

static func _blocker(hit: Dictionary) -> Dictionary:
	# IDs/RIDs are observations, not retained Node references or scene authority.
	var value: Dictionary = {"rid": hit.get("rid", RID()), "collider_id": int(hit.get("collider_id", 0)), "shape": int(hit.get("shape", -1))}
	if hit.has("point") and (hit.point as Vector3).is_finite(): value.point = hit.point
	if hit.has("normal") and (hit.normal as Vector3).is_finite(): value.normal = hit.normal
	return value

func sweep(space: PhysicsDirectSpaceState3D, from: Transform3D, wanted: Transform3D, exclude: Array[RID] = []) -> Dictionary:
	var held: Transform3D = from if _rigid_finite(from) else Transform3D.IDENTITY
	var counts: Dictionary = {"overlap": 0, "cast_motion": 0, "contact": 0, "total": 0}
	var result: Dictionary = {"valid": false, "blocked": true, "reason": "invalid_transform", "accepted_transform": held,
		"position": held.origin, "fraction": 0.0, "motion_tangent": Vector3.ZERO, "blocker": {}, "blocker_known": false,
		"initial_overlap": false, "rotation_deferred": false, "rotation_deferred_reason": "", "rotation_radians": 0.0,
		"rotation_envelope": "capsule", "angular_padding_m": [0.0, 0.0], "angular_padding_axes": "xyz",
		"collision_mask": COLLISION_MASK, "queries": counts}
	if space == null or not _rigid_finite(from) or not _rigid_finite(wanted): return result
	var motion: Vector3 = wanted.origin - from.origin
	if not motion.is_finite() or not is_finite(motion.length_squared()): return result
	result.valid = true
	# A motion cast deliberately ignores pre-existing overlap in Godot. Check
	# both actual starting capsules first; an overlap holds without teleporting.
	for index in 2:
		var query: PhysicsShapeQueryParameters3D = _prepare(index, from, Vector3.ZERO, exclude, 0.0)
		var hits: Array[Dictionary] = space.intersect_shape(query, 1)
		counts.overlap += 1; counts.total += 1
		if not hits.is_empty():
			result.reason = "initial_overlap"
			result.initial_overlap = true
			result.blocker = _blocker(hits[0]); result.blocker_known = true
			return result
	var qa: Quaternion = from.basis.get_rotation_quaternion().normalized()
	var qb: Quaternion = wanted.basis.get_rotation_quaternion().normalized()
	var relative: Quaternion = (qa.inverse() * qb).normalized()
	# atan2 retains tiny turns that a rounded quaternion dot/acos can erase.
	var angle: float = 2.0 * atan2(Vector3(relative.x, relative.y, relative.z).length(), absf(relative.w))
	result.rotation_radians = angle
	var pads: Array[float] = [0.0, 0.0]
	# Exact upright bases, not a tolerance that silently permits pitch/roll.
	var yaw_box: bool = angle > 0.0 and from.basis.y == Vector3.UP and wanted.basis.y == Vector3.UP
	if yaw_box:
		result.rotation_envelope = "yaw_box"
		result.angular_padding_axes = "xz"
	if angle > 0.0:
		# Every point at root radius R moves at most 2*R*sin(angle/2) during
		# shortest-path rotation. Inflating the start-oriented capsule by that
		# ball encloses its complete rotated path, not merely the two endpoints.
		for index in 2:
			var radius: float = maxf(Vector2(_starts[index].x, _starts[index].z).length(), Vector2(_ends[index].x, _ends[index].z).length()) if yaw_box else _root_radii[index]
			pads[index] = 2.0 * radius * sin(angle * 0.5)
			var query: PhysicsShapeQueryParameters3D = _motion_query(index, from, Vector3.ZERO, exclude, pads[index], yaw_box)
			var hits: Array[Dictionary] = space.intersect_shape(query, 1)
			counts.overlap += 1; counts.total += 1
			if not hits.is_empty():
				# Isotropic padding can reach the floor before the true body does.
				# Hold rotation and test translation normally; this is not an
				# unchecked angular move or an extra retry of the motion casts.
				result.rotation_deferred = true
				result.rotation_deferred_reason = "conservative_yaw_envelope_overlap" if yaw_box else "conservative_angular_envelope_overlap"
				pads = [0.0, 0.0]
				yaw_box = false
				result.rotation_envelope = "capsule_rotation_held"
				break
	result.angular_padding_m = pads.duplicate()
	var fraction: float = 1.0
	var unsafe_fraction: float = 1.0
	var limiting: int = -1
	if motion != Vector3.ZERO:
		for index in 2:
			var query: PhysicsShapeQueryParameters3D = _motion_query(index, from, motion, exclude, pads[index], yaw_box)
			var cast: PackedFloat32Array = space.cast_motion(query)
			counts.cast_motion += 1; counts.total += 1
			if cast.size() != 2 or not is_finite(cast[0]) or not is_finite(cast[1]) or cast[0] < 0.0 or cast[0] > 1.0 or cast[1] < cast[0] or cast[1] > 1.0:
				result.valid = false; result.reason = "invalid_cast"; return result
			if float(cast[0]) < fraction:
				fraction = float(cast[0]); unsafe_fraction = float(cast[1]); limiting = index
	var accepted_basis: Basis = from.basis if result.rotation_deferred else from.basis.slerp(wanted.basis, fraction)
	var accepted: Transform3D = Transform3D(accepted_basis, from.origin + motion * fraction)
	result.accepted_transform = accepted
	result.position = accepted.origin
	result.fraction = fraction # Translation fraction; see rotation_deferred.
	result.motion_tangent = motion.normalized() if fraction > 0.0 and motion != Vector3.ZERO else Vector3.ZERO
	result.blocked = limiting >= 0
	result.reason = "blocked" if result.blocked else ("rotation_deferred" if result.rotation_deferred else "clear")
	if limiting >= 0:
		# One best-effort contact query at the native unsafe fraction. A tiny
		# additional probe locates the limiting solid, never the accepted pose.
		# Empty info remains honestly unknown; it never authorizes more travel.
		var probe_fraction: float = minf(1.0, unsafe_fraction + 0.0001 / motion.length())
		var probe: Transform3D = Transform3D(from.basis, from.origin + motion * probe_fraction)
		var query: PhysicsShapeQueryParameters3D = _motion_query(limiting, probe, Vector3.ZERO, exclude, pads[limiting], yaw_box)
		var hit: Dictionary = space.get_rest_info(query)
		counts.contact += 1; counts.total += 1
		if not hit.is_empty():
			result.blocker = _blocker(hit); result.blocker_known = true
	return result

func envelope_metadata() -> Dictionary:
	return {"model_sha256": MODEL_SHA256, "body_segment": [BODY_A, BODY_B], "body_radius_m": BODY_RADIUS,
		"head_segment": [HEAD_A, HEAD_B], "head_radius_m": HEAD_RADIUS, "rest_vertices_enclosed": 625,
		"leg_influenced_vertices_excluded": 215, "animated_feather_enclosure_proven": false,
		"margin_m": QUERY_MARGIN, "collision_mask": COLLISION_MASK, "maximum_sweeps": MAX_SWEEPS,
		"maximum_overlap_queries": MAX_OVERLAPS, "maximum_contact_queries": MAX_CONTACT_QUERIES}
