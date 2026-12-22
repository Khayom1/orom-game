extends SceneTree
## Start two native Godot processes in one network namespace. Launch host first:
## -- host SCRATCH_DIR 127.0.0.1 27873
## Wait for SCRATCH_DIR/host-walking.json, *then* launch:
## -- guest SCRATCH_DIR 127.0.0.1 27873 [restart-after-passenger]
## With the optional argument, wait for the guest process to exit after
## passenger-left.json, then re-run with passenger-resume instead of that
## argument, keeping the same XDG_DATA_HOME. Optionally start a different
## profile with fresh-claim before resuming: the live host should reject it.
## Uses real startup/game menus and walk/turn/drive controls. A deterministic
## exterior door approach is the only fixture placement in the vehicle rounds.
var role := ""
var directory := ""
var address := ""
var game: Node
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> bool:
	checks += 1
	if value:
		print("LATE_JOIN_PASS [", role, "] ", label)
	else:
		failures += 1
		printerr("LATE_JOIN_FAIL [", role, "] ", label)
	return value

func wait_for(test: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + roundi(seconds*1000.0)
	while not bool(test.call()) and Time.get_ticks_msec() < deadline:
		await create_timer(.05, true, false, true).timeout
	return bool(test.call())

func frames(number: int = 3) -> void:
	for _i in number: await process_frame

func mark(key: String, value: Variant = true) -> void:
	var tmp := directory.path_join(key + ".tmp")
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null: return
	file.store_string(JSON.stringify(value))
	file.close()
	DirAccess.rename_absolute(tmp, directory.path_join(key + ".json"))

func has(key: String) -> bool:
	return FileAccess.file_exists(directory.path_join(key + ".json"))

func read_position(key: String) -> Vector3:
	var decoded: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(key + ".json")))
	return Vector3(float(decoded[0]),float(decoded[1]),float(decoded[2])) if decoded is Array and decoded.size()==3 else Vector3.INF

func mark_position(key: String, pos: Vector3) -> void:
	mark(key,[pos.x,pos.y,pos.z])

func tap(key: String) -> bool:
	await frames()
	var button := game.find_child(key,true,false) as BaseButton
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:return false
	var at := button.get_global_rect().get_center()
	if not root.get_visible_rect().has_point(at):return false
	await touch(at)
	return true

func touch(at: Vector2) -> void:
	for down: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.pressed=down
		event.index=0
		event.position=root.get_final_transform()*at
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await frames()

func mounted() -> bool:
	return is_instance_valid(game.session) and game.session.active() and not game.menu.visible

func with_friend() -> bool:
	return mounted() and game.lan.phone_ready() and is_instance_valid(game.lan.remote_actor) and game.lan.remote_actor.visible and int(game.lan.received_snapshots)>0

func key_state(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode=key
	event.physical_keycode=key
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func settle(seconds: float) -> void:
	await create_timer(seconds,true,false,true).timeout

func walk(seconds: float, key: Key = KEY_W) -> void:
	key_state(key,true)
	await settle(seconds)
	key_state(key,false)
	await settle(.45)

func turn_in_world() -> void:
	# Same touch-look translated by the real player code, not assigning yaw.
	const AT := Vector2(960,366)
	const DELTA := Vector2(120,0)
	var touch_down:=InputEventScreenTouch.new()
	touch_down.index=0
	touch_down.pressed=true
	touch_down.position=root.get_final_transform()*AT
	Input.parse_input_event(touch_down)
	Input.flush_buffered_events()
	await frames()
	var drag:=InputEventScreenDrag.new()
	drag.index=0
	drag.position=root.get_final_transform()*(AT+DELTA)
	drag.relative=DELTA
	Input.parse_input_event(drag)
	Input.flush_buffered_events()
	await frames()
	var up:=InputEventScreenTouch.new()
	up.index=0
	up.pressed=false
	up.position=drag.position
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await settle(.25)

func clear_guest() -> bool:
	return mounted() and not game.lan.phone_ready() and not is_instance_valid(game.lan.remote_actor)

func leave_world() -> bool:
	if not await tap("VisitMenu") or not await tap("ReturnDistrictTitle"):return false
	return await wait_for(func()->bool:return not mounted() and game.menu.visible,12.)

func saved_pose(actor: CharacterBody3D) -> Array:
	var at := actor.global_position
	return [at.x,at.y,at.z,actor.yaw]

func read_values(key: String) -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(key+".json")))
	return data if data is Array else []

