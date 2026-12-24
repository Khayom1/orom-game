extends Node3D
## Carriageway, support triangles, silhouettes of private homes, and hydrology are not edited.
## Art is deployed only in audited exposure windows. A/B can restore the stock canopy via context.
const SITES:=preload("res://game/yozgand/corridor_landscape.json")
const FOLIAGE:=preload("res://assets/yozgand_real/foliage.gd")
const CELL:=82.0
const RANGES:=[Vector2(128,365),Vector2(139,385),Vector2(82,0),Vector2(78,0),Vector2(107,0)]
const MAX_RESIDENT:=34
# Only optional detail is streamed by view. Terrain, road support, exterior
# shells and the old far-canopy footprint never participate in this gate.
const VIEW_POLL:=0.10
const VIEW_GRACE_SECONDS:=.85
const LOAD_PER_FRAME:=4
const SAFE_CENTER_M:=95.0
const BOUNDS_RADIUS_M:=68.0 # 82m cell diagonal / 2 + crown/placement margin
const RANGE_PREFETCH_M:=32.0
const VIEW_MARGIN_DEG:=26.0
const STATIC_BOUND_PADDING := .12
var stats:= {}
var resident_cap:=MAX_RESIDENT
var shrub_mesh:Mesh
var spots:= {}
var range_bins:Array=[]
var near_mesh:Array[Mesh]=[]
var far_mesh:Array[Mesh]=[]
var active:Dictionary={}
var _route:Node3D
var _bounds:Rect2
var _last:=Vector3.INF
var _ground_material:ShaderMaterial
var _surface:SurfaceTool
var _coverage:Array=[]
var _cells:Array=[]
var _random:=RandomNumberGenerator.new()
var _view:Vector4=Vector4.ZERO
var _view_clock:=0.0
var _grace_clock:=0.0
var _want:Dictionary={}
var _age:Dictionary={}
var _high:Dictionary={}
var _asked:Array=[]
var _build_frame:=-1
var _budget:=0
var _coarse_built:=0
var _detail_built:=0
var _detail_discarded:=0
var _max_detail_in_frame:=0
# One immutable CPU payload per authored cell/kind for the lifetime of this
# visit. No retained scene nodes or GPU buffers. Height/route layout is static;
# the payload is rebuilt when setup receives a new corridor.
var _instance_payloads: Dictionary = {}
var _instance_height_queries := 0
var _instance_cache_hits := 0

