extends RefCounted
## H01/#121 only. Authored positions follow the mounted one-storey room plan.
## This visual batch does not replace the shell, doors, glass, NPCs or hulls.
const FINISH = preload("res://assets/panj_housing/H01/h01_finish.gdshader")
const FLOOR = 1.0
const FABRIC = 2.0
const POTTERY = 3.0
const WOOD = 4.0
const IVORY = Color("#eee2c9")
const BUTTER = Color("#d4ba95")
const RED = Color("#79473f")
const FIG = Color("#694953")
const INDIGO = Color("#385b66")
const WHEAT = Color("#be945e")
const DARK = Color("#504238")
const WALNUT = Color("#6c4f32")
const OLIVE = Color("#567575")
const CREAM = Color("#ddd1ab")
const BLUE = Color("#527582")
var _st := SurfaceTool.new()
var _faces := 0

func install(home: Node3D, interior: MeshInstance3D) -> void:
	if interior.mesh==null or interior.mesh.get_surface_count()!=1: return
	var old := interior.mesh.surface_get_material(0) as StandardMaterial3D
	if old==null or old.albedo_texture==null: return
	var lime := ShaderMaterial.new()
	lime.shader=FINISH
	lime.set_shader_parameter("palette",old.albedo_texture)
	interior.set_surface_override_material(0,lime)
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The collidable slab is y=.1400. This thin wear layer is wholly inside
	# exterior wall faces and below both existing carpet and bathroom tile.
	_quad(Vector3(-4.885,.143,-5.285),Vector3(-4.885,.143,5.285),Vector3(4.885,.143,5.285),Vector3(4.885,.143,-5.285),Color("#a08060"),FLOOR,Vector3.UP)
	_living_room()
	_study()
	_parents_and_entry()
	_st.index()
	var mesh := _st.commit()
	if mesh==null: return
	var mat := ShaderMaterial.new()
	mat.shader=FINISH
	mat.set_shader_parameter("palette",old.albedo_texture)
	mat.set_shader_parameter("new_details",true)
	var trim := MeshInstance3D.new()
	trim.name="H01AuthoredRoomFinish"
	trim.mesh=mesh
	trim.material_override=mat
	trim.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trim.visibility_range_end=interior.visibility_range_end
	trim.visibility_range_end_margin=interior.visibility_range_end_margin
	trim.set_meta("triangle_count",_faces)
	trim.set_meta("origin_scope","h01_121_interiors_visual_only")
	home.add_child(trim)

func _vertex(p: Vector3, n: Vector3, c: Color, uv: Vector2, id: float) -> void:
	_st.set_color(c)
	_st.set_normal(n)
	_st.set_uv(uv)
	_st.set_uv2(Vector2(id,0.0))
	_st.add_vertex(p)

func _tri(a:Vector3,b:Vector3,c:Vector3,t:Color,id:float,n:=Vector3.ZERO)->void:
	var face:=(b-a).cross(c-a).normalized()
	if n.is_zero_approx(): n=face
	var bv:=b
	var cv:=c
	# Godot regards clockwise triangles as front faces. Make the authored
	# normal agree, otherwise the two-sided shader darkens visible fabric.
	if face.dot(n)>0: bv=c;cv=b
	_vertex(a,n,t,Vector2(0,0),id)
	_vertex(bv,n,t,Vector2(1,0),id)
	_vertex(cv,n,t,Vector2(1,1),id)
	_faces+=1

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,t:Color,id:float,n:=Vector3.ZERO)->void:
	var face:=(b-a).cross(c-a).normalized()
	if n.is_zero_approx(): n=face
	var bv:=b
	var dv:=d
	if face.dot(n)>0: bv=d;dv=b
	_vertex(a,n,t,Vector2(0,0),id);_vertex(bv,n,t,Vector2(1,0),id);_vertex(c,n,t,Vector2(1,1),id)
	_vertex(a,n,t,Vector2(0,0),id);_vertex(c,n,t,Vector2(1,1),id);_vertex(dv,n,t,Vector2(0,1),id)
	_faces+=2

func _box(c:Vector3,s:Vector3,t:Color,kind:float)->void:
	var d:=s*.5
	var a:=c+Vector3(-d.x,-d.y,-d.z);var b:=c+Vector3(d.x,-d.y,-d.z)
	var e:=c+Vector3(-d.x,-d.y,d.z);var f:=c+Vector3(d.x,-d.y,d.z)
	var u:=Vector3.UP*s.y
	_quad(a,e,f,b,t.darkened(.22),kind,Vector3.DOWN)
	_quad(a+u,b+u,f+u,e+u,t,kind,Vector3.UP)
	_quad(a,b,b+u,a+u,t.darkened(.12),kind,Vector3.FORWARD)
	_quad(e,e+u,f+u,f,t.darkened(.06),kind,Vector3.BACK)
	_quad(a,a+u,e+u,e,t.darkened(.14),kind,Vector3.LEFT)
	_quad(b,f,f+u,b+u,t,kind,Vector3.RIGHT)

