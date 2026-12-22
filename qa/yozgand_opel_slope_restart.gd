extends "res://qa/yozgand_solo_handbrake_test.gd"
## Real Solo Opel and authored corridor; only initial placement is a QA operation.
func run() -> void:
	root.size=Vector2i(1280,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK: quit(1); return
	for _i in 180:
		await process_frame
		game = current_scene
		if is_instance_valid(game) and is_instance_valid(game.find_child("SoloButton",true,false)): break
	await ticks(6)
	if not check(is_instance_valid(game) and await button("SoloButton"),"native title starts Solo by touch"): quit(1); return
	for _i in 2200:
		if mounted(): break
		await physics_frame
	if not check(mounted(),"production fleet and session mounted"): quit(1); return
	world=game.session.world; actor=game.session.visitor; fleet=game.session.fleet; hud=game.session.visit_controls; car=fleet.cars[0]
	var door: Vector3 = fleet.door_position(car,0)
	door.y=world.visit_floor_at(door.x,door.z)+.07
	actor.reset_motion();actor.global_position=door;actor.last_safe_position=door
	world.set_visit_focus(door);await ticks(20)
	if not check(await tap_control(&"context",75) and fleet.current==car and fleet.is_driver(),"driver boards stock Opel by door touch"): quit(1); return
	await climb()
	game.return_to_menu();await ticks(8)
	quit(int(failures>0))

func climb() -> void:
	var corridor:Node3D=world.corridor
	if not check(is_instance_valid(corridor),"authored inter-settlement trunk"):return
	var position_on_route := -1.
	var axis := Vector3.ZERO
	var grade := 0.
	for i in range(1050, int(corridor.length_m)-161,8):
		var a:Vector3=corridor.point_at(i-12.)
		var b:Vector3=corridor.point_at(i+12.)
		var delta:=b-a
		var horizontal:=delta.slide(Vector3.UP)
		if horizontal.length()<23.:continue
		var incline:=absf(delta.y)/horizontal.length()
		if incline<.018 or incline>.090 or incline<=grade:continue
		var half:Vector3=corridor.point_at(i)
		if absf(half.y - (a.y+b.y)*.5)>.15:continue
		if horizontal.normalized().dot((half-a).slide(Vector3.UP).normalized())<.995:continue
		position_on_route=float(i);grade=incline
		axis=horizontal.normalized() if delta.y>0. else -horizontal.normalized()
	if not check(position_on_route>0.,"smooth authored uphill road with measurable grade"):return
	var p:Vector3=corridor.point_at(position_on_route)+axis.cross(Vector3.UP).normalized()*1.55
	world.set_visit_focus(p)
	actor.global_position=p
	await ticks(35)
	p.y=world.visit_floor_at(p.x,p.z)+car.get_spawn_origin_height_m()+.06
	car.freeze=true
	car.global_transform=Transform3D(Basis.looking_at(axis,Vector3.UP),p)
	car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	car.resume_after_recovery(p)
	hud.reset_input()
	var centers:Dictionary=hud.action_centers()
	var gas:Vector2=centers[&"accelerate"]
	var brake:Vector2=centers[&"brake"]
	screen(brake,70,true);await ticks(12)
	car.freeze=false;car.sleeping=false
	await ticks(38)
	if not check(car.observed().contact_count==4 and car.get_vehicle_audio_state().get("engine",false),"grounded live engine while brake held uphill"):return
	screen(brake,70,false);screen(gas,71,true)
	for _i in 180:
		if car.linear_velocity.dot(axis)>3.5:break
		await physics_frame
	var start_v:=car.linear_velocity.dot(axis)
	screen(gas,71,false);screen(brake,70,true)
	var off_ticks:=0;var hold_rpm_min:=10000.
	for _i in 100:
		await physics_frame
		var s:Dictionary=car.get_vehicle_audio_state()
		off_ticks+=int(not s.get("engine",false));hold_rpm_min=minf(hold_rpm_min,float(s.get("rpm",0.)))
	var stopped:=speed()
	var at_hold:=car.global_position
	await ticks(36)
	var drift:=car.global_position.distance_to(at_hold)
	check(start_v>3.0 and stopped<.23 and drift<.22,"Opel brakes and remains stopped on the uphill grade")
	var launch:=car.global_position
	screen(brake,70,false);screen(gas,71,true)
	var rollback:=0.0
	for _i in 180:
		await physics_frame
		var state:Dictionary=car.get_vehicle_audio_state()
		off_ticks+=int(not state.get("engine",false))
		var forward:float=(car.global_position-launch).dot(axis)
		rollback=maxf(rollback,-forward)
		if forward>4.0 and car.linear_velocity.dot(axis)>2.0:break
	screen(gas,71,false)
	var moved:float=(car.global_position-launch).dot(axis)
	check(off_ticks==0 and hold_rpm_min>0.,"engine remains live through stop and restart without an ignition command")
	check(moved>4.0 and rollback<.60 and car.linear_velocity.dot(axis)>2.0,"restarts uphill under ordinary throttle without material rollback")
	print("OP_EL_SLOPE ",checks-failures,"/",checks," route_m=",position_on_route," grade=",grade," brake_end_speed=",stopped," hold_drift_m=",drift," off_ticks=",off_ticks," rollback_m=",rollback," climb_m=",moved)
