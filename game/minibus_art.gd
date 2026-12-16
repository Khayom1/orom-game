extends RefCounted
## «Роҳбалад» short-wheelbase passenger van. Original geometry, SI units,
## front -Z. No imported model or logo. Fixed trim is batched by assembly.
const Model = preload("res://game/model.gd")
const RUBBER := Color("242a30")
const CHARCOAL := Color("343c47")
const SILVER := Color("b8c6c8")
const INK := Color("21374c")
const STRIPE := Color("316679")
const CLOTH := Color("385364")
const TRIM := Color("bf8350")
const GLASS := Color(.43,.67,.74,.29)
const LAMP := Color("ece9d3")
const MARKER := Color("eda53e")
const TAIL := Color("bc241b")
const PIVOTS := [
	Vector3(-1.014,.62,-.94),Vector3(1.014,.62,-.94),
	Vector3(-1.014,.62,.18),Vector3(1.014,.62,.18),
	Vector3(0,.70,-1.30),Vector3(0,1.61,2.69)]
const TITLES := ["DoorFL","DoorFR","DoorRL","DoorRR","Hood","Tailgate"]
const WHEEL_NAMES := ["WheelFL","WheelFR","WheelRL","WheelRR"]
const RIM := Vector3(-.49,.77,-.68)
const SHIFT := Vector3(0,.14,-.20)
# Retain only these authored, immutable sections from bodies already built
# on the main thread. No preload, prefab, decoding or custom paint insertion.
const PAINT_WHITE := Color("e9e7df")
const PAINT_BEIGE := Color("b8a58c")
const FIXED_KEYS := ["outer_glass","cabin","steering","wiper_l","wiper_r","front_lights","rear_lights","wheel"]
const PAINT_KEYS := ["shell","door_fl","door_fr","door_rl","door_rr","hood","tailgate"]
const DOOR_KEYS := ["door_fl","door_fr","door_rl","door_rr"]
static var _fixed: Dictionary = {}
static var _white: Dictionary = {}
static var _beige: Dictionary = {}
var paint := Color("e4e7e3")
var _reuse := false

static func mesh_section_counts() -> Dictionary:
	return {"fixed":_fixed.size(),"white":_white.size(),"beige":_beige.size()}

func _paint_section() -> Dictionary:
	if paint==PAINT_WHITE:return _white
	if paint==PAINT_BEIGE:return _beige
	return {}

func _cached(label:String,painted:=false) -> ArrayMesh:
	if not _reuse:return null
	if painted:return _paint_section().get(label) as ArrayMesh if label in PAINT_KEYS else null
	return _fixed.get(label) as ArrayMesh if label in FIXED_KEYS else null

func _remember(label:String,mesh:ArrayMesh,painted:=false) -> void:
	if not _reuse or mesh==null:return
	if not painted:
		if label in FIXED_KEYS and not _fixed.has(label):_fixed[label]=mesh
		return
	if label not in PAINT_KEYS or (paint!=PAINT_WHITE and paint!=PAINT_BEIGE):return
	var table:=_paint_section()
	if not table.has(label):table[label]=mesh

func _mount(parent:Node3D,title:String,mesh:ArrayMesh,distance:float,shadow:=true) -> MeshInstance3D:
	# Model.finish uses these exact presentation fields. Do not move a
	# cached node or set any property on an already shared mesh/material.
	var part:=MeshInstance3D.new()
	part.name=title
	part.mesh=mesh
	part.visibility_range_end=distance
	if not shadow:part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

func build(van: RigidBody3D, body_color: Color) -> Node3D:
	paint = body_color
	_reuse=Thread.is_main_thread()
	var root := Node3D.new()
	root.name = "RohbaladArt"
	van.add_child(root)
	_shell(root)
	_cabin(root)
	_lenses(root)
	for i in 6:
		var part := Node3D.new()
		part.name = TITLES[i]
		root.add_child(part)
		if i<4: _side_door(part,i)
		elif i==4: _hood(part)
		else: _tailgate(part)
	# A single shared rotating mesh for all four rims. Local axle +X is
	# outboard on the right; rotate the left wheel's child, not its hub.
	var hub := _wheel_mesh()
	for i in 4:
		var wheel := Node3D.new()
		wheel.name = WHEEL_NAMES[i]
		van.add_child(wheel)
		var mesh := MeshInstance3D.new()
		mesh.mesh = hub
		mesh.visibility_range_end = 105
		if i%2==0: mesh.rotation.y = PI
		wheel.add_child(mesh)
		van.wheels.append(wheel)
	return root

