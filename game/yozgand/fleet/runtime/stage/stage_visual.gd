extends RefCounted
## District park: display-only model cache. Chassis, contact, hit boxes and the
## physical wheel transforms all remain owned by the LR127 vehicle.
const ART := "res://assets/yozgand_fleet/"
const HUB_NAMES := ["front_left", "front_right", "rear_left", "rear_right"]
const ASTRA_WHEELS := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
const ASTRA := "opel_astra_g"
var models: Dictionary = {}
var palette: Dictionary = {}
var _cache: Dictionary = {}
var _paint_cache: Dictionary = {}

func _init() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ART + "art_index.json"))
	if parsed is Dictionary and parsed.get("schema") == "orom.district.art/1":
		models = parsed.models
		palette = parsed.palette_hex

func _source(model: String, role: String) -> Node3D:
	var rec: Dictionary = models.get(model, {}).get("files", {}).get(role, {})
	if rec.is_empty():
		return null
	var filename: String = rec.file
	var size := int(rec.size)
	var length := int(rec.packed)
	var start := int(rec.offset)
	if filename != filename.get_file() or not filename.ends_with(".orom") or size < 20 or size > 4_000_000 or length < 1 or length > 2_000_000 or start < 0:
		return null
	var f := FileAccess.open(ART + filename, FileAccess.READ)
	if f == null or start + length > f.get_length():
		return null
	f.seek(start)
	var packed := f.get_buffer(length)
	var mode := FileAccess.COMPRESSION_ZSTD if rec.codec == "zstd" else FileAccess.COMPRESSION_GZIP
	var raw := packed.decompress(size, mode)
	var hash := HashingContext.new()
	if raw.size() != size or hash.start(HashingContext.HASH_SHA256) != OK or hash.update(raw) != OK or hash.finish().hex_encode() != rec.sha256:
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(raw, "", state) != OK:
		return null
	return doc.generate_scene(state) as Node3D

func _meshes(node: Node3D) -> Array:
	var items: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		items.push_front(node)
	return items

func _mesh(model: String, role: String) -> Mesh:
	var key := model + "/" + role
	if not _cache.has(key):
		var root := _source(model, role)
		if root == null:
			return null
		var items := _meshes(root)
		if items.size() == 1:
			_cache[key] = (items[0] as MeshInstance3D).mesh
		root.free()
	return _cache.get(key) as Mesh

func _astra(role: String) -> Node3D:
	if not _cache.has(role):
		var root := _source(ASTRA, role)
		if root == null:
			return null
		var scene := PackedScene.new()
		var error := scene.pack(root)
		root.free()
		if error != OK:
			return null
		_cache[role] = scene
	return (_cache[role] as PackedScene).instantiate() as Node3D

