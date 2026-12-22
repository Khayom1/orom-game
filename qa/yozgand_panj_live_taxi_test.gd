extends "res://qa/yozgand_world_physics_stress.gd"
const Day:=preload("res://game/yozgand/market_day.gd")

func run()->void:
	if not check(await mount_solo(),"stock title Solo mounts before taxi testing"):quit(1);return
	var taxi:Node=world.get_node_or_null("PanjMarketTaxi")
	if not check(is_instance_valid(taxi) and taxi.body==null,"Solo taxi manager has no distant visual/body at Yozgand"):quit(1);return
	var civic:Node3D=world.panj
	var base:=actor.global_position
	var lookout:=civic.to_global(Vector3(9.,.1,-52.))
	taxi.clock.elapsed=1200.-Day.START
	place(lookout)
	for i in 800:
		await physics_frame
		if civic.built:break
	await ticks(25)
	check(civic.built and taxi.body==null,"no daytime taxi spawns after the market closes")
	taxi.clock.elapsed=514.-Day.START
	await ticks(28)
	if not check(is_instance_valid(taxi.body) and taxi.body.is_inside_tree(),"scheduled taxi materializes in near Panj"):quit(1);return
	var body_id:int=taxi.body.get_instance_id()
	check(taxi.body.collision_layer==16 and taxi.driver.ready_for_animation and taxi.driver._sitting and taxi.shell.find_children("*","MeshInstance3D",true,false).size()>0,"stock Astra, actual collision body and seated authored driver")
	var stock_ids:Array[int]=[]
	for playable:RigidBody3D in game.session.fleet.cars:stock_ids.append(playable.get_instance_id())
	check(stock_ids.size()==4 and not stock_ids.has(body_id),"active civilian vehicle is separate from four playable cars")
	check(taxi._wheels.size()==4 and taxi._detail,"nearby taxi uses the four original wheel pivots")
	var bad:Array=[]; var min_bazaar:=INF;var impacted:Dictionary={}
	for s in ceili(taxi.loop_length):
		var pose:Transform3D=taxi._pose(float(s))
		var path_pos:=civic.to_local(pose.origin)
		if path_pos.z< -43. and path_pos.z> -62.:min_bazaar=minf(min_bazaar,absf(path_pos.x))
		if not taxi._clear(pose):
			bad.append(s)
			for record:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(taxi._probe,8):
				impacted[str(record.collider.name)]=true
	print("TAXI_ROUTE size=",taxi.loop_length," static/pedestrian blockers=",bad," bodies=",impacted.keys()," min market lateral=",min_bazaar," separate wheels=",taxi._wheels.size())
	check(bad.is_empty(),"one-metre full-loop clearance query has no overlapping body before traffic")
	check(min_bazaar>11.0,"both market passages stay outside pedestrian bazaar")
	var checkpoints:=0
	while taxi.speed<2.2 and checkpoints<850:
		await physics_frame;checkpoints+=1
	check(taxi.speed>=2.2,"civilian taxi actually drives using shared day clock")
	var obstacle:Transform3D=taxi._pose(taxi.station+6.6)
	place(obstacle.origin+Vector3.UP*.06)
	var player_start:=actor.global_position
	var yielded:=false
	var closest:=INF
	for i in 200:
		await physics_frame
		var d:float=actor.global_position.distance_to(taxi.body.global_position)
		closest=minf(closest,d)
		if taxi.mode==&"yielding" and taxi.speed<.01:yielded=true;break
	var stood:Vector3=taxi.body.global_position
	await ticks(30)
	print("TAXI_YIELD ",yielded," min centre=",closest," stage=",taxi.station," player=",actor.global_position," speed=",taxi.speed)
	check(yielded and closest>2.4 and stood.distance_to(taxi.body.global_position)<.03 and Vector2(actor.global_position.x,actor.global_position.z).distance_to(Vector2(player_start.x,player_start.z))<.15,"actual player ahead halts car at clearance without moving player through it")
	place(lookout)
	var resumed:=false
	var stops:Array=[];var observed:=0;var peak_step:=0.;var prev:Vector3=taxi.body.global_position
	for i in 6800:
		await physics_frame
		var at:Vector3=taxi.body.global_position
		peak_step=maxf(peak_step,at.distance_to(prev));prev=at
		resumed=resumed or taxi.speed>1.
		if taxi.service_stops>observed:
			observed=taxi.service_stops;stops.append(taxi.station)
		if taxi.service_stops>=2:break
	print("TAXI_CIRCUIT stops=",stops," expected=",taxi.second_stop," / ",taxi.loop_length," peak_step=",peak_step," current=",taxi.station," mode=",taxi.mode," wheels=",taxi.wheel_travel)
	check(resumed and taxi.service_stops>=2 and peak_step<.09,"real vehicle resumes, reaches west stand and returns east without teleporting")
	check(taxi.body.get_instance_id()==body_id and taxi.speed==0. and taxi.wheel_travel>130.,"same single marked car stopped at both stands")
	place(base);await ticks(40)
	check(taxi.body==null and not game.session.fleet.aboard,"far taxi body removed while player and four-car fleet stay intact")
	game.return_to_menu();await ticks(8)
	print("PANJ_MARKET_TAXI ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
