extends Node3D
## Carriageway, support triangles, silhouettes of private homes, and hydrology are not edited.
## Art is deployed only in audited exposure windows. A/B can restore the stock canopy via context.
const SITES:=preload("res://game/yozgand/corridor_landscape.json")
const FOLIAGE:=preload("res://assets/yozgand_real/foliage.gd")
const CELL:=82.0
const RANGES:=[Vector2(128,365),Vector2(139,385),Vector2(82,0),Vector2(78,0),Vector2(107,0)]
const MAX_RESIDENT:=34
var stats:= {}
var spots:= {}
var range_bins:Array=[]
var near_mesh:Array[Mesh]=[]
var far_mesh:Array[Mesh]=[]
var active:Dictionary={}
var _route:Node3D
var _bounds:Rect2
var _last:=Vector3.INF
var _ground_material:StandardMaterial3D
var _surface:SurfaceTool
var _coverage:Array=[]
var _cells:Array=[]
var _random:=RandomNumberGenerator.new()

func setup(corridor:Node3D)->void:
	_route=corridor
	var recipe:Dictionary=SITES.data
	_coverage=recipe.tree_windows
	var coverage:Dictionary={}
	stats={"selected_stems":0,"ground_clumps":0,"by_window":coverage,"unsafe_runtime_rejections":0,
		"collision_nodes_added":0,"geometry_batches_per_cell_cap":7}
	var counts:=PackedInt32Array([0,0,0,0,0])
	var modeler:Node3D=FOLIAGE.new()
	modeler._make_meshes()
	# Reuse mature canopy art (existing leaf atlas + palette), not a duplicate resource.
	near_mesh.append(modeler._near[2]);near_mesh.append(modeler._near[0])
	far_mesh.append(modeler._far[2]);far_mesh.append(modeler._far[0])
	modeler.free()
	_ground_material=StandardMaterial3D.new();_ground_material.vertex_color_use_as_albedo=true
	_ground_material.vertex_color_is_srgb=true;_ground_material.roughness=.96
	_ground_material.cull_mode=BaseMaterial3D.CULL_DISABLED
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
	if not enabled:_drop_all()
	else:
		_last=Vector3.INF;update_focus(at)

func update_focus(at:Vector3)->void:
	if not visible or not at.is_finite() or at.distance_squared_to(_last)<10.0*10.0:return
	_last=at
	var work:=Vector2(at.x,at.z);var need:Array=[]
	for key in active.keys():
		var live:Array=active[key]
		for typ in live.size():
			if live[typ]==null:continue
			var gap:=_center(key).distance_to(work)
			if gap>(440.0 if typ<2 else 172.0):
				var node:Node3D=live[typ]
				remove_child(node);node.queue_free();live[typ]=null
		if live.count(null)==5:active.erase(key)
	for key in _cells:
		var gap:=_center(key).distance_to(work)
		if gap<420.0:need.append([gap,key])
	need.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0])
	for option in need:
		if active.size()>=MAX_RESIDENT and not active.has(option[1]):continue
		var key:Vector2i=option[1];var gap:float=option[0]
		if not active.has(key):active[key]=[null,null,null,null,null]
		var live:Array=active[key]
		for kind in 5:
			if live[kind]==null and not spots[key][kind].is_empty() and (kind<2 or gap<154.0):
				live[kind]=_batch(key,kind,spots[key][kind])
		if live.count(null)==5:active.erase(key)

func _drop_all()->void:
	for n in get_children():remove_child(n);n.queue_free()
	active.clear()

func _center(key:Vector2i)->Vector2:return (Vector2(key)+Vector2.ONE*.5)*CELL

func usage()->Dictionary:
	var batches:=0;var maximum_triangles:=0
	for parent in get_children():
		var most:=0
		for node in parent.get_children():
			var m:MultiMeshInstance3D=node
			batches+=1
			most=maxi(most,m.multimesh.instance_count*_cost(m.multimesh.mesh))
		maximum_triangles+=most
	return {"active_type_chunks":get_child_count(),"live_batches":batches,
		"upper_bound_simultaneous_triangles_before_frustum":maximum_triangles}

func _batch(cell:Vector2i,k:int,records:Array)->Node3D:
	var sector:=Node3D.new()
	sector.name="%s_%d_%d"%[SITES.data.types[k],cell.x,cell.y]
	var center:=_center(cell)
	sector.position=Vector3(center.x,0,center.y)
	add_child(sector)
	var transforms:Array[Transform3D]=[]
	var tint:=PackedColorArray()
	var low:=INF;var high:=-INF
	for row in records:
		var p:=Vector2(row[1],row[2])
		var y:float=_route.base_height(p)-.035
		low=minf(low,y);high=maxf(high,y)
		var s:=float(row[3])*.01;var q:=float(row[5])/16.0
		var sy:=s*(.84+q*.34)
		var xz:=p-center
		var tr:=Transform3D(Basis(Vector3.UP,float(row[4])*.01).scaled_local(Vector3(s,sy,s)),Vector3(xz.x,y,xz.y))
		transforms.append(tr)
		var a:=Color(.88,.89,.81) if k<2 else Color(.62,.65,.59)
		var b:=Color(.97,1.,.99) if k<2 else Color(1.,.98,.9)
		tint.append(a.lerp(b,q))
	for lod in (2 if k<2 else 1):
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
		mm.mesh=near_mesh[k] if lod==0 else far_mesh[k];mm.instance_count=transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i,transforms[i]);mm.set_instance_color(i,tint[i])
		var model:=MultiMeshInstance3D.new();model.multimesh=mm
		var range_pair:Vector2=RANGES[k]
		model.visibility_range_begin=range_pair.x if lod!=0 else 0.
		model.visibility_range_end=range_pair.y if lod!=0 else range_pair.x
		model.visibility_range_begin_margin=0.
		model.visibility_range_end_margin=0.
		model.custom_aabb=AABB(Vector3(-CELL*.5-6,low-1,-CELL*.5-6),Vector3(CELL+12,high-low+15,CELL+12))
		model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod==0 and k<2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
