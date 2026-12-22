extends SceneTree
## Full-scene ENet proof. Player/owner fixture positions are explicitly staged;
## streaming, doors, counter use, dialogue, private state and reservation are real.
const Scene=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
var role:String
var port:int
var game:Node3D
var product:Node
var lan:Node
var life:Node3D
var checks:Array[Dictionary]=[]
var messages:Array[String]=[]
var seats:Array[Dictionary]=[]
var started:=0
var _last_message:=-1000
var _finished:=false
var _stage_sequence:=0
var peer_id:=0
var profile:=""
var offline_herd:Dictionary={}
var fauna_evidence:Dictionary={}

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args();role=args[0];port=int(args[1])
	started=Time.get_ticks_msec();run.call_deferred()

func _process(_delta:float) -> bool:
	if Time.get_ticks_msec()-started>205000 and not _finished:
		_finished=true;check(false,"Bounded rural peer deadline",messages);finish.call_deferred()
	return false

func check(passed:bool,label:String,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":str(detail)})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func wait_for(condition:Callable,seconds:=12.0) -> bool:
	var until:=Time.get_ticks_msec()+int(seconds*1000)
	while not condition.call() and Time.get_ticks_msec()<until:await process_frame
	return bool(condition.call())

func frames(count:int) -> void:
	for i in count:await physics_frame

func say(id:int,text:String) -> void:
	while Time.get_ticks_msec()-_last_message<230:await process_frame
	_last_message=Time.get_ticks_msec()
	check(lan.send_message(id,text)==OK,"Real phase message: "+text)
	var acknowledged:=await wait_for(func():return messages.has(text),4)
	_last_message=Time.get_ticks_msec() # Space from host receipt, not a queued send.
	check(acknowledged,"Acknowledged phase message: "+text)

func _on_chat(row:Dictionary) -> void:
	var text:=str(row.text)
	messages.append(text)
	if role=="host" and text=="RURAL_COURTESY_REQUEST":
		_ack_courtesy.call_deferred(int(row.from))
	if role!="host" or not text.begins_with("RURAL_STAGE|"):return
	var fields:=text.split("|")
	if fields.size()!=5:return
	var point:=Vector3(float(fields[2]),float(fields[3]),float(fields[4]))
	_ack_stage.call_deferred(int(row.from),int(fields[1]),point)

func _ack_courtesy(id:int) -> void:
	# last_service is a host clock value. A client-local clock cannot establish
	# its age. Use the same original24s wait on the actual authority instead.
	if id!=peer_id or profile.is_empty():return
	var bag:Dictionary=life._peer_inventory(profile)
	var ready:bool=await wait_for(func():return life.clock_seconds>=float(bag.last_service)+21.0,24)
	check(ready,"Host clock satisfies the real service courtesy interval",{"host_clock":life.clock_seconds,"last_service":bag.last_service,"elapsed":life.clock_seconds-float(bag.last_service)})
	if ready:await say(id,"RURAL_COURTESY_READY")

func _ack_stage(id:int,sequence:int,point:Vector3) -> void:
	var settled:=await wait_for(func():return product.remote_guests.has(id) and product.remote_guests[id].global_position.distance_to(point)<.12 and lan.player_states.has(id) and lan.player_states[id].position.distance_to(point)<.12,6)
	check(settled,"Host observes staged remote capsule through real pose packets",{"target":point,"actual":product.remote_guests[id].global_position if product.remote_guests.has(id) else Vector3.INF})
	if settled:await say(id,"RURAL_STAGE_ACK_"+str(sequence))

func stage(at:Vector3) -> void:
	# Fixture relocation skips the kilometres of ordinary movement that would
	# prefetch terrain. Hold only the staged capsule until real collision exists;
	# production observers/jobs/physics shape registration still do all the work.
	game.player.set_physics_process(false)
	var feet:=at;feet.y=game.rural_world.ground_height(at.x,at.z)+.04
	game.player.global_position=feet;game.player.reset_motion();product._publish_player()
	await frames(3)
	var ready:=await wait_for(func():return game.world_stream.is_area_ready(feet,1.0),18)
	check(ready,"Staged peer waits for actual local collision",{"position":feet,"ready":ready})
	game.player.last_safe_position=feet
	game.player.set_physics_process(true)
	await frames(12);product._publish_player()
	if role=="client" and lan.state=="connected":
		_stage_sequence+=1
		var settled:Vector3=game.player.global_position
		var text:="RURAL_STAGE|%d|%.4f|%.4f|%.4f"%[_stage_sequence,settled.x,settled.y,settled.z]
		await say(1,text)
		check(await wait_for(func():return messages.has("RURAL_STAGE_ACK_"+str(_stage_sequence)),8),"Host actual remote capsule reaches staged point before interaction",settled)

func aim(at:Vector3) -> void:
	game.player.first_person=true;await frames(3)
	var offset:Vector3=at-game.player.camera.global_position
	game.player.yaw=atan2(-offset.x,-offset.z)
	game.player.pitch=clampf(asin(offset.normalized().y),-1.18,.68)
	await frames(5);game.interaction.refresh_context()

func approach(actor:Node3D) -> bool:
	var shape:=CapsuleShape3D.new();shape.height=1.76;shape.radius=.3
	for offset in [Vector3(0,0,1.8),Vector3(1.8,0,0),Vector3(-1.8,0,0),Vector3(0,0,-1.8),Vector3(1.3,0,1.3),Vector3(-1.3,0,-1.3),Vector3(1.05,0,0),Vector3(-1.05,0,0),Vector3(0,0,1.05),Vector3(0,0,-1.05)]:
		var at:Vector3=actor.global_position+offset;at.y=game.rural_world.ground_height(at.x,at.z)+.04
		var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape
		query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.9);query.collision_mask=1|4|16;query.exclude=[game.player.get_rid()]
		if not game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():continue
		var line:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.3,actor.global_position+Vector3.UP*1.3,1|16)
		if not game.get_world_3d().direct_space_state.intersect_ray(line).is_empty():continue
		await stage(at)
		var focus:Vector3=actor.interaction_point() if actor.has_method("interaction_point") else actor.global_position+Vector3.UP*1.25
		await aim(focus)
		# Nearby staff may legitimately win the ordinary centre/range score.
		# Select another physically clear side; never override interaction.target.
		if game.interaction.target==actor:return true
		print("RURAL_APPROACH_OTHER_TARGET ",{"wanted":actor.name,"observed":str(game.interaction.target),"at":at})
	return false

