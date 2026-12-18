extends Node3D
## OROM one-room school. The host supplies a level ground origin and yaw;
## the open door and the approach face local +Z. Keep sibling assets together.
## Collision is authored for this building, independent of either visual LOD.

const FarModel = preload("orom_school_far.scn")
const DeskBatch = preload("school_batch_desks.gd")
const FLOOR_Y := 0.140
const NEAR_IN := 38.0
const NEAR_OUT := 46.0
const CHECK_SECONDS := 0.18
const COLUMN_X := 1.40
const DOOR_HALF_WIDTH := 0.895
# Local X/Z limits of the final 12 desk and chair meshes. A small inset
# keeps narrow rows clear for a walking capsule near the stray chair tips.
const DESKS := [
	Vector4(-4.756, 1.490, -3.621, 2.852), Vector4(-4.808, -.724, -3.684, .633),
	Vector4(-4.756, -2.837, -3.636, -1.482), Vector4(-2.478, 1.497, -1.401, 2.865),
	Vector4(-2.507, -.719, -1.407, .649), Vector4(-2.480, -2.885, -1.408, -1.523),
	Vector4(.972, 1.548, 2.093, 2.902), Vector4(.911, -.649, 2.064, .720),
	Vector4(.972, -2.897, 2.098, -1.540), Vector4(3.022, 1.519, 4.135, 2.880),
	Vector4(3.032, -.732, 4.121, .636), Vector4(2.968, -2.875, 4.088, -1.512)
]

# Store positions and weak references, never another viewport or a player node.
var _cameras: Array[WeakRef] = []
var _observer := Vector3.INF
var _near: Node3D
var _far: Node3D
var _loading := false
var _want_near := false
var _load_failed := false
var _timer := 0.0
var near_policy: RefCounted
var _body: StaticBody3D

func _ready() -> void:
	_make_physics()
	_far = FarModel.instantiate() as Node3D
	_far.name = "SchoolFar"
	add_child(_far)
	_update_observer()

func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = CHECK_SECONDS
		_update_observer()

func set_camera_sources(cameras: Array) -> void:
	_cameras.clear()
	for camera in cameras:
		if is_instance_valid(camera) and camera is Camera3D:
			_cameras.append(weakref(camera))
	if is_node_ready():
		_update_observer()

func update_for_observer(at: Vector3) -> void:
	_observer = at
	if is_node_ready():
		_update_observer()

func floor_height_at(point: Vector3) -> float:
	# World-space support only, not roofs, desk tops, or draw meshes.
	var p := to_local(point)
	if absf(p.x) <= 6.68 and absf(p.z) <= 3.68:
		return global_position.y + FLOOR_Y
	if absf(p.x) <= DOOR_HALF_WIDTH and p.z >= 3.68 and p.z <= 4.0:
		return global_position.y + FLOOR_Y
	if absf(p.x) <= 1.79 and p.z >= 4.0 and p.z <= 5.645:
		return global_position.y + FLOOR_Y
	if absf(p.x) <= 1.61 and p.z > 5.645 and p.z <= 6.31:
		return global_position.y + maxf(0.0, FLOOR_Y - (p.z - 5.63) * (.166 / .68))
	return -INF

func under_roof(point: Vector3) -> bool:
	var p := to_local(point)
	if p.y < -.35:
		return false
	var main := absf(p.x) <= 7.42 and absf(p.z) <= 4.48 and p.y <= 5.35 - absf(p.z) * (1.86 / 4.48)
	var porch := absf(p.x) <= 1.86 and p.z >= 3.98 and p.z <= 5.90 and p.y <= 4.07 - absf(p.x) * (.95 / 1.86)
	return main or porch

func _update_observer() -> void:
	if near_policy != null and is_instance_valid(_far):
		_want_near = near_policy.wants(self, _far, _observer, is_instance_valid(_near), _want_near, NEAR_IN, NEAR_OUT)
	else:
		var dist2 := global_position.distance_squared_to(_observer) if _observer.is_finite() else INF
		var active := get_viewport().get_camera_3d()
		if is_instance_valid(active):
			dist2 = minf(dist2, global_position.distance_squared_to(active.global_position))
		for camera_ref in _cameras:
			var camera := camera_ref.get_ref() as Camera3D
			if is_instance_valid(camera) and camera.is_inside_tree():
				dist2 = minf(dist2, global_position.distance_squared_to(camera.global_position))
		if dist2 <= NEAR_IN * NEAR_IN:
			_want_near = true
		elif dist2 > NEAR_OUT * NEAR_OUT:
			_want_near = false
	if not _want_near:
		if _near != null:
			_far.show()
			_near.hide()
			_near.queue_free()
			_near = null
		return
	if _near != null or _loading or _load_failed:
		return
	_loading = true
	var script := get_script() as Script
	var path := script.resource_path.get_base_dir().path_join("orom_school_near.scn")
	_request_near(get_tree(), weakref(self), path)

