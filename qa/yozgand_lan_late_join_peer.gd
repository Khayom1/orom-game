extends SceneTree
## Start two native Godot processes in one network namespace. Launch host first:
## -- host SCRATCH_DIR 127.0.0.1 27873
## Wait for SCRATCH_DIR/host-walking.json, *then* launch:
## -- guest SCRATCH_DIR 127.0.0.1 27873
## Uses real startup/game menus and walks with dispatched keyboard events.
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

func walk(seconds: float, key: Key = KEY_W) -> void:
	var event := InputEventKey.new()
	event.keycode=key
	event.physical_keycode=key
	event.pressed=true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await create_timer(seconds,true,false,true).timeout
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await create_timer(.45,true,false,true).timeout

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
	var own_end: Vector3=game.session.visitor.global_position
	check(own_end.distance_to(own_spawn)>.5,"guest can physically walk after joining")
	mark_position("guest-moved-first",own_end)
	if not check(await wait_for(func()->bool:return has("host-saw-guest-walk"),15.),"host receives late guest movement"):return
	if not check(await tap("VisitMenu") and await tap("ReturnDistrictTitle"),"guest leaves via real in-world menu controls"):return
	if not check(await wait_for(func()->bool:return not mounted() and game.menu.visible,12.),"guest returns to visible title"):return
	mark("guest-left")
	if not check(await wait_for(func()->bool:return has("host-alone-again"),20.),"host kept running and walked further after departure"):return
	if not check(await join_from_menu(),"same guest can use real Join again from title"):return
	if not check(await wait_for(with_friend,44.),"second admission shows both remote players"):return
	var host_during_gap := read_position("host-alone-again")
	check(await wait_for(func()->bool:return game.lan.remote_actor.global_position.distance_to(host_during_gap)<.7,7.),"guest sees host at new preserved location after rejoin")
	check(await wait_for(func()->bool:return has("host-saw-rejoin"),12.),"same live host sees a new remote guest")
	mark("guest-saw-rejoin")
	check(await wait_for(func()->bool:return not mounted() and game.menu.visible,15.),"explicit host shutdown sends the guest to title, not a frozen world")
	mark("guest-saw-shutdown")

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
	else:
		await guest()
	print("YOZGAND_LATE_JOIN ",role," ",checks-failures,"/",checks)
	game.queue_free()
	await frames(24)
	quit(1 if failures else 0)
