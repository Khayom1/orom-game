extends Node3D
## Visit-local. No save, global autoload, network, or player-state access.
## Scene metres: x east, z south; y relative to the village's DSM reference.
## Source coordinates are never scaled to make a nominal distance.
const ROADSIDE_PROPS = preload("roadside_props.gd")
const SCENIC_RECIPE=preload("corridor-relief.json")
const COUNTRY_STONES=preload("route_country_stones.gd")
const COUNTRY_MEADOW=preload("route_country_meadow.gd")
const ROAD_SHADER = preload("route_surface.gdshader")
const POST_SHADER = preload("route_post_reflector.gdshader")
const GROUND_SHADER = preload("route_ground.gdshader")
const NATIVE_HALF := 960.0
const ROAD_CELL := 155.0
const TILE := 240.0
const GRID := 15.0
const BIN := 100.0
const RENDER_RANGE := 630.0
const SOLID_RANGE := 175.0
const OFFSETS := [-12.,-5.,-3.5,0.,3.5,5.,12.]
var length_m := 0.
var frames := PackedVector3Array()
var station := PackedFloat64Array()
var directions := PackedVector2Array()
var widths := PackedFloat32Array()
var visible_interval := PackedByteArray()
var cell_ranges: Array[Vector2i] = []
var cell_bounds: Array[Rect2] = []
var native_elevation: Callable
var grid_data := {}
# Road rings are immutable after the visit's terrain modifier is bound.
# Utility anchors, meadow patches, edge posts and road mesh generation all
# ask for the *same* seven surveyed cross-section points many times.
var _ring_cache:Dictionary={}
var terrain_modifier:Callable:
	set(value):
		terrain_modifier=value
		_ring_cache.clear()
var highway_stations:=Vector2(INF,-INF)
var post_mesh:ArrayMesh
var terminal_apron:=false
var segments := {}
var _segment_origins := PackedVector2Array()
var _segment_steps := PackedVector2Array()
var _segment_length2 := PackedFloat64Array()
var _query_bins: Dictionary = {}
var _empty_query := PackedInt32Array()
# Bounded FIFO; note seen-once cells but do not build anything for isolated
# terrain-grid queries. A sub-cell nests inside one original 100m query cell.
const NEAR_CELL:=BIN/4.
const NEAR_CACHE_LIMIT:=512
var _near_cache:Dictionary={}
var _near_keys:Array[Vector2i]=[]
var _near_cursor:=0
# Immutable route geometry after setup; two exact query positions cover
# repeated center/ahead/center tests without quantization or changed boundaries.
var _near_p0:=Vector2.INF
var _near_p1:=Vector2.INF
var _near_r0:=Vector3.INF
var _near_r1:=Vector3.INF
var roads := {}
var fields := {}
# Monotonic membership revision; collision-only updates do not dirty the visual mask.
var field_revision:=0
# Keep a tiny visit-local LRU of *detached* recently generated meshes. This
# avoids rebuilding the exact road, meadow and ground on a U-turn or revisit.
# Detached nodes have no viewport, collision objects or per-frame work.
const ROAD_REUSE_LIMIT:=4
const FIELD_REUSE_LIMIT:=6
var _road_reuse:Dictionary={}
var _field_reuse:Dictionary={}
var stream_stats:Dictionary={"road_builds":0,"field_builds":0,"road_reused":0,"field_reused":0,"support_builds":0,"support_reused":0,"evictions":0,"ring_builds":0,"ring_reused":0}
var last_focus := Vector3.INF
var road_mat := ShaderMaterial.new()
var ground_mat := ShaderMaterial.new()
var max_grade := 0.
var shared_visual_m := 0.
var terrain_bounds := Rect2()
var scenic_verges:Dictionary={}
var scenic_offsets:Dictionary={}
var scenic_stones:Dictionary={}
var _country_stone_mesh:ArrayMesh
var meadow:RefCounted
var meadow_cells:Dictionary={}
var _ready_to_stream := false

