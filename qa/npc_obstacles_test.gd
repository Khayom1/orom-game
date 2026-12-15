extends SceneTree
## Initial routes/poses and removable blocking fixtures are disclosed below.
## All motion uses the shipped main scene, real capsules/doors/terrain and
## unchanged vehicle physics. No actor is moved to its goal or through a wall.
const Scene=preload("res://game/main.tscn")
const Steering=preload("res://game/npc_obstacle_steering.gd")
const SOURCES=["game/npc.gd","game/npc_obstacle_steering.gd","game/living_world.gd","game/village_resident.gd","game/village_residents.gd","game/rural_resident.gd","game/rural_residents.gd","game/rural_life.gd","game/vehicle.gd"]
var game:Node3D
var checks:Array[Dictionary]=[]
var traces:Dictionary={}
var before:Dictionary={}
var max_step:=0.0
var max_queries:=0
var max_slice:=0
var minimum_car_separation:=INF

func _initialize()->void:run.call_deferred()
func check(title:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))
func frames(count:int)->void:
	for i in count:await physics_frame
func key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()
func stage(actor:CharacterBody3D,start:Vector3,goal:Vector3,state:="walk")->void:
	actor.set_physics_process(false)
	actor.position=Vector3(start.x,game.life.ground(start.x,start.z)+.04,start.z)
	actor.velocity=Vector3.ZERO;actor._last_position=actor.position;actor._blocked_seconds=0
	actor.obstacle_steering.reset();actor.has_seat=false;actor.seated=false
	actor.swim_motion.reset();actor.swimming=false;actor.in_water=false
	actor.state=state;actor.state_age=0;actor.state_duration=1000
	actor._decision_timer=1000;actor.destination=goal
	actor.route=game.life.guide(actor,goal)
	actor.set_physics_process(true)
