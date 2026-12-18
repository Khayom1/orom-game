extends Node3D
## Exterior dressing only. Locations and props are fictional game set dressing,
## not a survey of what is built or who lives on any real property.
const FINISH = preload("exterior.gdshader")
const TILE = preload("surface_relief.png")
const CHUNK := 46.0
const MAX_SITES := 25
const TOWN_SITES := [
	# Existing market loading shoulders and waiting corners, not functional services.
	[Vector2(275.9,1504.7),Vector2(.13,1),1,16],
	[Vector2(284.6,1505.9),Vector2(-.13,1),3,7],
	[Vector2(259.9,1518.4),Vector2(1,.14),0,3],
	[Vector2(300.3,1518.9),Vector2(-1,.14),2,22],
]
const PAINT := [Color("73725e"),Color("626f6b"),Color("77797b"),Color("76624f")]
const CLAY := [Color("937158"),Color("a17152"),Color("9a7c63"),Color("a67e60")]

var placements: Array[Dictionary] = []
var _cells := {}
var _mat := ShaderMaterial.new()
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _f := PackedVector2Array()
var _idx := PackedInt32Array()
var _center := Vector3.ZERO
var _ground: Callable

func _xz(raw) -> Vector2:
	if raw is Vector2: return raw
	if raw is Vector3: return Vector2(raw.x,raw.z)
	return Vector2(raw[0],raw[1])

func _build_polygon(raw: Array, reject: Array) -> void:
	if raw.size()<3:return
	var ring:=PackedVector2Array()
	for p in raw:ring.append(_xz(p))
	var box:=Rect2(ring[0],Vector2.ZERO)
	for p in ring:box=box.expand(p)
	reject.append([box.grow(3.),ring])

func _add_segments(points: Array, offset: float, reject: Array) -> void:
	for i in range(points.size()-1):
		var a:=_xz(points[i]);var b:=_xz(points[i+1])
		reject.append([Rect2(a,Vector2.ZERO).expand(b).grow(5.+offset),a,b,offset])

func _clear(at: Vector2, radius: float, blocked: Array, lanes: Array, trees: Array) -> bool:
	for row in blocked:
		if not row[0].has_point(at): continue
		var ring:PackedVector2Array=row[1]
		if Geometry2D.is_point_in_polygon(at,ring):return false
		for i in ring.size():
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at,ring[i],ring[(i+1)%ring.size()]))<radius:
				return false
	for k in lanes:
		if k[0].has_point(at) and at.distance_to(Geometry2D.get_closest_point_to_segment(at,k[1],k[2]))<radius+float(k[3]):
			return false
	for row in trees:
		var dist:=1.10 if str(row[2])=="hedge" else 1.49
		if absf(at.x-float(row[0]))<radius+dist and at.distance_to(Vector2(row[0],row[1]))<radius+dist:return false
	for placed in placements:
		if at.distance_to(placed.p)<radius+float(placed.r)+2.3:return false
	return true

func _half_radius(kind: int) -> float:
	return [1.24,1.51,1.37,1.63][kind]

func _safe_grade(at:Vector2,r:float) -> bool:
	var y:float=_ground.call(at.x,at.y)
	if not is_finite(y): return false
	for d in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var p:Vector2=at+d*r
		var py:float=_ground.call(p.x,p.y)
		if not is_finite(py) or absf(py-y)>.16*r:return false
	return true

func build_village(data: Dictionary, frontage: Dictionary, lots: Array, trees: Array, terrain_height: Callable) -> Dictionary:
	_reset(terrain_height)
	var blocked:=[];var lanes:=[]
	for row in data.buildings:_build_polygon(row.footprint,blocked)
	for d in lots:
		_build_polygon(d.get("lot_corners",d.get("polygon",[])),blocked)
		if d.has("gate") and d.has("join"):_add_segments([d.gate,d.join],1.14,lanes)
	for row in data.roads:_add_segments(row.points,float(row.width_m)*.5+.77,lanes)
	for row in frontage.borders: _add_segments(row.points,.36,lanes)
	for row in frontage.gate_aprons: _add_segments(row.points,1.02,lanes)
	_add_segments(data.get("north_ditch",[]),1.64,lanes)
	for row in frontage.gate_aprons:
		var a:=_xz(row.points[0]);var b:=_xz(row.points[1])
		var inward:=(b-a).normalized()
		if inward.is_zero_approx(): continue
		var tangent:=Vector2(inward.y,-inward.x)
		var seed:=absi(int(row.seed))
		# Deterministic size/type fit around mapped gate, not a household assignment.
		var type:=posmod(seed>>5,4)
		var radius:=_half_radius(type)
		var side:=1.0 if seed%2==0 else -1.0
		var found:=false
		for advance in [1.10,2.30,3.70]:
			for lateral in [2.52,-2.52,3.78,-3.78]:
				var at:Vector2=b+inward*advance+tangent*lateral*side
				if not _clear(at,radius,blocked,lanes,trees) or not _safe_grade(at,radius):continue
				placements.append({"p":at,"r":radius,"face":inward,"kind":type,"seed":seed})
				found=true
				break
			if found:break
		if placements.size()>=MAX_SITES:break
	return _finish()