func setup(route: Dictionary, terrain_sampler: Callable, existing_roads: Array = [], dem: Dictionary = {}) -> bool:
	if _ready_to_stream: return false
	var samples: Variant = route.get("samples",null)
	if not samples is Array or samples.size()<2: return false
	var input := PackedVector3Array()
	for p in samples:
		if not p is Array or p.size()!=3: return false
		for v in p:
			if not (v is int or v is float) or not is_finite(float(v)): return false
		var v3:=Vector3(p[0],p[2],p[1])
		if input.is_empty() or _xz(v3).distance_to(_xz(input[-1]))>.025: input.append(v3)
	if input.size()<2: return false
	if not dem.is_empty():
		var nx:=int(dem.get("nx",0)); var nz:=int(dem.get("nz",0))
		if nx<2 or nz<2 or float(dem.get("step",0))<=0 or dem.get("h_dm",[]).size()!=nx*nz: return false
		grid_data=dem
		terrain_bounds=Rect2(dem.x0,dem.z0,(nx-1)*float(dem.step),(nz-1)*float(dem.step))
	native_elevation=terrain_sampler
	road_mat.shader=ROAD_SHADER
	post_mesh=_post_source()
	ground_mat.shader=GROUND_SHADER
	var shared_aggregate:Texture2D=preload("res://assets/yozgand_real/road_aggregate.webp")
	road_mat.set_shader_parameter("aggregate_tile",shared_aggregate)
	ground_mat.set_shader_parameter("aggregate_tile",shared_aggregate)
	ground_mat.set_shader_parameter("settlement_cover",preload("res://game/yozgand/settlement_cover.res"))
	ground_mat.set_shader_parameter("frontage_walks",preload("res://game/yozgand/frontage_walks.png"))
	var stone=preload("res://assets/yozgand_real/materials/packed_ground.webp")
	road_mat.set_shader_parameter("actual_aggregate",stone)
	road_mat.set_shader_parameter("road_asphalt_detail",preload("res://assets/yozgand_real/materials/road_asphalt_2k.webp"))
	road_mat.set_shader_parameter("road_gravel_detail",preload("res://assets/yozgand_real/materials/road_gravel_2k.webp"))
	road_mat.set_shader_parameter("road_photo_ready",true)
	ground_mat.set_shader_parameter("actual_aggregate",stone)
	ground_mat.set_shader_parameter("sparse_grass_study",preload("res://assets/yozgand_real/materials/sparse_grass_2k.webp"))
	ground_mat.set_shader_parameter("sparse_grass_ready",true)
	ground_mat.set_shader_parameter("soil_gravel_scan",preload("res://assets/yozgand_real/materials/road_gravel_2k.webp"))
	ground_mat.set_shader_parameter("soil_gravel_ready",true)
	# Shared with the existing outer VisualValley; already exported.
	ground_mat.set_shader_parameter("regional_palette",preload("res://assets/panj_yozgand_real/terrain/valley_color.webp"))
	var raw_dist:=PackedFloat64Array([0.])
	for i in range(1,input.size()):
		raw_dist.append(raw_dist[-1]+_xz(input[i]).distance_to(_xz(input[i-1])))
	if raw_dist[-1]<5.: return false
	for leg in route.get("steps",[]):
		if leg is Dictionary and (str(leg.get("osm_ref",""))=="РБ08"):
			var first_sample:=int(leg.get("start_sample",-1));var last_sample:=int(leg.get("end_sample",-1))
			if first_sample>=0 and last_sample>first_sample and last_sample<raw_dist.size():
				highway_stations=Vector2(raw_dist[first_sample],raw_dist[last_sample])
	# Symmetric 36 m low-pass removes canopy/rooftop-scale DSM noise from the
	# engineered road profile; preserve the real horizontal vertices and bends.
	var h:=PackedFloat64Array()
	for i in input.size():
		var hs:=0.; var wt:=0.
		for d in [-36.,-24.,-12.,0.,12.,24.,36.]:
			var w:=4.-absf(d)/12.
			hs+=_source_y(input,raw_dist,clampf(raw_dist[i]+d,0.,raw_dist[-1]))*w;wt+=w
		h.append(hs/wt)
	# Clamp isolated bad grade changes in the engineered surface, not in the DEM.
	for i in range(1,h.size()):
		var delta:float=(raw_dist[i]-raw_dist[i-1])*.12
		h[i]=clampf(h[i],h[i-1]-delta,h[i-1]+delta)
	for i in range(input.size()-1):
		var ds:=raw_dist[i+1]-raw_dist[i]
		var ct:=maxi(1,ceili(ds/5.))
		for j in ct:
			var t:=float(j)/ct
			_append(input[i].lerp(input[i+1],t),lerpf(h[i],h[i+1],t),raw_dist[i]+ds*t)
	_append(input[-1],h[-1],raw_dist[-1]);length_m=station[-1]
	# This optional art belongs to the exact route/DEM coordinates. Retain
	# original station heights, drivable triangles and all endpoint grades.
	if str(route.get("schema",""))=="OROM.route-geodata.v1" and not grid_data.is_empty() and absf(length_m-float(SCENIC_RECIPE.data.route_length_m))<.04:
		for row:Array in SCENIC_RECIPE.data.relief_grid:
			scenic_offsets[Vector2i(int(row[0]),int(row[1]))]=float(row[2])*.01
		scenic_verges=SCENIC_RECIPE.data.verges
		for row:Array in SCENIC_RECIPE.data.stone_groups:
			var k:=Vector2i(floori(float(row[0])/TILE),floori(float(row[1])/TILE))
			if not scenic_stones.has(k):scenic_stones[k]=[]
			scenic_stones[k].append(row)
		_country_stone_mesh=COUNTRY_STONES.build()
	if frames.size()>=4 and station[-1]-station[-2]<4.:
		var incoming:=(_xz(frames[-2])-_xz(frames[-3])).normalized()
		var turn:=(_xz(frames[-1])-_xz(frames[-2])).normalized()
		terminal_apron=incoming.dot(turn)<-.45
	var first:=0;var start_s:=0.
	var index_old: Dictionary={}
	for r in existing_roads:
		if not r is Dictionary or not r.has("points"): continue
		var line: Array=r.points
		for i in range(line.size()-1):
			var a:=Vector2(line[i][0],line[i][1]);var b:=Vector2(line[i+1][0],line[i+1][1])
			if a.distance_squared_to(b)<.002: continue
			_index(index_old,a,b,[a,b,float(r.get("width_m",4.6))],3.)
	for i in frames.size():
		var p:=_xz(frames[i]);var left:=_xz(frames[maxi(0,i-1)]);var right:=_xz(frames[mini(i+1,frames.size()-1)])
		var ta:=(p-left).normalized() if i>0 else (right-p).normalized()
		var tb:=(right-p).normalized() if i<frames.size()-1 else ta
		if terminal_apron and i==frames.size()-2:tb=ta
		var bisector:=(ta+tb).normalized()
		if bisector.length_squared()<.01: bisector=tb
		var scale:=clampf(1./maxf(.35,bisector.dot(tb)),1.,1.65)
		directions.append(Vector2(-bisector.y,bisector.x)*scale)
		# Game cross section, not surveyed road width. Local roads taper to the trunk.
		var trunk:=0.
		if highway_stations.is_finite():
			trunk=smoothstep(highway_stations.x-12.,highway_stations.x+18.,station[i])*(1.-smoothstep(highway_stations.y-20.,highway_stations.y+12.,station[i]))
		var w:=lerpf(2.85,3.55,trunk)
		if terminal_apron:w=lerpf(w,4.55,smoothstep(length_m-18.,length_m-5.,station[i]))
		widths.append(w)
		if i==frames.size()-1: break
		_index(segments,p,right,i,0.)
		_segment_origins.append(p)
		var step:=right-p
		_segment_steps.append(step)
		_segment_length2.append(step.length_squared())
		var old:=_on_existing(index_old,(p+right)*.5,tb)
		visible_interval.append(0 if old or (terminal_apron and i==frames.size()-2) else 1)
		if old:shared_visual_m+=station[i+1]-station[i]
		max_grade=maxf(max_grade,absf(frames[i+1].y-frames[i].y)/(station[i+1]-station[i]))
		if station[i+1]-start_s>=ROAD_CELL or i==frames.size()-2:
			cell_ranges.append(Vector2i(first,i+1))
			var rect:=Rect2(_xz(frames[first]),Vector2.ZERO)
			for j in range(first,i+2):rect=rect.expand(_xz(frames[j]))
			cell_bounds.append(rect.grow(13.))
			first=i+1;start_s=station[i+1]
	if not scenic_verges.is_empty():
		meadow=COUNTRY_MEADOW.new()
		var idx:=0
		for row:Array in COUNTRY_MEADOW.SOURCE.data.rows:
			var s:float=row[0]
			while idx<cell_ranges.size()-1 and s>=station[cell_ranges[idx].y]:idx+=1
			if not meadow_cells.has(idx):meadow_cells[idx]=[]
			meadow_cells[idx].append(row)
	_ready_to_stream=true
	var roadside: Node3D = ROADSIDE_PROPS.new()
	roadside.name = "RouteRoadsideDetails"
	add_child(roadside)
	if not roadside.setup(self):
		roadside.queue_free()
	return true

