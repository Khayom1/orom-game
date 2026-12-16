extends SceneTree
## Boot the actual game. The first witness stands on the original road; a
## separate later observer placement proves retirement, not a walking claim.
const Main=preload("res://game/main.tscn")
const Registry=preload("res://game/infill_household_registry.gd")
const START:=Vector3(-250,34.07,800)
const LONG_VIEW:=Vector3(0,6.57,194)
var game:Node3D
var pilot:Node3D
var checks:=0
var failed:=0
var maximum_burst:=0

func _initialize()->void:
	run.call_deferred()

func check(title:String,result:bool,value:Variant="")->bool:
	checks+=1
	if not result:failed+=1
	print(("PASS " if result else "FAIL ")+title+" "+str(value))
	return result

func await_frames(n:int)->void:
	for index in n:await physics_frame

func wait_for(predicate:Callable,seconds:float,burst:=false)->bool:
	var end:=Time.get_ticks_msec()+int(seconds*1000)
	var prior:int=pilot.active.size()
	while Time.get_ticks_msec()<end:
		await physics_frame
		if burst:
			var now:int=pilot.active.size()
			maximum_burst=maxi(maximum_burst,now-prior)
			prior=now
		if predicate.call():return true
	return false

func place_observer(at:Vector3)->void:
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.first_person=true
	game.player.position=at
	game.player.reset_motion()
	game._update_rural_observers()

func all_supported_walkers()->bool:
	if pilot.active.size()!=4:return false
	for person:CharacterBody3D in pilot.active.values():
		if not person.is_on_floor() or person.travelled<.52 or not person.ready_for_visit:
			return false
	return true

func actors_ok()->bool:
	var bodies:=get_nodes_in_group("orom_infill_resident")
	if bodies.size()!=4:return false
	var stage:Dictionary={}
	var per_home:Dictionary={}
	for actor:CharacterBody3D in bodies:
		if not pilot.records.has(actor.actor_id):return false
		var row:Dictionary=pilot.records[actor.actor_id]
		var body:CollisionShape3D
		for part in actor.get_children():
			if part is CollisionShape3D:body=part
		if not is_instance_valid(body) or not body.shape is CapsuleShape3D:return false
		if actor.fitted==null or actor.fitted.get_meta("wearer")!=actor.actor_id or actor.avatar==null or not actor.avatar.ready_for_animation:
			return false
		stage[row.member.life_stage]=body.shape.height
		per_home[row.home]=int(per_home.get(row.home,0))+1
	return per_home=={"bog_infill_01":2,"bog_infill_02":2} and stage.has("child") and stage.has("adolescent") \
		and stage.has("adult") and float(stage.child)<float(stage.adolescent) and float(stage.adolescent)<float(stage.adult)

func sees_actor(person:CharacterBody3D)->bool:
	var camera:Camera3D=game.player.camera
	var target:Vector3=person.global_position+Vector3.UP*(1.10 if person.member.life_stage!="child" else .82)
	var direction:=target-camera.global_position
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=atan2(direction.y,Vector2(direction.x,direction.z).length())
	await await_frames(34)
	target=person.global_position+Vector3.UP*(1.10 if person.member.life_stage!="child" else .82)
	var q:=PhysicsRayQueryParameters3D.create(camera.global_position,target,1|16,[game.player.get_rid()])
	var blocked:=camera.get_world_3d().direct_space_state.intersect_ray(q)
	return blocked.is_empty() and camera.is_position_in_frustum(target) and person.avatar.is_visible_in_tree()

func past_legacy_contract()->bool:
	var state:Dictionary=game.rural_life.save_state()
	var sr:Dictionary=game.village._memory_snapshot()
	return state.version==1 and state.records.size()==12 and sr.residents.size()==6 \
		and not state.records.has("p021_n01") and not sr.residents.has("p022_n01") and game.rural_life._validate_saved(state)

