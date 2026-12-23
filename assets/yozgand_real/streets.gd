extends Node3D
## Render-only streets and fields. The terrain component owns collision, so road intersections
## have no duplicate coplanar bodies, gutters have no invisible walls, and nav is not guessed.
const SWALE = preload("res://assets/yozgand_real/field_swale.gd")
const SURFACE = preload("res://assets/yozgand_real/streets_surface.gdshader")
const AGGREGATE = preload("res://assets/yozgand_real/road_aggregate.webp")
const FIELD_SEASONS = preload("res://assets/yozgand_real/field_seasons.png")
const VALLEY_MACRO = preload("res://assets/panj_yozgand_real/terrain/fields.webp")
var stats:Dictionary={}
var _field_cache:Dictionary={}
var _height:Callable
var _v:=PackedVector3Array()
var _color:=PackedColorArray()
var _uv:=PackedVector2Array()
var _uv2:=PackedVector2Array()
var _ind:=PackedInt32Array()
var _m: MeshInstance3D
var _north_art:=true
var _shoe_faces:=PackedVector3Array()

func _v2(p:Variant)->Vector2:
	if p is Vector2: return p
	return Vector2(float(p[0]),float(p[1]))
func _points(arr:Variant)->PackedVector2Array:
	var out:=PackedVector2Array()
	for p in arr:
		var q:=_v2(p)
		if is_finite(q.x) and is_finite(q.y) and (out.is_empty() or out[-1].distance_squared_to(q)>.00001):out.append(q)
	return out
func _y(p:Vector2)->float:
	return float(_height.call(p.x,p.y)) if _height.is_valid() else 0.
func _add(p:Vector2,dy:float,c:Color,st:float,uv:Vector2,width_m:float=0.)->int:
	var j:=_v.size()
	_v.append(Vector3(p.x,_y(p)+dy,p.y));_uv.append(uv);_color.append(c);_uv2.append(Vector2(st,width_m))
	return j
func _tri(a:int,b:int,c:int)->void:
	var e1:=_v[b]-_v[a];var e2:=_v[c]-_v[a]
	_ind.append(a)
	if e1.x*e2.z-e1.z*e2.x>=0.:_ind.append(b);_ind.append(c)
	else:_ind.append(c);_ind.append(b)
func _strip(p:PackedVector2Array,off:float,half:float,dy:float,col:Color,st:float,spacing:=8.,junctions:Array=[])->void:
	if p.size()<2 or half<=0.:return
	var line:=PackedVector2Array();line.append(p[0])
	for i in range(1,p.size()):
		var length:=p[i].distance_to(p[i-1])
		var n:=maxi(1,ceili(length/spacing))
		for j in range(1,n+1):line.append(p[i-1].lerp(p[i],float(j)/n))
	var prev:=-1
	var dist:=0.
	for i in line.size():
		if i>0:dist+=line[i-1].distance_to(line[i])
		var d0:=(line[i]-line[maxi(0,i-1)]).normalized()
		var d1:=(line[mini(i+1,line.size()-1)]-line[i]).normalized()
		if i==0:d0=d1
		if i==line.size()-1:d1=d0
		var n0:=Vector2(-d0.y,d0.x); var n1:=Vector2(-d1.y,d1.x)
		var normal:=(n0+n1).normalized()
		if normal.is_zero_approx():normal=n1
		normal/=maxf(.55,normal.dot(n1))
		# UV2.y keeps true half-width for measured wheel tracks. Preserve geometry and normals.
		# Vertex alpha is traffic orientation confidence; tracks feather into crossings.
		var vc:=col
		if not junctions.is_empty():
			var nearest:=100.
			for j:Vector2 in junctions:nearest=minf(nearest,line[i].distance_squared_to(j))
			vc.a=smoothstep(2.3,8.,sqrt(nearest))
		var id:=_add(line[i]+normal*(off-half),dy,vc,st,Vector2(-half,dist),half)
		_add(line[i]+normal*(off+half),dy,vc,st,Vector2(half,dist),half)
		if prev>=0:
			_tri(prev,prev+1,id+1);_tri(prev,id+1,id)
			# Only walkable strips, not foliage blades, field crops or walls.
			_shoe_faces.append_array(PackedVector3Array([_v[prev],_v[prev+1],_v[id+1],_v[prev],_v[id+1],_v[id]]))
		prev=id
