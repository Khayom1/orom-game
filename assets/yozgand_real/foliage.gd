extends Node3D
## OROM: landscape dressing inspired by the approved Yozgand area, not a tree census.
## x=east, z=south (m). Shared leaf atlas and shader, no per-tree nodes, physics changes or process().
## build(data, height_local_callable, excluded_polygons) returns integer diagnostics.
const ART=preload("res://assets/yozgand_real/anatomical_trees/tree_bank.gd")
const CELL := 96.0
const SWITCH := 146.0
const FAR := 1030.0
const GARDENS: JSON = preload("res://assets/yozgand_real/garden_rows.json")
const SPECIES := ["poplar","willow","fruit","sedge","shrub"]
const CLEAR := [2.6,4.5,3.5,0.85,1.35]
const NEIGHBOR := [4.5,6.8,4.5,2.0,2.2]
const NAMES := ["shelterbelt","ditch_willow","yard_fruit","riparian_tuft","hedge_shrub"]
const MAT := [Color("#7e7864"),Color("#8d795a"),Color("#697448"),Color("#788956"),Color("#7d7950")]
var placed:Array = []
var stats:Dictionary = {}
var _records:Dictionary={}
var _blocks:Dictionary={}
var _trails:Dictionary={}
var _seen:Dictionary={}
var _edge:=PackedVector2Array()
var _height:Callable
var _mat:StandardMaterial3D
var _leaf_material:StandardMaterial3D # unchanged distant/impostor source
var _near_tree_material:ShaderMaterial
var _near_herb_material:ShaderMaterial
var _detail_uv:=PackedVector2Array()
var _uv:=PackedVector2Array()
var _near:Array=[]
var _far:Array=[]
var _impostor_material: StandardMaterial3D
# Matched to qa/ultra_foliage/bake_silhouettes.gd: species top-down rows
# capture along +Z and +X; these crop bounds include a two-pixel apron.
const IMPOSTOR_SIZE := [12.2,9.5,7.5]
const IMPOSTOR_CROP := [
	[Rect2i(45,13,37,115),Rect2i(42,19,40,109)],
	[Rect2i(4,30,116,98),Rect2i(0,30,120,98)],
	[Rect2i(4,43,122,85),Rect2i(5,42,109,86)]
]

var _rng:=RandomNumberGenerator.new()
var _v:=PackedVector3Array()
var _ix:=PackedInt32Array()
var _n:=PackedVector3Array()
var _c:=PackedColorArray()
var _water:=PackedVector2Array()

func _pts(raw:Variant)->PackedVector2Array:
	var a:=PackedVector2Array()
	if not (raw is Array or raw is PackedVector2Array): return a
	for v in raw:
		if v is Vector2:a.append(v)
		elif v is Array and v.size()>=2:a.append(Vector2(float(v[0]),float(v[1])))
	return a

func _cell(p:Vector2)->Vector2i:return Vector2i(floori(p.x/CELL),floori(p.y/CELL))
func _g(p:Vector2)->Vector2i:return Vector2i(floori(p.x/24.0),floori(p.y/24.0))
func _tofaces(poly:PackedVector2Array, margin:float)->Array:
	if poly.is_empty():return []
	var b:=Rect2(poly[0],Vector2.ZERO)
	for p in poly:b=b.expand(p)
	b=b.grow(margin)
	var a:=_g(b.position);var e:=_g(b.end);var ret:Array=[]
	for x in range(a.x,e.x+1):
		for z in range(a.y,e.y+1):ret.append(Vector2i(x,z))
	return ret
func _put(dict:Dictionary, k:Variant, value:Variant)->void:
	if not dict.has(k):dict[k]=[]
	dict[k].append(value)
func _dist(p:Vector2,a:Vector2,b:Vector2)->float:
	var d:=b-a
	return p.distance_to(a+d*clampf((p-a).dot(d)/maxf(d.length_squared(),0.00001),0,1))
func _dist_poly(p:Vector2, poly:PackedVector2Array)->float:
	if Geometry2D.is_point_in_polygon(p,poly):return 0.0
	var best:=INF
	for i in poly.size():best=minf(best,_dist(p,poly[i],poly[(i+1)%poly.size()]))
	return best
func _register_block(poly:PackedVector2Array)->void:
	if poly.size()<3:return
	for k in _tofaces(poly,6.4):_put(_blocks,k,poly)
func _register_road(points:PackedVector2Array,width:float)->void:
	for j in range(1,points.size()):
		var e:=[points[j-1],points[j],width*.5]
		for k in _tofaces(PackedVector2Array([e[0],e[1]]),width*.5+7.0):_put(_trails,k,e)
