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
	print("WEST_GATE_SWEEP ",all-bad,"/",all," probe span 3.80 m across existing mark")
	quit(0 if bad==0 else 1)
