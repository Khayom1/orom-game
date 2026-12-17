extends RefCounted

# Isolated GLB review loader. One template per requested level, shared meshes
# across instances. Call refresh on changes of camera sector or vehicle position.
const Rig = preload("rig.gd")
const FILES := ["Astra.glb", "Astra_lod1.glb", "Astra_lod2.glb"]
const NEAR_LIMIT := 2
const NEAR_RANGE := 14.
const MID_RANGE := 38.
var directory := "res://models"
var levels := {}
var bindings := {}
var templates := {}

func decode(name: String) -> PackedByteArray:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("index.json")))
	if not catalog is Dictionary or not catalog.has(name):
		return PackedByteArray()
	var info: Dictionary = catalog[name]
	var size := int(info.size)
	if size < 20 or size > 32 * 1024 * 1024:
		return PackedByteArray()
	var packed := FileAccess.get_file_as_bytes(directory.path_join(name + ".zst"))
	if packed.size() != int(info.packed):
		return PackedByteArray()
	var raw := packed.decompress(size, FileAccess.COMPRESSION_ZSTD)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if raw.size() != size or hash.finish().hex_encode() != info.sha256:
		return PackedByteArray()
	return raw

func instantiate_level(detail: int) -> Node3D:
	if not templates.has(detail):
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		var file: String = FILES[detail]
		var data := decode(file)
		if data.is_empty() or document.append_from_buffer(data,"",state) != OK:
			push_error("Could not load " + file)
			return null
		var template := document.generate_scene(state)
		if not template:
			return null
		var scene := PackedScene.new()
		var success := scene.pack(template) == OK
		template.free()
		if not success:
			push_error("Failed to pack " + file)
			return null
		templates[detail] = scene
	return templates[detail].instantiate() as Node3D

func refresh(mounts: Array, eye: Vector3) -> bool:
	for old in levels.keys():
		if old not in mounts:
			if is_instance_valid(bindings[old].chassis):
				bindings[old].chassis.free()
			levels.erase(old)
			bindings.erase(old)
	var ranked := mounts.duplicate()
	ranked.sort_custom(func(a,b): return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	for i in ranked.size():
		var mount: Node3D = ranked[i]
		var distance := mount.global_position.distance_to(eye)
		var level := 0 if i < NEAR_LIMIT and distance < NEAR_RANGE else (1 if distance < MID_RANGE else 2)
		if levels.get(mount,-1) == level:
			continue
		var car := instantiate_level(level)
		if not car:
			return false
		var adapter := Rig.new()
		if not adapter.bind(car,level):
			car.free()
			return false
		if bindings.has(mount):
			var previous: Rig = bindings[mount]
			if previous.finishes.has("Enamel") and adapter.finishes.has("Enamel"):
				adapter.finishes.Enamel.albedo_color = previous.finishes.Enamel.albedo_color
			previous.chassis.free()
		mount.add_child(car)
		bindings[mount] = adapter
		levels[mount] = level
	return true