# Clip each convex DEM half-cell to the field; every vertex then lies on the
# identical terrain plane even across a sharply changing DEM diagonal. No long
# triangles cutting through hills, and large fields reuse the terrain resolution.
func _field_cell(pts:PackedVector2Array,a:Vector2,b:Vector2,c:Vector2,axis:Vector2,col:Color)->void:
	var tri:=PackedVector2Array([a,b,c])
	for ring in Geometry2D.intersect_polygons(pts,tri):
		var poly:PackedVector2Array=ring
		if poly.size()<3:continue
		var indices:=Geometry2D.triangulate_polygon(poly)
		if indices.is_empty():continue
		var ids:=PackedInt32Array()
		for point:Vector2 in poly:
			var key:=Vector2i(roundi(point.x*1000.),roundi(point.y*1000.))
			if not _field_cache.has(key):_field_cache[key]=_add(point,.041,col,.65,Vector2(point.dot(Vector2(-axis.y,axis.x)),point.dot(axis)))
			ids.append(_field_cache[key])
		for i in range(0,indices.size(),3):
			_tri(ids[indices[i]],ids[indices[i+1]],ids[indices[i+2]]);stats.field_triangles+=1
func _field(f:Dictionary)->void:
	_field_cache.clear()
	var pts:=_points(f.get("polygon",f.get("points",[])))
	if pts.size()>2 and pts[0].distance_squared_to(pts[-1])<.01:pts.resize(pts.size()-1)
	if pts.size()<3:return
	var polygon:=Geometry2D.triangulate_polygon(pts)
	if polygon.is_empty():stats.invalid_fields+=1;return
	var axis:=Vector2.RIGHT
	var longest:=0.
	for i in pts.size():
		var d:=pts[(i+1)%pts.size()]-pts[i]
		if d.length_squared()>longest:axis=d.normalized();longest=d.length_squared()
	var idx:=absi(str(f.get("id",pts[0])).hash())
	# Geometry and broad land use derive from OSM; hue, sowing direction and season are gameplay art.
	var palette:=[Color("#72835c"),Color("#9a9165"),Color("#79734f"),Color("#76825a"),Color("#879366"),Color("#a89a78")]
	var col:Color=palette[idx%palette.size()]
	if str(f.get("kind",""))=="orchard":col=Color("#667b4c")
	var rect:=Rect2(pts[0],Vector2.ZERO)
	for point:Vector2 in pts:rect=rect.expand(point)
	for i in range(floori(rect.position.x/30.),ceili(rect.end.x/30.)):
		for j in range(floori(rect.position.y/30.),ceili(rect.end.y/30.)):
			var nw:=Vector2(i*30.,j*30.);var ne:=nw+Vector2(30,0);var sw:=nw+Vector2(0,30);var se:=nw+Vector2(30,30)
			_field_cell(pts,nw,ne,se,axis,col);_field_cell(pts,nw,se,sw,axis,col)
	_field_cache.clear()
	stats.fields+=1
# Plant fronts on the outside of the existing 3 m offset strip of the single
# admitted north lane. The unchanged main surface owns these render vertices;
# neither ground/collider geometry nor the existing blue strip is rebuilt.
func _north_verge(a:Vector2,t:Vector2,gutter:float,lo:float,hi:float)->void:
	var n:=Vector2(-t.y,t.x)*signf(gutter)
	var rng:=RandomNumberGenerator.new();rng.seed=74381
	var count:=0
	for step:float in [.76,2.13,3.86,5.81,7.14,9.63,10.92,14.45,17.3,20.6,21.86,26.1,28.4,32.3,34.5]:
		if step<lo+.45 or step>hi-.6:continue
		var root:=a+t*step+n*(absf(gutter)+rng.randf_range(.83,1.23))
		var number:=rng.randi_range(6,11)
		for j in number:
			var yaw:=float(j)*2.39996+rng.randf_range(-.22,.22)
			var blade:=Vector2(cos(yaw),sin(yaw))
			var cross:=Vector2(-blade.y,blade.x)
			var foot:=root+blade*rng.randf_range(.015,.132)
			var curl:=rng.randf_range(.082,.293)
			var height:=rng.randf_range(.143,.438)
			var weight:=rng.randf_range(.018,.036)
			var core:=foot+blade*curl*.26
			var peak:=foot+blade*curl
			var sage:=Color("#71834d").lerp(Color("#bfaa71"),rng.randf_range(.14,.91))
			var lower:=sage.darkened(.37)
			var mid:=sage.darkened(.07)
			var i0:=_add(foot-cross*weight,.008,lower,1.2,Vector2.ZERO)
			var i1:=_add(foot+cross*weight,.009,lower,1.2,Vector2.ZERO)
			var i2:=_add(core-cross*weight*.55,height*.63,mid,1.2,Vector2.ZERO)
			var i3:=_add(core+cross*weight*.55,height*.63,mid,1.2,Vector2.ZERO)
			var i4:=_add(peak,height,sage.lightened(.12),1.2,Vector2.ZERO)
			_tri(i0,i1,i3);_tri(i0,i3,i2);_tri(i2,i3,i4)
			stats["north_verge_triangles"]+=3
		count+=1
	stats["north_verge_clumps"]+=count
	stats["north_verge_strip"]={"draw_id":"osm:377633444:0","side":signf(gutter),"offset_m":absf(gutter),"ends":[lo,hi]}

