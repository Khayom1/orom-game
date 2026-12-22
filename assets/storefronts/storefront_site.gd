extends Node3D
## The market street's two walk-in stores. Local +Z faces the pavement.
## Fixed customer-space collisions stay available across visual LOD changes.
const SHOP_TYPES := ["grocery", "pharmacy"]
const NEAR_IN := 33.0
const NEAR_OUT := 42.0
const FLOOR_Y := 0.016
const DOOR_HALF := 1.0
var shop_kind: String
var _asset_prefix: String
var _asset_suffix := ".glb"
var _observer := Vector3.INF
var _sources: Array[WeakRef] = []
var _far: Node3D
var _near: Node3D
var _wanted := false
var _loading := false
var _failed := false
var _interval := 0.0
var near_policy: RefCounted

func _init(kind: String = "grocery") -> void:
	assert(SHOP_TYPES.has(kind))
	shop_kind = kind
	name = kind.capitalize()

func _ready() -> void:
	_make_collision()
	var script := get_script() as Script
	_asset_prefix = script.resource_path.get_base_dir().path_join(shop_kind)
	if ResourceLoader.exists(_asset_prefix+"_far.scn","PackedScene") and ResourceLoader.exists(_asset_prefix+"_near.scn","PackedScene"):
		_asset_suffix = ".scn"
	var model := load(_asset_prefix+"_far"+_asset_suffix) as PackedScene
	if model == null:
		_failed = true
		set_process(false)
		push_warning("Missing optical facade for %s." % shop_kind)
		return
	_far = model.instantiate() as Node3D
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
	if near_policy != null and is_instance_valid(_far):
		_wanted = near_policy.wants(self, _far, _observer, is_instance_valid(_near), _wanted, NEAR_IN, NEAR_OUT)
	else:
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
	var path := _asset_prefix+"_near"+_asset_suffix
	_stream(get_tree(), weakref(self), path)

static func _stream(tree: SceneTree, owner_ref: WeakRef, path: String) -> void:
	var model: PackedScene
	# Dummy/headless has no threaded mesh storage; Android retains async I/O.
	if DisplayServer.get_name()=="headless":
		model=load(path) as PackedScene
	elif ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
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
	if near_policy != null and is_instance_valid(_far):
		_wanted = near_policy.wants(self, _far, _observer, false, _wanted, NEAR_IN, NEAR_OUT)
	if _wanted:
		_near = model.instantiate() as Node3D
		_near.name = shop_kind.capitalize() + "Near"
		add_child(_near)
		if _asset_suffix == ".scn":
			_light_counter(_near)
		_far.hide()


func _light_counter(model: Node3D) -> void:
	# Soft local task lighting is evaluated only on this store's near mesh.
	# No shadows, extra triangles, street illumination or new light materials.
	var med := shop_kind == "pharmacy"
	var storefront_layer := 1 << (16 if med else 15)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers |= storefront_layer
	if model is MeshInstance3D:
		model.layers |= storefront_layer
	var key := SpotLight3D.new()
	key.name = "ShelfAndCounterLight"
	key.light_cull_mask = storefront_layer
	key.position = Vector3(-0.51 if med else .63,2.92,-.69)
	key.light_color = Color("e7f0dc" if med else "ffdbac")
	key.light_energy = .78 if med else .94
	key.spot_range = 3.85
	key.spot_angle = 51.0
	key.spot_attenuation = .76
	key.spot_angle_attenuation = .74
	key.distance_fade_enabled = true
	key.distance_fade_begin = 11.0
	key.distance_fade_length = 8.0
	model.add_child(key)
	key.look_at(model.to_global(Vector3(-.68 if med else 1.22,.97,-1.94)))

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
		if shop_kind == "grocery" or side > 0.0:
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
		_pharmacy_waiting_bench(body)

func _pharmacy_waiting_bench(body: StaticBody3D) -> void:
	# Fit fixed supports to the painted waiting bench from
	# tools/chashmasor_pharmacy/pharmacy.py; the old grocery display box
	# stood almost half a metre above these cushions. Retain real void above
	# the pan and in front of the separate backs. Thin trim is decorative.
	const X := -2.427
	const Z := 2.288
	_box(body, "BenchPan", Vector3(X, .377, Z), Vector3(1.931, .089, .574))
	for i in 3:
		var x := X + (i - 1) * .624
		_box(body, "BenchSeat" + str(i), Vector3(x, .449, Z), Vector3(.580, .105, .533))
		_box(body, "BenchBack" + str(i), Vector3(x, .786, Z + .243), Vector3(.582, .104, .302))
	for side:float in [-1.0, 1.0]:
		var suffix := "L" if side < 0.0 else "R"
		_box(body, "BenchLeg" + suffix, Vector3(X + side * .902, .271, Z), Vector3(.082, .450, .608))
		_box(body, "BenchUpright" + suffix, Vector3(X + side * .860, .666, Z + .229), Vector3(.067, .655, .051))
