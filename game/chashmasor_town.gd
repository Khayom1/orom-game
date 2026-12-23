extends Node3D
## Authored public realm of Chashmasor. The host is at (280,92,1530).
## One material ID/pigment map for all roads and walkways, one batched mesh
## per surface type; a dedicated civic grove owns choice of tree detail.
const Rural = preload("res://game/rural_layout.gd")
const Art = preload("res://game/model.gd")
const RoadWear = preload("res://game/chashmasor_road_wear.gd")
const StreetFinish = preload("res://game/chashmasor_streetscape.gd")
const Grove = preload("res://game/chashmasor_grove.gd")
const TreeMaker = preload("res://game/chashmasor_tree_mesh.gd")
const MASK = preload("res://assets/town/chashmasor_paving.png")
const GRAIN = preload("res://assets/surfaces/dry_river_pebbles.jpg")
const PALE := Color("e7ddc1")
const COPPER := Color("cf9050")
const IRON := Color("27444a")
const GLAZE := Color("257974")
const WOOD := Color("b38d63")
const SHADOW := Color("564034")
const ORIGIN := Vector3(280,92,1530)
const ROAD_SHADER = preload("res://shaders/chashmasor_paving.gdshader")

var _finish: ShaderMaterial
var _bulbs: StandardMaterial3D
var _body: StaticBody3D
var _art: RefCounted
var _tree_points: Array[Transform3D]=[]
var _grove: Node3D
var _camera_source:Callable
var _courts:MultiMeshInstance3D
var _court_poses:Array[Transform3D]=[]
var street_finish:Dictionary={}
var use_panj_stone_detail:=false
# This realm is also mounted in Panj. Its stop and guide describe the live place.
var locality_text := "Чашмасор"
var solo_panj_curb_support:=false
var matching_panj_prop_contacts:=false

func build(camera_source:Callable) -> void:
	# Main setting retains its original synchronous setup order.
	for phase:Callable in [_realm_init.bind(camera_source),_realm_pergola_shelter,_realm_plaza,_realm_finishes,_realm_trees,_realm_static_furniture,_realm_contacts]:
		phase.call()

var _visit_build_phase:=0
var _visit_finish:RefCounted

func begin_visit_build(camera_source:Callable) -> void:
	_camera_source=camera_source
	_visit_build_phase=0

func advance_visit_build() -> bool:
	# The arrival node advances this exactly once per process frame.
	# No child await states are retained if the visit is closed mid-build.
	match _visit_build_phase:
		0: _realm_init(_camera_source)
		1: _realm_pergola_shelter()
		2: _realm_plaza()
		3:
			if _visit_finish==null:
				_visit_finish=StreetFinish.new()
				_visit_finish.begin_visit_geometry(_art,solo_panj_curb_support)
			if not _visit_finish.advance_visit_geometry():return false
			street_finish=_visit_finish.visit_geometry_report()
			_attach_solo_curb(_visit_finish.take_curb_faces())
			_visit_finish=null
		4: _realm_trees()
		5: _realm_static_furniture()
		6: _realm_contacts()
	_visit_build_phase+=1
	return _visit_build_phase>=7

func _realm_init(camera_source:Callable) -> void:
	_camera_source=camera_source
	_paving()
	RoadWear.mount(self)
	_body=StaticBody3D.new()
	_body.name="FootwayFurniture"
	_body.collision_layer=1
	_body.collision_mask=0
	add_child(_body)
	_art=Art.new()
	_bulbs=_art.material("glow")
	var limestone:StandardMaterial3D=_art.material("stone")
	limestone.albedo_texture=preload("res://assets/rural/plaster.tres")
	limestone.normal_texture=preload("res://assets/rural/plaster_normal.tres")
	limestone.normal_scale=.16

func _realm_pergola_shelter() -> void:
	_pergola(Rural.CHASHMASOR_GARDEN-ORIGIN)
	_shelter(Rural.CHASHMASOR_SHELTER-ORIGIN)

func _realm_plaza() -> void:
	_fountain(Rural.CHASHMASOR_FOUNTAIN-ORIGIN)
	_parking(Rural.CHASHMASOR_PARKING-ORIGIN)
	_seating()

func _realm_finishes() -> void:
	var finish:=StreetFinish.new()
	street_finish=finish.finish_geometry(_art,solo_panj_curb_support)
	_attach_solo_curb(finish.take_curb_faces())

func _attach_solo_curb(faces:PackedVector3Array)->void:
	if faces.is_empty() or not is_instance_valid(_body):return
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision=true
	var curb:=CollisionShape3D.new()
	curb.name="PanjRaisedCurb"
	curb.set_meta("impact_material",&"masonry")
	curb.shape=shape
	_body.add_child(curb)
	street_finish["solo_curb_triangles"]=faces.size()/3

func _realm_trees() -> void:
	_groves(_camera_source)

