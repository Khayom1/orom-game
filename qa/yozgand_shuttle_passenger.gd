extends "res://qa/yozgand_world_physics_stress.gd"
## Native touch Solo, no taxi position, speed, path or physics modifications.
## A single test-only player staging near the village rank. The same passenger
## uses ordinary controls, returns on the same cab at Panj and leaves on foot.
var shuttle:Node
var ride:Node
var hud:Control

func short_mode()->bool:
	return "--local-smoke" in OS.get_cmdline_user_args() or "--panj-smoke" in OS.get_cmdline_user_args()

func tap_pos(p:Vector2,down:bool,cancel:=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=4;e.position=root.get_final_transform()*p;e.pressed=down;e.canceled=cancel
	Input.parse_input_event(e);Input.flush_buffered_events()

func foot_walk(p:Vector3,budget:int)->bool:
	var ground:=0;var n:=0
	var origin:Vector3=actor.global_position
	for _i in budget:
		if ride.aboard:break
		var v:=p-actor.global_position;v.y=0.
		if v.length()<.23:break
		actor.yaw=atan2(-v.x,-v.z)
		hud.move_vector=Vector2.UP*minf(.72,clampf(v.length()*.75,.30,.75))
		if n==145:
			var colliders:Array=[]
			for k in actor.get_slide_collision_count():
				var hit:KinematicCollision3D=actor.get_slide_collision(k);colliders.append(str(hit.get_collider()))
			print("WALK_LIVE ",actor.global_position, " v=",actor.velocity, " input=",hud.movement()," enabled=",actor.enabled," colliders=",colliders)
		await physics_frame
		n+=1;ground+=int(actor.is_on_floor())
	hud.move_vector=Vector2.ZERO
	await ticks(8)
	var gap:=Vector2(actor.global_position.x-p.x,actor.global_position.z-p.z).length()
	print("SHUTTLE_FOOT ",{"from":origin,"to":actor.global_position,"target":p,"ground":ground,"samples":n,"gap":gap})
	return gap<.43 and n>5 and float(ground)/n>.94

func prepare_board(body:AnimatableBody3D)->bool:
	var at:=body.to_global(Vector3(1.88,0,-.16))
	if not check(await foot_walk(at,1250),"actual grounded pedestrian walks to the stationary right-side door"):return false
	for _i in 135:
		if hud.context_action==&"solo_shared_taxi_board":break
		await physics_frame
	if not check(hud.context_action==&"solo_shared_taxi_board" and hud.context_label.is_empty() and hud.context_icon=="vehicle_door","only the original vehicle-door icon offers the taxi"):return false
	var a:Vector2=hud.action_centers()[&"context"]
	tap_pos(a,true);await ticks(2)
	check(not ride.aboard,"no booking on touch-down")
	tap_pos(a,false,true);await ticks(5)
	check(not ride.aboard,"Android-cancelled touch cannot board")
	tap_pos(a,true);await ticks(2);tap_pos(a,false);await ticks(20)
	return check(ride.aboard and ride.current==body and ride.line==shuttle and not game.session.fleet.aboard and hud.vehicle_mode and not hud.driver_controls,"a normal same-icon touch leases a passenger seat, not a driver's slot")

func drive(body:AnimatableBody3D,d:int)->bool:
	var c:RefCounted=shuttle.car
	var previous:Vector3=body.global_position;var path:=0.;var peak:=0.;var peak_v:=0.;var samples:=0;var support:=0;var note:=300.;var jumped:=false;var stuck:=0
	for i in 86000:
		await physics_frame
		if not ride.aboard:break
		if not is_instance_valid(body) or shuttle.car!=c:jumped=true;break
		var p:Vector3=body.global_position
		var step:=p.distance_to(previous);path+=step;previous=p
		peak=maxf(peak,step);peak_v=maxf(peak_v,c.speed)
		if actor.global_position.distance_to(body.to_global(ride.SEAT))>.28 or step>.34:jumped=true;break
		stuck=stuck+1 if step<.0001 and shuttle.mode==&"driving" else 0
		if stuck>420:break
		if i%9==0:samples+=1;support+=int(c.supported(body.global_transform))
		if c.s>=note:print("SHUTTLE_PROGRESS direction=",d," station=",c.s," v=",c.speed," path=",path);note+=550.
		if short_mode() and c.s>190.:break
	print("TAXI_PASSENGER_ROUTE ",{"d":d,"physical_m":path,"station":c.s,"peak_step":peak,"top_mps":peak_v,"supported":support,"samples":samples,"stuck_ticks":stuck,"retained":ride.aboard,"mode":shuttle.mode,"car_at":body.global_position,"player_at":actor.global_position})
	if short_mode():
		return check(path>180. and not jumped and ride.aboard and support==samples and peak_v>2.7,"short native ride actually drives while the passenger follows the same supported vehicle")
	return check(not jumped and not ride.aboard and shuttle.stops==d+1 and path>7100. and support==samples and peak_v>7.,
		"full physical passenger leg ends on the existing supported right-hand arrival curb")

func run()->void:
	if not check(await mount_solo(),"stock touch opens actual Solo"):quit(1);return
	var director:Node=world.get_node("PanjMarketTaxi")
	shuttle=director.get_node("RegionalSharedShuttle");ride=director.get_node("SoloSharedTaxiRide");hud=game.session.visit_controls
	for _i in 260:
		if shuttle.regional.route.ready:break
		await physics_frame
	if not check(shuttle.regional.route.ready,"existing map-derived corridor was built by stock streaming"):quit(1);return
	var owned:Array[int]=[]
	for v:Node3D in game.session.fleet.cars:owned.append(v.get_instance_id())
	check(owned.size()==4,"four initial private owners")
	var first:=1 if "--panj-smoke" in OS.get_cmdline_user_args() else 0
	var rank:Transform3D=shuttle.leg(first).pose(0.)
	var previous:Vector3=rank*Vector3(1.84,0,5.4)
	previous.y=world.visit_floor_at(previous.x,previous.z)+.075
	place(previous)
	var away:=rank.basis.z
	actor.first_person=true;actor.avatar.set_first_person(true)
	actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw
	director.clock.elapsed=360.-director.clock.START
	for _i in 420:
		if shuttle.at_stop(true):break
		await physics_frame
	if not check(shuttle.at_stop(true),"cab appears away from view at the selected physical rank"):
		print("RANK_REFUSED ",shuttle.rank_denials," state=",shuttle.mode," feet=",actor.global_position,
			" camera=",actor.get_viewport().get_camera_3d().global_position," rank=",rank.origin,
			" ready=",shuttle.regional.route.ready," enabled=",actor.enabled," open=",director.clock.now(),
			" lanes=",shuttle.leg(0).limit_m,"/",shuttle.leg(1).limit_m)
		quit(1);return
	var taxi:AnimatableBody3D=shuttle.vehicle()
	if not await prepare_board(taxi) or not await drive(taxi,first):quit(1);return
	if short_mode():
		game.return_to_menu();await ticks(15)
		check(not is_instance_valid(game.session),"ordinary title return releases the moving passenger lease")
		print("SHUTTLE_PANJ_TOUCH_SMOKE " if first==1 else "SHUTTLE_TOUCH_SMOKE ",checks-failures,"/",checks);quit(1 if failures else 0);return
	await ticks(270)
	if not check(shuttle.direction==1 and shuttle.vehicle()==taxi and shuttle.at_stop(true) and actor.is_on_floor(),"same car offers real return from existing Panj curb; passenger stands on its verge"):quit(1);return
	if not await prepare_board(taxi) or not await drive(taxi,1):quit(1);return
	await ticks(22)
	var after:Array[int]=[]
	for v:Node3D in game.session.fleet.cars:after.append(v.get_instance_id())
	check(after==owned and actor.enabled and actor.is_on_floor() and not hud.vehicle_mode,"returned on foot; four original private bodies still have original ownership")
	game.return_to_menu();await ticks(15)
	print("SHUTTLE_ROUND_TRIP ",checks-failures,"/",checks);quit(1 if failures else 0)