func local_site(id:String) -> bool:
	return game.rural_world.sites.has(id) and life.near_sites.has(id) and bool(life.near_sites[id].nav_ready)

func counter(id:String) -> Node3D:
	if not game.rural_world.sites.has(id):return null
	return game.rural_world.sites[id].get_meta("service_counter_node",null)

func counter_use(id:String) -> void:
	var at:Vector3=life.anchors[id].goals[id+"_counter"].at
	await stage(at)
	var target:=counter(id)
	if target==null:check(false,"Actual service counter is loaded: "+id);return
	check(await approach(target),"Client reaches physical counter from an unobstructed side: "+id)
	await aim(target.interaction_point())
	check(game.interaction.target==target and game.interaction.action==&"service","Gaze/reach exposes actual rural service action",[game.interaction.target,game.interaction.action])
	game._handle_action(&"service")

func run() -> void:
	Engine.max_fps=60;root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	product=game.products;lan=product.lan;life=game.rural_life
	life.delivery.enabled=false # Isolate private service; driver is explicitly started later.
	lan.chat_received.connect(_on_chat)
	lan.seat_result.connect(func(id:int,index:int,ok:bool,reason:String):seats.append({"peer":id,"seat":index,"ok":ok,"reason":reason}))
	await frames(8)
	check(game.initialized and life.records.size()==12 and product.fleet.size()==4,"Full production main includes twelve rural residents and pickup")
	if role=="host":await host_run()
	else:await client_run()
	if not _finished:_finished=true;await finish()