func _realm_static_furniture() -> void:
	var furniture:MeshInstance3D=_art.finish(self,"MarketStreetFurniture",160.0,false)
	_water(furniture)

func _realm_contacts() -> void:
	_public_shadows()
	_garden_proxies()
	_contacts()
	_art=null


func set_weather(state: Dictionary) -> void:
	_grove.set_weather(state)
	_finish.set_shader_parameter("wet",float(state.get("wetness",0.0)))
	_bulbs.emission_energy_multiplier=.08+1.7*(1.0-float(state.get("daylight",1.0)))

func _paving() -> void:
	_finish=ShaderMaterial.new()
	_finish.shader=ROAD_SHADER
	_finish.set_shader_parameter("plan",MASK)
	_finish.set_shader_parameter("aggregate",GRAIN)
	if use_panj_stone_detail:
		_finish.set_shader_parameter("panj_stone_detail",true)
		_finish.set_shader_parameter("actual_aggregate",preload("res://assets/yozgand_real/materials/packed_ground.webp"))
		_finish.set_shader_parameter("road_asphalt_detail",preload("res://assets/yozgand_real/materials/road_asphalt_2k.webp"))
		_finish.set_shader_parameter("road_gravel_detail",preload("res://assets/yozgand_real/materials/road_gravel_2k.webp"))
		_finish.set_shader_parameter("road_photo_ready",true)
	var plane:=PlaneMesh.new()
	plane.size=Vector2(80,96)
	plane.material=_finish
	var path:=MeshInstance3D.new()
	path.name="CourtAndCrossings"
	path.mesh=plane
	path.position.y=.012
	path.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	path.visibility_range_end=235
	add_child(path)

func _box(at:Vector3,size:Vector3,color:Color,kind:="matte",yaw:=0.0) -> void:
	_art.box(at,size,color,kind,Basis(Vector3.UP,yaw))

func _block(at:Vector3,size:Vector3,yaw:=0.0) -> void:
	Art.collider(_body,at,size,Basis(Vector3.UP,yaw))

func _bench(at: Vector3,yaw:float) -> void:
	var frame:=Transform3D(Basis(Vector3.UP,yaw),at)
	for x:float in [-.73,.73]:
		for z:float in [-.18,.18]:
			_box(frame*Vector3(x,.229,z),Vector3(.064,.441,.060),IRON,"metal",yaw)
		_box(frame*Vector3(x,.403,0),Vector3(.08,.064,.523),IRON,"metal",yaw)
		_box(frame*Vector3(x,.664,-.236),Vector3(.063,.553,.05),IRON,"metal",yaw)
	for j in 5:
		_box(frame*Vector3(0,.46,-.191+j*.096),Vector3(1.92,.047,.085),WOOD,"cedar",yaw)
	for j in 3:
		_box(frame*Vector3(0,.636+j*.11,-.210),Vector3(1.91,.092,.048),WOOD,"cedar",yaw)
	_block(frame*Vector3(0,.25,0),Vector3(1.91,.47,.48),yaw)
	if matching_panj_prop_contacts:
		# Keep the real board widths and their gaps. The old .44 m tall
		# box extended below the lowest back board into open space.
		for j in 3:
			var board:=Art.collider(_body,frame*Vector3(0,.636+j*.11,-.210),Vector3(1.91,.092,.048),frame.basis)
			board.set_meta("impact_material",&"wood")
	else:
		_block(frame*Vector3(0,.68,-.21),Vector3(1.91,.44,.055),yaw)

func _lamp(at: Vector3,towards: float) -> void:
	var out:=Vector3(towards,0,0)
	_box(at+Vector3.UP*.11,Vector3(.30,.22,.30),PALE,"stone")
	_art.rod(at+Vector3.UP*.2,at+Vector3.UP*3.66,.074,IRON,"metal",7,.048)
	for y in [.32,3.16,3.6]:
		_art.rod(at+Vector3.UP*y,at+Vector3.UP*(y+.07),.092,COPPER,"metal",7)
	_art.beam(at+Vector3.UP*3.53,at+Vector3.UP*3.53+out*.67,.056,.065,IRON,"metal")
	_art.beam(at+Vector3.UP*3.19,at+Vector3.UP*3.53+out*.52,.044,.045,IRON,"metal")
	var lamp:=at+Vector3.UP*3.49+out*.56
	_art.rod(lamp-Vector3.UP*.33,lamp-Vector3.UP*.09,.105,PALE,"glow",6,.154)
	_art.rod(lamp-Vector3.UP*.11,lamp+Vector3.UP*.01,.224,GLAZE,"metal",6,.067)
	_art.rod(lamp-Vector3.UP*.36,lamp-Vector3.UP*.32,.12,COPPER,"metal",6)
	_block(at+Vector3.UP*1.83,Vector3(.158,3.66,.158))

