extends RefCounted
## Original rigid-joint art for sheep and lambs. metres, +Y up, -Z forward.
## No process callbacks, collision, audio, ownership or world spawns.
## The main-thread caller owns one factory, and frees figures normally.

const STAGES: Array[StringName] = [&"adult", &"lamb"]
const COATS: Array[StringName] = [&"rust", &"charcoal", &"silt"]
const LEG_NAMES: Array[StringName] = [&"ForeLeft", &"ForeRight", &"HindLeft", &"HindRight"]
const PARTS: Array[StringName] = [&"Torso", &"Head", &"ForeLeft", &"ForeRight", &"HindLeft", &"HindRight"]
const MAX_NEAR_TRIANGLES := 1800
const MAX_FAR_TRIANGLES := 650
const COLOR_HOOF := Color("#342a25")
const COLOR_PUPIL := Color("#110d0b")

# (axis, centre across, centre above, half width, half depth). Both stages were
# authored separately: the lamb has a shorter barrel and muzzle but a rounder
# head relative to its trunk, more exposed leg and a small tail.
const ADULT_BARREL := [
	[-0.405, 0.0, 0.602, 0.064, 0.095],
	[-0.330, 0.0, 0.608, 0.148, 0.183],
	[-0.236, 0.0, 0.611, 0.185, 0.177],
	[-0.095, 0.0, 0.603, 0.190, 0.191],
	[ 0.064, 0.0, 0.607, 0.188, 0.190],
	[ 0.227, 0.0, 0.625, 0.182, 0.177],
	[ 0.332, 0.0, 0.639, 0.149, 0.159],
	[ 0.395, 0.0, 0.630, 0.080, 0.095],
]
const LAMB_BARREL := [
	[-0.270, 0.0, 0.423, 0.051, 0.066],
	[-0.200, 0.0, 0.425, 0.096, 0.111],
	[-0.129, 0.0, 0.438, 0.109, 0.109],
	[-0.031, 0.0, 0.439, 0.115, 0.117],
	[ 0.064, 0.0, 0.440, 0.111, 0.115],
	[ 0.173, 0.0, 0.446, 0.101, 0.109],
	[ 0.228, 0.0, 0.440, 0.079, 0.092],
	[ 0.270, 0.0, 0.432, 0.042, 0.058],
]
const ADULT_FACE := [
	[-0.455, 0.0, 0.043, 0.037, 0.033],
	[-0.414, 0.0, 0.052, 0.053, 0.047],
	[-0.363, 0.0, 0.080, 0.057, 0.059],
	[-0.308, 0.0, 0.105, 0.067, 0.074],
	[-0.255, 0.0, 0.130, 0.080, 0.089],
	[-0.211, 0.0, 0.145, 0.094, 0.095],
	[-0.148, 0.0, 0.149, 0.085, 0.083],
	[-0.109, 0.0, 0.142, 0.060, 0.057],
]
const LAMB_FACE := [
	[-0.276, 0.0, 0.070, 0.037, 0.029],
	[-0.247, 0.0, 0.079, 0.048, 0.042],
	[-0.217, 0.0, 0.102, 0.052, 0.051],
	[-0.187, 0.0, 0.115, 0.063, 0.069],
	[-0.145, 0.0, 0.133, 0.074, 0.078],
	[-0.107, 0.0, 0.135, 0.072, 0.073],
	[-0.070, 0.0, 0.132, 0.060, 0.059],
	[-0.040, 0.0, 0.123, 0.043, 0.048],
]

