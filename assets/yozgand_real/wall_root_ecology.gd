extends Node3D
## Illustration, not a species census. Bitten-back herbs colonise the protected
## edge of broken soil along courtyard walls, not the road, gate or drain.
const FRONT: JSON = preload("res://game/yozgand/frontages.json")
const MAP: JSON = preload("res://game/yozgand/yozgand.json")
const CELL := 28.0
const LIMIT := 240
const KINDS := ["folded_rosette","branched_mugwort","dry_panicle"]
var roots: Array = []
var triangles := 0
var _mat := StandardMaterial3D.new()
var _sink := SurfaceTool.new()
var _frame := Transform3D.IDENTITY
var _tone := 1.0

static func _xz(v:Variant) -> Vector2:
	return v if v is Vector2 else Vector2(v[0],v[1])

static func _dist(p:Vector2,a:Vector2,b:Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)) if a!=b else p.distance_to(a)

static func _safe(p:Vector2, gates:Array, ditch:Array, safe_plant:Callable) -> bool:
	# This established index protects road edges by 1.65 m, building/lot
	# polygons by 1.3 m, plus the registered main family/civic gate joins.
	if not bool(safe_plant.call(p,3)):return false
	for row:Dictionary in gates:
		var a:=_xz(row.points[0]);var b:=_xz(row.points[1])
		if _dist(p,a,b)<2.1:return false
	for i in range(1,ditch.size()):
		if _dist(p,_xz(ditch[i-1]),_xz(ditch[i]))<2.0:return false
	return true

# Use the actual public-road side, never guess the handedness of a mapped wall.
static func _road_side(mid:Vector2,tangent:Vector2,roads:Array) -> Vector2:
	var best:=INF;var near:=Vector2.ZERO
	for road:Dictionary in roads:
		if road.get("kind","") in ["footway","pedestrian","path"]:continue
		var ps:Variant=road.get("points",[])
		for i in range(1,ps.size()):
			var a:=_xz(ps[i-1]);var b:=_xz(ps[i])
			if a==b:continue
			var proj:=Geometry2D.get_closest_point_to_segment(mid,a,b)
			var clearance:=mid.distance_to(proj)-float(road.get("width_m",3.0))*.5
			if clearance<best:best=clearance;near=proj-mid
	if best<1.65 or best>5.8 or near.length_squared()<.1:return Vector2.ZERO
	var norm:=Vector2(-tangent.y,tangent.x)
	return norm if norm.dot(near)>0. else -norm

func _face(a:Vector3,b:Vector3,c:Vector3,col:Color,n:Vector3)->void:
	var normal:=(_frame.basis*n).normalized()
	_sink.set_normal(normal);_sink.set_color(Color(col.r*_tone,col.g*_tone,col.b*_tone))
	for p:Vector3 in [a,b,c]:_sink.add_vertex(_frame*p)
	triangles+=1

# A fleshy folded leaf: a shaded longitudinal midrib and a lifted, asymmetric tip.
func _leaf(p:Vector3,d:Vector3,reach:float,half:float,rise:float,col:Color,tip_drop:float) -> void:
	var crossdir:=Vector3(-d.z,0,d.x)
	var mid:=p+d*reach*.52+Vector3.UP*rise*.77
	var end:=p+d*reach+Vector3.UP*(rise-tip_drop)
	var left:=mid+crossdir*half
	var right:=mid-crossdir*half*.81
	mid+=Vector3.UP*half*.38
	_face(p,left,mid,col.darkened(.10),Vector3.UP+crossdir*.30)
	_face(mid,left,end,col.lightened(.09),Vector3.UP+crossdir*.30)
	_face(p,mid,right,col.darkened(.18),Vector3.UP-crossdir*.40)
	_face(right,mid,end,col,Vector3.UP-crossdir*.40)

# Triangular stem/rachis with a slender side and a common upward-tilted normal.
func _twig(a:Vector3,b:Vector3,w:float,col:Color)->void:
	var n:=(b-a).normalized();var x:=n.cross(Vector3(.78,.0,.62)).normalized()
	var z:=n.cross(x).normalized()
	_face(a+x*w,a-x*w*.5+z*w*.7,b,col,Vector3.UP+x*.44)
	_face(a-x*w*.5+z*w*.7,a-x*w*.5-z*w*.7,b,col.darkened(.12),Vector3.UP+z*.43)
	_face(a-x*w*.5-z*w*.7,a+x*w,b,col.darkened(.04),Vector3.UP-z*.43)

