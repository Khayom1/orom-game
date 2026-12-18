extends RefCounted
## H13/#129 fitted visual dressing for p013_n01's actual work desk and
## the assigned, existing study desks of p013_n02 (13) and p013_n03 (8).
## No layout, transparent glazing, NPC, batch texture, or physical changes.
const FINISH := preload("res://assets/panj_housing/H13/h13_handwork_finish.gdshader")
const CEDAR := Color("#b78d67")
const WORKTOP := Color("#b68b67")
const LIGHT_WOOD := Color("#c4af8d")
const STAINED := Color("#624632")
const WARM := Color("#bf9770")
const RUBY := Color("#9d675e")
const SMOKE := Color("#718c93")
const MOSS := Color("#91a18c")
const BLUE := Color("#617782")
const COTTON := Color("#bcb093")
const PAGE := Color("#d6c9aa")
const INK := Color("#58656a")
const CLASP := Color("#9c8d6a")
const F := .118

var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var tag := PackedVector2Array()
var c := PackedColorArray()
var index := PackedInt32Array()

static func build() -> MeshInstance3D:
	var m := new()
	m._tailor()
	m._teen()
	m._early_reader()
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = m.v
	a[Mesh.ARRAY_NORMAL] = m.n
	a[Mesh.ARRAY_TEX_UV] = m.uv
	a[Mesh.ARRAY_TEX_UV2] = m.tag
	a[Mesh.ARRAY_COLOR] = m.c
	a[Mesh.ARRAY_INDEX] = m.index
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	var mat := ShaderMaterial.new()
	mat.shader = FINISH
	var inst := MeshInstance3D.new()
	inst.name = &"H13StudyAndTailorFinish"
	inst.mesh = array_mesh
	inst.material_override = mat
	inst.visibility_range_end = 24.0
	inst.visibility_range_end_margin = 3.0
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return inst

func _tailor() -> void:
	# Existing worktop is 1.31 × 0.61 m, top at F + .78; both the original
	# machine and its support are untouched. Dress the accessible front half.
	_top(.158,1.460,4.007,4.610,F+.783,WORKTOP,1)
	_front(.166,1.455,.833,.895,4.003,false,CEDAR,1)
	# Several fabric folds lie below the existing metal foot and above the
	# wood surface. Nothing spans the working aisle or the chair.
	_fold(.199,.651,4.014,4.293,.911,SMOKE)
	_fold(.275,.586,4.037,4.166,.924,MOSS)
	# A pattern cutout lies on the clear table corner, not on the machine.
	var p := [Vector2(.975,4.084),Vector2(1.238,4.074),Vector2(1.217,4.186),
		Vector2(1.059,4.213),Vector2(1.006,4.162)]
	for i in range(1,p.size()-1):
		_tri(Vector3(p[0].x,.910,p[0].y),Vector3(p[i+1].x,.910,p[i+1].y),
			Vector3(p[i].x,.910,p[i].y),PAGE,0)
	_strip(Vector2(1.016,4.114),Vector2(1.201,4.104),.912,.012,INK)
	_strip(Vector2(1.050,4.168),Vector2(1.181,4.149),.912,.009,STAINED)
	# Preserve the closed needle/tool box. These are shallow surface skins,
	# lid band and catch; its contents are not represented or exposed.
	_top(1.235,1.445,4.314,4.445,1.039,STAINED,1)
	_front(1.236,1.444,1.012,1.037,4.311,false,CEDAR,1)
	_front(1.247,1.433,.900,1.016,4.315,false,STAINED,1)
	_side(1.241,.902,1.020,4.318,4.442,false,STAINED,1)
	_front(1.319,1.363,.973,1.003,4.284,false,CLASP,5)
	# Unify the old coarse checker on the cut edges, but retain the four
	# shelves, stack volumes and layer count. Distinct dye by shelf level.
	var shelf_colors: Array[Color] = [COTTON,RUBY,SMOKE,MOSS]
	var levels: Array[float] = [.46,.84,1.24,1.64]
	for j in levels.size():
		for k in 4:
			var x_half := (.40-float(k)*.019)*.5
			var z_half := (.40-float(k)*.011)*.5
			var center_y := levels[j]+.047+float(k)*.025
			var dye := shelf_colors[(j+k)%shelf_colors.size()]
			var delta_x := .003 if k%2==0 else .001
			var a := 1.84-x_half-delta_x
			var b := 1.84+x_half+delta_x
			var za := 4.50-z_half-.002
			var zb := 4.50+z_half+.002
			_front(a,b,center_y-.014,center_y+.016,za,false,dye,2)
			_side(a,center_y-.014,center_y+.016,za,zb,false,dye.darkened(.08),2)
			if k == 3:
				_fold(a,b,za,zb,center_y+.017,dye,2)

