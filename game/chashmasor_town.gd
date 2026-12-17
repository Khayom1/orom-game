extends Node3D
## Authored public realm of Chashmasor. The host is at (280,92,1530).
## One material ID/pigment map for all roads and walkways, one batched mesh
## per set of surface types, and two multimeshes reusing streamed tree LODs.
const Rural = preload("res://game/rural_layout.gd")
const Art = preload("res://game/model.gd")
const MASK = preload("res://assets/town/chashmasor_paving.png")
const GRAIN = preload("res://assets/surfaces/dry_river_pebbles.jpg")
const PALE := Color("e7ddc1")
const COPPER := Color("cf9050")
const IRON := Color("27444a")
const GLAZE := Color("257974")
const WOOD := Color("c99462")
const SHADOW := Color("564034")
const ORIGIN := Vector3(280,92,1530)
const ROAD_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D plan : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet;
void fragment() {
	vec4 mask = texture(plan,UV);
	vec2 p = UV*vec2(80.0,96.0);
	vec3 gravel = texture(aggregate,p*.48).rgb;
	float n = dot(gravel,vec3(.29,.54,.17));
	float detail = texture(aggregate,p*2.1).g;
	vec2 tile = p/vec2(.46,.33);
	tile.x += mod(floor(tile.y),2.) * .5;
	vec2 s = .5-abs(fract(tile)-.5);
	float dd = max(fwidth(p.x),fwidth(p.y));
	float joint = (1.-smoothstep(.005,.024,min(s.x,s.y)))*(1.-smoothstep(.024,.15,dd));
	vec3 pigment = mask.rgb;
	float slabs = smoothstep(.035,.100,max(max(pigment.r,pigment.g),pigment.b)-min(min(pigment.r,pigment.g),pigment.b));
	float tonal = fract(dot(mod(floor(tile),vec2(109.,79.)),vec2(.317,.719)));
	// Let the final aggregate show through the worn tarmac at both
	// valley transitions and on the old pasture connection. Keep the
	// south painted crossing legible without a perfectly rectangular edge.
	float boundary=min(80.-p.x,96.-p.y);
	float loose=min(smoothstep(.08,2.66,boundary),smoothstep(.0,1.62,p.y));
	float grain=clamp(.19+n*.62+detail*.42,.08,.91);
	float paint=smoothstep(.55,.76,pigment.b);
	if(mask.a < .47 || max(loose,paint*smoothstep(.0,.33,p.y)) < grain-.08) {discard;}
	float wear = .76+clamp(n*.34+detail*.34,.035,.58);
	ALBEDO = pigment*wear*(1.+slabs*((tonal-.5)*.115-.31*joint))*(1.-wet*.28);
	ROUGHNESS = mix(.92-.08*detail,.44,wet);
	SPECULAR = .17+wet*.16;
}
"""
var _finish: ShaderMaterial
var _bulbs: StandardMaterial3D
var _body: StaticBody3D
var _art: RefCounted
var _tree_points: Array[Transform3D]=[]

func build(tree_lods: Array,leaf: ShaderMaterial,bark: StandardMaterial3D) -> void:
	_paving()
	_body=StaticBody3D.new()
	_body.name="FootwayFurniture"
	_body.collision_layer=1
	_body.collision_mask=0
	add_child(_body)
	_art=Art.new()
	_bulbs=_art.material("glow")
	_pergola(Rural.CHASHMASOR_GARDEN-ORIGIN)
	_shelter(Rural.CHASHMASOR_SHELTER-ORIGIN)
	_fountain(Rural.CHASHMASOR_FOUNTAIN-ORIGIN)
	_parking(Rural.CHASHMASOR_PARKING-ORIGIN)
	_seating()
	_groves(tree_lods,leaf,bark)
	var furniture:MeshInstance3D=_art.finish(self,"MarketStreetFurniture",160.0)
	_water(furniture)
	_garden_proxies()
	_contacts()
	_art=null

func set_weather(state: Dictionary) -> void:
	_finish.set_shader_parameter("wet",float(state.get("wetness",0.0)))
	_bulbs.emission_energy_multiplier=.08+1.7*(1.0-float(state.get("daylight",1.0)))

func _paving() -> void:
	var shader:=Shader.new()
	shader.code=ROAD_SHADER
	_finish=ShaderMaterial.new()
	_finish.shader=shader
	_finish.set_shader_parameter("plan",MASK)
	_finish.set_shader_parameter("aggregate",GRAIN)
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
		_box(at+Vector3(.75,.31+j*.17,0),Vector3(.073,.119,4.0),WOOD,"cedar")
	_block(at+Vector3(.75,1.08,0),Vector3(.082,1.88,4.01))
	_box(at+Vector3(0,2.5,0),Vector3(2.28,.152,4.66),GLAZE,"metal")
	for j in 15:
		_box(at+Vector3(0,2.59,-2.17+j*.31),Vector3(2.16,.034,.040),IRON,"metal")
	_block(at+Vector3(0,2.5,0),Vector3(2.28,.152,4.66))
	_box(at+Vector3(-1.12,2.40,0),Vector3(.1,.39,4.65),IRON)
	_box(at+Vector3(-1.18,2.23,0),Vector3(.04,.045,4.64),COPPER)
	Art.sign_text(self,at+Vector3(-1.18,2.427,0),"ИСТГОҲ  ·  ЧАШМАСОР",.229,PALE,-PI/2)
	_bench(at+Vector3(.28,0,.25),-PI/2)
	# Simple bus glyph for recognition at a glance.
	var sign:=at+Vector3(-1.61,1.98,2.56)
	_art.rod(sign-Vector3.UP*1.98,sign,.045,IRON,"metal",6)
	_block(sign-Vector3.UP*.82,Vector3(.11,2.26,.12))
	_box(sign,Vector3(.10,.82,.67),Color("2c6187"))
	_box(sign+Vector3(-.056,0,0),Vector3(.015,.54,.42),PALE)
	_box(sign+Vector3(-.068,.083,0),Vector3(.015,.209,.35),IRON)
	for s:float in [-1,1]:
		_box(sign+Vector3(-.066,-.26,.144*s),Vector3(.031,.124,.079),IRON)

func _fountain(at:Vector3) -> void:
	# A glazed octagonal water garden with a low, two-tier central bowl.
	for i in 8:
		var yaw:float=i*PI/4.0
		var radial:=Vector3(sin(yaw),0,cos(yaw))
		var p:=at+radial*1.72
		_box(p+Vector3.UP*.204,Vector3(1.526,.382,.241),PALE,"stone",yaw)
		_box(p+Vector3.UP*.33,Vector3(1.49,.088,.256),GLAZE,"matte",yaw)
		_box(p+Vector3.UP*.418,Vector3(1.573,.108,.344),PALE,"matte",yaw)
		_block(p+Vector3.UP*.23,Vector3(1.47,.45,.34),yaw)
	_art.rod(at+Vector3.UP*.014,at+Vector3.UP*.295,1.695,Color("368b8b"),"paint",16)
	for row in [[.29,.325,.51,.51,PALE],[.325,.45,.474,.436,GLAZE],[.45,.50,.45,.45,COPPER],[.50,.55,.44,.27,GLAZE],[.55,.97,.26,.126,PALE],[.97,1.22,.17,.71,GLAZE],[1.22,1.275,.74,.74,PALE],[1.275,1.29,.65,.65,Color("498782")],[1.29,1.54,.194,.127,GLAZE],[1.54,1.78,.087,.34,COPPER]]:
		_art.rod(at+Vector3.UP*row[0],at+Vector3.UP*row[1],row[2],row[4],"matte",16,row[3])
	_block(at+Vector3.UP*.645,Vector3(.70,1.29,.70))
	for y in [.57,.95,1.235,1.47]:
		var rad:float=.289 if y<.7 else (.181 if y<1.0 else (.748 if y<1.3 else .17))
		_art.rod(at+Vector3.UP*y,at+Vector3.UP*(y+.026),rad,COPPER,"metal",16)
	for i in 8:
		var direction:=Vector3(sin(i*PI/4.0),0,cos(i*PI/4.0))
		var tip:=at+direction*.69+Vector3.UP*1.286
		for k in range(1,6):
			var t:=float(k)/5.0
			var next:=at+direction*(.69+t*.47)+Vector3.UP*(1.297-1.015*t*t)
			_art.beam(tip,next,.025,.031,Color(.52,.84,.89,.53),"glass")
			tip=next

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

func _groves(lods:Array,leaf:ShaderMaterial,bark:StandardMaterial3D) -> void:
	# Trees frame the schools, central garden, pickup courtyard and houses.
	# Irregular spacing, varied aspect and a single shared stem+leaf pair.
	for item in [[244.7,1487.9,1.28],[245.36,1494.1,1.01],[263.61,1494.87,.84],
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
		_block(p+Vector3.UP*1.16,Vector3(.34*scale_factor,2.32,.34*scale_factor))
	for layer in 2:
		var group:=MultiMesh.new()
		group.transform_format=MultiMesh.TRANSFORM_3D
		group.mesh=lods[2][layer]
		group.instance_count=_tree_points.size()
		for i in group.instance_count:group.set_instance_transform(i,_tree_points[i])
		var node:=MultiMeshInstance3D.new()
		node.name="OrchardLeaves" if layer else "OrchardWood"
		node.multimesh=group
		node.material_override=leaf if layer else bark
		node.visibility_range_end=185
		if layer:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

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
	var model:=art.finish(self,"CourtyardFenceDistance",168.0,false)
	model.visibility_range_begin=62.0
	var built:=false
	for house: Node3D in get_parent().buildings:
		if not built:
			model.global_transform=house.global_transform
			built=true
		else:
			var twin:=MeshInstance3D.new()
			twin.name="CourtyardFenceDistance"
			twin.mesh=model.mesh
			twin.visibility_range_begin=62.0
			twin.visibility_range_end=168.0
			twin.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(twin)
			twin.global_transform=house.global_transform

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

func _water(mesh:MeshInstance3D) -> void:
	var index:=(mesh.mesh as ArrayMesh).surface_find_by_name("paint")
	if index<0:return
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
uniform vec2 center;
varying vec2 radial;
void vertex() {radial=VERTEX.xz-center;}
void fragment() {
	float r=length(radial);
	float wobble=sin(radial.x*19.+TIME*2.1)*.017+cos(radial.y*22.+TIME*1.7)*.019;
	float light=sin(r*27.-TIME*3.7+wobble*32.)*.5+.5;
	float bubbles=smoothstep(.84,1.,light)*exp(-abs(r-1.19)*4.45);
	float sheen=pow(max(.0,dot(normalize(radial+vec2(.0001)),vec2(.707,.707))),6.);
	ALBEDO=mix(vec3(.021,.16,.15),vec3(.105,.43,.435),light*.46+sheen*.27);
	ALBEDO+=vec3(.41,.55,.54)*bubbles*.43;
	ROUGHNESS=.35+wobble*1.3;
	SPECULAR=.25;
	NORMAL=normalize(NORMAL + vec3(wobble*.84,light*.065-.03,.0));
}
"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	var p:=Rural.CHASHMASOR_FOUNTAIN-ORIGIN
	mat.set_shader_parameter("center",Vector2(p.x,p.z))
	mesh.set_surface_override_material(index,mat)