func setup(corridor:Node3D, additional_recipe:Dictionary={}, shared_lod_source:Node3D=null)->void:
	_route=corridor
	_instance_payloads.clear()
	_instance_height_queries = 0
	_instance_cache_hits = 0
	set_process(false)
	var recipe:Dictionary=SITES.data if additional_recipe.is_empty() else additional_recipe
	_coverage=recipe.tree_windows
	var coverage:Dictionary={}
	stats={"selected_stems":0,"ground_clumps":0,"by_window":coverage,"unsafe_runtime_rejections":0,
		"collision_nodes_added":0,"geometry_batches_per_cell_cap":7}
	var counts:=PackedInt32Array([0,0,0,0,0])
	if is_instance_valid(shared_lod_source):
		# Both authored layers use identical high/far art, one copy in VRAM.
		shrub_mesh=shared_lod_source.shrub_mesh
		near_mesh.assign(shared_lod_source.near_mesh)
		far_mesh.assign(shared_lod_source.far_mesh)
		_ground_material=shared_lod_source._ground_material
	else:
		var modeler:Node3D=FOLIAGE.new()
		modeler._make_meshes()
		# Reuse mature canopy art (existing leaf atlas + palette), not a duplicate resource.
		near_mesh.append(modeler._near[2]);near_mesh.append(modeler._near[0])
		# Detached corridor modelers used to silently select the opaque
		# geometric crown LOD. Use the existing baked orthographic leaf
		# portraits on this corridor, including the distant stock groves.
		var silhouette:StandardMaterial3D=modeler._leaf_material.duplicate()
		silhouette.albedo_texture=preload("res://assets/yozgand_real/ultra_tree_silhouettes.res")
		silhouette.alpha_scissor_threshold=.28
		modeler._impostor_material=silhouette
		far_mesh.append(modeler._impostor(2));far_mesh.append(modeler._impostor(0))
		shrub_mesh=modeler._near[4]
		modeler.free()
		_ground_material=ShaderMaterial.new()
		_ground_material.shader=preload("res://assets/yozgand_real/verge_understory.gdshader")
		_ground_material.set_shader_parameter("preserve_verge_distance_fade",false)
		for k in range(2,5):
			near_mesh.append(_ground_clump(k));far_mesh.append(null)
	for row in recipe.records:
		var kind:=int(row[0]);var p:=Vector2(row[1],row[2]);var near:Vector3=corridor.nearest(p)
		if not near.is_finite() or near.z<12.75 or near.z>85.1:
			stats.unsafe_runtime_rejections+=1
			continue
		var cell:=Vector2i(floori(p.x/CELL),floori(p.y/CELL))
		if not spots.has(cell):spots[cell]=[[],[],[],[],[]]
		spots[cell][kind].append(row)
		counts[kind]+=1
		var name_key:String=recipe.windows[int(row[6])].id
		if not coverage.has(name_key):coverage[name_key]=[0,0,0,0,0]
		coverage[name_key][kind]+=1
	for key in spots.keys():
		_cells.append(key)
	stats["possible_cells"]=_cells.size()
	stats["selected_stems"]=counts[0]+counts[1]
	stats["ground_clumps"]=counts[2]+counts[3]+counts[4]
	stats["meshes"]=[_cost(near_mesh[0]),_cost(near_mesh[1]),_cost(near_mesh[2]),_cost(near_mesh[3]),_cost(near_mesh[4]),_cost(far_mesh[0]),_cost(far_mesh[1])]

func replaces_stock(station:float)->bool:
	for r in _coverage:
		if station>=float(r[0]) and station<=float(r[1]):return true
	return false

func set_enabled(enabled:bool,at:Vector3)->void:
	visible=enabled
	if not enabled:_drop_all();set_process(false)
	else:
		_last=Vector3.INF;update_focus(at)

func update_focus(at:Vector3)->void:
	if not visible or not at.is_finite() or at.distance_squared_to(_last)<100.0:return
	_last=at
	set_process(true)
	_refresh_coarse(Vector2(at.x,at.z))
	_plan(_camera_view())
	_pump()

func _process(delta:float)->void:
	if not visible or not _last.is_finite():return
	_view_clock+=delta
	# Render stalls must not use up the warm return grace in a single
	# displayed frame. At healthy rates this is normal process time.
	_grace_clock+=clampf(delta,0.,.05)
	if _view_clock>=VIEW_POLL:
		_view_clock=fmod(_view_clock,VIEW_POLL)
		var view:=_camera_view()
		if view!=_view:_plan(view)
		_collect_expired()
	_pump()

