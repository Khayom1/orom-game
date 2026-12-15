extends SceneTree
## Two actual production worlds: exclusive pickup through authored contact,
## server-only throw/water physics, bird replication and disconnect recovery.
const Scene=preload("res://game/main.tscn")
var role:=""
var port:=0
var game:Node3D
var product:Node
var objects:Node
var lan:Node
var checks:Array[Dictionary]=[]
var messages:Array[String]=[]
var claims:Array[Dictionary]=[]
var peer:=0
var phase_timings:Array[Dictionary]=[]
var _last_phase_ack_at:=-10000

func _initialize()->void:
	var args:=OS.get_cmdline_user_args();role=args[0];port=int(args[1]);run.call_deferred()

func check(value:bool,label:String,detail:Variant="")->void:
	checks.append({"test":label,"passed":value,"detail":str(detail)})
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))

func wait_for(condition:Callable,seconds:=8.0)->bool:
	var until:=Time.get_ticks_msec()+int(seconds*1000)
	while not condition.call() and Time.get_ticks_msec()<until:await process_frame
	return condition.call()

func frames(count:int)->void:
	for frame in count:await physics_frame

func tell(text:String)->void:
	# Phase coordination uses the production chat service, including its 180 ms
	# abuse limit. A bird already in flight may complete the next assertion in a
	# single frame; wait from the real prior self-echo, not an assumed RTT.
	while Time.get_ticks_msec()-_last_phase_ack_at<210:await process_frame
	var sent_at:=Time.get_ticks_msec()
	var queued:bool=lan.send_message(peer,text)==OK
	var acknowledged:bool=await wait_for(func():return messages.has(text)) if queued else false
	var accepted_at:=Time.get_ticks_msec()
	phase_timings.append({"phase":text,"sent_ms":sent_at,"acknowledged_ms":accepted_at,"acknowledged":acknowledged})
	if acknowledged:_last_phase_ack_at=accepted_at
	check(queued and acknowledged,"LAN phase message "+text)

func act(action:StringName)->void:
	if not product.handle_action(action):game.interaction.execute(action)

func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func near_stone(index:int,side:float)->void:
	var stone:RigidBody3D=objects.stones[index]
	var point:=stone.global_position+Vector3(side*0.66,0,0.45)
	point.y=game._shore_height(point.x,point.z)+0.045
	game.player.global_position=point;game.player.reset_motion();game.player.first_person=true
	var toward:Vector3=stone.global_position-(point+Vector3.UP*1.55)
	game.player.yaw=atan2(-toward.x,-toward.z)
	game.player.pitch=atan2(toward.y,Vector2(toward.x,toward.z).length())
	await frames(24)
	game.interaction.refresh_context()

func run()->void:
	Engine.max_fps=60;root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.life.save_enabled=false;product=game.products;lan=product.lan;objects=product.objects
	lan.chat_received.connect(func(message:Dictionary):messages.append(str(message.text)))
	objects.claim_result.connect(func(id:int,index:int,accepted:bool,reason:String):claims.append({"peer":id,"stone":index,"accepted":accepted,"reason":reason}))
	await frames(24)
	check(objects.stones.size()==16 and objects.birds.size()==7,"Production finite stones and birds registered")
	if role=="host":await host_run()
	else:await client_run()
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build/shared-objects")
	var file:=FileAccess.open("res://build/shared-objects/"+role+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"role":role,"passed":passed,"checks":checks,"metrics":objects.metrics,"phase_timings":phase_timings,"scope":"Two native Godot production scenes over real ENet; no physical Android Wi-Fi claim"},"\t"));file.close()
	print("OROM_SHARED_OBJECTS_PEER_OK" if passed else "OROM_SHARED_OBJECTS_PEER_FAILED")
	lan.leave();game.queue_free();await frames(4);quit(0 if passed else 1)

