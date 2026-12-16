extends SceneTree
## Exercise the real action handler after an ordinary approach: short context
## press, startup, drive, brake, exit, persistence over stream eviction.
const Main=preload("res://game/main.tscn")
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const Rural=preload("res://game/rural_layout.gd")
const ID:="pool_bogiston_01"
var game:Node3D
var park:Node3D
var result:Array[bool]=[]

func _initialize()->void:_run.call_deferred()

func check(label:String,ok:bool,detail:Variant=null)->bool:
	result.append(ok)
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
	return ok

func physics(n:int)->void:
	for _i in n:await physics_frame

func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func peek(id:String)->RigidBody3D:
	for car in get_nodes_in_group("orom_vehicle"):
		if car.get_meta("vehicle_id","")==id:return car
	return null

func player_at(p:Vector3)->void:
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.position=Vector3(p.x,Rural.walk_height(p.x,p.z)+.08,p.z)
	game.player.reset_motion()
	game._update_rural_observers()

func await_bay(id:String)->RigidBody3D:
	var until:=Time.get_ticks_msec()+12000
	while Time.get_ticks_msec()<until:
		var found:=peek(id)
		if is_instance_valid(found) and found.freeze:return found
		await process_frame
	return null

func aim(at:Vector3)->void:
	var offset:Vector3=at-game.player.camera.global_position
	game.player.yaw=atan2(-offset.x,-offset.z)
	game.player.pitch=atan2(offset.y,Vector2(offset.x,offset.z).length())

func _run()->void:
	root.size=Vector2i(1280,720)
	game=Main.instantiate();game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	Engine.max_fps=0
	park=game.products.parking
	# Open road on the opposite side of the driver's bay. No car was directly
	# constructed, teleported, enabled, granted or selected by this fixture.
	player_at(Vector3(-248,0,754))
	var car:=await await_bay(ID)
	if not check("normal Main parks a usable sedan",is_instance_valid(car) and car.guest_access and car.get_meta("vehicle_kind","")=="sedan",park.diagnostics()):
		await finish()
		return
	var p:=car.global_position
	var door:Node3D=car.doors[0]
	var target:Vector3=door.interaction_point()-car.global_basis.x*1.02
	game.player.enabled=true
	game.player.set_physics_process(true)
	game.player.first_person=true
	key(KEY_W,true)
	var approached:=false
	for _i in 430:
		var delta:Vector3=target-game.player.global_position
		delta.y=0
		if delta.length()<.28:
			approached=true
			break
		game.player.yaw=atan2(-delta.x,-delta.z)
		await physics_frame
	key(KEY_W,false)
	await physics(12)
	for _i in 24:
		aim(door.interaction_point())
		await physics_frame
	game.interaction.refresh_context()
	var at_handle:bool=approached and game.interaction.target==door and game.interaction.action==&"vehicle_enter"
	if not check("ordinary walking reaches the actual driver door context",at_handle,
			{"action":game.interaction.action,"player":game.player.global_position,"door":door.interaction_point()}):
		await finish()
		return
	key(KEY_E,true)
	await physics(2)
	key(KEY_E,false)
	await physics(104)
	if not check("short context press boards real driver with four legacy slots untouched",
			game.products.vehicle==car and game.products.seat==0 and not car.freeze
			and car.seat_of(game.player)==0 and game.products.fleet.size()==4):
		await finish()
		return
	key(KEY_W,true)
	await physics(124)
	key(KEY_W,false)
	key(KEY_SPACE,true)
	await physics(115)
	key(KEY_SPACE,false)
	var metres:=Vector2(car.global_position.x-p.x,car.global_position.z-p.z).length()
	check("normal throttle moves real vehicle and brake stops",metres>1.5 and car.movement_speed()<1.16,
		{"m":metres,"speed":car.movement_speed()})
	key(KEY_E,true)
	await physics(2)
	key(KEY_E,false)
	await physics(106)
	var left:bool=game.products.seat<0 and car.occupants.is_empty() and game.player.is_on_floor()
	check("ordinary exit restores real player and brakes parked car",left,game.player.global_position)
	var parked_position:=car.global_position
	if left:
		player_at(Vector3(-253,0,974))
		var through:=Time.get_ticks_msec()+4500
		while through>Time.get_ticks_msec() and is_instance_valid(peek(ID)):
			await process_frame
		var save:Dictionary=game.world_save.saved_vehicle(ID)
		check("moved car retires through real park checkpoint",not is_instance_valid(peek(ID))
			and not save.is_empty() and save.transform.origin.distance_to(parked_position)<.40)
		if not save.is_empty():
			var saved_pos:Vector3=save.transform.origin
			player_at(saved_pos+Vector3(8,0,9))
			var resumed:=await await_bay(ID)
			check("ordinary revisit restores the same moved car instead of resetting the bay",
				is_instance_valid(resumed) and resumed.global_position.distance_to(saved_pos)<.40
				and resumed.get_meta("vehicle_id","")==ID)
	await finish()

func finish()->void:
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1700
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:
		await process_frame
	var passed:=result.all(func(flag):return flag)
	game.queue_free()
	await physics(10)
	print("OROM_PARKED_FLEET_DRIVE_", "OK" if passed else "FAIL")
	quit(0 if passed else 1)