func restore_pose_ok(actor: CharacterBody3D, before: Array, metres: float, radians: float) -> bool:
	if before.size()!=4:return false
	var expected:=Vector3(float(before[0]),float(before[1]),float(before[2]))
	var drift:=actor.global_position.distance_to(expected)
	var rotate:=absf(angle_difference(float(before[3]),float(actor.yaw)))
	print("GUEST_RESTORE_POSE drift_m=",drift," yaw_rad=",rotate)
	return drift<=metres and rotate<=radians

func unchanged(session_id: int, actor_id: int, preserved: Vector3) -> bool:
	return mounted() and game.session.get_instance_id()==session_id and game.session.visitor.get_instance_id()==actor_id and game.session.visitor.global_position.distance_to(preserved)<.42

func host() -> void:
	if not check(await tap("FriendButton") and await tap("HostButton"),"host opens LAN lobby from real title") :return
	var ip := game.find_child("LobbyAddress",true,false) as Label
	check(is_instance_valid(ip) and ip.text.contains(address),"advertises session address before entering the world")
	check(not has("guest-booted") and game.lan.role=="host","server alive with no guest process")
	if not check(await tap("LobbyStartButton"),"real Start clickable without a guest"):return
	if not check(await wait_for(mounted,35.),"host enters own playable world without guest"):return
	check(game.lan.phase=="playing" and not game.lan.phone_ready() and not is_instance_valid(game.lan.remote_actor),"host is playable, with no simulated guest")
	check(await phone_address(),"existing in-world phone exposes the host room IP while alone")
	var scene_id: int=game.session.get_instance_id()
	var actor_id: int=game.session.visitor.get_instance_id()
	var initial: Vector3=game.session.visitor.global_position
	await walk(1.35)
	var host_before: Vector3=game.session.visitor.global_position
	if not check(host_before.distance_to(initial)>.65 and not has("guest-booted"),"host walks before any guest process exists"):return
	mark_position("host-walking",host_before)
	if not check(await wait_for(with_friend,50.),"late guest admitted without a second host action"):return
	check(unchanged(scene_id,actor_id,host_before),"host keeps exact scene, player instance and walking location when guest enters")
	var friend_id: int=game.lan.remote_actor.get_instance_id()
	var friend_initial: Vector3=game.lan.remote_actor.global_position
	mark("host-saw-first",friend_id)
	if not check(await wait_for(func()->bool:return has("guest-moved-first"),18.),"late guest can move in the real world"):return
	var guest_end := read_position("guest-moved-first")
	check(await wait_for(func()->bool:
		return with_friend() and game.lan.remote_actor.global_position.distance_to(friend_initial)>.45 and game.lan.remote_actor.global_position.distance_to(guest_end)<.7,6.),"host sees the late-joining guest move over network")
	mark("host-saw-guest-walk")
	if not check(await wait_for(func()->bool:return has("guest-left") and mounted() and not game.lan.phone_ready() and not is_instance_valid(game.lan.remote_actor),18.),"guest's normal quit removes only the remote avatar"):return
	check(unchanged(scene_id,actor_id,host_before) and game.lan.role=="host" and game.lan.phase=="playing","host stays at same location and dedicated room keeps listening")
	await walk(.82,KEY_S)
	var host_during_gap: Vector3=game.session.visitor.global_position
	check(host_during_gap.distance_to(host_before)>.4,"host can still walk while alone after guest disconnect")
	mark_position("host-alone-again",host_during_gap)
	if not check(await wait_for(with_friend,38.),"guest reconnects via real Join while original host keeps playing"):return
	check(unchanged(scene_id,actor_id,host_during_gap),"rejoining cannot reload or teleport host")
	check(game.lan.remote_actor.get_instance_id()!=friend_id,"new remote avatar replaces old one")
	mark("host-saw-rejoin")
	check(await wait_for(func()->bool:return has("guest-saw-rejoin"),15.),"guest observes host's preserved new location after reconnect")
	for stage: String in ["driver","passenger"]:
		if not check(await wait_for(func()->bool:return has(stage+"-left") and clear_guest(),30.),"host stays live after guest leaves while "+stage):return
		check(unchanged(scene_id,actor_id,host_during_gap),"guest leaving as "+stage+" does not reset host")
		mark("host-ready-"+stage)
		if not check(await wait_for(with_friend,45.),"guest re-admitted after +"+stage+" disconnect"):return
		var sampled:=read_values(stage+"-car")
		check(sampled.size()==4 and await wait_for(func()->bool:
			var others:Array=game.session.fleet.cars
			return others.size()>=2 and others[1].global_position.distance_to(Vector3(float(sampled[0]),float(sampled[1]),float(sampled[2])))<1.15,8.),"host sees same restored guest vehicle and location after "+stage)
		mark("host-saw-"+stage)
		if not check(await wait_for(func()->bool:return has("guest-verified-"+stage),15.),"reconnected guest verified "+stage+" state"):return
	if await tap("VisitMenu") and await tap("ReturnDistrictTitle"):
		check(await wait_for(func()->bool:return not mounted() and game.menu.visible,8.),"host can explicitly close the room using the world menu")
	else:
		check(false,"host closes room using real world menu controls")
	check(await wait_for(func()->bool:return has("guest-saw-shutdown"),12.),"guest returns to real title when host closes room")

