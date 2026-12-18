extends Node3D
## OROM Chashmasor hospital. The host supplies a level origin and yaw.
## Local +Z faces the valley; the door, lobby, exam room and ward stay open.
## The collision body does not depend on either visual mesh or LOD residency.

const FarModel = preload("hospital_far.scn")
const FLOOR_Y := .18
const DOOR_HALF := 1.05
const LANDING_END := 5.80
const TOE := 7.80
const SLOPE := FLOOR_Y / (TOE - LANDING_END)
# Tolerate a fraction of a millimetre of world-to-local conversion error.
const EDGE_EPS := .00025
const NEAR_IN := 35.0
const NEAR_OUT := 44.0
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
	_far.name = "HospitalFar"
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
	# World-space walking support. Furniture and roofs use actual contacts.
	var p := to_local(point)
	var x := absf(p.x) - EDGE_EPS
	if x <= 7.68 and absf(p.z) <= 4.38 + EDGE_EPS:
		return global_position.y + FLOOR_Y
	if x <= DOOR_HALF and p.z >= 4.38 - EDGE_EPS and p.z <= 4.70 + EDGE_EPS:
		return global_position.y + FLOOR_Y
	if x <= 2.25 and p.z >= 4.70 - EDGE_EPS and p.z <= LANDING_END + EDGE_EPS:
		return global_position.y + FLOOR_Y
	if x <= 1.10 and p.z > LANDING_END and p.z <= TOE + EDGE_EPS:
		return global_position.y + maxf(0.0, (TOE - p.z) * SLOPE)
	return -INF

func under_roof(point: Vector3) -> bool:
	var p := to_local(point)
	if p.y < -.35:
		return false
	var x := absf(p.x)
	# Two long slopes meet the hipped ends at the 8.10 m ridge.
	var fall := maxf(absf(p.z) / 5.15, (x - 4.05) / 4.41)
	var main := fall <= 1.0 and p.y <= 5.05 - 1.64 * fall
	var porch := x <= 2.48 and p.z >= 4.70 and p.z <= 6.23 and p.y <= 3.369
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
	var path := script.resource_path.get_base_dir().path_join("hospital_near.scn")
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
		push_warning("Hospital close model unavailable; retaining the distant exterior.")
		return
	if near_policy != null and is_instance_valid(_far):
		_want_near = near_policy.wants(self, _far, _observer, false, _want_near, NEAR_IN, NEAR_OUT)
	if not _want_near:
		return
	_near = model.instantiate() as Node3D
	_near.name = "HospitalNear"
	add_child(_near)
	_far.hide()

func _shape(label: String, shape: Shape3D, center: Vector3, angles := Vector3.ZERO) -> void:
	var proxy := CollisionShape3D.new()
	proxy.name = label
	proxy.shape = shape
	proxy.position = center
	proxy.rotation = angles
	_body.add_child(proxy)

func _box(label: String, center: Vector3, size: Vector3, angles := Vector3.ZERO) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_shape(label, shape, center, angles)