func set_meadow_shrub(m:Mesh)->void:
	if meadow!=null:meadow.shrub_mesh=m

func _append(p:Vector3,y:float,s:float)->void:
	var native:=_native(p.x,p.z)
	if is_finite(native): y=native
	else:
		# At the 1920m patch edge, blend to the DSM profile over 45 m instead
		# of introducing a discontinuity between two terrain resolutions.
		var x:=clampf(p.x,-NATIVE_HALF,NATIVE_HALF);var z:=clampf(p.z,-NATIVE_HALF,NATIVE_HALF)
		var edge:=_native(x,z)
		if is_finite(edge):
			var d:=Vector2(p.x-x,p.z-z).length()
			y=lerpf(edge,y,smoothstep(0.,45.,d))
	p.y=y+.11;frames.append(p);station.append(s)

func _source_y(input:PackedVector3Array,s:PackedFloat64Array,r:float)->float:
	var i:=clampi(s.bsearch(r)-1,0,s.size()-2)
	return lerpf(input[i].y,input[i+1].y,(r-s[i])/(s[i+1]-s[i]))

func _xz(v:Vector3)->Vector2: return Vector2(v.x,v.z)
func _key(v:Vector2)->Vector2i: return Vector2i(floori(v.x/BIN),floori(v.y/BIN))
func _index(dict:Dictionary,a:Vector2,b:Vector2,item:Variant,pad:float)->void:
	var lo:=_key(a.min(b)-Vector2.ONE*pad);var hi:=_key(a.max(b)+Vector2.ONE*pad)
	for j in range(lo.y,hi.y+1):
		for i in range(lo.x,hi.x+1):
			var k:=Vector2i(i,j)
			if not dict.has(k):dict[k]=[]
			dict[k].append(item)

