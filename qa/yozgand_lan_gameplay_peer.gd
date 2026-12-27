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
	var s:CanvasLayer=game.session
	var actor:CharacterBody3D=s.visitor
	var rem:Node3D=game.lan.remote_actor
	var remote_visual:Node3D=game.lan.remote_visual
	verify(await wait(func():return not game.menu.visible and rem.visible and actor.avatar!=remote_visual and actor.avatar.model_index==0 and remote_visual.model_index==0,8.),"both independent players visibly use the original player rig")
	verify(actor.global_position.distance_to(rem.global_position)>1.35,"different spawn positions")
	var local_begin:=actor.global_position
	var remote_begin:=rem.global_position
	mark(role+"-ready.json",{"here":[local_begin.x,local_begin.y,local_begin.z]})
	var friend:="guest" if role=="host" else "host"
	verify(await wait(func()->bool:return has_mark(friend+"-ready.json"),15.),"friend independently reached playable view")
	s.visit_controls.keyboard_keys[KEY_W]=true
	await sleep_real(1.54)
	s.visit_controls.keyboard_keys.erase(KEY_W)
	await sleep_real(.38)
	var local_end:=actor.global_position
	mark(role+"-moved.json",{"at":[local_end.x,local_end.y,local_end.z]})
	verify(Vector2(local_end.x,local_end.z).distance_to(Vector2(local_begin.x,local_begin.z))>.5,"real player walking with local gameplay input")
	verify(await wait(func()->bool:return has_mark(friend+"-moved.json") and rem.global_position.distance_to(remote_begin)>.45,14.),"observed friend's real movement across ENet")
	var position:Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(friend+"-moved.json")))
	if position is Dictionary:
		var other:Vector3=Vector3(position.at[0],position.at[1],position.at[2])
		verify(await wait(func()->bool:return rem.global_position.distance_to(other)<.6,4.),"remote avatar converges on friend's sampled position")
	mark(role+"-walk-verified.json",true)
	verify(await wait(func()->bool:return has_mark(friend+"-walk-verified.json"),10.),"both peers finish observing walk before reaching cars")
	verify(await wait(func()->bool:return s.fleet.cars.size()==4 and game.lan.received_car_snapshots>0,6.),"four physical cars and the live peer's vehicle snapshots")
	if s.fleet.cars.size()==4:
		var own:=0 if role=="host" else 1
		var car:RigidBody3D=s.fleet.cars[own]
		var other_car:RigidBody3D=s.fleet.cars[1-own]
		verify(other_car.freeze and str(other_car.get_meta("paint_id"))=="gray","friend's gray Opel remains a bounded local proxy")
		if "--lan-parity" in OS.get_cmdline_user_args():
			verify(car.ground_surface_at.is_valid(),"local-owned LAN tires use authored terrain surface resolver")
			verify(not other_car.ground_surface_at.is_valid() and other_car.freeze,"peer proxy remains frozen with no local tire solver callback")
			var expected:=preload("res://game/yozgand/world_contact.gd").for_world(s.world)
			verify(car.ground_surface_at.call(car.global_position)==expected.tire_surface_at(car.global_position),"LAN tire contact agrees with Solo world resolver")
		var approach:Vector3=s.fleet.door_position(car,0)
		actor.global_position=approach+Vector3.UP*.04
		actor.last_safe_position=actor.global_position
		await sleep_real(.35)
		s.visit_controls.action_requested.emit(&"district_vehicle_enter")
		verify(s.fleet.is_driver() and s.fleet.current==car,"can board own Opel without capturing friend's car")
		s.visit_controls._activate(&"lights")
		verify(await wait(func()->bool:
			var left:=other_car.get_node_or_null("DistrictBeamLeft") as SpotLight3D
			var right:=other_car.get_node_or_null("DistrictBeamRight") as SpotLight3D
			return is_instance_valid(left) and is_instance_valid(right) and left.visible and right.visible,10.),"peer driver turns on actual forward beam")
		mark(role+"-lamps-on",true)
		await wait(func()->bool:return has_mark(friend+"-lamps-on"),10.)
		s.visit_controls._activate(&"lights")
		verify(await wait(func()->bool:return int(other_car.get_meta(&"beam_mode",0))==2,10.),"peer high beam mode synchronized")
		mark(role+"-high",true)
		await wait(func()->bool:return has_mark(friend+"-high"),10.)
		s.visit_controls._activate(&"lights")
		verify(await wait(func()->bool:
			var left:=other_car.get_node_or_null("DistrictBeamLeft") as SpotLight3D
			var right:=other_car.get_node_or_null("DistrictBeamRight") as SpotLight3D
			return is_instance_valid(left) and is_instance_valid(right) and not left.visible and not right.visible,10.),"peer driver turns off forward beam")
		if not car.ignition_requested:s.visit_controls._activate(&"engine_power")
		s.visit_controls._activate(&"reverse")
		s.visit_controls._activate(&"range_d")
		verify(car.ignition_requested and car.driver_range==1,"actual engine and D selected")
		if "--lan-parity" in OS.get_cmdline_user_args():
			verify(s.visit_controls.action_centers().has(&"handbrake"),"handbrake enabled from normal game setting for LAN owner")
			s.visit_controls.keyboard_keys[KEY_B]=true
			await sleep_real(.18)
			verify(s.visit_controls.rear_brake_input()>.99 and car._rear_brake>.99,"LAN owner rear brake reaches real chassis")
			s.visit_controls.keyboard_keys.erase(KEY_B)
			await sleep_real(.18)
			verify(s.visit_controls.rear_brake_input()==0. and car._rear_brake==0.,"rear brake release is not latched")
		var before_car:=car.global_position
		var before_remote:=other_car.global_position
		s.visit_controls.keyboard_keys[KEY_W]=true
		await sleep_real(1.65)
		s.visit_controls.keyboard_keys.erase(KEY_W)
		s.visit_controls.keyboard_keys[KEY_SPACE]=true
		verify(await wait(func():return bool(other_car.get_meta(&"service_stops_lit",false)),8.),"peer brake lamps illuminate while braking")
		await sleep_real(1.10)
		var after_car:=car.global_position
		mark(role+"-car.json",{"at":[after_car.x,after_car.y,after_car.z]})
		verify(after_car.distance_to(before_car)>.35,"actual seat input moved the assigned car")
		verify(await wait(func()->bool:return has_mark(friend+"-car.json"),8.), "friend drove the other Opel")
		var p:Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(friend+"-car.json")))
		if p is Dictionary:
			var endpoint:=Vector3(p.at[0],p.at[1],p.at[2])
			verify(await wait(func()->bool:return other_car.global_position.distance_to(endpoint)<1.4 and other_car.global_position.distance_to(before_remote)>.30,6.),"friend's Opel moved visibly on this device")
	mark(role+"-verified.json",{"checks":checks,"failures":failures,"packets":game.lan.received_snapshots,"car_packets":game.lan.received_car_snapshots})
	await wait(func()->bool:return has_mark(friend+"-verified.json"),8.)
	if role=="guest":game.return_to_menu()
	else:
		verify(await wait(func()->bool:return game.session==s and not game.menu.visible and game.lan.phase=="playing" and not game.lan.phone_ready(),10.),"guest disconnect keeps the live host world and clears the peer")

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
	if "--lan-parity" in args:game.menu.set_settings({"solo_handbrake":true})
	await scenario()
	print("YOZGAND_LAN_GAMEPLAY ",role," ",checks-failures,"/",checks)
	if is_instance_valid(game):game.queue_free()
	await frames(30)
	quit(1 if failures else 0)
