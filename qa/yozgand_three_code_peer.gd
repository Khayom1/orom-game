extends "res://qa/yozgand_three_voice_peer.gd"
## Real code-menu tests in host, guest1, guest2, and extra native processes.
## Uses local Worker WSS + genuinely bound UDP through an isolated synthetic
## STUN endpoint, never Internet or paid TURN. Car approach seeded QA only.
const RoomProtocol = preload("res://game/yozgand/district_room_protocol.gd")
const NAMES := ["host","guest1","guest2"]

class LocalFixture extends "res://game/yozgand/district_webrtc_room.gd":
	func _room_ice_options()->Dictionary:
		return {"iceServers":[{"urls":["stun:44.45.46.47:27891"]}]}

class LocalDistrictLAN extends "res://game/yozgand/district_lan.gd":
	func _make_rtc_link()->Node:return LocalFixture.new()

class LocalMain extends "res://game/yozgand/district_main.gd":
	func _make_network_node()->Node:return LocalDistrictLAN.new()

var id: int
var invite: String
var world_id: int
var actor_id: int
var parked: Vector3

func good(ok:bool,label:String)->bool:
	verify(ok,label)
	return ok

func active_world()->bool:
	return joined() and game.mount_stage=="ready" and not game.menu.visible

func three_ready()->bool:
	if not active_world() or not game.lan.room_mode or game.lan.room_player_count()!=3 or game.lan._avatars.size()!=2:return false
	if not is_instance_valid(game.session.fleet) or not game.session.fleet.parking_ready or game.session.fleet.cars.size()!=4:return false
	for slot:int in [0,1,2]:
		if slot==game.lan.local_slot:continue
		if not game.lan.player_ready(slot) or not game.lan._avatars.has(slot) or not game.lan._avatars[slot].actor.visible:return false
	return true

func signal_closed()->bool:
	var status:=game.menu.find_child("MenuStatus",true,false) as Label
	return not active_world() and game.lan.role.is_empty() and is_instance_valid(status) and status.visible and not status.text.is_empty()

func physical_tap(node_name:String)->bool:
	var item:=game.find_child(node_name,true,false) as BaseButton
	if not is_instance_valid(item) or not item.is_visible_in_tree() or item.disabled:return false
	var p:=item.get_global_rect().get_center()
	if not root.get_visible_rect().has_point(p):return false
	await touch(p)
	return true

func touch(p:Vector2)->void:
	for pressed:bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=root.get_final_transform()*p
		event.index=0;event.pressed=pressed
		Input.parse_input_event(event);Input.flush_buffered_events()
		await frames(3)

func code_room(invitation:String)->bool:
	if not is_instance_valid(game.menu.find_child("CodeJoinField",true,false)):
		if not await tap("CodeFriendButton"):return false
	var field:=game.menu.find_child("CodeJoinField",true,false) as LineEdit
	if not is_instance_valid(field):return false
	field.text=invitation
	return await tap("CodeJoinButton")

func share_read()->String:
	var v:Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("three-room-code")))
	return str(v) if v is String else ""

func leave_world()->bool:
	if not await physical_tap("VisitMenu") or not await physical_tap("ReturnDistrictTitle"):return false
	return await wait(func()->bool:return not active_world() and game.menu.visible and game.lan.role.is_empty(),17.)

func native_input(key:Key,down:bool)->void:
	var event:=InputEventKey.new()
	event.keycode=key;event.physical_keycode=key;event.pressed=down
	Input.parse_input_event(event);Input.flush_buffered_events()

func walk_live(seconds:float,key:Key)->void:
	native_input(key,true)
	await sleep_real(seconds)
	native_input(key,false)
	await sleep_real(.42)

func capture_identity()->void:
	world_id=game.session.get_instance_id()
	actor_id=game.session.visitor.get_instance_id()
	parked=game.session.visitor.global_position

func identity_stays()->bool:
	return active_world() and game.session.get_instance_id()==world_id and game.session.visitor.get_instance_id()==actor_id and game.session.visitor.global_position.distance_to(parked)<.5

