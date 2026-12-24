extends SceneTree
var yes:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
	if ok:yes+=1
	else:
		bad+=1
		if bad<=20:printerr("HIGHWAY LIGHT FAIL ",msg)
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var area:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(area)
	var light:Node3D=area.highway_lights
	if not area.build_ok or light==null:
		printerr("No actual route lamps");quit(1);return
	var route:Node3D=area.corridor
	print("HIGHWAY LIGHT INVENTORY ",light.stats)
	ck(light.placements.size()>=145,"continuous roadside system")
	print("HIGHWAY SECTION ",route.highway_stations," first/last ",light.placements[0].s," ",light.placements[-1].s)
	for i in range(1,light.placements.size()):
		var gap:float=light.placements[i].s-light.placements[i-1].s
		if gap>85.:print("LAMP GAP ",light.placements[i-1].s," -> ",light.placements[i].s)
	var combined:Array[float]=[]
	for p:Dictionary in light.placements:combined.append(float(p.s))
	var stock:=area.get_node("SettlementStreetLanterns")
	for p:Dictionary in stock.admitted:
		var at:Vector3=p.world.origin
		var ne:Vector3=route.nearest(Vector2(at.x,at.z))
		if ne.z<18.:combined.append(ne.x)
	combined.sort()
	var maxgap:=0.
	for i in range(1,combined.size()):
		if combined[i]>route.highway_stations.x and combined[i-1]<route.highway_stations.y:maxgap=maxf(maxgap,minf(combined[i],route.highway_stations.y)-maxf(combined[i-1],route.highway_stations.x))
	print("HIGHWAY combined maximum gap ",maxgap)
	ck(maxgap<140.,"highway lighting coverage")
	ck(not light._lens.emission_enabled and light._night.is_empty(),"17:00 physically unlit")
	ck(light._triangles(light._meshes[0])==5088 and light._triangles(light._meshes[1])==192,"original full source geometry")
	for mesh:Mesh in light._meshes:
		var native_lod:Variant=mesh.get("_surfaces")
		print("LAMP SOURCE LOD ",native_lod[0].get("lods",[]).size() if native_lod is Array else "native generated")
	var low:=INF
	var n:=0
	var ground:=0.
	for row:Dictionary in light.placements:
		var tf:Transform3D=row.pose
		var pt:=tf.origin
		var near:Vector3=route.nearest(Vector2(pt.x,pt.z))
		var i:=clampi(route.station.bsearch(row.s)-1,0,route.frames.size()-2)
		low=minf(low,near.z-route.widths[i])
		ck(near.z>float(route.widths[i])+1.3,"shaft clear of carriageway")
		ck(light._road_clear(pt),"all local mapped streets clear")
		ck(light._empty_box(tf*light._bounds),"no crown/support/building/conductor overlap")
		var c:Vector3=route.point_at(row.s)
		ck(tf.basis.z.dot(Vector3(c.x-pt.x,0.,c.z-pt.z).normalized())>.999,"arm faces road")
		if n%8==0:
			area.set_visit_focus(pt)
			await physics_frame;await physics_frame
			var space:=root.world_3d.direct_space_state
			var r:=PhysicsRayQueryParameters3D.create(pt+Vector3(.3,1.,0.),pt-Vector3(.3,-1.,0.),1)
			var hit:=space.intersect_ray(r)
			ck(not hit.is_empty() and hit.collider.name=="HighwayLanternPhysicalStems","real lamp lower contact")
			var q:=PhysicsRayQueryParameters3D.create(pt+Vector3(.45,3.,0.),pt+Vector3(.45,-3.,0.),1)
			var down:=space.intersect_ray(q)
			ck(not down.is_empty(),"ground supports streetlight")
			if not down.is_empty():ground=maxf(ground,absf(down.position.y-pt.y))
		n+=1
	ck(ground<.65,"ground match")
	var focus:Vector3=light.placements[int(n/2)].pose.origin
	light.update_focus(focus);light.set_lighting_mode(2)
	ck(light._lens.emission_enabled and light._night.size()>0 and light._night.size()<=3,"real night only")
	for l:SpotLight3D in light._night:ck(l.visible and not l.shadow_enabled and l.global_position.distance_to(focus)<90.,"bounded actual night pool")
	light.set_lighting_mode(0)
	ck(light._night.is_empty() and not light._lens.emission_enabled,"night emitters removed on return to daytime")
	print("HIGHWAY_LIGHT_QA ",yes,"/",yes+bad," road clearance=",low," max ground delta=",ground," native model=",light._bounds)
	area.queue_free();await process_frame;quit(1 if bad else 0)
