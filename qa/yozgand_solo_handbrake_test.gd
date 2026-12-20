extends SceneTree
## Real title and Solo car; only one explicit placement on the stock road
## before each isolated input trial. No changes to tires/speed during driving.
var game:Node
var world:Node3D
var actor:CharacterBody3D
var hud:Control
var car:RigidBody3D
var fleet:Node3D
var checks:=0
var failures:=0
const ACTION:=&"handbrake"
const OLD_ONLY_OPTION:="--stock-baseline"
func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
	for i in n:await physics_frame
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)
	return ok
func mounted()->bool:
	return is_instance_valid(game.session) and game.mount_stage=="ready" and not game._loading and game.session.fleet.parking_ready
func screen(pos:Vector2,id:int,on:bool,cancel:bool=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=id;e.position=root.get_final_transform()*pos;e.pressed=on;e.canceled=cancel
	Input.parse_input_event(e);Input.flush_buffered_events()
func tap_control(name:StringName,id:int)->bool:
	var centers:Dictionary=hud.action_centers()
	if not centers.has(name):return false
	var pos:Vector2=centers[name]
	screen(pos,id,true);await ticks(2);screen(pos,id,false);await ticks(2)
	return true
func button(name:String)->bool:
	var b:=game.find_child(name,true,false) as Button
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	# ScrollContainer may hide later Settings rows on devices with short screens.
	var p:=b.get_parent()
	while p!=null and not p is ScrollContainer:p=p.get_parent()
	if p!=null:
		p.ensure_control_visible(b);await ticks(4)
	var where:=b.get_global_rect().get_center()
	screen(where,81,true);await ticks(2);screen(where,81,false);await ticks(4)
	return true
func key_action(code:Key,on:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
func steer_touch(pos:Vector2,fraction:float,id:int)->void:
	var drag:=InputEventScreenDrag.new()
	drag.index=id;drag.position=root.get_final_transform()*(pos+Vector2.RIGHT*(hud.STICK_RADIUS*hud.control_scale()*fraction))
	Input.parse_input_event(drag);Input.flush_buffered_events()
func speed()->float:return car.linear_velocity.slide(Vector3.UP).length()
func stage()->void:
	var a:=Vector2(-194.05,438.36);var b:=Vector2(-212.54,341.54)
	var axis:=(b-a).normalized();var xy:=(a+b)*.5-axis*20.
	var p:=Vector3(xy.x,0.,xy.y)
	world.set_visit_focus.call_deferred(p);await ticks(22)
	p.y=world.visit_floor_at(p.x,p.z)+car.get_spawn_origin_height_m()+.09
	car.freeze=true
	car.global_transform=Transform3D(Basis.looking_at(Vector3(axis.x,0.,axis.y),Vector3.UP),p)
	car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	car.resume_after_recovery(p)
	hud.reset_input()
	var brake:Vector2=hud.action_centers()[&"brake"]
	screen(brake,70,true);await ticks(12)
	car.freeze=false;car.sleeping=false
	await ticks(42);screen(brake,70,false);await ticks(3)
func service_trial()->Dictionary:
	await stage()
	var centers:Dictionary=hud.action_centers()
	var gas:Vector2=centers[&"accelerate"]
	var brake:Vector2=centers[&"brake"]
	screen(gas,70,true)
	var accel_ticks:=0
	for i in 370:
		if speed()>=8.:break
		accel_ticks+=1
		await physics_frame
	screen(gas,70,false)
	var v0:=speed()
	screen(brake,71,true)
	var metric:=0.;var n:=0;var previous:=car.global_position
	var ground:=0;var max_lateral:=0.
	for i in 220:
		await physics_frame
		var p:=car.global_position
		metric+=p.distance_to(previous);previous=p;n+=1
		ground+=int(car.observed().contact_count==4)
		if speed()<.2:break
	screen(brake,71,false)
	await ticks(10)
	return {"accelerate_ticks":accel_ticks,"start_mps":v0,"brake_m":metric,"brake_ticks":n,"grounded_ticks":ground,"end_mps":speed()}
func hold_trial()->void:
	await stage()
	var centers:Dictionary=hud.action_centers()
	var gas:Vector2=centers[&"accelerate"]
	var rear:Vector2=centers[ACTION]
	var stick:Vector2=hud.stick_rest()
	var yaw0:=car.global_rotation.y
	screen(gas,70,true)
	for i in 370:
		await physics_frame
		if speed()>=8.:break
	screen(gas,70,false)
	var before_v:=speed()
	screen(stick,72,true);steer_touch(stick,.56,72)
	screen(rear,73,true)
	var rear_locked_with_front_free:=0
	var supported:=0;var mixed_input:=0;var rearpeak:=0.
	var first_body:=car.global_position
	for i in 43:
		await physics_frame
		var w:Array=car.get_telemetry().get("wheels",[])
		if w.size()!=4:continue
		var a:float=absf(float(w[0].omega_rad_s))+absf(float(w[1].omega_rad_s))
		var b:float=absf(float(w[2].omega_rad_s))+absf(float(w[3].omega_rad_s))
		if a>12. and b<2.:
			rear_locked_with_front_free+=1
		if car.observed().contact_count==4:supported+=1
		rearpeak=maxf(rearpeak,absf(float(w[2].slip_ratio))+absf(float(w[3].slip_ratio)))
		mixed_input+=int(hud.rear_brake_input()>.99 and hud.drive_input().z==0. and hud.drive_input().y>.28)
	var yaw_delta:=absf(rad_to_deg(wrapf(car.global_rotation.y-yaw0,-PI,PI)))
	print("HANDBRAKE_TURN ",JSON.stringify({"v0_mps":before_v,"hold_ticks":43,"rear_locked_front_rolling":rear_locked_with_front_free,"four_wheel_ticks":supported,"max_rear_slip_sum":rearpeak,"steer_and_rear_only_ticks":mixed_input,"yaw_deg":yaw_delta,"arc_displacement_m":first_body.distance_to(car.global_position)}))
	check(before_v>=8. and supported>=42 and rear_locked_with_front_free>=15 and yaw_delta>8. and mixed_input>=42,"native rear-only traction loss while the front wheels roll and receive touch steer")
	screen(rear,73,false);screen(stick,72,false)
	await ticks(3)
	check(hud.rear_brake_input()==0. and hud.drive_input().z==0.,"touch release clears handbrake without latching the service brake")
	var release_v:=speed()
	var rear_released:=0
	screen(gas,70,true)
	for i in 58:
		await physics_frame
		var w:Array=car.get_telemetry().get("wheels",[])
		if w.size()==4 and absf(float(w[2].omega_rad_s))+absf(float(w[3].omega_rad_s))>9.:
			rear_released+=1
	screen(gas,70,false)
	check(rear_released>30 and speed()>release_v+.35,"released rear wheels rotate and normal acceleration returns")
	screen(rear,73,true);await ticks(2);screen(rear,73,false,true);await ticks(2)
	check(hud.rear_brake_input()==0.,"Android canceled touch immediately releases")
	key_action(KEY_B,true);await ticks(2)
	check(hud.rear_brake_input()==1. and hud.drive_input().z==0.,"separate desktop B uses rear only")
	hud.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT); await ticks(3)
	check(hud.rear_brake_input()==0.,"app focus loss clears held brake")
	hud.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	key_action(KEY_B,false)
	await ticks(2)
	check(hud.rear_brake_input()==0.,"gain focus does not resume released handbrake")

func run()->void:
	var old_only:=OLD_ONLY_OPTION in OS.get_cmdline_user_args()
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(1);return
	await ticks(8);game=current_scene
	if not check(await button("SettingsButton"),"stock title Settings opens by input"):quit(1);return
	var found:=game.find_child("HandbrakeButton",true,false)!=null
	if old_only:
		check(not found,"baseline has no rear handbrake opt-in")
	else:
		if not check(found and game.menu.get_settings().get("solo_handbrake",null)==false,"new optional HUD off by default even from actual title"):quit(1);return
		check(await button("HandbrakeButton") and game.menu.get_settings().solo_handbrake,"actual title tap opts in")
		var cfg:=ConfigFile.new()
		check(cfg.load("user://district-start.cfg")==OK and cfg.get_value("menu","solo_handbrake",false)==true,"opt-in setting genuinely persists")
	if not check(await button("MenuBack") and await button("SoloButton"),"actual title Solo boots after Back"):quit(1);return
	for i in 2200:
		if mounted():break
		await physics_frame
	if not check(mounted(),"native solo world loaded"):quit(1);return
	world=game.session.world;actor=game.session.visitor;fleet=game.session.fleet;hud=game.session.visit_controls;car=fleet.cars[0]
	check(not hud.action_centers().has(ACTION),"no handbrake on foot")
	var door:Vector3=fleet.door_position(car,0)
	door.y=world.visit_floor_at(door.x,door.z)+.07
	actor.reset_motion();actor.global_position=door;actor.last_safe_position=door
	world.set_visit_focus(door);await ticks(20)
	if not check(await tap_control(&"context",75) and fleet.current==car and fleet.is_driver(),"one stock door tap acquires actual Opel driver"):quit(1);return
	var service:=await service_trial()
	print("HANDBRAKE_SERVICE ",JSON.stringify(service))
	check(service.start_mps>=8. and service.brake_m>=2.5 and service.brake_m<5.5 and service.grounded_ticks==service.brake_ticks,"isolated stock ordinary brake works on authored road")
	if old_only:
		check(not hud.action_centers().has(ACTION),"old native road driver has no rear-brake control")
	else:
		if not check(hud.action_centers().has(ACTION),"opt-in shows separate touch only in actual Solo driver seat"):quit(1);return
		await hold_trial()
	game.return_to_menu();await ticks(8)
	print("HANDBRAKE_NATIVE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