## Vertices are shared along each ring and its caps. Outward face vectors feed
## area-weighted smooth normals; indices are then written clockwise for Godot.
class Loft:
	extends RefCounted

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func _vertex(point: Vector3, tint: Color) -> int:
		vertices.append(point)
		normals.append(Vector3.ZERO)
		colors.append(tint)
		return vertices.size() - 1

	func _face(a: int, b: int, c: int) -> void:
		var normal: Vector3 = (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		normals[a] += normal
		normals[b] += normal
		normals[c] += normal
		indices.append(a)
		indices.append(c)
		indices.append(b)

	func tube(rows: Array, sides: int, frame: Transform3D, pair: PackedColorArray, fleece: float = 0.0,
				face_dark: bool = false, ear_inner: bool = false) -> void:
		var start: int = vertices.size()
		for i in rows.size():
			var ring: Array = rows[i]
			var axis := float(ring[0])
			for j in sides:
				var angle := TAU * float(j) / float(sides)
				var wave := sin(3.0 * angle + axis * 16.0) * 0.66 + cos(5.0 * angle - axis * 10.0) * 0.34
				var x := cos(angle)
				var y := sin(angle)
				var bulge := 1.0 + fleece * wave
				var point := Vector3(float(ring[1]) + float(ring[3]) * x * bulge,
					float(ring[2]) + float(ring[4]) * y * bulge, axis)
				var mix := 0.46 - 0.32 * y + wave * fleece
				if face_dark:
					mix += maxf(0.0, 0.48 - float(i) * 0.18)
				var tint := pair[0].lerp(pair[1], clampf(mix, 0.0, 1.0))
				if ear_inner and y > 0.28 and i > 0:
					tint = tint.lerp(Color("#9c6556"), minf(0.74, y * 0.74))
				_vertex(frame * point, tint)
		var tail_start := start + (rows.size() - 1) * sides
		for i in rows.size() - 1:
			var ring_start := start + i * sides
			for j in sides:
				var next := (j + 1) % sides
				_face(ring_start + j, ring_start + next, ring_start + j + sides)
				_face(ring_start + next, ring_start + next + sides, ring_start + j + sides)
		var front: Array = rows[0]
		var rear: Array = rows[-1]
		var front_pole := _vertex(frame * Vector3(front[1], front[2], front[0]), pair[1])
		var rear_pole := _vertex(frame * Vector3(rear[1], rear[2], rear[0]), pair[0])
		for j in sides:
			var next := (j + 1) % sides
			_face(front_pole, start + next, start + j)
			_face(rear_pole, tail_start + j, tail_start + next)

	func finish(material: StandardMaterial3D) -> ArrayMesh:
		for i in normals.size():
			normals[i] = normals[i].normalized()
		var data: Array = []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_INDEX] = indices
		var output := ArrayMesh.new()
		output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		output.surface_set_material(0, material)
		return output

## Each part is a separate rigid articulation pivot, sharing the same rest
## transforms in the two mesh tiers. All callers may move the named pivots;
## selecting a tier changes meshes, never the active pose or foot references.
class Figure:
	extends Node3D

	var life_stage: StringName
	var coat: StringName
	var _shown := false
	var _near: Array[ArrayMesh] = []
	var _parts: Array[MeshInstance3D] = []
	var _hoof_rest := PackedVector3Array()
	var _far: Array[ArrayMesh] = []

	func set_far(enabled: bool) -> void:
		if enabled == _shown:
			return
		_shown = enabled
		for i in _parts.size():
			_parts[i].mesh = _far[i] if enabled else _near[i]
			_parts[i].cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if enabled
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)

	func is_far() -> bool:
		return _shown

	func hoof_contact_local(index: int) -> Vector3:
		if index < 0 or index >= 4:
			return Vector3.INF
		var limb: MeshInstance3D = _parts[2 + index]
		return limb.transform * _hoof_rest[index]

var _cache: Dictionary = {}
var _material: StandardMaterial3D

func make(life_stage: StringName, coat: StringName, start_far: bool = false) -> Figure:
	if life_stage not in STAGES or coat not in COATS:
		return null
	var lamb := life_stage == &"lamb"
	var animal := Figure.new()
	animal.name = &"LambArt" if lamb else &"SheepArt"
	animal.life_stage = life_stage
	animal.coat = coat
	animal._near = _prototype(lamb, coat, false)
	animal._far = _prototype(lamb, coat, true)
	var joints := _joint_origins(lamb)
	for i in PARTS.size():
		var part := MeshInstance3D.new()
		part.name = PARTS[i]
		part.position = joints[i]
		part.mesh = animal._near[i]
		animal._parts.append(part)
		animal.add_child(part)
		if i >= 2:
			# The digit soles share this local Y plane; centre is between toes.
			animal._hoof_rest.append(Vector3(0.0, -joints[i].y, -0.010 if i < 4 else -0.013))
	animal.set_far(start_far)
	return animal