func _herb(kind:int,r:RandomNumberGenerator)->void:
	var root:=Vector3(0,-.008,0)
	var golden:=2.39996;var rho:=r.randf()*TAU
	# A little dead organic litter, not uniform soil disks painted atop the terrain.
	for j in 3:
		var a:=rho+golden*j+.15;var d:=Vector3(cos(a),0,sin(a))
		_leaf(root+Vector3.UP*.015,d,r.randf_range(.13,.24),.018,.023,Color("a89868"),.008)
	if kind==0:
		var greens:=[Color("667440"),Color("758447"),Color("596b3c"),Color("827c49")]
		for j in 9:
			var a:=rho+golden*j+r.randf_range(-.28,.28);var d:=Vector3(cos(a),0,sin(a))
			_leaf(root,d,r.randf_range(.17,.405),r.randf_range(.027,.059),
					r.randf_range(.10,.235),greens[j%4],r.randf_range(.01,.068))
		for k in 2:
			var tip:=Vector3(r.randf_range(-.07,.07),r.randf_range(.29,.44),r.randf_range(-.07,.07))
			_twig(root,tip,.012,Color("81905b"))
			for j in 3:
				var a:=rho+golden*j;var d:=Vector3(cos(a),0,sin(a));var at:=tip*(.70+.085*j)
				_leaf(at,d,.027,.012,.041,Color("928256"),.002)
	elif kind==1:
		# Grey-green, arched stems branch out at uneven heights; opposite pinnae.
		for i in 4:
			var q:=rho+golden*i;var d:=Vector3(cos(q),0,sin(q));var side:=Vector3(-d.z,0,d.x)
			var h:=r.randf_range(.27,.46);var reach:=r.randf_range(.10,.19)
			var elbow:=root+Vector3.UP*h*.54+d*reach*.27;var tip:=root+Vector3.UP*h+d*reach
			_twig(root,elbow,.011,Color("8b8965"));_twig(elbow,tip,.008,Color("a29b75"))
			for j in 3:
				var at:=elbow.lerp(tip,.13+.30*j)
				for signf:float in [-1.,1.]:
					var f:=(d*.49+side*signf).normalized()
					_leaf(at,f,r.randf_range(.067,.13),.019,r.randf_range(.025,.060),Color("83916d"),.014)
	else:
		# Airy branching seedheads rather than a repeating ring of grass spikes.
		for i in 6:
			var q:=rho+golden*i;var d:=Vector3(cos(q),0,sin(q))
			_leaf(root,d,r.randf_range(.12,.27),.013,r.randf_range(.11,.23),Color("a69c61"),.044)
		for i in 4:
			var q:=rho+golden*i;var d:=Vector3(cos(q),0,sin(q));var side:=Vector3(-d.z,0,d.x)
			var top:=root+d*r.randf_range(.05,.16)+Vector3.UP*r.randf_range(.30,.52)
			_twig(root,top,.009,Color("ad985c"))
			for j in 3:
				var base:=top*(.65+j*.10)
				var to:=(d*.4+side*(-1. if j%2 else 1.)).normalized()
				_leaf(base,to,.052-.008*j,.008,.049,Color("b49864"),.001)

func build(roads:Array,elevation:Callable,safe_plant:Callable)->void:
	if not elevation.is_valid() or not safe_plant.is_valid():return
	var chunks:Dictionary={};var gate_rows:Array=FRONT.data.gate_aprons;var ditch:Array=MAP.data.north_ditch
	for row:Dictionary in FRONT.data.borders:
		if roots.size()>=LIMIT:break
		if row.kind not in ["masonry","adobe","brick"]:continue
		var a:=_xz(row.points[0]);var b:=_xz(row.points[1]);var length:=a.distance_to(b)
		if length<3.4:continue
		var tang:=a.direction_to(b);var side:=_road_side((a+b)*.5,tang,roads)
		if side.is_zero_approx():continue
		var rng:=RandomNumberGenerator.new();rng.seed=int(row.seed)+int(round(a.x*23.+a.y*51.))
		var station:=rng.randf_range(1.0,1.65)
		while station<length-1.0 and roots.size()<LIMIT:
			var p:=a+tang*station+side*rng.randf_range(.51,.65)
			var variant:=rng.randi_range(0,2);var seed_num:=rng.randi()
			station+=rng.randf_range(.97,2.23)
			if not _safe(p,gate_rows,ditch,safe_plant):continue
			var y:float=elevation.call(p.x,p.y)
			if not is_finite(y):continue
			var scale_f:=rng.randf_range(.78,1.10)
			var cell:=Vector2i(floori(p.x/CELL),floori(p.y/CELL))
			if not chunks.has(cell):chunks[cell]=[]
			var sample:=[Vector3(p.x,y+.005,p.y),variant,seed_num,scale_f]
			chunks[cell].append(sample);roots.append(sample)
	_mat.vertex_color_use_as_albedo=true;_mat.vertex_color_is_srgb=true
	_mat.cull_mode=BaseMaterial3D.CULL_DISABLED;_mat.roughness=.94
	for cell:Vector2i in chunks:
		var origin:=Vector3((cell.x+.5)*CELL,0,(cell.y+.5)*CELL)
		_sink=SurfaceTool.new();_sink.begin(Mesh.PRIMITIVE_TRIANGLES)
		for rec:Array in chunks[cell]:
			var rng:=RandomNumberGenerator.new();rng.seed=rec[2]
			_frame=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*float(rec[3])),rec[0]-origin)
			_tone=rng.randf_range(.85,1.04)
			_herb(rec[1],rng)
		_sink.index();_sink.set_material(_mat)
		var mi:=MeshInstance3D.new();mi.mesh=_sink.commit();mi.position=origin
		mi.visibility_range_end=54.;mi.visibility_range_end_margin=5.
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
