extends Node3D
## Three timber cottages with a shared entrance hall and two private rooms each.
## World-space landing points are also used by the occupants and the phone map.
const Shore = preload("res://game/shore.gd")
const Model = preload("res://game/model.gd")
const Door = preload("res://game/sliding_door.gd")
const TITLES := ["ЧИНОР", "НАСИМ", "САДАФ"]
const ACCENTS := [Color("366659"), Color("28576b"), Color("984b39")]
const TRIM := Color("513527")
const WOOD := Color("a2734a")
const PLASTER := Color("eee3ca")
const BRASS := Color("ce9e58")
const LINEN := Color("f3ead4")
const FRAME := Color("292929")
const FAR := 96.0

signal door_sound(at: Vector3, opening: bool)
var doors: Array[Door] = []
var rooms: Array[Node3D] = []
var benches: Array[Node3D] = []
var lights: Array[OmniLight3D] = []
var light_materials: Array[StandardMaterial3D] = []
var cabins: Array[Node3D] = []
var room_names: Array[String] = []
var marker_perches: Array[Vector3] = []
var quality := 1

func _ready() -> void:
	for i in Shore.CABIN_X.size(): _build_cabin(i)

func cabin_index(pos: Vector3) -> int:
	for i in cabins.size():
		var p := pos - cabins[i].global_position
		if absf(p.x)<4.02 and p.z > -3.04 and p.z < 3.6 and p.y < 3.1 and p.y > -0.4:
			return i
	return -1

func under_roof(pos: Vector3) -> bool:
	for cabin in cabins:
		var p := pos - cabin.global_position
		if absf(p.x) < 4.28 and p.z > -5.14 and p.z < 3.85 and p.y < 3.0:
			return true
	return false

func light_scene(state: Dictionary, observer: Vector3) -> void:
	var level := clampf(maxf(1.0-state.daylight, state.cloud * 0.77),0.0,1.0)
	for mat in light_materials: mat.emission_energy_multiplier = 0.16 + 2.6 * level
	for lamp in lights:
		var inside: bool = lamp.get_meta("inside",false)
		var distance := observer.distance_to(lamp.global_position)
		lamp.visible = distance < (13.0 if inside else 25.0) and (inside or level>0.32)
		if quality == 0 and distance > 8.0: lamp.visible = false
		if lamp.visible:
			lamp.light_energy = (0.79+level*1.55) if inside else (level*2.1)

func passage(at: Vector3, next: Vector3) -> void:
	if at.z < 15.5 or at.z > 24 or at.x > 11 or at.x < -21: return
	for door in doors:
		var p := door.global_position
		if absf(at.x-p.x) > 1.29 or absf(at.z-p.z) > 1.56: continue
		if absf(next.x-p.x) < 1.12 and (absf(next.z-p.z) < absf(at.z-p.z) or (next.z-p.z)*(at.z-p.z)<=0.0):
			door.request_passage()

func _door(cabin: Node3D, at: Vector3, width: float, side: float) -> void:
	var door := Door.new()
	door.position = at
	cabin.add_child(door)
	door.setup(width,side,Color("c4aa8e"))
	door.moved.connect(func(p: Vector3, opening: bool): door_sound.emit(p,opening))
	doors.append(door)

func _lamp(cabin: Node3D, art: RefCounted, at: Vector3, inside: bool) -> void:
	art.rod(at-Vector3.UP*0.155,at+Vector3.UP*0.155,0.103,Color("f8cf96"),"glow",10)
	for h in [-0.16,0.16]:
		art.rod(at+Vector3.UP*(h-0.019),at+Vector3.UP*(h+0.019),0.125,FRAME,"metal")
	for side in [-1,1]:
		art.box(at+Vector3(0.095*side,0,0),Vector3(0.021,0.32,0.022),FRAME)
	var lamp := OmniLight3D.new()
	lamp.position = at+Vector3.DOWN*0.19
	lamp.light_color = Color("ffc276")
	lamp.omni_range = 4.3 if inside else 5.8
	lamp.omni_attenuation = 1.12
	lamp.shadow_enabled = false
	lamp.set_meta("inside",inside)
	cabin.add_child(lamp)
	lights.append(lamp)

func _seat(parent: Node3D, at: Vector3) -> Node3D:
	var seat := Node3D.new()
	seat.position = at
	seat.set_meta("facing",0.0)
	seat.add_to_group("orom_seat")
	parent.add_child(seat)
	return seat

func _solid(art: RefCounted, body: StaticBody3D, at: Vector3, size: Vector3, color: Color, kind := "matte") -> void:
	art.box(at,size,color,kind)
	Model.collider(body,at,size)