func _on_existing(dict:Dictionary,p:Vector2,tangent:Vector2)->bool:
	for r in dict.get(_key(p),[]):
		var a:Vector2=r[0];var b:Vector2=r[1];var d:=b-a
		var t:=clampf((p-a).dot(d)/d.length_squared(),0.,1.)
		if absf(d.normalized().dot(tangent))>.79 and p.distance_to(a+d*t)<minf(3.,float(r[2])*.53):
			return true
	return false

func _native(x:float,z:float)->float:
	if absf(x)>NATIVE_HALF or absf(z)>NATIVE_HALF or not native_elevation.is_valid():return NAN
	return float(native_elevation.call(x,z))

func _query_segments(k:Vector2i)->PackedInt32Array:
	if _query_bins.has(k): return _query_bins[k]
	var seen: Dictionary = {}
	var result:=PackedInt32Array()
	# Match the original row-major order and strict nearest tie break. A
	# segment touching two or more cells is evaluated once, at first sight.
	for j in range(k.y-1,k.y+2):
		for i in range(k.x-1,k.x+2):
			var bin:=Vector2i(i,j)
			if not segments.has(bin):continue
			for q:int in segments[bin]:
				if seen.has(q):continue
				seen[q]=true
				result.append(q)
	# Never retain arbitrary empty/off-map query keys.
	if result.is_empty():return _empty_query
	_query_bins[k]=result
	return result

func _local_segments(p:Vector2)->PackedInt32Array:
	var k:=Vector2i(floori(p.x/NEAR_CELL),floori(p.y/NEAR_CELL))
	if _near_cache.has(k):
		var stored:Variant=_near_cache[k]
		if stored!=null:return stored
	else:
		var initial:=_query_segments(_key(p))
		if initial.size()<12:return initial
		if _near_keys.size()<NEAR_CACHE_LIMIT:
			_near_keys.append(k)
		else:
			_near_cache.erase(_near_keys[_near_cursor]);_near_keys[_near_cursor]=k
			_near_cursor=(_near_cursor+1)%NEAR_CACHE_LIMIT
		_near_cache[k]=null
		return initial
	var base:=_query_segments(_key(p))
	var center:=(Vector2(k)+Vector2(.5,.5))*NEAR_CELL
	var distances:=PackedFloat64Array();distances.resize(base.size())
	var best:=INF
	for i in base.size():
		var q:=base[i];var a:=_segment_origins[q];var d:=_segment_steps[q]
		var t:=clampf((center-a).dot(d)/_segment_length2[q],0.,1.)
		var ds:=center.distance_squared_to(a+d*t)
		distances[i]=ds;best=minf(best,ds)
	# Distance to a finite segment is 1-Lipschitz. Across the cell the best
	# can get R farther while another segment gets R closer. Thus only
	# d(center) > best(center) + 2R can be discarded. 5cm is an extra
	# guard for float32 metres on this 7.2km map. Preserve baseline tie order.
	var limit:=sqrt(best)+NEAR_CELL*sqrt(2.)+.05
	var ids:=PackedInt32Array()
	for i in base.size():
		if distances[i]<=limit*limit:ids.append(base[i])
	_near_cache[k]=ids
	return ids