func build_panj(legacy_origin: Vector3, roads: Array, walks: Array, listed: Array) -> Dictionary:
	# No unverified town parcels: build only on reviewed settings on the established floor.
	var origin:=_xz(legacy_origin)
	_reset(func(_x: float,_z: float) -> float: return .010)
	var lanes:=[];var blocked:=[]
	for item in roads: _add_segments(item.points,float(item.width)+.84,lanes)
	for item in walks: _add_segments(item,1.14,lanes)
	for d in listed:
		if d.has("footprint"):
			var p:=_xz(d.position);var h:Vector2=d.footprint*.5
			_build_polygon([p-h,p+Vector2(h.x,-h.y),p+h,p+Vector2(-h.x,h.y)],blocked)
		if d.has("position") and d.has("road_link"):
			var foot:=_xz(d.get("approach_turn",d.get("entrance",d.road_link)))
			_add_segments([d.road_link,foot,d.get("entrance",foot)],1.12,lanes)
	# Town authored in legacy court space. Each model keeps its full swept radius
	# outside both roads and marked pedestrian circulation before offsetting.
	for item in TOWN_SITES:
		var kind:int=item[2];var radius:=_half_radius(kind);var p:Vector2=item[0]
		if not _clear(p,radius,blocked,lanes,[]):continue
		placements.append({"p":p,"r":radius,"face":item[1],"kind":kind,"seed":item[3]})
	for site in placements:site.p-=origin
	return _finish()

func _reset(ground: Callable) -> void:
	for mesh in get_children():
		remove_child(mesh)
		mesh.free()
	placements.clear()
	_cells.clear()
	_ground=ground
	_mat.shader=FINISH
	_mat.set_shader_parameter("surface_relief",TILE)

func _begin(center: Vector3) -> void:
	_center=center
	_v.clear();_n.clear();_c.clear();_u.clear();_f.clear();_idx.clear()

func _finish() -> Dictionary:
	for site in placements:
		var k:=Vector2i(floori(site.p.x/CHUNK),floori(site.p.y/CHUNK))
		if not _cells.has(k):_cells[k]=[]
		_cells[k].append(site)
	var triangles:=0;var vertices:=0
	for k in _cells:
		_begin(Vector3(k.x*CHUNK,0,k.y*CHUNK))
		for site in _cells[k]:
			var p:Vector2=site.p
			var y:float=_ground.call(p.x,p.y)
			var facing:Vector2=site.face.normalized()
			var z:=Vector3(facing.x,0.,facing.y)
			var x:=Vector3(z.z,0.,-z.x)
			var t:=Transform3D(Basis(x,Vector3.UP,z),Vector3(p.x,y,p.y))
			_fixture(t,int(site.kind),int(site.seed))
		var m:=ArrayMesh.new()
		var ar:=[];ar.resize(Mesh.ARRAY_MAX)
		ar[Mesh.ARRAY_VERTEX]=_v;ar[Mesh.ARRAY_NORMAL]=_n;ar[Mesh.ARRAY_COLOR]=_c
		ar[Mesh.ARRAY_TEX_UV]=_u;ar[Mesh.ARRAY_TEX_UV2]=_f;ar[Mesh.ARRAY_INDEX]=_idx
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar)
		m.surface_set_material(0,_mat)
		var clip:=MeshInstance3D.new()
		clip.name="Court_%d_%d"%[k.x,k.y]
		clip.mesh=m
		clip.position=_center
		clip.visibility_range_end=105.
		clip.visibility_range_end_margin=10.
		add_child(clip)
		triangles+=_idx.size()/3
		vertices+=_v.size()
	_begin(Vector3.ZERO)
	return {"sites":placements.size(),"batches":_cells.size(),"triangles":triangles,"vertices":vertices,"texture_bytes_added":0,"collision_shapes_added":0}