func host_run()->void:
	check(lan.host("OBJECT_HOST",port)==OK,"Host opens native LAN session")
	check(await wait_for(func():return lan.peers.size()==2,18),"Client joins shared object world")
	if lan.peers.size()!=2:return
	for id in lan.peers:
		if int(id)!=1:peer=int(id)
	check(await wait_for(func():return product.remote_guests.has(peer)),"Host has real remote actor for reach validation")
	check(not objects.replica and not objects.stones[0].freeze,"Host remains sole free-stone physics authority")
	await tell("NEAR_FIRST")
	check(await wait_for(func():return messages.has("NEAR_FIRST_OK")),"Client is physically near first stone")
	await near_stone(0,-1)
	check(game.interaction.target==objects.stones[0] and game.interaction.action==&"pickup","Real host gaze selects first finite stone",[game.interaction.action,game.interaction.target])
	act(&"pickup")
	check(game.interaction.held==null,"Host reserves before authored hand contact")
	check(await wait_for(func():return game.interaction.held==objects.stones[0]),"Authored host contact attaches same rigid body")
	check(objects.owner_of(0)==1 and objects.stones[0].held,"Host claim owns the actual held stone")
	await tell("COMPETE")
	check(await wait_for(func():return messages.has("COMPETE_REJECTED")),"Concurrent stale client claim is rejected over ENet")
	check(objects.owner_of(0)==1 and game.interaction.held==objects.stones[0],"Competing claim cannot steal host stone")
	check(await wait_for(func():return not game.interaction.busy),"Pickup animation completes before place input")
	act(&"secondary")
	check(await wait_for(func():return objects.owner_of(0)==0 and game.interaction.held==null),"Place contact releases authoritative ownership")
	if objects.owner_of(0)!=0:return
	check(await wait_for(func():return objects.stones[0].linear_velocity.length()<0.35,6),"Placed rigid stone settles under real gravity")
	game.player.global_position=Vector3(2,game._shore_height(2,9)+0.05,9);game.player.reset_motion()
	await tell("PICK_CLIENT")
	check(await wait_for(func():return messages.has("CLIENT_HELD")),"Client's granted pickup reaches authored contact")
	check(objects.owner_of(0)==peer and objects.stones[0].held,"Host confirms client ownership and freezes held body")
	check(not objects.request_pickup(0) and objects.owner_of(0)==peer,"Host cannot steal client-owned stone")
	var invalid_before:int=objects.metrics.rejected_packets
	await tell("BAD_RELEASE")
	check(await wait_for(func():return objects.metrics.rejected_packets>invalid_before),"Forged token cannot release another stone")
	check(objects.owner_of(0)==peer,"Bad release preserves legitimate ownership")
	await tell("THROW_WATER")
	check(await wait_for(func():return objects.owner_of(0)==0 and objects.stones[0].linear_velocity.length()>3,10),"Client animation contact launches host rigid body")
	check(objects.stones[0].linear_velocity.length()<14.0,"Host caps requested throw to physical launch budget",objects.stones[0].linear_velocity)
	check(await wait_for(func():return int(objects._splash[0].serial)>0,8),"Real host water crossing emits splash")
	check(await wait_for(func():return objects.stones[0].skips>0 or objects.stones[0].submerged,5),"Real water physics skips or submerges the same finite stone",[objects.stones[0].skips,objects.stones[0].submerged])
	await tell("WATER_SEEN")
	check(await wait_for(func():return messages.has("WATER_REPLICA_OK")),"Client sees authoritative water and splash state")
	var bird:Node3D=objects.birds[0]
	bird.hear_event(bird.global_position+Vector3(0.2,0,0.2),1.0,game.life.clock_seconds)
	check(await wait_for(func():return bird.state=="fly",4),"Actual host bird reacts with alarm flight")
	await tell("BIRD_FLIGHT")
	check(await wait_for(func():return messages.has("BIRD_REPLICA_OK")),"Client follows shared bird flight without local AI")
	await tell("PICK_SECOND")
	check(await wait_for(func():return messages.has("SECOND_HELD")),"Client owns a second finite object before disconnect")
	check(objects.owner_of(1)==peer,"Second ownership exists on host")
	await tell("LEAVE_HELD")
	check(await wait_for(func():return lan.peers.size()==1 and objects.owner_of(1)==0),"Disconnect releases exclusive claim on host")
	check(not objects.stones[1].held and not objects.stones[1].freeze,"Disconnected player's stone returns to authoritative physics")
	check(objects.stones.size()==16 and game.stones.get_child_count()==16,"No pickup or disconnect cloned or lost a stone")
	# Targeted remaining validation risks use the same production raycasts and
	# claim expiry, with no fake peer, fabricated contact or duplicate body.
	# Stone 2 can be kicked by the earlier real walk/pickup near stone 1. Use
	# an untouched finite body and observe settling before staging this separate
	# obstruction/token/expiry fixture; never freeze or move the target for it.
	var validation_index:=8
	var validation_stone:RigidBody3D=objects.stones[validation_index]
	var settled:bool=await wait_for(func():return validation_stone.linear_velocity.length()<0.12)
	await near_stone(validation_index,-1)
	check(settled and objects._validate_pickup(1,validation_index).is_empty(),"Unclaimed nearby production stone passes reach validation",{"player":game.player.global_position,"stone":validation_stone.global_position,"distance":game.player.global_position.distance_to(validation_stone.global_position),"stone_speed":validation_stone.linear_velocity.length()})
	check(not objects._validate_pickup(1,999).is_empty() and not objects._validate_pickup(987654,validation_index).is_empty(),"Unknown stone and unauthenticated peer are rejected")
	var wall:=StaticBody3D.new();wall.collision_layer=1;wall.collision_mask=0
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(0.28,1.3,0.28);shape.shape=box;wall.add_child(shape)
	wall.position=(game.player.global_position+Vector3.UP+validation_stone.global_position)*0.5
	game.add_child(wall);await frames(3)
	var blocked:String=objects._validate_pickup(1,validation_index)
	check(blocked.contains("монеа"),"Host uses actual collision ray to reject a pickup through a wall",blocked)
	wall.queue_free();await frames(3)
	var reserved:Dictionary=objects._reserve(1,validation_index)
	check(bool(reserved.ok),"Valid claim can be reserved after obstruction is removed",reserved)
	if reserved.ok:
		check(not objects._confirm_pickup(1,validation_index,int(reserved.token)+1) and not validation_stone.held,"Wrong contact token cannot attach a reserved body")
		var expired_before:int=objects.metrics.timeouts
		objects._claims[validation_index].deadline=Time.get_ticks_msec()-1
		await frames(3)
		check(objects.owner_of(validation_index)==0 and not validation_stone.freeze and int(objects.metrics.timeouts)==expired_before+1,"Unfinished contact expires and restores an available physical stone")
	check(not objects._valid_stone_row({"id":0,"at":Transform3D(Basis.IDENTITY,Vector3(NAN,0,0)),"v":Vector3.ZERO,"w":Vector3.ZERO}),"Malformed or nonfinite replica state is rejected")