func _camera_view()->Vector4:
	var cam:=get_viewport().get_camera_3d()
	# Unknown, detached, orthographic, top-down and photo views fall back
	# to distance-only (legacy) selection. This favors content over savings.
	if not is_instance_valid(cam) or cam.projection!=Camera3D.PROJECTION_PERSPECTIVE:return Vector4.ZERO
	# The in-game phone lens draws a second World3D view. Its picture may
	# face the other way (selfie); retain stock distance selection for both.
	if cam.name==&"PhoneFocus":return Vector4.ZERO
	var handset:=get_viewport().get_node_or_null("DistrictHandset")
	if is_instance_valid(handset):
		var phone:=handset.get("phone") as Node3D
		if is_instance_valid(phone):
			var lens:=phone.get("camera_viewport") as SubViewport
			if is_instance_valid(lens) and lens.render_target_update_mode!=SubViewport.UPDATE_DISABLED:return Vector4.ZERO
	var view:=cam.get_camera_transform()
	if view.origin.distance_squared_to(_last)>900.:return Vector4.ZERO
	var direction:=Vector2(-view.basis.z.x,-view.basis.z.z)
	if direction.length_squared()<.32:return Vector4.ZERO
	var rect:=get_viewport().get_visible_rect().size
	if rect.x<=0 or rect.y<=0:return Vector4.ZERO
	var hfov:=deg_to_rad(cam.fov)*.5
	if cam.keep_aspect==Camera3D.KEEP_HEIGHT:hfov=atan(tan(hfov)*rect.x/rect.y)
	var origin:=Vector2(view.origin.x,view.origin.z)
	var d:=direction.normalized()
	# Buckets prevent a tiny continuous camera bob from rebuilding work lists.
	# Margin covers the half step in both angle and horizontal position.
	var angle:=snappedf(d.angle(),deg_to_rad(4.))
	var bearing:=Vector2.from_angle(angle)
	# FOV encoded into length; zero only means no trusted view.
	bearing*=hfov+deg_to_rad(VIEW_MARGIN_DEG)
	return Vector4(snappedf(origin.x,4.),snappedf(origin.y,4.),bearing.x,bearing.y)

func _safely_behind(center:Vector2,gap:float,view:Vector4)->bool:
	if gap<SAFE_CENTER_M or view==Vector4.ZERO:return false
	var direction_and_angle:=Vector2(view.z,view.w)
	var delta:=center-Vector2(view.x,view.y)
	var distance:=delta.length()
	if distance<=BOUNDS_RADIUS_M:return false
	var bound_angle:=asin(BOUNDS_RADIUS_M/distance)
	var tolerance:=minf(PI,direction_and_angle.length()+bound_angle)
	return direction_and_angle.normalized().dot(delta/distance)<cos(tolerance)

func _refresh_coarse(work:Vector2)->void:
	for key:Vector2i in active.keys():
		var live:Array=active[key]
		var gap:=_center(key).distance_to(work)
		for typ in 5:
			if live[typ]==null:continue
			if gap>(440.0 if typ<2 else 172.0):
				_drop_detail(Vector3i(key.x,key.y,typ))
				_remove(live[typ]);live[typ]=null
		if live.count(null)==5:active.erase(key)
	var need:Array=[]
	for key:Vector2i in _cells:
		var gap:=_center(key).distance_to(work)
		if gap<420.0 and (not spots[key][0].is_empty() or not spots[key][1].is_empty()):need.append([gap,key])
	need.sort_custom(_closer)
	for option:Array in need:
		var key:Vector2i=option[1]
		if active.size()>=resident_cap and not active.has(key):continue
		var live:Array=_ensure_cell(key)
		for kind in 2:
			if live[kind]!=null or spots[key][kind].is_empty():continue
			live[kind]=_batch(key,kind,spots[key][kind],true)
			_coarse_built+=1

func _plan(view:Vector4)->void:
	_view=view
	var work:=Vector2(_last.x,_last.z)
	var next:Dictionary={}
	var asked:Array=[]
	for key:Vector2i in _cells:
		var gap:=_center(key).distance_to(work)
		if gap>=420. or _safely_behind(_center(key),gap,view):continue
		for kind in 5:
			if spots[key][kind].is_empty():continue
			if kind<2:
				# The old script built near canopy objects all the way to
				# 420m although never drawn there. Preserve exactly that
				# set when the camera is unknown for baseline/A-B use.
				if view!=Vector4.ZERO and gap>RANGES[kind].x+RANGE_PREFETCH_M:continue
				if not active.has(key) or active[key][kind]==null:continue
			elif gap>=154.:continue
			var id:=Vector3i(key.x,key.y,kind)
			next[id]=true
			if not _high.has(id):asked.append([gap,id])
	for id:Vector3i in _high.keys():
		if next.has(id):_age.erase(id)
		elif not _age.has(id):_age[id]=_grace_clock+VIEW_GRACE_SECONDS
	_want=next
	asked.sort_custom(_closer)
	_asked=asked
	_collect_expired()

