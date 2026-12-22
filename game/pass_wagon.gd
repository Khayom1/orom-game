extends RefCounted
## «Гузар» — original OROM high-roof mountain wagon conversion, metres.
## A fixed weatherproof roof locker and bundled goods in the rear well.
## The loads are not inventory or passenger seats. Both remain secured on LAN.
const LOCKER_KG := 65.0
const BAGGAGE_KG := 165.0
const LOCKER_AT := Vector3(0,1.53,0.78)
const BAGGAGE_AT := Vector3(0,0.26,1.84)
const LOCKER_SIZE := Vector3(1.62,0.42,2.00)
const BAGGAGE_SIZE := Vector3(1.56,0.36,0.55)
const IVORY := Color("e8d4a2")
const CLOTH := Color("aa4936")
const REED := Color("ce9456")
const RUBBER := Color("232c33")
const BLUE := Color("297476")
const BRASS := Color("e3b268")
const STRAP := Color("514535")

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()

func install(car: RigidBody3D) -> void:
	# Parallel-axis approximation: add two secured box loads to the donor
	# chassis about the new combined COM. Keep principal axes aligned.
	var stock := car.mass
	var origin := car.center_of_mass
	var total := stock+LOCKER_KG+BAGGAGE_KG
	var combined := (origin*stock+LOCKER_AT*LOCKER_KG+BAGGAGE_AT*BAGGAGE_KG)/total
	var moments := car.inertia+_moments(stock,Vector3.ZERO,origin-combined)
	moments += _moments(LOCKER_KG,LOCKER_SIZE,LOCKER_AT-combined)
	moments += _moments(BAGGAGE_KG,BAGGAGE_SIZE,BAGGAGE_AT-combined)
	car.mass = total
	car.center_of_mass = combined
	car.inertia = moments
	car.set_meta("vehicle_kind","pass_wagon")
	car.set_meta("variant_name","Гузар")
	# Conservative simple colliders stay inside the chamfered outline.
	car._add_box(LOCKER_AT+Vector3(0,0,0.095),Vector3(1.51,0.39,1.61))
	car._add_box(BAGGAGE_AT,BAGGAGE_SIZE)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.71
	# Chamfered cross-sections; the leading ramp starts behind the
	# windscreen. The rear stops before the sweeping upper tailgate lip.
	var nose := _ring(-0.446,0.83,1.265,1.345)
	var brow := _ring(-0.17,0.857,1.27,1.58)
	var peak := _ring(0.19,0.86,1.27,1.74)
	var back := _ring(1.61,0.858,1.27,1.74)
	var end := _ring(1.90,0.824,1.258,1.58)
	_cap(nose,false,IVORY)
	_bridge(nose,brow,IVORY)
	_bridge(brow,peak,IVORY)
	_bridge(peak,back,IVORY)
	_bridge(back,end,IVORY)
	_cap(end,true,IVORY)
	_box(Vector3(0,1.285,0.72),Vector3(1.733,0.048,2.29),RUBBER)
	_box(Vector3(0,1.336,0.72),Vector3(1.738,0.054,2.29),BLUE)
	_batch(car,"PassLocker",material,105.0)
	for side in [-1.0,1.0]:
		# Woven stripe and nine inset diamonds on each locker side.
		_box(Vector3(side*0.86,1.49,0.84),Vector3(0.017,0.17,1.81),BLUE)
		for i in 9:
			_diamond(side,0.04+i*0.2,0.077,0.871,IVORY)
			_diamond(side,0.04+i*0.2,0.048,0.874,CLOTH)
		for z in [-0.11,1.78]:
			_box(Vector3(side*0.88,1.39,z),Vector3(0.037,0.145,0.068),RUBBER)
			_box(Vector3(side*0.902,1.39,z),Vector3(0.015,0.052,0.047),BRASS)
		for x in [0.23,0.48,0.671]:
			_box(Vector3(side*x,1.744,0.90),Vector3(0.032,0.018,1.40),REED)
		# Two backed, strapped parcel panniers with leather loops and
		# brass buckles. Visible through the rear opening, not on the door.
		var center: float = side*0.395
		var fabric := CLOTH if side<0 else BLUE
		_box(Vector3(center,0.25,1.84),Vector3(0.756,0.36,0.55),fabric)
		_box(Vector3(center,0.38,1.84),Vector3(0.769,0.085,0.563),REED)
		for dx in [-0.228,0.228]:
			_box(Vector3(center+dx,0.257,1.84),Vector3(0.045,0.375,0.574),STRAP)
			_box(Vector3(center+dx,0.293,2.132),Vector3(0.066,0.071,0.019),BRASS)
		_box(Vector3(center,0.477,1.84),Vector3(0.237,0.025,0.047),STRAP)
		for dx in [-0.105,0.105]:
			_box(Vector3(center+dx,0.452,1.84),Vector3(0.027,0.058,0.047),STRAP)
	_batch(car,"PassStitching",material,38.0)

static func _moments(kg: float, size: Vector3, offset: Vector3) -> Vector3:
	var squares := size*size/12.0 + offset*offset
	return kg*Vector3(squares.y+squares.z,squares.x+squares.z,squares.x+squares.y)

func _ring(z: float, w: float, base: float, top: float) -> PackedVector3Array:
	var bevel := minf(0.118,(top-base)*0.5)
	return PackedVector3Array([Vector3(-w,base,z),Vector3(w,base,z),
		Vector3(w,top-bevel,z),Vector3(w-0.115,top,z),
		Vector3(-w+0.115,top,z),Vector3(-w,top-bevel,z)])

func _bridge(front: PackedVector3Array, back: PackedVector3Array, tint: Color) -> void:
	for i in front.size():
		var next := (i+1)%front.size()
		_quad(front[i],back[i],back[next],front[next],tint)

func _cap(ring: PackedVector3Array, rear: bool, tint: Color) -> void:
	for i in range(1,ring.size()-1):
		if rear: _triangle(ring[0],ring[i+1],ring[i],tint)
		else: _triangle(ring[0],ring[i],ring[i+1],tint)

func _box(at: Vector3, size: Vector3, tint: Color) -> void:
	var v := size*0.5
	var front := PackedVector3Array([at+Vector3(-v.x,-v.y,-v.z),at+Vector3(v.x,-v.y,-v.z),
		at+Vector3(v.x,v.y,-v.z),at+Vector3(-v.x,v.y,-v.z)])
	var back := front.duplicate()
	for i in 4: back[i].z += size.z
	_bridge(front,back,tint)
	_cap(front,false,tint)
	_cap(back,true,tint)

func _diamond(side: float, z: float, radius: float, offset: float, tint: Color) -> void:
	var c := Vector3(side*offset,1.49,z)
	var dy := Vector3.UP*radius
	var dz := Vector3.BACK*side*radius
	_quad(c+dy,c-dz,c-dy,c+dz,tint)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	_triangle(a,b,c,tint)
	_triangle(a,c,d,tint)

func _triangle(a: Vector3,b: Vector3,c: Vector3,tint: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	var rgb := tint.srgb_to_linear()
	for v in [a,b,c]:
		_vertices.append(v)
		_normals.append(n)
		_colors.append(rgb)

func _batch(car: Node3D, title: String, material: Material, distance: float) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var view := MeshInstance3D.new()
	view.name = title
	view.mesh = mesh
	view.material_override = material
	view.visibility_range_end = distance
	view.visibility_range_end_margin = 1.0
	if distance<100.0: view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(view)
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_colors = PackedColorArray()