func phone_address() -> bool:
	var s: CanvasLayer=game.session
	var centers: Dictionary=s.visit_controls.action_centers()
	if not centers.has(&"phone"):return false
	await touch(centers[&"phone"])
	if not s.visit_controls.action_centers().has(&"camera"):return false
	await touch(s.visit_controls.action_centers()[&"camera"])
	if not await wait_for(func()->bool:return is_instance_valid(s.handset.phone) and s.handset.phone.focus_mode,8.):return false
	var phone: Node3D=s.handset.phone
	var app := phone.ui.find_child("DistrictPhoneHomeApp",true,false) as BaseButton
	if not is_instance_valid(app):return false
	var at := app.get_global_rect().get_center()
	var projected:Vector2=phone.focus_camera.unproject_position(phone.screen_to_global(at))
	if at.distance_to(phone.screen_coordinates(projected))>4.:return false
	await touch(projected)
	var read := await wait_for(func()->bool:
		var room := phone.ui.find_child("DistrictRoomAddress",true,false) as Label
		return is_instance_valid(room) and room.visible and room.text.contains(address),4.)
	await touch(centers[&"phone"])
	await wait_for(func()->bool:return not s.handset.is_out(),6.)
	return read

func join_from_menu() -> bool:
	if not await tap("FriendButton"):return false
	var input := game.find_child("HostAddress",true,false) as LineEdit
	if not is_instance_valid(input):return false
	input.text=address
	return await tap("JoinButton")

func guest() -> void:
	if not check(has("host-walking"),"guest process starts only after host already moved"):return
	mark("guest-booted")
	if not check(await join_from_menu(),"guest follows real Friends and Join buttons"):return
	if not check(await wait_for(with_friend,50.),"joins an already-running game with no manual host restart"):return
	var host_before := read_position("host-walking")
	check(await wait_for(func()->bool:return game.lan.remote_actor.global_position.distance_to(host_before)<.7,7.),"guest sees host at pre-join walking location, not origin")
	var own_spawn: Vector3=game.session.visitor.global_position
	if not check(await wait_for(func()->bool:return has("host-saw-first"),15.),"host sees late guest"):return
	await walk(.95)
	var original_yaw:float=game.session.visitor.yaw
	await turn_in_world()
	check(absf(angle_difference(original_yaw,float(game.session.visitor.yaw)))>.14,"real touchscreen changes guest's facing before leaving")
	var own_end: Vector3=game.session.visitor.global_position
	check(own_end.distance_to(own_spawn)>.5,"guest can physically walk after joining")
	mark_position("guest-moved-first",own_end)
	var on_foot_pose:=saved_pose(game.session.visitor)
	if not check(await wait_for(func()->bool:return has("host-saw-guest-walk"),15.),"host receives late guest movement"):return
	if not check(await tap("VisitMenu") and await tap("ReturnDistrictTitle"),"guest leaves via real in-world menu controls"):return
	if not check(await wait_for(func()->bool:return not mounted() and game.menu.visible,12.),"guest returns to visible title"):return
	mark("guest-left")
	if not check(await wait_for(func()->bool:return has("host-alone-again"),20.),"host kept running and walked further after departure"):return
	if not check(await join_from_menu(),"same guest can use real Join again from title"):return
	if not check(await wait_for(with_friend,44.),"second admission shows both remote players"):return
	check(not game.session.fleet.aboard and not game.session.visit_controls.vehicle_mode and restore_pose_ok(game.session.visitor,on_foot_pose,.07,.035),"on-foot guest restores previous place and facing, not spawn")
	var host_during_gap := read_position("host-alone-again")
	check(await wait_for(func()->bool:return game.lan.remote_actor.global_position.distance_to(host_during_gap)<.7,7.),"guest sees host at new preserved location after rejoin")
	check(await wait_for(func()->bool:return has("host-saw-rejoin"),12.),"same live host sees a new remote guest")
	mark("guest-saw-rejoin")
	if not await vehicle_round("driver",0):return
	var state: Node=game.session.fleet
	var exit_center:Dictionary=state.controls.action_centers()
	if not check(exit_center.has(&"exit_vehicle"),"returned driver can see actual exit control"):return
	await touch(exit_center[&"exit_vehicle"])
	if not check(await wait_for(func()->bool:return not state.aboard,5.),"returned driver exits normally via HUD"):return
	if not await vehicle_round("passenger",3):return
	if "restart-after-passenger" in OS.get_cmdline_user_args():return
	await wait_for_host_shutdown()

