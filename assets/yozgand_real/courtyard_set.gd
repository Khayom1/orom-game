extends Node3D
## Exterior dressing only. Locations and props are fictional game set dressing,
## not a survey of what is built or who lives on any real property.
const FINISH = preload("exterior.gdshader")
const TILE = preload("surface_relief.png")
const CHUNK := 46.0
const MAX_SITES := 25
# Finish IDs are confined to this authored decorative kit. The existing UV2
# channel carries metadata: no new mesh surface, vertex, draw or texture.
const FIRED_CLAY := 6.02
const AWNING_FACE := 6.12
const AWNING_LINING := 6.14
const TIMBER_LONG := 6.22
const TIMBER_END := 6.27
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
var _arrival_edges := {}
var ultra_verge_roots := PackedVector2Array()
var ultra_verge_triangles := 0
var _yard_gardens := {}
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
	# Two stock, fixed boundary runs on the western approach. Retain the
	# gate break: this is a garden behind the wall, never across an entrance.
	for row in frontage.borders:
		var seed:=int(row.seed)
		if seed!=106709684 and seed!=195835003:continue
		var a:=_xz(row.points[0]);var b:=_xz(row.points[1])
		# Reject a relocated/reversed border instead of guessing its parcel side.
		var anchor:=Vector2(-140.64,-13.49) if seed==106709684 else Vector2(-150.83,-12.76)
		if a.distance_to(anchor)>.04 or (b-a).normalized().dot(Vector2.RIGHT)<.99:continue
		var midpoint:=(a+b)*.5
		var k:=Vector2i(floori(midpoint.x/CHUNK),floori(midpoint.y/CHUNK))
		if not _arrival_edges.has(k):_arrival_edges[k]=[]
		_arrival_edges[k].append([a,b,seed==106709684])
	# Original landscaped patches in the open eastern neighborhood. Deliberate
	# foreground/midground cadence; every patch must still pass live site and
	# approach clearance. These are plant beds, not new sites or household uses.
	var pockets:=[Vector2(38.,28.),Vector2(33.,24.),Vector2(31.,16.),Vector2(26.,19.),
		Vector2(22.,13.),Vector2(19.,20.),Vector2(36.,11.),Vector2(15.,12.)]
	for i in pockets.size():
		var p:Vector2=pockets[i]
		var radius:=1.96 if i%2==0 else 1.56
		if not _clear(p,radius,blocked,lanes,trees) or not _safe_grade(p,radius):continue
		var cell:=Vector2i(floori(p.x/CHUNK),floori(p.y/CHUNK))
		if not _yard_gardens.has(cell):_yard_gardens[cell]=[]
		_yard_gardens[cell].append([p,radius,12631+i*113])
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
	_arrival_edges.clear()
	ultra_verge_roots.clear()
	ultra_verge_triangles = 0
	_yard_gardens.clear()
	_ground=ground
	_mat.shader=FINISH
	_mat.set_shader_parameter("surface_relief",TILE)
	_mat.set_shader_parameter("plaster_study",preload("res://assets/yozgand_real/materials/lime_plaster.webp"))

func _begin(center: Vector3) -> void:
	_center=center
	_v.clear();_n.clear();_c.clear();_u.clear();_f.clear();_idx.clear()

func _finish() -> Dictionary:
	for site in placements:
		var k:=Vector2i(floori(site.p.x/CHUNK),floori(site.p.y/CHUNK))
		if not _cells.has(k):_cells[k]=[]
		_cells[k].append(site)
	for k in _arrival_edges:
		if not _cells.has(k):_cells[k]=[]
	for k in _yard_gardens:
		if not _cells.has(k):_cells[k]=[]
	var triangles:=0;var vertices:=0;var garden_count:=0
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
		for edge in _arrival_edges.get(k,[]):
			_arrival_garden_edge(edge[0],edge[1],edge[2])
		for garden in _yard_gardens.get(k,[]):
			_eastern_garden(garden[0],garden[1],garden[2])
			garden_count+=1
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
	return {"sites":placements.size(),"garden_pockets":garden_count,"batches":_cells.size(),"triangles":triangles,"vertices":vertices,"texture_bytes_added":0,"collision_shapes_added":0}