func host_run() -> void:
	# A real dry day in the existing96h climate cycle. Leave time advancing;
	# first-day pre-storm wind would legitimately send staff back to shelter.
	game.climate.elapsed_seconds=(34.15-game.Climate.START_HOUR)*60;game._update_climate(0)
	check(lan.host("RURAL_HOST",port)==OK,"Host creates actual rural ENet session")
	await stage(Vector3(-300,0,742))
	if not await wait_for(func():return lan.peers.size()==2,25):check(false,"Client connected to rural host");return
	for id in lan.peers:
		if int(id)!=1:peer_id=int(id)
	profile=str(lan.peers[peer_id].profile)
	check(await wait_for(func():return product.remote_guests.has(peer_id) and local_site("bogiston") and local_site("chashmasor"),35),"Host observer union activates both distant real settlements",game.world_stream.diagnostics())
	if not local_site("bogiston") or not local_site("chashmasor"):return
	var remote:Node3D=product.remote_guests[peer_id]
	check(game.player.global_position.distance_to(remote.global_position)>1000,"Two real peer positions are over one kilometre apart",game.player.global_position.distance_to(remote.global_position))
	check(game.world_stream.is_area_ready(remote.global_position,1) and game.world_stream.is_area_ready(game.player.global_position,1),"Host has physical terrain for both observers")
	check(life.near_sites.bogiston.humans.size()==6 and life.near_sites.chashmasor.humans.size()==6,"All twelve rural people are actual host capsules")
	check(lan.metrics.world_raw_bytes>16000 and lan.metrics.world_raw_bytes<lan.MAX_WORLD_BYTES and lan.metrics.world_wire_bytes>0,"Complete rural world fits strict48000-byte transport bound",lan.metrics)
	await say(peer_id,"RURAL_READY")
	check(await wait_for(func():return messages.has("RURAL_CLIENT_READY")),"Client inspected distant world snapshot")
	check(await wait_for(func():return messages.has("RURAL_REMOTE_SERVICE")),"Client attempted distant unauthorized service")
	check(life._peer_inventory(profile).bread==0 and life.inventory.bread==0,"Far service request grants no private or host bread")
	var town:Node3D=game.rural_world.sites.chashmasor
	var local_town:Node3D=game.rural_world.sites.bogiston
	town.doors[8]._set_open(false,0);local_town.doors[8]._set_open(false,0)
	await frames(5);await say(peer_id,"RURAL_DOOR_READY")
	check(await wait_for(func():return messages.has("RURAL_DOOR_OPEN")),"Client used actual visible rural door context")
	check(town.doors[8].is_open and town.doors[8].slides>0,"Rural door opens in authoritative physical scene")
	check(not local_town.doors[8].is_open,"Far forged rural door request cannot open another village")
	var staff_ready:=await wait_for_staff()
	check(staff_ready,"Both services open only after real staff arrives",staff_details())
	if not staff_ready:return
	await say(peer_id,"RURAL_STAFF_READY")
	check(await wait_for(func():return messages.has("RURAL_TEA_RECEIVED"),20),"Remote counter returns actual private tea visit")
	check(life._peer_inventory(profile).tea_visits==1 and life.inventory.tea_visits==0,"Host stores peer tea separately from host inventory")
	var talker:Node3D=life.resident_by_id("cha_somon")
	var encounters:int=life.records.cha_somon.encounters
	var relationship:float=life.records.cha_somon.relationship
	print("RURAL_TALK_BEFORE ",staff_details())
	await say(peer_id,"RURAL_TALK_READY")
	check(await wait_for(func():return messages.has("RURAL_TALK_HEARD"),20),"Host-authored dialogue reaches the requesting peer")
	check(life._peer_memories.get(profile,{}).get("cha_somon",{}).get("encounters",0)==1,"Remote talk creates one peer-private encounter")
	check(life.records.cha_somon.encounters==encounters and is_equal_approx(life.records.cha_somon.relationship,relationship),"Remote talk preserves host conversation history")
	check(talker.conversation_observer!=null and talker.conversation_observer.get_ref()==remote,"Actual speaker observes the requesting remote actor")
	await say(peer_id,"RURAL_BAKERY")
	check(await wait_for(func():return messages.has("RURAL_BREAD_EATEN"),35),"Client uses real bakery then private food action")
	var bag:Dictionary=life._peer_inventory(profile)
	check(bag.bread==0 and bag.meals==1 and bag.tea_visits==1 and life.inventory.meals==0 and life.inventory.tea_visits==0,"Private bread consumption never changes host bag",bag)
	await driver_phase()
	check(lan.metrics.world_raw_bytes<lan.MAX_WORLD_BYTES and lan.metrics.world_wire_bytes<lan.MAX_WORLD_BYTES,"Driver and both villages remain within bounded actual transport",lan.metrics)
	await fauna_host_phase()
	await say(peer_id,"RURAL_DONE")
	check(await wait_for(func():return lan.peers.size()==1,12),"Disconnect releases distant peer ownership")

