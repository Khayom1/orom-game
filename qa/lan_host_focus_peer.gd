extends SceneTree
## Real ENet/full-main regression. Only player staging and application
## notifications are fixture actions; packets use the ordinary driver input.
const Scene=preload("res://game/main.tscn")
const SOURCES:=["project.godot","game/main.gd","game/product_world.gd","game/lan_session.gd","game/vehicle.gd"]
const PEER_LIMIT_MS:=90000
var role:="host"
var port:=0
var directory:=""
var started:=0
var finished:=false
var game:Node3D
var product:Node
var lan:Node
var car:RigidBody3D
var peer:=0
var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var acknowledgments:Dictionary={}
var received:Array[Dictionary]=[]
var done:=false
var done_ack_id:=""
var sequence:=0
var last_chat:=0
var sources:Dictionary={}

func _initialize() -> void:
	var arguments:=OS.get_cmdline_user_args()
	if arguments.size()!=3 or arguments[0] not in ["host","client"]:
		quit(2);return
	role=arguments[0];port=int(arguments[1]);directory=arguments[2]
	started=Time.get_ticks_msec()
	for path:String in SOURCES:sources[path]=FileAccess.get_sha256("res://"+path)
	run.call_deferred()

func _process(_delta:float) -> bool:
	if not finished and Time.get_ticks_msec()-started>PEER_LIMIT_MS:
		check(false,"bounded peer deadline")
		finished=true;finish.call_deferred()
	return false

func check(ok:bool,label:String,detail:Variant="") -> void:
	checks.append({"passed":ok,"label":label,"detail":detail})
	print("OROM_HOST_FOCUS_CHECK ",JSON.stringify(checks[-1]))
	_write_progress(false)

func wait_for(condition:Callable,seconds:float=8.0) -> bool:
	var until:=Time.get_ticks_msec()+int(seconds*1000.0)
	while not finished and not condition.call() and Time.get_ticks_msec()<until:await process_frame
	return not finished and bool(condition.call())

func frames(count:int) -> void:
	for i in count:await physics_frame