func _road(r:Dictionary,junctions:Array)->void:
	var p:=_points(r.get("points",[]))
	if p.size()<2:return
	var kind:=str(r.get("kind","residential"))
	var major:=kind in ["primary","secondary","trunk"]
	var paved:=major or bool(r.get("game_paved",false))
	var town:=r.has("game_paved")
	var track:=kind in ["track","path","service","footway"]
	var w:=clampf(float(r.get("width_m",7.4 if major else (3.1 if track else 4.5))),1.3,14.)
	var half:=w*.5
	var vis_p:=p.duplicate()
	vis_p[0]+=(p[0]-p[1]).normalized()*1.35
	vis_p[-1]+=(p[-1]-p[-2]).normalized()*1.35
	var idx:=absi(str(r.get("id",p[0])).hash())
	var asphalt:=Color("#656562")
	var lanes:=[Color("#ae9e85"),Color("#a39a87"),Color("#a7a08e")]
	var lane:Color=lanes[idx%lanes.size()]
	_strip(vis_p,0.,half+(.85 if major else .48),.082,Color("#9e917d"),.44,4.)
	_strip(vis_p,0.,half,.105 if major else .098,asphalt if paved else lane,.12 if paved else (.36 if track else .27),3.5,junctions)
	if major:
		_strip(vis_p,half-.34,.052,.119,Color("#dfdbbf"),.91,3.5)
		_strip(vis_p,-half+.34,.052,.119,Color("#dfdbbf"),.91,3.5)
	# Offset ditches are visual features invented for gameplay, not an observed drainage survey.
	# Gaps at intersections keep lanes visually continuous; feet and wheels use terrain collision.
	if town and paved:
		# Authored hard shoulders, not claims about actual paving or sidewalk widths.
		for sign_side:float in [-1.,1.]:
			_strip(vis_p,(half+.19)*sign_side,.16,.086,Color("#a6a096"),.44,4.)
	if not town and not major and not track:
		var side:=1.0 if idx%2==0 else -1.0
		var gutter:=side*(half+.68)
		for i in range(p.size()-1):
			var a:=p[i];var b:=p[i+1];var length:=a.distance_to(b)
			if length<4.:continue
			var tangent:=(b-a)/length
			var s:=0.;var e:=length
			for q:Vector2 in junctions:
				if a.distance_squared_to(q)<6.5*6.5:s=maxf(s,minf(4.8,length*.31))
				if b.distance_squared_to(q)<6.5*6.5:e=minf(e,maxf(length-4.8,length*.69))
			if e-s<2.:continue
			var run:=PackedVector2Array([a+tangent*s,b-tangent*(length-e)])
			_strip(run,gutter,.25,.064,Color("#827c63"),.42)
			_strip(run,gutter,.105,.073,Color("#536b61"),.8)
			stats.rill_m+=e-s
			if _north_art and i==0 and str(r.get("id",""))=="osm:377633444:0" and gutter<0.0 and absf(absf(gutter)-2.98)<.02 and a.distance_to(Vector2(31.92,-322.01))<.02 and b.distance_to(Vector2(51.52,-211.34))<.02:
				_north_verge(a,tangent,gutter,s,e)

	for i in range(1,p.size()):
		var a:=p[i-1];var b:=p[i];var length:=a.distance_to(b)
		stats.road_m+=length
		var steps:=maxi(1,ceili(length/4.));var last:=_y(a)
		for k in range(1,steps+1):
			var y:=_y(a.lerp(b,float(k)/steps))
			stats.max_sampled_grade=maxf(stats.max_sampled_grade,absf(y-last)/maxf(.001,length/steps));last=y
			stats.centerline_probes+=1
	stats.roads+=1