func allowed(p:Vector2,kind:int)->bool:
	if _edge.size()<3 or not Geometry2D.is_point_in_polygon(p,_edge):return false
	var k:=_g(p)
	for poly in _blocks.get(k,[]):
		if _dist_poly(p,poly)<CLEAR[kind]+0.45:return false
	for e in _trails.get(k,[]):
		if _dist(p,e[0],e[1])<float(e[2])+CLEAR[kind]+0.8:return false
	return true
func _water_ok(p:Vector2)->bool:
	for i in range(1,_water.size()):
		if _dist(p,_water[i-1],_water[i])<1.45:return false
	return true
func _add(p:Vector2,k:int,label:String)->void:
	if not allowed(p,k) or not _water_ok(p):return
	var c:=_g(p)
	for x in range(c.x-1,c.x+2):
		for z in range(c.y-1,c.y+2):
			for old in _seen.get(Vector2i(x,z),[]):
				if p.distance_to(old[0])<(NEIGHBOR[k]+NEIGHBOR[int(old[1])])*.5:return
	_put(_seen,c,[p,k])
	var scalev:=_rng.randf_range(.82,1.17)
	var sc:=Vector3(scalev,scalev*_rng.randf_range(.89,1.1),scalev)
	var angle:=_rng.randf()*TAU
	var pos:=Vector3(p.x,float(_height.call(p.x,p.y)) if _height.is_valid() else 0.0,p.y)
	var tf:=Transform3D(Basis(Vector3.UP,angle).scaled_local(sc),pos)
	var tint:=Color(_rng.randf_range(.88,1.0),_rng.randf_range(.90,1.0),_rng.randf_range(.81,.97),1)
	var key:=_cell(p)
	if not _records.has(key):_records[key]=[[],[],[],[],[]]
	_records[key][k].append([tf,tint]);placed.append([p.x,p.y,k,label])
	stats[NAMES[k]]=int(stats.get(NAMES[k],0))+1
func _band(poly:PackedVector2Array,spacing:float,kind:int,sides:int,label:String)->void:
	if poly.size()<2:return
	var carry:=_rng.randf_range(0.0,spacing*.6)
	for i in range(1,poly.size()):
		var a:=poly[i-1];var b:=poly[i];var unit:=a.direction_to(b);var length:=a.distance_to(b)
		var u:=carry
		while u<length:
			var side:=1.0 if sides==1 else (-1.0 if _rng.randf()<.5 else 1.0)
			var offset:=Vector2(3.0,5.0)
			if kind==1:offset=Vector2(4.4,7.5)
			elif kind==4:offset=Vector2(1.8,4.5)
			elif kind==3:offset=Vector2(2.6,4.8)
			var off:=_rng.randf_range(offset.x,offset.y)*side
			var q:=a+unit*u+Vector2(-unit.y,unit.x)*off
			_add(q,kind,label)
			u+=spacing*_rng.randf_range(.80,1.27)
		carry=u-length
func _yard(raw:Dictionary)->void:
	var poly:=_pts(raw.get("footprint",[]))
	if poly.size()<3:return
	var c:=Vector2.ZERO
	for p in poly:c+=p
	c/=poly.size()
	var j:=0;var longest:=0.0
	for i in poly.size():
		var n:=poly[(i+1)%poly.size()].distance_squared_to(poly[i])
		if n>longest:longest=n;j=i
	var a:=poly[j];var b:=poly[(j+1)%poly.size()]
	var outward:=(a+b)*.5-c
	if outward.length_squared()<.1:return
	var y:=(a+b)*.5+outward.normalized()*_rng.randf_range(5.8,9.0)
	_add(y,2,"yard")
	if _rng.randf()<.49:_add(y+a.direction_to(b)*_rng.randf_range(2.6,4.9),4,"yard")
	if _rng.randf()<.32:_add(y+a.direction_to(b)*_rng.randf_range(8.5,13.1),2,"yard")