func staff_details() -> Dictionary:
	var people:Array=[]
	for row:Dictionary in life.records.values():
		if row.job not in ["baker","shopkeeper","mechanic","tea_host"]:continue
		var actor:Node3D=life.resident_by_id(str(row.id))
		people.append({"id":row.id,"position":row.position,"activity":row.activity,"goal":row.goal,"arrived":row.arrived,"hunger":row.hunger,"fatigue":row.fatigue,"route_points":actor.route.size() if actor!=null else -1})
	return {"hour":life.hour,"clock_seconds":life.clock_seconds,"rain":life.rain,"wind":life.wind,"people":people,"bakery":life.service_status("bogiston"),"workshop":life.service_status("chashmasor")}

func wait_for_staff() -> bool:
	var until:=Time.get_ticks_msec()+110000
	var next_log:=0
	while not (life.service_status("chashmasor").open and life.service_status("bogiston").open) and Time.get_ticks_msec()<until:
		if Time.get_ticks_msec()>=next_log:
			print("RURAL_STAFF_PROGRESS ",staff_details());next_log=Time.get_ticks_msec()+10000
		await process_frame
	return life.service_status("chashmasor").open and life.service_status("bogiston").open

func driver_phase() -> void:
	var car:RigidBody3D=product.fleet[3]
	var owner:CharacterBody3D=life.resident_by_id("bog_aziz")
	if owner==null:check(false,"Actual pickup owner is physically loaded");return
	# Disclosed fixture staging: start beside the owner door, leaving actual
	# walk, reservation, board, tyre-force drive and supported exit intact.
	owner.ecosystem.release_reservation(owner);owner.route.clear();owner.seated=false;owner.has_seat=false
	owner.global_position=car.global_transform*Vector3(-3.3,0,-.03)
	owner.global_position.y=game.rural_world.ground_height(owner.position.x,owner.position.z)+.04
	owner.velocity=Vector3.ZERO;owner.set_physics_process(false);life.sync_person(owner)
	car.set_guest_access(true)
	var destination:=car.global_position+Vector3(0,0,-18)
	destination.y=game.rural_world.ground_height(destination.x,destination.z)+.65
	var path:Array[Vector3]=[car.global_position,destination]
	check(life.driver.begin_trip(owner,car,path),"Production controller reserves real owner before boarding",life.driver.diagnostics())
	await say(peer_id,"RURAL_DRIVER_RESERVED")
	check(await wait_for(func():return messages.has("RURAL_SEAT_DENIED"),18),"Client receives host reservation refusal")
	check(not lan.seat_owners.has(12) and str(car.get_meta("npc_driver_reserved",""))=="bog_aziz","NPC reservation excludes actual network seat claim")
	check(await wait_for(func():return car.seat_of(owner)==0 and car.movement_speed()>.5 and float(life.driver.diagnostics().driven_m)>3.0,25),"Actual owner boards and moves the host rigid body",life.driver.diagnostics())
	await say(peer_id,"RURAL_DRIVER_MOVING")
	check(await wait_for(func():return messages.has("RURAL_DRIVER_SEEN")),"Client reconciles actual owner to replicated pickup seat")
	life.driver.cancel("bounded_lan_proof")
	check(await wait_for(func():return not life.driver.is_active(),20),"Owner brakes and exits through supported production path",life.driver.diagnostics())
	check(car.occupants.is_empty() and not car.has_meta("npc_driver_reserved"),"Finishing NPC trip releases its actual seat reservation")