func _prototype(lamb: bool, coat: StringName, far: bool) -> Array[ArrayMesh]:
	var key := Vector3i(int(lamb), COATS.find(coat), int(far))
	if _cache.has(key):
		return _cache[key]
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.resource_name = "Ovine coat / original vertex-coloured matte"
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.96
		_material.metallic_specular = 0.21
	var tints := _tints(coat, lamb)
	# Left/right legs share identical immutable mesh data, not transforms.
	var fore := _leg(lamb, far, false, tints)
	var hind := _leg(lamb, far, true, tints)
	var topology: Array[ArrayMesh] = [_torso(lamb, far, tints), _head(lamb, far, tints), fore, fore, hind, hind]
	_cache[key] = topology
	return topology

static func _joint_origins(lamb: bool) -> PackedVector3Array:
	if lamb:
		return PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.483, -0.177),
			Vector3(-0.068, 0.402, -0.156), Vector3(0.068, 0.402, -0.156),
			Vector3(-0.072, 0.414, 0.161), Vector3(0.072, 0.414, 0.161)])
	return PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.675, -0.283),
		Vector3(-0.121, 0.554, -0.256), Vector3(0.121, 0.554, -0.256),
		Vector3(-0.119, 0.572, 0.252), Vector3(0.119, 0.572, 0.252)])

static func _tints(coat: StringName, lamb: bool) -> Dictionary:
	var coat_light := Color("#a86c48")
	var coat_dark := Color("#683b26")
	match coat:
		&"charcoal":
			coat_light = Color("#5d514c")
			coat_dark = Color("#342c2c")
		&"silt":
			coat_light = Color("#ad9275")
			coat_dark = Color("#6f5a49")
	if lamb:
		coat_light = coat_light.lerp(Color("#d3ad89"), 0.25)
		coat_dark = coat_dark.lerp(Color("#a78064"), 0.16)
	var skin := coat_dark.lerp(Color("#483428"), 0.36)
	return {
		"fleece": PackedColorArray([coat_light, coat_dark]),
		"face": PackedColorArray([coat_light.lerp(skin, 0.35), skin.darkened(0.28)]),
		"hoof": PackedColorArray([COLOR_HOOF.lightened(0.12), COLOR_HOOF]),
		"eye": PackedColorArray([Color("#56402b"), COLOR_PUPIL]),
	}

static func _profile(rows: Array, far: bool) -> Array:
	# Keep endpoint, maximum side swell and withers rings in both tiers.
	return [rows[0], rows[1], rows[3], rows[5], rows[7]] if far else rows

func _torso(lamb: bool, far: bool, tints: Dictionary) -> ArrayMesh:
	var mesh := Loft.new()
	var p: PackedColorArray = tints["fleece"]
	mesh.tube(_profile(LAMB_BARREL if lamb else ADULT_BARREL, far), 8 if far else 16,
		Transform3D.IDENTITY, p, 0.021 if lamb else 0.051)
	# Small lamb nub versus modest broad hanging adult rump; no dragging tail.
	var tail: Array = ([ [0.221, 0.0, 0.423, 0.026, 0.033],
		[0.265, 0.0, 0.405, 0.041, 0.051], [0.308, 0.0, 0.388, 0.016, 0.027] ]
		if lamb else [ [0.282, 0.0, 0.639, 0.091, 0.104],
		[0.355, 0.0, 0.592, 0.111, 0.127], [0.426, 0.0, 0.539, 0.104, 0.127],
		[0.484, 0.0, 0.502, 0.076, 0.089], [0.508, 0.0, 0.496, 0.036, 0.048] ])
	if far and not lamb:
		tail = [tail[0], tail[2], tail[4]]
	mesh.tube(tail, 6 if far else 12, Transform3D.IDENTITY, p, 0.018)
	return mesh.finish(_material)

static func _tube_frame(origin: Vector3, axis: Vector3) -> Transform3D:
	var z := axis.normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x), z), origin)