func _face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,pigment:Color,tag:float,uv := PackedVector2Array(),extra := 0.) -> void:
	var normal:Vector3=(b-a).cross(c-a).normalized()
	if normal.is_zero_approx():return
	var back:=normal.dot(n)>0
	if not back:normal=-normal
	var first:=_v.size()
	for p in [a,b,c,d]:
		_v.append(p-_center);_n.append(normal);_c.append(pigment);_f.append(Vector2(tag,extra))
	if uv.size()==4:
		_u.append_array(uv)
	else:
		var u:=a.distance_to(b);var v:=a.distance_to(d)
		_u.append_array(PackedVector2Array([Vector2.ZERO,Vector2(u,0),Vector2(u,v),Vector2(0,v)]))
	for i in ([0,2,1,0,3,2] if back else [0,1,2,0,2,3]): _idx.append(first+i)

func _box(t: Transform3D,p:Vector3,s:Vector3,c:Color,tag:=0.) -> void:
	var q:=p-s*.5
	var a:=t*q;var b:=t*(q+Vector3(s.x,0,0));var cc:=t*(q+Vector3(s.x,s.y,0));var d:=t*(q+Vector3(0,s.y,0))
	var amount:=t.basis.z*s.z
	var e:=a+amount;var f:=b+amount;var g:=cc+amount;var h:=d+amount
	if tag!=4.:
		_face(a,b,cc,d,-t.basis.z,c,tag);_face(f,e,h,g,t.basis.z,c,tag)
		_face(e,a,d,h,-t.basis.x,c.darkened(.07),tag);_face(b,f,g,cc,t.basis.x,c.darkened(.05),tag)
		_face(d,cc,g,h,Vector3.UP,c.lightened(.07),tag)
		# Bottom face buried in ground or too small to observe is not uploaded.
		return
	# Orient each stock face along the real longest dimension of that piece.
	# The end faces keep transverse grain, instead of a stretched stripe.
	var axis := t.basis.x if s.x>=s.y and s.x>=s.z else t.basis.y if s.y>=s.z else t.basis.z
	_wood_face(a,b,cc,d,-t.basis.z,c,axis)
	_wood_face(f,e,h,g,t.basis.z,c,axis)
	_wood_face(e,a,d,h,-t.basis.x,c.darkened(.07),axis)
	_wood_face(b,f,g,cc,t.basis.x,c.darkened(.05),axis)
	_wood_face(d,cc,g,h,Vector3.UP,c.lightened(.07),axis)

func _wood_face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,normal:Vector3,pigment:Color,along:Vector3) -> void:
	var edge_u:=b-a
	var edge_v:=d-a
	var u:=edge_u.length()
	var v:=edge_v.length()
	if absf(along.dot(normal))>.95:
		_face(a,b,c,d,normal,pigment,TIMBER_END)
	elif absf(edge_u.dot(along))/maxf(u,.00001)>=absf(edge_v.dot(along))/maxf(v,.00001):
		_face(a,b,c,d,normal,pigment,TIMBER_LONG,PackedVector2Array([Vector2.ZERO,Vector2(u,0.),Vector2(u,v),Vector2(0.,v)]),v)
	else:
		_face(a,b,c,d,normal,pigment,TIMBER_LONG,PackedVector2Array([Vector2.ZERO,Vector2(0.,u),Vector2(v,u),Vector2(v,0.)]),u)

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
			var u0 := TAU*r*float(i)/float(SIDES)
			var u1 := TAU*r*float(i+1)/float(SIDES)
			var uv:=PackedVector2Array([Vector2(u0,one.y),Vector2(u1,one.y),Vector2(u1,two.y),Vector2(u0,two.y)])
			_face(a,b,cc,d,hint,col.darkened(.10 if j==5 else float(i%3)*.015),FIRED_CLAY,uv)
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
			_face(a,b,c,d,Vector3.UP,cloth,AWNING_FACE)
			_face(d,c,b,a,Vector3.DOWN,cloth.darkened(.15),AWNING_LINING)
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