func barrier(at:Vector3,size:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new();body.name="DisclosedTemporaryBlocker"
	body.collision_layer=16;body.position=at
	var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size
	collision.shape=shape;body.add_child(collision);game.add_child(body)
	return body
func record(actor:CharacterBody3D,label:String,tick:int)->void:
	var info:Dictionary=actor.obstacle_steering.diagnostics()
	max_queries=maxi(max_queries,int(info.peak_global_queries_per_physics_tick))
	max_slice=maxi(max_slice,int(info.max_slice_usec))
	if tick%12==0:
		if not traces.has(label):traces[label]=[]
		traces[label].append({"tick":tick,"at":actor.global_position,"velocity":actor.velocity,"yaw":actor.facing,"goal":actor.destination,"route_size":actor.route.size(),"on_floor":actor.is_on_floor(),"steering":info})
func reach(actor:CharacterBody3D,goal:Vector3,label:String,limit:int,seated:=false)->bool:
	var previous:=actor.position
	for tick in limit:
		await physics_frame
		max_step=maxf(max_step,actor.position.distance_to(previous));previous=actor.position
		record(actor,label,tick)
		if actor.position.distance_to(goal)<(.045 if seated else .29) and actor.route.is_empty() and (actor.seated if seated else true):return true
	return false
func car_overlap(actor:CharacterBody3D)->bool:
	var query:=PhysicsShapeQueryParameters3D.new()
	var capsule:=CapsuleShape3D.new();capsule.radius=.285;capsule.height=1.65
	query.shape=capsule;query.transform=Transform3D(Basis.IDENTITY,actor.position+Vector3.UP*.85);query.collision_mask=16
	for hit in actor.get_world_3d().direct_space_state.intersect_shape(query,16):
		var node:Node=hit.collider
		if node==game.products.vehicle or game.products.vehicle.is_ancestor_of(node):return true
	return false

func run()->void:
	for path:String in SOURCES:before[path]=FileAccess.get_sha256("res://"+path)
	game=Scene.instantiate();game.inspection=true;root.add_child(game);Engine.max_fps=0
	await frames(45)
	game.set_process(false);game.life.set_process(false)
	for person in game.life.humans:person.set_physics_process(false);person.velocity=Vector3.ZERO
	for person in game.village.humans:person.set_physics_process(false);person.velocity=Vector3.ZERO
	for bird in game.life.birds:bird.set_physics_process(false)
	game.player.position=Vector3(7,game._shore_height(7,8)+.04,8);game.player.reset_motion()
	await frames(60)
	var car=game.products.vehicle
	var car_start:Vector3=car.position
	check("the unchanged shipped SUV is physically parked on its actual beach spawn",car.movement_speed()<.02 and car.position.distance_to(Vector3(12,1.64,12.5))<.08,{"position":car.position,"velocity":car.linear_velocity})
	var actor=game.life.humans[3]
	var goal:=Vector3(12,game.life.ground(12,17),17)
	stage(actor,Vector3(12,0,7),goal)
	var line:=PhysicsRayQueryParameters3D.create(actor.position+Vector3.UP*1.1,Vector3(12,actor.position.y+1.1,14),16)
	var hit:Dictionary=actor.get_world_3d().direct_space_state.intersect_ray(line)
	check("the original managed route is obstructed by the real SUV collision",not actor.route.is_empty() and not hit.is_empty() and (hit.collider==car or car.is_ancestor_of(hit.collider)),str(hit.get("collider","")))
	var reached:=false;var touched:=false;var unchanged:=true
	var previous:Vector3=actor.position
	var farthest_side:=0.0
	for tick in 1800:
		await physics_frame
		max_step=maxf(max_step,actor.position.distance_to(previous));previous=actor.position
		record(actor,"parked_car",tick)
		unchanged=unchanged and actor.destination.distance_to(goal)<.001
		farthest_side=maxf(farthest_side,absf(actor.position.x-12))
		if tick%8==0:touched=touched or car_overlap(actor)
		# Once genuine blocking occurs, restore normal periodic decisions. A
		# temporary obstacle must not replace the original goal with a routine.
		if actor.obstacle_steering.waiting:actor._decision_timer=minf(actor._decision_timer,.1)
		if actor.position.distance_to(goal)<.29 and actor.route.is_empty():reached=true;break
	check("real NPC detours around the parked car and reaches its original destination",reached and unchanged and actor.obstacle_steering.detours>=1,{"at":actor.position,"goal":actor.destination,"detours":actor.obstacle_steering.detours})
	check("detour uses open ground outside the car instead of clipping its body",not touched and farthest_side>2.60,{"overlap":touched,"maximum_lateral_m":farthest_side})
	check("the passing NPC does not push or relocate the parked car",car.position.distance_to(car_start)<.025 and car.movement_speed()<.02,car.position-car_start)
	actor.set_physics_process(false);actor.velocity=Vector3.ZERO

	# A whole closed entrance has no legal alternative. Use the real rain-room
	# assignment and original doors; only this removable extra blocker is staged.
	actor=game.life.humans[0]
	game.life.rain=.76;game.life.hour=12.0
	game.player.position=Vector3(20,game.life.ground(20,4)+.04,4);game.player.reset_motion()
	actor.state="shelter"
	goal=game.life.choose_destination(actor,"shelter")
	stage(actor,Vector3(-15,0,13.6),goal,"shelter")
	actor.has_seat=true;actor.seat_position=goal;actor.seat_facing=0;actor._decision_timer=.1
	var entrance=game.lodges.doors[2]
	var block:=barrier(entrance.global_position+Vector3(0,1.06,0),Vector3(1.96,2.12,.42))
	var retained:=true;var stationary_max:=0.0;var last:Vector3=actor.position
	var late_turn:=0.0;var last_yaw:float=actor.facing
	var waited:=false
	for tick in 900:
		await physics_frame
		max_step=maxf(max_step,actor.position.distance_to(last))
		if tick>360:
			stationary_max=maxf(stationary_max,actor.position.distance_to(last))
			late_turn+=absf(wrapf(actor.facing-last_yaw,-PI,PI))
		last_yaw=actor.facing
		last=actor.position;record(actor,"blocked_door",tick)
		retained=retained and actor.destination.distance_to(goal)<.001 and actor.has_seat and actor.seat_position.distance_to(goal)<.001
		var progress:Dictionary=actor.obstacle_steering.diagnostics()
		# Remove the blocker while sampling is genuinely incomplete. A finished
		# validation can retire naturally before deferred queue_free runs.
		if tick>420 and actor.obstacle_steering.failed_searches>=1 and progress.phase=="sample" and int(progress.sampled_cells)<300:waited=true;break
	check("fully blocked real entrance keeps the assigned room and waits safely",waited and retained and not actor.seated and actor.position.z<entrance.global_position.z-.30,{"position":actor.position,"seat":actor.seat_position,"steering":actor.obstacle_steering.diagnostics()})
	check("blocked waiting does not spin or repeatedly walk into the barrier",stationary_max<.003 and late_turn<.05,{"max_late_tick_m":stationary_max,"accumulated_late_turn_rad":late_turn})
	var cancellations:int=actor.obstacle_steering.cancellations
	block.queue_free();await frames(2)
	reached=await reach(actor,goal,"reopened_door",1500,true)
	check("removing the real blocker resumes passage and actual seat contact",reached and actor.destination.distance_to(goal)<.001,{"position":actor.position,"goal":actor.destination})
	check("opening passage cancels partial local search without a leaked job",actor.obstacle_steering.cancellations>cancellations and not actor.obstacle_steering.diagnostics().searching,actor.obstacle_steering.diagnostics())
	check("original entry and room doors remain physical and open for the walker",entrance.slides>0 and game.lodges.doors[0].slides>0,{"entry":entrance.slides,"room":game.lodges.doors[0].slides})
	actor.set_physics_process(false);actor.velocity=Vector3.ZERO
	game.life.rain=0.0

	# A real keyboard-driven player enters the existing route after it starts.
	# The player is never teleported into the walking NPC or removed as a bypass.
	actor=game.life.humans[2]
	goal=Vector3(-1,game.life.ground(-1,7),7)
	stage(actor,Vector3(-8,0,7),goal)
	# The earlier rejected fixture started inside the real seat rock at(-4,5.2).
	# Approach from its unobstructed inland side instead of removing that rock.
	game.player.position=Vector3(-4,game.life.ground(-4,9)+.04,9)
	game.player.yaw=0;game.player.pitch=0;game.player.reset_motion();await frames(20)
	var player_start:Vector3=game.player.position
	key(KEY_W,true)
	for tick in 120:
		await physics_frame
		if game.player.position.z<=7.0:break
	key(KEY_W,false);await frames(16)
	check("dynamic obstruction comes from actual player movement",player_start.z-game.player.position.z>1.5 and game.player.position.distance_to(actor.position)>.58,{"start":player_start,"end":game.player.position})
	var smallest_gap:=INF;retained=true;reached=false;previous=actor.position
	for tick in 1500:
		await physics_frame
		max_step=maxf(max_step,actor.position.distance_to(previous));previous=actor.position
		smallest_gap=minf(smallest_gap,Vector2(actor.position.x-game.player.position.x,actor.position.z-game.player.position.z).length())
		retained=retained and actor.destination.distance_to(goal)<.001
		if actor.obstacle_steering.waiting:actor._decision_timer=minf(actor._decision_timer,.1)
		record(actor,"player_crossing",tick)
		if actor.position.distance_to(goal)<.29 and actor.route.is_empty():reached=true;break
	check("the NPC passes a newly arrived player and continues the same task",reached and retained and actor.obstacle_steering.detours>=1,{"at":actor.position,"goal":actor.destination,"steering":actor.obstacle_steering.diagnostics()})
	check("real player and NPC capsules keep physical separation",smallest_gap>.58,smallest_gap)
	actor.set_physics_process(false);actor.velocity=Vector3.ZERO
	# An eleven-centimetre prop is below the old raised planning clearance but
	# still blocks the actual standing capsule. Keep the real collider enabled.
	actor=game.life.humans[1]
	goal=Vector3(20,game.life.ground(20,15),15)
	stage(actor,Vector3(20,0,9),goal)
	block=barrier(Vector3(20,game.life.ground(20,11)+.055,11),Vector3(3,.11,.30))
	var low_route:int=actor.route.size()
	reached=await reach(actor,goal,"low_barrier",1800)
	check("actual full body detects an ankle-high prop and walks around it",reached and low_route>0 and actor.destination.distance_to(goal)<.001 and actor.obstacle_steering.detours>0,{"at":actor.position,"goal":goal,"barrier_height_m":.11,"steering":actor.obstacle_steering.diagnostics()})
	block.queue_free();actor.set_physics_process(false);actor.velocity=Vector3.ZERO

	# At the managed east edge, the shorter wrong-side bypass leaves navigation
	# coverage. The actual local detour must use supported ground on the left.
	actor=game.life.humans[5]
	game.player.position=Vector3(13,game.life.ground(13,5)+.04,5);game.player.reset_motion()
	goal=Vector3(26,game.life.ground(26,23),23)
	stage(actor,Vector3(26,0,12),goal)
	block=barrier(Vector3(27,game.life.ground(27,17)+1.1,17),Vector3(2.0,2.2,3.4))
	var within:=true;var supported:=true;var leftmost:=26.0;reached=false;previous=actor.position
	for tick in 1800:
		await physics_frame
		max_step=maxf(max_step,actor.position.distance_to(previous));previous=actor.position
		within=within and game.life.REGION.has_point(Vector2i(roundi(actor.position.x),roundi(actor.position.z)))
		supported=supported and actor.position.is_finite() and actor.position.y>game.life.ground(actor.position.x,actor.position.z)-.15
		leftmost=minf(leftmost,actor.position.x);record(actor,"managed_edge",tick)
		if actor.position.distance_to(goal)<.29 and actor.route.is_empty():reached=true;break
	check("obstacle detour respects managed navigation edge and real supported terrain",reached and within and supported and leftmost<25.4,{"at":actor.position,"leftmost_x":leftmost,"within":within,"supported":supported})
	block.queue_free();actor.set_physics_process(false)
	await household_route_checks()
	# Four concurrent route obstructions exercise the global scheduler, not a
	# self-reported single-job limit. Leave jobs pending for the teardown check.
	block=barrier(Vector3(-12,2,9.5),Vector3(26,4,.5))
	var participants:Array=[]
	for index in 4:
		var person=game.life.humans[index]
		var x:float=-21+float(index)*6
		stage(person,Vector3(x,0,7),Vector3(x,game.life.ground(x,13),13))
		participants.append(person)
	var concurrency:Dictionary={}
	for tick in 360:
		await physics_frame
		for person in participants:record(person,"concurrent_"+person.actor_id,tick)
		concurrency=Steering.global_diagnostics()
		if concurrency.peak_active_jobs==3 and concurrency.active_jobs==3:break
	check("independent blocked people share a bounded concurrent planner",concurrency.peak_active_jobs==3 and concurrency.active_jobs<=3 and concurrency.peak_reserved_queries_per_tick<=48,concurrency)
	var suspended:CharacterBody3D
	for person in participants:
		if person.obstacle_steering.diagnostics().searching:suspended=person;break
	var suspended_at:Transform3D=suspended.global_transform
	var suspended_goal:Vector3=suspended.destination
	var suspended_route:Array=suspended.route.duplicate()
	suspended.set_physics_process(false)
	await frames(30)
	check("authority or driver suspension releases the partial planner without moving its actor",not suspended.obstacle_steering.diagnostics().searching and suspended.global_transform==suspended_at and suspended.destination==suspended_goal and suspended.route==suspended_route,suspended.obstacle_steering.diagnostics())
	suspended.set_physics_process(true)
	await frames(20)
	check("resuming ownership preserves the same finite durable route and goal",suspended.destination==suspended_goal and not suspended.route.is_empty() and suspended.route.size()<=256 and suspended.position.is_finite(),suspended.obstacle_steering.diagnostics())
	check("all recovery motion stays ordinary bounded collision movement",max_step<.085,max_step)
	check("shared query budget stays bounded across the actual scene",max_queries<=48 and max_queries>0,{"peak_reserved_queries_per_tick":max_queries,"limit":48,"max_native_slice_usec":max_slice,"soft_budget_usec":1800})
	check("single-player recovery creates no network or microphone session",game.products.lan.state=="offline" and not game.products.lan.microphone_enabled and not game.products.lan._microphone_requested)
	var stable:=true
	for path:String in SOURCES:stable=stable and before[path]==FileAccess.get_sha256("res://"+path)
	check("tested runtime sources remain unchanged for the complete native run",stable,before)
	game.queue_free();await frames(8)
	check("unloading actors cancels every incomplete search and releases its grid",Steering.global_diagnostics().active_jobs==0,Steering.global_diagnostics())
	var ok:=checks.all(func(row):return row.passed)
	var file=FileAccess.open("res://build/npc-obstacles.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":ok,"checks":checks,"traces":traces,"sources":before,"source_stable":stable,"engine":Engine.get_version_info().string,"scope":"Complete main scene; disclosed initial goals/poses, stationary unrelated actors and removable test blockers. Real parked SUV, keyboard player, doors, imported NPC capsule/skin and collision-driven movement. Native CPU observation is not Android/A35 timing."},"\t"));file.close()
	print("OROM_NPC_OBSTACLES_"+("OK" if ok else "FAILED")+" "+str(checks.size()))
	quit(0 if ok else 1)