func client_run() -> void:
	# A disclosed local-world marker distinguishes genuine restoration from
	# retaining the host's herd. It never moves a goat or changes host state.
	var fauna:Node3D=game.rural_fauna
	var local:Dictionary=fauna.capture_state();local.clock=500.0
	for row:Dictionary in local.goats:
		row.hunger=.73;row.thirst=.21;row.fatigue=.08;row.until=560.0
	check(fauna.restore_state(local),"Client prepares a distinct valid offline herd before joining")
	offline_herd=fauna.capture_state()
	check(lan.join("127.0.0.1","RURAL_CLIENT",port)==OK,"Client connects over actual local socket")
	check(game.world_save._remote and var_to_bytes(game.world_save._offline.rural_fauna)==var_to_bytes(offline_herd),"Connecting preserves the original offline herd before any host snapshot")
	await stage(Vector3(300,0,1574))
	if not await wait_for(func():return lan.state=="connected",25):check(false,"Rural session handshake completed");return
	check(await wait_for(func():return local_site("chashmasor") and product.world_target.get("rural_life",{}).get("people",[]).size()==12,35),"Client loads local real village and twelve host records")
	if not local_site("chashmasor"):return
	check(life._replica and life.near_sites.chashmasor._replica and life.near_sites.chashmasor.humans.all(func(actor):return not actor.is_physics_processing()),"Rural replica never runs competing NPC physics")
	check(not game.rural_world.sites.has("bogiston") and game.world_stream.diagnostics().physics_cells<60,"Distant host village does not load local world physics")
	check(absf(game.climate.elapsed_seconds-float(product.world_target.clock))<.5,"Client clock follows real host world time",{"local_seconds":game.climate.elapsed_seconds,"snapshot_seconds":product.world_target.clock,"received_worlds":lan.metrics.received_worlds,"last_frame_ms":game.frame_samples[-1] if not game.frame_samples.is_empty() else -1.0})
	var places:Array=product.phone.map_points();var ids:Array=[]
	for point in places:ids.append(str(point.id))
	check(ids.has("bogiston") and ids.has("chashmasor") and ids.has("bog_home_01") and ids.has("cha_home_03") and ids.has("vehicle:bogiston_pickup"),"Actual phone map covers homes and independently live rural pickup",ids)
	var public_state:Dictionary=product.world_target.rural_life
	check(not public_state.has("inventory") and not public_state.has("peer_inventories") and not public_state.has("peer_memories") and public_state.people.all(func(person):return not person.has("encounters") and not person.has("relationship")),"World snapshot excludes private bags and relationship history")
	var host_ready:=await wait_for(func():return messages.has("RURAL_READY"),35)
	check(host_ready,"Host completed observer union")
	if not host_ready:return
	await say(1,"RURAL_CLIENT_READY")
	product.request_rural_service("bogiston","bread")
	check(await wait_for(func():return game.subtitle.text.contains("наздик"),8) and life.inventory.bread==0,"Far service fails through actual private response")
	await say(1,"RURAL_REMOTE_SERVICE")
	var door_ready:=await wait_for(func():return messages.has("RURAL_DOOR_READY"))
	check(door_ready,"Host staged two closed bedroom doors")
	if not door_ready or not game.rural_world.sites.has("chashmasor"):return
	product._request_panel.rpc_id(1,"rural",8,0)
	var next_panel:=Time.get_ticks_msec()+280
	while Time.get_ticks_msec()<next_panel:await process_frame
	var door:Node3D=game.rural_world.sites.chashmasor.doors[8]
	await stage(door.to_global(Vector3(0,.04,-1.25)))
	await aim(door.interaction_point())
	check(game.interaction.target==door and game.interaction.action==&"door_open","Actual rural bedroom handle exposes contextual action",[game.interaction.target,game.interaction.action])
	game._handle_action(&"door_open")
	check(await wait_for(func():return door.is_open),"Host-authorized rural door state returns to client")
	await say(1,"RURAL_DOOR_OPEN")
	var staff_ready:=await wait_for(func():return messages.has("RURAL_STAFF_READY"),115)
	check(staff_ready,"Service awaits real staff presence")
	if not staff_ready:return
	await counter_use("chashmasor")
	check(await wait_for(func():return life.inventory.tea_visits==1,10),"Actual tea counter increments requesting peer's private bag",life.inventory)
	await frames(15)
	check(life.inventory.tea_visits==1,"Subsequent public snapshots do not overwrite private bag")
	await say(1,"RURAL_TEA_RECEIVED")
	check(await wait_for(func():return messages.has("RURAL_TALK_READY")),"Private conversation phase begins")
	var talker:Node3D=life.resident_by_id("cha_somon")
	# Conversation may interrupt a walking resident; only the actual context
	# target/range and host authority are required. Staff arrival was separately
	# proven before service, without assuming every worker arrives8s later.
	check(talker!=null and await approach(talker),"Client reaches real mechanic through clear physical space")
	check(game.interaction.target==talker and game.interaction.action==&"talk","Replica exposes actual contextual rural talk",[game.interaction.target,game.interaction.action])
	game._handle_action(&"talk")
	check(await wait_for(func():return game.subtitle.text.contains("Ман Сомон"),10),"Host-generated personal introduction returns through actual phone/world RPC",game.subtitle.text)
	await say(1,"RURAL_TALK_HEARD")
	check(await wait_for(func():return messages.has("RURAL_BAKERY")),"Bakery transfer phase begins")
	await stage(Vector3(-250,34,800))
	check(await wait_for(func():return local_site("bogiston"),25),"Moving peer streams a different real village")
	await say(1,"RURAL_COURTESY_REQUEST")
	check(await wait_for(func():return messages.has("RURAL_COURTESY_READY"),24),"Fixture respects the real service courtesy interval")
	await counter_use("bogiston")
	check(await wait_for(func():return life.inventory.bread==1,10),"Actual bakery transfers one finite bread to private bag",life.inventory)
	await frames(50)
	product.eat_rural_food()
	check(await wait_for(func():return life.inventory.bread==0 and life.inventory.meals==1,10),"Eating consumes peer bread through host authority",life.inventory)
	await say(1,"RURAL_BREAD_EATEN")
	check(await wait_for(func():return messages.has("RURAL_DRIVER_RESERVED"),12),"Production NPC has claimed pickup")
	var car:RigidBody3D=product.fleet[3]
	await stage(car.global_transform*Vector3(-1.8,0,.1))
	var before:=seats.size()
	check(lan.request_seat(12)==OK,"Client sends legitimate driver-seat request")
	check(await wait_for(func():return seats.size()>before and seats[-1].seat==12 and not seats[-1].ok,8) and str(seats[-1].reason).contains("банд"),"Host rejects network driver claim because actual NPC reserved it",seats)
	await stage(car.global_position+Vector3(-7,0,8))
	await say(1,"RURAL_SEAT_DENIED")
	check(await wait_for(func():return messages.has("RURAL_DRIVER_MOVING"),28),"Host reports physical owner driving")
	var owner:Node3D=life.resident_by_id("bog_aziz")
	check(await wait_for(func():return owner!=null and car.seat_of(owner)==0 and bool(owner.get_meta("npc_trip_active",false)) and car.movement_speed()>.2,10),"Client puts the actual named owner in the replicated moving cabin")
	check(not car.network_authority and car.freeze and not lan.seat_owners.has(12),"Replica never grants competing car physics or peer ownership")
	await say(1,"RURAL_DRIVER_SEEN")
	await fauna_client_phase()
	check(await wait_for(func():return messages.has("RURAL_DONE"),25),"Host completes bounded NPC exit and transport checks")
	lan.leave();await frames(5)
	check(not life._replica and life.inventory.tea_visits==0 and life.inventory.meals==0,"Leaving LAN restores the original offline private inventory")
	check(await wait_for(func():return game.world_save._pending.is_empty() and not game.world_save._remote,12),"Leaving LAN completes real terrain-ready offline world restoration")
	var restored:Dictionary=fauna.capture_state()
	var matched:bool=not fauna._replica and absf(float(restored.clock)-float(offline_herd.clock))<1.0
	for i in 4:
		matched=matched and restored.goats[i].id==offline_herd.goats[i].id
		for field in ["hunger","thirst","fatigue"]:matched=matched and absf(float(restored.goats[i][field])-float(offline_herd.goats[i][field]))<.01
	check(matched,"Disconnect restores local herd needs and clock instead of persisting the host herd",restored)
	check(await wait_for(func():return fauna.bodies.is_empty() and fauna._refuge==null,5),"Offline coast return leaves no remote pasture physics or duplicate goats")