# Landscape dressing, not a new walkable wall, food source, or irrigation sim.
# x follows the surveyed game border, +z faces inside its existing parcel.
func _arrival_garden_edge(a:Vector2,b:Vector2,arbor:bool)->void:
	var mid:=(a+b)*.5
	var line:=(b-a).normalized()
	var along:=Vector3(line.x,0,line.y)
	var inside:=Vector3(-line.y,0,line.x)
	var t:=Transform3D(Basis(along,Vector3.UP,inside),Vector3(mid.x,0,mid.y))
	var span:=a.distance_to(b)-(.69 if arbor else 1.55)
	# Individual partly buried fieldstones, rather than tile-shaped bricks.
	# Top follows the actual local terrain; outer toe projects <.37 m.
	var count:=ceili(span/.67)
	for i in count:
		var l:=-span*.5+span*i/count+.014
		var r:=-span*.5+span*(i+1)/count-.015
		var tone:=Color("817764").lerp(Color("9c9179"),float((i*13+1)%7)/7.)
		var z0:=-.30-.012*((3*i)%5)
		var q0:=_soil_point(t,l+.043,z0+.027,.009)
		var q1:=_soil_point(t,r-.064,z0,.012)
		var q2:=_soil_point(t,r-.102,z0+.042,.126+float(i%3)*.014)
		var q3:=_soil_point(t,l+.077,z0+.068,.105+float((i+1)%4)*.014)
		var q4:=_soil_point(t,l,-.115,.142)
		var q5:=_soil_point(t,r,-.115,.151)
		_face(q0,q1,q2,q3,-inside,tone.darkened(.12),0.)
		_face(q3,q2,q5,q4,Vector3.UP,tone,0.)
		_face(q0,q3,q4,_soil_point(t,l,-.115,.009),-along,tone.darkened(.14),0.)
	if is_inside_tree() and bool(get_viewport().get_meta(&"orom_ultra",false)):
		_dry_toe(t, span, arbor)
	if not arbor:return
	# A shallow irregular strip of turned earth below the established vines.
	# Fade from brown earth at the stems to the existing sand at its edges.
	for j in 4:
		var x0:=-1.73+float(j)*.86
		var x1:=x0+.86
		var rim0:=1.81+.14*sin(float(j)*1.91)
		var rim1:=1.81+.14*sin(float(j+1)*1.91)
		var lo:=_soil_point(t,x0,.23,.016);var hi:=_soil_point(t,x1,.23,.016)
		var u:=_soil_point(t,x0,rim0,.023);var v:=_soil_point(t,x1,rim1,.023)
		_face(lo,hi,v,u,Vector3.UP,Color("73684e"),8.)
		_face(u,v,_soil_point(t,x1,rim1+.15,.014),_soil_point(t,x0,rim0+.15,.014),Vector3.UP,Color("928168"),8.)
	# A small timber-and-vine tok (grape bower). Posts, overhang, and
	# canopy remain behind this *solid* wall, shy of either end post.
	var base:=_soil_point(t,0.,1.02,0.)
	t.origin.y=base.y
	var dark:=Color("5a4835");var sapwood:=Color("807055")
	for x in [-1.48,1.47]:
		for z in [.43,1.98]:
			var at:=t*Vector3(x,0,z)
			var y:=float(_ground.call(at.x,at.z))-base.y
			_box(t,Vector3(x,(2.24+y)*.5,z),Vector3(.122,2.24-y,.122),dark,4.)
		_garden_limb(t,Vector3(x,1.74,.43),Vector3(x,2.17,.88),.043,sapwood)
	for z in [.43,1.98]:
		_box(t,Vector3(0,2.23,z),Vector3(3.42,.14,.133),dark,4.)
	for j in 7:
		var x:=-1.62+j*.54
		_box(t,Vector3(x,2.345,1.22),Vector3(.078,.081,1.93-.04*(j%3)),sapwood,4.)
	# Branches rise out of different corners and fork onto open laths.
	for j in 2:
		var x:=-1.42 if j==0 else 1.43
		var z:=.50 if j==0 else 1.85
		var sign_x:=1. if j==0 else -1.
		var start:=Vector3(x-.09,.08,z+.12)
		var knot:=Vector3(x+.13,1.08,z)
		var elbow:=Vector3(x,1.72,z+.19)
		var head:=Vector3(x+sign_x*.26,2.36,z+.04)
		_garden_limb(t,start,knot,.069,dark)
		_garden_limb(t,knot,elbow,.055,dark)
		_garden_limb(t,elbow,head,.045,dark)
		_garden_limb(t,head,Vector3(x+sign_x*1.64,2.40,z+.21),.031,sapwood)
	# Canes drape over the street-side lintel. These leaves have a folded
	# plane, not a crossed billboard; the wider clumps break the roof line.
	for j in 4:
		var x0:=-1.27+j*.79
		var x1:=x0+.13*sin(float(j)*1.91)
		var h:=1.58+.13*((j+1)%3)
		var head:=Vector3(x0,2.40,.40)
		var foot:=Vector3(x1,h,.34)
		_garden_limb(t,head,foot,.015,dark)
		for step in 4:
			var pt:=head.lerp(foot,.16+step*.22)
			var sign_x:=1. if (step+j)%2==0 else -1.
			var ridge:=pt+Vector3(sign_x*.11,-.094,-.044)
			var shoulder:=pt+Vector3(sign_x*.007,-.125,-.011)
			var tip:=pt+Vector3(sign_x*.19,-.19,-.034)
			var lip:=pt+Vector3(sign_x*.19,-.015,-.017)
			var leaf:=Color("576b3c").lerp(Color("777d45"),float((step+2*j)%4)*.19)
			_face(t*pt,t*shoulder,t*tip,t*ridge,-t.basis.z,leaf,0.)
			_face(t*ridge,t*tip,t*lip,t*pt,-t.basis.z,leaf.lightened(.07),0.)
	# Broken, porous silhouette with visible slots between leaf trains. Each
	# drooping leaf has two folded facets and muted daylight-only pigment.
	var tones:=[Color("45553a"),Color("50633c"),Color("647344"),Color("78804c"),Color("52683f")]
	for j in 6:
		for i in 7:
			if (i+3*j)%8==0:continue
			var key:=i*17+j*29
			var x:=-1.46+i*.48+.087*sin(float(key))
			var z:=.48+j*.283+.043*cos(float(key))
			var fall:=.16+float((key>>1)%5)*.032
			var y:=2.50+.065*sin(float(key)*1.21)-(.09 if j==0 else 0.)
			var stem:=Vector3(x,y,z)
			var angle:=float(key)*1.72+.38
			var dir:=Vector3(cos(angle),0,sin(angle))
			var side:=Vector3(-dir.z,0,dir.x)
			var reach:=.25+float(key%4)*.036
			var spine:=stem+dir*.13+Vector3.UP*.032
			var tip:=stem+dir*reach-Vector3.UP*fall
			var l:=stem+dir*.055+side*.205-Vector3.UP*.042
			var r:=stem+dir*.083-side*.204-Vector3.UP*.059
			var col:Color=tones[key%5]
			_face(t*stem,t*l,t*tip,t*spine,Vector3.UP,col,0.)
			_face(t*spine,t*tip,t*r,t*stem,Vector3.UP,col.darkened(.065),0.)
			# At grazing eye angles the nearer hanging edge exposes the undersides.
			if j==0 or j==5 or i==0:
				_face(t*spine,t*tip,t*l,t*stem,Vector3.DOWN,col.darkened(.15),0.)
				_face(t*stem,t*r,t*tip,t*spine,Vector3.DOWN,col.darkened(.19),0.)