func household_route_checks()->void:
	# Actual household, furniture reservation and perception. Only the nearby
	# player's initial position and time/weather conditions are arranged.
	for tick in 600:
		if game.village.nav_ready:break
		await physics_frame
	var person:Node3D=game.village.humans[0]
	game.village.hour=23.0
	var planned:bool=game.village._begin_plan(person,"night_rest",game.village._furniture_goal(person.assigned_bed))
	var original_goal:String=person.goal_id
	var original_reservation:String=person.reservation_id
	var original_route:Array=person.route.duplicate()
	game.player.position=person.global_position+Vector3(0,0,-.50);game.player.reset_motion()
	person.facing=0;person._perceive(game.player)
	check("a real household bed route and nearby perceived player reproduce the ownership conflict",planned and person.sees_player and person.perceived_distance<.57 and not original_route.is_empty(),{"goal":original_goal,"reservation":original_reservation,"distance":person.perceived_distance})
	person._decide()
	check("passing player does not replace the household's night destination or release its bed",person.goal_id==original_goal and person.reservation_id==original_reservation and person.route==original_route and game.village.select_activity(person)=="night_rest",{"goal":person.goal_id,"reservation":person.reservation_id,"activity":person.daily_activity})
	game.village.hour=12.0;game.village.rain=.78
	person._decide()
	check("real rain still preempts a previous household plan despite the nearby player",game.village.select_activity(person)=="shelter" and person.daily_activity=="shelter" and not person.route.is_empty(),person.daily_activity)
	person.alarm=.90;person._decide()
	check("actual danger still preempts the retained household destination",person.daily_activity=="flee" and person.state=="flee",person.daily_activity)
	person.begin_conversation(game.player.position,game.village.clock_seconds)
	check("explicit conversation releases the interrupted reservation through the existing interaction",person.state=="attend" and person.route.is_empty() and person.reservation_id.is_empty(),person.state)
	person.conversation_until=-1;person.alarm=0;person.route.clear()
	check("an idle household resident can still step aside for a close player",game.village.select_activity(person)=="yield")
	# Rural near and logical residents share the same selector. Its live record
	# must use the current route, not an older periodic persistence snapshot.
	var rural_person:=preload("res://game/rural_resident.gd").new()
	rural_person.actor_id="bog_rustam"
	rural_person.visuals_enabled=false
	rural_person.position=game.rural_life.records[rural_person.actor_id].position
	game.add_child(rural_person);rural_person.set_physics_process(false)
	rural_person.route.assign([Vector3(-235,34,820),Vector3(-234,34,820)])
	rural_person.sees_player=true;rural_person.perceived_distance=.5
	var value:Dictionary=game.rural_life.live_record(rural_person)
	value.hunger=.90;value.alarm=0;value.conversation_until=-1
	game.rural_life.hour=9;game.rural_life.rain=0
	check("rural live planning observes the actual current route and keeps urgent hunger available",value.route==rural_person.route and game.rural_life.choose_activity(value)=="meal",{"route":value.route,"activity":game.rural_life.choose_activity(value)})
	value.route=[]
	check("an idle rural record retains ordinary personal-space yielding",game.rural_life.choose_activity(value)=="yield")
	rural_person.free()
