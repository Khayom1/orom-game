extends SceneTree
## Native body motion inside just the real medical plot, with its actual floor/ramp.
## One initial placement; then velocity and gravity only, no navigation teleports.
func _initialize()->void:go.call_deferred()
func go()->void:
	var site=(load("res://assets/panj_yozgand/first_aid/first_aid.tscn") as PackedScene).instantiate()
	root.add_child(site)
	var body:=CharacterBody3D.new();var shape:=CollisionShape3D.new();var cap:=CapsuleShape3D.new()
	cap.radius=.27;cap.height=1.72;shape.shape=cap;shape.position=Vector3.UP*.86;body.add_child(shape)
	body.collision_layer=2;body.collision_mask=1;body.floor_snap_length=.16;body.safe_margin=.002
	root.add_child(body);body.position=Vector3(.02,.035,-.4)
	var route:Array[Vector2]=[Vector2(.02,-.4),Vector2(.68,-3.85),Vector2(.68,-5.96),Vector2(.68,-7.50),Vector2(.73,-8.70),Vector2(2.55,-9.04)]
	for i in range(route.size()-2,-1,-1):route.append(route[i])
	var reached:=0;var steps:=0;var grounded:=0;var distance:=0.;var errors:=[];var points:=[]
	for target in route:
		var okay:=false
		for j in 500:
			await physics_frame
			var d=target-Vector2(body.position.x,body.position.z)
			if d.length()<=.09:okay=true;break
			var old:=body.position
			body.velocity.x=d.normalized().x*1.5;body.velocity.z=d.normalized().y*1.5;body.velocity.y=0.0 if body.is_on_floor() else maxf(body.velocity.y-9.8/60.,-5.)
			body.move_and_slide();steps+=1;grounded+=int(body.is_on_floor());distance+=body.position.distance_to(old)
			if body.position.y<-.2 or not body.position.is_finite():break
		if not okay:errors.append(str(target));break
		reached+=1;points.append(str(body.position))
	if reached!=route.size() or distance<16.0 or grounded<steps*.93:errors.append("round trip/ground support")
	print("CLINIC_WALK ",JSON.stringify({"errors":errors,"reached":reached,"waypoints":route.size(),"ticks":steps,"grounded_ticks":grounded,"distance_m":distance,"feet":points}))
	body.queue_free();site.queue_free();await process_frame;await process_frame;quit(0 if errors.is_empty() else 1)