func _field(raw:Dictionary)->void:
	var p:=_pts(raw.get("polygon",[]))
	if p.size()<3:return
	var index:=0;var longest:=0.0
	for i in p.size():
		var length:=p[i].distance_squared_to(p[(i+1)%p.size()])
		if length>longest:longest=length;index=i
	if longest<22.0*22.0:return
	var a:=p[index];var b:=p[(index+1)%p.size()]
	_band(PackedVector2Array([a,b]),13.0,0,1,"field_edge")
	# The surrounding farmland stays open; only its occasional interior field divisions get trees.
	# Field records can extend beyond the study mask. Never plant in a polygon merely
	# because its bounding box overlaps the village.
	if str(raw.get("kind",""))=="farmland":
		var bb:=Rect2(p[0],Vector2.ZERO)
		for pt in p:bb=bb.expand(pt)
		var east:=bb.position.x+52.0
		while east<bb.end.x:
			var south:=bb.position.y+15.0
			while south<bb.end.y:
				var q:=Vector2(east+sin(south*.016)*2.4,south)
				if Geometry2D.is_point_in_polygon(q,p) and _rng.randf()<.48:_add(q,0,"illustrative_field_divider")
				south+=25.5
			east+=116.0
	if str(raw.get("kind","")).to_lower().contains("orchard"):
		var e:=a.direction_to(b);var n:=Vector2(-e.y,e.x)
		if not Geometry2D.is_point_in_polygon((a+b)*.5+n*3.0,p):n=-n
		var maxrows:=18
		for row in maxrows:
			var d:=6.4
			while d<a.distance_to(b):
				var q:=a+e*d+n*(6.0+float(row)*8.7)
				if Geometry2D.is_point_in_polygon(q,p):_add(q,2,"orchard")
				d+=8.3
func _garden(raw:Dictionary)->void:
	var zz:Array=raw.get("p",[])
	var ds:Array=raw.get("size",[])
	if zz.size()!=2 or ds.size()!=2:return
	var p:=Vector2(float(zz[0]),float(zz[1]))
	var size:=Vector2(float(ds[0]),float(ds[1]))
	var a:=deg_to_rad(float(raw.get("yaw",0.0)))
	var ax:=Vector2.from_angle(a)
	var az:=ax.orthogonal()
	var orch:=str(raw.get("kind"))=="orchard"
	# Orchard geometry follows planted bands rather than random single-axis scatter.
	# Back gardens mostly remain open; their planted edge gives depth at lane crossings.
	if orch:
		var u:=-size.x*.40
		while u<size.x*.44:
			var v:=-size.y*.39
			while v<size.y*.43:
				if _rng.randf()<.82:
					_add(p+ax*(u+_rng.randf_range(-.8,.8))+az*(v+_rng.randf_range(-1.05,1.05)),2,"orchard_rows")
				v+=9.7
			u+=10.5
	else:
		for signvalue: float in [-1.0,1.0]:
			var hedge: Vector2=p+az*size.y*.42*signvalue
			var u:=-size.x*.40+_rng.randf_range(0,4)
			while u<size.x*.40:
				if _rng.randf()<.70:
					_add(hedge+ax*u+az*_rng.randf_range(-1.3,1.3),4,"garden_border")
				u+=_rng.randf_range(4.6,7.5)
			if _rng.randf()<.73:
				var n:=maxi(2,roundi(size.x/13.0))
				for f in n:
					if _rng.randf()<.67:
						var u2:=lerpf(-size.x*.41, size.x*.41,float(f)/float(n-1))
						_add(hedge+ax*u2+az*_rng.randf_range(1.8,3.5),2,"garden_tree")
	# Soft grasses make the edges textured at walking distance; no physical bodies.
	var v2:=-size.y*.38
	while v2<size.y*.41:
		if _rng.randf()<.81:
			_add(p+ax*size.x*.45+az*v2,3,"garden_grass")
		v2+=_rng.randf_range(3.6,7.9)
func build(data:Dictionary,elevation_callable:Callable, exclusions:Array=[])->Dictionary:
	for ch in get_children():remove_child(ch);ch.queue_free()
	placed.clear();_records.clear();_blocks.clear();_trails.clear();_seen.clear()
	_edge=_pts(data.get("mask",[]));_height=elevation_callable;_rng.seed=52308491
	stats={"batches_near":0,"batches_far":0,"chunks":0,"instances":0,"triangles_near_all":0,"triangles_far_all":0,
		"shelterbelt":0,"ditch_willow":0,"yard_fruit":0,"riparian_tuft":0,"hedge_shrub":0}
	_water=_pts(data.get("north_ditch",[]))
	for rec in data.get("buildings",[]):_register_block(_pts(rec.get("footprint",[])))
	for rec in exclusions:
		var poly:=_pts(rec.get("polygon",rec.get("lot_corners",rec.get("footprint",[])))) if rec is Dictionary else _pts(rec)
		if rec is Dictionary:
			var gate:Variant=rec.get("gate",rec.get("gate_xz",[]));var joinpt:Variant=rec.get("join",rec.get("road_join_xz",[]))
			if gate is Array and joinpt is Array and gate.size()==2 and joinpt.size()==2:
				_register_road(_pts([gate,joinpt]),2.4)
		_register_block(poly)
	for road in data.get("roads",[]):_register_road(_pts(road.get("points",[])),float(road.get("width_m",5.0)))
	if _water.size()>1:
		_band(_water,8.6,0,2,"ditch")
		_band(_water,12.6,1,2,"ditch")
		_band(_water,4.9,4,2,"ditch_bank")
		_band(_water,3.5,3,2,"ditch_bank")
	for field in data.get("fields",[]):_field(field)
	for garden in GARDENS.data:_garden(garden)
	for rec in data.get("buildings",[]):
		if _rng.randf()<.74:_yard(rec)
	stats.chunks=_records.size();stats.instances=placed.size()
	_make_meshes()
	for key in _records:
		var shift:=Vector3(float(key.x)*CELL,0,float(key.y)*CELL)
		for k in 5:
			var a:Array=_records[key][k]
			if a.is_empty():continue
			var payload:=_batch_payload(a,k,shift)
			_batch(a,k,key,shift,false,payload)
			if k<3:_batch(a,k,key,shift,true,payload)
	return stats.duplicate(true)
