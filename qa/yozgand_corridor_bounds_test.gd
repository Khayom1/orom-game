extends SceneTree
## The untouched geometric data plus conservative per-view precision bounds.
const World = preload("res://game/yozgand/yozgand_real.tscn")
var good := 0
var bad := 0

func _initialize() -> void:
	_run.call_deferred()

func test(ok: bool, msg: String) -> void:
	if ok: good += 1
	else: bad += 1; printerr("CORRIDOR_BOUNDS_FAIL ",msg)

func overlaps(box: AABB, planes: Array[Plane]) -> bool:
	# The Godot camera frustum uses outward-facing normals.
	for p in planes:
		var nearest := box.position
		if p.normal.x < 0.: nearest.x = box.end.x
		if p.normal.y < 0.: nearest.y = box.end.y
		if p.normal.z < 0.: nearest.z = box.end.z
		if p.distance_to(nearest) > 0.001: return false
	return true

func _run() -> void:
	var world := World.instantiate() as Node3D
	root.add_child(world)
	var layers:Array=[world.route_context.landscape,world.route_context.country_verges]
	var route:Node3D = world.corridor
	var batches: Array[Dictionary] = []
	var tightened := 0
	var shapes := 0
	var tree_shapes:=0
	var tightened_trees:=0
	for layer:Node3D in layers:
		for cell:Vector2i in layer.spots:
			for kind in 5:
				var rows: Array = layer.spots[cell][kind]
				if rows.is_empty(): continue
				var p: Dictionary = layer._instance_payload(cell,kind,rows)
				var old: AABB = p.bounds
				var new: AABB = p.draw_bounds
				test(old.encloses(new) and old.get_center()==new.get_center(), "frustum data fits and visibility centre exactly preserved")
				var covered := true
				var mesh: AABB = layer.near_mesh[kind].get_aabb()
				if kind<2: mesh=mesh.merge(layer.far_mesh[kind].get_aabb())
				for t:Transform3D in p.transforms:
					if (kind>=2 or old!=new) and not new.encloses((t*mesh).grow(layer.STATIC_BOUND_PADDING)): covered=false
					shapes+=1
				test(covered,"all exact authored clump vertices conservatively covered")
				var center:Vector2=layer._center(cell)
				var move:=Vector3(center.x,0.,center.y)
				var world_pivot: Transform3D = layer.global_transform * Transform3D(Basis.IDENTITY,move)
				test((world_pivot*old).get_center()==(world_pivot*new).get_center(),"same world distance origin")
				batches.append({"old":AABB(old.position+move,old.size),"new":AABB(new.position+move,new.size),"max":layer.RANGES[kind].y if kind<2 else layer.RANGES[kind].x,"count":rows.size(),"tree":kind<2})
				if old.size!=new.size:
					tightened+=1
					if kind<2:tightened_trees+=1
				if kind<2:tree_shapes+=rows.size()
	var cam:=Camera3D.new()
	root.add_child(cam)
	cam.current=true
	cam.fov=65.
	var queries:=0
	var old_count:=0
	var new_count:=0
	var old_instances:=0
	var new_instances:=0
	var tree_before:=0;var tree_after:=0;var tree_old_instances:=0;var tree_new_instances:=0
	var closer_rejects:=0
	var lost:=0
	for station:float in [1825.,2138.,3794.,4160.,4257.,4282.,4671.,5429.,5498.]:
		var pt:Vector3=route.point_at(station)
		cam.global_position=pt + Vector3.UP*2.0
		for bearing in 24:
			cam.rotation=Vector3(-.1,TAU*bearing/24.,0.)
			var planes:=cam.get_frustum()
			# Probe each legitimate camera individually, including reverse/side views.
			queries+=1
			for row in batches:
				var o: AABB=row.old
				var n: AABB=row.new
				if o.get_center().distance_to(cam.global_position) >= float(row.max): continue
				var prev := overlaps(o,planes)
				var next := overlaps(n,planes)
				if next and not prev:lost+=1
				if prev and not next:closer_rejects+=1
				if row.tree:
					if prev:tree_before+=1;tree_old_instances+=row.count
					if next:tree_after+=1;tree_new_instances+=row.count
				if prev:old_count+=1;old_instances+=row.count
				if next:new_count+=1;new_instances+=row.count
	test(tree_shapes==281 and tightened_trees>30 and tree_after<tree_before,"both source layers include all 281 tree stems and genuine fitted bounds")
	test(tightened>10 and shapes>500,"real authored batches allow narrower bounds")
	test(lost==0 and closer_rejects>4 and new_instances<old_instances,"native camera frusta reject extra empty coverage, never admit additional groups")
	print("CORRIDOR_BOUNDS_PROOF ",good,"/",good+bad," tree_instances=",tree_shapes," tree_bounds_tightened=",tightened_trees," tree_candidates=",tree_before,"->",tree_after," tree_instance_candidates=",tree_old_instances,"->",tree_new_instances," static_instances=",shapes," model_bounds=",batches.size()," tightened=",tightened," viewpoints=",queries," batch_candidates=",old_count,"->",new_count," instance_candidates=",old_instances,"->",new_instances," false_positive_batches=",closer_rejects)
	quit(1 if bad else 0)
