extends RefCounted
## Корвон: original cab-over crew truck. Metres, -Z forward. Body, drop
## gate, service panel and wheel sets are authored here, not a scaled pickup.
const Geometry = preload("res://game/model.gd")
const Templates=preload("res://game/fleet_art_templates.gd")
const HUBS:=["AxleHub0","AxleHub1","AxleHub2","AxleHub3"]
const TITLES := ["CabLeft","CabRight","CrewLeft","CrewRight","Service","DropGate"]
const PIVOTS := [
	Vector3(-.928,.694,-2.38),Vector3(.928,.694,-2.38),
	Vector3(-.928,.694,-1.211),Vector3(.928,.694,-1.211),
	Vector3(0,.652,-2.596),Vector3(0,.288,2.517)]
const SHIFT := Vector3(0,.182,-1.66)
const RIM := Vector3(-.49,.812,-2.14)
const GRIP := Color("20262d")
const FRAME := Color("343d44")
const DARK := Color("17202b")
const ALLOY := Color("b9c5ca")
const GALV := Color("92a2ab")
const LINER := Color("586872")
const SAFETY := Color("db952d")
const RED := Color("b72121")
const PANEL := Color("e2e7e4")
const CLOTH := Color("425c66")
const EARTH := Color("977457")
const GLASS := Color(.42,.65,.75,.28)
var enamel: Color
static var _shared_crate:ArrayMesh

func build(truck: RigidBody3D, color: Color) -> Node3D:
	var baked:=Templates.adopted_shell(truck,"light_truck","KorvonArt",HUBS)
	return baked if baked!=null else build_original(truck,color)

func build_original(truck:RigidBody3D,color:Color)->Node3D:
	enamel = color
	var root := Node3D.new()
	root.name = "KorvonArt"
	truck.add_child(root)
	_cab(root)
	_deck(root)
	_lighting(root)
	_cockpit(root)
	for i in 6:
		var pivot := Node3D.new()
		pivot.name = TITLES[i]
		root.add_child(pivot)
		if i<4: _door(pivot,i)
		elif i==4: _service_panel(pivot)
		else: _tailgate(pivot)
	var front := _rim(false)
	var twins := _rim(true)
	for i in 4:
		var hub := Node3D.new()
		hub.name = "AxleHub"+str(i)
		truck.add_child(hub)
		var tire := MeshInstance3D.new()
		tire.name = "SteerTire" if i<2 else "TwinTires"
		tire.mesh = front if i<2 else twins
		if i%2==0: tire.rotation.y = PI
		tire.visibility_range_end = 108
		hub.add_child(tire)
		truck.wheels.append(hub)
	return root

func _cab(root: Node3D) -> void:
	var m := Geometry.new()
	m.soft_box(Vector3(0,1.557,-1.19),Vector3(1.906,.182,2.425),.076,enamel,"paint")
	for x in [-.53,-.265,0,.265,.53]:
		m.box(Vector3(x,1.646,-1.08),Vector3(.03,.018,1.791),enamel.darkened(.085),"paint")
	m.soft_box(Vector3(0,.16,-2.397),Vector3(1.845,.975,.336),.073,enamel,"paint")
	m.soft_box(Vector3(0,-.143,-2.57),Vector3(1.93,.273,.209),.062,FRAME)
	m.box(Vector3(0,-.149,-2.68),Vector3(.451,.113,.015),PANEL)
	for s: float in [-1,1]:
		var x := .907*s
		m.box(Vector3(x,.303,-2.25),Vector3(.09,.717,.384),enamel,"paint")
		m.box(Vector3(x*.997,.593,-.075),Vector3(.091,.958,.139),enamel,"paint")
		m.box(Vector3(x,.814,-1.225),Vector3(.079,1.393,.085),enamel,"paint")
		m.box(Vector3(x,1.096,-.047),Vector3(.079,.965,.106),enamel,"paint")
		m.beam(Vector3(.87*s,.638,-2.524),Vector3(.87*s,1.51,-2.301),.095,.082,enamel,"paint")
		for z in [-.51,-2.073]:
			m.box(Vector3(.931*s,-.071,z),Vector3(.211,.146,.607),FRAME)
			m.box(Vector3(.931*s,.013,z),Vector3(.213,.023,.59),GALV)
			for strip in [-.216,-.111,0,.111,.216]:
				m.box(Vector3(.931*s,.026,z+strip),Vector3(.192,.011,.012),GRIP)
		m.box(Vector3(.734*s,1.552,-2.408),Vector3(.103,.052,.024),SAFETY)
		m.box(Vector3(.717*s,-.129,-2.683),Vector3(.197,.076,.022),DARK)
	m.box(Vector3(0,.636,-2.512),Vector3(1.777,.075,.135),GRIP)
	m.box(Vector3(0,.205,-1.266),Vector3(1.82,.064,2.384),FRAME)
	m.box(Vector3(0,.522,-.03),Vector3(1.818,.714,.098),enamel,"paint")
	m.box(Vector3(0,1.422,-.03),Vector3(1.81,.129,.096),enamel,"paint")
	for x in [-.828,0,.828]:
		m.box(Vector3(x,1.117,-.036),Vector3(.044,.534,.049),GRIP)
	m.finish(root,"ForwardCab",108)
	var glass := Geometry.new()
	glass.panel(Vector3(0,1.067,-2.423),Vector3(.843,0,0),Vector3(0,.419,.103),GLASS,"glass")
	glass.panel(Vector3(0,1.118,-.02),Vector3(.852,0,0),Vector3(0,.254,0),GLASS,"glass")
	glass.finish(root,"CabGlass",94,false)

