extends RefCounted
## House 134 visual overlay only. Uses the existing guest room and staircase
## surfaces as survey references; never changes doors, navigation or physics.
const SHADER := preload("res://assets/panj_housing/H18/h18_fitted_finish.gdshader")
const GROUND := 0.09
const UPPER := 3.30
const WOOD := Color("#815434")
const RAIL := Color("#694737")
const PLUM := Color("#90484b")
const OCHRE := Color("#af8153")
const LINEN := Color("#cfb990")
const TEAL := Color("#467b77")
const TILE := Color("#a08570")
const BASE := Color("#74634f")

var v := PackedVector3Array()
var n := PackedVector3Array()
var u := PackedVector2Array()
var p := PackedVector2Array()
var c := PackedColorArray()
var i := PackedInt32Array()

static func build() -> MeshInstance3D:
	var b := new()
	b._guest()
	b._stairs()
	b._pantry()
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = b.v
	a[Mesh.ARRAY_NORMAL] = b.n
	a[Mesh.ARRAY_TEX_UV] = b.u
	a[Mesh.ARRAY_TEX_UV2] = b.p
	a[Mesh.ARRAY_COLOR] = b.c
	a[Mesh.ARRAY_INDEX] = b.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var result := MeshInstance3D.new()
	result.name = "H18FittedReceptionAndLanding"
	result.mesh = mesh
	result.material_override = material
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	result.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	result.visibility_range_end = 34.0
	result.visibility_range_end_margin = 3.0
	return result

func _guest() -> void:
	# The original stone slab is retained as backing and for its collider.
	_flat(-6.726,-1.225,-6.374,-0.722,GROUND+0.006,TILE,1.0,true)
	_flat(-5.610,-2.669,-4.554,-2.046,GROUND+0.029,PLUM,2.0)
	# Skirting stops on each side of the existing 1.32 m portal.
	_box(Vector3(-6.709,.171,-3.55),Vector3(.028,.142,5.63),BASE,4.0)
	_box(Vector3(-3.96,.171,-6.372),Vector3(5.50,.142,.027),BASE,4.0)
	_box(Vector3(-1.24,.171,-5.457),Vector3(.027,.142,1.84),BASE,4.0)
	_box(Vector3(-1.24,.171,-1.94),Vector3(.027,.142,1.97),BASE,4.0)
	_box(Vector3(-3.96,.171,-.724),Vector3(5.50,.142,.027),BASE,4.0)
	# Recover the visible seats and put a textile edge next to each cushion.
	_flat(-6.454,-5.644,-5.394,-1.908,GROUND+.501,PLUM,2.0)
	_flat(-6.315,-2.424,-6.273,-5.445,GROUND+.501,PLUM,2.0)
	for z in [-4.78,-3.60,-2.53]:
		_cushion(Vector3(-6.30,GROUND+.61,z),PI*.5)
	for x in [-5.40,-4.10,-3.0]:
		_cushion(Vector3(x,GROUND+.61,-6.10),0.0)
	# A shallow lined window recess and concealed edge trim, leaving every pane exposed.
	for x in [-4.65,-2.35]:
		var half := 0.79 if x < -4.0 else 0.71
		_box(Vector3(x,_ground_y(2.442),-6.302),Vector3(half*2+.125,.064,.09),WOOD,4.0)
		for s in [-1.0,1.0]:
			_box(Vector3(x+half*s,_ground_y(1.68),-6.305),Vector3(.058,1.53,.089),WOOD,4.0)
		_box(Vector3(x,_ground_y(.83),-6.219),Vector3(half*2+.13,.034,.21),OCHRE,4.0)
	# End wall gets a flat cabinet face and field: nothing extends into the entry/walk zone.
	_box(Vector3(-4.43,1.65,-.742),Vector3(2.04,1.29,.049),WOOD,4.0)
	_quad(Vector3(-3.45,1.04,-.775),Vector3(-5.41,1.04,-.775),Vector3(-5.41,2.26,-.775),Vector3(-3.45,2.26,-.775),TEAL,2.0)
	# Extra detail is table linen and low ceramic bowls, not the H01 tea-set motif.
	_flat(-4.64,-3.72,-3.701,-3.268,GROUND+.405,LINEN,2.0)
	_vessel(Vector3(-4.04,GROUND+.411,-3.46),.116,.104,TEAL)
	_vessel(Vector3(-3.83,GROUND+.411,-3.53),.071,.138,OCHRE)

func _ground_y(y:float) -> float:
	return GROUND + y