func _shell(root: Node3D) -> void:
	var shell:=_cached("shell",true)
	var outer_glass:=_cached("outer_glass")
	if shell!=null and outer_glass!=null:
		_mount(root,"MinibusShell",shell,105)
		_mount(root,"WindscreenAndSideGlass",outer_glass,105,false)
		return
	var body := Model.new()
	body.cached_mesh=shell
	# Undertray, shell and curved roof with shallow pressed rain channels.
	body.box(Vector3(0,-.115,.10),Vector3(1.72,.19,4.99),RUBBER)
	body.box(Vector3(0,.052,.85),Vector3(1.83,.085,3.65),CHARCOAL)
	body.soft_box(Vector3(0,1.641,.85),Vector3(2.075,.23,3.81),.11,paint,"paint")
	body.soft_box(Vector3(0,1.745,.89),Vector3(1.86,.11,3.54),.052,paint,"paint")
	for x in [-.6,-.3,0,.3,.6]:
		body.box(Vector3(x,1.803,.89),Vector3(.034,.011,3.22),paint.darkened(.09),"paint")
	body.soft_box(Vector3(0,.35,-1.68),Vector3(1.99,.405,1.42),.107,paint,"paint")
	body.soft_box(Vector3(0,.018,-2.374),Vector3(2.015,.328,.22),.082,RUBBER)
	body.soft_box(Vector3(0,.025,2.694),Vector3(2.025,.267,.209),.068,RUBBER)
	body.soft_box(Vector3(0,.379,-2.391),Vector3(1.155,.364,.082),.040,RUBBER)
	for i in 5:
		body.box(Vector3(0,.245+i*.064,-2.44),Vector3(1.061,.018,.023),SILVER)
	body.box(Vector3(0,-.032,-2.498),Vector3(.50,.113,.018),SILVER)
	body.box(Vector3(0,.705,-1.266),Vector3(1.94,.093,.244),RUBBER)
	var windows := Model.new()
	windows.cached_mesh=outer_glass
	# Raked windscreen, matching A-pillars and low swept wipers.
	windows.panel(Vector3(0,1.14,-1.159), Vector3(.947,0,0),
		Vector3(0,.399,.156),GLASS,"glass")
	for side: float in [-1.0,1.0]:
		var x := 1.01*side
		body.beam(Vector3(.953*side,.658,-1.324),Vector3(.953*side,1.604,-.952),.11,.11,paint,"paint")
		for post in [-.982,.144,1.243,2.585]:
			body.box(Vector3(x*.973,.925,post),Vector3(.09,1.33,.077),paint,"paint")
		body.box(Vector3(x*.976,.464,1.931),Vector3(.111,.51,1.361),paint,"paint")
		body.box(Vector3(x*.98,.032,2.298),Vector3(.104,.469,.712),paint,"paint")
		body.box(Vector3(x*.985,.233,-2.19),Vector3(.103,.655,.414),paint,"paint")
		body.box(Vector3(x*.981,-.169,.033),Vector3(.154,.056,1.972),RUBBER)
		body.box(Vector3(x*1.012,-.199,.035),Vector3(.157,.024,1.973),SILVER)
		body.box(Vector3(x*1.033,.484,1.926),Vector3(.019,.112,1.344),STRIPE)
		body.box(Vector3(x*1.033,.566,1.926),Vector3(.018,.014,1.344),TRIM)
		body.box(Vector3(x*1.032,.334,1.759),Vector3(.018,.035,1.018),RUBBER)
		body.box(Vector3(x,.701,1.914),Vector3(.071,.064,1.348),RUBBER)
		body.box(Vector3(x,1.526,1.914),Vector3(.071,.069,1.348),RUBBER)
		body.box(Vector3(x,1.332,1.914),Vector3(.029,.023,1.348),RUBBER)
		body.box(Vector3(x,1.123,1.938),Vector3(.037,.792,.034),RUBBER)
		windows.panel(Vector3(x,1.119,1.915),Vector3(0,.4,0),Vector3(0,0,.65),GLASS,"glass")
		windows.panel(Vector3(x*.95,1.14,-1.072),Vector3(0,.36,.078),Vector3(0,0,.088),GLASS,"glass")
		for z in [-1.45,1.45]:
			# Wheel openings are cut out, not four tyres under a solid skirt.
			var last := Vector3(x*1.04,-.177,z-.49)
			for i in range(1,13):
				var t := i*PI/12
				var arc := Vector3(x*1.04,-.177+.50*sin(t),z-.49*cos(t))
				body.beam(last,arc,.126,.044,RUBBER)
				var top := Vector3(last.x*.969,.353,last.z)
				var end := Vector3(top.x,top.y,arc.z)
				if side>0: body.quad(last,arc,end,top,paint,"paint")
				else: body.quad(top,end,arc,last,paint,"paint")
				last = arc
		body.box(Vector3(side*.77,1.62,-1.058),Vector3(.112,.041,.018),MARKER)
		body.box(Vector3(side*.77,1.62,2.758),Vector3(.112,.041,.018),TAIL)
	# Unbranded physical destination plate, local service number 12.
	body.box(Vector3(0,1.625,-1.061),Vector3(.48,.184,.028),INK)
	body.box(Vector3(-.063,1.625,-1.079),Vector3(.017,.129,.011),LAMP)
	for y in [1.566,1.625,1.684]:
		body.box(Vector3(.043,y,-1.079),Vector3(.078,.013,.011),LAMP)
	for i in 2:
		body.box(Vector3(.007+i*.072,1.594+i*.06,-1.079),Vector3(.014,.06,.011),LAMP)
	_remember("shell",body.finish(root,"MinibusShell",105).mesh as ArrayMesh,true)
	_remember("outer_glass",windows.finish(root,"WindscreenAndSideGlass",105,false).mesh as ArrayMesh)