func _deck(root: Node3D) -> void:
	var m := Geometry.new()
	# Ladder frame and separate bolt-on galvanized platform.
	for side: float in [-1,1]:
		m.box(Vector3(.531*side,-.085,-.038),Vector3(.109,.223,4.971),FRAME)
	for z in [-2,-.374,.378,1.425,2.252]:
		m.box(Vector3(0,-.09,z),Vector3(1.065,.121,.087),DARK)
	m.box(Vector3(0,.197,1.323),Vector3(1.914,.156,2.32),GALV)
	for x in range(-5,6):
		m.box(Vector3(x*.162,.277,1.33),Vector3(.021,.009,2.22),LINER)
	m.box(Vector3(0,.478,.163),Vector3(1.926,.443,.093),PANEL,"paint")
	m.box(Vector3(0,1.443,.163),Vector3(1.872,.063,.066),FRAME)
	for x in [-.896,-.425,0,.425,.896]:
		m.box(Vector3(x,.994,.163),Vector3(.042,.923,.061),FRAME)
	for y in [.82,1.025,1.231]:
		m.box(Vector3(0,y,.166),Vector3(1.792,.034,.047),GALV)
	for side: float in [-1,1]:
		var x := .936*side
		m.box(Vector3(x,.495,1.334),Vector3(.062,.423,2.282),PANEL,"paint")
		for y in [.308,.487,.665]:
			m.box(Vector3(x*1.033,y,1.333),Vector3(.022,.039,2.29),GALV)
		for z in [.236,.778,1.343,1.91,2.448]:
			m.box(Vector3(x*1.044,.481,z),Vector3(.024,.423,.029),LINER)
			m.box(Vector3(x*1.046,.264,z),Vector3(.063,.062,.123),FRAME)
		for z in [.347,2.26]:
			m.box(Vector3(x*1.034,.401,z),Vector3(.027,.045,.081),SAFETY)
		m.box(Vector3(.806*side,-.192,1.939),Vector3(.47,.423,.039),GRIP)
		# Fenders: keep the loading deck high and wheel wells open below it.
		for z in [-1.325,1.445]:
			var prev := Vector3(.808*side,-.247,z-.449)
			for i in range(1,11):
				var a := PI*i/10
				var pt := Vector3(.808*side,-.247+.443*sin(a),z-.449*cos(a))
				m.beam(prev,pt,.435,.042,FRAME)
				prev = pt
	m.soft_box(Vector3(-.734,-.112,.508),Vector3(.349,.385,.679),.046,LINER)
	for z in [.341,.677]:
		m.box(Vector3(-.734,-.111,z),Vector3(.362,.391,.037),FRAME)
	m.box(Vector3(.747,-.105,.51),Vector3(.374,.364,.708),FRAME)
	m.box(Vector3(.944,-.113,.51),Vector3(.025,.309,.655),LINER)
	m.box(Vector3(.96,-.083,.51),Vector3(.022,.078,.102),ALLOY)
	m.box(Vector3(0,-.227,2.458),Vector3(1.893,.118,.114),FRAME)
	m.box(Vector3(0,.007,2.47),Vector3(.468,.138,.043),PANEL)
	m.finish(root,"PlatformAndRails",108)