func _pergola(at: Vector3) -> void:
	# Carved loggia with three open bays, a shade lattice and free middle.
	for side:float in [-1,1]:
		for end:float in [-1,1]:
			var foot:=at+Vector3(side*2.16,0,end*1.80)
			_box(foot+Vector3.UP*.165,Vector3(.36,.33,.36),PALE,"stone")
			_box(foot+Vector3.UP*1.52,Vector3(.193,2.52,.193),WOOD,"cedar")
			for y in [.36,2.37,2.55]:
				_box(foot+Vector3.UP*y,Vector3(.26,.098,.26),GLAZE)
			_art.beam(foot+Vector3.UP*2.02,foot+Vector3(-side*.66,2.69,0),.110,.110,WOOD,"cedar")
			_art.beam(foot+Vector3.UP*2.02,foot+Vector3(0,2.69,-end*.66),.110,.110,WOOD,"cedar")
			_block(foot+Vector3.UP*1.35,Vector3(.21,2.7,.21))
		_box(at+Vector3(0,2.69,side*1.80),Vector3(5.06,.20,.19),WOOD,"cedar")
		_box(at+Vector3(side*2.16,2.69,0),Vector3(.168,.20,4.34),WOOD,"cedar")
		_bench(at+Vector3(0,0,side*1.5),PI if side>0 else 0.0)
		for x in 11:
			_box(at+Vector3((x-5)*.398,2.69,side*1.91),Vector3(.115,.115,.045),COPPER if x%2 else GLAZE)
	for i in 15:
		_box(at+Vector3(-2.43+i*.347,2.854,0),Vector3(.105,.14,4.38),WOOD,"cedar")
	for j in 8:
		_box(at+Vector3(0,2.956,-1.86+j*.533),Vector3(5.02,.058,.125),SHADOW,"cedar")
	_block(at+Vector3.UP*2.85,Vector3(5.06,.24,4.38))

func _shelter(at: Vector3) -> void:
	# Waiting pavilion: a real bench and roof, with no fictional timetable.
	for end:float in [-1,1]:
		for side:float in [-1,1]:
			var p:=at+Vector3(end*.75,0,side*2.0)
			_box(p+Vector3.UP*1.27,Vector3(.096,2.54,.096),IRON,"metal")
			_block(p+Vector3.UP*1.27,Vector3(.096,2.54,.096))
		_box(at+Vector3(0,1.19,end*2),Vector3(1.46,1.62,.035),Color(.39,.65,.66,.34),"glass")
		_box(at+Vector3(0,.37,end*2),Vector3(1.55,.075,.092),IRON,"metal")
		_block(at+Vector3(0,1.19,end*2),Vector3(1.49,1.76,.058))
	for j in 10:
		_box(at+Vector3(.75,.31+j*.17,0),Vector3(.073,.119,4.0),WOOD.darkened(.20).lerp(SHADOW,float(j%3)*.066),"cedar")
	_block(at+Vector3(.75,1.08,0),Vector3(.082,1.88,4.01))
	_box(at+Vector3(0,2.5,0),Vector3(2.28,.152,4.66),Color("37625d"),"metal")
	for j in 15:
		_box(at+Vector3(0,2.59,-2.17+j*.31),Vector3(2.16,.034,.040),IRON,"metal")
	_block(at+Vector3(0,2.5,0),Vector3(2.28,.152,4.66))
	_box(at+Vector3(-1.12,2.40,0),Vector3(.1,.39,4.65),IRON)
	_box(at+Vector3(-1.18,2.23,0),Vector3(.04,.045,4.64),COPPER)
	Art.sign_text(self,at+Vector3(-1.18,2.427,0),"ИСТГОҲ  ·  " + locality_text.to_upper(),.229,PALE,-PI/2)
	_bench(at+Vector3(.28,0,.25),-PI/2)
	_shelter_guide(at)
	# Simple bus glyph for recognition at a glance.
	var sign:=at+Vector3(-1.61,1.98,2.56)
	_art.rod(sign-Vector3.UP*1.98,sign,.045,IRON,"metal",6)
	_block(sign-Vector3.UP*.82,Vector3(.11,2.26,.12))
	_box(sign,Vector3(.10,.82,.67),Color("2c6187"))
	_box(sign+Vector3(-.056,0,0),Vector3(.015,.54,.42),PALE)
	_box(sign+Vector3(-.068,.083,0),Vector3(.015,.209,.35),IRON)
	for s:float in [-1,1]:
		_box(sign+Vector3(-.066,-.26,.144*s),Vector3(.031,.124,.079),IRON)