func _side_door(part: Node3D, i: int) -> void:
	var key:String=DOOR_KEYS[i]
	var cached:=_cached(key,true)
	if cached!=null:
		_mount(part,"MovingDoor",cached,105)
		return
	var m := Model.new()
	var side := -1.0 if i%2==0 else 1.0
	var width := 1.041 if i<2 else 1.008
	var z := width*.5
	var low_width := width if i<2 else .759
	m.box(Vector3(0,-.16,z),Vector3(.076,.373,width),paint,"paint")
	m.box(Vector3(0,-.572,low_width*.5),Vector3(.076,.461,low_width),paint,"paint")
	m.box(Vector3(side*.043,-.136,z),Vector3(.014,.112,width),STRIPE)
	m.box(Vector3(side*.043,-.054,z),Vector3(.014,.014,width),TRIM)
	for end in [.023,width-.023]:
		m.box(Vector3(0,.461,end),Vector3(.066,.919,.046),RUBBER)
	for y in [.047,.895]:
		m.box(Vector3(0,y,z),Vector3(.071,.064,width),RUBBER)
	m.panel(Vector3(0,.461,z),Vector3(0,.391,0),Vector3(0,0,z-.022),GLASS,"glass")
	var latch_z := .826 if i<2 else .164
	m.box(Vector3(side*.069,-.018,latch_z),Vector3(.053,.044,.144),RUBBER)
	m.box(Vector3(side*.093,-.016,latch_z),Vector3(.016,.013,.122),SILVER)
	if i<2:
		m.beam(Vector3(0,.143,.051),Vector3(.167*side,.224,-.098),.048,.044,RUBBER)
		m.soft_box(Vector3(side*.191,.277,-.086),Vector3(.164,.211,.085),.037,CHARCOAL)
		m.box(Vector3(side*.191,.277,-.041),Vector3(.139,.192,.012),SILVER)
	_remember(key,m.finish(part,"MovingDoor",105).mesh as ArrayMesh,true)

func _hood(part: Node3D) -> void:
	var cached:=_cached("hood",true)
	if cached!=null:
		_mount(part,"Bonnet",cached,105)
		return
	var m := Model.new()
	m.soft_box(Vector3(0,-.055,-.537),Vector3(1.825,.082,1.068),.037,paint,"paint",Basis(Vector3.RIGHT,-.082))
	for side in [-1,1]:
		m.box(Vector3(.582*side,-.006,-.492),Vector3(.034,.026,.917),paint.darkened(.05),"paint",Basis(Vector3.RIGHT,-.082))
	_remember("hood",m.finish(part,"Bonnet",105).mesh as ArrayMesh,true)