func host_start()->bool:
	if not good(await tap("CodeFriendButton") and await tap("CodeHostButton"),"actual Online title and Open Room touches"):return false
	if not good(await wait(func()->bool:return is_instance_valid(button("LobbyStartButton")) and not button("LobbyStartButton").disabled,16.),"native WSS broker issues a lobby"):return false
	var field:=game.menu.find_child("CodeLobbyInvite",true,false) as LineEdit
	invite=field.text if is_instance_valid(field) else ""
	if not good(RoomProtocol.valid_code(invite),"real room code is visible"):return false
	if not good(await tap("LobbyStartButton") and await wait(active_world,65.),"host starts actual world before any guest"):return false
	verify(game.lan.room_player_count()==1 and game.lan.local_slot==0 and game.lan._avatars.is_empty(),"host alone has no guest avatars")
	await walk_live(.9,KEY_W)
	capture_identity()
	mark("three-room-code",invite)
	return true

func deny(invitation:String,label:String)->void:
	verify(await code_room(invitation),"real Join attempted for "+label)
	verify(await wait(signal_closed,14.),label+" returned a visible failure")
	verify(not active_world() and game.lan.local_slot==-1 and not game.lan.phone_ready() and not game.lan.voice._capturing,label+" never mounted avatar, phone or microphone")

func invalid_client()->void:
	if not good(await wait(func()->bool:return has_mark("three-room-code"),70.),"host issued code"):return
	invite=share_read()
	await deny("","empty code")
	await deny("OR2-not-a-code","malformed code")
	await deny(invite.left(35)+("A" if invite[35]!="A" else "B"),"incorrect valid-format code")
	mark("three-bad-codes",true)
	if not good(await wait(func()->bool:return has_mark("all-three-ready"),75.),"three genuine clients in room before fourth"):return
	await deny(invite,"fourth player in full room")
	mark("three-fourth-denied",true)
	if not good(await wait(func()->bool:return has_mark("three-host-closed"),120.),"host closed previous real room"):return
	await deny(invite,"old code after host closed it")
	mark("three-expired-denied",true)

func wait_for_two_guests()->bool:
	if role=="host":return await host_start()
	if not await wait(func()->bool:return has_mark("three-room-code"),60.):return false
	invite=share_read()
	if role=="guest2":
		if not good(await wait(func()->bool:return has_mark("first-guest-active"),75.),"guest1 is visibly live before guest2 joins"):return false
	if not good(await code_room(invite),"guest Enters shared code and taps actual Join"):return false
	if role=="guest1":
		if not good(await wait(func()->bool:return active_world() and game.lan.room_player_count()==2 and game.lan.local_slot==1,62.),"original guest admitted into already-live world at slot 1"):return false
		mark("first-guest-active",true)
	return true

func two_remote_connected()->bool:
	if not three_ready():return false
	var native:Node=game.lan._rtc_room
	if not is_instance_valid(native):return false
	var list:Dictionary=native.links
	var required:=2 if id==0 else 1 # Guests connect to host, not directly to each other.
	if list.size()!=required:return false
	for value:Variant in list.values():
		if not value is Dictionary or not is_instance_valid(value.get("connection")) or value.connection.get_connection_state()!=WebRTCPeerConnection.STATE_CONNECTED:return false
	return true

func exercise_movement()->void:
	var origins:Dictionary={}
	for slot:int in [0,1,2]:
		if slot!=id:origins[slot]=game.lan._avatars[slot].actor.global_position
	var before:Vector3=game.session.visitor.global_position
	await barrier("three-movement-ready")
	await walk_live(.8,KEY_S if id==0 else KEY_W)
	verify(game.session.visitor.global_position.distance_to(before)>.4,"own player moves with actual gameplay input")
	mark_position(role+"-moved",game.session.visitor.global_position)
	for slot:int in origins:
		var filename:=str(NAMES[slot])+"-moved"
		verify(await wait(func()->bool:
			if not has_mark(filename) or not game.lan._avatars.has(slot):return false
			var at:Vector3=game.lan._avatars[slot].actor.global_position
			return at.distance_to(origins[slot])>.35 and at.distance_to(get_position(filename))<.75,16.),"both remote native avatar poses replicate, checked slot "+str(slot))
	await barrier("three-movement-complete")