func nearest(p:Vector2)->Vector3:
	# x=distance along, y=height, z=absolute lateral distance.
	if _ready_to_stream and p.is_finite():
		if p==_near_p0:return _near_r0
		if p==_near_p1:return _near_r1
	var best:=INF;var nearest_q:=-1;var nearest_t:=0.0
	for q in _local_segments(p):
		var a:=_segment_origins[q];var d:=_segment_steps[q]
		var t:=clampf((p-a).dot(d)/_segment_length2[q],0.,1.)
		var ds:=p.distance_squared_to(a+d*t)
		if ds<best:
			best=ds;nearest_q=q;nearest_t=t
	var result:=Vector3.INF
	if nearest_q>=0:
		var q:=nearest_q
		result=Vector3(lerpf(station[q],station[q+1],nearest_t),lerpf(frames[q].y,frames[q+1].y,nearest_t),sqrt(best))
	if _ready_to_stream and p.is_finite():
		_near_p1=_near_p0;_near_r1=_near_r0;_near_p0=p;_near_r0=result
	return result

func contains_position(p:Vector3)->bool:
	return p.is_finite() and _ready_to_stream and nearest(_xz(p)).z<=39.

func point_at(s:float)->Vector3:
	if frames.is_empty():return Vector3.INF
	s=clampf(s,0.,length_m)
	var i:=clampi(station.bsearch(s)-1,0,frames.size()-2)
	return frames[i].lerp(frames[i+1],(s-station[i])/(station[i+1]-station[i]))

func _dem(p:Vector2)->float:
	if grid_data.is_empty():return 0.
	var g:=grid_data;var gx:=clampf((p.x-float(g.x0))/float(g.step),0.,int(g.nx)-1.)
	var gz:=clampf((p.y-float(g.z0))/float(g.step),0.,int(g.nz)-1.)
	var x:=mini(floori(gx),int(g.nx)-2);var z:=mini(floori(gz),int(g.nz)-2);var n:=int(g.nx);var k:=z*n+x
	return .1*lerpf(lerpf(g.h_dm[k],g.h_dm[k+1],gx-x),lerpf(g.h_dm[k+n],g.h_dm[k+n+1],gx-x),gz-z)

func _grid_height(p:Vector2)->float:
	var h_n:=_native(p.x,p.y)
	if is_finite(h_n):return h_n
	var natural:=_dem(p)
	var c:=nearest(p)
	if c.is_finite() and c.z < 49.:
		# Road cut: the broad independent terrain grid cannot poke through
		# the crown. Shoulders are stitched to its actual triangles below.
		natural=lerpf(minf(natural,c.y-1.65),natural,smoothstep(19.,49.,c.z))
	var edge_p:=p.clamp(Vector2.ONE*(-NATIVE_HALF),Vector2.ONE*NATIVE_HALF)
	var d:=p.distance_to(edge_p)
	if d<45.:
		var edge:=_native(edge_p.x,edge_p.y)
		if is_finite(edge):natural=lerpf(edge,natural,smoothstep(0.,45.,d))
	return natural

var height_cache:Dictionary={}
func _cached_grid(ix:int,iz:int)->float:
	var k:=Vector2i(ix,iz)
	if not height_cache.has(k):
		var x:=ix*GRID;var z:=iz*GRID;var y:=_grid_height(Vector2(x,z))
		# Bake only the guarded off-carriageway grid control vertices. This
		# same height cache drives visual terrain, support shapes and placement.
		y+=float(scenic_offsets.get(k,0.0))
		if terrain_modifier.is_valid():
			var modified:=float(terrain_modifier.call(x,z,y))
			if is_finite(modified):y=modified
		height_cache[k]=y
	return height_cache[k]

func base_height(p:Vector2)->float:
	var native:=_native(p.x,p.y)
	if is_finite(native): return native
	var gx:=p.x/GRID;var gz:=p.y/GRID
	var x:=floori(gx);var z:=floori(gz);var u:=gx-x;var v:=gz-z
	var a:=_cached_grid(x,z);var d:=_cached_grid(x+1,z+1)
	if u>=v:return a*(1.-u)+_cached_grid(x+1,z)*(u-v)+d*v
	return a*(1.-v)+_cached_grid(x,z+1)*(v-u)+d*u

func height_at(x:float,z:float)->float:
	if not _ready_to_stream:return NAN
	var c:=nearest(Vector2(x,z))
	if c.is_finite() and c.z<3.5:return c.y
	return base_height(Vector2(x,z))