func _build_cabin(index: int) -> void:
	var cabin := Node3D.new()
	cabin.position = Vector3(Shore.CABIN_X[index],Shore.CABIN_LEVEL,Shore.CABIN_Z)
	cabin.name = TITLES[index]
	add_child(cabin)
	cabins.append(cabin)
	var structure := Model.new()
	var furnishings := Model.new()
	var glass := Model.new()
	var body := StaticBody3D.new()
	cabin.add_child(body)
	var accent: Color = ACCENTS[index]
	# Plinth and porch share a flush, accessible threshold with the graded site.
	_solid(structure,body,Vector3(0,-0.155,-0.68),Vector3(8.28,0.34,8.7),Color("e5c6a7"),"deck")
	for side in [-1,1]:
		var x: float = 4.0 * side
		_solid(structure,body,Vector3(x,1.47,0.28),Vector3(0.16,2.94,6.68),Color("dbb38f"),"cedar")
		for z in [-4.85,-3.02,0.0,3.54]:
			_solid(structure,body,Vector3(x,1.46,z),Vector3(0.235,2.93,0.23),TRIM)
		for z in [-4.73,-3.17]:
			structure.beam(Vector3(x,2.2,z),Vector3(x-side*0.58,2.88,z),0.14,0.14,WOOD)
		# Windows face the lake and open to the hall.
		var mid: float = side*2.42
		for y in [0.39, 2.65]:
			structure.box(Vector3(mid,y,-3),Vector3(3.14,0.77 if y<1 else 0.65,0.15),Color("e8c6a5"),"cedar")
		Model.collider(body,Vector3(mid,1.47,-3),Vector3(3.14,2.94,0.15))
		for offset in [-1.41,1.41]:
			structure.box(Vector3(mid+offset,1.54,-3),Vector3(0.32,1.62,0.16),accent)
		for offset in [-1.22,0.0,1.22]:
			structure.box(Vector3(mid+offset,1.55,-3),Vector3(0.069,1.65,0.14),TRIM)
		for h in [0.79, 1.92, 2.32]:
			structure.box(Vector3(mid,h,-3),Vector3(2.58,0.063,0.15),TRIM)
		structure.box(Vector3(mid,0.745,-3.04),Vector3(2.8,0.09,0.3),WOOD)
		glass.panel(Vector3(mid,1.55,-3),Vector3.RIGHT*1.25,Vector3.UP*0.78,Color(0.40,0.64,0.69,0.24),"glass")
		for offset in [-1.07,1.07]:
			for fold in 4:
				furnishings.rod(Vector3(mid+offset+fold*0.062-0.096,0.73,-2.84),Vector3(mid+offset+fold*0.062-0.096,2.38,-2.84),0.062,LINEN,"matte",5,0.041)
		# Sliding bedroom door is independent of the main entry.
		_door(cabin, Vector3(side*2.0,0.0,-0.151),1.6,side)
		_solid(structure,body,Vector3(side*3.39,1.45,0),Vector3(1.20,2.9,0.14),PLASTER)
		structure.box(Vector3(side*2.0,2.56,0),Vector3(1.6,0.77,0.14),PLASTER)
		structure.box(Vector3(side*2.0,2.25,-0.12),Vector3(1.82,0.09,0.15),TRIM)
		var number := "%d" % (1+rooms.size())
		Model.sign_text(cabin,Vector3(side*2.0,2.48,-0.09),"ҲУҶРАИ " + number,0.129,TRIM)
		var bed_x: float = 2.0*side
		_bed(furnishings,body,bed_x,accent)
		_lamp(cabin,furnishings,Vector3(bed_x+side*1.06,1.48,3.13),true)
		rooms.append(_seat(cabin, Vector3(bed_x,0.02,1.018)))
		room_names.append(TITLES[index].capitalize() + " · " + number)
		# Faceted roof with actual ridge, timber fascia and a recessed canopy.
		var tilt := Basis(Vector3.BACK,-side*0.385)
		structure.box(Vector3(side*2.29,3.86,-0.65),Vector3(5.02,0.15,9.50),Color("85888c"),"slate",tilt)
		for z in [-5.33,3.99]:
			structure.box(Vector3(side*2.29,3.79,z),Vector3(5.02,0.23,0.23),TRIM,"matte",tilt)
		for z in [-4.68,-3.1,-1.41,0.12,1.66,3.39]:
			structure.box(Vector3(side*2.08,3.80,z),Vector3(4.60,0.21,0.13),WOOD,"matte",tilt)
		structure.box(Vector3(side*4.06,2.89,-0.65),Vector3(0.19,0.20,9.38),TRIM)
		# Porch railing, opening in line with the centre door.
		var rail_x: float = side*2.68
		for h in [0.19,0.92]:
			structure.box(Vector3(rail_x,h,-4.84),Vector3(2.78,0.097,0.127),WOOD)
		for k in 11:
			structure.box(Vector3(side*(1.35+k*0.26),0.55,-4.84),Vector3(0.063,0.74,0.067),accent)
		Model.collider(body,Vector3(rail_x,0.48,-4.84),Vector3(2.78,0.98,0.14))
		marker_perches.append(cabin.global_position+Vector3(rail_x,0.99,-4.84))
	_solid(structure,body,Vector3(0,1.48,3.55),Vector3(8.1,2.96,0.16),Color("dec6a4"),"cedar")
	_solid(structure,body,Vector3(0,1.46,1.8),Vector3(0.14,2.92,3.5),PLASTER)
	_solid(structure,body,Vector3(0,1.46,0),Vector3(2.4,2.92,0.14),PLASTER)
	_solid(structure,body,Vector3(0,2.91,0),Vector3(8.07,0.16,7.12),Color("dcba96"),"cedar")
	structure.triangle(Vector3(4.05,2.89,-3.1),Vector3(0,4.68,-3.1),Vector3(-4.05,2.89,-3.1),Color("e9c897"),"cedar")
	structure.triangle(Vector3(-4.05,2.89,3.5),Vector3(0,4.68,3.5),Vector3(4.05,2.89,3.5),Color("dec7a1"),"cedar")
	structure.box(Vector3(0,4.78,-0.66),Vector3(0.21,0.13,9.52),TRIM)
	structure.box(Vector3(0,2.88,-4.86),Vector3(8.36,0.21,0.21),TRIM)
	structure.box(Vector3(0,2.52,-3.0),Vector3(1.73,0.68,0.18),accent)
	structure.box(Vector3(0,2.22,-3.14),Vector3(2.02,0.095,0.12),TRIM)
	structure.box(Vector3(0,2.59,-4.98),Vector3(2.54,0.48,0.12),accent)
	Model.sign_text(cabin,Vector3(0,2.6,-5.049),TITLES[index],0.29,LINEN)
	_door(cabin,Vector3(0,0,-3.15),1.72,1)
	_lamp(cabin,structure,Vector3(-1.08,2.06,-3.31),false)
	_lamp(cabin,furnishings,Vector3(0,2.52,-1.43),true)
	_hall(furnishings,body,accent)
	_bench(furnishings,body,Vector3(-2.48,0,-3.49),accent)
	benches.append(_seat(cabin,Vector3(-2.48,0.02,-4.08)))
	_pot(furnishings,Vector3(3.38,0.019,-3.80),accent)
	_pot(furnishings,Vector3(-3.53,0.019,-1.97),accent)
	Model.collider(body,Vector3(3.38,0.23,-3.80),Vector3(0.46,0.45,0.46))
	Model.collider(body,Vector3(-3.53,0.23,-1.97),Vector3(0.46,0.45,0.46))
	structure.finish(cabin,"Боми шиферӣ ва айвон",FAR)
	furnishings.finish(cabin,"Мебел ва рӯйпӯш",33.0)
	glass.finish(cabin,"Тиреза",46.0,false)
	light_materials.append(structure.material("glow"))
	light_materials.append(furnishings.material("glow"))