## Optional dry herb pockets on the two existing checked western masonry toes.
## Width is below 0.88 m from the wall. No scatter on the roadway, gate or rill.
## Opaque, two-sided folded geometry shares the existing cell/material/shadow.
func _dry_toe(t:Transform3D,span:float,arbor:bool)->void:
	var before:=_idx.size()
	var rng:=RandomNumberGenerator.new();rng.seed=88319 if arbor else 28105
	# Leave interruptions between colonies and at both ends for the entrances.
	var pockets:=[-.27,-.06,.24] if arbor else [-.34,-.17,.08,.32]
	for j in pockets.size():
		var off:float=pockets[j]*span
		for i in (4 if j%2==0 else 3):
			var x:=off+rng.randf_range(-.23,.23)
			var z:=rng.randf_range(-.57,-.37)
			var base:=_soil_point(t,x,z,-.012)
			ultra_verge_roots.append(Vector2(base.x,base.z))
			# Muted basal growth with a few straw-coloured seed stems, not an irrigated lawn.
			var scale:=rng.randf_range(.69,1.06)*(1.18 if i==0 else 1.)
			for n in 9:
				var angle:=TAU*n/9.+rng.randf_range(-.42,.42)
				var dir:=Vector3(cos(angle),0.,sin(angle))
				var side:=Vector3(-dir.z,0.,dir.x)
				var foot:=base+dir*rng.randf_range(.016,.06)
				var reach:=rng.randf_range(.10,.25)*scale
				var h:=rng.randf_range(.19,.46)*scale
				var mid:=foot+dir*.42*reach+Vector3.UP*h*.63
				var tip:=foot+dir*reach+Vector3.UP*h*(.73 if n%3==0 else 1.)
				var wid:=rng.randf_range(.013,.026)*scale
				var col:=Color("6b7044").lerp(Color("a49963"),rng.randf_range(.03,.76))
				var nrm:=(Vector3.UP*.45-dir*.82).normalized()
				_face(foot-side*wid*.4,foot+side*wid*.4,mid+side*wid,mid-side*wid,nrm,col.darkened(.13),0.)
				_face(mid-side*wid,mid+side*wid,tip+side*.002,tip-side*.002,nrm,col,0.)
				# Flipped side, only on three outward blades per clump.
				if n%3==0:
					_face(tip-side*.002,tip+side*.002,mid+side*wid,mid-side*wid,-nrm,col.darkened(.08),0.)
			if i==0 or i==2:
				# A branching dry seed stalk: two crossed oat-like heads occupy only a few pixels.
				var tilt:=Vector3(rng.randf_range(-.05,.05),0.,rng.randf_range(-.045,.045))
				var tip:=base+tilt+Vector3.UP*.52*scale
				var s:=t.basis.x*.008
				_face(base-s,base+s,tip+s*.35,tip-s*.35,-t.basis.z,Color("9c8959"),0.)
				for m in 4:
					var axis:=t.basis.x*(1. if m%2 else -1.)
					var q:=tip-Vector3.UP*(.028+m*.036)*scale
					var end:=q+axis*.067*scale+Vector3.UP*.047*scale
					var bend:=q.lerp(end,.55)
					_face(q,bend-Vector3.UP*.010,end,bend+Vector3.UP*.012,-t.basis.z,Color("b3a274"),0.)
	ultra_verge_triangles+=int((_idx.size()-before)/3)