func _batch(a:Array,k:int,key:Vector2i,shift:Vector3,far:bool,payload:Dictionary={}) -> void:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
	var m:ArrayMesh=_far[k] if far else _near[k]
	mm.mesh=m;mm.instance_count=a.size()
	# Both distance tiers share the same authored poses and one conservative
	# occupied envelope. Never rebuild the transform/bounds math for the twin.
	if payload.is_empty():payload=_batch_payload(a,k,shift)
	var close_colors:=PackedColorArray()
	if not far and k<3:close_colors.resize(a.size())
	for i in a.size():
		mm.set_instance_transform(i,payload.transforms[i]);mm.set_instance_color(i,a[i][1])
		if not far and k<3:close_colors[i]=a[i][1]
	var ins:=MultiMeshInstance3D.new();ins.name=("%s_%d_%d_%s"%[SPECIES[k],key.x,key.y,"far" if far else "near"])
	ins.multimesh=mm;ins.position=shift
	# Renderer owns camera and shadow-volume rejection separately. Preserve
	# cast-shadow flags and exact shared native visibility-range origin.
	ins.custom_aabb=payload.draw_bounds
	ins.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far or k>=3 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	ins.visibility_range_begin=SWITCH if far else 0.0
	ins.visibility_range_end=FAR if far else ([SWITCH,SWITCH,SWITCH,85.0,137.0][k] as float)
	ins.visibility_range_begin_margin=0.0;ins.visibility_range_end_margin=0.0
	add_child(ins)
	if not far and k<3:ART.register_close(ins,k,payload.transforms,close_colors)
	var count:=m.surface_get_array_index_len(0)
	var tris:=(count if count>0 else m.surface_get_array_len(0))/3
	var which:="far" if far else "near"
	stats["triangles_"+which+"_all"]+=int(tris)*a.size();stats["batches_"+which]+=1


func _batch_payload(a:Array,k:int,shift:Vector3)->Dictionary:
	var lo:=INF;var hi:=-INF
	var mesh_bounds:AABB=_near[k].get_aabb()
	if k<3:mesh_bounds=mesh_bounds.merge(_far[k].get_aabb())
	var occupied:=AABB()
	var transforms:Array[Transform3D]=[]
	transforms.resize(a.size())
	for i in a.size():
		var t:Transform3D=a[i][0];t.origin-=shift;transforms[i]=t
		lo=minf(lo,t.origin.y);hi=maxf(hi,t.origin.y)
		var box:AABB=t*mesh_bounds
		occupied=box if i==0 else occupied.merge(box)
	var stock:=AABB(Vector3(-7,lo-.8,-7),Vector3(CELL+14,hi-lo+22,CELL+14))
	var world:=global_transform*Transform3D(Basis.IDENTITY,shift)
	# Up to 3.6 cm wind displacement and float32 quantization are enclosed.
	# Keep tree and portrait range center identical at every camera distance.
	# For herbs retain previous fitted envelope algorithm and padding.
	var fitted:=_fit_tree_range(stock,occupied.grow(.12),world) if k<3 else _keep_range_center(stock,occupied.grow(.08),world)
	return {"transforms":transforms,"draw_bounds":fitted,"stock_bounds":stock,"occupied":occupied}