# The request is drained even if the village streams out before import finishes.
# The inexpensive shell stays visible until the requested model is available.
static func _request_near(tree: SceneTree, owner_ref: WeakRef, path: String) -> void:
	var model: PackedScene
	# The headless Dummy renderer has no threaded mesh storage. Keep native
	# source/PCK tests deterministic without changing normal device streaming.
	if DisplayServer.get_name()=="headless":
		model=load(path) as PackedScene
	else:
		var result := ResourceLoader.load_threaded_request(path, "PackedScene")
		if result == OK:
			while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await tree.process_frame
			model = ResourceLoader.load_threaded_get(path) as PackedScene
	var site: Variant = owner_ref.get_ref()
	if is_instance_valid(site) and site.is_inside_tree() and not site.is_queued_for_deletion():
		site._finish_near(model)

func _finish_near(model: PackedScene) -> void:
	_loading = false
	if model == null:
		_load_failed = true
		push_warning("School close model unavailable; retaining the distant exterior.")
		return
	if near_policy != null and is_instance_valid(_far):
		_want_near = near_policy.wants(self, _far, _observer, false, _want_near, NEAR_IN, NEAR_OUT)
	if not _want_near:
		return
	_near = model.instantiate() as Node3D
	_near.name = "SchoolNear"
	add_child(_near)
	DeskBatch.pack(_near)
	_far.hide()

func _box(label: String, center: Vector3, size: Vector3, angles := Vector3.ZERO) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var proxy := CollisionShape3D.new()
	proxy.name = label
	proxy.shape = shape
	proxy.position = center
	proxy.rotation = angles
	_body.add_child(proxy)

func _make_physics() -> void:
	_body = StaticBody3D.new()
	_body.name = "SchoolCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	_box("Floor", Vector3(0, 0, -.03), Vector3(13.99, FLOOR_Y * 2.0, 8.06))
	_box("Ceiling", Vector3(0, 3.47, 0), Vector3(14.0, .10, 8.0))
	_box("BackWall", Vector3(0, 1.75, -3.84), Vector3(14.0, 3.50, .32))
	_box("Lintel", Vector3(0, 3.01, 3.84), Vector3(1.81, .98, .34))
	_box("CoveredEntry", Vector3(0, 2.83, 4.90), Vector3(3.60, .44, 1.82))
	_box("Porch", Vector3(0, 0, 4.82), Vector3(3.58, FLOOR_Y * 2.0, 1.65))
	# Two visible, shallow stone steps share one walkable collision slope.
	# Its ends penetrate the flat terrain and the top paver by a few cm.
	var run := .68
	var rise := .166
	var pitch := atan2(rise, run)
	var middle := Vector3(0, FLOOR_Y - rise * .5, 5.63 + run * .5)
	_box("StepSlope", middle - Vector3.UP.rotated(Vector3.RIGHT, pitch) * .052,
		Vector3(3.22, .104, Vector2(run, rise).length()), Vector3(pitch, 0, 0))
	for sign_i in [-1, 1]:
		var side := float(sign_i)
		var suffix := "L" if side < 0.0 else "R"
		_box("EndWall" + suffix, Vector3(side * 6.84, 1.75, 0), Vector3(.32, 3.50, 7.36))
		_box("Front" + suffix, Vector3(side * (7.0 + DOOR_HALF_WIDTH) * .5, 1.75, 3.84),
			Vector3(7.0 - DOOR_HALF_WIDTH, 3.50, .32))
		_box("OpenLeaf" + suffix, Vector3(side * 1.052, 1.32, 4.462),
			Vector3(.099, 2.36, .912), Vector3(0, side * deg_to_rad(16.0), 0))
		_box("Column" + suffix, Vector3(side * COLUMN_X, 1.38, 5.37), Vector3(.34, 2.48, .34))
		_box("Roof" + suffix, Vector3(0, 4.40, side * 2.24),
			Vector3(14.83, .105, Vector2(4.48, 1.86).length()), Vector3(side * atan2(1.86, 4.48), 0, 0))
		for end_i in [-1, 1]:
			_box("Heater" + suffix + ("A" if end_i < 0 else "B"), Vector3(5.20 * side, .55, float(end_i) * 3.59),
				Vector3(1.12, .49, .18))
	_box("WaitingBench", Vector3(-5.11, .398, 4.50), Vector3(1.94, .81, .47))
	_box("Bookcase", Vector3(-6.44, .982, 0), Vector3(.43, 1.685, 1.34))
	_box("TeacherDesk", Vector3(5.15, .525, -1.86), Vector3(.74, .77, 1.66))
	_box("TeacherChair", Vector3(5.87, .52, -1.817), Vector3(.45, .76, .46))
	for i in DESKS.size():
		var d: Vector4 = DESKS[i]
		_box("DeskPair%02d" % (i + 1), Vector3((d.x + d.z) * .5, .52, (d.y + d.w) * .5),
			Vector3(d.z - d.x - .024, .76, d.w - d.y - .024))