func fauna_host_phase() -> void:
	var fauna:Node3D=game.rural_fauna
	check(not fauna._replica and fauna.records.size()==4 and fauna.bodies.is_empty(),"Host retains four far herd records without distant animal physics",fauna.diagnostics())
	await say(peer_id,"RURAL_FAUNA_READY")
	check(await wait_for(func():return messages.has("RURAL_FAUNA_NEAR"),25),"Remote human reaches the actual pasture over pose packets")
	var ready:=await wait_for(func():return fauna.bodies.size()==4 and fauna.bodies.values().all(func(body):return body.is_on_floor()),12)
	check(ready,"Remote observer alone activates all four real host goat capsules",fauna.diagnostics())
	var authority:bool=fauna.bodies.size()==4
	for body in fauna.bodies.values():authority=authority and not body.replica and body.collision_layer==4 and body.collision_mask!=0
	check(authority and game.player.position.distance_to(Vector3(367,80,1380))>500,"Host owns near animal physics while its own player remains far away")
	var before:float=fauna.clock;await frames(20)
	check(fauna.clock>before and fauna.valid_state(fauna.capture_state()),"Only the host continues real herd time and bounded needs")
	check(await wait_for(func():return messages.has("RURAL_FAUNA_SEEN"),15),"Client verifies actual four-goat wire snapshot and passive replicas")
	check(lan.world_state.get("rural_fauna",{}).get("goats",[]).size()==4 and lan.metrics.world_raw_bytes<lan.MAX_WORLD_BYTES,"Full production packet includes four goats within the retained48000-byte bound",lan.metrics)
	fauna_evidence={"near":fauna.diagnostics(),"world_raw_bytes":lan.metrics.world_raw_bytes,"world_wire_bytes":lan.metrics.world_wire_bytes}
	await say(peer_id,"RURAL_FAUNA_RETURN")
	check(await wait_for(func():return messages.has("RURAL_FAUNA_FAR"),20),"Client departs the pasture through ordinary observer updates")
	check(await wait_for(func():return fauna.bodies.is_empty() and fauna._refuge==null,6),"Last remote observer departure unloads authoritative herd capsules and refuge")

