extends SceneTree
## Running with -- --eco-high also verifies that this art is absent outside Ultra.
func _initialize()->void:run.call_deferred()
var failures:=0
func check(ok:bool,reason:String)->void:
	if not ok:
		failures+=1
		printerr("ECOLOGY_FAIL ",reason)
func xz(p:Variant)->Vector2:return Vector2(p[0],p[1])
func dist(p:Vector2,a:Vector2,b:Vector2)->float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)) if a!=b else p.distance_to(a)
func run()->void:
	var ultra:=not OS.get_cmdline_user_args().has("--eco-high")
	root.set_meta(&"orom_ultra",ultra)
	var area:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(area);await physics_frame;await physics_frame
	var bank:=area.get_node_or_null("LaneUnderstory/ProtectedWallHerbs")
	check(bool(area.build_ok),"actual world ready")
	check(is_instance_valid(bank)==ultra,"only Ultra constructs banks")
	if ultra and is_instance_valid(bank):
		var flora:=area.get_node("OrchardsCourtyardsAndTreeLines")
		var frontage:Dictionary=(load("res://game/yozgand/frontages.json") as JSON).data
		var data:Dictionary=(load("res://game/yozgand/yozgand.json") as JSON).data
		var species:Dictionary={};var gates:=INF;var water:=INF;var walls:Dictionary={}
		for sample:Array in bank.roots:
			var p:Vector3=sample[0];var q:=Vector2(p.x,p.z)
			check(flora.allowed(q,3),"protected house/lot/public road clearance")
			check(absf(area.height_local(q.x,q.y)-p.y)<.008,"root planted at terrain")
			species[int(sample[1])]=1+int(species.get(int(sample[1]),0))
			for g:Dictionary in frontage.gate_aprons:
				gates=minf(gates,dist(q,xz(g.points[0]),xz(g.points[1])))
			for j in range(1,data.north_ditch.size()):
				water=minf(water,dist(q,xz(data.north_ditch[j-1]),xz(data.north_ditch[j])))
			var near:=99.;var nearest_wall:Dictionary={}
			for b:Dictionary in frontage.borders:
				var x:=dist(q,xz(b.points[0]),xz(b.points[1]))
				if x<near:near=x;nearest_wall=b
			check(near>=.49 and near<=.67,"bounded toe/root offset")
			walls[str(nearest_wall.points)]=true
		check(bank.roots.size()>=50 and bank.roots.size()<=240,"bounded spread")
		check(walls.size()>=25 and species.size()==3,"more than two walls, three growth forms")
		check(gates>=2.0999 and water>=1.9999,"gate aprons and existing drain")
		check(bank.find_children("*","CollisionObject3D",true,false).is_empty(),"no blocking body")
		var tris:=0
		for m:MeshInstance3D in bank.get_children():
			check(m.mesh.get_surface_count()==1 and m.visibility_range_end<=54.0,"single near-only opaque cell")
			check(m.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"no added shadow pass")
			tris+=int(m.mesh.surface_get_array_index_len(0)/3)
		check(tris==bank.triangles and tris<28000,"bounded accounted topology")
		print("ECOLOGY_QA ",JSON.stringify({"roots":bank.roots.size(),"walls":walls.size(),"forms":species,"cells":bank.get_child_count(),"triangles":tris,"minimum_gate_centerline_m":gates,"minimum_ditch_centerline_m":water,"failures":failures}))
	else:print("ECOLOGY_HIGH_BASELINE ",failures)
	area.queue_free();await process_frame;await process_frame;quit(0 if failures==0 else 1)