func key(pressed:bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=KEY_W;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func chat(id:int,message:String) -> bool:
	while Time.get_ticks_msec()-last_chat<250 and not finished:await process_frame
	last_chat=Time.get_ticks_msec()
	var ok:bool=lan.send_message(id,message)==OK
	check(ok,"real phase message "+message)
	return ok

func _on_chat(row:Dictionary) -> void:
	var value:=str(row.get("text",""))
	if role=="host" and value.begins_with("HF_ACK:"):
		acknowledgments[value.trim_prefix("HF_ACK:")]=true
	elif role=="client" and value.begins_with("HF_CMD:"):
		var fields:=value.split(":")
		if fields.size()==4:_client_command.call_deferred(fields[2],fields[3])
	elif role=="client" and value.begins_with("HF_RELEASE:"):
		var release_id:=value.trim_prefix("HF_RELEASE:")
		var matched:bool=not done and not done_ack_id.is_empty() and release_id==done_ack_id
		check(matched,"host confirms DONE receipt before client disconnect",{"command_id":release_id,"acknowledged_command_id":done_ack_id})
		if matched:done=true

func _client_command(id:String,command:String) -> void:
	if command=="DRIVE":
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		key(true)
	elif command=="QUIET":
		key(false)
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	elif command=="DONE":
		key(false)
	else:
		check(false,"known host phase",command);return
	await frames(3)
	if command=="DRIVE":
		var captured:bool=bool(game.controls.keyboard_keys.get(KEY_W,false))
		var ordinary:Vector3=game.controls.drive_input()
		check(captured and ordinary.x>.5 and ordinary.z<.1,"actual W key reaches normal driver controls",{"command_id":id,"keyboard_w":captured,"throttle":ordinary.x,"brake":ordinary.z})
	var ack_sent:bool=await chat(1,"HF_ACK:"+id)
	if command=="DONE" and ack_sent:done_ack_id=id

func command(value:String) -> bool:
	sequence+=1
	var id:=str(sequence)
	if not await chat(peer,"HF_CMD:"+role+":"+id+":"+value):return false
	var ok:bool=await wait_for(func():return acknowledgments.has(id))
	check(ok,"acknowledged client "+value,id)
	return ok

func app_event(value:int) -> void:
	root.propagate_notification(value)

func sample(label:String,seconds:float,blocked:bool) -> void:
	var until:=Time.get_ticks_msec()+int(seconds*1000.0)
	var before_count:=received.size()
	var before_stamp:int=int(product._fleet_control_times.get(0,0))
	var max_throttle:=0.0
	var minimum_brake:=1.0
	var ticks:=0
	while not finished and Time.get_ticks_msec()<until:
		await process_frame
		max_throttle=maxf(max_throttle,absf(car.throttle))
		minimum_brake=minf(minimum_brake,car.brake_input)
		ticks+=1
	var after_stamp:int=int(product._fleet_control_times.get(0,0))
	var observation:Dictionary={"phase":label,"blocked":blocked,"app_paused":product._application_paused,"app_focused":product._application_focused,"product_paused":product._paused,"frames":ticks,"received_before":before_count,"received_after":received.size(),"stamp_before":before_stamp,"stamp_after":after_stamp,"max_abs_throttle":max_throttle,"minimum_brake":minimum_brake,"owner":lan.seat_owners.get(0,0),"peer":peer,"speed_mps":car.movement_speed(),"position":car.global_position}
	observations.append(observation)
	check(ticks>0,"actual observation frames "+label,observation)
	check(int(lan.seat_owners.get(0,0))==peer and car.seat_of(product.remote_guests.get(peer))==0,"foreground policy preserves legitimate seat "+label)
	if blocked:
		var propulsion:=false
		for index in range(before_count,received.size()):
			propulsion=propulsion or (int(received[index].id)==peer and float(received[index].gas)>.5 and float(received[index].brake)<.1)
		check(product._paused and received.size()>before_count and propulsion,"blocked host still receives real valid driver packets "+label,observation)
		check(max_throttle<=.001 and minimum_brake>=.999,"blocked host refuses propulsion and holds brake "+label,observation)
		check(after_stamp==before_stamp,"blocked packets do not refresh control timestamp "+label,observation)
	else:
		check(not product._paused and received.size()==before_count,"foreground quiet interval has no new control packet "+label,observation)
		check(max_throttle<=.001 and minimum_brake>=.999 and after_stamp==before_stamp,"foreground never replays blocked input "+label,observation)

func drive(label:String) -> bool:
	var before:=received.size()
	if not await command("DRIVE"):return false
	var ok:bool=await wait_for(func():return received.size()>before and car.throttle>.5 and car.brake_input<.1)
	check(ok,"fresh authorized foreground packet drives "+label,{"received":received.size()-before,"throttle":car.throttle,"brake":car.brake_input})
	return ok

func quiet() -> bool:
	if not await command("QUIET"):return false
	var stable_since:=Time.get_ticks_msec()
	var count:=received.size()
	var until:=Time.get_ticks_msec()+3000
	while Time.get_ticks_msec()<until:
		await process_frame
		if received.size()!=count:count=received.size();stable_since=Time.get_ticks_msec()
		if Time.get_ticks_msec()-stable_since>=300:return true
	check(false,"client control silence drains in bounded time")
	return false

func host_run() -> void:
	check(lan.host("HOST_FOCUS",port)==OK,"actual host socket opens")
	if not await wait_for(func():return lan.peers.size()==2,20):check(false,"client joins");return
	for id in lan.peers:
		if id!=1:peer=id
	if not await wait_for(func():return int(lan.seat_owners.get(0,0))==peer and product.remote_guests.has(peer) and car.seat_of(product.remote_guests[peer])==0 and acknowledgments.has("READY_DRIVER"),20):
		check(false,"ordinary client entry reaches authoritative driver seat");return
	check(acknowledgments.has("READY_DRIVER"),"client ready for driver input acknowledged")
	check(car.network_authority and not car.freeze,"host retains real rigid-body authority")
	if not await drive("initial"):return
	app_event(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await sample("focus-out",.75,true)
	app_event(Node.NOTIFICATION_APPLICATION_PAUSED)
	app_event(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	app_event(Node.NOTIFICATION_APPLICATION_RESUMED)
	await sample("resumed-but-unfocused",.65,true)
	if not await quiet():return
	app_event(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await sample("first-foreground-no-packet",.35,false)
	if not await drive("after-first-release"):return
	app_event(Node.NOTIFICATION_APPLICATION_PAUSED)
	await sample("app-paused",.65,true)
	app_event(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	app_event(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	app_event(Node.NOTIFICATION_APPLICATION_PAUSED)
	await sample("focused-but-paused",.65,true)
	if not await quiet():return
	app_event(Node.NOTIFICATION_APPLICATION_RESUMED)
	await sample("second-foreground-no-packet",.35,false)
	if not await drive("after-second-release"):return
	if not await quiet():return
	var stamp:int=int(product._fleet_control_times.get(0,0))
	var stopped:bool=await wait_for(func():return car.throttle==0.0 and car.brake_input>=.999,2)
	var elapsed:=Time.get_ticks_msec()-stamp
	check(stopped and elapsed>=550 and int(product._fleet_control_times.get(0,0))==stamp,"original foreground550ms watchdog still brakes silence",{"elapsed_ms":elapsed,"stamp":stamp,"brake":car.brake_input})
	check(lan.peers.size()==2 and int(lan.seat_owners.get(0,0))==peer,"background tests never disconnect or revoke ownership")
	if not await command("DONE"):return
	# send_message() queues a reliable packet; its successful return alone does
	# not prove delivery. The client waits for this receipt before lan.leave().
	if not await chat(peer,"HF_RELEASE:"+str(sequence)):return
	check(await wait_for(func():return lan.peers.size()==1 and lan.seat_owners.is_empty(),8),"real disconnect finally releases driver claim")

func client_run() -> void:
	check(lan.join("127.0.0.1","REMOTE_DRIVER",port)==OK,"actual client connects over loopback")
	if not await wait_for(func():return lan.state=="connected" and product.world_target.get("vehicles",[]).size()==4,20):
		check(false,"full authoritative fleet snapshot arrives");return
	check(not car.network_authority and car.freeze,"client keeps nonauthoritative vehicle replica")
	var at:Vector3=car.global_transform*Vector3(-1.7,0,.1)
	at.y=game._shore_height(at.x,at.z)+.045
	game.player.global_position=at;game.player.reset_motion()
	await frames(20)
	product._publish_player()
	check(car.doors[0].use(game.player,&"vehicle_enter"),"client uses actual driver door")
	if not await wait_for(func():return product.seat==0 and product.vehicle==car and not product.transition and game.controls.enabled and game.controls.vehicle_mode and game.controls.driver_controls and not game.controls.phone_focus,15):
		check(false,"actual authoritative entry completes");return
	check(lan.peer_seat(lan.local_peer_id())==0,"client ownership matches correct fleet seat")
	check(not product.transition and game.controls.enabled and game.controls.vehicle_mode and game.controls.driver_controls and not game.controls.phone_focus,"client input owns driver after boarding",{"transition":product.transition,"enabled":game.controls.enabled,"vehicle_mode":game.controls.vehicle_mode,"driver_controls":game.controls.driver_controls,"phone_focus":game.controls.phone_focus,"seat":product.seat})
	if not await chat(1,"HF_ACK:READY_DRIVER"):return
	check(await wait_for(func():return done,45),"all host lifecycle phases complete")
	check(lan.peer_seat(lan.local_peer_id())==0,"host lifecycle never evicts driver")

func run() -> void:
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	product=game.products;lan=product.lan;car=product.fleet[0]
	lan.chat_received.connect(_on_chat)
	lan.vehicle_control_received.connect(func(id:int,gas:float,steer:float,brake:float):received.append({"id":id,"gas":gas,"steer":steer,"brake":brake,"wall_ms":Time.get_ticks_msec()}))
	await frames(20)
	check(game.initialized and Engine.physics_ticks_per_second==60,"full production world retains60Hz physics")
	if role=="host":await host_run()
	else:await client_run()
	if not finished:finished=true;await finish()

func _write_progress(complete:bool) -> void:
	if directory.is_empty():return
	DirAccess.make_dir_recursive_absolute(directory)
	var after:Dictionary={}
	for path:String in SOURCES:after[path]=FileAccess.get_sha256("res://"+path)
	var report:Dictionary={"schema":"orom-lan-host-focus-v1","role":role,"complete":complete,"passed":complete and not checks.is_empty() and checks.all(func(row):return row.passed),"checks":checks,"observations":observations,"received_controls":received,"source_before":sources,"source_after":after,"script_sha256":FileAccess.get_sha256(get_script().resource_path),"elapsed_wall_ms":Time.get_ticks_msec()-started,"engine":Engine.get_version_info(),"scope":"Two real ENet full-main peers; ordinary driver-key/door input, staged initial player location and native application notifications. Inspection mode, no Android or background-audio claim."}
	var file:=FileAccess.open(directory.path_join(role+".json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()

func finish() -> void:
	key(false)
	if lan!=null:lan.leave()
	var refs:Array[WeakRef]=[]
	if is_instance_valid(game):
		for type in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
			for output in game.find_children("*",type,true,false):
				if output.has_stream_playback():refs.append(weakref(output.get_stream_playback()))
		game.queue_free();await frames(3)
	var until:=Time.get_ticks_msec()+1000
	while refs.any(func(value):return value.get_ref()!=null) and Time.get_ticks_msec()<until:await process_frame
	check(refs.all(func(value):return value.get_ref()==null),"actual native audio retires during teardown")
	var unchanged:=true
	for path:String in SOURCES:unchanged=unchanged and sources[path]==FileAccess.get_sha256("res://"+path)
	check(unchanged,"runtime source unchanged during observation")
	_write_progress(true)
	var passed:bool=not checks.is_empty() and checks.all(func(row):return row.passed)
	print("OROM_HOST_FOCUS_PEER_OK" if passed else "OROM_HOST_FOCUS_PEER_FAILED")
	quit(0 if passed else 1)
