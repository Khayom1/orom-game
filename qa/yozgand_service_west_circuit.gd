extends "res://qa/yozgand_world_physics_stress.gd"
## Stock title -> Solo; an adjacent observer follows the same autonomously
## driven car across both map seams. Only the observer/clock are staged.
const Day:=preload("res://game/yozgand/market_day.gd")
func ground_at(x:float,z:float)->Vector3:return Vector3(x,world.height_local(x,z)+.07,z)
func run()->void:
	if not check(await mount_solo(),"title touch enters native village district"):quit(1);return
	var taxi:Node=world.get_node("PanjMarketTaxi");var west:Node=taxi.get_node("WestSharedTaxi")
	if not check(is_instance_valid(world.get_node_or_null("WesternNeighborhood")),"actual west map expansion is mounted"):quit(1);return
	var start:=actor.global_position
	taxi.clock.elapsed=360.-Day.START
	place(ground_at(-246.4,125.));await ticks(47)
	if not check(is_instance_valid(west.mapped) and not west._invalid and west.mapped.traced_count==7,"all seven source-road spans join without masked plotting"):quit(1);return
	var route:RefCounted=west.mapped
	var shape:=BoxShape3D.new();shape.size=Vector3(1.73,1.29,4.14)
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.collision_mask=1;query.margin=.04
	var space:=world.get_world_3d().direct_space_state
	var column:=0;var faults:=[];var firsts:=[]
	var needed_y:=0.
	for k in ceili(route._meters/1.5):
		var p:Transform3D=west._pose(k*1.5)
		query.transform=Transform3D(p.basis,p*Vector3(0,.85,0))
		var hits:=space.intersect_shape(query,2)
		if not hits.is_empty() and faults.size()<24:faults.append([k*1.5,str(hits[0].collider.name)])
		for lateral:float in [-.68,.68]:
			var w:Vector3=p*Vector3(lateral,0.,0.)
			var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(w+Vector3.UP*.65,w-Vector3.UP*.58,1))
			if (hit.is_empty() or hit.normal.y<.75) and firsts.size()<24:firsts.append([k*1.5,lateral])
			if not hit.is_empty():needed_y=maxf(needed_y,absf(hit.position.y-w.y))
			column+=1
	print("WEST_ROUTE_GEOMETRY length=",route._meters," rays=",column," peak_ground_offset=",needed_y," solid_hits=",faults," ground_misses=",firsts)
	check(faults.is_empty() and firsts.is_empty() and needed_y<.30,"both wheel tracks supported and full body clear along mapped circuit")
	check(west.car==null,"no village taxi body before scheduled departures")
	taxi.clock.elapsed=631.-Day.START
	place(ground_at(-233.,109.))
	for k in 900:
		await physics_frame
		if is_instance_valid(west.car) and west.car.speed>1.5:break
	if not check(is_instance_valid(west.car),"one scheduled shared taxi entered the western road circuit"):quit(1);return
	var car:RefCounted=west.car;var id:int=car.body.get_instance_id()
	var max_jump:=0.;var ground_gap:=0.;var low_speed:=INF;var frames:=0;var stuck:=0
	var last:Vector3=car.body.global_position;var merge_hold:=false
	var min_near:=INF
	var occ:StaticBody3D
	for k in 20500:
		await physics_frame;frames+=1
		if not is_instance_valid(car.body):break
		var p:Transform3D=car.body.global_transform
		var change:=last.distance_to(p.origin);last=p.origin
		max_jump=maxf(max_jump,change)
		ground_gap=maxf(ground_gap,absf(p.origin.y-world.height_local(p.origin.x,p.origin.z)))
		if not car.complete and car.station>16. and car.mode==&"yielding" and change<.001:stuck+=1
		else:stuck=0
		if stuck>740:
			print("WEST_STUCK station=",car.station," at=",p.origin," mode=",car.mode)
			break
		if k%15==0:
			var observer:Vector3=p*Vector3(5.8,0.,-.6)
			place(ground_at(observer.x,observer.z))
		if west.mapped.merge_station-car.station<14. and west.mapped.merge_station-car.station> -1.:
			low_speed=minf(low_speed,car.speed)
			if car.speed<.06:merge_hold=true
		if car.station>route._meters*.99 and car.complete:break
	print("WEST_ROUTE_DRIVE frames=",frames," driven=",car.wheel_travel," served=",car.served," id=",id," max_jump=",max_jump," surface_gap=",ground_gap," merge_speed=",low_speed," merge_count=",west.waits_at_merge," at=",car.station," mode=",car.mode)
	check(car.complete and car.served.size()==3 and car.wheel_travel>route._meters*.91,"same shared taxi serves both rural stops and returns to highway transfer")
	check(merge_hold and west.waits_at_merge==1,"vehicle makes genuine stop at RB08 before joining")
	check(max_jump<.15 and ground_gap<.32 and car.body.get_instance_id()==id,"no teleport, unsupported body, or near-body replacement on same circuit")
	check(is_instance_valid(car.driver) and car.driver.ready_for_animation and car._wheels.size()==4,"actual seated driver and all four authored wheels available while following")
	place(world.panj.to_global(Vector3(0,.1,-41.)));await ticks(83)
	check(west.car==null and game.session.fleet.cars.size()==4,"stream unloads far village taxi and leaves 2+2 private fleet intact")
	game.return_to_menu();await ticks(8)
	print("WEST_SHARED_TAXI ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
