extends "res://qa/yozgand_world_physics_stress.gd"
## Real touch HUD. The observer is staged at the right door for boarding and
## the test can place a curb obstacle. No script boards or moves the actor's
## taxi. Own save + fixture world only.
const Day:=preload("res://game/yozgand/market_day.gd")
var ride:Node
var controls:Control
var line:Node
var taxi:Node
var is_west:=false
func tap_icon(label:StringName)->bool:
	var centers:Dictionary=controls.action_centers()
	if not centers.has(label):return false
	var at:Vector2=Vector2(centers[label])*Vector2(root.size)/controls.size
	for down:bool in [true,false]:
		var t:=InputEventScreenTouch.new();t.index=3;t.position=at;t.pressed=down
		Input.parse_input_event(t);Input.flush_buffered_events();await ticks(2)
	return true
func gesture(at:Vector2,down:bool,cancel:=false)->void:
	var t:=InputEventScreenTouch.new();t.index=3;t.position=at;t.pressed=down;t.canceled=cancel
	Input.parse_input_event(t);Input.flush_buffered_events()
func drag(at:Vector2)->void:
	var t:=InputEventScreenDrag.new();t.index=3;t.position=at;Input.parse_input_event(t);Input.flush_buffered_events()
func unsafe_taps(v:AnimatableBody3D)->void:
	var pos:Vector2=Vector2(controls.action_centers()[&"context"])*Vector2(root.size)/controls.size
	var away:=Vector2(450,45)
	check(controls.get_meta("qualified_context_identity","")=="taxi:"+str(v.get_instance_id()),"real taxi offer captures stable mounted identity, not a caption")
	gesture(pos,true);await ticks(1)
	check(not ride.aboard,"resting a finger on real taxi door never boards")
	drag(away);drag(pos);gesture(pos,false);await ticks(2)
	check(not ride.aboard,"dragging away and back cancels actual service boarding")
	gesture(pos,true);gesture(pos,false,true);await ticks(2)
	check(not ride.aboard,"Android-cancelled real door touch cannot board")
	gesture(pos,true);place(_foot(Vector3(-2.8,.07,-.14)));await ticks(5)
	gesture(pos,false);await ticks(2)
	check(not ride.aboard and controls.context_action!=ride.ACTION,"original curb vanished while held: no boarding from the wrong side")
	place(_foot(Vector3(1.65,.07,-.14)));await ticks(8)

func _body()->AnimatableBody3D:return ride._vehicle(line)
func _foot(offset:Vector3)->Vector3:
	return _body().to_global(offset)
func _arrived()->bool:return ride._at_stop(line,false)
func _block(pose:Transform3D)->StaticBody3D:
	var body:=StaticBody3D.new();body.collision_layer=1;body.collision_mask=0
	var c:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(1.12,1.68,2.6);c.shape=box;body.add_child(c);world.add_child(body)
	body.global_transform=Transform3D(pose.basis,pose*Vector3(2.68,.88,.32));return body

