extends SceneTree
## Two complete worlds: actual owner borrowing, independent cars and real ENet.
## Fixture staging positions people; entry, input, authority and exits are real.
const Scene=preload("res://game/main.tscn")
var role: String
var port: int
var game: Node3D
var product: Node
var lan: Node
var checks: Array[Dictionary]=[]
var messages: Array[String]=[]
var loan_responses: Array[String]=[]
var started:=0
var _last_say:=-1000

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	role=args[0]
	port=int(args[1])
	started=Time.get_ticks_msec()
	run.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec()-started>140000: quit(2)
	return false

func check(value: bool,label: String,detail: Variant="") -> void:
	checks.append({"test":label,"passed":value,"detail":str(detail)})
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))

func wait_for(condition: Callable,seconds:=9.0) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000)
	while not condition.call() and Time.get_ticks_msec()<deadline: await process_frame
	return condition.call()

func frames(count: int) -> void:
	for i in count: await physics_frame

func key(code: Key,pressed: bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func say(id: int,message: String) -> void:
	# Respect the production chat rate limit; phase coordination is real chat.
	while Time.get_ticks_msec()-_last_say<230: await process_frame
	_last_say=Time.get_ticks_msec()
	check(lan.send_message(id,message)==OK,"Real phase message: "+message)

func stand(at: Vector3) -> void:
	game.player.global_position=at
	game.player.reset_motion()
	await frames(20)
	product._publish_player()

func door(car: RigidBody3D,index:=0) -> void:
	var at: Vector3=car.global_transform*Vector3(-1.7 if index%2==0 else 1.7,0,0.1 if index<2 else 1.2)
	at.y=game._shore_height(at.x,at.z)+0.045
	await stand(at)

func borrow_context(owner: Node3D) -> void:
	game.player.first_person=true
	await frames(3)
	var difference: Vector3=owner.global_position+Vector3.UP*1.05-game.player.camera.global_position
	game.player.yaw=atan2(-difference.x,-difference.z)
	game.player.pitch=clampf(asin(difference.normalized().y),-1.18,0.68)
	await frames(16)
	game.interaction.refresh_context()
	check(game.interaction.target==owner and game.interaction.action==&"borrow_vehicle","Actual owner context exposes borrow action on this peer",[str(game.interaction.target),str(game.interaction.action)])
	game._handle_action(&"borrow_vehicle")

func run() -> void:
	Engine.max_fps=60
	root.size=Vector2i(1280,720)
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	product=game.products
	lan=product.lan
	lan.chat_received.connect(func(value:Dictionary):messages.append(str(value.text)))
	game.village.subtitle_requested.connect(func(text:String,_speaker:String,_duration:float):loan_responses.append(text))
	await frames(40)
	check(game.initialized and product.fleet.size()==4 and game.village.humans.size()==6,"Complete village main scene has four cars and six Sarband residents")
	if product.fleet.size()!=4: await finish();return
	check(product.fleet[0].get_meta("vehicle_id")=="beach" and product.fleet[1].get_meta("vehicle_id")=="family_01_car" and product.fleet[2].get_meta("vehicle_id")=="family_03_car","Fleet IDs are stable despite scene creation order")
	if role=="host": await host_run()
	else: await client_run()
	await finish()

func finish() -> void:
	lan.leave()
	await frames(3)
	check(product.fleet.slice(1).all(func(car):return not car.guest_access),"Leaving session restores unborrowed offline household cars")
	var transport_metrics:Dictionary=lan.metrics.duplicate()
	var protocol:int=lan.PROTOCOL_VERSION
	var playback_refs:Array[WeakRef]=[]
	for type in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for output in game.find_children("*",type,true,false):
			if output.has_stream_playback():playback_refs.append(weakref(output.get_stream_playback()))
	game.queue_free()
	await frames(3)
	# The full scene retains actual car/door audio. Godot's mixer asynchronously
	# retires stopped Vorbis playbacks after the nodes exit; three fast frames
	# alone may end before that real retirement (observed open.ogg at teardown).
	var drain_until:=Time.get_ticks_msec()+1000
	while playback_refs.any(func(ref):return ref.get_ref()!=null) and Time.get_ticks_msec()<drain_until:await process_frame
	check(playback_refs.all(func(ref):return ref.get_ref()==null),"Teardown retires actual native audio playbacks within a bounded window")
	var passed:=checks.all(func(value):return value.passed)
	DirAccess.make_dir_recursive_absolute("res://build/fleet-lan")
	var report={"role":role,"passed":passed,"checks":checks,"protocol":protocol,"world_raw_bytes":transport_metrics.world_raw_bytes,"world_wire_bytes":transport_metrics.world_wire_bytes,"scope":"Two native headless production main scenes and real loopback ENet; staged positions, actual loan/entry/controls/exit. No physical Android pair."}
	var file:=FileAccess.open("res://build/fleet-lan/"+role+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"));file.close()
	print("OROM_FLEET_LAN_PEER_OK" if passed else "OROM_FLEET_LAN_PEER_FAILED")
	quit(0 if passed else 1)

func host_run() -> void:
	# Keep borrowing targets still in this networking fixture. Village activity
	# simulation/pathfinding is exercised independently by village_residents_test.
	for resident in game.village.humans: resident.set_physics_process(false)
	game.village.set_process(false)
	check(lan.host("FLEET_HOST",port)==OK,"Host opens actual fleet session")
	check(await wait_for(func():return lan.peers.size()==2,18.0),"Client joins production village")
	if lan.peers.size()!=2:return
	var client:=0
	for id in lan.peers:
		if int(id)!=1:client=int(id)
	check(await wait_for(func():return product.remote_guests.has(client)),"Host has remote actor for authorization")
	check(await wait_for(func():return messages.has("FLEET_NEAR_OWNER")),"Client staged at actual owner")
	var owner: Node3D=product._owner_by_id("navruz")
	check(await wait_for(func():return product.remote_guests[client].global_position.distance_to(owner.global_position)<2.8 and product.remote_guests[client].global_position.distance_to(lan.player_states[client].position)<0.04),"Host observes settled current client proximity")
	var wall:=StaticBody3D.new()
	wall.collision_layer=1
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new();box.size=Vector3(3.0,2.6,0.18);shape.shape=box
	wall.add_child(shape);game.add_child(wall)
	wall.global_position=(owner.global_position+product.remote_guests[client].global_position)*0.5+Vector3.UP*1.2
	await frames(3)
	var blocker_query:=PhysicsRayQueryParameters3D.create(product.remote_guests[client].global_position+Vector3.UP*1.3,owner.global_position+Vector3.UP*1.3,1|16)
	var blocker_hit: Dictionary=game.get_world_3d().direct_space_state.intersect_ray(blocker_query)
	check(not blocker_hit.is_empty() and blocker_hit.collider==wall,"Fixture wall actually occludes the settled authoritative request ray",blocker_hit)
	await say(client,"FLEET_WALL_READY")
	check(await wait_for(func():return messages.has("FLEET_WALL_DENIED")),"Client observes blocked borrowing")
	check(not product.fleet[1].guest_access,"Actual wall blocks remote loan grant")
	wall.queue_free();await frames(3)
	await say(client,"FLEET_LOAN_READY")
	check(await wait_for(func():return product.fleet[1].guest_access),"Explicit near-owner request grants only first household car")
	check(not product.fleet[2].guest_access,"Another household remains locked")
	var other: Node3D=product._owner_by_id("bahrom")
	await stand(other.global_position+Vector3(0,0,2.15))
	await borrow_context(other)
	check(product.fleet[2].guest_access,"Local host asks second owner through same validated loan path")
	await say(client,"FLEET_BOARD")
	await door(product.fleet[2])
	check(product.fleet[2].doors[0].use(game.player,&"vehicle_enter"),"Host requests actual second household driver seat")
	check(await wait_for(func():return product.seat==0 and product.vehicle==product.fleet[2] and not product.transition),"Host entry selects correct active car and local seat")
	check(await wait_for(func():return messages.has("FLEET_DRIVER_READY")),"Client entry completes in different household car")
	check(lan.seat_owners.get(8)==1 and lan.seat_owners.get(4)==client,"Global driver ownership is independent across cars")
	check(product.fleet[1].seat_of(product.remote_guests[client])==0 and product.fleet[2].seat_of(game.player)==0,"Actual occupants attach to their own bodies")
	var first_start: Vector3=product.fleet[1].global_position
	var second_start: Vector3=product.fleet[2].global_position
	await say(client,"FLEET_DRIVE")
	key(KEY_W,true)
	check(await wait_for(func():return product.fleet[1].movement_speed()>1.3 and product.fleet[2].movement_speed()>1.3),"Two real rigid bodies accelerate from two independent drivers")
	check(product.fleet[0].occupants.is_empty() and absf(product.fleet[0].throttle)<0.001,"Remote controls never drive the beach car")
	check(await wait_for(func():return messages.has("FLEET_MOVING_REJECTED")),"Client receives moving-car release rejection")
	await say(client,"FLEET_PAUSE_INPUT")
	check(await wait_for(func():return messages.has("FLEET_INPUT_PAUSED")),"Remote control datagrams stop for watchdog proof")
	await frames(50)
	check(absf(product.fleet[1].throttle)<0.001 and product.fleet[1].brake_input>0.99,"Independent watchdog brakes only the silent client's car")
	check(product.fleet[2].throttle>0.5,"Other local driver keeps control during remote watchdog")
	key(KEY_W,false);key(KEY_SPACE,true)
	await say(client,"FLEET_BRAKE")
	check(await wait_for(func():return product.fleet[1].movement_speed()<1.2 and product.fleet[2].movement_speed()<1.2),"Both cars stop under their own brakes")
	key(KEY_SPACE,false)
	check(product.fleet[1].global_position.distance_to(first_start)>0.7 and product.fleet[2].global_position.distance_to(second_start)>0.7,"Both cars travel physically in the host world")
	await say(client,"FLEET_EXIT")
	product.handle_action(&"exit_vehicle")
	check(await wait_for(func():return product.seat==-1 and not product.transition),"Host exits its active household car")
	check(await wait_for(func():return messages.has("FLEET_EXITED")),"Client completes authoritative exit ACK")
	check(lan.seat_owners.is_empty(),"No cross-car reservations remain after exits")
	await say(client,"FLEET_RECONNECT")
	check(await wait_for(func():return messages.has("FLEET_REJOINED"),18.0),"A new connection restores host loans and all-car snapshots")
	check(lan.metrics.world_raw_bytes<lan.MAX_WORLD_BYTES and lan.metrics.world_wire_bytes>0,"Full village snapshot fits bounded compressed transport",lan.metrics)
	var rejoined:=0
	for id in lan.peers:
		if int(id)!=1:rejoined=int(id)
	await say(rejoined,"FLEET_DONE")
	check(await wait_for(func():return lan.peers.size()==1),"Disconnect clears remote fleet actors and claims")

func client_run() -> void:
	check(lan.join("127.0.0.1","FLEET_CLIENT",port)==OK,"Client connects with real loopback ENet")
	check(await wait_for(func():return lan.state=="connected",18.0),"Client receives authoritative session")
	if lan.state!="connected":return
	check(await wait_for(func():return product.world_target.get("vehicles",[]).size()==4),"All four car states are replicated")
	check(product.fleet.all(func(car):return not car.network_authority and car.freeze),"Every client car disables conflicting physics")
	check(not game.village.humans[0].is_physics_processing(),"Village replica disables local AI")
	lan.request_seat(4)
	product._request_loan.rpc_id(1,"not_an_owner")
	await frames(35)
	check(product.seat==-1 and not product.fleet[1].guest_access,"Remote locked-seat and fabricated-owner requests grant nothing")
	var owner: Node3D=product._owner_by_id("navruz")
	await stand(owner.global_position+Vector3(0,0,2.15))
	await say(1,"FLEET_NEAR_OWNER")
	check(await wait_for(func():return messages.has("FLEET_WALL_READY")),"Real occluder is ready")
	await borrow_context(owner)
	await frames(65)
	check(not product.fleet[1].guest_access,"Borrowing through a real wall is rejected")
	check(loan_responses.any(func(text):return text.begins_with("Каме мунтазир")),"Rejected host loan returns a real owner refusal without granting access")
	await say(1,"FLEET_WALL_DENIED")
	check(await wait_for(func():return messages.has("FLEET_LOAN_READY")),"Clear owner interaction is ready")
	await borrow_context(owner)
	check(await wait_for(func():return product.fleet[1].guest_access),"Validated host loan reaches client")
	check(await wait_for(func():return loan_responses.any(func(text):return text.begins_with("Албатта."))),"Successful host loan returns separate affirmative owner feedback")
	check(owner.lending_offer().is_empty(),"Loan action disappears after actual grant")
	check(await wait_for(func():return messages.has("FLEET_BOARD") and product.fleet[2].guest_access),"Second owner's separate grant replicates")
	await door(product.fleet[1])
	check(product.fleet[1].doors[0].use(game.player,&"vehicle_enter"),"Client uses first household car's real door")
	check(await wait_for(func():return product.seat==0 and product.vehicle==product.fleet[1] and not product.transition),"Client enters correct driver seat after authoritative grant")
	check(lan.seat_owners.get(4)==lan.local_peer_id() and game.controls.driver_controls,"Client HUD and global seat agree")
	lan.request_seat(8);await frames(20)
	check(lan.peer_seat(lan.local_peer_id())==4,"A client cannot switch directly into another occupied car")
	await say(1,"FLEET_DRIVER_READY")
	check(await wait_for(func():return messages.has("FLEET_DRIVE")),"Independent driving starts")
	key(KEY_W,true)
	check(await wait_for(func():return product.fleet[1].movement_speed()>1.3),"Client receives movement of its remotely simulated car")
	lan.release_seat();await frames(20)
	check(lan.peer_seat(lan.local_peer_id())==4 and product.seat==0,"Raw moving release cannot bypass host speed gate")
	await say(1,"FLEET_MOVING_REJECTED")
	check(await wait_for(func():return messages.has("FLEET_PAUSE_INPUT")),"Watchdog phase begins")
	key(KEY_W,false)
	product._paused=true
	await say(1,"FLEET_INPUT_PAUSED")
	check(await wait_for(func():return messages.has("FLEET_BRAKE")),"Host observes independent watchdog")
	product._paused=false
	key(KEY_SPACE,true)
	check(await wait_for(func():return messages.has("FLEET_EXIT") and product.fleet[1].movement_speed()<1.2),"Stop reaches the correct replica")
	key(KEY_SPACE,false)
	product.handle_action(&"exit_vehicle")
	check(await wait_for(func():return product.seat==-1 and not product._awaiting_exit),"Client exit waits for ACK and restores on-foot state")
	await frames(2)
	check(not game.player.collision_shape.disabled and not game.controls.vehicle_mode,"Body collision and ordinary HUD return")
	await say(1,"FLEET_EXITED")
	check(await wait_for(func():return messages.has("FLEET_RECONNECT")),"Reconnect phase arrives")
	lan.leave();await frames(10)
	check(not product.fleet[1].guest_access and not product.fleet[2].guest_access,"Leaving does not persist borrowed remote permissions")
	check(product.fleet.all(func(car):return car.network_authority),"All cars return to standalone authority")
	check(lan.join("127.0.0.1","FLEET_CLIENT",port)==OK,"Same player reconnects explicitly")
	check(await wait_for(func():return lan.state=="connected" and product.fleet[1].guest_access and product.fleet[2].guest_access,18.0),"Late snapshot restores current host loans")
	check(await wait_for(func():return product.world_target.get("vehicles",[]).size()==4 and product.world_target.get("village",{}).get("people",[]).size()==6),"Late join receives complete fleet and household people")
	await say(1,"FLEET_REJOINED")
	check(await wait_for(func():return messages.has("FLEET_DONE")),"Host acknowledges complete shared world")