func _shelter_guide(at:Vector3)->void:
	# A real, legible local orientation board under cover, not an invented bus
	# timetable. It hangs entirely on the back wall inside its collider.
	var board:=at+Vector3(.693,1.56,-.63)
	_box(board,Vector3(.087,.917,1.508),IRON,"metal")
	_box(board+Vector3(-.047,0,0),Vector3(.024,.822,1.412),Color("dbd2b5"),"matte")
	_box(board+Vector3(-.064,.280,0),Vector3(.016,.207,1.412),Color("345754"),"metal")
	for z in [-.669,.669]:
		for y in [-.368,.368]:
			_art.rod(board+Vector3(-.069,y,z),board+Vector3(-.085,y,z),.017,Color("967a52"),"metal",6)
	Art.sign_text(self,board+Vector3(-.074,.278,0),"РОҲНАМОИ " + locality_text.to_upper(),.113,PALE,-PI/2)
	var p:=board+Vector3(-.071,-.106,0.370)
	# Real crossing relationships from this shelter: school to west,
	# civic reception opposite, bazaar on the southern market crossing.
	_art.beam(p+Vector3(0,-.113,-.236),p+Vector3(0,-.113,.253),.018,.012,GLAZE,"matte")
	_art.beam(p-Vector3(0,.176,0),p+Vector3(0,.139,0),.018,.012,COPPER,"matte")
	for pair in [[-.160,-.111],[0.176,-.111],[0.002,.091]]:
		var pin:=p+Vector3(0,pair[1],pair[0])
		_art.rod(pin+Vector3(.004,0,0),pin+Vector3(-.007,0,0),.038,IRON,"matte",6,.035)
	Art.sign_text(self,board+Vector3(-.076,-.067,-.254),"Мактаб\nМилитсия\nБозорча",.097,Color("354843"),-PI/2)
	# A downpipe and weather-hanging ribs give the galvanised canopy a
	# practical edge. These are bolted to existing solids and cast no costlier
	# shadow pass than the old canopy silhouette.
	var ridge:=at+Vector3(.991,2.49,0)
	_box(ridge,Vector3(.138,.092,4.60),Color("65706b"),"metal")
	_box(ridge+Vector3(-.028,.044,0),Vector3(.064,.032,4.59),Color("838981"),"metal")
	var bend:=at+Vector3(.78,2.39,-2.136)
	_art.rod(ridge+Vector3(0,-.043,-2.141),bend,.038,Color("696f62"),"metal",7)
	_art.rod(bend,bend-Vector3.UP*2.23,.038,Color("696f62"),"metal",7)
	for y in [.39,1.05,1.84]:
		var cuff:=at+Vector3(.78,y,-2.135)
		_art.rod(cuff,cuff+Vector3.UP*.046,.046,Color("8d8e7b"),"metal",7)


func _fountain(at:Vector3) -> void:
	# Continuous, chamfered stone ring. The original octagonal approach
	# clearance, collision and three town paths are deliberately unchanged.
	_profile(at,8,PI/8.,[
		[1.968,.018,Color("7e7561"),"stone"],
		[2.017,.061,Color("aba28a"),"stone"],
		[2.017,.112,Color("cfc3a5"),"stone"],
		[1.943,.145,Color("8f8063"),"stone"],
		[1.934,.266,Color("b4a88d"),"stone"],
		[1.957,.298,Color("316d67"),"matte"],
		[1.985,.335,Color("ad9675"),"stone"],
		[2.031,.37,Color("e0d4b5"),"stone"],
		[2.018,.412,Color("d9cbae"),"stone"],
		[1.972,.461,Color("dbcaa6"),"stone"],
		[1.778,.461,Color("a89a7f"),"stone"],
		[1.732,.408,Color("306663"),"matte"],
		[1.725,.281,Color("4f7e76"),"matte"],
	])
	for i in 8:
		var yaw:float=i*PI/4.0
		var radial:=Vector3(sin(yaw),0,cos(yaw))
		var tangent:=Vector3(cos(yaw),0,-sin(yaw))
		var p:=at+radial*1.72
		_block(p+Vector3.UP*.23,Vector3(1.47,.45,.34),yaw)
		# The brass insets and chamfered, irregular mosaic are geometry in
		# the same batch, not additional draw calls or large new textures.
		for j in 9:
			var tile:=p+radial*.079+tangent*(j-4)*.161+Vector3.UP*.235
			var pigment:=Color("427d70").lerp(Color("729990"),.52+.38*sin(j*4.16+i*.98))
			_art.panel(tile+radial*.006,tangent*.0735,Vector3.UP*.026,pigment)
		_box(p+radial*.074+Vector3.UP*.235,Vector3(.109,.061,.032),Color("a88958"),"metal",yaw)
	_profile(at,8,PI/8.,[[1.735,.283,Color.WHITE,"paint"],[.005,.283,Color.WHITE,"paint"]])
	_profile(at,28,0.0,[
		[.546,.281,Color("7b6d56"),"stone"],
		[.548,.325,Color("c3b495"),"stone"],
		[.480,.359,Color("599188"),"matte"],
		[.461,.412,Color("407970"),"matte"],
		[.435,.458,Color("316f69"),"matte"],
		[.434,.506,Color("b69760"),"metal"],
		[.364,.530,Color("c8ba9b"),"stone"],
		[.278,.575,Color("cabd9e"),"stone"],
		[.205,.687,Color("d8c9a5"),"stone"],
		[.164,.858,Color("cbb999"),"stone"],
		[.181,1.016,Color("559089"),"matte"],
		[.195,1.080,Color("3c776f"),"matte"],
		[.369,1.115,Color("719a88"),"matte"],
		[.529,1.161,Color("3b776f"),"matte"],
		[.674,1.231,Color("60978d"),"matte"],
		[.705,1.289,Color("b79861"),"metal"],
		[.689,1.312,Color("d4bd82"),"metal"],
		[.628,1.306,Color("518780"),"matte"],
		[.570,1.270,Color("487e78"),"matte"],
		[.134,1.252,Color("487e78"),"matte"],
	])
	_profile(at,16,0.,[[.622,1.280,Color.WHITE,"paint"],[.129,1.280,Color.WHITE,"paint"]])
	_profile(at,20,0.,[
		[.171,1.25,Color("4f8680"),"matte"],[.138,1.337,Color("5b9188"),"matte"],
		[.113,1.48,Color("8d7851"),"metal"],[.136,1.514,Color("ad8a51"),"metal"],
		[.083,1.590,Color("bc9b67"),"metal"],[.043,1.628,Color("d2b578"),"metal"],
		[.027,1.660,Color("947948"),"metal"],[.002,1.664,Color("62594b"),"metal"],
	])
	_block(at+Vector3.UP*.645,Vector3(.70,1.29,.70))
	for i in 8:
		var a:=i*TAU/8.
		var radial:=Vector3(sin(a),0,cos(a))
		var side:=Vector3(cos(a),0,-sin(a))
		var tip:=at+radial*.684+Vector3.UP*1.29
		var reach:=1.125+.08*cos(i*3.19)
		_art.rod(tip-radial*.027,tip+radial*.034,.028,Color("a28755"),"metal",5,.019)
		for j in range(1,9):
			var t:=float(j)/8.
			var next:=at+radial*lerpf(.690,reach,t)+Vector3.UP*(1.30+.097*t-1.112*t*t)
			var wing:=side*(.0105+.004*t)
			var depth:Vector3=(next-tip).normalized().cross(side)*(.008+.004*t)
			_art.quad(tip-wing,tip+wing,next+wing,next-wing,Color(.63,.83,.88,.57),"glass")
			_art.quad(tip-depth,tip+depth,next+depth,next-depth,Color(.64,.83,.87,.42),"glass")
			tip=next

