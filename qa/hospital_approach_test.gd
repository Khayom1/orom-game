extends SceneTree
## Test actual relief strip vertices against the canonical road -> ramp route.
const Rural = preload("res://game/rural_layout.gd")
const Approach = preload("res://game/hospital_approach.gd")
const Forecourt = preload("res://game/hospital_forecourt.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var defn := Rural.CHASHMASOR_HOSPITAL
	var carrier := Node3D.new()
	root.add_child(carrier)
	carrier.position=defn.position
	carrier.rotation.y=defn.yaw
	var route: Array[Vector3]=[defn.road_link,defn.approach_turn,defn.entrance]
	var path := Approach.build(route,carrier,Rural.height)
	carrier.add_child(path)
	var ar := path.mesh.surface_get_arrays(0)
	var pts: PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var error := 0.0
	var min_x := INF
	var max_x := -INF
	var good := pts.size()>700
	for i in pts.size():
		var pt := carrier.to_global(pts[i])
		error=maxf(error,absf(pt.y-Rural.height(pt.x,pt.z)-.021))
		min_x=minf(min_x,pt.x)
		max_x=maxf(max_x,pt.x)
		if not pt.is_finite() or absf(pt.z-1483.0)>2.05: good=false
		if i%3==2 and ((pts[i-1]-pts[i-2]).cross(pts[i]-pts[i-2])).length()<.000008: good=false
	var anchor := defn.position as Vector3
	good=good and error<.0001 and min_x>253.0 and min_x<255.1 and max_x>=279.9 and max_x<=280.12
	var court := Forecourt.build(carrier,Rural.height)
	carrier.add_child(court)
	var pavers := court.get_node("LevelPaving") as MeshInstance3D
	var paving: PackedVector3Array = pavers.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for pt in paving:
		var wp := pavers.to_global(pt)
		good = good and wp.z >= 1482.0 and absf(wp.y-92.036)<.001
	var furniture := court.get_node("ForecourtFurniture") as StaticBody3D
	var clear_m := INF
	for obj in furniture.get_children():
		var collider := obj as CollisionShape3D
		var pos := Vector2(collider.global_position.x,collider.global_position.z)
		var shape := collider.shape as BoxShape3D
		var half := Vector2(shape.size.x,shape.size.z)*.5
		# Village is axis-aligned in this reviewed site; measure the moving
		# capsule's centerline against the exact furniture collision envelope.
		for j in route.size()-1:
			for i in 81:
				var sample := route[j].lerp(route[j+1],float(i)/80.0)
				var delta := (Vector2(sample.x,sample.z)-pos).abs()-half
				clear_m=minf(clear_m,Vector2(maxf(0,delta.x),maxf(0,delta.y)).length())
	good=good and furniture.collision_layer==1 and furniture.get_child_count()==11 and clear_m>.50
	print(JSON.stringify({"hospital":str(anchor),"footpath_vertices":pts.size(),"paving_vertices":paving.size(),"height_error_m":error,"range_x":[min_x,max_x],"furniture_route_clearance_m":clear_m,"pass":good}))
	quit(0 if good else 1)
