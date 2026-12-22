extends SceneTree
const ROAD_ID:="osm:377633444:0"
var fail:=0
func _initialize()->void:run.call_deferred()
func verify(ok:bool,why:String)->void:
	if not ok:fail+=1;printerr("NORTH_VERGE_FAIL ",why)

func run()->void:
	var area:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(area);await physics_frame;await physics_frame
	verify(area.build_ok,"actual world build")
	var art:Node3D=area.get_node("RoadsFieldsAndRills")
	var shape:Array=art.get_node("RoadFieldSurface").mesh.surface_get_arrays(0)
	var roads: Array=(load("res://game/yozgand/yozgand.json") as JSON).data.roads.duplicate(true)
	var map:Dictionary=(load("res://game/yozgand/yozgand.json") as JSON).data
	for site in (load("res://game/yozgand/civic.json") as JSON).data:
		roads.append({"id":"service:"+str(site.id),"kind":"footway","width_m":1.7,"points":[site.gate,site.join]})
	var classic:Node3D=load("res://assets/yozgand_real/streets.gd").new()
	classic.build(roads,map.fields,Callable(area.terrain,"height_local"),
		{"north_ditch":map.north_ditch,"north_verge_art":false})
	var before:Array=classic.get_node("RoadFieldSurface").mesh.surface_get_arrays(0)
	var stable:=[Mesh.ARRAY_VERTEX,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_NORMAL]
	var count:=0;var min_out:=INF
	var canonical_idx:=PackedInt32Array()
	var axis:=Vector2(19.6,110.67).normalized();var edge:=Vector2(axis.y,-axis.x)
	var old_index:=PackedInt32Array()
	old_index.resize(shape[Mesh.ARRAY_VERTEX].size());old_index.fill(-1)
	for i in old_index.size():
		if shape[Mesh.ARRAY_TEX_UV2][i].x>1.1:
			var pt:Vector3=shape[Mesh.ARRAY_VERTEX][i]
			min_out=minf(min_out,(Vector2(pt.x,pt.z)-Vector2(31.92,-322.01)).dot(edge))
			continue
		if count>=before[Mesh.ARRAY_VERTEX].size():verify(false,"extra source vertex");break
		for k in stable:verify(shape[k][i].is_equal_approx(before[k][count]) if shape[k][i] is Vector2 or shape[k][i] is Vector3 else shape[k][i]==before[k][count],"indexed pre-existing geometry changed")
		old_index[i]=count;count+=1
	verify(count==before[Mesh.ARRAY_VERTEX].size(),"pre-existing vertex count")
	for i in shape[Mesh.ARRAY_INDEX]:
		if old_index[i]>=0:canonical_idx.append(old_index[i])
	verify(canonical_idx==before[Mesh.ARRAY_INDEX],"pre-existing triangle topology")
	var ver:Dictionary=art.stats.get("north_verge_strip",{})
	verify(ver.get("draw_id")==ROAD_ID and ver.get("side",0.)<0. and absf(ver.get("offset_m",0.)-2.98)<.03,"genuine old north strip id, side and offset")
	verify(classic.stats.surfaces==art.stats.surfaces and art.stats.surfaces==1,"surface draw added")
	verify(min_out>=3.23,"plant envelope touches existing ditch/road")
	var ground:=root.get_world_3d().direct_space_state
	var ray_count:=0
	for m:float in [1.2,3.9,5.4,7.2,8.,10.3,13.6,18.8,24.,29.5,34.0,38.5,44.]:
		for d:float in [-1.4,0.,1.4]:
			var p:=Vector2(31.92,-322.01)+axis*m+edge*d
			var y:float=area.height_local(p.x,p.y)
			var q:=PhysicsRayQueryParameters3D.create(Vector3(p.x,y+.69,p.y),Vector3(p.x,y-.65,p.y))
			var h:=ground.intersect_ray(q)
			verify(not h.is_empty() and str(h.collider.name)=="SoilBody" and h.normal.y>.55,"original northern usable path lost")
			ray_count+=1
	var result={"stable_source_vertices":count,"stable_indices":canonical_idx.size(),
		"minimum_plant_side_distance_m":min_out,"old_rill_outward_edge_m":3.23,"original_road_probes":ray_count,
		"added_collision":0,"surfaces":art.stats.surfaces,"plants":art.stats.north_verge_clumps,
		"added_triangles":art.stats.north_verge_triangles,"old_strip":ver,"fail":fail}
	print("NORTH_VERGE_QA ",JSON.stringify(result))
	classic.free();quit(0 if fail==0 else 1)