func _closer(a:Array,b:Array)->bool:return a[0]<b[0]

func _ensure_cell(key:Vector2i)->Array:
	if not active.has(key):active[key]=[null,null,null,null,null]
	return active[key]

func _pump()->void:
	if _asked.is_empty():return
	var frame:=Engine.get_process_frames()
	if frame!=_build_frame:_build_frame=frame;_budget=LOAD_PER_FRAME
	while _budget>0 and not _asked.is_empty():
		var id:Vector3i=_asked.pop_front()[1]
		if _high.has(id) or not _want.has(id):continue
		var key:=Vector2i(id.x,id.y)
		var parent:Node3D
		if id.z<2:
			if not active.has(key) or active[key][id.z]==null:continue
			parent=active[key][id.z]
			var coarse:=parent.get_node("Far") as MultiMeshInstance3D
			var mm:=_cloned_detail(coarse,id.z)
			var vp:=_model(mm,coarse.custom_aabb,RANGES[id.z],false,true)
			vp.name="Near"
			parent.add_child(vp)
			# Coarse is always visible until its full-quality twin exists.
			coarse.visibility_range_begin=RANGES[id.z].x
			_high[id]=vp
		else:
			if active.size()>=resident_cap and not active.has(key):continue
			var cell:=_ensure_cell(key)
			parent=_batch(key,id.z,spots[key][id.z],false)
			cell[id.z]=parent
			_high[id]=parent
		_detail_built+=1
		_budget-=1
		_max_detail_in_frame=maxi(_max_detail_in_frame,LOAD_PER_FRAME-_budget)

func _collect_expired()->void:
	for id:Vector3i in _age.keys():
		if _grace_clock>=float(_age[id]):_drop_detail(id)

func _drop_detail(id:Vector3i)->void:
	_age.erase(id)
	if not _high.has(id):return
	var node:Node3D=_high[id]
	_high.erase(id);_detail_discarded+=1
	if id.z<2:
		var parent:=node.get_parent()
		if parent!=null:
			var far:=parent.get_node_or_null("Far") as MultiMeshInstance3D
			if is_instance_valid(far):far.visibility_range_begin=0.
	elif active.has(Vector2i(id.x,id.y)):
		var live:Array=active[Vector2i(id.x,id.y)]
		live[id.z]=null
		if live.count(null)==5:active.erase(Vector2i(id.x,id.y))
	_remove(node)

func _remove(n:Node)->void:
	if not is_instance_valid(n):return
	if n.get_parent()!=null:n.get_parent().remove_child(n)
	n.queue_free()

func _drop_all()->void:
	for n in get_children():_remove(n)
	active.clear();_high.clear();_age.clear();_want.clear();_asked.clear()

func _center(key:Vector2i)->Vector2:return (Vector2(key)+Vector2.ONE*.5)*CELL

func usage()->Dictionary:
	var batches:=0;var maximum_triangles:=0;var detailed_triangles:=0;var fallback_trees:=0
	for parent in get_children():
		var most:=0
		for node:MultiMeshInstance3D in parent.get_children():
			batches+=1
			var triangles:=node.multimesh.instance_count*_cost(node.multimesh.mesh)
			if node.name!=&"Far":detailed_triangles+=triangles
			elif node.visibility_range_begin==0.:fallback_trees+=node.multimesh.instance_count
			most=maxi(most,triangles)
		maximum_triangles+=most
	return {"active_type_chunks":get_child_count(),"live_batches":batches,
		"upper_bound_simultaneous_triangles_before_frustum":maximum_triangles,
		"near_triangle_capacity":detailed_triangles,"fallback_canopy_instances":fallback_trees,
		"coarse_built":_coarse_built,"detail_built":_detail_built,"detail_discarded":_detail_discarded,
		"resident_near_batches":_high.size(),"max_near_builds_per_process_frame":_max_detail_in_frame}

