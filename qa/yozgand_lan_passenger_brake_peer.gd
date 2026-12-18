extends SceneTree
## Launch this script in TWO Godot processes (same shared evidence directory):
## -- host DIRECTORY [private_direct_ip] [port], and -- guest DIRECTORY [ip] [port].
## Taps go through Godot's actual input dispatcher. No remote-avatar mocks.
var role:String
var directory:String
var address:String
var game:Node3D
var failures:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func verify(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("DISTRICT_LAN_FAIL [",role,"] ",label)
	else:print("DISTRICT_LAN_PASS [",role,"] ",label)
func frames(n:int)->void:
	for _i in n:await process_frame
func sleep_real(s:float)->void:await create_timer(s,true,false,true).timeout
func wait(condition:Callable,max_s:float)->bool:
	var end:=Time.get_ticks_msec()+roundi(max_s*1000.)
	while not bool(condition.call()) and Time.get_ticks_msec()<end:await sleep_real(.04)
	return bool(condition.call())
func button(name:String)->Button:
	return game.menu.find_child(name,true,false) as Button
func tap(name:String)->bool:
	await frames(2)
	var b:=button(name)
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	var p:=b.get_global_rect().get_center()
	if not game.menu.get_viewport_rect().has_point(p):return false
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=p;e.index=0;e.pressed=down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)
	return true
func mark(name:String,payload:Variant)->void:
	var f:=FileAccess.open(directory.path_join(name+".tmp"),FileAccess.WRITE)
	f.store_string(JSON.stringify(payload))
	f.close()
	DirAccess.rename_absolute(directory.path_join(name+".tmp"),directory.path_join(name))
func has_mark(name:String)->bool:return FileAccess.file_exists(directory.path_join(name))
func scenario()->void:
	if "agent-gates" in OS.get_cmdline_user_args():
		mark(role+"-await-input.json",true)
		if not await wait(func()->bool:return has_mark(role+"-go"),90.):
			verify(false,"role input authorized by test operator");return
	verify(await tap("FriendButton"),"actual touch opens friends screen")
	if role=="host":
		verify(await tap("HostButton"),"actual touch creates LAN host")
		verify(game.lan.role=="host" and game.lan.phase=="lobby","host waits on title rather than auto-start")
		verify(is_instance_valid(button("LobbyStartButton")) and not button("LobbyStartButton").disabled,"host can start without waiting for a friend")
		mark("host-bound.json",{"at":game.lan.local_address_text()})
		var ready:=await wait(func()->bool:
			var b:=button("LobbyStartButton")
			return is_instance_valid(b) and not b.disabled and b.text=="Якҷоя оғоз кардан",40.)
		verify(ready,"second real process confirms the existing start-together path")
		if not ready:return
		verify(await tap("LobbyStartButton"),"host presses the real Start button")
	else:
		var ready:=await wait(func()->bool:return has_mark("host-bound.json"),30.)
		verify(ready,"host's real LAN lobby prepared")
		if not ready:return
		var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
		input.text=address
		verify(await tap("JoinButton"),"actual touch joins the host via entered private IP")
	var open:=await wait(func()->bool:return is_instance_valid(game.session) and game.session.active() and game.lan.phase=="playing" and game.lan.received_snapshots>0,60.)
	verify(open,"both native district scenes loaded and exchanged transforms")
	if not open:return
	verify(await wait(func()->bool:
		return game.session.fleet.parking_ready and game.session.fleet.cars.size()==3 and game.lan.received_car_snapshots>0,25.),"three physical Astras and the live peer's vehicle snapshots")
	if game.session.fleet.cars.size()!=3:return
	mark(role+"-init.json",true)
	if not await wait(func()->bool:return has_mark(other()+"-init.json"),12.):verify(false,"both worlds ready");return
	for owner in ["host","guest"]:
		await car_round(owner,1 if owner=="host" else 2)
	await disconnect_round()
	mark(role+"-verified.json",{"checks":checks,"failures":failures})

func disconnect_round()->void:
	var f:Node3D=game.session.fleet
	var car:RigidBody3D=f.cars[1] # guest owned
	if role=="host":
		if not await wait(func()->bool:return has_mark("disconnect-guest-ready") and f._peer_car_can_board(1 if role=="host" else 0),8.):
			verify(false,"disconnect rider test setup");return
		await approach(f,car,3)
		verify(f.selected==car and f.selected_seat==3,"rear-right passenger prompt before peer departure")
		verify(await control_tap(&"context"),"host boards guest for disconnect recovery")
		if not await wait(func()->bool:return f.is_friend_passenger(),4.):
			verify(false,"host passenger mounted before disconnect");return
		var owned_before:Transform3D=f.cars[0].global_transform
		var proxy_before:Transform3D=car.global_transform
		mark("disconnect-host-rides",true)
		verify(await wait(func()->bool:return not game.lan.phone_ready() and not f.aboard,9.),"actual guest disconnect ejects host passenger safely")
		verify(game.session.visitor.enabled and game.session.visitor.global_position.distance_to(proxy_before.origin)<6. and f._join_ticket==0 and f._passenger_ticket==0,"restored near latest valid car exit; no stale reservation")
		verify(f.cars[0].global_transform.is_equal_approx(owned_before),"peer departure did not teleport or drive owner's own car")
		verify(not game.menu.visible and game.lan.phase=="playing","live host world continues on foot")
	else:
		mark("disconnect-guest-ready",true)
		verify(await wait(func()->bool:return has_mark("disconnect-host-rides") and int(f._friend_passengers.get(0,{}).get("seat",-1))==3,8.),"guest sees host before disconnecting")
		game.return_to_menu()
		verify(await wait(func()->bool:return game.menu.visible and not game.lan.phone_ready(),8.),"real guest leaves via current session departure")
		await wait(func()->bool:return has_mark("host-verified.json"),11.)

