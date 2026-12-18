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

func joined()->bool:
	return is_instance_valid(game.session) and game.session.active() and game.lan.phase=="playing"
func mark_position(name:String,p:Vector3)->void:
	mark(name,[p.x,p.y,p.z])
func get_position(name:String)->Vector3:
	var a:Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(name)))
	return Vector3(a[0],a[1],a[2]) if a is Array and a.size()==3 else Vector3.INF
func enter_address()->bool:
	if not await tap("FriendButton"):return false
	var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
	input.text=address
	return await tap("JoinButton")
func scenario()->void:
	if role=="host":
		verify(await tap("FriendButton") and await tap("HostButton"),"host starts actual LAN lobby through touch")
		mark("host-listening",true)
		if not await wait(func()->bool:return game.lan.guest_count()==2,28.):verify(false,"two real guests admitted");return
		verify(await tap("LobbyStartButton"),"host starts three-player world")
	elif role=="guest1":
		if not await wait(func()->bool:return has_mark("host-listening"),16.):verify(false,"host appears");return
		verify(await enter_address(),"first guest opens and joins native lobby")
		verify(await wait(func()->bool:return game.lan.phase=="lobby" or joined(),15.),"first guest was admitted")
		mark("first-in-lobby",true)
	elif role=="guest2":
		if not await wait(func()->bool:return has_mark("first-in-lobby"),18.):verify(false,"first joins before second");return
		verify(await enter_address(),"second guest opens and joins same native lobby")
	else:
		if not await wait(func()->bool:return has_mark("all-worlds-ready"),55.):verify(false,"full room before fourth attempt");return
		verify(await enter_address(),"fourth attempts actual LAN join")
		await sleep_real(3.)
		verify(not joined() and game.lan.phase!="lobby" and game.lan.local_slot==-1,"fourth player cannot acquire a slot")
		mark("fourth-refused",true)
		return
	var ready:=await wait(func()->bool:
		return joined() and game.lan.room_player_count()==3 and game.lan._avatars.size()==2 and is_instance_valid(game.session.fleet) and game.session.fleet.parking_ready and game.session.fleet.cars.size()==3 and game.lan.received_car_snapshots>=2,50.)
	verify(ready,"all three native worlds load with two actors, three Opels, and vehicle snapshots")
	if not ready:return
	var s:CanvasLayer=game.session
	var f:Node3D=s.fleet
	var expected:={"host":0,"guest1":1,"guest2":2}[role] as int
	verify(game.lan.local_slot==expected and f._own_lan_car()==expected,"unique stable own car slot")
	verify(f.failures.is_empty() and f.cars.all(func(c:RigidBody3D)->bool:return c.model_key=="opel_astra_g" and c.get_meta("paint_id")=="gray"),"three parked originals share premium Astra gray assets without overlap")
	verify(not game.lan.phone_ready(),"three-player audio correctly not offered as one-to-one")
	mark_position(role+"-spawn",s.visitor.global_position)
	if not await wait(func()->bool:return has_mark("host-spawn") and has_mark("guest1-spawn") and has_mark("guest2-spawn"),12.):verify(false,"spawn reports arrived");return
	var spawns:=[get_position("host-spawn"),get_position("guest1-spawn"),get_position("guest2-spawn")]
	verify(spawns[0].distance_to(spawns[1])>1.6 and spawns[0].distance_to(spawns[2])>1.6 and spawns[1].distance_to(spawns[2])>1.6,"three independent collision-checked spawn points")
	mark(role+"-world-ready",true)
	if role=="host":
		if not await wait(func()->bool:return has_mark("guest1-world-ready") and has_mark("guest2-world-ready"),8.):verify(false,"lobby world synchronization");return
		mark("all-worlds-ready",true)
	var car:RigidBody3D=f.cars[0]
	if role=="host":
		var y:Dictionary=f._ground(Vector2(-159.,-54.))
		car.global_transform=Transform3D(Basis(Vector3.UP,-PI*.5),y.position-car.get_visual_datum_local_m()+Vector3.UP*.018)
		car.resume_after_recovery(car.global_position)
		await approach(f,car,0)
		verify(await control_tap(&"context") and f.is_driver(),"host drives only its own Opel")
		mark_position("driver",car.global_position)
		if not await wait(func()->bool:return has_mark("rider1") and has_mark("rider2"),19.):verify(false,"two passengers confirmed");return
		verify(f.friend_passenger_anchor(1).origin.is_finite() and f.friend_passenger_anchor(2).origin.is_finite() and f.friend_passenger_anchor(1).origin.distance_to(f.friend_passenger_anchor(2).origin)>.50,"two independently authorized seats in one car")
		verify(control_touch(&"accelerate",true,11),"host applies real touch acceleration")
		verify(await wait(func()->bool:return car.linear_velocity.length()>2.2,8.),"only driver moves shared Opel")
		control_touch(&"brake",true,12);control_touch(&"accelerate",false,11)
		verify(await wait(func()->bool:return car.linear_velocity.length()<.45,6.),"brakes to a safe stop")
		mark("driver-stopped",true)
		verify(await wait(func()->bool:return has_mark("guest1-out") and has_mark("guest2-out"),13.),"both passengers can exit")
		verify(f.is_driver() and not car.freeze,"passenger exit never parks or steals host vehicle")
		control_touch(&"brake",false,12)
	elif expected in [1,2]:
		if not await wait(func()->bool:return has_mark("driver") and car.global_position.distance_to(get_position("driver"))<.25,14.):verify(false,"host car snapshot relayed");return
		if expected==2:
			await approach(f,car,3)
			verify(await control_tap(&"context") and await wait(func()->bool:return f.is_friend_passenger() and f.seat_index==3,4.),"second guest boards actual rear-right door first")
			mark("rider2",true)
		else:
			if not await wait(func()->bool:return has_mark("rider2"),7.):verify(false,"guest2 reserves target seat first");return
			await approach(f,car,3)
			await control_tap(&"context")
			await sleep_real(.55)
			verify(not f.aboard,"same remote seat cannot be occupied by both guests")
			await approach(f,car,1)
			verify(await control_tap(&"context") and await wait(func()->bool:return f.is_friend_passenger() and f.seat_index==1,4.),"first guest boards distinct front-right door")
			mark("rider1",true)
		verify(not f.is_driver() and car.freeze and not s.visit_controls.driver_controls,"passenger no driving rights or active proxy")
		verify(await wait(func()->bool:return car.global_position.distance_to(get_position("driver"))>.6,10.),"host car moves both guests through real snapshots")
		var peer_slot:=2 if expected==1 else 1
		verify(game.lan._avatars.has(peer_slot) and game.lan._avatars[peer_slot].actor.visible and game.lan._avatars[peer_slot].actor.global_position.distance_to(car.global_position)<3.,"both guests can see each other aboard the host car")
		verify(await wait(func()->bool:return has_mark("driver-stopped"),10.),"exit waits for host to stop")
		await sleep_real(.60)
		verify(await control_tap(&"exit_vehicle") and not f.aboard,"remote passenger exits safely via actual touch")
		mark(role+"-out",true)
	if role=="guest1":
		if not await wait(func()->bool:return has_mark("guest2-out"),12.):verify(false,"retained world synchronized before rejoin");return
		# Move to an actual clear foot position, away from the other rider's
		# adjacent exit: production guards correctly refuse occupied receipts.
		var save:=Vector3(-172.,0.,-58.)
		save.y=s.world.visit_floor_at(save.x,save.z)+.07
		s.visitor.global_position=save;s.visitor.last_safe_position=save;s.visitor.velocity=Vector3.ZERO
		await sleep_real(.4)
		save=s.visitor.global_position
		mark_position("guest1-old-save",save)
		await sleep_real(.25)
		game.return_to_menu()
		if not await wait(func()->bool:return game.menu.visible and game.lan.role.is_empty(),9.):verify(false,"guest1 leaves cleanly");return
		mark("guest1-left",true)
		if not await wait(func()->bool:return has_mark("guest2-still-live"),10.):verify(false,"guest2 remains connected");return
		verify(await enter_address(),"guest1 uses the same Join button and private ticket")
		verify(await wait(func()->bool:return joined() and game.lan.local_slot==1 and game.lan.room_player_count()==3,40.),"guest1 restores its own reserved slot, never guest2's")
		if joined():verify(game.session.visitor.global_position.distance_to(save)<1.1,"guest1 checkpoint restored safely, not default spawn")
		mark("guest1-rejoined",true)
	else:
		verify(await wait(func()->bool:return has_mark("guest1-left") and game.lan.room_player_count()==2,12.),"other guest leaves only its own slot")
		verify(game.session==s and game.lan.phone_ready(),"survivor world stays playable and standard two-player audio is available")
		if role=="guest2":mark("guest2-still-live",true)
		verify(await wait(func()->bool:return has_mark("guest1-rejoined") and game.lan.room_player_count()==3,45.),"same existing world sees the recovered player")
	verify(await wait(func()->bool:return has_mark("fourth-refused"),9.),"fourth join refusal proved")
	mark(role+"-finished",true)
	await wait(func()->bool:return has_mark("host-finished") and has_mark("guest1-finished") and has_mark("guest2-finished"),10.)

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

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or args[0] not in ["host","guest1","guest2","extra"]:quit(2);return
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
	print("YOZGAND_THREE_LAN_NATIVE ",role," ",checks-failures,"/",checks)
	if is_instance_valid(game):game.queue_free()
	await frames(30)
	quit(1 if failures else 0)