func run()->void:
	root.size=Vector2i(1280,720)
	Engine.max_fps=0
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	place_observer(START)
	pilot=game.rural_world.get_node("InfillHouseholds")
	check("exactly ten immutable records scoped to the two physically bound homes",
		pilot.records.size()==10 and Registry.HOUSEHOLDS.size()==2
		and not pilot.records.has("navruz") and not pilot.records.has("p023_n01"))
	var ready:=await wait_for(func():return pilot.active.size()==4,32,true)
	if not check("Main streams both pilot houses; at most one join per step and four total",
		ready and maximum_burst<=1 and pilot.peak_active==4,pilot.diagnostics()):
		await finish();return
	check("both real household cohorts use their fitted identities and age-sized capsules",actors_ok(),pilot.active.keys())
	game.player.enabled=true;game.player.set_physics_process(true)
	check("four native actors move on grounded house paths using the established animation API",
		await wait_for(all_supported_walkers,13),pilot.diagnostics())
	var a:CharacterBody3D=pilot.active.get("household_p021:1")
	var b:CharacterBody3D=pilot.active.get("household_p022:1")
	check("the two ordinary porch actors can be seen using the existing Main camera",
		is_instance_valid(a) and is_instance_valid(b) and await sees_actor(a) and await sees_actor(b))
	check("legacy village/rural save validators still retain all eighteen original profiles",past_legacy_contract())
	var prior:Dictionary={}
	for person:CharacterBody3D in pilot.active.values():prior[person.actor_id]=person.global_position
	# Inject status only, via the actual signal-emitting setter. No sockets.
	game.products.lan._set_status("hosting","fixture (no transport)")
	check("offline-only pilot synchronously clears physical collision on host status",
		pilot.active.is_empty() and is_instance_valid(a) and a.collision_layer==0 and is_instance_valid(b) and b.collision_layer==0)
	game.products.lan._set_status("joining","fixture (no transport)")
	await await_frames(65)
	check("join status does not spawn or leave visible pilot bodies",
		pilot.active.is_empty() and get_nodes_in_group("orom_infill_resident").is_empty() and not pilot.diagnostics().offline)
	game.products.lan._set_status("offline","fixture (no transport)")
	if check("ordinary offline play reliably reactivates the same cohort",
		await wait_for(func():return pilot.active.size()==4,12),pilot.diagnostics()):
		var matched:=true
		for person:CharacterBody3D in pilot.active.values():
			var row:Dictionary=pilot.records[person.actor_id]
			matched=matched and prior.has(person.actor_id) and (row.position as Vector3).distance_to(prior[person.actor_id])<.025
		check("offline reactivation retains measured positions instead of warping logical records",matched)
	place_observer(LONG_VIEW)
	var before_ticks:int=pilot.logical_steps
	check("a distant view leaves ten logical records and zero physical pilot bodies",
		await wait_for(func():return (pilot.active.is_empty() and pilot.logical_steps>=before_ticks+3
			and game.rural_life.near_sites.is_empty()),14),pilot.diagnostics())
	var saved:Dictionary={}
	for id:String in prior:saved[id]=pilot.records[id].position
	await await_frames(74)
	var unmoved:=true
	for id:String in prior:unmoved=unmoved and pilot.records[id].position==saved[id]
	var legacy_far_ok:=past_legacy_contract()
	check("unobserved logical records never invent travel or alter old saves",
		unmoved and pilot.records.size()==10 and pilot.peak_active==4 and legacy_far_ok,
		{"positions_unchanged":unmoved,"legacy_v1_valid":legacy_far_ok,"active_now":pilot.active.size()})
	place_observer(START)
	var return_ready:=await wait_for(func():return pilot.active.size()==4,24)
	var next_ids:Array=[]
	for body:Node3D in pilot.active.values():next_ids.append(body.actor_id)
	next_ids.sort()
	check("a later visit shows a different stable cohort, not a visible mid-visit substitution",
		return_ready and pilot.visit==1 and next_ids==["p021_n02","p021_n03","p022_n03","p022_n06"],
		{"actors":next_ids,"cap":pilot.peak_active})
	await finish()

func finish()->void:
	game.queue_free()
	await await_frames(4)
	print("OROM_INFILL_ACTIVATION_"+("OK" if failed==0 else "FAIL")+" "+str({"checks":checks,"failures":failed}))
	quit(0 if failed==0 else 1)