func _face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,pigment:Color,tag:float) -> void:
	var normal:Vector3=(b-a).cross(c-a).normalized()
	if normal.is_zero_approx():return
	var back:=normal.dot(n)>0
	if not back:normal=-normal
	var first:=_v.size()
	for p in [a,b,c,d]:
		_v.append(p-_center);_n.append(normal);_c.append(pigment);_f.append(Vector2(tag,0.))
	var u:=a.distance_to(b);var v:=a.distance_to(d)
	_u.append_array(PackedVector2Array([Vector2.ZERO,Vector2(u,0),Vector2(u,v),Vector2(0,v)]))
	for i in ([0,2,1,0,3,2] if back else [0,1,2,0,2,3]): _idx.append(first+i)

func _box(t: Transform3D,p:Vector3,s:Vector3,c:Color,tag:=0.) -> void:
	var q:=p-s*.5
	var a:=t*q;var b:=t*(q+Vector3(s.x,0,0));var cc:=t*(q+Vector3(s.x,s.y,0));var d:=t*(q+Vector3(0,s.y,0))
	var amount:=t.basis.z*s.z
	var e:=a+amount;var f:=b+amount;var g:=cc+amount;var h:=d+amount
	_face(a,b,cc,d,-t.basis.z,c,tag);_face(f,e,h,g,t.basis.z,c,tag)
	_face(e,a,d,h,-t.basis.x,c.darkened(.07),tag);_face(b,f,g,cc,t.basis.x,c.darkened(.05),tag)
	_face(d,cc,g,h,Vector3.UP,c.lightened(.07),tag)
	# Bottom face buried in ground or too small to observe is not uploaded.

func _pot(t:Transform3D,p:Vector3,r:float,h:float,col:Color) -> void:
	const LEVELS:=[Vector2(.71,0),Vector2(1,.41),Vector2(.93,.72),Vector2(.76,.89),Vector2(.78,.98),Vector2(.55,.98),Vector2(.50,.79)]
	const SIDES:=9
	for j in range(LEVELS.size()-1):
		for i in SIDES:
			var u:=Vector3(cos(TAU*i/SIDES),0,sin(TAU*i/SIDES))
			var v:=Vector3(cos(TAU*(i+1)/SIDES),0,sin(TAU*(i+1)/SIDES))
			var one:Vector2=LEVELS[j];var two:Vector2=LEVELS[j+1]
			var a:=t*(p+u*(one.x*r)+Vector3.UP*(one.y*h));var b:=t*(p+v*(one.x*r)+Vector3.UP*(one.y*h))
			var cc:=t*(p+v*(two.x*r)+Vector3.UP*(two.y*h));var d:=t*(p+u*(two.x*r)+Vector3.UP*(two.y*h))
			var hint:Vector3=t.basis*(u+v) if j<4 else (Vector3.UP if j==4 else -(t.basis*(u+v)))
			_face(a,b,cc,d,hint,col.darkened(.10 if j==5 else float(i%3)*.015),2.1)
	var mouth:=Vector3(r*.65,.017,r*.65)
	_box(t,p+Vector3.UP*h*.782,mouth,col.darkened(.48))

func _ground_patch(t:Transform3D,w:float,l:float,c:Color) -> void:
	var grid:=[]
	for p in [Vector3(-w*.5,0,-l*.5),Vector3(w*.43,0,-l*.525),Vector3(w*.50,0,l*.41),Vector3(-w*.46,0,l*.49)]:
		var q:Vector3=t*p
		q.y=float(_ground.call(q.x,q.z))+.012
		grid.append(q)
	_face(grid[0],grid[1],grid[2],grid[3],Vector3.UP,c,8.)