func run()->void:
	if not check(await mount_solo(),"actual title touch mounts district and existing HUD"):quit(1);return
	is_west="--west" in OS.get_cmdline_user_args()
	ride=game.session.taxi_ride;taxi=world.get_node("PanjMarketTaxi")
	line=taxi.get_node("WestSharedTaxi") if is_west else taxi
	controls=game.session.visit_controls
	if not check(is_instance_valid(ride) and not ride.aboard and controls.context_action!=ride.ACTION,"no background or distant ride prompt"):quit(1);return
	var ids:Array=[]
	for car:RigidBody3D in game.session.fleet.cars:ids.append(car.get_instance_id())
	taxi.clock.elapsed=350.-Day.START
	if is_west:
		place(Vector3(-226,world.height_local(-226.,115.)+.07,115.))
	else:
		place(world.panj.to_global(Vector3(3.,.10,-41.)))
	for i in 760:
		await physics_frame
		if (line.mapped!=null if is_west else world.panj.built):break
	await ticks(45)
	if not check(_body()==null,"no unscheduled taxi was placed for the test"):quit(1);return
	taxi.clock.elapsed=(631. if is_west else 510.)-Day.START
	for k in 280:
		await physics_frame
		if _body()!=null:break
	if not check(_body()!=null,"timetabled real taxi materialized"):quit(1);return
	var v:=_body()
	var saved_fp:bool=actor.first_person;var old_id:=v.get_instance_id()
	place(_foot(Vector3(-1.6,.07,-.14)));await ticks(8)
	check(controls.context_action!=ride.ACTION,"driver/traffic-side door is not a passenger offer")
	place(_foot(Vector3(1.65,.07,-.14)))
	v.set_meta(ride.HOLD,82);await ticks(8)
	check(controls.context_action!=ride.ACTION and not ride.aboard,"already leased passenger place cannot be taken")
	v.remove_meta(ride.HOLD);await ticks(8)
	if not check(controls.context_action==ride.ACTION and controls.context_icon=="vehicle_door" and controls.context_label.is_empty(),"right curb door gives just one existing icon, no extra text button"):quit(1);return
	if "--qualified" in OS.get_cmdline_user_args():await unsafe_taps(v)
	await tap_icon(&"context")
	if not check(ride.aboard and ride.current==v and not actor.enabled and actor.collision_shape.disabled and actor.avatar._sitting,"ordinary touch boards as actual seated passenger with standing capsule off"):quit(1);return
	check(controls.vehicle_mode and not controls.driver_controls and controls.action_centers().has(&"exit_vehicle") and not controls.action_centers().has(&"accelerate"),"only passenger controls; no throttle or driver ownership")
	check(not game.session.fleet.aboard and v.get_meta(ride.HOLD)==ride.get_instance_id(),"private owned fleet remains idle; only taxi passenger lease set")
	await tap_icon(&"camera")
	check(ride.inside and ride.camera.current and actor.first_person,"existing camera control selects passenger view")
	await tap_icon(&"phone");await ticks(36)
	check(game.session.handset.is_out() and not controls.phone_focus and ride.inside,"drawing passenger phone does not automatically focus its display")
	await tap_icon(&"phone");await ticks(12)
	await tap_icon(&"camera")
	var travelled:=0.
	var last:=v.global_position
	for k in 1000:
		await physics_frame;travelled+=v.global_position.distance_to(last);last=v.global_position
		if ride._speed(line)>1.8:break
	check(ride._speed(line)>1.8 and ride.aboard,"service driver moves with player aboard; no driving input")
	await tap_icon(&"exit_vehicle")
	check(ride.aboard and actor.global_position.distance_to(v.to_global(ride.SEAT))<.15,"moving exit refused and player follows authentic passenger seat")
	var target:Transform3D=line._pose(line.car.plan.origin+float(line.car.plan.stops[line.car._next].offset)) if is_west else line._pose(line._target)
	var barrier:=_block(target)
	var start_count:int=ride._boarding_stops
	var peak_error:=0.
	for k in 12600:
		await physics_frame
		if not ride.aboard:break
		travelled+=v.global_position.distance_to(last);last=v.global_position
		peak_error=maxf(peak_error,actor.global_position.distance_to(v.to_global(ride.SEAT)))
		if ride._stops(line)>start_count and _arrived():break
	await ticks(12)
	check(ride.aboard and ride._stops(line)>start_count and ride._speed(line)<.10 and not ride._safe_exit(v).is_finite(),"occupied right curb prevents ejection; taxi stopped at authentic next stop")
	await tap_icon(&"exit_vehicle");check(ride.aboard,"exit press cannot put passenger in an obstructing object")
	barrier.queue_free();await ticks(7)
	check(not ride.aboard and actor.enabled and not actor.collision_shape.disabled and not actor.avatar._sitting and actor.camera.current,"clear curb triggers safe disembark; on-foot physics and camera restored")
	var local:=v.to_local(actor.global_position)
	check(local.x>2.28 and local.x<3.3 and actor.first_person==saved_fp and not v.has_meta(ride.HOLD),"right verge, not the driving lane; prior view and lease restored")
	check(travelled>35. and peak_error<.15 and v.get_instance_id()==old_id,"same native taxi carried the player continuously, not a destination teleport")
	var after:Array=[]
	for car:RigidBody3D in game.session.fleet.cars:after.append(car.get_instance_id())
	check(after==ids and ids.size()==4 and not controls.vehicle_mode,"2+2 player cars unchanged after ride")
	place(_foot(Vector3(1.61,.07,-.13)));await ticks(12)
	await tap_icon(&"context")
	if check(ride.aboard,"same passenger seat is available for the next journey"):
		var fallback:Vector3=ride._last_safe
		line._release()
		await ticks(6)
		check(not ride.aboard and actor.enabled and not actor.collision_shape.disabled and actor.global_position.distance_to(fallback)<.34,"stream unload cannot strand the player: last verified curb and normal body restored")
	print("RIDE_METRICS western=",is_west," distance_m=",travelled," seat_error_m=",peak_error," exit_local=",local)
	game.return_to_menu();await ticks(7);print("SOLO_TAXI_PASSENGER ",checks-failures,"/",checks);quit(0 if failures==0 else 1)