func _profile(at:Vector3,sides:int,phase:float,rings:Array)->void:
	var developed:=0.0
	for segment in range(rings.size()-1):
		var a:Array=rings[segment]
		var b:Array=rings[segment+1]
		var line:=Vector2(b[0]-a[0],b[1]-a[1])
		var edge:=line.normalized()
		var station:float=TAU*(float(a[0])+float(b[0]))*.48
		var st:SurfaceTool=_art._tool(a[3])
		var pigment:Color=a[2].srgb_to_linear()
		for j in sides:
			for corner in [0,1,3,0,3,2]:
				var u:=float(j+corner%2)/sides
				var angle:=u*TAU+phase
				var row:Array=a if corner<2 else b
				var radial:=Vector3(cos(angle),0,sin(angle))
				var normal_xz:=radial if sides>8 else Vector3(cos((j+.5)*TAU/sides+phase),0,sin((j+.5)*TAU/sides+phase))
				var normal:=normal_xz*edge.y-Vector3.UP*edge.x
				var p:=at+radial*float(row[0])+Vector3.UP*float(row[1])
				_art._vert(st,p,Vector2(u*station,(developed+(line.length() if corner>=2 else 0.0))*2.43),normal,pigment)
		developed+=line.length()


func _parking(at:Vector3) -> void:
	for i in 4:
		var p:=at+Vector3((i-1.5)*3,.093,2.52)
		_box(p,Vector3(1.8,.162,.174),PALE)
		for side:float in [-1,1]:
			_box(p+Vector3(.442*side,.007,0),Vector3(.38,.165,.187),COPPER)
		_block(p,Vector3(1.8,.162,.18))
	var post:=at+Vector3(-7.08,0,1.55)
	_art.rod(post,post+Vector3.UP*2.23,.046,IRON,"metal",6)
	_box(post+Vector3.UP*2.0,Vector3(.66,.70,.071),Color("285e89"))
	Art.sign_text(self,post+Vector3(0,2.02,-.04),"P",.61,PALE,PI)
	_block(post+Vector3.UP*1.09,Vector3(.128,2.18,.128))

