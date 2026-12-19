extends SceneTree
## Single-site seating/boarding path. Works against either compiled preview closure.
## The stock Solo full-game captures exercise the separately placed civic instance.

func _initialize()->void:
	check_bus.call_deferred()

func check_bus()->void:
	var bus:Node3D=load("res://assets/panj_yozgand/bus/bus.tscn").instantiate()
	root.add_child(bus)
	await physics_frame
	await physics_frame
	var active:=0
	for n:CollisionShape3D in bus.find_children("*","CollisionShape3D",true,false):
		if n.shape and not n.disabled:active+=1
	var render_meshes:=bus.find_children("*","MeshInstance3D",true,false)
	var surfaces:=0
	for n:MeshInstance3D in render_meshes:surfaces+=n.mesh.get_surface_count()
	var space:=bus.get_world_3d().direct_space_state
	var visitor:=CapsuleShape3D.new()
	visitor.radius=.35
	visitor.height=1.75
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=visitor
	var stops:PackedVector2Array=[Vector2(-34.6,6),Vector2(-36.2,7.5),Vector2(-40.74,7.9),Vector2(-44,7.9),Vector2(-51,7),Vector2(-51,8.95)]
	var count:=0
	var failures:=PackedStringArray()
	for i in stops.size()-1:
		var a:=stops[i]
		var b:=stops[i+1]
		var n:=ceili(a.distance_to(b)/.25)
		for j in n+1:
			var p:=a.lerp(b,float(j)/n)
			var step:=Vector3(p.x,0,p.y)
			var floor_hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(step+Vector3.UP*.2,step-Vector3.UP*.2))
			query.transform=Transform3D(Basis.IDENTITY,step+Vector3.UP*.9)
			if floor_hit.is_empty() or absf(float(floor_hit.position.y))>.01 or not space.intersect_shape(query,1).is_empty():failures.append(str(step))
			count+=1
	var ok:bool=active==22 and render_meshes.size()==1 and surfaces==1 and failures.is_empty()
	print("BUS_WAITING_AUDIT ",JSON.stringify({"ok":ok,"solids":active,"render_meshes":render_meshes.size(),"surfaces":surfaces,"ground_and_clearance_samples":count,"failed":Array(failures)}))
	bus.queue_free()
	await process_frame
	quit(0 if ok else 1)