func _ring(i:int)->PackedVector3Array:
	if _ring_cache.has(i):
		stream_stats.ring_reused+=1
		return _ring_cache[i]
	stream_stats.ring_builds+=1
	var r:=PackedVector3Array();var p:=frames[i];var centre:=_xz(p)
	for j in OFFSETS.size():
		var o:float=OFFSETS[j]
		if j==2:o=-widths[i]
		if j==4:o=widths[i]
		var xz:=centre+directions[i]*o
		var h:=p.y
		var native:=_native(xz.x,xz.y)
		if is_finite(native):h=native+.11
		var a:=absi(j-3)
		match a:
			1:h-=.04
			2:h-=.10
			3:h=base_height(xz)+.022
		r.append(Vector3(xz.x,h,xz.y))
	_ring_cache[i]=r
	return r

func _new_mesh(v:PackedVector3Array,n:PackedVector3Array,uv:PackedVector2Array,colors:PackedColorArray,idx:PackedInt32Array,material:Material)->ArrayMesh:
	var arr:Array=[];arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v;arr[Mesh.ARRAY_NORMAL]=n;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_INDEX]=idx
	if not colors.is_empty():arr[Mesh.ARRAY_COLOR]=colors
	var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr);m.surface_set_material(0,material);return m

func _piece(m:ArrayMesh,label:String)->MeshInstance3D:
	var visual:=MeshInstance3D.new();visual.name=label;visual.mesh=m
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual);return visual

func _solid(n:MeshInstance3D,enabled:bool)->void:
	var body:=n.get_node_or_null("Support") as StaticBody3D
	if not enabled:
		if is_instance_valid(body):
			n.remove_child(body);body.queue_free()
		return
	if is_instance_valid(body) or bool(n.get_meta("NativeSupportOnly",false)):return
	var tri:=n.get_meta(&"RouteSupportShape") as ConcavePolygonShape3D if n.has_meta(&"RouteSupportShape") else null
	if tri!=null:
		stream_stats.support_reused+=1
	else:
		if n.name.begins_with("Road_") and native_elevation.is_valid():
			var arr:=n.mesh.surface_get_arrays(0);var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX];var floor_faces:=PackedVector3Array()
			for i in range(0,idx.size(),3):
				var largest:=0.
				for j in 3:
					var p:=verts[idx[i+j]];largest=maxf(largest,maxf(absf(p.x),absf(p.z)))
				if largest<NATIVE_HALF-62.:continue
				for j in 3:
					var p:=verts[idx[i+j]];var d:=maxf(absf(p.x),absf(p.z))
					if d<NATIVE_HALF:
						var ground:=_native(p.x,p.z)
						if is_finite(ground):p.y=lerpf(ground-.24,p.y,smoothstep(NATIVE_HALF-52.,NATIVE_HALF-3.,d))
					floor_faces.append(p)
			if floor_faces.is_empty():n.set_meta("NativeSupportOnly",true);return
			tri=ConcavePolygonShape3D.new();tri.set_faces(floor_faces)
		else:tri=n.mesh.create_trimesh_shape()
		n.set_meta(&"RouteSupportShape",tri)
		stream_stats.support_builds+=1
	body=StaticBody3D.new();body.name="Support";body.collision_layer=1;body.collision_mask=0
	var shape:=CollisionShape3D.new();tri.backface_collision=true
	shape.shape=tri;body.add_child(shape);n.add_child(body)

func _make_road(idx:int)->MeshInstance3D:
	stream_stats.road_builds+=1
	var interval:=cell_ranges[idx]
	var v:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array();var colors:=PackedColorArray();var ids:=PackedInt32Array()
	for i in range(interval.x,interval.y+1):
		var ring:=_ring(i);var dir:=(frames[mini(i+1,frames.size()-1)]-frames[maxi(i-1,0)]).normalized()
		var suppress_paint := ROADSIDE_PROPS.paint_suppression(station[i])
		for j in ring.size():
			v.append(ring[j])
			var cross:Vector3=ring[mini(j+1,ring.size()-1)]-ring[maxi(j-1,0)]
			var nn:=dir.cross(cross).normalized()
			n.append(nn if nn.y>0. else -nn)
			var o:float=OFFSETS[j]
			if j==2:o=-widths[i]
			elif j==4:o=widths[i]
			uv.append(Vector2(o,station[i]));colors.append(Color(widths[i]/8.,1. if station[i]>highway_stations.x and station[i]<highway_stations.y else 0.,suppress_paint))
		if i==interval.y or visible_interval[i]==0:continue
		for j in range(6):
			var a:=(i-interval.x)*7+j;var b:=a+7
			ids.append_array(PackedInt32Array([a,b,a+1,a+1,b,b+1]))
	# A terminal mapped turn may be shorter than a car length. The last point is
	# inside the intersection, not a second road bending back onto itself. Cover
	# it with one continuous widened deck; route stationing is left untouched.
	if terminal_apron and interval.y==frames.size()-1:
		var i:=frames.size()-2;var start:=(i-interval.x)*7;var after:=v.size()
		var along:=(_xz(frames[i])-_xz(frames[i-1])).normalized()*3.5
		for j in 7:
			var u:=v[start+j]+Vector3(along.x,0.,along.y)
			if j==0 or j==6:u.y=base_height(_xz(u))+.022
			v.append(u);n.append(n[start+j]);colors.append(colors[start+j]);uv.append(uv[start+j]+Vector2(0.,3.5))
		for j in 6:
			var a:=start+j;var b:=after+j
			ids.append_array(PackedInt32Array([a,b,a+1,a+1,b,b+1]))
	if ids.is_empty():return null
	var mesh:=_piece(_new_mesh(v,n,uv,colors,ids,road_mat),"Road_%03d"%idx)
	_add_delimiters(mesh,interval)
	if meadow!=null and meadow_cells.has(idx):meadow.mount(mesh,self,meadow_cells[idx])
	return mesh