func _seating() -> void:
	for item in [[275.6,1533.65,PI],[284.4,1533.65,PI],[285.9,1544.92,PI],[274.3,1549.08,0.0],[302,1488.7,PI/2]]:
		_bench(Vector3(item[0],0,item[1])-Vector3(280,0,1530),item[2])
	for v in [Vector2(275.32,1486.56),Vector2(284.62,1488.49),Vector2(263.79,1513.80),Vector2(296.52,1514.23),
			Vector2(263.45,1527.64),Vector2(296.54,1527.4),Vector2(273.3,1533.26),Vector2(286.66,1533.28),
			Vector2(277.18,1546.5),Vector2(282.69,1546.5),Vector2(263.7,1552.36),Vector2(296.13,1554.63),
			Vector2(275.43,1559.35),Vector2(284.20,1559.35),Vector2(316.62,1494.32)]:
		_lamp(Vector3(v.x-280,0,v.y-1530),1.0 if v.x<280 else -1.0)
	for point in [Vector2(273.6,1534.0),Vector2(286.4,1534.0),Vector2(276.45,1545.18),Vector2(284.05,1545.10),
			Vector2(263.2,1532.28),Vector2(296.37,1532.29),Vector2(276.55,1507.55),Vector2(287.64,1507.55)]:
		_flowerbox(Vector3(point.x-280,0,point.y-1530))

func _flowerbox(p:Vector3) -> void:
	_box(p+Vector3.UP*.193,Vector3(1.14,.35,.76),PALE,"stone")
	_box(p+Vector3.UP*.378,Vector3(1.23,.084,.86),PALE)
	_box(p+Vector3.UP*.42,Vector3(1.08,.03,.71),SHADOW)
	_block(p+Vector3.UP*.21,Vector3(1.22,.42,.86))
	for i in 9:
		var flower:=p+Vector3(sin(i*1.63)*.41,.422,cos(i*.83)*.27)
		for leaf in 4:
			var angle:=float(i)+leaf*1.571
			var out:=Vector3(cos(angle),0,sin(angle))
			var wing:=Vector3(-out.z,0,out.x)*.083
			var tip:=flower+out*.228+Vector3.UP*(.265+.076*cos(i))
			var mid:=flower.lerp(tip,.59)+Vector3.UP*.035
			var green:=Color("46703b") if leaf%2==0 else Color("739449")
			_art.quad(flower,mid+wing,tip,mid-wing,green)
			_art.quad(flower,mid-wing,tip,mid+wing,green)
		var hue:=Color("e18156") if i%3 else Color("e0b55b")
		_art.rod(flower+Vector3.UP*.203,flower+Vector3.UP*(.288+.092*absf(sin(i*2.68))),.052,hue,"matte",5,.096)

func _groves(camera_source:Callable) -> void:
	# Trees frame the schools, central garden, pickup courtyard and houses.
	# Irregular spacing, varied aspect and a single shared stem+leaf pair.
	for item in [[244.2,1487.9,1.28],[243.76,1494.1,1.01],[263.61,1498.34,.84],
			[287.45,1493.1,.92],[302.14,1495.57,.90],[315.9,1496.32,.96],
			[244.58,1517.08,1.19],[251.77,1517.94,1.34],[255.92,1517.19,.99],
			[303.07,1517.78,1.14],[310.41,1517.25,1.28],[317.03,1518.68,.99],
			[242.47,1526.9,1.22],[242.63,1534.35,1.43],[258.22,1525.35,.98],[259.33,1535.22,1.04],
			[302.0,1524.28,.91],[304.67,1537.88,.98],[315.62,1532.69,1.29],[317.19,1526.96,1.14],
			[246.28,1541.62,1.44],[252.5,1542.14,1.13],[258.19,1541.77,1.01],[263.16,1544.37,1.14],
			[304.64,1543.37,.93],[313.09,1541.26,1.12],[317.71,1540.03,1.06],
			[272.71,1535.76,.84],[276.2,1535.49,.86],[284.45,1535.17,.79],[288.21,1535.18,.76],
			[273.55,1546.34,1.02],[286.67,1547.35,1.02],[288.15,1553.27,.84],[273.09,1554.09,.91],
			[244.46,1565.05,1.13],[252.68,1566.13,1.23],[260,1566.62,.93],[267.07,1566.37,1.32],
			[294.2,1565.89,.89],[302.22,1566.1,1.06],[312.60,1565.44,1.25],[317.16,1567.32,1.01],
			[250.28,1570.22,1.13],[310.57,1570.78,1.35]]:
		var i:=_tree_points.size()
		var p:=Vector3(item[0]-280,0,item[1]-1530)
		var scale_factor:float=item[2]
		var shape:=Vector3(1.0+.13*cos(i*1.32),1.17+.28*sin(i*3.93),1.0+.14*sin(i*.82))
		var pose:=Basis(Vector3.UP,2.399*i).scaled(shape*scale_factor)
		_tree_points.append(Transform3D(pose,p))
		if matching_panj_prop_contacts:
			var stem:=CollisionShape3D.new()
			stem.name="BarkCore%02d"%i
			stem.position=p
			stem.set_meta("impact_material",&"wood")
			var hull:=ConvexPolygonShape3D.new()
			hull.points=TreeMaker.lower_bark_hull(_tree_points[i])
			stem.shape=hull
			_body.add_child(stem)
		else:
			_block(p+Vector3.UP*1.16,Vector3(.34*scale_factor,2.32,.34*scale_factor))
	_grove=Grove.new()
	_grove.name="GroveRenderer"
	add_child(_grove)
	_grove.configure(_tree_points,camera_source)