func client_run()->void:
	peer=1
	check(lan.join("127.0.0.1","OBJECT_CLIENT",port)==OK,"Client starts native ENet join")
	check(await wait_for(func():return lan.state=="connected",18),"Client receives actual roster")
	if lan.state!="connected":return
	check(await wait_for(func():return objects.metrics.snapshots>0),"Client receives real shared-object snapshot")
	check(objects.replica and objects.stones.all(func(stone):return stone.freeze),"Replica disables independent free-stone physics")
	check(objects.birds.all(func(bird):return not bird.is_processing()),"Replica disables independent bird decisions")
	check(await wait_for(func():return messages.has("NEAR_FIRST")),"Pickup setup phase arrives")
	await near_stone(0,1)
	await tell("NEAR_FIRST_OK")
	check(await wait_for(func():return messages.has("COMPETE")),"Competing claim phase arrives")
	# Deliberately emulate stale UI input arriving after the host's atomic claim.
	# This is a real RPC, not direct invocation of the host validation helper.
	objects._request_claim.rpc_id(1,0,90001)
	check(await wait_for(func():return claims.any(func(row):return row.stone==0 and not row.accepted)),"Host rejects stale competing claim on actual connection")
	check(game.interaction.held==null and objects.owner_of(0)==1,"Rejected client never attaches host-owned body")
	await tell("COMPETE_REJECTED")
	check(await wait_for(func():return messages.has("PICK_CLIENT")),"Client pickup phase arrives")
	check(await wait_for(func():return objects.owner_of(0)==0 and objects.stones[0].linear_velocity.length()<0.35),"Host's placed stone reaches replica")
	await near_stone(0,1)
	check(game.interaction.target==objects.stones[0],"Client's real gaze selects replicated finite stone",game.interaction.action)
	act(&"pickup")
	check(game.interaction.held==null,"Client waits for host grant and authored contact")
	check(await wait_for(func():return game.interaction.held==objects.stones[0] and objects._claims[0].phase=="held"),"Granted client pickup is confirmed by host snapshot")
	check(objects.owner_of(0)==lan.local_peer_id(),"Client records its exclusive host-issued claim")
	await tell("CLIENT_HELD")
	check(await wait_for(func():return messages.has("BAD_RELEASE")),"Validation probe phase arrives")
	objects._request_release.rpc_id(1,1,777,true,Vector3(0,0,-1))
	check(await wait_for(func():return messages.has("THROW_WATER")),"Water throw phase arrives")
	game.player.yaw=0;game.player.pitch=-0.12
	await frames(18)
	key(KEY_W,true)
	var approached:=await wait_for(func():return game.player.global_position.z<1.35,3.0)
	key(KEY_W,false);await frames(12)
	check(approached,"Carrier walks with real input toward shallow shore",game.player.global_position)
	act(&"throw")
	check(await wait_for(func():return game.interaction.held==null and objects.owner_of(0)==0),"Client release waits for authoritative ownership update")
	check(await wait_for(func():return messages.has("WATER_SEEN")),"Host confirms physical water crossing")
	check(await wait_for(func():return objects.metrics.splashes>0 and (objects.stones[0].skips>0 or objects.stones[0].submerged)),"Replica receives actual splash, skip and submersion state")
	check(objects.stones[0].freeze,"Client keeps water physics authoritative on host")
	await tell("WATER_REPLICA_OK")
	check(await wait_for(func():return messages.has("BIRD_FLIGHT")),"Shared bird flight phase arrives")
	check(await wait_for(func():return objects.birds[0].state=="fly"),"Actual client bird animates shared flight")
	check(objects.birds[0].global_position.distance_to(objects._bird_targets[0].position)<1.0,"Client bird position tracks latest host sample")
	await tell("BIRD_REPLICA_OK")
	check(await wait_for(func():return messages.has("PICK_SECOND")),"Disconnect ownership phase arrives")
	await near_stone(1,1);act(&"pickup")
	check(await wait_for(func():return game.interaction.held==objects.stones[1] and objects._claims[1].phase=="held"),"Second stone pickup uses the same finite system")
	await tell("SECOND_HELD")
	check(await wait_for(func():return messages.has("LEAVE_HELD")),"Host acknowledges held object before disconnect")
	lan.leave();await frames(18)
	check(not objects.replica and objects.birds.all(func(bird):return bird.is_processing()),"Disconnect restores independent bird life")
	check(objects.stones.all(func(stone):return stone.held or not stone.freeze),"Disconnect restores local free-body physics")
	check(objects.stones.size()==16,"Client remains a finite sixteen-stone offline world")
