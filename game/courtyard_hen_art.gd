extends RefCounted
## Original village hens: layered contour feathers, eyes, comb, face, articulated feet.
## Root on the ground, local negative Z forward; original stylized proportions.
const Model = preload("res://game/model.gd")
const PAL := [
	[Color("a1522a"),Color("d5a568"),Color("703b2a"),Color("34343a")],
	[Color("d2d0b6"),Color("eee2bf"),Color("aaa185"),Color("6e6e6c")],
	[Color("404750"),Color("6e6964"),Color("353b41"),Color("242833")]]
const BILL := Color("d9ac52")
const FEET := Color("a88552")
const COMB := Color("aa392d")
const EYE := Color("d7a450")

static func _point(center: Vector3, radii: Vector3, row: int, col: int, rows: int, sides: int) -> Vector3:
	var a := PI*float(row)/rows
	var b := TAU*float(col)/sides
	return center+radii*Vector3(sin(a)*cos(b),cos(a),sin(a)*sin(b))

static func _egg(m: RefCounted, center: Vector3, radii: Vector3, hue: Color, rows: int, sides: int) -> void:
	for c in sides:
		m.triangle(center+Vector3.UP*radii.y,_point(center,radii,1,c,rows,sides),_point(center,radii,1,c+1,rows,sides),hue.lightened(.055))
		for r in range(1,rows-1):
			m.quad(_point(center,radii,r,c,rows,sides),_point(center,radii,r+1,c,rows,sides),
				_point(center,radii,r+1,c+1,rows,sides),_point(center,radii,r,c+1,rows,sides),
				hue.lerp(hue.darkened(.20),float(r)/rows))
		m.triangle(_point(center,radii,rows-1,c,rows,sides),center-Vector3.UP*radii.y,
			_point(center,radii,rows-1,c+1,rows,sides),hue.darkened(.20))

static func _plume(m: RefCounted, a: Vector3, b: Vector3, width: float, shade: Color) -> void:
	var rise := b-a
	var cross := Vector3.RIGHT*width
	var mid := a+rise*.56
	m.triangle(a,mid+cross,mid+Vector3.UP*.010,shade)
	m.triangle(a,mid+Vector3.UP*.010,mid-cross,shade.darkened(.13))
	m.triangle(mid+cross,b,mid+Vector3.UP*.010,shade)
	m.triangle(mid+Vector3.UP*.010,b,mid-cross,shade.darkened(.13))
	m.triangle(mid+cross,mid-cross,b,shade.darkened(.22))
	m.triangle(a,mid-cross,mid+cross,shade.darkened(.20))

static func _joint(parent: Node3D, title: String, local: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = title
	pivot.position = local
	parent.add_child(pivot)
	return pivot

static func build(root: Node3D, variant: int) -> Dictionary:
	var colors: Array = PAL[clampi(variant,0,PAL.size()-1)]
	var rig := _joint(root,"BodySuspension",Vector3(0,.235,.022))
	var trunk := Model.new()
	_egg(trunk,Vector3(0,0,.026),Vector3(.115,.107,.214),colors[0],5,12)
	_egg(trunk,Vector3(0,-.021,-.108),Vector3(.092,.086,.103),colors[1],4,10)
	for i in 5:
		var spread := float(i-2)
		_plume(trunk,Vector3(spread*.021,.028,.158),
			Vector3(spread*.037,.147-absf(spread)*.017,.32-absf(spread)*.020),.027,colors[3].lightened(i*.021))
	trunk.finish(rig,"FeatheredBody",44,false)
	var head := _joint(rig,"ForageNeck",Vector3(0,.025,-.107))
	var face := Model.new()
	_egg(face,Vector3(0,.062,-.048),Vector3(.051,.084,.065),colors[1],4,9)
	_egg(face,Vector3(0,.127,-.075),Vector3(.045,.052,.058),colors[1],4,10)
	face.rod(Vector3(0,.113,-.107),Vector3(0,.100,-.170),.024,BILL,"matte",7,.003)
	face.rod(Vector3(0,.103,-.117),Vector3(0,.097,-.160),.017,BILL.darkened(.18),"matte",6,.003)
	for i in 4:
		_plume(face,Vector3(0,.165,-.045-i*.021),Vector3(0,.205+.014*sin(i*.92),-.046-i*.022),.012,COMB.lightened(i*.025))
	for side: float in [-1,1]:
		face.rod(Vector3(.038*side,.135,-.086),Vector3(.046*side,.135,-.086),.011,EYE,"matte",7)
		face.rod(Vector3(.046*side,.135,-.087),Vector3(.048*side,.135,-.087),.007,Color("261a16"),"matte",6)
		face.triangle(Vector3(.049*side,.138,-.090),Vector3(.049*side,.138,-.086),Vector3(.049*side,.142,-.088),Color("fff0d2"))
		_plume(face,Vector3(.021*side,.096,-.118),Vector3(.018*side,.063,-.111),.014,COMB.darkened(.095))
	face.finish(head,"HeadAndComb",38,false)
	var wings: Array[Node3D] = []
	var feet: Array[Node3D] = []
	for side: float in [-1,1]:
		var wing := _joint(rig,"Wing",Vector3(.071*side,.005,-.051))
		var cover := Model.new()
		_egg(cover,Vector3(.018*side,-.006,.063),Vector3(.048,.074,.132),colors[2],4,10)
		for i in 5:
			var row := float(i)
			_plume(cover,Vector3((.034+row*.003)*side,-.046+.020*row,.020),
				Vector3((.054-row*.002)*side,-.026+.019*row,.142+.012*row),.015,colors[1].lerp(colors[3],.53+.057*row))
		cover.finish(wing,"LayeredFlightFeathers",35,false)
		wings.append(wing)
		var foot := _joint(root,"Foot",Vector3(.064*side,0,.029))
		var toes := Model.new()
		toes.rod(Vector3(0,.016,0),Vector3(0,.154,.019),.012,FEET,"matte",6,.016)
		for toe in 3:
			var off := float(toe-1)
			toes.rod(Vector3(0,.013,0),Vector3(off*.024,.010,-.052+.014*absf(off)),.006,FEET.lightened(.10),"matte",5,.003)
		toes.rod(Vector3(0,.013,0),Vector3(.012*-side,.009,.024),.005,FEET,"matte",5,.003)
		toes.finish(foot,"ToesAndShin",27,false)
		feet.append(foot)
	return {"trunk":rig,"head":head,"wings":wings,"feet":feet}

static func perch(root: Node3D) -> void:
	# A visible roost for the local hens, not a player collider or prop pickup.
	var stand := Model.new()
	var wood := Color("896445")
	for z in [-.43,.43]:
		stand.beam(Vector3(-.095,.013,z+.051),Vector3(0,.382,z),.060,.063,wood)
		stand.beam(Vector3(.092,.013,z-.047),Vector3(0,.382,z),.060,.063,wood.darkened(.085))
		stand.box(Vector3(0,.09,z),Vector3(.21,.025,.055),wood.darkened(.10))
	stand.box(Vector3(0,.385,0),Vector3(.101,.060,1.14),wood.lightened(.075))
	stand.box(Vector3(-.037,.417,0),Vector3(.014,.004,1.09),wood.darkened(.13))
	stand.finish(root,"Гӯшаи мурғон",44,false)