# The old fitted gardens include hundreds of individually bevelled pickets.
# Retain their silhouettes beyond the 62 m detail cap without drawing all of
# those caps, planting beds and blossoms from a distant hillside.
func _garden_proxies() -> void:
	var art:=Art.new()
	var ends:=[
		[Vector3(-8.35,0,-11.7),Vector3(-8.35,0,11.2)],
		[Vector3(8.35,0,-11.7),Vector3(8.35,0,11.2)],
		[Vector3(-8.35,0,11.2),Vector3(8.35,0,11.2)],
		[Vector3(-8.35,0,-11.7),Vector3(-6.0,0,-11.7)],
		[Vector3(8.35,0,-11.7),Vector3(6.0,0,-11.7)]
	]
	for line in ends:
		var a:Vector3=line[0]
		var b:Vector3=line[1]
		for h in [.28,.75]:art.beam(a+Vector3.UP*h,b+Vector3.UP*h,.082,.14,Color("875132"))
		var count:=ceili(a.distance_to(b)/2.45)
		for i in count+1:
			art.box(a.lerp(b,float(i)/count)+Vector3.UP*.48,Vector3(.122,.97,.122),SHADOW)
	art.box(Vector3(-3.6,.011,-9.48),Vector3(2.2,.018,4.6),Color("a29778"))
	for x:float in [-7.0,7.0]:
		for z:float in [-8.7,-3.3]:
			art.box(Vector3(x,.15,z),Vector3(1.35,.30,3.4),Color("998a6a"))
			art.box(Vector3(x,.42,z),Vector3(1.15,.24,3.22),Color("56683d"))
	var model:=art.finish(self,"CourtyardFenceSource",0.0,false)
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=model.mesh
	var house_poses:Array[Transform3D]=[]
	for house:Node3D in get_parent().buildings:
		house_poses.append(global_transform.affine_inverse()*house.global_transform)
	mm.instance_count=house_poses.size()
	for i in house_poses.size():mm.set_instance_transform(i,house_poses[i])
	model.free()
	_court_poses=house_poses
	_courts=MultiMeshInstance3D.new()
	_courts.name="CourtyardFenceDistance"
	_courts.multimesh=mm
	_courts.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Primary and phone cameras can see opposite sides of the one metre
	# exchange. Test the range in each real viewport, not once per house.
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
varying flat float from_camera;
varying vec3 pigment;
void vertex() {
	from_camera=distance(INV_VIEW_MATRIX[3].xyz,MODEL_MATRIX[3].xyz);
	pigment=COLOR.rgb;
}
void fragment() {
	if(from_camera<62. || from_camera>168.){ discard; }
	ALBEDO=pigment;
	ROUGHNESS=.86;
	SPECULAR=.16;
}
"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	_courts.material_override=mat
	_courts.visible=false
	add_child(_courts)
	process_priority=211
	_refresh_courtyard_batch()

func _process(_delta:float)->void:
	_refresh_courtyard_batch()

func _refresh_courtyard_batch()->void:
	if not is_instance_valid(_courts) or not _camera_source.is_valid():return
	var visible:=false
	for camera:Camera3D in _camera_source.call():
		for pose in _court_poses:
			var metres:=camera.global_position.distance_squared_to(to_global(pose.origin))
			if metres>=60.0*60.0 and metres<=170.0*170.0:
				visible=true;break
		if visible:break
	_courts.visible=visible


# A single, soft contact mesh seats trunks and public furniture when the
# mobile shadow distance drops. It does not add any collision or light.
func _contacts() -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shadow:=StandardMaterial3D.new()
	shadow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.vertex_color_use_as_albedo=true
	shadow.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.cull_mode=BaseMaterial3D.CULL_DISABLED
	st.set_material(shadow)
	for tree in _tree_points:
		_contact(st,tree.origin,Vector2(1.79,1.79),.34)
	_contact(st,Rural.CHASHMASOR_FOUNTAIN-ORIGIN,Vector2(2.47,2.47),.51)
	_contact(st,Rural.CHASHMASOR_SHELTER-ORIGIN,Vector2(1.68,3.25),.27)
	_contact(st,Rural.CHASHMASOR_GARDEN-ORIGIN,Vector2(3.25,2.80),.20)
	var mesh:=MeshInstance3D.new()
	mesh.name="SoftFootings"
	mesh.mesh=st.commit()
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end=165
	add_child(mesh)