func _rod(a:Vector3,b:Vector3,r:float,t:Color,kind:float,sides:=6)->void:
	var axis:=(b-a).normalized()
	var u:=axis.cross(Vector3.UP if absf(axis.y)<.84 else Vector3.RIGHT).normalized()
	var v:=u.cross(axis)
	for i in sides:
		var j:=TAU*float(i)/sides;var k:=TAU*float(i+1)/sides
		var n:=u*cos(j)+v*sin(j);var m:=u*cos(k)+v*sin(k)
		_quad(a+n*r,a+m*r,b+m*r,b+n*r,t,kind,(n+m).normalized())

func _ring_pot(at:Vector3,rings:Array[Vector2],c:Color)->void:
	for j in range(1,rings.size()):
		for i in 8:
			var a:=TAU*float(i)/8.0;var b:=TAU*float(i+1)/8.0
			var r:=rings[j-1];var q:=rings[j]
			var m:=Vector3(cos(a),0,sin(a));var n:=Vector3(cos(b),0,sin(b))
			var normal:=((m+n).normalized()+Vector3.UP*(r.x-q.x)/maxf(.018,q.y-r.y)).normalized()
			_quad(at+m*r.x+Vector3.UP*r.y,at+n*r.x+Vector3.UP*r.y,at+n*q.x+Vector3.UP*q.y,at+m*q.x+Vector3.UP*q.y,c if j%3 else c.lightened(.14),POTTERY,normal)

func _cushion(z:float,c:Color)->void:
	# Sculpted soft face/rim of original low platform's shallow back block.
	var rim:=PackedVector3Array()
	var face:=PackedVector3Array()
	for i in 12:
		var a:=TAU*float(i)/12.0
		var u:=cos(a);var v:=sin(a)
		u=signf(u)*pow(absf(u),.55);v=signf(v)*pow(absf(v),.55)
		rim.append(Vector3(-4.557,.833+.197*u,z+.304*v))
		face.append(Vector3(-4.425,.83+.157*u,z+.26*v))
	for i in 12:
		var j:int=(i+1)%12
		_quad(rim[i],rim[j],face[j],face[i],c.darkened(.26 if i>5 else .11),FABRIC)
		_tri(face[i],face[j],Vector3(-4.383,.83,z),c.lerp(WHEAT,.07 if i%3==0 else .02),FABRIC,Vector3.RIGHT)
	# Narrow woven piping, on the face rather than extra freestanding furniture.
	for i:int in [2,8]:
		var j:int=(i+1)%12
		_rod(face[i]+Vector3.RIGHT*.002,face[j]+Vector3.RIGHT*.002,.008,WHEAT,FABRIC,4)

func _curtain(origin:Vector3,tangent:Vector3,inward:Vector3,length:float,flip:float)->void:
	var last:=Vector3.ZERO
	for i in 10:
		var u:=float(i)/9.0
		var hem:=.06*sin(u*PI)
		var place:=origin+tangent*(u*length*flip)+inward*(.021*sin(u*TAU*3.0))
		var skirt:=place+Vector3.UP*hem
		if i:
			var tint:=IVORY.lerp(BUTTER,.16+.22*(.5+.5*cos(u*TAU*3.0)))
			_quad(last,skirt,place+Vector3.UP*1.39,last+Vector3.UP*1.39,tint,FABRIC,inward)
			_quad(last+Vector3.UP*.088+inward*.002,skirt+Vector3.UP*.088+inward*.002,place+Vector3.UP*.125+inward*.002,last+Vector3.UP*.125+inward*.002,BUTTER,FABRIC,inward)
		last=skirt