static func _fit_tree_range(stock:AABB,occupied:AABB,to_world:Transform3D)->AABB:
	if not occupied.is_finite():return stock
	# Round the horizontal half-extent out, so the center stays exactly on
	# the old 96-m grid. The original Y bounds are unchanged for tree LODs.
	# Conservative per-axis fit can still narrow a batch if the other axis
	# needs the full original extent. Expanded art never gets clipped.
	var mid:=stock.get_center()
	var rx:=ceilf(2.*maxf(absf(occupied.position.x-mid.x),absf(occupied.end.x-mid.x)))*.5
	var rz:=ceilf(2.*maxf(absf(occupied.position.z-mid.z),absf(occupied.end.z-mid.z)))*.5
	var fitted:=AABB(Vector3(mid.x-rx,stock.position.y,mid.z-rz),Vector3(rx*2.,stock.size.y,rz*2.))
	if stock.encloses(occupied):
		if stock.encloses(fitted) and fitted.encloses(occupied) and fitted.get_center()==mid and (to_world*fitted).get_center()==(to_world*stock).get_center():return fitted
		return _keep_range_center(stock,occupied,to_world)
	# A replacement high-detail mesh may exceed the old envelope. Keep old
	# center with symmetric padded bounds; only fall back to a larger union
	# if float32 transform quantization prevents an exact center.
	var ry:=ceilf(2.*maxf(maxf(absf(occupied.position.y-mid.y),absf(occupied.end.y-mid.y)),stock.size.y*.5))*.5
	fitted.position.y=mid.y-ry;fitted.size.y=ry*2.
	if fitted.encloses(occupied) and fitted.get_center()==mid and (to_world*fitted).get_center()==(to_world*stock).get_center():return fitted
	return stock.merge(occupied)


static func _keep_range_center(stock:AABB,occupied:AABB,to_world:Transform3D)->AABB:
	if not occupied.is_finite() or not stock.encloses(occupied):return stock
	# Godot measures visibility distance to the transformed AABB center, not
	# the node origin. Retain bit-exact local and world centers at range cutoffs.
	var center:=stock.get_center()
	var half:=(center-occupied.position).abs().max((occupied.end-center).abs())
	var candidate:=AABB(center-half,half*2.)
	if not stock.encloses(candidate) or not candidate.encloses(occupied):return stock
	if candidate.get_center()!=center or (to_world*candidate).get_center()!=(to_world*stock).get_center():return stock
	return candidate

# Original geometry and UVs remain exact. Additional UV2 carries finish semantics.
func _tri(a:Vector3,b:Vector3,c:Vector3,refn:Vector3,color:Color,detail:PackedVector2Array=PackedVector2Array())->void:
	var norm:=(b-a).cross(c-a)
	if norm.length_squared()<.0000001:return
	var n:=norm.normalized()
	var reversed:=n.dot(refn)<0
	if reversed:
		var t:=a;a=b;b=t;n=-n
	var points:=[a,b,c]
	for idx:int in [0,2,1]:
		var semantic_index:=1-idx if reversed and idx<2 else idx
		var semantic:=detail[semantic_index] if detail.size()==3 else Vector2(2.,0.)
		_ix.append(_v.size())
		_v.append(points[idx]);_n.append(n);_c.append(color);_uv.append(Vector2(.875,.5));_detail_uv.append(semantic)
func _pole(a:Vector3,b:Vector3,r0:float,r1:float,col:Color,sides:int)->void:
	var up:=a.direction_to(b)
	var e:=up.cross(Vector3.FORWARD if absf(up.z)<.89 else Vector3.RIGHT).normalized()
	var f:=up.cross(e)
	var length_m:=a.distance_to(b);var offset:=a.length()
	for j in sides:
		var t:=TAU*j/sides;var w:=TAU*(j+1)/sides
		var d:=e*cos(t)+f*sin(t);var h:=e*cos(w)+f*sin(w)
		var v0:=a+d*r0;var v1:=a+h*r0;var v2:=b+h*r1;var v3:=b+d*r1
		var color:=col.darkened(.03+.09*absf(sin(j)))
		# Actual arc-length and branch axis in metres, independent of the
		# old constant solid-atlas UV. This creates no new triangles.
		var uv0:=Vector2(-.01-r0*t,offset);var uv1:=Vector2(-.01-r0*w,offset)
		var uv2:=Vector2(-.01-r1*w,offset+length_m);var uv3:=Vector2(-.01-r1*t,offset+length_m)
		_tri(v0,v1,v2,d+h,color,PackedVector2Array([uv0,uv1,uv2]))
		_tri(v0,v2,v3,d+h,color,PackedVector2Array([uv0,uv2,uv3]))