func _cloned_detail(coarse:MultiMeshInstance3D,kind:int)->MultiMesh:
	var source:=coarse.multimesh
	var out:=MultiMesh.new()
	out.transform_format=MultiMesh.TRANSFORM_3D
	out.use_colors=true
	out.mesh=near_mesh[kind]
	out.instance_count=source.instance_count
	# Keep the original instance setters on every renderer. The near model
	# uses exactly the transforms/colors already sampled for the far model.
	var authored: Dictionary = coarse.get_meta("AuthoredInstances")
	_apply_instance_values(out, authored)
	return out

func _model(mm:MultiMesh,bounds:AABB,ranges:Vector2,coarse:bool,tree:bool)->MultiMeshInstance3D:
	var model:=MultiMeshInstance3D.new()
	model.multimesh=mm
	model.visibility_range_end=ranges.y if coarse else ranges.x
	model.visibility_range_begin_margin=0.
	model.visibility_range_end_margin=0.
	model.custom_aabb=bounds
	model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tree and not coarse else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model

func _instance_payload(cell: Vector2i, k: int, records: Array) -> Dictionary:
	var key := Vector3i(cell.x, cell.y, k)
	if _instance_payloads.has(key):
		_instance_cache_hits += 1
		return _instance_payloads[key]
	var center := _center(cell)
	var low := INF
	var high := -INF
	var transforms: Array[Transform3D] = []
	transforms.resize(records.size())
	var colors := PackedColorArray()
	colors.resize(records.size())
	var a := Color(.88,.89,.81) if k < 2 else Color(.62,.65,.59)
	var b := Color(.97,1.,.99) if k < 2 else Color(1.,.98,.9)
	for i in records.size():
		var row: Array = records[i]
		var p := Vector2(row[1],row[2])
		var y: float = _route.base_height(p) - .035
		low = minf(low, y)
		high = maxf(high, y)
		var s := float(row[3]) * .01
		var q := float(row[5]) / 16.0
		var sy := s * (.84 + q * .34)
		var xz := p - center
		var basis := Basis(Vector3.UP, float(row[4]) * .01).scaled_local(Vector3(s, sy, s))
		transforms[i] = Transform3D(basis, Vector3(xz.x,y,xz.y))
		colors[i] = a.lerp(b, q)
	_instance_height_queries += records.size()
	var bounds := AABB(Vector3(-CELL*.5-6,low-1,-CELL*.5-6),Vector3(CELL+12,high-low+15,CELL+12))
	var draw_bounds := _static_vegetation_bounds(k,transforms,bounds)
	var result := {"transforms":transforms,"colors":colors,"bounds":bounds,"draw_bounds":draw_bounds}
	_instance_payloads[key]=result
	return result

func _static_vegetation_bounds(k: int, transforms: Array[Transform3D], original: AABB) -> AABB:
	# The same clipped world box is used for both near tree geometry and the
	# crossed distant canopy. These authored trees have static transforms.
	# Its padded envelope includes both poses and all wind displacement (<=
	# 0.036 world metres). Godot culls camera and directional shadow volumes
	# independently; leaving a batch out of one never disables the other.
	if transforms.is_empty(): return original
	var geometry := near_mesh[k].get_aabb()
	if k<2: geometry = geometry.merge(far_mesh[k].get_aabb())
	var occupied := transforms[0] * geometry
	for i in range(1,transforms.size()):
		occupied = occupied.merge(transforms[i] * geometry)
	occupied = occupied.grow(STATIC_BOUND_PADDING)
	# The Godot visibility range is measured from the AABB centre. Keep the
	# old X/Z centre and original Y interval exactly. Half-metre round-up
	# preserves the centre even after the integer cell pivot is applied.
	if not original.encloses(occupied): return original
	var mid := original.get_center()
	var rx := ceilf(2. * maxf(absf(occupied.position.x-mid.x), absf(occupied.end.x-mid.x))) * .5
	var rz := ceilf(2. * maxf(absf(occupied.position.z-mid.z), absf(occupied.end.z-mid.z))) * .5
	var fitted := AABB(Vector3(mid.x-rx,original.position.y,mid.z-rz),Vector3(rx*2.,original.size.y,rz*2.))
	if not original.encloses(fitted) or not fitted.encloses(occupied) or fitted.get_center() != mid:
		return original
	return fitted