func _door(pivot: Node3D, i: int) -> void:
	var m := Geometry.new()
	var s := -1.0 if i%2==0 else 1.0
	var length := 1.094 if i<2 else 1.053
	var z := length*.5
	m.box(Vector3(0,-.239,z),Vector3(.069,.466,length),enamel,"paint")
	m.box(Vector3(.037*s,-.298,z),Vector3(.017,.066,length),GRIP)
	for end in [.023,length-.023]:
		m.box(Vector3(0,.392,end),Vector3(.061,.786,.048),enamel,"paint")
	for y in [.012,.759]:
		m.box(Vector3(0,y,z),Vector3(.071,.042,length),GRIP)
	m.panel(Vector3(0,.391,z),Vector3(0,.371,0),Vector3(0,0,z-.018),GLASS,"glass")
	m.box(Vector3(.055*s,-.076,.862),Vector3(.06,.053,.163),GRIP)
	m.box(Vector3(.087*s,-.069,.862),Vector3(.009,.022,.121),ALLOY)
	if i<2:
		m.beam(Vector3(.011*s,.135,.136),Vector3(.196*s,.241,-.088),.037,.031,FRAME)
		m.soft_box(Vector3(.196*s,.26,-.105),Vector3(.148,.297,.072),.032,DARK)
		m.box(Vector3(.196*s,.26,-.068),Vector3(.124,.273,.015),GALV)
	m.finish(pivot,"CrewPanel",108)

func _service_panel(pivot: Node3D) -> void:
	var m := Geometry.new()
	m.soft_box(Vector3(0,-.295,0),Vector3(1.067,.556,.067),.032,enamel,"paint")
	m.box(Vector3(0,-.33,-.037),Vector3(.886,.231,.042),DARK)
	for y in [-.236,-.298,-.36,-.422]:
		m.box(Vector3(0,y,-.064),Vector3(.891,.019,.019),GALV)
	m.finish(pivot,"FrontVents",108)

func _tailgate(pivot: Node3D) -> void:
	var m := Geometry.new()
	m.box(Vector3(0,.21,0),Vector3(1.899,.424,.075),PANEL,"paint")
	for y in [.024,.197,.395]:
		m.box(Vector3(0,y,.039),Vector3(1.892,.031,.028),GALV)
	for s: float in [-1,1]:
		for x in [.221,.541,.873]:
			m.box(Vector3(s*x,.214,.047),Vector3(.041,.414,.021),LINER)
		m.box(Vector3(.778*s,.309,.073),Vector3(.217,.043,.04),GRIP)
		m.box(Vector3(.636*s,.115,.044),Vector3(.34,.041,.027),RED)
	m.box(Vector3(0,.355,.048),Vector3(.198,.046,.067),GRIP)
	m.finish(pivot,"FoldingGate",108)

func _lighting(root: Node3D) -> void:
	var front := Geometry.new()
	var rear := Geometry.new()
	front.material("lens").resource_name = "Clear lamp reflector"
	rear.material("stops").resource_name = "Red lamp"
	for side in [-1,1]:
		front.box(Vector3(side*.712,.329,-2.559),Vector3(.344,.274,.061),GRIP)
		front.box(Vector3(side*.694,.349,-2.593),Vector3(.257,.158,.036),PANEL,"lens")
		front.box(Vector3(side*.853,.349,-2.594),Vector3(.052,.152,.033),SAFETY)
		front.box(Vector3(side*.712,.227,-2.591),Vector3(.273,.051,.037),GALV)
		rear.box(Vector3(side*.708,.023,2.473),Vector3(.382,.141,.087),GRIP)
		rear.box(Vector3(side*.653,.023,2.521),Vector3(.218,.106,.024),RED,"stops")
		rear.box(Vector3(side*.839,.023,2.521),Vector3(.09,.106,.024),SAFETY)
	front.finish(root,"FrontLights",108,false)
	rear.finish(root,"RearLights",108,false)

