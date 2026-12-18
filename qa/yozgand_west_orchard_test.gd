extends SceneTree
func _initialize() -> void:
	test.call_deferred()
func test() -> void:
	var area:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(area)
	await physics_frame
	await physics_frame
	if not area.build_ok:quit(3);return
	# Sample existing marked apron, not a survey of any real-life gate.
	var a:Vector2=Vector2(-152.97,-12.41)
	var dir:Vector2=(Vector2(-152.83,-10.51)-a).normalized()
	var t:=Vector2(dir.y,-dir.x)
	var phys:=root.get_world_3d().direct_space_state
	var bad:=0
	var all:=0
	for lane in 21:
		var lateral:float=lerpf(-1.90,1.90,float(lane)/20.)
		var p0:=a+t*lateral-dir*.91
		var p1:=a+t*lateral+dir*1.12
		for h in [.37,1.02,1.68]:
			var s:=Vector3(p0.x,area.height_local(p0.x,p0.y)+h,p0.y)
			var e:=Vector3(p1.x,area.height_local(p1.x,p1.y)+h,p1.y)
			var ray:=PhysicsRayQueryParameters3D.create(s,e)
			var hit:=phys.intersect_ray(ray)
			bad+=int(not hit.is_empty())
			all+=1
	var grove:Node3D=area.get_node("WesternOrchardAndWindbreak")
	var stock:Node3D=area.get_node("OrchardsCourtyardsAndTreeLines")
	var reserve:=Rect2(-179.0,-41.0,59.0,42.0)
	var estate_checks:=0
	var scene_ground:=0
	for record in grove.placed:
		var p:Vector2=record.point
		var r:float=record.radius
		var y:float=area.height_local(p.x,p.y)
		if not reserve.grow(r+.60).has_point(p) and stock.allowed(p,0 if record.form=="shelter" else 2):estate_checks+=1
		var rq:=PhysicsRayQueryParameters3D.create(Vector3(p.x,y+.5,p.y),Vector3(p.x,y-.5,p.y))
		if not phys.intersect_ray(rq).is_empty():scene_ground+=1
		print("WEST_ORCHARD_STEM ",record)
	print("WEST_ORCHARD_METRICS ",JSON.stringify(grove.stats)," allowed crowns ",estate_checks,"/",grove.placed.size()," grounded roots ",scene_ground,"/",grove.placed.size())
	if grove.placed.size()<6 or estate_checks!=grove.placed.size() or scene_ground!=grove.placed.size():bad+=1
	for thing in grove.get_children():
		if not thing is MultiMeshInstance3D or thing.get_child_count()!=0:bad+=1
	print("WEST_GATE_SWEEP ",all-bad,"/",all," probe span 3.80 m across existing mark")
	quit(0 if bad==0 else 1)