func _apply_instance_values(mm: MultiMesh, authored: Dictionary) -> void:
	for i in mm.instance_count:
		mm.set_instance_transform(i, authored.transforms[i])
		mm.set_instance_color(i, authored.colors[i])

func _batch(cell:Vector2i,k:int,records:Array,coarse:bool)->Node3D:
	var sector:=Node3D.new()
	sector.name="%s_%d_%d"%[SITES.data.types[k],cell.x,cell.y]
	var center:=_center(cell)
	sector.position=Vector3(center.x,0,center.y)
	add_child(sector)
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=far_mesh[k] if coarse else near_mesh[k]
	mm.instance_count=records.size()
	var authored:=_instance_payload(cell,k,records)
	_apply_instance_values(mm,authored)
	var model:=_model(mm,authored.draw_bounds,RANGES[k],coarse,false)
	model.name="Far" if coarse else "Understory"
	if coarse:model.set_meta("AuthoredInstances",authored)
	sector.add_child(model)
	return sector

func _cost(mesh:Mesh)->int:
	var n:=0
	if mesh==null:return n
	for i in mesh.get_surface_count():
		var indexed:int=mesh.surface_get_array_index_len(i)
		n+=floori(float(indexed if indexed>0 else mesh.surface_get_array_len(i))/3.0)
	return n

func _paint(a:Vector3,b:Vector3,c:Vector3,low:Color,mid:Color,high:Color)->void:
	var n:Vector3=(c-a).cross(b-a).normalized()
	_surface.set_normal(n)
	_surface.set_color(low);_surface.add_vertex(a)
	_surface.set_color(mid);_surface.add_vertex(b)
	_surface.set_color(high);_surface.add_vertex(c)

func _blade(p:Vector3,dir:Vector3,h:float,w:float,bend:float,color:Color,head:bool)->void:
	var normal:=Vector3(-dir.z,0,dir.x)
	var lower:=color.darkened(.46);var middle:=color.darkened(.15)
	var a:=p+normal*w;var b:=p-normal*w
	var c:=p+Vector3.UP*h*.62+dir*bend*.28
	var d:=c+normal*w*.55;var e:=c-normal*w*.55
	var tip:=p+Vector3.UP*h+dir*bend
	_paint(a,b,e,lower,lower,middle);_paint(a,e,d,lower,middle,middle)
	_paint(d,e,tip,middle,middle,color)
	if head:
		var rootpoint:=tip-Vector3.UP*.10-dir*.02
		for j in 2:
			var axis:=normal if j==0 else dir
			_paint(rootpoint+axis*.026,rootpoint-axis*.026,tip+Vector3.UP*.085,color,color,color.lightened(.17))

func _ground_clump(k:int)->ArrayMesh:
	_surface=SurfaceTool.new();_surface.begin(Mesh.PRIMITIVE_TRIANGLES);_surface.set_material(_ground_material)
	_random.seed=21492+k*79
	var nr:=10 if k==4 else 7
	for j in nr:
		var angle:=_random.randf()*TAU
		var stem:=Vector3(cos(angle),0,sin(angle))
		var p:=stem*_random.randf_range(.05,.32)
		var color:=Color("#a99460").lerp(Color("#d3be8c"),_random.randf()) if k!=3 else Color("#597448").lerp(Color("#a8a062"),_random.randf())
		if k==4:
			_blade(p,stem,_random.randf_range(.23,.51),.023,_random.randf_range(.09,.19),color,j%3==1)
			continue
		var h:=_random.randf_range(.35,.73) if k==2 else _random.randf_range(.29,.54)
		_blade(p,stem,h,_random.randf_range(.024,.043),_random.randf_range(.10,.27),color,k==2 and j%3==0)
	_surface.index()
	return _surface.commit()