func _stairs() -> void:
	# Thin individual, nonslip textile treads. Deliberately avoid the brass nosings
	# and reserve full depth/width at both landings; collision slab is unchanged.
	var step := 5.79 / 19.0
	for k in 19:
		var z := .38 - step * float(k)
		var h := GROUND+(UPPER-GROUND)*float(k+1)/19.0+.008
		var t := TEAL.lerp(Color("#547469"),.13+float(k%3)*.16)
		_flat(5.37,6.33,z-step+.018,z-.038,h,t,3.0)
	# Landing board edges follow the existing stair gap, never span over it.
	_box(Vector3(4.864,UPPER+.042,-2.36),Vector3(.109,.076,5.43),WOOD,4.0)
	_box(Vector3(4.852,UPPER+.995,-2.36),Vector3(.098,.028,5.40),RAIL,4.0)
	for z in [-4.97,-2.43,.27]:
		_box(Vector3(4.848,UPPER+.973,z),Vector3(.116,.035,.12),OCHRE,4.0)
	# Tall landing at the stair head: a restrained wood surround around existing glazed pane.
	_box(Vector3(5.38,UPPER+2.45,-6.286),Vector3(1.57,.070,.10),WOOD,4.0)
	for x in [4.635,6.125]:
		_box(Vector3(x,UPPER+1.66,-6.283),Vector3(.074,1.56,.107),WOOD,4.0)
	_box(Vector3(5.38,UPPER+.833,-6.252),Vector3(1.63,.037,.17),OCHRE,4.0)
	# Textured, insulated sill and casing on the staircase-side upper window.
	_box(Vector3(6.672,UPPER+2.45,-3.2),Vector3(.101,.069,1.76),WOOD,4.0)
	for z in [-4.04,-2.36]:
		_box(Vector3(6.683,UPPER+1.67,z),Vector3(.092,1.54,.073),WOOD,4.0)
	_box(Vector3(6.649,UPPER+.830,-3.2),Vector3(.145,.036,1.76),OCHRE,4.0)
	# Wall rail profile follows the exact visual rise and stays within existing rail width.
	for strut in [4.99,6.66]:
		beam_rail(Vector3(strut,GROUND+1.045,.381),Vector3(strut,UPPER+1.045,-5.408))
	# Shared upstairs place to pin the two school children's papers. The younger
	# sibling's play room deliberately gets no school items.
	_box(Vector3(4.44,UPPER+1.51,1.153),Vector3(.72,.49,.045),WOOD,4.0)
	_quad(Vector3(4.104,UPPER+1.296,1.125),Vector3(4.776,UPPER+1.296,1.125),Vector3(4.776,UPPER+1.724,1.125),Vector3(4.104,UPPER+1.724,1.125),OCHRE,5.0)
	for x in [4.30,4.55]:
		_box(Vector3(x,UPPER+1.52,1.117),Vector3(.159,.238,.016),LINEN,5.0)
		for y in [1.46,1.50,1.54,1.58]:
			_box(Vector3(x,UPPER+y,1.106),Vector3(.118,.007,.009),TEAL,0.0)

func _pantry() -> void:
	# Preserving and processing (p018_n01): fit a wicker-lined sorting tray to the
	# existing 0.95 x 1.41 m worktop. Never put a prop in its walk aisle.
	_flat(3.65,4.23,-2.853,-2.225,GROUND+.979,OCHRE,2.0)
	for z in [-2.82,-2.25]:
		_box(Vector3(3.94,GROUND+.997,z),Vector3(.57,.028,.055),WOOD,4.0)
	for x in [3.665,4.219]:
		_box(Vector3(x,GROUND+.997,-2.53),Vector3(.041,.028,.55),WOOD,4.0)
	for j in 5:
		var z := -2.78+floorf(float(j)*.5)*.102
		var x := 3.75+float(j%2)*.103
		_vessel(Vector3(x,GROUND+.986,z),.035,.041,Color("#bd884f").lerp(PLUM,float(j)*.11),6)
	for x in [1.65,1.865,2.08,2.295,2.51]:
		# Existing storage vessels stay in place. Keep understated paper labels small.
		_quad(Vector3(x-.037,GROUND+1.052,-6.012),Vector3(x+.037,GROUND+1.052,-6.012),Vector3(x+.037,GROUND+1.098,-6.012),Vector3(x-.037,GROUND+1.098,-6.012),LINEN,5.0)

func beam_rail(a:Vector3,b:Vector3) -> void:
	var along := (b-a).normalized()
	var right := Vector3.RIGHT * .041
	var up := along.cross(Vector3.RIGHT) * .022
	var q := [a-right-up,a+right-up,a+right+up,a-right+up]
	var d := b-a
	for k in 4:
		var j := (k+1)%4
		_quad(q[k],q[j],q[j]+d,q[k]+d,RAIL,4.0)
	_quad(q[3],q[2],q[1],q[0],RAIL,4.0)
	_quad(q[0]+d,q[1]+d,q[2]+d,q[3]+d,RAIL,4.0)