func _bed(art: RefCounted, body: StaticBody3D, x: float, accent: Color) -> void:
	var center := Vector3(x,0.25,2.39)
	_solid(art,body,center,Vector3(1.49,0.29,1.97),TRIM)
	art.box(Vector3(x,0.60,3.37),Vector3(1.61,1.14,0.12),WOOD,"deck")
	art.soft_box(Vector3(x,0.417,2.39),Vector3(1.44,0.17,1.94),0.068,LINEN)
	art.soft_box(Vector3(x,0.50,2.16),Vector3(1.47,0.09,1.39),0.043,accent)
	for z in [1.59,1.65,2.70]:
		art.box(Vector3(x,0.548,z),Vector3(1.42,0.009,0.018),Color("ebbb7d"))
	art.soft_box(Vector3(x,0.584,3.046),Vector3(1.03,0.16,0.46),0.075,LINEN)
	var side := signf(x)
	_solid(art,body,Vector3(x+side*1.16,0.33,3.02),Vector3(0.61,0.64,0.66),WOOD,"cedar")
	art.box(Vector3(x+side*1.16,0.692,3.05),Vector3(0.23,0.061,0.32),accent,"matte",Basis(Vector3.UP,0.15))
	art.box(Vector3(x+side*1.16,0.739,3.03),Vector3(0.22,0.043,0.32),PLASTER)
	art.box(Vector3(x,1.89,3.43),Vector3(1.57,0.82,0.057),TRIM)
	art.box(Vector3(x,1.89,3.39),Vector3(1.45,0.69,0.031),Color("86a5a0"))
	for j in 5:
		var px := x + 0.235*(j-2)
		art.triangle(Vector3(px+0.23,1.62,3.36-j*0.001),Vector3(px,2.01+sin(j*2.0)*0.1,3.36-j*0.001),Vector3(px-0.23,1.62,3.36-j*0.001),accent.lightened(j*0.083))