func _crown(c:Vector3,r:Vector3,col:Color,segments:int,rings:int,rng:RandomNumberGenerator,kind:float=2.)->void:
	var tag:=PackedVector2Array([Vector2(kind,0.),Vector2(kind,0.),Vector2(kind,0.)])
	var rows:Array=[];var rot:=rng.randf()*TAU
	for i in range(1,rings):
		var arr:Array=[];var lat:=-PI*.5+PI*i/rings
		for j in segments:
			var theta:=TAU*j/segments+rot+.19*sin(i*1.7)
			var mult:=rng.randf_range(.83,1.12)
			arr.append(c+Vector3(cos(theta)*r.x*cos(lat)*mult,r.y*sin(lat)*rng.randf_range(.94,1.06),sin(theta)*r.z*cos(lat)*mult))
		rows.append(arr)
	var bot:=c-Vector3.UP*r.y;var top:=c+Vector3.UP*r.y
	for j in segments:
		var l:=(j+1)%segments
		_tri(bot,rows[0][j],rows[0][l],(bot+rows[0][j]+rows[0][l])/3-c,col.darkened(.17),tag)
		for i in range(rows.size()-1):
			var a:Vector3=rows[i][j];var b:Vector3=rows[i][l];var d:Vector3=rows[i+1][j];var e:Vector3=rows[i+1][l]
			var v:=col.lerp(Color("#b1b76d"),.04*float(i)+rng.randf_range(0,.08))
			_tri(a,b,e,(a+b+e)/3-c,v,tag);_tri(a,d,e,(a+d+e)/3-c,v,tag)
		_tri(top,rows[-1][j],rows[-1][l],(top+rows[-1][j]+rows[-1][l])/3-c,col.lerp(Color("#b8c482"),.17),tag)
func _sprig(center:Vector3,width:float,height:float,rad:float,tilt:float,k:int,col:Color)->void:
	var e:=Vector3(cos(rad),0,sin(rad));var side:=Vector3(-e.z,0,e.x)
	var h:=(Vector3.UP*cos(tilt)+side*sin(tilt)).normalized()
	var base:=center-h*height*.5
	var p:=[base-e*width*.46,base+e*width*.46,base+e*width*.58+h*height,base-e*width*.58+h*height]
	var u0:=(float(k)*128.0+1.2)/512.0;var u1:=(float(k+1)*128.0-1.2)/512.0
	var uv:=[Vector2(u0,.99),Vector2(u1,.99),Vector2(u1,.01),Vector2(u0,.01)]
	var n:=(Vector3.UP*.82+side*.35).normalized()
	var first:=_v.size()
	for j:int in [0,2,1,0,3,2]:_ix.append(first+j)
	for j in 4:
		_v.append(p[j]);_n.append(n);_c.append(col);_uv.append(uv[j]);_detail_uv.append(Vector2(1.,2.+float(posmod(int(floor(absf(rad)*2.3)),2)) if k==2 else 0.))