func _teen() -> void:
	# p013_n02: the taller square-corner desk and two original subject
	# shelves remain. Use notebooks, ruler and ruled/diagram practice.
	var y := F+.66
	_top(-.295,.695,-4.573,-4.066,y+.004,WORKTOP,1)
	_skins_on_books(.20,-4.32,y,[BLUE,SMOKE,MOSS,WARM])
	_skin_pencil_case(.44,-4.288,y,BLUE)
	# Work surface in front of the old closed stack; choose a slim workbook,
	# leaving clear drawing area on the right for the original pencil case.
	_book(-.226,.146,-4.232,-4.073,y+.009,false)
	_ink_strip(Vector2(-.172,-4.196),Vector2(-.060,-4.131),-.226,.146,y+.009,.005,INK)
	_ink_strip(Vector2(-.060,-4.131),Vector2(-.088,-4.214),-.226,.146,y+.009,.004,INK)
	_ink_strip(Vector2(-.088,-4.214),Vector2(-.172,-4.196),-.226,.146,y+.009,.004,INK)
	_strip(Vector2(.226,-4.413),Vector2(.486,-4.413),y+.032,.016,CLASP)
	_strip(Vector2(.218,-4.167),Vector2(.356,-4.134),y+.008,.011,INK)
	for k in 5:
		var x := .24+float(k)*.045
		_strip(Vector2(x,-4.421),Vector2(x,-4.410),y+.034,.003,STAINED)

func _early_reader() -> void:
	# p013_n03: keep the lower desk's original rounded corners. Fill only an
	# inset polygon, not the invisible square corner or the child's legroom.
	var y := F+.55
	_round_top(3.41,-4.34,.890,.499,.068,y+.003,LIGHT_WOOD,1)
	_skins_on_books(3.41,-4.34,y,[RUBY,WARM,MOSS,SMOKE])
	_skin_pencil_case(3.65,-4.308,y,MOSS)
	_book(3.153,3.451,-4.248,-4.099,y+.008,true)
	# Larger visual writing guides and three coloured counting blocks,
	# distinct from the teen's grid/geometry page and without fictional grades.
	for i in 3:
		var x := 3.173+float(i)*.030
		_ink_patch(x,x+.022,-4.164,-4.139,3.153,3.451,y+.008,[RUBY,MOSS,SMOKE][i])
	for i in 3:
		var z := -4.217+float(i)*.040
		_ink_strip(Vector2(3.327,z),Vector2(3.426,z),3.153,3.451,y+.008,.004,INK)
	_strip(Vector2(3.03,-4.192),Vector2(3.102,-4.125),y+.008,.019,RUBY)
	# Front spines fitted onto the existing reachable row, so the original
	# shelf is readable rather than a dithered strip. No new floor storage.
	for i in 4:
		var x := 2.23 + float(i)*.128
		_front(x-.024,x+.024,.69,.84,-4.478,true,[MOSS,COTTON,SMOKE,RUBY][i],0)

func _skins_on_books(x:float,z:float,y:float,tints:Array) -> void:
	for i in 4:
		var xx := x-.192+float(i)*.048
		var yy := y+.011+float(i)*.017
		var dye: Color = tints[i]
		_front(xx-.109,xx+.109,yy-.011,yy+.012,z+.081,true,dye,0)
		_side(xx-.111,yy-.011,yy+.012,z-.079,z+.080,false,dye.darkened(.04),0)
		_top(xx-.109,xx+.109,z-.079,z+.079,yy+.013,dye,0)

func _skin_pencil_case(x:float,z:float,y:float,dye:Color) -> void:
	_top(x-.052,x+.052,z-.048,z+.046,y+.089,dye,2)
	_front(x-.052,x+.052,y+.007,y+.089,z+.049,true,dye,2)
	_side(x-.053,y+.007,y+.089,z-.047,z+.047,false,dye.darkened(.05),2)
	_top(x-.040,x+.041,z-.037,z-.028,y+.091,CLASP,5)

func _book(x0:float,x1:float,z0:float,z1:float,y:float,young:bool) -> void:
	var fold := (x0+x1)*.5
	var dye := MOSS if young else SMOKE
	var paper_kind := 4 if young else 3
	_top(x0,x1,z0,z1,y,dye,0)
	_top(x0+.004,x1-.004,z0+.006,z1-.006,y+.008,COTTON,0)
	_quad(Vector3(x0+.011,y+.018,z1-.012),Vector3(fold-.002,y+.008,z1-.012),
		Vector3(fold-.002,y+.008,z0+.011),Vector3(x0+.011,y+.018,z0+.011),PAGE,paper_kind)
	_quad(Vector3(fold+.002,y+.008,z1-.012),Vector3(x1-.011,y+.018,z1-.012),
		Vector3(x1-.011,y+.018,z0+.011),Vector3(fold+.002,y+.008,z0+.011),PAGE,paper_kind)
	_strip(Vector2(fold-.003,z0+.006),Vector2(fold-.003,z1+.014),y+.009,.010,dye)