func exercise_voice()->void:
	var frequencies:=[440.,620.,780.]
	# A fully active trio may open its normal input before the QA tone is
	# installed. Temporarily disable capture using the same production gate,
	# stage the test source, and reopen all three after the barrier.
	three.set_mic_permission(false)
	verify(three.session==game.session and not three.capturing and three.install_test_source(make_tone(frequencies[id])),"production trio mixer binds world and synthetic source before capture")
	var previous:Dictionary=three.output_packets_by_peer.duplicate()
	await barrier("three-voice-ready")
	three.set_mic_permission(true)
	for remote:int in [0,1,2]:
		if remote==id:continue
		var available:=await wait(func()->bool:return int(three.output_packets_by_peer.get(remote,0))>=int(previous.get(remote,0))+9,16.)
		verify(available,"trio mixer receives new production PCM packets from slot "+str(remote))
		var samples:AudioEffectCapture=three.test_output_probe(remote)
		if good(is_instance_valid(samples),"actual separate receiver mixer for slot "+str(remote)):
			var measured:=await rms(samples,frequencies[remote])
			# RMS tests audibility after distance/walls. The ratio verifies
			# lane identity independent of intended positional attenuation:
			# a clean sine contributes RMS = sqrt(2) * its Fourier bin.
			var identified:=sqrt(2.)*measured.y/maxf(.0001,measured.x)
			var lane:Dictionary=three._inputs.get(remote,{})
			var speaker:AudioStreamPlayer3D=lane.get("speaker")
			var distance:float=game.session.visitor.global_position.distance_to(game.lan._avatars[remote].actor.global_position)
			var audio_bus:=str(speaker.bus) if is_instance_valid(speaker) else "(missing)"
			var bus_idx:=AudioServer.get_bus_index(audio_bus)
			var detail:Dictionary=lane.get("profile",{})
			print("THREE_CODE_REAL_MIXER ",id," sender=",remote," rms_tone=",measured," expected_fraction=",identified,
				" distance_m=",distance," profile=",detail," generation=",lane.get("generation")," mode=",three._modes.get(remote),
				" bus=",audio_bus," bus_muted=",AudioServer.is_bus_mute(bus_idx) if bus_idx>=0 else true)
			verify(measured.x>.012 and identified>.72 and bus_idx>=0 and not AudioServer.is_bus_mute(bus_idx),"independently hears the correct peer's tone after spatial distance")
	verify(three.capturing and not game.proximity.capturing and not game.lan.voice._capturing,"exactly trio owns mic; no competing phone/proximity capture")
	await barrier("three-voice-verified")

func slot_absent(slot:int)->bool:
	return active_world() and game.lan.room_player_count()==2 and not game.lan.player_ready(slot) and not game.lan._avatars.has(slot)

func rejoin_step(slot:int)->bool:
	var step:="reattach-"+str(slot)
	if slot!=id:
		if not good(await wait(func()->bool:return has_mark(step+"-left") and slot_absent(slot),27.),"departed only target slot "+str(slot)):return false
		verify(identity_stays(),"survivor actor, game, and place survive departure")
		mark(role+"-"+step+"-alive",true)
		if not good(await wait(func()->bool:return three_ready() and has_mark(step+"-done"),71.),"same two survivors observe recovered slot "+str(slot)):return false
		verify(identity_stays(),"survivor actor, game, and place unchanged after new admission")
		return true
	var old:Vector3=game.session.visitor.global_position
	var old_yaw:float=game.session.visitor.yaw
	var car_at:Vector3=Vector3.INF
	if slot==2:
		if not await enter_and_drive_third():return false
		car_at=game.session.fleet.current.global_position
		old=game.session.visitor.global_position
		old_yaw=game.session.visitor.yaw
	if not good(await leave_world(),"guest returns to actual title by native world control"):return false
	mark(step+"-left",true)
	for survivor:int in [0,1,2]:
		if survivor==id:continue
		if not good(await wait(func()->bool:return has_mark(str(NAMES[survivor])+"-"+step+"-alive"),25.),"survivor still live while this slot disconnected"):return false
	if not good(await code_room(invite) and await wait(three_ready,65.),"same code admits same private guest again"):return false
	verify(game.lan.local_slot==slot,"restored original slot, not another guest's")
	verify(game.session.visitor.global_position.distance_to(old)<(.40 if slot==2 else .16) and absf(angle_difference(float(game.session.visitor.yaw),old_yaw))<.10,"preserved actual earlier position and facing")
	if slot==2:
		var f:Node=game.session.fleet
		verify(f.aboard and f.is_driver() and f.current==f.cars[2] and f.current.global_position.distance_to(car_at)<.40,"third car (Corolla) returns at moved position, with same driver/car controls")
	mark(step+"-done",true)
	return true

