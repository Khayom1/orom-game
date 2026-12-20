extends "res://qa/yozgand_vehicle_paint_impact_test.gd"
## Independent world-body direction checks. Same game road surfaces and a
## low controlled blocker layer as ordinary scenery; no real solver override.
const FACE_NAMES := ["front", "rear", "left", "right"]

func probe_face_policy(car:RigidBody3D,label:String)->void:
	var shape:=car.find_child("LowerCollision",false,false) as CollisionShape3D
	var dims:Vector3=(shape.shape as BoxShape3D).size*.5
	var local_at:=shape.position
	var side_skew:=Vector3(.38,0.,.93)
	var front_skew:=Vector3(.93,0.,.38)
	fail_if(car._paint_hull_face(local_at+Vector3(-dims.x,0.,0.21),side_skew,0)==2,label+" angled normal no longer mislabels a left door as a front hit")
	fail_if(car._paint_hull_face(local_at+Vector3(+dims.x,0.,-.21),-side_skew,0)==3,label+" angled normal no longer mislabels a right door as a rear hit")
	fail_if(car._paint_hull_face(local_at+Vector3(.20,0.,-dims.z),front_skew,0)==0,label+" angled normal at center nose no longer mislabels it as a side hit")
	fail_if(car._paint_hull_face(local_at+Vector3(-.20,0.,+dims.z),-front_skew,0)==1,label+" angled normal at center rear no longer mislabels it as a side hit")
	fail_if(car._paint_hull_face(local_at+Vector3(-dims.x,0.,-dims.z),side_skew,0)==0,label+" ambiguous physical corner follows valid normal")
	fail_if(car._paint_hull_face(local_at,side_skew,-1)==0,label+" unknown shape uses the safe legacy normal rule")

func trial(row:Dictionary,model:String,face:int,stance:float)->void:
	var label:String=model+"_"+FACE_NAMES[face]
	var car:=car_at(row,label,.086)
	if car==null:
		fail_if(false,label+" could not attach");return
	car.global_basis=road_basis*Basis(Vector3.UP,stance)
	var lane:Vector3=-road_basis.z
	var hull:CollisionShape3D=car.get_node("LowerCollision")
	var h:Vector3=(hull.shape as BoxShape3D).size*.5
	var reach:float=h.z+absf(hull.position.z) if face in [0,1] else h.x
	var ahead:=road_at+lane*(reach+.58)
	var q:=PhysicsRayQueryParameters3D.create(ahead+Vector3.UP*2.,ahead-Vector3.UP*2.,1,[wall.get_rid(),car.get_rid()])
	var support:=car.get_world_3d().direct_space_state.intersect_ray(q)
	if support.is_empty():
		fail_if(false,label+" controlled blocker lacks actual road support");car.queue_free();return
	# Separate before motion so a preexisting overlap is never counted as a hit.
	wall.global_position=support.position+Vector3.UP*.61
	wall.global_basis=road_basis
	car.request_control(0.,0.,0.,false,0.)
	await ticks(36)
	var before:Dictionary=car.observed()
	fail_if(before.contact_count==4 and before.engine_running,label+" seated on four native road contacts")
	fail_if(car.paint_contact_marks().is_empty(),label+" no stationary damage")
	car.linear_velocity=lane*(7.5 if face==1 else 6.6)
	var result:=PackedVector4Array()
	for i in 36:
		await physics_frame
		result=car.paint_contact_marks()
		if not result.is_empty():break
	await process_frame
	var routed:=result.size()==4
	if routed:
		for i in result.size():
			if i==face:
				routed=routed and result[i].w>.17
			else:
				routed=routed and result[i].w==0.
	fail_if(routed,label+" one real blocked hull contact marks the intended face only")
	var after:Dictionary=car.observed()
	fail_if(after.engine_running and after.fuel_ml==before.fuel_ml and after.hold=="",label+" engine, handling gate and fuel unchanged")
	fail_if(not finishes(car).is_empty(),label+" cosmetic bound to actual near shell")
	car.far_visual(true)
	fail_if(not finishes(car).is_empty() and car.paint_contact_marks()==result,label+" identical mark remains on far shell")
	car.far_visual(false)
	fail_if(not finishes(car).is_empty() and car.paint_contact_marks()==result,label+" regenerated near shell retains correct mark")
	print("DIRECTIONAL_PAINT ",label," ",result)
	car.queue_free()
	await ticks(3)

func run()->void:
	root.size=Vector2i(640,384)
	observe_road="--road" in OS.get_cmdline_user_args()
	var g:Node
	bay=Node3D.new()
	root.add_child(bay)
	if observe_road:
		if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
		await ticks(8)
		g=current_scene
		g.menu.find_child("SoloButton",true,false).pressed.emit()
		for i in 2200:
			if is_instance_valid(g.session) and g.mount_stage=="ready" and g.session.fleet.parking_ready:break
			await ticks(1)
		if not is_instance_valid(g.session) or g.mount_stage!="ready" or not g.session.fleet.parking_ready:
			fail_if(false,"genuine district Solo unavailable");quit(2);return
		authored_world=g.session.world
		bay.reparent(authored_world,true)
		fail_if(bay.get_world_3d()==authored_world.get_world_3d(),"collision rig uses same physics space as the actual district")
		var a:=Vector2(-194.05,438.36);var b:=Vector2(-212.54,341.54)
		var dir:=(b-a).normalized()
		var xz:=(a+b)*.5-dir*20.
		road_at=Vector3(xz.x,authored_world.visit_floor_at(xz.x,xz.y),xz.y)
		road_basis=Basis.looking_at(Vector3(dir.x,0.,dir.y))
		var foot:=road_at+road_basis.x*3.5
		foot.y=authored_world.visit_floor_at(foot.x,foot.z)+.08
		g.session.visitor.global_position=foot
		g.session.visitor.last_safe_position=foot
		g.session.visitor.reset_motion()
		g.session._last_focus=road_at
		authored_world.set_visit_focus.call_deferred(road_at)
		await ticks(22)
		var q:=PhysicsRayQueryParameters3D.create(road_at+Vector3.UP*2.,road_at-Vector3.UP*2.,1)
		var body:Dictionary=authored_world.get_world_3d().direct_space_state.intersect_ray(q)
		if body.is_empty():
			fail_if(false,"native authored road ray is missing");quit(2);return
		road_at=body.position
	else:
		build_obstacle("RoadBed",Vector3(0,-.5,0),Vector3(32,1,40))
	wall=build_obstacle("DirectionalRoadBlock",Vector3(42,0,42),Vector3(4.,1.22,.3))
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://game/yozgand/district_fleet_roster.json"))
	for i in [0,2]:
		var row:Dictionary=catalog.vehicles[i]
		var model:String="astra" if i==0 else "corolla"
		var verification:=car_at(row,model+"_case",.08)
		if verification==null:
			fail_if(false,model+" no native vehicle");continue
		probe_face_policy(verification,model)
		verification.queue_free()
		await ticks(2)
		await trial(row,model,1,PI)
		await trial(row,model,2,-PI*.5)
		await trial(row,model,3,+PI*.5)
	print("DIRECTIONAL_BODY_SCUFFS ",total-failed,"/",total," authored_road=",observe_road)
	quit(0 if failed==0 else 1)