func build(roads:Array,fields:Array,elevation_callable:Callable,options:Dictionary={})->Dictionary:
	if _m!=null and is_instance_valid(_m):remove_child(_m);_m.queue_free()
	_shoe_faces.clear()
	_height=elevation_callable
	_north_art=bool(options.get("north_verge_art",true))
	_v.clear();_color.clear();_uv.clear();_uv2.clear();_ind.clear()
	stats={"roads":0,"fields":0,"invalid_fields":0,"field_triangles":0,"rill_m":0.,"road_m":0.,"centerline_probes":0,"max_sampled_grade":0.,"north_verge_clumps":0,"north_verge_triangles":0,"ravine_m":0.}
	for f in fields:
		if f is Dictionary:_field(f)
	var junctions:Array=[]
	var roadpoints:={}
	for r in roads:
		var pp:=_points(r.get("points",[]))
		for p:Vector2 in pp:
			var key:=Vector2i(roundi(p.x),roundi(p.y));roadpoints[key]=int(roadpoints.get(key,0))+1
	for key in roadpoints:
		if int(roadpoints[key])>=2:junctions.append(Vector2(key))
	for r in roads:
		if r is Dictionary:_road(r,junctions)
	# The old border overlay traced the polygon used to crop the owner's map.
	# It was neither a measured stream nor a plausible continuous downhill run.
	stats.field_swale_m=0.
	if SWALE.matches_roads(roads):
		for k in SWALE.LINES.size():
			var run:=_points(SWALE.LINES[k])
			var half:=float(SWALE.HALF_M[k])
			# The bank and bed use the same pre-existing draw. Keep their offsets
			# above the existing field artwork (.041m) but below adjacent kerbs.
			_strip(run,0.,half,.061,Color("#897a55"),.44,1.75)
			_strip(run,0.,half*.66,.068,Color("#74694d"),.78,1.75)
			for i in range(1,run.size()):stats.field_swale_m+=run[i].distance_to(run[i-1])
	var arr:=[];arr.resize(Mesh.ARRAY_MAX)
	var normals:=PackedVector3Array();normals.resize(_v.size());normals.fill(Vector3.UP)
	arr[Mesh.ARRAY_VERTEX]=_v;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_COLOR]=_color
	arr[Mesh.ARRAY_TEX_UV]=_uv;arr[Mesh.ARRAY_TEX_UV2]=_uv2;arr[Mesh.ARRAY_INDEX]=_ind
	stats.vertices=_v.size();stats.triangles=_ind.size()/3;stats.surfaces=0
	if not _v.is_empty():
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		var mat := options.get("shared_field_material") as ShaderMaterial
		if mat == null:
			mat=ShaderMaterial.new();mat.shader=SURFACE;mat.set_shader_parameter("aggregate_tile",AGGREGATE)
			mat.set_shader_parameter("dirt_study",preload("res://assets/yozgand_real/materials/packed_ground.webp"))
			mat.set_shader_parameter("dirt_study_ready",true)
			mat.set_shader_parameter("road_asphalt_detail",preload("res://assets/yozgand_real/materials/road_asphalt_2k.webp"))
			mat.set_shader_parameter("road_gravel_detail",preload("res://assets/yozgand_real/materials/road_gravel_2k.webp"))
			mat.set_shader_parameter("road_photo_ready",true)
			# Keep the packed close-range material off non-Ultra GPUs.
			if is_inside_tree() and bool(get_viewport().get_meta(&"orom_ultra",false)):
				var alluvium:=load("res://assets/yozgand_real/materials/ultra_alluvium.res") as Texture2D
				if alluvium!=null:
					mat.set_shader_parameter("alluvial_detail",alluvium)
					mat.set_shader_parameter("alluvial_detail_ready",true)
			mat.set_shader_parameter("field_seasons",FIELD_SEASONS)
			mat.set_shader_parameter("valley_macro",VALLEY_MACRO)
		mesh.surface_set_material(0,mat)
		_m=MeshInstance3D.new();_m.mesh=mesh;_m.name="RoadFieldSurface";_m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(_m)
		if not _shoe_faces.is_empty():preload("res://game/people/shoe_support.gd").install(_m,_shoe_faces)
		_shoe_faces.clear()
		stats.surfaces=1
	_v.clear();_color.clear();_uv.clear();_uv2.clear();_ind.clear()
	return stats
