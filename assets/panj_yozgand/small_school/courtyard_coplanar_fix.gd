extends RefCounted
## Removes the two rendered top faces of the old school lot box: its top
## coincides with the live village terrain pad. Leave Static and terrain alone.
## Refuse to modify other imports or unfamiliar raw ArrayMesh storage.
const SCHOOL_GLTF := "res://assets/panj_yozgand/small_school/school.glb::"
const TOP := [Vector2(-48.,-12.),Vector2(-48.,19.),Vector2(0.,-12.),Vector2(0.,19.)]

static func install(school: Node3D) -> bool:
	var shell := school.get_node_or_null("Visuals/shell") as MeshInstance3D
	if shell == null or not shell.mesh is ArrayMesh: return false
	var source: ArrayMesh = shell.mesh
	if not source.resource_path.begins_with(SCHOOL_GLTF) or source.get_surface_count() != 2: return false
	if source.surface_get_array_len(0) != 11906 or source.surface_get_array_index_len(0) != 17502: return false
	if source.surface_get_array_len(1) != 88 or source.surface_get_array_index_len(1) != 132: return false
	var info: Variant = source.get("_surfaces")
	# Godot 4.6 ArrayMesh storage gives all packed surface and LOD bytes.
	# Preserve unaffected bytes, format, channels, materials and shadow mesh.
	if not info is Array or info.size() != 2 or not info[0] is Dictionary: return false
	var defs: Array = info.duplicate(true)
	var first: Dictionary = defs[0]
	var before: Dictionary = info[0]
	if first.get("primitive", -1) != Mesh.PRIMITIVE_TRIANGLES or first.get("index_count",0) != 17502: return false
	if not first.get("index_data") is PackedByteArray or not first.get("lods") is Array: return false
	var a: Array = source.surface_get_arrays(0)
	var positions: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var marks := PackedByteArray()
	marks.resize(positions.size())
	for i in range(positions.size()):
		var p := positions[i]
		if absf(p.y) > .0015 or normals[i].y < .999: continue
		for j in range(TOP.size()):
			if Vector2(p.x,p.z).distance_squared_to(TOP[j]) < .000004:
				marks[i] = 1 << j
				break
	var base := _drop(first.index_data, marks)
	if base.is_empty() or base.removed != 2 or base.corners != 15: return false
	first.index_data = base.bytes
	first.index_count -= 6
	var lods: Array = first.lods
	if lods.size() % 2 != 0: return false
	for i in range(0, lods.size(), 2):
		if not lods[i] is float or not lods[i+1] is PackedByteArray: return false
		var lod := _drop(lods[i+1], marks)
		if lod.is_empty() or lod.removed > 2: return false
		lods[i+1] = lod.bytes
	var baked := ArrayMesh.new()
	baked.set("_surfaces", defs)
	if baked.get_surface_count() != 2 or baked.surface_get_array_index_len(0) != 17496: return false
	var baked_raw: Variant = baked.get("_surfaces")
	if not baked_raw is Array or baked_raw.size() != 2 or baked_raw[1] != info[1]: return false
	# Assert exactly 2 faces suppressed, and no other render stream altered.
	for k in before.keys():
		if k not in ["index_data","index_count","lods"] and baked_raw[0].get(k) != before[k]: return false
	if baked_raw[0].get("lods") != lods: return false
	baked.resource_name = "SchoolShell_without_redundant_courtyard_top"
	baked.shadow_mesh = source.shadow_mesh
	baked.custom_aabb = source.custom_aabb
	shell.mesh = baked
	return true

static func _drop(bytes: PackedByteArray, marks: PackedByteArray) -> Dictionary:
	# This exact prepared school surface uses 16-bit source indices for every LOD.
	if bytes.size() == 0 or bytes.size() % 6 != 0: return {}
	var out := PackedByteArray()
	var copied := 0
	var count := 0
	var corners := 0
	for p in range(0, bytes.size(), 6):
		var ia := bytes.decode_u16(p)
		var ib := bytes.decode_u16(p+2)
		var ic := bytes.decode_u16(p+4)
		if maxi(ia,maxi(ib,ic)) >= marks.size(): return {}
		var a := marks[ia]
		var b := marks[ib]
		var c := marks[ic]
		if a == 0 or b == 0 or c == 0 or a == b or b == c or a == c: continue
		out.append_array(bytes.slice(copied,p))
		copied = p+6
		count += 1
		corners |= (a|b|c)
	out.append_array(bytes.slice(copied))
	return {"bytes": out,"removed":count,"corners":corners}