func _post_source()->ArrayMesh:
	# Rural road furniture is an authored adaptation, not a source survey.
	# A tapered concrete stake with a charcoal cap and brass reflector strip.
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bands:=[[-.05,.06,Color("#aaa79a")],[.52,.055,Color("#ded9bf")],[.57,.054,Color("#514a39")],[.67,.053,Color("#302e28")],[.714,.051,Color("#cbae76")],[.75,.05,Color("#434037")],[.79,.044,Color("#aea997")]]
	for i in range(bands.size()-1):
		for j in 6:
			var u:=Vector2.from_angle(j*TAU/6.);var v:=Vector2.from_angle((j+1)*TAU/6.)
			var a:=Vector3(u.x*float(bands[i][1]),bands[i][0],u.y*float(bands[i][1]))
			var b:=Vector3(v.x*float(bands[i][1]),bands[i][0],v.y*float(bands[i][1]))
			var c:=Vector3(v.x*float(bands[i+1][1]),bands[i+1][0],v.y*float(bands[i+1][1]))
			var d:=Vector3(u.x*float(bands[i+1][1]),bands[i+1][0],u.y*float(bands[i+1][1]))
			for q in [a,b,c,a,c,d]:
				var paint:Color=bands[i+1][2];paint.a=1.0 if i==3 else 0.0
				s.set_color(paint);s.set_normal(Vector3(u.x+v.x,.05,u.y+v.y).normalized());s.add_vertex(q)
			if i==bands.size()-2:
				for q in [d,c,Vector3(0.,bands[i+1][0],0.)]:
					var paint:Color=bands[i+1][2];paint.a=0.0
					s.set_color(paint);s.set_normal(Vector3.UP);s.add_vertex(q)
	var mat:=ShaderMaterial.new();mat.shader=POST_SHADER;s.set_material(mat);s.index();return s.commit()

func _add_delimiters(parent:MeshInstance3D,interval:Vector2i)->void:
	var tr:Array[Transform3D]=[];var first:=ceili(station[interval.x]/56.);var last:=ceili(station[interval.y]/56.)
	for k in range(first,last):
		var s:=k*56.;var i:=clampi(station.bsearch(s)-1,0,frames.size()-2)
		if widths[i]<3.5 or visible_interval[i]==0 or s<1000.:continue
		var t:float=(s-station[i])/(station[i+1]-station[i])
		for j in [1,5]:
			if ROADSIDE_PROPS.RECIPE.data.signs.any(func(sign: Dictionary) -> bool: return absf(float(sign.station_m)-s)<4.0 and int(sign.direction)==(1 if j==5 else -1)):
				continue
			var p:Vector3=_ring(i)[j].lerp(_ring(i+1)[j],t)
			tr.append(Transform3D(Basis.IDENTITY,p))
	if tr.is_empty():return
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=post_mesh;mm.instance_count=tr.size()
	for i in tr.size():mm.set_instance_transform(i,tr[i])
	var vis:=MultiMeshInstance3D.new();vis.name="EdgeMarkers";vis.multimesh=mm;vis.visibility_range_end=165.;vis.visibility_range_end_margin=12.;vis.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(vis)