func _fixture(t:Transform3D,kind:int,seed:int) -> void:
	var timber:Color=PAINT[seed%PAINT.size()]
	var fired:Color=CLAY[(seed>>2)%CLAY.size()]
	var chalk:=Color("bcaf90").darkened((seed%4)*.031)
	var dark:=Color("54534a")
	if kind==0:
		# Exterior wash ledge and closed utility jar (no new water source).
		_ground_patch(t,2.15,1.16,Color("9f957e"))
		_box(t,Vector3(-.28,.22,.13),Vector3(1.35,.58,.63),chalk,2.)
		_box(t,Vector3(-.28,.52,.11),Vector3(1.47,.071,.74),Color("a29c8d"),3.)
		_box(t,Vector3(-.28,.557,.134),Vector3(1.25,.024,.536),Color("777768"))
		for x in [-.96,.42]:_box(t,Vector3(x,.59,.13),Vector3(.12,.063,.71),chalk)
		_pot(t,Vector3(.68,.01,-.21),.285,.56,fired)
		_pot(t,Vector3(-.48,.58,.14),.114,.16,fired.lightened(.09))
		_box(t,Vector3(-.82,.11,-.29),Vector3(.18,.21,.25),chalk.darkened(.16),3.)
	elif kind==1:
		# Storage rack with spare, mismatched fruit crates; no inventory or occupancy claims.
		_ground_patch(t,2.6,1.48,Color("a39b81"))
		for x in [-1.02,1.02]:
			_box(t,Vector3(x,.18,.04),Vector3(.37,.48,.91),chalk,3.)
			_box(t,Vector3(x,.43,.04),Vector3(.43,.083,1.02),chalk.lightened(.06))
			_box(t,Vector3(x,.72,.34),Vector3(.105,.64,.106),timber,4.)
		for shelf in [.49,.88]:
			for z in [-.30,-.08,.14,.36]:
				_box(t,Vector3(0,shelf,z),Vector3(2.22,.054,.19),timber,4.)
		for i in 3:
			var x:float=(i-1)*.65
			var y:=.55 if i==1 else .93
			_box(t,Vector3(x,y+.04,.03),Vector3(.50,.07,.425),dark,4.)
			for z in [-.212,.23]:
				for h in [.094,.170,.234]:
					_box(t,Vector3(x,y+h,z),Vector3(.535,.050,.047),fired,4.)
			for x1 in [-.25,.25]:
				_box(t,Vector3(x+x1,y+.168,.009),Vector3(.05,.181,.468),timber,4.)
	elif kind==2:
		# Raised herb beds and a low masonry resting ledge.
		_ground_patch(t,2.42,1.22,Color("a79b80"))
		_box(t,Vector3(-.32,.20,.12),Vector3(1.60,.48,.58),chalk,2.)
		_box(t,Vector3(-.32,.46,.12),Vector3(1.68,.070,.70),chalk.lightened(.06),3.)
		_box(t,Vector3(-.32,.51,.12),Vector3(1.40,.054,.43),Color("66523a"))
		_pot(t,Vector3(.76,.01,-.31),.28,.42,fired)
		_leaves(t,Vector3(.76,.40,-.31),seed,5,.32)
		for i in 6:
			_leaves(t,Vector3(-.95+i*.24,.54,.12),seed+i,4,.19)
	else:
		# Modest covered market waiting / household work bench: low fabric and inset stiffeners.
		_ground_patch(t,2.6,1.96,Color("959077"))
		for x in [-1.06,1.06]:
			for z in [-.56,.55]:
				_box(t,Vector3(x,.08,z),Vector3(.23,.25,.24),chalk,3.)
				_box(t,Vector3(x,1.07,z),Vector3(.104,2.08,.108),timber,4.)
				_box(t,Vector3(x,1.69,z),Vector3(.155,.087,.161),timber.darkened(.14))
		for z in [-.64,.64]:
			_box(t,Vector3(0,2.03,z),Vector3(2.58,.124,.12),timber,4.)
		for x in [-1.02,-.65,-.25,.17,.54,1.01]:
			_box(t,Vector3(x,2.115,.0),Vector3(.071,.08,1.54),timber,4.)
		for i in 5:
			var x:=float(i-2)*.456
			var a:=t*Vector3(x-.227,2.17,-.72);var b:=t*Vector3(x+.23,2.17,-.72)
			var c:=t*Vector3(x+.23,2.126,.63);var d:=t*Vector3(x-.227,2.126,.63)
			var cloth:=Color("a5926d") if i%2==0 else Color("8d9a81")
			_face(a,b,c,d,Vector3.UP,cloth,2.)
			_face(d,c,b,a,Vector3.DOWN,cloth.darkened(.15),2.)
		for x in [-.67,.67]:
			_box(t,Vector3(x,.195,.38),Vector3(.28,.46,.44),chalk,3.)
		_box(t,Vector3(0,.446,.375),Vector3(1.74,.075,.48),timber.lightened(.10),4.)
		_pot(t,Vector3(.65,.01,-.45),.21,.34,fired)

func _leaves(t:Transform3D,p:Vector3,seed:int,count:int,h:float) -> void:
	for k in count:
		var angle:=float(k)*1.37+float(seed%13)*.49
		var a:=Vector3(cos(angle),0.,sin(angle))
		var mid:=p+a*h*.52+Vector3.UP*h*.47
		var b:=Vector3(-a.z,0.,a.x)*h*.19
		var tip:=p+a*h*.92+Vector3.UP*h*(.25+float(k%3)*.21)
		var col:=Color("6c7947") if k%2==0 else Color("485b35")
		_face(t*p,t*(mid+b),t*tip,t*(mid-b),Vector3.UP,col,0.)
		_face(t*p,t*(mid-b),t*tip,t*(mid+b),Vector3.DOWN,col.darkened(.09),0.)