func fauna_client_phase() -> void:
	var fauna:Node3D=game.rural_fauna
	check(await wait_for(func():return messages.has("RURAL_FAUNA_READY"),25),"Authoritative pasture phase follows the retained driver proof")
	await stage(Vector3(360,0,1388))
	check(await wait_for(func():return fauna.bodies.size()==4 and product.world_target.get("rural_fauna",{}).get("goats",[]).size()==4,15),"Client receives four native animal records and real visible replicas")
	await say(1,"RURAL_FAUNA_NEAR")
	var before:int=lan.metrics.received_worlds
	check(await wait_for(func():return lan.metrics.received_worlds>=before+3,6),"Several new host snapshots carry the live herd")
	var passive:bool=fauna._replica and fauna.bodies.size()==4
	var worst:=0.0
	for body in fauna.bodies.values():
		passive=passive and body.replica and body.collision_layer==0 and body.collision_mask==0
		worst=maxf(worst,body.position.distance_to(body.record.position))
	check(passive and worst<.65,"Client interpolates host animals without physical impulses or competing authority",{"maximum_replica_error_m":worst,"bodies":fauna.bodies.size()})
	var received:Dictionary=product.world_target.get("rural_fauna",{})
	check(fauna.valid_state(received) and var_to_bytes(received).size()<8192 and fauna.clock==float(received.clock),"Received herd identities, needs and clock pass strict bounded validation")
	var prior:Dictionary=fauna.capture_state();var malformed:=prior.duplicate(true);malformed.goats[2].position=Vector3(NAN,0,0)
	check(not fauna.receive_state(malformed) and var_to_bytes(prior)==var_to_bytes(fauna.capture_state()),"Invalid fauna packet cannot partially overwrite the live replicated herd")
	var sent:int=lan.metrics.sent_worlds
	lan.publish_world_state({"rural_fauna":prior})
	check(lan.metrics.sent_worlds==sent,"Client public API cannot transmit an authoritative herd world")
	check(life.inventory.meals==1 and life.inventory.tea_visits==1 and game.world_save._remote and game.world_save.save_now()==ERR_UNAVAILABLE,"Animal snapshots preserve private bag and block guest world saves")
	fauna_evidence={"near":fauna.diagnostics(),"maximum_replica_error_m":worst,"world_raw_bytes":lan.metrics.world_raw_bytes,"world_wire_bytes":lan.metrics.world_wire_bytes}
	await say(1,"RURAL_FAUNA_SEEN")
	check(await wait_for(func():return messages.has("RURAL_FAUNA_RETURN"),15),"Host completes actual herd authority checks")
	await stage(Vector3(-250,0,800))
	check(await wait_for(func():return fauna.bodies.is_empty() and fauna._refuge==null,6),"Distant client visit retires all visual goat bodies and refuge")
	await say(1,"RURAL_FAUNA_FAR")