func _fold(x0:float,x1:float,z0:float,z1:float,y:float,dye:Color,k:int=2) -> void:
	for row in 4:
		var a := float(row)/4.0
		var b := float(row+1)/4.0
		var ya := y + sin(a*PI)*.016
		var yb := y + sin(b*PI)*.016
		var za := lerpf(z0,z1,a)
		var zb := lerpf(z0,z1,b)
		_quad(Vector3(x0-.010*sin(b*PI),yb,zb),Vector3(x1,yb,zb),
			Vector3(x1,ya,za),Vector3(x0-.010*sin(a*PI),ya,za),dye.lerp(COTTON,b*.13),k)

func _round_top(x:float,z:float,w:float,d:float,r:float,y:float,dye:Color,k:int) -> void:
	var a := w*.5
	var b := d*.5
	var outline: Array[Vector2] = [Vector2(-a+r,-b),Vector2(a-r,-b),Vector2(a,-b+r),
		Vector2(a,b-r),Vector2(a-r,b),Vector2(-a+r,b),Vector2(-a,b-r),Vector2(-a,-b+r)]
	for j in outline.size():
		var u := outline[j]
		var f := outline[(j+1)%outline.size()]
		_tri(Vector3(x,y,z),Vector3(x+f.x,y,z+f.y),Vector3(x+u.x,y,z+u.y),dye,k,
			PackedVector2Array([Vector2(.5,.5),Vector2(.5+f.x/w,.5+f.y/d),Vector2(.5+u.x/w,.5+u.y/d)]))

func _paper_pos(p:Vector2,x0:float,x1:float,y:float) -> Vector3:
	# The two page planes rise by 10 mm toward the binding's outer corners.
	# Ink uses the same slope, with a 1.4 mm bias; no flickering overlap.
	var center := (x0+x1)*.5
	var ratio := clampf((absf(p.x-center)-.002)/(center-x0-.013),0,1)
	return Vector3(p.x,y+.0094+ratio*.010,p.y)

func _ink_strip(a:Vector2,b:Vector2,x0:float,x1:float,y:float,w:float,dye:Color) -> void:
	var f := (b-a).normalized()
	var e := Vector2(-f.y,f.x)*w*.5
	_quad(_paper_pos(a-e,x0,x1,y),_paper_pos(a+e,x0,x1,y),
		_paper_pos(b+e,x0,x1,y),_paper_pos(b-e,x0,x1,y),dye,0)

func _ink_patch(a:float,b:float,c0:float,c1:float,x0:float,x1:float,y:float,dye:Color) -> void:
	_quad(_paper_pos(Vector2(a,c1),x0,x1,y),_paper_pos(Vector2(b,c1),x0,x1,y),
		_paper_pos(Vector2(b,c0),x0,x1,y),_paper_pos(Vector2(a,c0),x0,x1,y),dye,0)

func _strip(a:Vector2,b:Vector2,y:float,w:float,dye:Color) -> void:
	var direction := (b-a).normalized()
	var e := Vector2(-direction.y,direction.x)*w*.5
	_quad(Vector3(a.x-e.x,y,a.y-e.y),Vector3(a.x+e.x,y,a.y+e.y),
		Vector3(b.x+e.x,y,b.y+e.y),Vector3(b.x-e.x,y,b.y-e.y),dye,0)

func _front(x0:float,x1:float,y0:float,y1:float,z:float,positive:bool,dye:Color,k:int) -> void:
	var a:float = x0 if positive else x1
	var b:float = x1 if positive else x0
	_quad(Vector3(a,y0,z),Vector3(b,y0,z),Vector3(b,y1,z),Vector3(a,y1,z),dye,k)

func _side(x:float,y0:float,y1:float,z0:float,z1:float,positive:bool,dye:Color,k:int) -> void:
	var a:float = z1 if positive else z0
	var b:float = z0 if positive else z1
	_quad(Vector3(x,y0,a),Vector3(x,y0,b),Vector3(x,y1,b),Vector3(x,y1,a),dye,k)

func _top(x0:float,x1:float,z0:float,z1:float,y:float,dye:Color,k:int) -> void:
	_quad(Vector3(x0,y,z1),Vector3(x1,y,z1),Vector3(x1,y,z0),Vector3(x0,y,z0),dye,k)

func _tri(a:Vector3,b:Vector3,p:Vector3,dye:Color,k:int,tex:PackedVector2Array=PackedVector2Array()) -> void:
	var i := v.size()
	var norm := (b-a).cross(p-a).normalized()
	v.append_array([a,b,p])
	uv.append_array(tex if not tex.is_empty() else PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE]))
	for j in 3:
		n.append(norm)
		tag.append(Vector2(k,0))
		c.append(dye.srgb_to_linear())
	index.append_array([i,i+2,i+1])

func _quad(a:Vector3,b:Vector3,p:Vector3,q:Vector3,dye:Color,k:int) -> void:
	var i := v.size()
	var norm := (b-a).cross(p-a).normalized()
	v.append_array([a,b,p,q])
	uv.append_array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
	for j in 4:
		n.append(norm)
		tag.append(Vector2(k,0))
		c.append(dye.srgb_to_linear())
	index.append_array([i,i+2,i+1,i,i+3,i+2])