func _cockpit(root: Node3D) -> void:
	var m := Geometry.new()
	for z in [-1.69,-.60]:
		for side in [-1,1]:
			var x: float = side*.49
			m.box(Vector3(x,.276,z),Vector3(.44,.079,.472),FRAME)
			m.soft_box(Vector3(x,.358,z),Vector3(.579,.122,.481),.047,CLOTH)
			m.soft_box(Vector3(x,.685,z+.215),Vector3(.575,.678,.129),.047,CLOTH)
			m.soft_box(Vector3(x,1.111,z+.216),Vector3(.334,.203,.141),.041,FRAME)
			for y in [.488,.653,.818]:
				m.box(Vector3(x,y,z+.146),Vector3(.412,.035,.019),LINER)
			m.beam(Vector3(x-.179,.391,z+.124),Vector3(x+.241,.977,z+.141),.032,.015,GRIP)
	m.soft_box(Vector3(0,.59,-2.304),Vector3(1.764,.344,.276),.042,FRAME)
	m.box(Vector3(0,.491,-2.129),Vector3(.347,.403,.097),DARK)
	for y in [.369,.553]:
		m.box(Vector3(0,y,-2.077),Vector3(.302,.125,.027),LINER)
		for i in 4:
			m.box(Vector3(0,y-.039+i*.026,-2.057),Vector3(.237,.014,.022),GRIP)
	m.rod(Vector3(0,.256,-1.568),Vector3(.068,.695,-1.628),.022,ALLOY)
	m.soft_box(Vector3(.068,.698,-1.628),Vector3(.071,.084,.069),.033,GRIP)
	m.rod(Vector3(-.49,.689,-2.346),RIM,.037,GRIP)
	m.finish(root,"TruckCockpit",35,false)
	var steering := Geometry.new()
	for i in 24:
		var a := i*TAU/24
		var b := (i+1)*TAU/24
		steering.beam(Vector3(.183*cos(a),.183*sin(a),0),Vector3(.183*cos(b),.183*sin(b),0),.037,.037,GRIP)
	steering.box(Vector3.ZERO,Vector3(.361,.052,.026),FRAME)
	steering.box(Vector3(0,-.112,0),Vector3(.033,.143,.034),FRAME)
	steering.soft_box(Vector3.ZERO,Vector3(.15,.127,.055),.027,GRIP)
	steering.finish(root,"Steering",22,false).position = RIM
	for i in 2:
		var arm := Geometry.new()
		arm.beam(Vector3.ZERO,Vector3(-.052,.344,0),.016,.015,GRIP)
		arm.box(Vector3(-.052,.354,0),Vector3(.021,.53,.017),GRIP)
		var mount := Node3D.new()
		root.add_child(mount)
		mount.position = Vector3(-.394+.793*i,.694,-2.557)
		mount.rotation.x = .241
		arm.finish(mount,"WiperL" if i==0 else "WiperR",28,false)

func _rim(dually: bool) -> ArrayMesh:
	var m := Geometry.new()
	for offset: float in ([-.104,.104] if dually else [0.0]):
		m.rod(Vector3(offset-.093,0,0),Vector3(offset+.093,0,0),.37,GRIP,"matte",24)
		m.rod(Vector3(offset+.091,0,0),Vector3(offset+.101,0,0),.328,FRAME,"matte",24,.273)
	var face := .206 if dually else .102
	m.rod(Vector3(face-.012,0,0),Vector3(face,0,0),.228,GALV,"matte",22)
	m.rod(Vector3(face,0,0),Vector3(face+.013,0,0),.183,ALLOY,"matte",22)
	m.rod(Vector3(face+.012,0,0),Vector3(face+.044,0,0),.08,LINER,"matte",16)
	for i in 6:
		var a := i*PI/3
		for r in [.109,.157]:
			var at := Vector3(face+.012,r*cos(a),r*sin(a))
			m.rod(at,at+Vector3.RIGHT*.014,.014 if r<.12 else .026,GRIP,"matte",6)
	return _to_mesh(m)

func crate_mesh() -> ArrayMesh:
	if _shared_crate!=null:return _shared_crate
	var m := Geometry.new()
	# Bounded, identical transport boxes. One MultiMesh, collision per load.
	m.box(Vector3(0,.22,0),Vector3(.643,.44,.522),EARTH)
	for z in [-.274,.274]:
		for y in [.053,.169,.282,.396]:
			m.box(Vector3(0,y,z),Vector3(.655,.086,.028),EARTH.lightened(.1))
	for x in [-.253,.253]:
		m.box(Vector3(x,.22,0),Vector3(.035,.457,.591),LINER)
	_shared_crate=_to_mesh(m)
	return _shared_crate

func _to_mesh(m: RefCounted) -> ArrayMesh:
	var temp := Node3D.new()
	var result := m.finish(temp,"Instance").mesh as ArrayMesh
	temp.free()
	return result