func finish() -> void:
	if lan!=null:lan.leave()
	var metrics:Dictionary=lan.metrics.duplicate() if lan!=null else {}
	var stream_state:Dictionary=game.world_stream.diagnostics() if is_instance_valid(game) else {}
	var audio_refs:Array[WeakRef]=[]
	if is_instance_valid(game):
		for type in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
			for output in game.find_children("*",type,true,false):
				if output.has_stream_playback():audio_refs.append(weakref(output.get_stream_playback()))
		game.queue_free();await frames(3)
	var until:=Time.get_ticks_msec()+1000
	while audio_refs.any(func(ref):return ref.get_ref()!=null) and Time.get_ticks_msec()<until:await process_frame
	check(audio_refs.all(func(ref):return ref.get_ref()==null),"Full-world teardown retires actual native audio")
	var passed:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build/rural-lan")
	FileAccess.open("res://build/rural-lan/"+role+".json",FileAccess.WRITE).store_string(JSON.stringify({"role":role,"passed":passed,"checks":checks,"metrics":metrics,"stream":stream_state,"fauna":fauna_evidence,"elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"engine":Engine.get_version_info().string,"scope":"Real two-process headless ENet main scenes, player and owner positions staged; no physical Android pair."},"\t"))
	print("OROM_RURAL_LAN_PEER_OK" if passed else "OROM_RURAL_LAN_PEER_FAILED")
	quit(0 if passed else 1)