func _tailgate(part: Node3D) -> void:
	var cached:=_cached("tailgate",true)
	if cached!=null:
		_mount(part,"LuggageHatch",cached,105)
		return
	var m := Model.new()
	m.box(Vector3(0,-1.202,0),Vector3(1.804,.938,.082),paint,"paint")
	for side in [-1,1]:
		m.box(Vector3(.861*side,-.402,0),Vector3(.077,.796,.089),paint,"paint")
	m.box(Vector3(0,-.093,0),Vector3(1.806,.086,.092),RUBBER)
	m.box(Vector3(0,-.774,0),Vector3(1.78,.091,.094),RUBBER)
	m.panel(Vector3(0,-.426,0),Vector3(.835,0,0),Vector3(0,.308,0),GLASS,"glass")
	m.box(Vector3(0,-1.126,.049),Vector3(1.798,.113,.018),STRIPE)
	m.box(Vector3(0,-1.04,.049),Vector3(1.798,.014,.018),TRIM)
	m.box(Vector3(0,-1.235,.061),Vector3(.379,.045,.055),RUBBER)
	m.box(Vector3(0,-1.405,.047),Vector3(.501,.121,.017),SILVER)
	_remember("tailgate",m.finish(part,"LuggageHatch",105).mesh as ArrayMesh,true)

func _lenses(root: Node3D) -> void:
	var head:=_cached("front_lights")
	var tail:=_cached("rear_lights")
	if head!=null and tail!=null:
		_mount(root,"FrontLights",head,105,false)
		_mount(root,"RearLights",tail,105,false)
		return
	var front := Model.new()
	var back := Model.new()
	front.material("reflector").resource_name = "Clear lamp reflector"
	back.material("stop").resource_name = "Red lamp"
	for side in [-1,1]:
		front.soft_box(Vector3(.762*side,.417,-2.401),Vector3(.345,.171,.063),.03,LAMP,"reflector")
		front.box(Vector3(.953*side,.418,-2.397),Vector3(.049,.155,.047),MARKER)
		back.box(Vector3(.946*side,.653,2.668),Vector3(.113,.853,.121),RUBBER)
		back.box(Vector3(.946*side,.566,2.735),Vector3(.092,.537,.031),TAIL,"stop")
		back.box(Vector3(.946*side,.916,2.735),Vector3(.092,.129,.031),MARKER)
		back.box(Vector3(.946*side,1.022,2.735),Vector3(.092,.05,.031),LAMP)
	_remember("front_lights",front.finish(root,"FrontLights",105,false).mesh as ArrayMesh)
	_remember("rear_lights",back.finish(root,"RearLights",105,false).mesh as ArrayMesh)

func _wiper_pivot(root:Node3D,i:int) -> Node3D:
	var pivot:=Node3D.new()
	root.add_child(pivot)
	pivot.position=Vector3(-.428+.811*i,.747,-1.341)
	pivot.rotation.x=.374
	return pivot