func _live_ground(q:Vector2,lift:float)->Vector3:
	return Vector3(q.x,float(_ground.call(q.x,q.y))+lift,q.y)

func _eastern_garden(center:Vector2,r:float,seed:int)->void:
	var rr:=RandomNumberGenerator.new();rr.seed=seed
	var origin:=_live_ground(center,.01)
	var soil:=Color(.51,.45,.35)
	var outline:=PackedVector3Array()
	for i in 13:
		var ang:=TAU*float(i)/13.
		var rad:=r*rr.randf_range(.69,.91)
		var q:=center+Vector2(cos(ang),sin(ang))*rad
		outline.append(_live_ground(q,.016))
	for i in outline.size():
		var a:=outline[i];var b:=outline[(i+1)%outline.size()]
		var ab:=origin.lerp(a,.56);var bb:=origin.lerp(b,.56)
		_face(origin,ab,bb,origin,Vector3.UP,soil.darkened(rr.randf_range(.08,.18)),8.13)
		_face(ab,a,b,bb,Vector3.UP,soil.lightened(rr.randf_range(.0,.10)),8.09)
	# Mixed drought-tolerant leaf silhouettes and stone cover. Nothing here is
	# taller than existing grass/low border dressing or acts as an obstruction.
	for j in 17:
		var a:=rr.randf()*TAU
		var q:=center+Vector2(cos(a),sin(a))*sqrt(rr.randf())*r*.66
		var origin_grass:=_live_ground(q,.018)
		var t:=Transform3D(Basis(Vector3.UP,a),origin_grass)
		var h:=rr.randf_range(.14,.58)*(1.0 if j%4!=0 else 1.27)
		_leaves(t,Vector3.ZERO,seed+j*71,rr.randi_range(5,10),h)
		if j%3==0:
			var wid:=rr.randf_range(.14,.28)
			var sc:=Color(.57,.53,.44).lerp(Color(.68,.64,.51),rr.randf())
			_box(t,Vector3(wid*.18,.035,.17),Vector3(wid,.09,wid*.71),sc,0.0)

func _soil_point(t:Transform3D,x:float,z:float,lift:float)->Vector3:
	var at:=t*Vector3(x,0,z)
	at.y=float(_ground.call(at.x,at.z))+lift
	return at

func _garden_limb(t:Transform3D,a:Vector3,b:Vector3,r:float,col:Color)->void:
	var axis:=(b-a).normalized()
	var side:=axis.cross(Vector3.FORWARD).normalized()
	var across:=axis.cross(side)
	var basis:=Basis(side,across,axis)
	var frame:=t*Transform3D(basis,(a+b)*.5)
	_box(frame,Vector3.ZERO,Vector3(r*2,r*1.55,a.distance_to(b)),col,4.)
