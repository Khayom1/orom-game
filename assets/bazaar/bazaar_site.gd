extends Node3D
## Chashmasor's open bazaar. The host supplies the level terrain and yaw.
## Both pedestrian axes stay clear. The +Z gate faces the civic square.
## Independent physical proxies never change with the stock camera or LOD.

const FarModel = preload("bazaar_far.glb")
const NEAR_IN := 38.0
const NEAR_OUT := 49.0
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
	_far.name = "BazaarFar"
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
	# No extra step/portal sensor, the town's own flat surface is authoritative.
	var p := to_local(point)
	return global_position.y if absf(p.x) <= 11.0 and absf(p.z) <= 8.0 else -INF

func under_roof(point: Vector3) -> bool:
	var p := to_local(point)
	var x := absf(p.x)
	var z := absf(p.z)
	if p.y < -.35:
		return false
	if x <= 2.50 and p.z >= 1.49 and p.z <= 6.87:
		return p.y <= 4.81
	if x <= 2.50 and p.z >= -6.61 and p.z <= -1.49:
		return p.y <= 3.55
	var slope := maxf(absf(z - 4.0), absf(x - 6.0) - 1.78)
	return x >= 1.77 and x <= 10.23 and z >= 1.55 and z <= 6.45 and p.y <= 4.09 - .41 * slope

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
	var path := script.resource_path.get_base_dir().path_join("bazaar_near.glb")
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
		push_warning("Bazaar close model unavailable; retaining the distant exterior.")
		return
	if near_policy != null and is_instance_valid(_far):
		_want_near = near_policy.wants(self, _far, _observer, false, _want_near, NEAR_IN, NEAR_OUT)
	if not _want_near:
		return
	_near = model.instantiate() as Node3D
	_near.name = "BazaarNear"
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
	_body.name = "BazaarCollision"
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	# Two rows back onto a shared display partition on each island.
	# The space behind the counters is open at the gables.
	for east in [-1.0, 1.0]:
		var s := float(east)
		for north in [-1.0, 1.0]:
			var t := float(north)
			var id := ("E" if s > 0 else "W") + ("N" if t > 0 else "S")
			var roof := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for i in [-1.0, 1.0]:
				for k in [-1.0, 1.0]:
					points.append(Vector3(6.0 * s + 4.23 * float(i), 2.88, 4.0 * t + 2.45 * float(k)))
					points.append(Vector3(6.0 * s + 4.23 * float(i), 3.08, 4.0 * t + 2.45 * float(k)))
				points.append(Vector3(6.0 * s + 1.78 * float(i), 4.09, 4.0 * t))
			roof.points = points
			_shape(id + "Roof", roof, Vector3.ZERO)
			_box(id + "Display", Vector3(s*6.0, 1.28, t*4.0), Vector3(7.19, 2.56, .34))
			for j in 2:
				var z := (2.485 if j == 0 else 5.515) * t
				var post := (2.13 if j == 0 else 5.87) * t
				_box(id + "Counter" + str(j), Vector3(s*6.0, .544, z), Vector3(7.20, 1.088, .835))
				_box(id + "Canvas" + str(j), Vector3(s*6.0, 2.56, t*(1.87 if j == 0 else 6.13)), Vector3(7.24, .59, 1.34))
				for k in 3:
					var x := (2.4 + 3.6*k) * s
					var width := .38 if k == 0 else .25
					_box(id + "Post" + str(j*3+k), Vector3(x, 1.45, post), Vector3(width, 2.9, width))
	_box("Arcade", Vector3(0, 4.15, 4.18), Vector3(5.0, 1.32, 5.38))
	_box("Gateway", Vector3(0, 4.55, 6.34), Vector3(4.9, 1.99, .62))
	_box("Lantern", Vector3(0, 5.61, 4.15), Vector3(3.06, 1.85, 3.06))
	_box("SouthernArcade", Vector3(0, 3.49, -4.05), Vector3(5.0, 1.0, 5.12))