func _mesh_child(parent: Node3D, mesh: Mesh, label: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = label
	n.mesh = mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

func _paint(body: MeshInstance3D, label: String, rgb: String) -> void:
	for i in body.mesh.get_surface_count():
		var m := body.mesh.surface_get_material(i) as BaseMaterial3D
		if m == null or m.resource_name != label:
			continue
		var key := str(m.get_instance_id()) + "/" + rgb
		if not _paint_cache.has(key):
			var override := m.duplicate() as BaseMaterial3D
			override.albedo_color = Color(rgb)
			_paint_cache[key] = override
		body.set_surface_override_material(i, _paint_cache[key])

func _relative_to(node: Node3D, stop: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	while node != stop:
		pose = node.transform * pose
		node = node.get_parent_node_3d()
	return pose

func _populate(parts: Dictionary, is_far: bool) -> bool:
	var target: Array = parts.far if is_far else parts.near
	var parent: Node3D = parts.root
	var model: String = parts.model
	if model == ASTRA:
		var shape := _astra("premium_far" if is_far else "premium_near")
		if shape == null:
			return false
		# Same measured -37mm registration as the source Astra drive yard.
		shape.position.z -= .037
		parent.add_child(shape)
		target.append(shape)
		for m: MeshInstance3D in _meshes(shape):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_paint(m, "Enamel", parts.rgb)
		if not is_far:
			var pivots: Array[Node3D] = []
			for name_part: String in ASTRA_WHEELS:
				var pivot := shape.find_child(name_part, true, false) as Node3D
				if pivot == null:
					return false
				pivots.append(pivot)
			# Move, don't copy, the four *authored* wheel assemblies onto the four
			# existing LR127 roll nodes. Use rest transforms, not live suspension,
			# so active LOD transitions never bake in a wheel angle or wheel travel.
			for i in 4:
				var pivot := pivots[i]
				var local_rest := _relative_to(pivot, parent.get_parent_node_3d())
				var roll: Node3D = parts.rolls[i]
				pivot.get_parent().remove_child(pivot)
				roll.add_child(pivot)
				pivot.transform = Transform3D(Basis.IDENTITY, parts.hub_rest[i]).affine_inverse() * local_rest
				target.append(pivot)
	else:
		var role := "far" if is_far else "near"
		var body := _mesh(model, "body_" + role)
		var wheel := _mesh(model, "wheel_" + role)
		var cabin: Mesh = null if is_far else _mesh(model, "interior_near")
		if body == null or wheel == null or (not is_far and cabin == null):
			return false
		var shell := _mesh_child(parent, body, role + "_body")
		_paint(shell, "Paint", parts.rgb)
		target.append(shell)
		if cabin:
			target.append(_mesh_child(parent, cabin, "Interior"))
		var scale_yz: float = parts.scale_yz
		for roll: Node3D in parts.rolls:
			var tire := _mesh_child(roll, wheel, role + "_wheel")
			tire.scale = Vector3(1.0, scale_yz, scale_yz)
			target.append(tire)
	return true

func _release(nodes: Array) -> void:
	for n: Node3D in nodes:
		n.free()
	nodes.clear()

func attach(car: RigidBody3D, row: Dictionary) -> Dictionary:
	var model: String = row.get("model_key", "")
	var rgb: String = row.get("paint_rgb_hex", "")
	if not models.has(model) or not Color.html_is_valid(rgb):
		return {}
	var radius: float = car.get_vehicle_spec().radius
	var mesh_radius: float = models[model].radius
	var mounts: PackedVector3Array = car.get_wheel_mounts_local_m()
	if mesh_radius <= 0.0 or absf(radius - mesh_radius) > .022 or mounts.size() != 4:
		return {}
	var visual := Node3D.new()
	visual.name = "FleetVisual"
	visual.position = car.get_visual_datum_local_m()
	car.add_child(visual)
	var chair: Array = models[model].seat
	var seat := Marker3D.new()
	seat.name = "DriverSeat"
	seat.position = Vector3(chair[0], chair[1], chair[2])
	visual.add_child(seat)
	var parts := {"root":visual, "seat":seat, "model":model, "rgb":rgb, "near":[], "far":[],
			"hubs":[], "rolls":[], "hub_rest":[], "scale_yz":radius/mesh_radius}
	for i in 4:
		var hub := Node3D.new()
		hub.name = HUB_NAMES[i]
		hub.position = Vector3(mounts[i].x, radius - car.get_spawn_origin_height_m(), mounts[i].z)
		car.add_child(hub)
		var roll := Node3D.new()
		roll.name = "Roll"
		hub.add_child(roll)
		parts.hub_rest.append(hub.position)
		parts.hubs.append(hub)
		parts.rolls.append(roll)
	if not _populate(parts, true):
		_release(parts.far)
		_release(parts.hubs)
		visual.free()
		return {}
	return parts

func set_far(parts: Dictionary, far: bool) -> bool:
	var requested: Array = parts.far if far else parts.near
	if not requested.is_empty():
		return true
	if not _populate(parts, far):
		_release(requested)
		push_error("District vehicle LOD unavailable: " + str(parts.model))
		return false
	_release(parts.near if far else parts.far)
	return true

func discard_astra_detail_cache() -> void:
	# Called only when no district car retains its full visual.
	if _cache.erase("premium_near"):_paint_cache.clear()
