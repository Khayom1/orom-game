extends Node3D
## The market street's two walk-in stores. Local +Z faces the pavement.
## Fixed customer-space collisions stay available across visual LOD changes.
const SHELLS := {
	"grocery": preload("grocery_far.glb"),
	"pharmacy": preload("pharmacy_far.glb")
}
const NEAR_IN := 33.0
const NEAR_OUT := 42.0
const FLOOR_Y := 0.016
const DOOR_HALF := 1.0
var shop_kind: String
var _observer := Vector3.INF
var _sources: Array[WeakRef] = []
var _far: Node3D
var _near: Node3D
var _wanted := false
var _loading := false
var _failed := false
var _interval := 0.0

func _init(kind: String = "grocery") -> void:
	assert(SHELLS.has(kind))
	shop_kind = kind
	name = kind.capitalize()

func _ready() -> void:
	_make_collision()
	_far = SHELLS[shop_kind].instantiate() as Node3D
	_far.name = shop_kind.capitalize() + "Far"
	add_child(_far)
	_refresh()

func set_camera_sources(cameras: Array) -> void:
	_sources.clear()
	for camera in cameras:
		if is_instance_valid(camera) and camera is Camera3D:
			_sources.append(weakref(camera))
	if is_node_ready():
		_refresh()

func update_for_observer(point: Vector3) -> void:
	_observer = point
	if is_node_ready():
		_refresh()

func _process(delta: float) -> void:
	_interval -= delta
	if _interval <= 0.0:
		_interval = 0.20
		_refresh()

func _refresh() -> void:
	var d2 := INF
	if _observer.is_finite():
		d2 = global_position.distance_squared_to(_observer)
	var active := get_viewport().get_camera_3d()
	if is_instance_valid(active):
		d2 = minf(d2, global_position.distance_squared_to(active.global_position))
	for ref in _sources:
		var camera := ref.get_ref() as Camera3D
		if is_instance_valid(camera) and camera.is_inside_tree():
			d2 = minf(d2, global_position.distance_squared_to(camera.global_position))
	if d2 <= NEAR_IN * NEAR_IN:
		_wanted = true
	elif d2 > NEAR_OUT * NEAR_OUT:
		_wanted = false
	if not _wanted:
		if is_instance_valid(_near):
			_far.show()
			_near.hide()
			_near.queue_free()
			_near = null
		return
	if _loading or _failed or is_instance_valid(_near):
		return
	_loading = true
	var script := get_script() as Script
	var path := script.resource_path.get_base_dir().path_join(shop_kind + "_near.glb")
	_stream(get_tree(), weakref(self), path)

static func _stream(tree: SceneTree, owner_ref: WeakRef, path: String) -> void:
	var model: PackedScene
	if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		model = ResourceLoader.load_threaded_get(path) as PackedScene
	var site: Variant = owner_ref.get_ref()
	if is_instance_valid(site) and site.is_inside_tree() and not site.is_queued_for_deletion():
		site._finish(model)

func _finish(model: PackedScene) -> void:
	_loading = false
	if model == null:
		_failed = true
		push_warning("Unable to stream %s; keeping optical shell." % shop_kind)
		return
	if _wanted:
		_near = model.instantiate() as Node3D
		_near.name = shop_kind.capitalize() + "Near"
		add_child(_near)
		_far.hide()

func floor_height_at(point: Vector3) -> float:
	var p := to_local(point)
	if absf(p.x) <= 4.2502 and absf(p.z) <= 3.5002:
		return global_position.y + FLOOR_Y
	return -INF

func under_roof(point: Vector3) -> bool:
	var p := to_local(point)
	if p.y < -0.3:
		return false
	if shop_kind == "grocery":
		var slope := maxf(absf(p.z) / 3.15, (absf(p.x) - 2.25) / 2.07)
		if slope <= 1.0 and p.y <= 4.64 - 1.05 * slope:
			return true
		return absf(p.x) <= 3.9 and p.z >= 2.85 and p.z <= 3.46 and p.y <= 2.88
	return (absf(p.x) <= 4.14 and absf(p.z) <= 3.02 and p.y <= 3.65) or (
			absf(p.x) <= 3.93 and p.z >= 2.85 and p.z <= 3.46 and p.y <= 2.79)

static func _box(body: StaticBody3D, label: String, p: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var item := CollisionShape3D.new()
	item.shape = shape
	item.name = label
	item.position = p
	body.add_child(item)

func _make_collision() -> void:
	var body := StaticBody3D.new()
	body.name = shop_kind.capitalize() + "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	_box(body, "Floor", Vector3(0, FLOOR_Y - .07, 0), Vector3(8.50, .14, 7.00))
	_box(body, "Back", Vector3(0, 1.70, -2.75), Vector3(8, 3.4, .20))
	_box(body, "Lintel", Vector3(0, 2.90, 2.75), Vector3(2, 1.00, .20))
	_box(body, "Canopy", Vector3(0, 2.685, 3.14), Vector3(7.86, .25, .64))
	_box(body, "Ceiling", Vector3(0, 3.28, 0), Vector3(8, .16, 5.70))
	_box(body, "Checkout", Vector3(0, .52, -1.23), Vector3(4.22, 1.01, .70))
	_box(body, "BackShelves", Vector3(0, 1.18, -2.403), Vector3(7.44, 2.33, .51))
	for side in [-1.0, 1.0]:
		var suffix := "L" if side < 0.0 else "R"
		_box(body, "Side" + suffix, Vector3(3.9*side, 1.7, 0), Vector3(.2, 3.4, 5.3))
		_box(body, "Front" + suffix, Vector3(2.5*side, 1.7, 2.75), Vector3(3, 3.4, .20))
		_box(body, "SideShelves" + suffix, Vector3(3.50*side, 1.12, -.20), Vector3(.64, 2.22, 3.67))
		_box(body, "Display" + suffix, Vector3(2.39*side, .47, 2.27), Vector3(2.11, .92, .72))
		_box(body, "FrontPlanter" + suffix, Vector3(3.46*side, .35, 3.17), Vector3(.58, .68, .49))
	if shop_kind == "grocery":
		var hip := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for x in [-4.32, 4.32]:
			for z in [-3.15, 3.15]:
				points.append(Vector3(x, 3.38, z))
				points.append(Vector3(x, 3.59, z))
		points.append(Vector3(-2.25, 4.64, 0))
		points.append(Vector3(2.25, 4.64, 0))
		hip.points = points
		var cap := CollisionShape3D.new()
		cap.name = "Hip"
		cap.shape = hip
		body.add_child(cap)
	else:
		_box(body, "Roof", Vector3(0, 3.48, 0), Vector3(8.28, .34, 6.04))