func enter_and_drive_third()->bool:
	var f:Node=game.session.fleet
	var car:RigidBody3D=f.cars[2]
	var actor:CharacterBody3D=game.session.visitor
	var at:Vector3=f.door_position(car,0)
	at.y=game.session.world.visit_floor_at(at.x,at.z)+.05
	# Deterministic approach to authored door. Boarding, controls and motion
	# still go through real interaction and the native chassis solver.
	actor.global_position=at;actor.last_safe_position=at;actor.velocity=Vector3.ZERO
	if not good(await wait(func()->bool:return f.selected==car and f.selected_seat==0,10.),"actual third-door action appears"):return false
	await touch(f.controls.action_centers()[&"context"])
	if not good(await wait(func()->bool:return f.is_driver() and f.current==car,8.),"actual door touch makes guest2 the third car's driver"):return false
	var start:Vector3=car.global_position
	native_input(KEY_W,true)
	await sleep_real(1.9)
	native_input(KEY_W,false);native_input(KEY_SPACE,true)
	await sleep_real(1.2)
	native_input(KEY_SPACE,false)
	verify(car.global_position.distance_to(start)>.6,"third car (Corolla) drives under the actual chassis and controls")
	mark_position("third-driven-position",car.global_position)
	return true

func scenario()->void:
	if role=="extra":
		await invalid_client();return
	if not await wait_for_two_guests():return
	if not good(await wait(three_ready,86.),"all three real worlds have two remote actors and four cars"):return
	id=game.lan.local_slot
	verify(id==NAMES.find(role) and game.session.fleet._own_lan_car()==id,"stable separate local slot and owned car")
	verify(two_remote_connected(),"actual WebRTC native peer topology connected, not WSS relay gameplay")
	for i in 4:
		var car:RigidBody3D=game.session.fleet.cars[i]
		verify(car.model_key==("opel_astra_g" if i<2 else "toyota_corolla_s_2012"),"expected vehicle family in town bay "+str(i))
	await exercise_movement()
	await exercise_voice()
	if role=="host":
		verify(await wait(func()->bool:return has_mark("three-bad-codes"),9.),"bad invite denial documented before fourth")
		mark("all-three-ready",true)
	if not good(await wait(func()->bool:return has_mark("three-fourth-denied"),30.),"fourth actual UI attempt did not affect current world"):return
	verify(three_ready(),"roster still contains precisely the same three authenticated players")
	capture_identity()
	if not await rejoin_step(1):return
	capture_identity()
	if not await rejoin_step(2):return
	if id!=2:
		var witness:=get_position("third-driven-position")
		verify(await wait(func()->bool:return witness.is_finite() and game.session.fleet.cars[2].global_position.distance_to(witness)<.8,10.),"surviving peer sees resumed third car (Corolla) at changed position")
	await barrier("three-resume-finished")
	if role=="host":
		verify(await leave_world(),"host closes the live room from real world menu")
		mark("three-host-closed",true)
	else:
		verify(await wait(func()->bool:return not active_world() and game.menu.visible,20.),"room closure returns actual guest to title")
	verify(await wait(func()->bool:return has_mark("three-expired-denied"),25.),"expired invite rejected after close")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["host","guest1","guest2","extra"]:quit(2);return
	role=args[0];directory=args[1]
	DirAccess.make_dir_recursive_absolute(directory)
	root.size=Vector2i(1280,720)
	game=LocalMain.new()
	game.name="OROMDistrict"
	root.add_child(game)
	current_scene=game
	await frames(8)
	three=game.get("three_proximity")
	if not is_instance_valid(three):
		printerr("Combined project lacks in-world three-way voice");quit(3);return
	await scenario()
	print("YOZGAND_THREE_CODE_WSS_NATIVE ",role," ",checks-failures,"/",checks)
	game.queue_free()
	await frames(35)
	quit(1 if failures else 0)
