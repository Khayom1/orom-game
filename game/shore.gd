extends RefCounted
## World-space metres. The site grading, navigation, materials, map and tyres
## refer to the same shoreline, cabins and rounded dirt track.
const EXTENT_X := 120.0
const MIN_Z := -24.0
const MAX_Z := 216.0
const Village = preload("res://game/village_layout.gd")
const CABIN_X := [-15.0, -5.0, 5.0]
const CABIN_Z := 21.0
const CABIN_LEVEL := 1.62
const TRACK_Z := 44.5
const TRACK_RADIUS := 32.0
const TRACK_END := 62.0

static func waterline(x: float) -> float:
	return 1.1 + sin(x * 0.47) * 0.58 + sin(x * 1.12) * 0.18 + sin(x * 0.091) * 0.82

static func track_distance(x: float, z: float) -> float:
	return absf(Vector2(maxf(absf(x) - TRACK_END, 0.0), z - TRACK_Z).length() - TRACK_RADIUS)

static func in_camp(x: float, z: float) -> bool:
	return x > -21 and x < 11 and z > 14.5 and z < 27

static func open_ground(x: float, z: float) -> bool:
	return (track_distance(x, z) < 3.5 or Village.road_distance(x,z) < 3.6 or in_camp(x,z)
		or (x > 3.5 and x < 13 and z > 7.1 and z < 14.0)
		or (absf(x) < 4.3 and z < 11.0)
		or (absf(x) > 10.0 and absf(x) < 16 and z < 7))

static func height(x: float, z: float) -> float:
	var d := z - waterline(x)
	var beach := clampf(d * 0.119 + minf(d + 2.5, 0.0) * 0.074, -3.6, 0.82)
	var swale := sin(x * 1.7 + z * 0.8) * 0.017 + sin(x * 0.67 - z * 1.65) * 0.012
	var upland := smoothstep(8.0, 34.0, z) * (1.92 + sin(x * 0.16) * 0.56 + sin(z * 0.21) * 0.44)
	var dune := smoothstep(26.0, 53.0, z) * (2.55 + 1.5 * sin(x * 0.063 + z * 0.088) + 0.66 * cos(z * 0.23 - x * 0.08))
	var pad := (1.0 - smoothstep(15.8, 19.0, absf(x + 5.0))) * (1.0 - smoothstep(5.0, 8.0, absf(z - CABIN_Z)))
	var rolling := beach + upland + swale + dune
	var track := 1.0 - smoothstep(2.8, 5.8, track_distance(x, z))
	var road_y := 0.95 + smoothstep(14.0, 73.0, z) * (2.97 + sin(x * 0.059) * 1.5) + 0.032 * sin(x * 0.88 + z * 0.7)
	rolling = lerpf(rolling, road_y, track * 0.82)
	var rim := smoothstep(94.0, 121.0, absf(x)) * smoothstep(-12.0, 15.0, z) + smoothstep(86.0, 123.0, z)
	var hills := 12.0 + 4.3 * sin(x * 0.073 + z * 0.105) + 1.1 * sin(x * 0.43 + z * 0.181)
	var original := lerpf(rolling + rim * hills, CABIN_LEVEL, pad)
	if z <= 74.0:
		return original
	# The existing beach, cabins and loop remain unchanged. Grade a real gentle
	# approach through the old inland ridge, then a level habitable settlement.
	var settlement := (1.0-smoothstep(40.0,54.0,absf(x))) * smoothstep(88.0,116.0,z) * (1.0-smoothstep(198.0,216.0,z))
	var graded := lerpf(original,Village.LEVEL,settlement)
	var approach := (1.0-smoothstep(3.5,8.0,absf(x))) * smoothstep(74.0,80.0,z) * (1.0-smoothstep(114.0,122.0,z))
	var road_height := lerpf(3.92,Village.LEVEL,smoothstep(76.0,116.0,z))
	var result := lerpf(graded,road_height,approach)
	# A continuous drivable northern exit connects the original settlement to the district.
	var exit_grade := (1.0-smoothstep(3.3,10.3,absf(x))) * smoothstep(190.0,198.0,z)
	var exit_height := 6.5+smoothstep(198.0,216.0,z)*0.7
	return lerpf(result,exit_height,exit_grade)

static func surface(at: Vector3) -> StringName:
	if at.y < -0.035: return &"water"
	if minf(track_distance(at.x,at.z),Village.road_distance(at.x,at.z)) < 2.9: return &"gravel"
	if at.z < waterline(at.x) + 7.6: return &"sand"
	if in_camp(at.x, at.z) and at.z >= 16.0 and at.z < 25.0: return &"wood"
	return &"ground"

static func normal(x: float, z: float, r := 0.18) -> Vector3:
	return Vector3(height(x-r,z) - height(x+r,z), 2.0*r, height(x,z-r) - height(x,z+r)).normalized()

# Array meshes use shared indexed vertices. Column/row resolution only depends
# on its own axis so chunks meet exactly even across a detail transition.
static func _grid(xs: PackedFloat32Array, zs: PackedFloat32Array, terrain: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var indices := PackedInt32Array()
	var width := xs.size()
	for iz in zs.size():
		var z := zs[iz]
		for ix in width:
			var x := xs[ix]
			verts.append(Vector3(x, height(x, z) if terrain else 0.0, z))
			if terrain:
				var n := normal(x, z, 0.31)
				normals.append(n)
				var tangent := Vector3.RIGHT.slide(n).normalized()
				tangents.append_array(PackedFloat32Array([tangent.x, tangent.y, tangent.z, -1.0]))
			if ix > 0 and iz > 0:
				var a := iz * width + ix - width - 1
				indices.append_array(PackedInt32Array([a, a+1, a+width+1, a, a+width+1, a+width]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	if terrain:
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _axis(start: float, side: float, count: int) -> PackedFloat32Array:
	var axis := PackedFloat32Array()
	for i in count+1: axis.append(start + side * float(i) / count)
	return axis

static func build_land(parent: Node3D, material: Material) -> void:
	var root := Node3D.new()
	root.name = "Соҳил"
	root.set_meta("orom_shore_terrain",true)
	parent.add_child(root)
	for col in range(-5, 5):
		var x := col * 24.0
		var xs := _axis(x, 24, 60 if absf(x+12) < 25 else 20)
		for row in range(-1, 9):
			var zs := _axis(row*24.0,24,60 if row==0 else (24 if row==-1 else (16 if row<5 else 10)))
			var ground := MeshInstance3D.new()
			ground.mesh = _grid(xs, zs, true)
			ground.material_override = material
			ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(ground)
			ground.create_trimesh_collision()

static func lake_mesh() -> ArrayMesh:
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	# Sub-metre run-up at the beach, coarse geometry offshore.
	for band in [[-280, -120, 10], [-120, -24, 1], [-24, 24, 0.25], [24, 120, 1], [120, 280, 10]]:
		for i in roundi(float(band[1] - band[0]) / band[2]):
			xs.append(band[0] + i * band[2])
	xs.append(280.0)
	for band in [[-280,-16,8],[-16,-4,1],[-4,5,0.25]]:
		for i in roundi(float(band[1] - band[0]) / band[2]):
			zs.append(band[0] + i * band[2])
	zs.append(5.0)
	return _grid(xs, zs, false)