func _cushion(center:Vector3,yaw:float) -> void:
	# Chamfered loom-woven bolster over the original rectangular cushion,
	# retaining its placement. Bevel stays outside the stock surface at each edge.
	var t := Transform3D(Basis(Vector3.UP,yaw),center)
	var x := .332
	var y := .178
	var z := .158
	var bevel := .024
	var rim := [Vector2(-x+bevel,-y),Vector2(x-bevel,-y),Vector2(x,-y+bevel),Vector2(x,y-bevel),
		Vector2(x-bevel,y),Vector2(-x+bevel,y),Vector2(-x,y-bevel),Vector2(-x,-y+bevel)]
	for k in 8:
		var a:Vector2 = rim[k]
		var b:Vector2 = rim[(k+1)%8]
		var front_a := t*Vector3(a.x*.949,a.y*.929,z)
		var front_b := t*Vector3(b.x*.949,b.y*.929,z)
		var edge_a := t*Vector3(a.x,a.y,z-bevel)
		var edge_b := t*Vector3(b.x,b.y,z-bevel)
		_quad(edge_a,edge_b,front_b,front_a,LINEN.darkened(.06),5.0)
		_quad(t*Vector3(a.x,a.y,-z),t*Vector3(b.x,b.y,-z),edge_b,edge_a,LINEN,5.0)
		_tri(t*Vector3(0,0,z),front_a,front_b,LINEN,0.0)
	# Woven inset on the face that points toward the centre of the guest room.
	_quad(t*Vector3(-.267,-.095,z+.001),t*Vector3(.267,-.095,z+.001),
		t*Vector3(.267,.095,z+.001),t*Vector3(-.267,.095,z+.001),OCHRE,2.0)

func _vessel(center:Vector3,r:float,h:float,col:Color,sides:int=10) -> void:
	for s in sides:
		var a := TAU*float(s)/float(sides)
		var b := TAU*float(s+1)/float(sides)
		var v0 := Vector3(cos(a),0,sin(a))
		var v1 := Vector3(cos(b),0,sin(b))
		var rim := Vector3.UP*h
		var foot := Vector3.UP*h*.12
		var dark := col.darkened(.29)
		_quad(center+v1*r*.53,center+v0*r*.53,center+v0*r+rim,center+v1*r+rim,col,0.0)
		_quad(center+v1*r+rim,center+v0*r+rim,center+v0*r*.87+rim,center+v1*r*.87+rim,col.lightened(.12),0.0)
		_quad(center+v0*r*.87+rim,center+v1*r*.87+rim,center+v1*r*.55+foot,center+v0*r*.55+foot,dark,0.0)
		_tri(center+foot,center+v1*r*.55+foot,center+v0*r*.55+foot,dark,0.0)

func _flat(x0:float,x1:float,z0:float,z1:float,y:float,col:Color,kind:float,world_uv:bool=false) -> void:
	var uv := PackedVector2Array([Vector2(x0,z1),Vector2(x1,z1),Vector2(x1,z0),Vector2(x0,z0)]) if world_uv else PackedVector2Array()
	_quad(Vector3(x0,y,z1),Vector3(x1,y,z1),Vector3(x1,y,z0),Vector3(x0,y,z0),col,kind,uv)

func _box(pos:Vector3,dim:Vector3,col:Color,k:float) -> void:
	var a := pos-dim*.5
	var b := pos+dim*.5
	var h := [Vector3(a.x,a.y,a.z),Vector3(b.x,a.y,a.z),Vector3(b.x,b.y,a.z),Vector3(a.x,b.y,a.z),
		Vector3(a.x,a.y,b.z),Vector3(b.x,a.y,b.z),Vector3(b.x,b.y,b.z),Vector3(a.x,b.y,b.z)]
	for f in [[3,2,1,0],[4,5,6,7],[0,4,7,3],[1,2,6,5],[2,3,7,6],[0,1,5,4]]:
		_quad(h[f[0]],h[f[1]],h[f[2]],h[f[3]],col,k)

func _tri(a:Vector3,b:Vector3,d:Vector3,col:Color,k:float) -> void:
	var base := v.size()
	var normal := (b-a).cross(d-a).normalized()
	for pt in [a,b,d]:
		v.append(pt)
		n.append(normal)
		u.append(Vector2.ZERO)
		p.append(Vector2(k,0))
		c.append(col.srgb_to_linear())
	i.append_array([base,base+2,base+1])

func _quad(a:Vector3,b:Vector3,d:Vector3,e:Vector3,col:Color,k:float,uv:PackedVector2Array=PackedVector2Array()) -> void:
	var base := v.size()
	var normal := (b-a).cross(d-a).normalized()
	v.append_array([a,b,d,e])
	if uv.is_empty():
		u.append_array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
	else:
		u.append_array(uv)
	for j in 4:
		n.append(normal)
		c.append(col.srgb_to_linear())
		p.append(Vector2(k,0))
	i.append_array([base,base+2,base+1,base,base+3,base+2])
