extends SceneTree
## Real Main + exact existing physical Pen; no sheep are added to default Main.
const Main=preload("res://game/main.tscn")
const Pen=preload("res://game/lr060_chashmasor_sheep_yard.gd")
const Pilot=preload("res://game/lr060_chashmasor_sheep_pilot.gd")
const START:=Vector3(296.58,92.08,1517.68)
var game:Node3D
var source_pen:Node3D
var pilot:Node3D
var checks:=0
var failures:=0
var player_ticks:=0
var player_step:=0.0

func _initialize()->void:
	run.call_deferred()

func check(text_:String,ok:bool,evidence:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print(("PASS " if ok else "FAIL ")+text_+" "+str(evidence))
	return ok

func ticks(count:int)->void:
	for _i in count:await physics_frame

func press_walk(on:bool)->void:
	var key:=InputEventKey.new()
	key.physical_keycode=KEY_W
	key.pressed=on
	Input.parse_input_event(key)
	Input.flush_buffered_events()

func walk(target:Vector3)->bool:
	var prior:Vector3=game.player.global_position
	press_walk(true)
	for _i in 940:
		var direction:Vector3=target-game.player.global_position
		direction.y=0
		if direction.length()<.10:
			press_walk(false)
			await ticks(7)
			return game.player.is_on_floor() and not game.player.in_water
		game.player.yaw=atan2(-direction.x,-direction.z)
		await physics_frame
		var at:Vector3=game.player.global_position
		var step:=at.distance_to(prior)
		player_ticks+=int(step>.003)
		player_step=maxf(player_step,step)
		prior=at
	press_walk(false)
	print("walk stalled ",game.player.global_position," wanted ",target)
	return false

func local(x:float,z:float)->Vector3:
	return source_pen.layout.to_global(Vector3(x,0,z))

func context(target:Node3D,action:StringName)->bool:
	var toward:Vector3=target.interaction_point()-game.player.camera.global_position
	game.player.yaw=atan2(-toward.x,-toward.z)
	game.player.pitch=atan2(toward.y,Vector2(toward.x,toward.z).length())
	await ticks(22)
	game.interaction.refresh_context()
	return game.interaction.target==target and game.interaction.execute(action)

func before_snapshot()->Dictionary:
	var world:Node3D=game.rural_world
	var homes: Array[String]=[]
	for h:Dictionary in world.sites[Pen.SITE].homes:homes.append(str(h.id))
	var fauna:Dictionary=game.rural_fauna.capture_state()
	var ids: Array[String]=[]
	for g:Dictionary in fauna.goats:ids.append(str(g.id))
	return {"homes":homes,"goats":ids}

func ray_body(start:Vector3,end:Vector3,mask:int)->Variant:
	var ray:=PhysicsRayQueryParameters3D.create(start,end,mask,[game.player.get_rid()])
	return game.player.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")

func hidden_block(where:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.position=where+Vector3.UP*.41
	body.collision_layer=1
	var contact:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.24,.56,.24)
	contact.shape=box
	body.add_child(contact)
	game.add_child(body)
	return body

func participant_ready(who:CharacterBody3D,id_:String,role:StringName,soil:Vector2)->bool:
	if not is_instance_valid(who) or str(who.get_meta("authored_plan_id"))!=id_ or who.figure.life_stage!=role:return false
	var p:Vector3=who.global_position
	return who.is_on_floor() and p.distance_to(local(soil.x,soil.y))<.045 		and ray_body(p+Vector3.UP*.86,p+Vector3.UP*.16,4)==who

func finish()->void:
	press_walk(false)
	game.queue_free()
	await ticks(4)
	print("OROM_CHASHMASOR_SHEEP_PILOT_"+("OK" if failures==0 else "FAIL")
		+" "+str({"checks":checks,"failures":failures,"player_motion_ticks":player_ticks,"player_step_m":player_step}))
	quit(0 if failures==0 else 1)

func run()->void:
	root.size=Vector2i(1280,720)
	Engine.max_fps=0
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.first_person=true
	game.player.position=START
	game.player.reset_motion()
	game._update_rural_observers()
	var world:Node3D=game.rural_world
	var cap:=Time.get_ticks_msec()+34000
	while Time.get_ticks_msec()<cap:
		await process_frame
		if world.sites.has(Pen.SITE) and world.is_ground_ready(Pen.CENTRE):break
	if not check("real Main streamed prior Chashmasor and there is no default pilot",
			world.sites.has(Pen.SITE) and world.is_ground_ready(Pen.CENTRE)
			and game.find_child(Pilot.DAM,true,false)==null and game.find_child(Pilot.LAMB,true,false)==null):
		await finish();return
	var older:=before_snapshot()
	source_pen=Pen.new()
	game.add_child(source_pen)
	if not check("identical empty #87 physical pen passes old site admission",source_pen.place_once(world,game.player),source_pen.refusal):
		await finish();return
	await ticks(4)
	pilot=Pilot.new()
	game.add_child(pilot)
	var plan:=Pilot.authored_inventory()
	var forged:=plan.duplicate(true)
	for family:Dictionary in forged.get("households",[]):
		if family.household_id==Pen.FAMILY:family.groups[0].animals[2].guardian_id=Pilot.GROUP+"_02"
	check("wrong planned guardian cannot begin or create any fixture animal",
		not pilot.admit(source_pen,game.player,forged) and pilot.refusal=="unverified_dam_lamb_plan" and pilot.get_child_count()==0)
	var hidden:=hidden_block(local(Pilot.DAM_HOME.x,Pilot.DAM_HOME.y))
	await ticks(3)
	check("hidden native body in spawn volume rejects both rather than partially spawning",
		not pilot.admit(source_pen,game.player,plan) and pilot.refusal=="native_spawn_clearance" and pilot.get_child_count()==0)
	hidden.queue_free()
	await ticks(4)
	if not check("exact planned pair admitted only in the unchanged QA pen",pilot.admit(source_pen,game.player,plan),pilot.refusal):
		await finish();return
	await ticks(12)
	check("both original stage meshes, grounded motives and physical bodies match exact IDs",
		pilot.get_child_count()==2 and participant_ready(pilot.dam,Pilot.DAM,&"adult",Pilot.DAM_HOME)
		and participant_ready(pilot.lamb,Pilot.LAMB,&"lamb",Pilot.LAMB_HOME)
		and pilot.lamb.get_meta("guardian_id")==Pilot.DAM and pilot.find_child(Pilot.GROUP+"_02",true,false)==null)
	check("idle with empty stock, distant art LOD selects far without changing bodies",
		pilot.stage==Pilot.State.IDLE and pilot.dam.distance_walked<.025 and pilot.lamb.distance_walked<.025
		and pilot.dam.figure.is_far() and pilot.lamb.figure.is_far() and source_pen.stock_snapshot().demonstrator[0]==0)
	game.player.enabled=true
	game.player.set_physics_process(true)
	await ticks(12)
	if not check("ordinary walk from the old home path reaches unchanged front gate",
			await walk(Vector3(298.2,92,1518.1)) and await walk(Vector3(298.2,92,1530.0))
			and await walk(Vector3(303.78,92,1530.0))):
		await finish();return
	var opened:=await context(source_pen.gate,&"door_open")
	await ticks(42)
	if not check("normal gate opens with both animals clear of its actual swept opening",
			opened and source_pen.gate.progress>.99 and not source_pen.gate.sweep_occupied()
			and ray_body(local(0,-5.32)+Vector3.UP*.62,local(0,-3.95)+Vector3.UP*.62,16)==null):
		await finish();return
	check("close denied while the actual walking player occupies the hinge",await walk(local(0,-4.07))
		and source_pen.gate.sweep_occupied() and not source_pen.gate.use(game.player,&"door_close"))
	if not check("near passive animals do not close the path to the normal water and covered feed actions",
			await walk(local(.96,-1.77)) and await context(source_pen.feeds[1],Pen.ROW_LABELS[1])
			and await walk(local(.04,-.23)) and await walk(local(.04,1.29))
			and await context(source_pen.feeds[0],Pen.ROW_LABELS[0])
			and not pilot.dam.figure.is_far() and not pilot.lamb.figure.is_far()
			and source_pen.stock_snapshot()=={"feed":3,"water":5,"demonstrator":[1,1,0]}):
		await finish();return
	if not check("ordinary player takes the bounded path crossing before the dam arrives",await walk(local(-.80,-.04))):
		await finish();return
	var prior_held_ticks:int=pilot.numbers.player_yields
	for _i in 420:
		if pilot.stage==Pilot.State.HELD or pilot.numbers.player_yields>=prior_held_ticks+12:break
		await physics_frame
	check("moving dam physically yields to the stationary player instead of touching its volume",
		pilot.numbers.player_yields>=prior_held_ticks+12 and pilot.numbers.final_penetrations==0
		and pilot.stage!=Pilot.State.HELD,pilot.numbers)
	if not check("ordinary player moves to a clear viewing side of the pen",
			await walk(local(.10,-.36)) and await walk(local(1.48,-1.66))):
		await finish();return
	cap=Time.get_ticks_msec()+49000
	while not pilot.complete() and pilot.stage!=Pilot.State.HELD and Time.get_ticks_msec()<cap:
		await physics_frame
	var points:Dictionary=pilot.yard_visit_positions
	check("dam followed by linked lamb visits the physical covered pad and both return bounded to the yard",
		pilot.complete() and points.has(Pilot.DAM) and points.has(Pilot.LAMB)
		and source_pen.shade_at(points[Pilot.DAM]+Vector3.UP*.32)
		and source_pen.shade_at(points[Pilot.LAMB]+Vector3.UP*.28)
		and pilot.dam.global_position.distance_to(local(Pilot.DAM_HOME.x,Pilot.DAM_HOME.y))<.11
		and pilot.lamb.global_position.distance_to(local(Pilot.LAMB_HOME.x,Pilot.LAMB_HOME.y))<.11
		and pilot.dam.distance_walked>7.0 and pilot.lamb.distance_walked>6.0,
		{"stage":pilot.stage,"refusal":pilot.refusal,"local_dam":source_pen.layout.to_local(pilot.dam.global_position),
		"local_lamb":source_pen.layout.to_local(pilot.lamb.global_position),"dam_leg":pilot.dam.index,
		"lamb_leg":pilot.lamb.index,"visits":points})
	check("grounded hoof motion and physical gate, stock and pair clearances stay bounded",
		pilot.numbers.moving_ticks>430 and pilot.numbers.grounded_ticks>850 and pilot.numbers.hoof_queries>1800
		and pilot.numbers.max_step_m<.07 and pilot.numbers.peak_hoof_gap_m<.078
		and pilot.numbers.least_pair_m>.52 and pilot.numbers.least_player_m>.46
		and pilot.numbers.least_gate_envelope_m>.06 and pilot.numbers.least_stock_envelope_m>.03
		and pilot.numbers.final_penetrations==0,pilot.numbers)
	check("actual watcher walks back out normally and closes the same physical hinge",
		await walk(local(.07,-2.63)) and await walk(local(0,-6.03)) and await context(source_pen.gate,&"door_close"))
	await ticks(42)
	check("only the one authorized unit of feed and water changed; old homes and four goats retained",
		source_pen.stock_snapshot()=={"feed":3,"water":5,"demonstrator":[1,1,0]}
		and source_pen.gate.progress<.01 and before_snapshot()==older and older.goats.size()==4 and player_ticks>640 and player_step<.18)
	await finish()