func _hall(art: RefCounted, body: StaticBody3D, accent: Color) -> void:
	# Small framed textile above the woven runner.
	art.box(Vector3(0,1.61,-0.097),Vector3(1.36,1.03,0.04),TRIM)
	art.box(Vector3(0,1.61,-0.128),Vector3(1.28,0.94,0.026),Color("873422"))
	for i in range(-1,2):
		for j in range(-1,2):
			var origin := Vector3(0.39*i,1.61+0.28*j,-0.152)
			art.box(origin,Vector3(0.18,0.18,0.01),BRASS,"matte",Basis(Vector3.BACK,PI/4.0))
			art.box(origin+Vector3.FORWARD*0.012,Vector3(0.157,0.157,0.009),LINEN)
			art.box(origin+Vector3.FORWARD*0.02,Vector3(0.092,0.092,0.009),accent,"matte",Basis(Vector3.BACK,PI/4.0))
	# Woven diamond motifs in the hall lead into the two rooms.
	art.box(Vector3(0,0.028,-1.5),Vector3(4.91,0.016,1.56),Color("822e22"))
	art.box(Vector3(0,0.04,-1.5),Vector3(4.75,0.009,1.45),accent)
	for k in range(-3,4):
		var center := Vector3(k*0.62,0.05,-1.50)
		for i in 3:
			var r := 0.421-i*0.113
			art.box(center+Vector3.UP*(i*0.004),Vector3(r,0.005,r),[BRASS,Color("892f24"),LINEN][i],"matte",Basis(Vector3.UP,PI/4))
	for side in [-1,1]:
		art.box(Vector3(0,0.051,-1.5+0.55*side),Vector3(4.64,0.008,0.035),LINEN)
	_solid(art,body,Vector3(3.48,0.44,-1.35),Vector3(0.75,0.87,1.86),TRIM,"cedar")
	art.box(Vector3(3.48,0.904,-1.35),Vector3(0.82,0.07,1.94),WOOD)
	for i in 3:
		art.rod(Vector3(3.3,0.94,-1.85+i*0.24),Vector3(3.3,1.02,-1.85+i*0.24),0.049,LINEN,"matte",12,0.08)
	art.rod(Vector3(3.53,0.94,-1.14),Vector3(3.53,1.17,-1.14),0.124,accent,"matte",12,0.065)
	art.rod(Vector3(3.53,1.05,-1.14),Vector3(3.49,1.19,-0.91),0.062,BRASS,"metal",8,0.037)

func _bench(art: RefCounted, body: StaticBody3D, p: Vector3, color: Color) -> void:
	_solid(art,body,p+Vector3.UP*0.38,Vector3(1.64,0.13,0.48),WOOD,"cedar")
	for side in [-1,1]:
		for edge in [-1,1]:
			art.box(p+Vector3(side*0.7,0.2,edge*0.17),Vector3(0.091,0.4,0.098),TRIM)
		art.box(p+Vector3(side*0.68,0.638,0.206),Vector3(0.081,0.66,0.089),TRIM)
	art.box(p+Vector3(0,0.799,0.221),Vector3(1.65,0.265,0.088),color)
	art.soft_box(p+Vector3.UP*0.484,Vector3(1.61,0.08,0.47),0.031,LINEN)

func _pot(art: RefCounted, at: Vector3, accent: Color) -> void:
	art.rod(at,at+Vector3.UP*0.41,0.18,Color("b15e39"),"matte",12,0.25)
	art.rod(at+Vector3.UP*0.36,at+Vector3.UP*0.43,0.275,Color("de9c6c"),"matte",12)
	for j in 11:
		var stem := at+Vector3.UP*0.42
		var tip := stem+Vector3(0.34*cos(j*2.4),0.48+0.22*sin(j*4.6),0.34*sin(j*2.4))
		art.rod(stem,tip,0.057,Color("4c7139") if j%2 else accent,"matte",5,0.008)
		if j % 3 == 0: art.rod(tip,tip+Vector3.UP*0.092,0.048,Color("e49e43"),"matte",6,0.074)