func _make_physics() -> void:
	_body = StaticBody3D.new()
	_body.name = "HospitalCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	_box("Floor", Vector3(0, .05, 0), Vector3(16, .26, 9.40))
	_box("Ceiling", Vector3(0, 3.30, 0), Vector3(16, .10, 9.40))
	_box("BackWall", Vector3(0, 1.675, -4.54), Vector3(16, 3.35, .32))
	_box("Lintel", Vector3(0, 2.92, 4.54), Vector3(DOOR_HALF * 2.0, .86, .32))
	# One small convex hull follows all four roof planes, not a draw-mesh collider.
	var hip := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for x in [-8.46, 8.46]:
		for z in [-5.15, 5.15]:
			points.append(Vector3(x, 3.276, z))
			points.append(Vector3(x, 3.41, z))
	points.append(Vector3(-4.05, 5.05, 0))
	points.append(Vector3(4.05, 5.05, 0))
	hip.points = points
	_shape("HipRoof", hip, Vector3.ZERO)
	_box("Canopy", Vector3(0, 3.096, 5.465), Vector3(4.96, .546, 1.53))
	_box("Sign", Vector3(0, 3.925, 6.01), Vector3(4.68, .891, .21))
	_box("ProjectingSign", Vector3(4.77, 2.57, 5.101), Vector3(.11, .525, .521))
	_box("NoticeBoard", Vector3(-4.765, 1.804, 4.77), Vector3(.87, .89, .136))
	_box("Landing", Vector3(0, .05, 5.25), Vector3(4.50, .26, 1.10))
	# Continue the 9% ramp a few centimetres beneath the terrain to avoid
	# a vertical lip. The top plane meets the landing exactly at z=5.80.
	var pitch := atan(SLOPE)
	var run := TOE - LANDING_END + .12
	var middle := Vector3(0, FLOOR_Y - run * SLOPE * .5, LANDING_END + run * .5)
	_box("Ramp", middle - Vector3.UP.rotated(Vector3.RIGHT, pitch) * .06,
		Vector3(2.20, .12, run / cos(pitch)), Vector3(pitch, 0, 0))
	for side_i in [-1, 1]:
		var side := float(side_i)
		var suffix := "L" if side < 0.0 else "R"
		# Glazing blocks passage just like the solid wall below each window.
		_box("SideWall" + suffix, Vector3(side * 7.84, 1.675, 0), Vector3(.32, 3.35, 8.76))
		_box("Front" + suffix, Vector3(side * (8.0 + DOOR_HALF) * .5, 1.675, 4.54),
			Vector3(8.0 - DOOR_HALF, 3.35, .32))
		_box("OpenLeaf" + suffix, Vector3(side * 1.23064, 1.333, 5.294),
			Vector3(.088, 2.29, 1.08), Vector3(0, side * deg_to_rad(14.0), 0))
		_box("Column" + suffix, Vector3(side * 2.02, 1.505, 5.60), Vector3(.30, 2.65, .30))
		_box("Rail" + suffix, Vector3(side * 1.16, .556, 6.79),
			Vector3(.072, .936, 1.88 / cos(pitch)), Vector3(pitch, 0, 0))
		_box("DrainFront" + suffix, Vector3(side * 7.64, 1.494, 4.81), Vector3(.12, 2.79, .13))
		_box("DrainBack" + suffix, Vector3(side * 7.64, 1.494, -4.81), Vector3(.12, 2.79, .13))
		_box("Condenser" + suffix, Vector3(side * 4.10, 2.607, -4.84), Vector3(.84, .528, .28))
		_box("LobbyWall" + suffix, Vector3(side * 5.19, 1.715, .15), Vector3(4.98, 3.07, .15))
		_box("RoomLintel" + suffix, Vector3(side * 1.85, 2.91, .15), Vector3(1.70, .68, .15))
	_box("LobbyCenter", Vector3(0, 1.715, .15), Vector3(2, 3.07, .15))
	_box("RoomDivider", Vector3(0, 1.715, -2.115), Vector3(.14, 3.07, 4.53))
	_furniture()

# Local X/Z rectangles and heights relative to the finished floor.
func _fixture(label: String, x0: float, x1: float, z0: float, z1: float, top: float, base := 0.0) -> void:
	_box(label, Vector3((x0 + x1) * .5, FLOOR_Y + (top + base) * .5, (z0 + z1) * .5),
		Vector3(x1 - x0, top - base, z1 - z0))

# Seating groups share one pan and a separate canted backrest so the
# camera and the top of the cushion are not blocked by a full-height box.
func _seating(label: String, x: float, z: float, width: float, face: float) -> void:
	_box(label, Vector3(x, FLOOR_Y + .25275, z + face * .034), Vector3(width, .5055, .475))
	_box(label + "Back", Vector3(x, FLOOR_Y + .7305, z - face * .2284),
		Vector3(width, .371, .054), Vector3(-face * atan(.264), 0, 0))

func _furniture() -> void:
	_fixture("ReceptionDesk", -6.302, -4.24, 1.65, 2.467, 1.08)
	_fixture("LowDesk", -4.24, -3.184, 1.67, 2.45, .79)
	_seating("Stool", -5.244, 1.224, .568, 1)
	_fixture("Storage", -6.797, -3.443, .265, .741, .84)
	_fixture("Planter", -7.43, -6.93, 3.63, 4.13, .42)
	_seating("WaitingA", 4.885, .698, 3.55, 1)
	_seating("WaitingB", 5.575, 3.859, 2.84, -1)
	_fixture("Dispenser", 7.034, 7.466, .436, .894, 1.35)
	_fixture("MagazineTable", 3.155, 3.885, 3.561, 4.153, .48)
	for i in 3:
		var x := 1.45 + i * 2.40
		var id := str(i + 1)
		_fixture("Bed" + id, x - .533, x + .533, -4.06, -1.87, .71)
		_fixture("Footboard" + id, x - .494, x + .494, -1.96, -1.87, .91, .71)
		_fixture("Headboard" + id, x - .494, x + .494, -4.06, -3.97, 1.02, .71)
		_fixture("Bedside" + id, x + .62, x + 1.06, -3.986, -3.484, .77)
		if i < 2:
			var extent := .626 if i == 0 else .53
			_fixture("Curtain" + id, x + 1.136, x + 1.264, -3.615 - extent, -3.615 + extent, 2.72, .30)
	_fixture("ExamCouch", -6.966, -4.873, -3.925, -3.095, .778)
	_fixture("ExamDesk", -4.135, -2.665, -2.844, -2.108, .78)
	_seating("ExamChair", -3.41, -3.239, .568, 1)
	_seating("PatientChair", -3.41, -1.488, .568, -1)
	_fixture("Linen", -6.673, -4.559, -.146, .075, 2.353, 1.18)
	_fixture("Sink", -7.603, -7.035, -1.784, -.336, .85)
	_fixture("Locker", -.966, -.17, -4.292, -3.548, 2.17)
