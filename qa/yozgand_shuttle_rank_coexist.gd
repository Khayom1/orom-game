extends "res://qa/yozgand_world_physics_stress.gd"
## Real independently scheduled local taxi and hire shuttle. The player is
## staged once to activate the optional rank, then observes from the side.
func run()->void:
	if not check(await mount_solo(),"native stock title Solo"):quit(1);return
	var local:Node=world.get_node("PanjMarketTaxi")
	var shuttle:Node=local.get_node("RegionalSharedShuttle")
	await ticks(210)
	if not check(shuttle.regional.route.ready,"real both-way mapped track ready"):quit(1);return
	var rank:Transform3D=shuttle.leg(1).pose(0.)
	var q:=rank*Vector3(1.84,0,5.4)
	q.y=world.visit_floor_at(q.x,q.z)+.07
	place(q)
	var away:=rank.basis.z
	actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
	actor.first_person=true;actor.avatar.set_first_person(true)
	local.clock.elapsed=514.-local.clock.START
	for _i in 900:
		if shuttle.at_stop(true) and is_instance_valid(local.body):break
		await physics_frame
	if not check(shuttle.at_stop(true) and is_instance_valid(local.body) and shuttle.vehicle()!=local.body,"both actual distinct taxicabs coexist in Panj"):quit(1);return
	var parked:AnimatableBody3D=shuttle.vehicle()
	var body:AnimatableBody3D=local.body
	var parked_xyz:=parked.global_position
	var pos:Vector3=world.panj.to_local(parked_xyz)
	var old:Vector3=local.road.get_closest_point(pos)
	var lane:=Vector2(pos.x-old.x,pos.z-old.z).length()
	check(lane>2.55,"optional seated taxi waits in a real pullout instead of the market route")
	place(world.panj.to_global(Vector3(3.,.10,-39.0)))
	var min_gap:=INF;var max_shift:=0.;var live:=0
	for _i in 7200:
		await physics_frame
		if not is_instance_valid(body) or not is_instance_valid(parked):break
		live+=1
		min_gap=minf(min_gap,body.global_position.distance_to(parked_xyz))
		max_shift=maxf(max_shift,parked.global_position.distance_to(parked_xyz))
		if local.service_stops>=2:break
	check(is_instance_valid(body) and is_instance_valid(parked) and local.service_stops==2 and local.wheel_travel>170.,"original market taxi physically makes both stops while the optional shuttle is present")
	check(min_gap>2.4 and min_gap<3.15 and max_shift<.02 and shuttle.at_stop(true),"old car passes the parked shuttle at real clearance; shuttle never vanishes")
	check(game.session.fleet.cars.size()==4,"both taxi services remain separate from private 2+2")
	print("SHUTTLE_COEXIST_METRICS ",{"town_local_lane_separation":lane,"live_ticks":live,"closest_two_cabs":min_gap,"parked_shift":max_shift,"local_stops":local.service_stops,"local_wheel_m":local.wheel_travel})
	game.return_to_menu();await ticks(12)
	print("SHUTTLE_COEXIST ",checks-failures,"/",checks);quit(1 if failures else 0)