func other()->String:return "guest" if role=="host" else "host"

func control_touch(name:StringName,down:bool,id:int)->bool:
	var hud:Control=game.session.visit_controls
	var areas:Dictionary=hud.action_centers()
	if not areas.has(name):return false
	var e:=InputEventScreenTouch.new()
	e.position=areas[name];e.index=id;e.pressed=down
	# Direct to the actual SubViewport that owns visit controls. They still
	# process and dispatch native touch, including their finger ownership.
	hud.get_viewport().push_input(e,true)
	return true

func control_tap(name:StringName,id:int=1)->bool:
	if not control_touch(name,true,id):return false
	await frames(2)
	control_touch(name,false,id)
	await frames(2)
	return true

func approach(f:Node3D,car:RigidBody3D,seat:int)->void:
	var actor:CharacterBody3D=game.session.visitor
	var at:Vector3=f.door_position(car,seat)
	at.y=game.session.world.visit_floor_at(at.x,at.z)+.06
	actor.global_position=at;actor.last_safe_position=at;actor.velocity=Vector3.ZERO
	await sleep_real(.46)

func car_round(owner:String,seat:int)->void:
	var phase_index:="A" if owner=="host" else "B"
	var f:Node3D=game.session.fleet
	var hud:Control=game.session.visit_controls
	var own:bool=owner==role
	var vehicle:RigidBody3D=f.cars[0 if owner=="host" else 1]
	if own:
		# Test preparation only. Place the real chassis in an existing open
		# clearing for a reproducible 10m drive, without a collision ahead.
		var x:=-167. if owner=="host" else -148.
		var z:=-53. if owner=="host" else -61.
		var hit:Dictionary=f._ground(Vector2(x,z))
		if hit.is_empty():verify(false,"headless course lacks ground");return
		var basis:=Basis(Vector3.UP,-PI*.5 if owner=="host" else PI*.5)
		var at:Vector3=hit.position-basis*vehicle.get_visual_datum_local_m()+Vector3.UP*.018
		vehicle.global_transform=Transform3D(basis,at)
		vehicle.resume_after_recovery(at)
		await approach(f,vehicle,0)
		verify(f.selected==vehicle and f.selected_seat==0,"owner has driver door on own vehicle")
		verify(await control_tap(&"context"),"owner's native door tap")
		verify(f.is_driver() and f.current==vehicle,"owner in driver seat")
		var started:=await wait(func()->bool:return vehicle.observed().engine_running,4.)
		verify(started,"native crank starts automatically")
		mark(phase_index+"-owner-seated",{"at":[at.x,at.y,at.z]})
		if not await wait(func()->bool:return has_mark(phase_index+"-rider-seated"),12.):verify(false,"rider confirmation");return
		verify(int(f._friend_passengers.get(1 if role=="host" else 0,{}).get("seat",-1))==seat,"authority reserved exact passenger seat while driving")
		verify(f.is_driver() and not vehicle.freeze,"passenger did not freeze or take owner's controls")
		verify(await wait(func()->bool:
			var anchor:Transform3D=f.friend_passenger_anchor(1 if role=="host" else 0)
			return game.lan.remote_actor.global_position.distance_to(anchor.origin)<.15 and (game.lan._flags&16)!=0,6.),"other device sees the passenger on the owner chassis's exact cushion")
		var began:Vector3=vehicle.global_position
		verify(control_touch(&"accelerate",true,11),"owner uses actual accelerator touch")
		verify(await wait(func()->bool:return vehicle.linear_velocity.length()>2.65,8.),"Opel moves above legacy 2m/s clutch cutoff")
		mark(phase_index+"-moving",true)
		verify(await wait(func()->bool:return has_mark(phase_index+"-blocked-exit"),1.5),"passenger cannot exit while moving")
		verify(control_touch(&"brake",true,12),"owner uses actual brake touch")
		control_touch(&"accelerate",false,11)
		var uninterrupted:=true
		var min_rpm:=100000.
		var max_brake:=0.
		for i in 82:
			await physics_frame
			var read:Dictionary=vehicle.observed()
			uninterrupted=uninterrupted and read.engine_running
			min_rpm=minf(min_rpm,float(read.engine_rpm))
			max_brake=maxf(max_brake,float(vehicle._driver.y))
		print("DISTRICT_BRAKE_TRACE ",role," uninterrupted=",uninterrupted," rpm_min=",min_rpm," brake=",max_brake)
		verify(uninterrupted and min_rpm>500. and max_brake>.95,"engine stays running through hard touch braking to idle")
		verify(vehicle.linear_velocity.length()<.70 and began.distance_to(vehicle.global_position)>.65,"braked to safe stop after actual motion")
		mark(phase_index+"-stopped",true)
		if not await wait(func()->bool:return has_mark(phase_index+"-rider-left") and f._friend_passengers.is_empty(),10.):verify(false,"reservation released on exit");return
		verify(f.is_driver() and not vehicle.freeze and vehicle.global_position.distance_to(began)>.65,"rider exit leaves owner and car unchanged (no snap-back)")
		control_touch(&"brake",false,12)
		verify(await control_tap(&"exit_vehicle"),"driver uses native exit touch")
		verify(not f.aboard,"driver exits independently")
	else:
		if not await wait(func()->bool:return has_mark(phase_index+"-owner-seated"),16.):verify(false,"driver ready");return
		var target:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(phase_index+"-owner-seated")))
		var aim:=Vector3(target.at[0],target.at[1],target.at[2])
		verify(await wait(func()->bool:return vehicle.global_position.distance_to(aim)<.3 and f._peer_car_can_board(1 if role=="host" else 0),5.),"actual friend's parked position streamed")
		await approach(f,vehicle,0)
		verify(f.selected!=vehicle or f.selected_seat!=0,"friend cannot claim the driver door/slot")
		var reservation_test:bool=game.lan.request_passenger(810,0)
		verify(not reservation_test,"wire wrapper refuses driver slot")
		await approach(f,vehicle,seat)
		verify(f.selected==vehicle and f.selected_seat==seat,"actual friend's door offers exact passenger seat")
		verify(await control_tap(&"context"),"passenger uses actual door touch")
		var in_car:=await wait(func()->bool:return f.is_friend_passenger() and f.current==vehicle and f.seat_index==seat,5.)
		verify(in_car and not f.is_driver() and not hud.driver_controls and vehicle.freeze,"passenger only, chassis kept as frozen proxy")
		if not in_car:return
		for action in [&"accelerate",&"brake",&"reverse",&"horn"]:
			verify(not hud.action_centers().has(action),"no driver touch action: "+str(action))
		var checkpoint:Variant=load("res://game/yozgand/district_resume.gd").capture(game.session.visitor,f)
		verify(checkpoint[5]==-1 and checkpoint[0].distance_to(f._boarding_foot)<.02,"reconnect checkpoints safe ground, not other owner's seat/vehicle")
		var begin:Vector3=vehicle.global_position
		mark(phase_index+"-rider-seated",true)
		if await wait(func()->bool:return has_mark(phase_index+"-moving") and (f._peer_cars.get(1 if role=="host" else 0,{}).get("velocity",Vector3.ZERO) as Vector3).length()>1.0,8.):
			await control_tap(&"exit_vehicle")
			verify(f.aboard,"unsafe moving exit denied through real touch")
			mark(phase_index+"-blocked-exit",true)
		verify(await wait(func()->bool:return vehicle.global_position.distance_to(begin)>.65,10.),"rides in moving friend's native proxy")
		var anchor:Vector3=vehicle.to_global(f._seat_local(vehicle,seat))
		verify(game.session.visitor.global_position.distance_to(anchor)<.15,"local passenger travels with the correct cushion")
		verify(await wait(func()->bool:return has_mark(phase_index+"-stopped") and f._peer_car_can_board(1 if role=="host" else 0),10.),"friend stops at safe exit speed")
		await sleep_real(.38)
		verify(await control_tap(&"exit_vehicle"),"passenger uses native exit touch")
		verify(not f.aboard and game.session.visitor.enabled and not hud.vehicle_mode,"exits safely to on-foot input with owner still driving")
		mark(phase_index+"-rider-left",true)
		await sleep_real(.35)
	mark(phase_index+role+"-round",true)
	verify(await wait(func()->bool:return has_mark(phase_index+other()+"-round"),8.),"both ready for next role")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["host","guest"]:quit(2);return
	role=args[0];directory=args[1];address=args[2] if args.size()>2 else "127.0.0.1"
	DirAccess.make_dir_recursive_absolute(directory)
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(6)
	game=current_scene
	if game==null or not is_instance_valid(game.get("lan")):quit(3);return
	game.lan.session_port=int(args[3]) if args.size()>3 else 27847
	if role=="host":game.lan.bind_address=address
	await scenario()
	print("YOZGAND_PASSENGER_AND_BRAKES ",role," ",checks-failures,"/",checks)
	if is_instance_valid(game):game.queue_free()
	await frames(30)
	quit(1 if failures else 0)