func _contact(st:SurfaceTool,center:Vector3,size:Vector2,alpha:float) -> void:
	for i in 12:
		st.set_color(Color(.027,.021,.013,alpha))
		st.add_vertex(center+Vector3.UP*.026)
		for j in [i,i+1]:
			var a:=float(j)*PI/6.0
			st.set_color(Color(.027,.021,.013,0))
			st.add_vertex(center+Vector3(cos(a)*size.x,.026,sin(a)*size.y))

func _public_shadows() -> void:
	# Distant benches, brass inlays and paver trims cast baked/contact
	# shadows only. Preserve the recognisable roof lattice, poles, wall
	# and fountain silhouette using one closed solid shadow surface.
	var proxy:=Art.new()
	var west:=Rural.CHASHMASOR_GARDEN-ORIGIN
	for x in [-2.16,2.16]:
		for z in [-1.80,1.80]:
			proxy.box(west+Vector3(x,1.34,z),Vector3(.207,2.68,.207),Color.WHITE)
		proxy.box(west+Vector3(x,2.71,0),Vector3(.168,.21,4.34),Color.WHITE)
	for z in [-1.80,1.80]:
		proxy.box(west+Vector3(0,2.71,z),Vector3(5.06,.21,.183),Color.WHITE)
	for j in 15:
		proxy.box(west+Vector3(-2.43+j*.347,2.854,0),Vector3(.105,.14,4.38),Color.WHITE)
	for j in 8:
		proxy.box(west+Vector3(0,2.956,-1.86+j*.533),Vector3(5.02,.058,.125),Color.WHITE)
	var east:=Rural.CHASHMASOR_SHELTER-ORIGIN
	proxy.box(east+Vector3(0,2.50,0),Vector3(2.28,.151,4.66),Color.WHITE)
	proxy.box(east+Vector3(.75,1.385,0),Vector3(.079,1.28,4.0),Color.WHITE)
	for z in [-2.0,2.0]:
		for x in [-.75,.75]:
			proxy.box(east+Vector3(x,1.27,z),Vector3(.096,2.54,.096),Color.WHITE)
	var f:=Rural.CHASHMASOR_FOUNTAIN-ORIGIN
	proxy.rod(f+Vector3.UP*.02,f+Vector3.UP*.403,1.88,Color.WHITE,"matte",8,1.93)
	proxy.rod(f+Vector3.UP*.34,f+Vector3.UP*1.245,.42,Color.WHITE,"matte",8,.23)
	proxy.rod(f+Vector3.UP*1.16,f+Vector3.UP*1.287,.50,Color.WHITE,"matte",10,.69)
	var node:MeshInstance3D=proxy.finish(self,"CivicSilhouetteShadows",69.0)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _water(mesh:MeshInstance3D) -> void:
	var index:=(mesh.mesh as ArrayMesh).surface_find_by_name("paint")
	if index<0:return
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
uniform vec2 center;
varying vec2 radial;
varying float tier;
void vertex() {
	radial=VERTEX.xz-center;
	tier=VERTEX.y;
}
void fragment() {
	float r=length(radial);
	float a=atan(radial.x,radial.y);
	float jet_section=round(a*1.2732395)*.7853982;
	float reach=1.125+.077*cos(jet_section*4.06170);
	vec2 impact=reach*vec2(sin(jet_section),cos(jet_section));
	float d=length(radial-impact);
	float amplitude=exp(-d*6.7)*smoothstep(.64,1.12,r);
	float ripple=cos(d*71.0-TIME*5.9)*amplitude;
	float flow1=sin(radial.x*8.1+radial.y*5.5-TIME*1.72);
	float flow2=cos(radial.x*14.2-radial.y*10.3+TIME*2.62);
	float enclosed=1.-smoothstep(.071,.94,r-max(.0,tier-.28)*.35);
	vec3 depth=mix(vec3(.042,.153,.139),vec3(.013,.058,.047),enclosed);
	float fresnel=.020+.980*pow(1.-clamp(abs(dot(normalize(NORMAL),VIEW)),0.,1.),5.);
	vec3 reflection=mix(vec3(.125,.253,.242),vec3(.266,.431,.443),.48+flow1*.23);
	float spark=pow(max(0.,ripple+.43+flow2*.11),3.)*amplitude*.039;
	ALBEDO=mix(depth,reflection,fresnel*.82+.081);
	ALBEDO+=spark*vec3(.38,.50,.47)+vec3(.011,.031,.023)*(.53+flow1*.29+flow2*.19);
	ROUGHNESS=.165+.16*amplitude+abs(flow2)*.055;
	SPECULAR=.46;
	vec2 impact_dir=(radial-impact)/max(d,.01);
	vec2 slopes=vec2(flow2*.042,flow1*.038)+impact_dir*ripple*.130;
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(slopes.x,0.,slopes.y));
}
"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	var p:=Rural.CHASHMASOR_FOUNTAIN-ORIGIN
	mat.set_shader_parameter("center",Vector2(p.x,p.z))
	mesh.set_surface_override_material(index,mat)