func _cabin(root: Node3D) -> void:
	var cabin:=_cached("cabin")
	var wheel:=_cached("steering")
	var left:=_cached("wiper_l")
	var right:=_cached("wiper_r")
	if cabin!=null and wheel!=null and left!=null and right!=null:
		_mount(root,"CoachCabin",cabin,38,false)
		_mount(root,"Steering",wheel,22,false).position=RIM
		_mount(_wiper_pivot(root,0),"WiperL",left,30,false)
		_mount(_wiper_pivot(root,1),"WiperR",right,30,false)
		return
	var m := Model.new()
	# Four supported claim anchors at the front and first passenger row.
	# Two rows of fixed upholstered benches behind them are visual only.
	for i in 4:
		var z: float = [-.23,.86,1.653,2.36][i]
		for side in [-1,1]:
			var x: float = .49*side
			m.box(Vector3(x,.184,z),Vector3(.388,.216,.376),CHARCOAL)
			m.soft_box(Vector3(x,.315,z),Vector3(.573,.128,.525),.052,CLOTH)
			m.soft_box(Vector3(x,.676,z+.228),Vector3(.567,.712,.124),.052,CLOTH,"matte",Basis(Vector3.RIGHT,.098))
			m.soft_box(Vector3(x,1.113,z+.258),Vector3(.317,.205,.123),.049,INK)
			m.box(Vector3(x,.699,z+.162),Vector3(.372,.542,.016),STRIPE,"matte",Basis(Vector3.RIGHT,.098))
			m.box(Vector3(x,.895,z+.137),Vector3(.376,.025,.016),TRIM,"matte",Basis(Vector3.RIGHT,.098))
			m.box(Vector3(x,.803,z+.303),Vector3(.341,.069,.048),CHARCOAL)
			m.box(Vector3(x-side*.273,.578,z+.041),Vector3(.066,.061,.291),INK)
	for side in [-1,1]:
		m.rod(Vector3(side*.714,1.449,.182),Vector3(side*.714,1.449,2.45),.017,SILVER)
		for z in [.24,1.09,2.028,2.419]:
			m.rod(Vector3(side*.714,1.449,z),Vector3(side*.714,1.6,z),.013,CHARCOAL)
		m.rod(Vector3(side*.876,.213,1.225),Vector3(side*.876,1.436,1.225),.024,MARKER)
	for z in [.033,1.18,2.34]:
		m.box(Vector3(0,1.514,z),Vector3(.266,.04,.074),LAMP)
	m.soft_box(Vector3(0,.586,-.931),Vector3(1.84,.337,.445),.073,CHARCOAL)
	m.box(Vector3(0,.468,-.684),Vector3(.385,.411,.059),INK)
	m.box(Vector3(0,.536,-.639),Vector3(.312,.144,.038),RUBBER)
	for x in [-.86,-.164,.164,.86]:
		m.box(Vector3(x,.682,-.695),Vector3(.146,.077,.051),RUBBER)
		for y in [.66,.68,.7]:
			m.box(Vector3(x,y,-.665),Vector3(.122,.007,.009),SILVER)
	m.rod(Vector3(-.49,.65,-.883),RIM,.045,RUBBER)
	_remember("cabin",m.finish(root,"CoachCabin",38,false).mesh as ArrayMesh)
	var steering := Model.new()
	for i in 24:
		var a := TAU*i/24
		var b := TAU*(i+1)/24
		steering.beam(Vector3(.19*cos(a),.19*sin(a),0),Vector3(.19*cos(b),.19*sin(b),0),.04,.04,RUBBER)
	for a in [.04,PI-.04,PI*1.50]:
		steering.beam(Vector3.ZERO,Vector3(.18*cos(a),.18*sin(a),0),.036,.018,SILVER)
	steering.soft_box(Vector3.ZERO,Vector3(.178,.112,.063),.028,CHARCOAL)
	var steering_mount:=steering.finish(root,"Steering",22,false)
	steering_mount.position=RIM
	_remember("steering",steering_mount.mesh as ArrayMesh)
	for i in 2:
		var blade := Model.new()
		blade.beam(Vector3.ZERO,Vector3(-.09,.373,0),.016,.019,RUBBER)
		blade.box(Vector3(-.09,.387,-.008),Vector3(.026,.542,.016),RUBBER)
		var result:=blade.finish(_wiper_pivot(root,i),"WiperL" if i==0 else "WiperR",30,false)
		_remember("wiper_l" if i==0 else "wiper_r",result.mesh as ArrayMesh)

func _wheel_mesh() -> ArrayMesh:
	var cached:=_cached("wheel")
	if cached!=null:return cached
	var m := Model.new()
	m.rod(Vector3(-.126,0,0),Vector3(.119,0,0),.44,RUBBER,"matte",28)
	m.rod(Vector3(.114,0,0),Vector3(.136,0,0),.413,CHARCOAL,"matte",28,.37)
	m.rod(Vector3(.135,0,0),Vector3(.142,0,0),.271,SILVER,"matte",24)
	m.rod(Vector3(.143,0,0),Vector3(.150,0,0),.227,INK,"matte",24)
	for i in 8:
		var a := TAU*i/8
		m.box(Vector3(.152,.148*cos(a),.148*sin(a)),Vector3(.025,.202,.052),SILVER,"matte",Basis(Vector3.RIGHT,a))
		m.rod(Vector3(.161,.085*cos(a),.085*sin(a)),Vector3(.183,.085*cos(a),.085*sin(a)),.012,CHARCOAL,"matte",6)
	m.rod(Vector3(.155,0,0),Vector3(.184,0,0),.071,SILVER,"matte",16)
	var holder := Node3D.new()
	var result := m.finish(holder,"SteelRim").mesh as ArrayMesh
	holder.free()
	_remember("wheel",result)
	return result