func _tree(k:int,far:bool)->ArrayMesh:
	_ensure_legacy_materials()
	_ix.clear();_v.clear();_n.clear();_c.clear();_uv.clear();_detail_uv.clear()
	var rng:=RandomNumberGenerator.new();rng.seed=88156+712*k
	var bark:=MAT[k] as Color
	if k==3:
		for j in 11:
			var t:=TAU*rng.randf();var e:=Vector3(cos(t),0,sin(t));var f:=Vector3(-e.z,0,e.x)
			var p:=e*rng.randf_range(.0,.65);var h:=rng.randf_range(.34,.96);var w:=rng.randf_range(.02,.047)
			var c:=Color("#827e46").lerp(Color("#bcc081"),rng.randf())
			var q:=p+Vector3.UP*h+e*.27;var b:=p+e*.10+Vector3.UP*h*.56
			_tri(p-f*w,p+f*w,b+f*w*.7,e,c);_tri(p-f*w,b+f*w*.7,b-f*w*.7,e,c);_tri(b-f*w*.7,b+f*w*.7,q,e,c.lightened(.12))
	elif k==4:
		for j in 9:
			var theta:=TAU*j/9.0+rng.randf_range(-.2,.25)
			var shift:=Vector3(cos(theta),0,sin(theta))*rng.randf_range(.07,.49)
			var co:=Color("#586738").lerp(Color("#8c8c45"), rng.randf_range(.05,.65))
			var q:=shift+Vector3.UP*rng.randf_range(.30,.67)
			_sprig(q,rng.randf_range(.58,1.05),rng.randf_range(.65,1.05),theta,rng.randf_range(.02,.70),2,co)
		for j in 4:
			var th:=TAU*j/4.0
			var q:=Vector3(cos(th)*.34,.38,sin(th)*.34)
			_crown(q,Vector3(.43,.31,.40),Color("#597045"),5,2,rng)
	else:
		var tall:=[10.1,6.8,4.5][k] as float
		var crown_r:=[Vector3(1.26,4.15,1.15),Vector3(3.7,2.7,3.2),Vector3(2.65,1.68,2.37)][k] as Vector3
		var leaf:=[Color("#66814a"),Color("#567743"),Color("#698046")][k] as Color
		var base:=Vector3(.07,0,.08);var fork:=Vector3(.11,tall*.32,-.05)
		_pole(base,fork,[.20,.31,.22][k],[.12,.22,.17][k],bark,4 if far else 7)
		if far:
			_crown(Vector3(0,tall-crown_r.y,0),crown_r,leaf,5,3,rng)
		else:
			var c:=Vector3(.03,tall-crown_r.y*.93,.12)
			var inner:=crown_r*Vector3(.50,.66,.50)
			for j in 8:
				var ang:=j*TAU/8
				var offset:=Vector3(cos(ang)*inner.x*.4,0,sin(ang)*inner.z*.4)
				_sprig(c+offset,inner.x*2.45,inner.y*2.3,ang,rng.randf_range(-.4,.4),k,leaf.darkened(.05))
			# A deeper irregular nucleus is masked by airy branchlets at the outer shell.
			_crown(c,inner*.65,leaf.darkened(.25),7,4,rng)
			var num:=[8,10,8][k] as int
			for j in num:
				var t:=TAU*j/num+rng.randf_range(-.3,.3);var dir:=Vector3(cos(t),0,sin(t))
				var h:=float(j%3)*.18;var ex:=rng.randf_range(.48,.74)
				var tip:=c+Vector3(dir.x*crown_r.x*ex,crown_r.y*(h-.23),dir.z*crown_r.z*ex)
				var joint:=fork.lerp(tip,.46)+Vector3.UP*.21
				_pole(fork,joint,.078 if k!=1 else .12,.043,bark,4);_pole(joint,tip,.054,.023,bark,3)
				var tone:=leaf.lerp(Color("#99a25e"),rng.randf_range(.0,.31))
				for j2 in 5:
					var u:=rng.randf_range(.70,1.03);var turn:=t+j2*1.20
					var rad2:=Vector3(cos(turn),0,sin(turn))
					var sprig_position:=tip+rad2*crown_r.x*.19+Vector3.UP*rng.randf_range(-.28,.32)*crown_r.y
					var leaf_tone:=tone.lerp(Color("#a4a46c"),rng.randf_range(.08,.30))
					_sprig(sprig_position,crown_r.x*1.01*u,crown_r.y*1.35*u,turn,rng.randf_range(-.60,.60),k,leaf_tone)
				if k==1:
					var p:=tip+dir*.36-Vector3.UP*.85
					_sprig(p,.93,2.3,t+.2,2.9,1,tone);_sprig(p+dir*.15,1.1,2.0,t+1.3,2.82,1,tone)
				if k==2 and j%2==1:
					for _f in 2:
						var p:=tip+dir*.55-Vector3.UP*rng.randf_range(.34,.88)
						_crown(p,Vector3(.09,.10,.09),Color("#ad7950"),4,2,rng,4.)
	# Additional real branch volume is authored on top of the unchanged stock
	# trunk and branch arrays. The detailed, photographed orchard sprays use
	# the same instanced surface, shadow pass, collision and existing LOD.
	if not far and k==2:
		var detail_rng:=RandomNumberGenerator.new();detail_rng.seed=521077
		var inner:=Vector3(.03,2.93,.12)
		var origin:=Vector3(.11,1.44,-.05)
		for j in 12:
			var az:=TAU*float(j)/12.+detail_rng.randf_range(-.16,.16)
			var dir:=Vector3(cos(az),0.,sin(az))
			var level:=float(j%3)
			var joint:=inner+dir*detail_rng.randf_range(.33,.63)+Vector3.UP*(level-.8)*.25
			var tip:=inner+dir*detail_rng.randf_range(1.15,1.72)+Vector3.UP*detail_rng.randf_range(-.44,.7)
			_pole(origin.lerp(joint,.58),joint,.032,.018,bark,4)
			_pole(joint,tip,.018,.009,bark,4)
			for q in 3:
				var spread:=Vector3(cos(az+float(q)*1.7),0.,sin(az+float(q)*1.7))
				var at:=joint.lerp(tip,.44+float(q)*.22)+spread*.18+Vector3.UP*detail_rng.randf_range(-.16,.22)
				_sprig(at,detail_rng.randf_range(.55,.90),detail_rng.randf_range(.68,1.04),az+float(q)*1.35,detail_rng.randf_range(-.55,.65),2,Color("#75864e"))
	if not far and k==4:
		# Small true geometry blossoms on the existing flowering shrub layer.
		# Not UI markers or collision volumes. Preserve the original shrub.
		var flower_rng:=RandomNumberGenerator.new();flower_rng.seed=87004
		var tag:=PackedVector2Array([Vector2(6.,0.),Vector2(6.,0.),Vector2(6.,0.)])
		for j in 5:
			var angle:=TAU*j/5.+flower_rng.randf_range(-.16,.16)
			var radial:=Vector3(cos(angle),0.,sin(angle))
			var p:=radial*flower_rng.randf_range(.20,.49)+Vector3.UP*flower_rng.randf_range(.44,.72)
			var stem:=p-Vector3.UP*.16-radial*.06
			var side:=radial.cross(Vector3.UP)*.008
			_tri(stem-side,stem+side,p+side*.4,radial,Color("#76844f"),tag)
			_tri(stem-side,p+side*.4,p-side*.4,radial,Color("#76844f"),tag)
			var normal:=(Vector3.UP+radial*.65).normalized()
			var axis:=normal.cross(radial).normalized()
			var across:=axis.cross(normal).normalized()
			for petal in 5:
				var theta:=TAU*petal/5.+flower_rng.randf_range(-.1,.1)
				var d:=axis*cos(theta)+across*sin(theta)
				var w:=normal.cross(d)
				var tip:=p+d*.045+normal*.009
				var left:=p+d*.027+w*.017
				var right:=p+d*.027-w*.017
				var color:=Color("#e7d9c2").lerp(Color("#d1c4a0"),flower_rng.randf_range(0.,.35))
				_tri(p,left,tip,normal,color,tag);_tri(p,tip,right,normal,color,tag)
			_crown(p+normal*.005,Vector3(.013,.011,.013),Color("#ae9045"),5,2,flower_rng,6.)
	var mesh:=ArrayMesh.new();var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_INDEX]=_ix;arrays[Mesh.ARRAY_VERTEX]=_v;arrays[Mesh.ARRAY_NORMAL]=_n;arrays[Mesh.ARRAY_COLOR]=_c;arrays[Mesh.ARRAY_TEX_UV]=_uv
	if not far:arrays[Mesh.ARRAY_TEX_UV2]=_detail_uv
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,_mat if far else (_near_herb_material if k==3 else _near_tree_material))
	return mesh
