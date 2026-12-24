extends SceneTree
var yes:=0
var bad:=0
func check(ok:bool, why:String)->void:
	if ok:yes+=1
	else:
		bad+=1
		if bad<=15:printerr("POWERLINE FAIL ",why)
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var area:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(area)
	var route:Node3D=area.corridor
	var line:Node3D=route.get_node_or_null("RouteDistributionLine") if route else null
	if not area.build_ok or not line or line.placements.size()<120:
		printerr("Actual visit failed or line not mounted");quit(1);return
	var min_side:=INF;var min_span_height:=INF;var cabinets:=0
	var quarters:=[0,0,0,0];var colliders:=0
	for chunk:Node3D in line.get_children():
		var b:=chunk.get_node("ConcreteVergePosts") as StaticBody3D
		colliders+=b.get_shape_owners().size()
		for child in chunk.get_children():
			if child is MultiMeshInstance3D:
				check(child.multimesh!=null and child.multimesh.mesh.get_surface_count()==1,"one-surface batch")
	for po:Dictionary in line.placements:
		var pt:Vector3=po.p;var n:Vector3=route.nearest(Vector2(pt.x,pt.z))
		min_side=minf(min_side,n.z)
		check(n.is_finite() and n.z>=6.7 and n.z<13.1,"verge station %.1f side %.1f"%[po.s,n.z])
		check(pt.is_finite(),"finite footing")
		quarters[clampi(int(po.s/(route.length_m*.25)),0,3)]+=1
		if po.cabinet:cabinets+=1
	for j in quarters:check(j>=20,"a whole route quarter lacks supports")
	check(colliders==line.placements.size(),"one contact per actual post")
	check(line.spans.size()>350 and line.spans.size()%3==0,"three conductors per span")
	for span:Dictionary in line.spans:
		for j in range(17):
			var t:=float(j)/16.;var p:Vector3=span.a.lerp(span.b,t)-Vector3.UP*(4.*span.sag*t*(1.-t))
			var near:Vector3=route.nearest(Vector2(p.x,p.z))
			var bank:=float(route.height_at(p.x,p.z))
			var above:=p.y-maxf(bank,near.y if near.z<12.5 else bank)
			min_span_height=minf(min_span_height,above)
			check(above>=5.3,"wire near station %.1f clearance %.2f"%[near.x,above])
	var rays:=0;var worst_base:=0.
	for ix in range(0,line.placements.size(),5):
		var row:Dictionary=line.placements[ix];var p:Vector3=row.p
		area.set_visit_focus(p)
		await physics_frame;await physics_frame
		var a:=p+Vector3(.6,3.,0);var b:=p+Vector3(.6,-3.,0)
		var sp:=root.get_world_3d().direct_space_state
		var hit:=sp.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))
		check(not hit.is_empty(),"solid verge next to base "+str(row.s))
		if not hit.is_empty():worst_base=maxf(worst_base,absf(hit.position.y-p.y))
		var q:=PhysicsRayQueryParameters3D.create(p+Vector3(.6,1.1,0),p+Vector3(-.6,1.1,0),1)
		hit=sp.intersect_ray(q)
		check(not hit.is_empty() and hit.collider.name=="ConcreteVergePosts","real stem hit "+str(row.s));rays+=1
	check(worst_base<.85,"anchoring on loaded terrain")
	print("ROUTE_POWERLINE ",line.stats," quarters=",quarters," transformer poles=",cabinets," min_verge_m=",min_side," min_wire_clearance_m=",min_span_height," rays=",rays," max_ground_delta_0.6m=",worst_base," checks=",yes,"/",yes+bad)
	area.queue_free();await process_frame;quit(0 if not bad else 1)
