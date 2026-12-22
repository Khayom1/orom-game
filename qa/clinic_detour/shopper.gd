extends "res://qa/yozgand_market_day_test.gd"
## Start the normal Solo district, follow the real hospital staffer's entire
## shopping break, then place a stock, unoccupied Opel across the homeward
## walking approach, as in the reported screenshot. No NPC placement.
func run()->void:
	root.size=Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame;game=current_scene
	var b:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(b),"Solo title"):await end();return
	var at:=root.get_final_transform()*b.get_global_rect().get_center()
	for down in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=at;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	for j in 1600:
		await process_frame;session=game.get("session")
		if is_instance_valid(session) and not game._loading and session.active():break
	if not check(is_instance_valid(session) and session.active(),"Solo running"):await end();return
	director=session.world.get_node("DistrictMarketLife")
	place(session.world.panj.approach_origin);seek(586)
	for j in 500:
		await physics_frame
		if director.anchors.has(&"panj_hospital_orderly"):break
	var town:Node3D=session.world.panj
	var hospital:Node3D=town.art["hospital"]
	var market:Node3D=town.art["bazaar"]
	var view:=hospital.global_position.lerp(market.global_position,.38)
	place(view);seek(591)
	var crowd:RefCounted=director.market_customers
	var worker:CharacterBody3D
	var opel:RigidBody3D=session.fleet.cars[0]
	var parked:=false;var bought:=false;var returned:=false;var step_max:=0.;var off_floor:=0;var count:=0
	var phase:="";var prev:=Vector3.INF
	var outward:="--outward" in OS.get_cmdline_user_args()
	var long_obstacle:="--long-leg" in OS.get_cmdline_user_args()
	var parked_at:=Vector3.INF;var car_drift:=0.;var actual_detours:=0;var overlap_frames:=0
	var monitor:=PhysicsShapeQueryParameters3D.new();monitor.shape=CapsuleShape3D.new();monitor.shape.radius=.257;monitor.shape.height=1.5;monitor.collision_mask=16
	for j in 15500:
		await physics_frame
		if director.workers.has(&"panj_hospital_orderly") and not is_instance_valid(worker):
			worker=director.workers[&"panj_hospital_orderly"]
			print("HOSPITAL ",hospital.global_position," legacy ",town.to_local(hospital.global_position)+town.LEGACY_ARRIVAL," posts: ",director.anchors[&"panj_hospital_orderly"]," player ",view)
		if not is_instance_valid(worker):continue
		if crowd.shoppers.has(2):
			var row:Dictionary=crowd.shoppers[2]
			if str(row.phase)!=phase or j%1500==0:
				if worker.obstacle_steering.waiting and j%1500==0:
					var near_query:=PhysicsShapeQueryParameters3D.new()
					var sph:=SphereShape3D.new();sph.radius=3.1;near_query.shape=sph;near_query.collision_mask=2|4|16
					near_query.transform=Transform3D(Basis.IDENTITY,worker.global_position+Vector3.UP*.8);near_query.exclude=[worker.get_rid()]
					var close=[]
					for h in worker.get_world_3d().direct_space_state.intersect_shape(near_query,20):
						close.append([str(h.collider.name),hospital.to_local(h.collider.global_position)])
					print("NEAR ",close)
				phase=str(row.phase)
				print("SHOP ",j," phase ",phase," waypoint ",row.waypoint," pos/site ",hospital.to_local(worker.global_position)," goal/site ",hospital.to_local(worker.destination), " planned ",worker.obstacle_steering.diagnostics())
			if bool(row.bought):bought=true
			if (bought or outward) and not parked:
				var pp:Vector3=row.path[0]
				var center:Vector3=hospital.to_global(Vector3(.40,0.,9.03))
				if long_obstacle:center=hospital.to_global(Vector3(-8.,0.,8.55))
				var heading:=hospital.global_basis*Basis(Vector3.UP,PI/2+.10)
				opel.global_transform=Transform3D(heading,center-heading*opel.get_visual_datum_local_m()+Vector3.UP*.013)
				opel.linear_velocity=Vector3.ZERO;opel.angular_velocity=Vector3.ZERO
				parked=true;parked_at=opel.global_position
				print("BLOCKER ",hospital.to_local(center)," first ",hospital.to_local(pp)," actual work ",hospital.to_local(row.work_post))
			if parked:
				count+=1
				actual_detours=maxi(actual_detours,worker.obstacle_steering.detours)
				car_drift=maxf(car_drift,parked_at.distance_to(opel.global_position))
				monitor.transform=Transform3D(Basis.IDENTITY,worker.global_position+Vector3.UP*.85)
				for h in worker.get_world_3d().direct_space_state.intersect_shape(monitor,2):
					if h.collider==opel:overlap_frames+=1
				if not worker.is_on_floor():off_floor+=1
				if prev.is_finite():step_max=maxf(step_max,worker.global_position.distance_to(prev))
				prev=worker.global_position
		elif bought:
			returned=true;break
	print("RESULT ",{"orderly":is_instance_valid(worker),"bought":bought,"parked":parked,"returned":returned,"samples":count,"off_floor":off_floor,"max_step":step_max,"sold":crowd.sold,"detours":actual_detours,"parked_drift":car_drift,"car_overlaps":overlap_frames})
	check(bought and parked and returned,"same hospital shopper returns and puts his bag away with Opel left parked")
	check(count>80 and off_floor<5 and step_max<.12,"walking continuously without warping")
	check(car_drift<.01 and overlap_frames==0,"original Opel stayed parked; shopper never intersects its hull")
	check(not long_obstacle or actual_detours>0,"long blocked leg physically diverts and rejoins the durable task")
	await end()
