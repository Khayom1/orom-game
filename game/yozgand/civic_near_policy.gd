extends RefCounted
const Frusta:=preload("res://game/yozgand/view_frustum_snapshot.gd")
## One reversible residency decision per civic building, shared algorithm.
## Bounds come from the actual lightweight facade, padded for near protrusions.
## The collision tree and facade never belong to this policy.
const TURN_MARGIN_SIN := .31 # ~18 degrees past a frustum edge
const ENVELOPE_PAD_M := 1.75
const DOOR_PAD_M := 3.5
const RELEASE_DELAY_MS := 2100
const RELEASE_MIN_FRAMES := 24
var camera_sources: Callable
var viewer_position: Callable
var local_envelope: AABB
var _has_envelope := false
var _keep_until_ms := 0
var _keep_until_frame := 0

func _init(cameras: Callable, viewer: Callable) -> void:
	camera_sources = cameras
	viewer_position = viewer

func _bind(site: Node3D, far: Node3D) -> void:
	var meshes := far.find_children("*", "MeshInstance3D", true, false)
	if far is MeshInstance3D:
		meshes.push_front(far)
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null: continue
		var to_site := Transform3D.IDENTITY
		var child: Node3D = mesh
		while child != site:
			to_site = child.transform * to_site
			child = child.get_parent_node_3d()
		var box: AABB = to_site * mesh.get_aabb()
		local_envelope = local_envelope.merge(box) if _has_envelope else box
		_has_envelope = true
	if _has_envelope:
		local_envelope = local_envelope.grow(ENVELOPE_PAD_M)

func wants(site: Node3D, far: Node3D, observer: Vector3, resident: bool, pending: bool, in_m: float, out_m: float) -> bool:
	if not _has_envelope: _bind(site, far)
	var now := Time.get_ticks_msec()
	var near_limit := out_m if resident or pending else in_m
	var box := site.global_transform * local_envelope
	var center := box.get_center()
	var half := box.size * .5
	var cameras: Array = camera_sources.call()
	var viewer: Vector3 = viewer_position.call()
	var occupied := _has_envelope and viewer.is_finite() and local_envelope.grow(DOOR_PAD_M).has_point(site.to_local(viewer))
	var eligible := occupied
	var found_camera := false
	for item in cameras:
		var c := item as Camera3D
		if not is_instance_valid(c) or not c.is_inside_tree() or c.get_world_3d() != site.get_world_3d(): continue
		found_camera = true
		var eye := c.get_camera_transform().origin
		var distance := eye.distance_to(site.global_position)
		if not _has_envelope:
			eligible = eligible or distance <= near_limit
			continue
		if local_envelope.grow(DOOR_PAD_M).has_point(site.to_local(eye)):
			eligible = true
			break
		if distance > near_limit: continue
		# Transform the AABB conservatively and compare support points against
		# each outward plane. Frustum padding prevents a one-tick side-edge
		# flash; it doesn't confuse a camera pointed fully away with interest.
		var margin := 1.0 + eye.distance_to(center) * TURN_MARGIN_SIN
		if _intersects(c, center, half, margin):
			eligible = true
			break
	# No view registered yet: fail open to the previous distance policy.
	if not found_camera and observer.is_finite():
		eligible = eligible or site.global_position.distance_to(observer) <= near_limit
	if eligible:
		_keep_until_ms = now + RELEASE_DELAY_MS
		# Keep detail through both a normal glance and a few unusually slow frames.
		_keep_until_frame = Engine.get_process_frames()+RELEASE_MIN_FRAMES
		return true
	return resident and (now<_keep_until_ms or Engine.get_process_frames()<_keep_until_frame)

func _intersects(camera: Camera3D, center: Vector3, half: Vector3, margin: float) -> bool:
	for plane: Plane in Frusta.planes(camera):
		var support := plane.normal.abs().dot(half)
		if plane.distance_to(center) > support + margin:
			return false
	return true