func wait_for_host_shutdown() -> void:
	check(await wait_for(func()->bool:return not mounted() and game.menu.visible,15.),"explicit host shutdown sends the guest to title, not a frozen world")
	mark("guest-saw-shutdown")

func vehicle_round(stage: String, requested_seat: int) -> bool:
	var fleet: Node=game.session.fleet
	if not check(await wait_for(func()->bool:return fleet.parking_ready and fleet.cars.size()==4,8.),"assigned Opel is live before "+stage+" test"):return false
	var car:RigidBody3D=fleet.cars[1]
	var actor:CharacterBody3D=game.session.visitor
	# Deterministic QA approach only. The normal real exterior-door raycast
	# and actual screen touch still select the seat; no seating code is called.
	actor.global_position=fleet.door_position(car,requested_seat)+Vector3.UP*.04
	actor.last_safe_position=actor.global_position
	if not check(await wait_for(func()->bool:
		return fleet.selected==car and fleet.selected_seat==requested_seat and fleet.controls.context_action==&"district_vehicle_enter",8.),"real door HUD appears at authored door for "+stage):return false
	var centers:Dictionary=fleet.controls.action_centers()
	if not check(centers.has(&"context"),"visible HUD can board "+stage):return false
	await touch(centers[&"context"])
	if not check(await wait_for(func()->bool:return fleet.aboard and fleet.current==car and fleet.seat_index==requested_seat,6.),"normal tap selects actual "+stage+" seat"):return false
	var is_driver:=requested_seat==0
	var initial:Vector3=car.global_position
	if is_driver:
		key_state(KEY_W,true)
		await settle(2.0)
		key_state(KEY_W,false)
		key_state(KEY_SPACE,true)
		await settle(1.2)
		key_state(KEY_SPACE,false)
		check(car.global_position.distance_to(initial)>.7,"guest actually drove away from the default parking pose")
	else:
		check(not fleet.is_driver() and not fleet.controls.driver_controls,"a rear-seat passenger cannot drive")
		key_state(KEY_W,true)
		await settle(.35)
		key_state(KEY_W,false)
		check(car.global_position.distance_to(initial)<.1,"passenger's accelerator key cannot move vehicle")
	var snapshot:=car.global_transform
	var occupant_pose:=saved_pose(actor)
	var chosen: int=int(car.get_meta("initial_slot",-1))
	mark(stage+"-car",[snapshot.origin.x,snapshot.origin.y,snapshot.origin.z,chosen])
	mark(stage+"-occupant",occupant_pose)
	mark(stage+"-basis",[snapshot.basis.x.x,snapshot.basis.x.y,snapshot.basis.x.z,snapshot.basis.y.x,snapshot.basis.y.y,snapshot.basis.y.z,snapshot.basis.z.x,snapshot.basis.z.y,snapshot.basis.z.z])
	if not check(await leave_world(),"guest leaves from actual world menu while "+stage):return false
	mark(stage+"-left")
	if stage=="passenger" and "restart-after-passenger" in OS.get_cmdline_user_args():return true
	return await resume_vehicle(stage,requested_seat)