# Crossed orthographic portraits keep openings, branches and a legible
# species outline; no view-facing script, extra draw, node, collider or shadow
# pass. Clip off empty parts of the atlas to limit distant alpha overdraw.
func _impostor(k:int)->ArrayMesh:
	# Same model baked in two native orthographic renders, not the old stock
	# abstract silhouette or a mismatched distant species.
	return ART.distant(k)

# Retained for matched historical QA captures. None of these materials or their
# photo atlases need to load when the active world uses only the artist meshes.
func _ensure_legacy_materials()->void:
	if _mat!=null:return
	_mat=StandardMaterial3D.new();_mat.vertex_color_use_as_albedo=true;_mat.vertex_color_is_srgb=true;_mat.roughness=.96
	_leaf_material=_mat.duplicate() as StandardMaterial3D
	_leaf_material.albedo_texture=load("res://assets/yozgand_real/yozgand_leafatlas.png")
	_leaf_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	_leaf_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_leaf_material.alpha_scissor_threshold=.27
	_leaf_material.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	_leaf_material.alpha_antialiasing_edge=.17
	_leaf_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_near_tree_material=ShaderMaterial.new()
	_near_tree_material.shader=load("res://assets/yozgand_real/near_tree_finish.gdshader")
	_near_tree_material.set_shader_parameter("leaf_atlas",_leaf_material.albedo_texture)
	_near_tree_material.set_shader_parameter("orchard_photo_sprays",load("res://assets/yozgand_real/orchard_photo_sprays.png"))
	_near_tree_material.set_shader_parameter("bark_photo_strip",load("res://assets/yozgand_real/bark_photo_strip.webp"))
	_near_herb_material=ShaderMaterial.new()
	_near_herb_material.shader=load("res://assets/yozgand_real/verge_understory.gdshader")
	_near_herb_material.set_shader_parameter("preserve_verge_distance_fade",false)
func _make_meshes()->void:
	if not _near.is_empty():return
	# High physical tree artwork is selected per actual nearby stem. Every
	# broadleaf cell always retains the same-source low draw medium / far.
	# Grass and flowering shrubs are batched photo-textured artist geometry.
	for k in 5:
		_near.append(ART.medium(k) if k<3 else (preload("res://assets/vegetation_photographic/verge_grass.res") if k==3 else preload("res://assets/flowering_shrub/shrub.res")))
		_far.append(ART.distant(k) if k<3 else null)


## The position/rotation/scale rows used for rendering, before any LOD shift.
## Only collect woody species; never give a bush or leaf a hidden solid box.
func collect_wood_contacts(index:Node3D)->void:
	for rows:Array in _records.values():
		for k in 3:
			for item:Array in rows[k]:
				index.record_tree(transform*item[0],k)
