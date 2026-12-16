extends RefCounted
## Isolated, static readiness contract. No world mutation, A35 or draw metric claim.

const WIND_MARGIN_M := 0.16
const MAX_INSTANCES_PER_CELL := 64

static func pack_transforms(transforms: Array[Transform3D]) -> PackedFloat32Array:
	var packed := PackedFloat32Array()
	packed.resize(12 * transforms.size())
	for i in transforms.size():
		var t: Transform3D = transforms[i]
		for row in range(3):
			var at := i * 12 + row * 4
			packed[at] = t.basis.x[row]
			packed[at+1] = t.basis.y[row]
			packed[at+2] = t.basis.z[row]
			packed[at+3] = t.origin[row]
	return packed

static func source_digest(data: PackedFloat32Array) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(data.to_byte_array())
	return digest.finish().hex_encode()

static func make(mesh: Mesh, entries: Array, material: Material = null) -> MultiMeshInstance3D:
	if mesh == null or mesh.get_surface_count() != 1 or entries.is_empty() or entries.size() > MAX_INSTANCES_PER_CELL:
		return null
	var stores: Array[Transform3D] = []
	var seen := {}
	var bounds := AABB()
	var source := mesh.get_aabb()
	for item in entries:
		if not item is Dictionary or not item.has("id") or not item.has("origin") or not item.has("scale"):
			return null
		var id: Variant = item.id
		if (not (id is int or id is float)) or not is_finite(float(id)) or float(id) < 0.0 or floorf(float(id)) != float(id) or float(id) > 65535.0:
			return null
		var key := int(id)
		if seen.has(key):
			return null
		seen[key] = true
		var xyz: Variant = item.origin
		if not xyz is Array or xyz.size() != 3 or not (item.scale is float or item.scale is int):
			return null
		for component in xyz:
			if not (component is int or component is float) or not is_finite(float(component)) or absf(float(component)) > 256.0:
				return null
		var scale_m: float = item.scale
		if not is_finite(scale_m) or scale_m <= 0.0 or scale_m > 4.0:
			return null
		var p := Vector3(xyz[0], xyz[1], xyz[2])
		var t := Transform3D(Basis.from_scale(Vector3.ONE * scale_m),p)
		stores.append(t)
		var transformed := (t * source).grow(WIND_MARGIN_M * scale_m + 0.01)
		bounds = transformed if stores.size() == 1 else bounds.merge(transformed)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.use_custom_data = false
	mm.mesh = mesh
	mm.instance_count = stores.size()
	var source_buffer := pack_transforms(stores)
	mm.buffer = source_buffer
	mm.custom_aabb = bounds
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	# Source receipt only. A headless dummy server does not permit GPU readback.
	node.set_meta("static_source_buffer_sha256",source_digest(source_buffer))
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