func resume_vehicle(stage: String, requested_seat: int) -> bool:
	var before:=read_values(stage+"-car")
	var raw_basis:=read_values(stage+"-basis")
	var occupant_pose:=read_values(stage+"-occupant")
	if not check(before.size()==4 and raw_basis.size()==9 and occupant_pose.size()==4,"prior "+stage+" witness recorded"):
		return false
	var position:=Vector3(float(before[0]),float(before[1]),float(before[2]))
	var basis:=Basis(Vector3(float(raw_basis[0]),float(raw_basis[1]),float(raw_basis[2])),Vector3(float(raw_basis[3]),float(raw_basis[4]),float(raw_basis[5])),Vector3(float(raw_basis[6]),float(raw_basis[7]),float(raw_basis[8]))).orthonormalized()
	var chosen:=int(before[3])
	var is_driver:=requested_seat==0
	if not check(await wait_for(func()->bool:return has("host-ready-"+stage),20.),"room remains open while guest is disconnected from "+stage):return false
	if not check(await join_from_menu() and await wait_for(with_friend,45.),"guest rejoins live room after leaving as "+stage):return false
	var resumed:Node=game.session.fleet
	var restored:=await wait_for(func()->bool:
		return resumed.aboard and is_instance_valid(resumed.current) and resumed.seat_index==requested_seat and int(resumed.current.get_meta("initial_slot",-1))==chosen,6.)
	if not check(restored,"actual driver/passenger role and existing car slot restored for "+stage):
		mark("guest-verified-"+stage)
		return false
	var current:RigidBody3D=resumed.current
	var car_error:=position.distance_to(current.global_position)
	var car_rotate:=basis.get_rotation_quaternion().angle_to(current.global_basis.orthonormalized().get_rotation_quaternion())
	print("GUEST_RESTORE_VEHICLE ",stage," car_drift_m=",car_error," car_rotation_rad=",car_rotate)
	check(car_error<=.36 and car_rotate<=.12,"same Opel transform restored, not default parking, for "+stage)
	check(resumed.controls.vehicle_mode and resumed.controls.driver_controls==is_driver and resumed.is_driver()==is_driver,"correct native driving controls restored for "+stage)
	check(restore_pose_ok(game.session.visitor,occupant_pose,.41,.12),"guest occupant is physically in same seat and orientation for "+stage)
	check(await wait_for(func()->bool:return has("host-saw-"+stage),15.),"host recognizes restored "+stage+" vehicle")
	mark("guest-verified-"+stage)
	return true

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<4 or args[0] not in ["host","guest"]:quit(2);return
	role=args[0];directory=args[1];address=args[2]
	DirAccess.make_dir_recursive_absolute(directory)
	root.size=Vector2i(1280,720)
	if change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))!=OK:
		quit(3);return
	await frames(6)
	game=current_scene
	if not is_instance_valid(game) or not is_instance_valid(game.get("lan")):quit(3);return
	game.lan.session_port=int(args[3])
	if role=="host":
		game.lan.bind_address=address
		await host()
	elif "fresh-claim" in args:
		role="fresh-guest"
		if check(await wait_for(func()->bool:return has("host-ready-passenger"),18.),"host reserved disconnected guest's seat while still live"):
			if check(await join_from_menu(),"independent profile tries the real Join menu"):
				check(await wait_for(func()->bool:
					var status:=game.menu.find_child("MenuStatus",true,false) as Label
					return is_instance_valid(status) and status.text.contains("бозигари пешина"),12.),"fresh private profile cannot claim the previous guest's state")
				check(not mounted() and game.menu.visible and not game.lan.phone_ready(),"fresh profile never activates another player")
		mark("fresh-finished")
	elif "passenger-resume" in args:
		role="guest-after-restart"
		if check(has("passenger-left") and not mounted(),"new Godot process opened after previous passenger process left"):
			if await resume_vehicle("passenger",3):await wait_for_host_shutdown()
	else:
		await guest()
	print("YOZGAND_LATE_JOIN ",role," ",checks-failures,"/",checks)
	game.queue_free()
	await frames(24)
	quit(1 if failures else 0)
