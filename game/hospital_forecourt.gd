extends RefCounted
## A modest extension of the developed Chashmasor frontage. Its level paving
## wings sit beside the access ramp, never on the slope south of the village.
const Art = preload("res://game/model.gd")
const Aggregate = preload("res://assets/surfaces/dry_river_pebbles.jpg")
const WEST := Rect2(250.60,1482.04,3.04,4.36)
const EAST := Rect2(256.36,1482.04,3.04,4.36)
const ENTRY := Rect2(253.64,1482.04,2.72,1.63)
const PAVERS := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	vec2 tiles = UV / vec2(.54,.66);
	vec2 cell = floor(tiles);
	vec2 f = fract(tiles);
	float edge = min(min(f.x,1.0-f.x),min(f.y,1.0-f.y));
	float joint = 1.0-smoothstep(.012,.052,edge);
	float stagger = fract(sin(dot(cell, vec2(37.1,59.7))) * 5761.2);
	vec3 grain = texture(gravel,UV*.83).rgb;
	vec3 pale = mix(vec3(.48,.46,.405),grain*.71,.37);
	ALBEDO = mix(pale*(.92+stagger*.15),vec3(.30,.278,.239),.61*joint);
	ROUGHNESS = .96;
}
"""

static func _paving(ground: Callable, host: Node3D) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shader := Shader.new()
	shader.code=PAVERS
	var mat := ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("gravel",Aggregate)
	st.set_material(mat)
	for rect: Rect2 in [WEST,EAST,ENTRY]:
		var xs := ceili(rect.size.x/.51)
		var zs := ceili(rect.size.y/.51)
		for ix in xs:
			for iz in zs:
				var x0 := rect.position.x+rect.size.x*ix/xs
				var x1 := rect.position.x+rect.size.x*(ix+1)/xs
				var z0 := rect.position.y+rect.size.y*iz/zs
				var z1 := rect.position.y+rect.size.y*(iz+1)/zs
				for q: Vector2 in [Vector2(x0,z0),Vector2(x1,z0),Vector2(x1,z1),Vector2(x0,z0),Vector2(x1,z1),Vector2(x0,z1)]:
					st.set_normal(Vector3.UP)
					st.set_uv(q)
					st.add_vertex(host.to_local(Vector3(q.x,float(ground.call(q.x,q.y))+.036,q.y)))
	var p := MeshInstance3D.new()
	p.name="LevelPaving"
	p.mesh=st.commit()
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

static func _ground_point(ground: Callable, host: Node3D,x: float,z: float) -> Vector3:
	return host.to_local(Vector3(x,float(ground.call(x,z))+.036,z))

static func build(host: Node3D, ground: Callable) -> Node3D:
	var court := Node3D.new()
	court.name="HospitalForecourt"
	court.add_child(_paving(ground,host))
	var art := Art.new()
	var body := StaticBody3D.new()
	body.name="ForecourtFurniture"
	body.collision_layer=1
	body.collision_mask=0
	court.add_child(body)
	var iron := Color("3b5857")
	var wood := Color("ae7951")
	var trim := Color("d4e0d7")
	for side: int in [-1,1]:
		var at := _ground_point(ground,host,255+side*3.35,1485.24)
		# Benches face inward, parallel to the accessible ramp. Separate seat/back
		# support leaves the volume above the seat unblocked.
		for z in [-.69,.69]:
			art.box(at+Vector3(.13*side,.22,z),Vector3(.075,.44,.07),iron,"metal")
			art.box(at+Vector3(-.17*side,.22,z),Vector3(.075,.44,.07),iron,"metal")
			art.box(at+Vector3(-.225*side,.62,z),Vector3(.052,.45,.055),iron,"metal")
		for x in [-.167,-.055,.057,.169]:
			art.box(at+Vector3(x,.443,0),Vector3(.104,.055,1.91),wood,"cedar")
		for y in [.594,.704,.814]:
			art.box(at+Vector3(-.258*side,y,0),Vector3(.052,.086,1.91),wood,"cedar")
		Art.collider(body,at+Vector3(0,.447,0),Vector3(.455,.075,1.91))
		Art.collider(body,at+Vector3(-.258*side,.698,0),Vector3(.07,.335,1.91))
		var bollard := _ground_point(ground,host,255+side*3.89,1482.23)
		art.box(bollard+Vector3(0,.075,0),Vector3(.23,.15,.23),Color("aaa99d"),"stone")
		art.rod(bollard+Vector3.UP*.14,bollard+Vector3.UP*.82,.055,iron,"metal",8)
		art.box(bollard+Vector3.UP*.83,Vector3(.13,.13,.13),trim,"glow")
		Art.collider(body,bollard+Vector3.UP*.43,Vector3(.20,.86,.20))
		var verge := _ground_point(ground,host,255.0+side*4.40,1484.22)
		art.box(verge-Vector3.UP*.024,Vector3(.115,.070,4.43),Color("8d8979"),"stone")
		var planter := _ground_point(ground,host,255.0+side*4.07,1486.07)
		art.box(planter+Vector3.UP*.125,Vector3(.65,.25,.44),Color("a39b86"),"stone")
		art.box(planter+Vector3.UP*.247,Vector3(.69,.046,.47),Color("c5baa2"),"stone")
		art.box(planter+Vector3.UP*.273,Vector3(.50,.022,.28),Color("554936"))
		Art.collider(body,planter+Vector3.UP*.13,Vector3(.69,.26,.47))
		for leaf in 8:
			var heading := float(leaf)*2.39996
			var radial := Vector3(cos(heading),0.0,sin(heading))
			var wing := Vector3(-radial.z,0.0,radial.x)*.055
			var stalk := planter+Vector3.UP*(.28+.039*sin(heading))
			var tip := stalk+radial*.216+Vector3.UP*(.19+.054*cos(2.0*heading))
			var mid := stalk.lerp(tip,.60)
			var shade := Color("71804b").lerp(Color("435b39"),float(leaf%3)*.36)
			art.quad(stalk,mid+wing,tip,mid-wing,shade)
			art.quad(mid-wing,tip,mid+wing,stalk,shade.darkened(.15))
	var sign := _ground_point(ground,host,260.75,1484.72)
	for x in [-.58,.58]:
		art.rod(sign+Vector3(x,0,0),sign+Vector3(x,1.67,0),.036,iron,"metal",8)
		Art.collider(body,sign+Vector3(x,.835,0),Vector3(.085,1.67,.085))
	art.box(sign+Vector3(0,1.49,0),Vector3(1.57,.47,.087),Color("54716a"),"metal")
	art.box(sign+Vector3(0,1.49,.047),Vector3(1.49,.408,.014),Color("264b49"))
	Art.collider(body,sign+Vector3(0,1.49,0),Vector3(1.57,.47,.087))
	var label := Label3D.new()
	label.name="VillageWayfinding"
	label.text="БЕМОРХОНА  ↗\nМАКТАБ · МИЛИТСИЯ  ←"
	label.font_size=31
	label.pixel_size=.0031
	label.outline_size=3
	label.modulate=Color("eff0da")
	label.position=sign+Vector3(0,1.495,.056)
	court.add_child(label)
	art.finish(court,"ForecourtFurnitureMesh",95.0)
	return court