func _head(lamb: bool, far: bool, tints: Dictionary) -> ArrayMesh:
	var mesh := Loft.new()
	var face: PackedColorArray = tints["face"]
	var p: PackedColorArray = tints["fleece"]
	var neck: Array = ([[-0.169, 0.0, 0.112, 0.053, 0.069],
		[-0.101, 0.0, 0.075, 0.070, 0.082], [0.006, 0.0, -0.021, 0.095, 0.107],
		[0.065, 0.0, -0.053, 0.086, 0.100]]
		if lamb else [[-0.244, 0.0, 0.122, 0.063, 0.078],
		[-0.144, 0.0, 0.082, 0.087, 0.108], [-0.020, 0.0, -0.042, 0.132, 0.151],
		[0.083, 0.0, -0.072, 0.135, 0.134]])
	mesh.tube(neck, 6 if far else 10, Transform3D.IDENTITY, p, 0.025)
	mesh.tube(_profile(LAMB_FACE if lamb else ADULT_FACE, far), 8 if far else 14,
		Transform3D.IDENTITY, face, 0.0, true)
	for sign_x in [-1.0, 1.0]:
		var sign_f := float(sign_x)
		var ear_at := Vector3(sign_f * (0.055 if lamb else 0.070),
			0.151 if lamb else 0.172, -0.118 if lamb else -0.181)
		var ear_axis := Vector3(sign_f * (0.119 if lamb else 0.168), -0.105 if lamb else -0.157, 0.044)
		var end := ear_axis.length()
		var thick := 0.013 if lamb else 0.017
		var rows: Array = [[0.0, 0.0, 0.0, 0.017, 0.012],
			[end * 0.38, 0.005, 0.014, 0.038 if lamb else 0.042, thick],
			[end * 0.71, 0.009, 0.009, 0.027 if lamb else 0.034, thick * 0.88],
			[end, 0.011, -0.009, 0.009, 0.006]]
		if far:
			rows.remove_at(2)
		mesh.tube(rows, 5 if far else 8, _tube_frame(ear_at, ear_axis), face, 0.0, false, true)
		if not far:
			var eye_at := Vector3(sign_f * (0.064 if lamb else 0.069), 0.146 if lamb else 0.145,
				-0.178 if lamb else -0.275)
			var eye_scale := 0.012 if lamb else 0.014
			mesh.tube([[-eye_scale, 0.0, 0.0, 0.004, 0.004],
				[0.0, 0.0, 0.0, eye_scale * 0.55, 0.008],
				[eye_scale, 0.0, 0.0, 0.004, 0.004]], 8,
				Transform3D(Basis(Vector3.UP, PI * 0.22 * sign_f), eye_at), tints["eye"])
	return mesh.finish(_material)

func _leg(lamb: bool, far: bool, rear: bool, tints: Dictionary) -> ArrayMesh:
	var mesh := Loft.new()
	# Local loft axis +Z maps to the negative Y leg direction.
	var frame := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.ZERO)
	var h := (0.414 if rear else 0.402) if lamb else (0.572 if rear else 0.554)
	var weight := 0.74 if lamb else 1.0
	var toe_z := -0.013 if rear else -0.010
	var knee := 0.042 if rear else 0.007
	var barrel: Array = [[-0.055, 0.0, 0.012, 0.068 * weight, 0.086 * weight],
		[0.046, 0.0, 0.008, 0.056 * weight, 0.065 * weight],
		[h * 0.43, 0.0, knee, 0.035 * weight, 0.042 * weight],
		[h * 0.63, 0.0, knee * 0.60, 0.024 * weight, 0.029 * weight],
		[h - 0.028, 0.0, toe_z + 0.013, 0.022 * weight, 0.027 * weight]]
	if far:
		barrel.remove_at(1)
	mesh.tube(barrel, 6 if far else 10, frame, tints["face"], 0.0)
	var hoof: PackedColorArray = tints["hoof"]
	var toes := (PackedFloat32Array([0.0]) if far
		else PackedFloat32Array([-0.015 * weight, 0.015 * weight]))
	var toe_width := (0.030 if far else 0.014) * weight
	for toe in toes:
		mesh.tube([[h - 0.049, toe * 0.48, toe_z + 0.005, toe_width * 0.83, 0.029 * weight],
			[h - 0.022, toe, toe_z, toe_width, 0.042 * weight],
			[h, toe, toe_z, toe_width * 0.94, 0.040 * weight]], 6 if far else 8, frame, hoof)
	return mesh.finish(_material)