func _make_ground(k:Vector2i)->MeshInstance3D:
	stream_stats.field_builds+=1
	var count:=roundi(TILE/GRID);var stride:=count+1
	var v:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array();var ids:=PackedInt32Array()
	# Tile-local one-cell halo holds the exact shared-grid heights. Use
	# Float64 for the differences, as in the original dictionary lookups.
	var halo_stride:=stride+2
	var halo:=PackedFloat64Array()
	halo.resize(halo_stride*halo_stride)
	for rz in halo_stride:
		for rx in halo_stride:
			halo[rz*halo_stride+rx]=_cached_grid(k.x*count+rx-1,k.y*count+rz-1)
	for iz in stride:
		for ix in stride:
			var x:=k.x*count+ix;var z:=k.y*count+iz
			var p:=Vector2(x*GRID,z*GRID);var local:=(iz+1)*halo_stride+ix+1;var y:=halo[local]
			v.append(Vector3(p.x,y,p.y));n.append(Vector3(halo[local-1]-halo[local+1],2.*GRID,halo[local-halo_stride]-halo[local+halo_stride]).normalized());uv.append(p)
			if ix==count or iz==count:continue
			var a:=iz*stride+ix;var b:=a+1;var c:=a+stride;var d:=c+1
			ids.append_array(PackedInt32Array([a,b,d,a,d,c]))
	var land:=_piece(_new_mesh(v,n,uv,PackedColorArray(),ids,ground_mat),"Land_%d_%d"%[k.x,k.y])
	if scenic_stones.has(k):
		COUNTRY_STONES.mount(land,_country_stone_mesh,scenic_stones[k],base_height)
	return land

func _rect_dist(p:Vector2,r:Rect2)->float:return p.distance_to(p.clamp(r.position,r.end))
func _stash(key:Variant,n:Variant,cache:Dictionary,limit:int)->void:
	if not is_instance_valid(n):return
	# Drop physical Support before detaching the chunk. The cached shape
	# resource remains metadata only; no inactive collider can survive.
	_solid(n,false)
	remove_child(n)
	cache[key]=n
	while cache.size()>limit:
		var oldest:Variant=cache.keys()[0]
		var old:Node=cache[oldest]
		cache.erase(oldest);old.free();stream_stats.evictions+=1

func _reuse(key:Variant,cache:Dictionary,stat:String)->MeshInstance3D:
	if not cache.has(key):return null
	var n:=cache[key] as MeshInstance3D
	cache.erase(key)
	add_child(n);stream_stats[stat]+=1
	return n

func _exit_tree()->void:
	# Cached nodes are deliberately not children; explicitly release them.
	# No persistent resource or node crosses between visits.
	for cache in [_road_reuse,_field_reuse]:
		for n:Node in cache.values():
			if is_instance_valid(n):n.free()
		cache.clear()

func set_focus(at:Vector3)->void:
	if not _ready_to_stream or not at.is_finite():return
	if at.distance_squared_to(last_focus)<64.:return
	last_focus=at
	var p:=_xz(at)
	# Retirement before realization avoids a transient doubled working set
	# after a long-distance relocation. Distances and hysteresis unchanged.
	for i:int in roads.keys():
		if _rect_dist(p,cell_bounds[i])>RENDER_RANGE+65.:
			_stash(i,roads[i],_road_reuse,ROAD_REUSE_LIMIT);roads.erase(i)
	for i in cell_ranges.size():
		var d:=_rect_dist(p,cell_bounds[i])
		if d<=RENDER_RANGE:
			if not roads.has(i):
				var road:=_reuse(i,_road_reuse,"road_reused")
				roads[i]=road if road!=null else _make_road(i)
		if roads.has(i):
			var n:Variant=roads[i]
			if is_instance_valid(n):_solid(n,d<=SOLID_RANGE)
	var visited:Dictionary={}
	# Ground tiles are aligned exactly to the 960m native patch and its 30m
	# boundary samples. Never render/collide a second terrain on top of it.
	var k:=Vector2i(floori(p.x/TILE),floori(p.y/TILE));var radius:=ceili(RENDER_RANGE/TILE)
	for j in range(k.y-radius,k.y+radius+1):
		for i in range(k.x-radius,k.x+radius+1):
			if native_elevation.is_valid() and i>=-4 and i<4 and j>=-4 and j<4:continue
			var key:=Vector2i(i,j);var rect:=Rect2(i*TILE,j*TILE,TILE,TILE);var d:=_rect_dist(p,rect)
			if d<=RENDER_RANGE:visited[key]=d
	for key in fields.keys():
		if not visited.has(key):
			_stash(key,fields[key],_field_reuse,FIELD_REUSE_LIMIT);fields.erase(key);field_revision+=1
	for key:Vector2i in visited:
		if not fields.has(key):
			var ground:=_reuse(key,_field_reuse,"field_reused")
			fields[key]=ground if ground!=null else _make_ground(key);field_revision+=1
		_solid(fields[key],float(visited[key])<=SOLID_RANGE)
