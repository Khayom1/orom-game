extends Node3D
## Chashmasor public reception. The host sets a level origin and yaw.
## Entry faces local +Z. Visual streaming never swaps or rebuilds physics.

const FarModel = preload("reception_far.scn")
const FLOOR_Y := .24
const DOOR_HALF := .84
const LANDING_END := 4.68
const TOE := 7.92
const SLOPE := FLOOR_Y / (TOE - LANDING_END)
# A local/world round trip at this latitude can move a boundary by a fraction of a millimeter.
const EDGE_EPS := .00025
const NEAR_IN := 34.0
const NEAR_OUT := 42.0
const CHECK_SECONDS := .18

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
	_far.name = "ReceptionFar"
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
	# World-space walking surfaces; outside them the terrain remains authoritative.
	var p := to_local(point)
	var x := absf(p.x) - EDGE_EPS
	if (x <= 4.05 and absf(p.z) <= 2.83 + EDGE_EPS) or (x <= DOOR_HALF and p.z >= 2.83 and p.z <= 3.10):
		return global_position.y + FLOOR_Y
	if x <= 1.90 and p.z >= 3.10 - EDGE_EPS and p.z <= LANDING_END + EDGE_EPS:
		return global_position.y + FLOOR_Y
	if x <= .862 and p.z > LANDING_END and p.z <= TOE + EDGE_EPS:
		return global_position.y + maxf(0.0, (TOE - p.z) * SLOPE)
	return -INF

func under_roof(point: Vector3) -> bool:
	var p := to_local(point)
	if p.y < -.35:
		return false
	var x := absf(p.x)
	var main := x <= 4.52 and absf(p.z) <= 3.52 and p.y <= 4.02 - x * (.83 / 4.52)
	var porch := x <= 1.90 and p.z >= 3.10 and p.z <= 4.86 and p.y <= 3.05 - (p.z - 3.10) * (.23 / 1.76)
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
	var path := script.resource_path.get_base_dir().path_join("reception_near.scn")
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
		push_warning("Reception close model unavailable; retaining the distant exterior.")
		return
	if near_policy != null and is_instance_valid(_far):
		_want_near = near_policy.wants(self, _far, _observer, false, _want_near, NEAR_IN, NEAR_OUT)
	if not _want_near:
		return
	_near = model.instantiate() as Node3D
	_near.name = "ReceptionNear"
	add_child(_near)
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
	_body.name = "ReceptionCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	_box("Floor", Vector3(0, .08, 0), Vector3(8.64, .32, 6.20))
	_box("Ceiling", Vector3(0, 3.092, 0), Vector3(8.475, .084, 6.124))
	_box("BackWall", Vector3(0, 1.59, -2.965), Vector3(8.64, 3.18, .27))
	_box("Lintel", Vector3(0, 2.84, 2.965), Vector3(DOOR_HALF * 2.0, .68, .27))
	_box("Canopy", Vector3(0, 2.80, 3.98), Vector3(3.80, .27, 1.78),
		Vector3(atan2(.23, 1.76), 0, 0))
	_box("Landing", Vector3(0, .08, 3.89), Vector3(3.80, .32, 1.58))
	# Continuous 24 cm rise over 3.24 m. Extend only the buried end under
	# terrain so the foot of the ramp never presents a vertical collision lip.
	var pitch := atan(SLOPE)
	var run := TOE - LANDING_END + .12
	var middle := Vector3(0, FLOOR_Y - run * SLOPE * .5, LANDING_END + run * .5)
	_box("Ramp", middle - Vector3.UP.rotated(Vector3.RIGHT, pitch) * .06,
		Vector3(1.734, .12, run / cos(pitch)), Vector3(pitch, 0, 0))
	for sign_i in [-1, 1]:
		var side := float(sign_i)
		var suffix := "L" if side < 0.0 else "R"
		# Glazed windows block walking just like the surrounding masonry.
		_box("SideWall" + suffix, Vector3(side * 4.185, 1.59, 0), Vector3(.27, 3.18, 5.66))
		_box("Front" + suffix, Vector3(side * (4.32 + DOOR_HALF) * .5, 1.59, 2.965),
			Vector3(4.32 - DOOR_HALF, 3.18, .27))
		_box("OpenLeaf" + suffix, Vector3(side * .969, 1.368, 3.579),
			Vector3(.09, 2.242, .862), Vector3(0, side * deg_to_rad(12.0), 0))
		_box("Column" + suffix, Vector3(side * 1.53, 1.38, 4.45), Vector3(.34, 2.28, .34))
		_box("Rail" + suffix, Vector3(side * .924, .59, 6.30),
			Vector3(.124, .96, 3.24 / cos(pitch)), Vector3(pitch, 0, 0))
		_box("Roof" + suffix, Vector3(side * 2.26, 3.53, 0),
			Vector3(Vector2(4.52, .83).length(), .15, 7.04), Vector3(0, 0, -side * atan2(.83, 4.52)))
	# Separate seats and backrests leave the actual cushion tops usable.
	_box("OutsideBench", Vector3(2.974, .226, 3.645), Vector3(1.75, .452, .46), Vector3(0, -.013, 0))
	_box("OutsideBack", Vector3(2.974, .655, 3.459), Vector3(1.75, .41, .053), Vector3(-.135, -.013, 0))
	_box("Counter", Vector3(-.55, .785, -.75), Vector3(2.846, 1.09, .475))
	_box("WritingDesk", Vector3(-.55, .62, -1.16), Vector3(2.694, .76, .583))
	_box("LowerCounter", Vector3(1.478, .628, -.974), Vector3(1.331, .776, .874))
	_box("WaitingSeats", Vector3(3.662, .476, .57), Vector3(.48, .472, 2.38))
	_box("WaitingBack", Vector3(3.851, .918, .57), Vector3(.046, .424, 2.373), Vector3(0, 0, -atan(.19)))
	_box("Chair", Vector3(-.62, .4675, -1.874), Vector3(.526, .455, .478), Vector3(0, -.18, 0))
	_box("ChairBack", Vector3(-.5785, .9315, -2.102), Vector3(.492, .473, .065), Vector3(0, -.18, 0))
	_box("Sideboard", Vector3(-2.91, .622, -2.55), Vector3(1.449, .764, .49))
	_box("PlanterL", Vector3(-3.471, .46, -.342), Vector3(.48, .44, .48))
	_box("PlanterR", Vector3(3.177, .50, -2.193), Vector3(.56, .52, .56))
	_box("RadiatorFront", Vector3(2.52, .62, 2.73), Vector3(1.27, .48, .20))
	_box("RadiatorSide", Vector3(-3.95, .62, 1.43), Vector3(.20, .48, 1.27))