func _living_room()->void:
	# Original bench and table footprints are unchanged.
	for z in [1.8,2.95,4.10]:
		_box(Vector3(-4.29,.723,z),Vector3(.97,.039,1.08),RED,FABRIC)
		_box(Vector3(-3.814,.725,z),Vector3(.012,.023,1.041),WHEAT,FABRIC)
	for pair in [[1.65,INDIGO],[2.55,FIG],[3.48,INDIGO.lightened(.06)],[4.22,RED]]:
		_cushion(pair[0],pair[1])
	_rod(Vector3(-4.865,2.48,1.06),Vector3(-4.865,2.48,3.00),.017,DARK,WOOD)
	_curtain(Vector3(-4.853,1.037,1.13),Vector3.BACK,Vector3.RIGHT,.45,1.0)
	_curtain(Vector3(-4.853,1.037,2.925),Vector3.BACK,Vector3.RIGHT,.46,-1.0)
	_rod(Vector3(-4.27,2.48,5.22),Vector3(-1.98,2.48,5.22),.017,DARK,WOOD)
	_curtain(Vector3(-4.22,1.037,5.215),Vector3.RIGHT,Vector3.FORWARD,.51,1.0)
	_curtain(Vector3(-2.04,1.037,5.215),Vector3.RIGHT,Vector3.FORWARD,.50,-1.0)
	# A small household textile, with a quiet diamond woven against the limewash.
	var x:=-4.877;var c:=Vector3(x,1.57,3.71)
	_quad(c+Vector3(0,-.23,-.31),c+Vector3(0,-.23,.31),c+Vector3(0,.23,.31),c+Vector3(0,.23,-.31),INDIGO,FABRIC,Vector3.RIGHT)
	c.x+=.002
	_quad(c+Vector3(0,-.17,0),c+Vector3(0,0,.265),c+Vector3(0,.17,0),c+Vector3(0,0,-.265),WHEAT,FABRIC,Vector3.RIGHT)
	c.x+=.001
	_quad(c+Vector3(0,-.11,0),c+Vector3(0,0,.189),c+Vector3(0,.11,0),c+Vector3(0,0,-.189),FIG,FABRIC,Vector3.RIGHT)
	_rod(Vector3(x,1.805,3.37),Vector3(x,1.805,4.05),.012,WALNUT,WOOD)
	# Original bowl stays. Glazed teatime pieces sit to one side.
	var pot:=Vector3(-2.52,.571,2.73)
	_ring_pot(pot,[Vector2(.052,0),Vector2(.097,.053),Vector2(.090,.116),Vector2(.065,.15),Vector2(.049,.162),Vector2(.010,.18)],OLIVE)
	_rod(pot+Vector3(-.075,.057,0),pot+Vector3(-.132,.125,-.006),.013,OLIVE,POTTERY,6)
	_rod(pot+Vector3(.083,.047,0),pot+Vector3(.119,.088,0),.009,OLIVE,POTTERY,5)
	_rod(pot+Vector3(.119,.088,0),pot+Vector3(.075,.125,0),.009,OLIVE,POTTERY,5)
	for v in [Vector3(-2.56,.571,2.39),Vector3(-3.23,.571,2.67)]:
		_ring_pot(v,[Vector2(.033,0),Vector2(.054,.041),Vector2(.052,.05),Vector2(.041,.048)],IVORY)

func _book(x:float,y:float,z:float,cover:Color,scale_m:float)->void:
	var w:=.216*scale_m;var h:=.158*scale_m
	_box(Vector3(x,y-.004,z),Vector3(w,.010,h),cover,WOOD)
	var a:=Vector3(x-w*.49,y+.014,z-h*.49)
	var b:=Vector3(x,y+.005,z-h*.49)
	var c:=Vector3(x,y+.005,z+h*.49)
	var d:=Vector3(x-w*.49,y+.013,z+h*.49)
	_quad(a,b,c,d,IVORY,WOOD,Vector3.UP)
	_quad(b,Vector3(x+w*.49,y+.012,z-h*.49),Vector3(x+w*.49,y+.015,z+h*.49),c,CREAM,WOOD,Vector3.UP)
	for i in 4:
		var zz:=z-.049*scale_m+i*.029*scale_m
		_quad(Vector3(x-w*.43,y+.016,zz),Vector3(x-w*.07,y+.010,zz),Vector3(x-w*.07,y+.010,zz+.003),Vector3(x-w*.43,y+.016,zz+.003),BLUE,WOOD,Vector3.UP)
	_rod(Vector3(x+w*.34,y+.017,z+.011),Vector3(x+w*.36,y+.020,z+.125*scale_m),.005,WHEAT,WOOD,5)

func _study()->void:
	# Noziya (10) already has the taller .66 m desk and two subject shelves;
	# Ikrom (7) keeps smaller handwritten exercise paper on his .55 m desk.
	_book(.690,.803,-4.44,INDIGO,1.0)
	_book(3.949,.693,-4.44,RED,.84)
	_box(Vector3(4.049,.695,-4.312),Vector3(.026,.013,.022),IVORY,WOOD)

func _parents_and_entry()->void:
	# One shared parental bedroom; folded winter bedding on their bed only.
	_box(Vector3(-4.01,.864,-3.17),Vector3(1.22,.054,.24),INDIGO,FABRIC)
	_box(Vector3(-4.01,.894,-3.14),Vector3(1.18,.013,.027),WHEAT,FABRIC)
	# The shop-work ledger belongs at Mehrona's existing entry shelf.
	_book(-.555,1.377,4.652,OLIVE,.55)
	# A faded cloth at the existing kitchen counter, away from circulation.
	_box(Vector3(4.18,1.113,4.95),Vector3(.24,.012,.20),BUTTER,FABRIC)
