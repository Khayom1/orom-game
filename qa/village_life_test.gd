extends SceneTree
const Life=preload("res://game/village_residents.gd")
const Climate=preload("res://game/climate.gd")
const Layout=preload("res://game/village_layout.gd")
var results: Array[Dictionary]=[]
var world: Node3D
var village
var settlement
var observer: CharacterBody3D
var maximum_step:=0.0

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant="") -> void:
	results.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count: int) -> void:
	for i in count: await physics_frame

func solid(at: Vector3, size: Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	body.position=at
	var collision:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size
	collision.shape=shape
	body.add_child(collision)
	world.add_child(body)
	return body

func wait_for_residents(activity: String, limit: int) -> bool:
	var last: Dictionary={}
	for resident in village.humans: last[resident.actor_id]=resident.global_position
	for tick in limit:
		await physics_frame
		var done:=true
		for resident in village.humans:
			maximum_step=maxf(maximum_step,resident.global_position.distance_to(last[resident.actor_id]))
			last[resident.actor_id]=resident.global_position
			done=done and resident.daily_activity==activity and resident.arrived and resident.seated
		if done: return true
	return false

func _run() -> void:
	Engine.max_fps=0
	world=Node3D.new()
	root.add_child(world)
	# Actual settlement structures/doors/furniture on a flat fixture pad. Terrain
	# integration is checked by the main-scene gate, not invented in this fixture.
	solid(Vector3(0,Layout.LEVEL-0.5,155),Vector3(130,1,126))
	observer=CharacterBody3D.new()
	observer.position=Vector3(0,Layout.LEVEL+0.05,110)
	world.add_child(observer)
	var climate:=Climate.new()
	var source: Script=load("res://game/settlement.gd")
	check("real settlement module is present",source!=null)
	if source==null: await finish();return
	settlement=source.new()
	settlement.configure(func(_x: float,_z: float)->float:return Layout.LEVEL,climate)
	world.add_child(settlement)
	village=Life.new()
	village.save_enabled=false
	world.add_child(village)
	village.setup(observer,func(_x: float,_z: float)->float:return Layout.LEVEL,settlement,climate,false)
	var stable: Array=[]
	var beds: Dictionary={}
	var families: Dictionary={}
	for resident in village.humans:
		stable.append(resident.actor_id)
		beds[resident.assigned_bed]=true
		families[resident.household_id]=int(families.get(resident.household_id,0))+1
	check("six stable adult identities in three two-person households",stable==["navruz","mehrona","farhod","shirin","bahrom","gulnora"] and families=={"family_01":2,"family_02":2,"family_03":2},families)
	check("every person has a different real bed marker",beds.size()==6 and not beds.has("") and village.furniture.size()>=12,beds.keys())
	for i in 100:
		if village.nav_ready:break
		await physics_frame
	check("bounded navigation samples the actual village collision geometry",village.nav_ready and village._navigation_queries>1000,village._navigation_queries)
	var complete_routes:=true
	var route_lengths: Dictionary={}
	for resident in village.humans:
		var bed: Dictionary=village.furniture[resident.assigned_bed]
		var path: Array=village.route_for(resident.global_position,bed.feet)
		route_lengths[resident.actor_id]=path.size()
		complete_routes=complete_routes and not path.is_empty() and path.back().distance_to(bed.feet)<0.06
	check("all six own-bed routes reach an exact supported foot marker",complete_routes,route_lengths)
	var tea_routes:=true
	var tea_missing: Array=[]
	for item in settlement.community_seats:
		var route: Array=village.route_for(village.humans[0].global_position,item.feet)
		if route.is_empty():tea_missing.append(item.id);tea_routes=false
	check("every community seat has a collision-clear final approach",tea_routes,tea_missing)
	var first=village.humans[0]
	var second=village.humans[1]
	check("a resident cannot reserve another person's assigned bed",not village.reserve(second.assigned_bed,first))
	var observer_start:=observer.global_position
	observer.global_position=village.furniture[first.assigned_bed].feet
	check("a player already at furniture prevents the claim",not village.reserve(first.assigned_bed,first))
	observer.global_position=observer_start
	village.apply_conditions({"hour":14.0,"rain":0.8,"wind":0.45,"fog":0.1,"rain_in":0.0})
	var shelter_done:=await wait_for_residents("shelter",1500)
	check("six residents physically enter their own home and reach seats in rain",shelter_done,village.diagnostics().people)
	var inside:=true
	var contact:=true
	for resident in village.humans:
		inside=inside and village.home_contains(resident.home_id,resident.global_position)
		contact=contact and resident.global_position.distance_to(resident.seat_position)<0.06
	check("shelter uses real indoor bounds and exact furniture contact",inside and contact)
	var door_slides:=0
	for door in settlement.doors: door_slides+=door.slides
	check("real doors open while residents walk through them",door_slides>=3,door_slides)
	check("occupied seats have exclusive claims",village.reservations.size()==6 and village.reservations.values().size()==6,village.reservations)
	check("normal household movement never teleports",maximum_step<0.25,maximum_step)
	# Exercise actual line-of-sight against a newly added solid partition.
	for resident in village.humans: resident.set_physics_process(false)
	var pair_gap: float=first.global_position.distance_to(second.global_position)
	check("family seating permits a nearby conversation",pair_gap<3.6,pair_gap)
	var middle: Vector3=(first.global_position+second.global_position)*0.5
	var barrier:=solid(middle+Vector3.UP,Vector3(0.2,2.0,2.0))
	var along: Vector3=second.global_position-first.global_position
	barrier.rotation.y=atan2(-along.z,along.x)
	await frames(2)
	village.family_memory.clear()
	village._family_conversations()
	check("family conversation cannot pass through a solid wall",not village.family_memory.has(first.household_id))
	barrier.queue_free()
	await frames(2)
	village.family_memory.clear()
	var social_before: float=first.social_need
	village._family_conversations()
	check("real nearby family interaction changes bounded memory and social need",village.family_memory.has(first.household_id) and first.social_need<social_before,village.family_memory)
	for resident in village.humans: resident.set_physics_process(true)
	village.apply_conditions({"hour":22.7,"rain":0.0,"wind":0.2,"fog":0.0,"rain_in":20.0})
	var night_done:=await wait_for_residents("night_rest",1800)
	check("night rest walks to six separately assigned bed edges",night_done,village.diagnostics().people)
	var own_beds:=true
	for resident in village.humans: own_beds=own_beds and resident.reservation_id==resident.assigned_bed and resident.seated and resident.arrived
	check("night rest retains exclusive own-bed occupancy without a lying claim",own_beds and not village.diagnostics().lying_sleep)
	# Daylight releases the night plan through the real planner, then a concrete
	# tea visit exercises the road and the separate public building entrance.
	village.apply_conditions({"hour":8.3,"rain":0.0,"wind":0.2,"fog":0.0,"rain_in":20.0})
	for resident in village.humans:
		resident.fatigue=0.10
		resident.social_need=0.90
		resident.home_need=0.10
		resident.wander_need=0.20
		resident._decision_timer=0.0
	await frames(4)
	check("daylight releases completed night rest without a timed lock",first.daily_activity!="night_rest" and second.daily_activity!="night_rest")
	var tea_done:=false
	for tick in 5400:
		await physics_frame
		if first.daily_activity=="tea" and first.arrived and first.seated and second.daily_activity=="tea" and second.arrived and second.seated:
			tea_done=true;break
	check("family walks from home to two real teahouse seats",tea_done,{"first":first.global_position,"first_activity":first.daily_activity,"first_goal":first.goal_id,"second":second.global_position,"second_activity":second.daily_activity,"second_goal":second.goal_id})
	var line: Dictionary=village.dialogue.choose("navruz","village_home")
	check("new household facts are authored text with no invented voice recording",line.text.contains("Наврӯз") and line.text.contains("Меҳрона") and not line.voice_available,line)
	var generic: Dictionary=village.dialogue.choose("mehrona","village_quiet",{"hour":14.0})
	check("generic reused speech keeps a real existing voice profile",generic.speaker=="Меҳрона" and generic.voice_profile=="farzona" and generic.voice_available,generic.voice_path)
	check("owner offers locked car with stable ID",first.lending_offer()=="family_01_car" and village.humans[4].lending_offer()=="family_03_car" and second.lending_offer().is_empty())
	first.lending_response(true)
	check("dialogue response alone cannot unlock an owned vehicle",first.lending_offer()=="family_01_car")
	var snapshot: Dictionary=village.capture_state()
	var local_affinity: float=first.family_affinity
	village.role_changed(true)
	village.receive_state(snapshot)
	await frames(3)
	check("replicas receive six bounded actors and stop local simulation",village._network_targets.size()==6 and not first.is_physics_processing() and village._replica)
	observer.global_position=first.global_position+Vector3(0.8,0,0)
	check("replica exposes only reachable explicit owner borrowing",village.action_available(first,observer) and first.lending_offer()=="family_01_car")
	check("replica cannot authorize an ordinary household conversation",village.interact(first,&"talk",observer).get("reason")=="host_authority")
	observer.global_position=observer_start
	var original_targets: Dictionary=village._network_targets.duplicate(true)
	var bad: Dictionary=snapshot.duplicate(true)
	bad.people[0].position=Vector3(INF,0,0)
	village.receive_state(bad)
	check("non-finite network position is rejected atomically",village._network_targets==original_targets)
	bad=snapshot.duplicate(true)
	bad.people[0].reservation=second.assigned_bed
	village.receive_state(bad)
	check("foreign bed and duplicated network claim cannot replace valid state",village._network_targets==original_targets)
	bad=snapshot.duplicate(true)
	bad.people[0].id="unknown_person"
	village.receive_state(bad)
	check("unknown actor snapshot is rejected",village._network_targets==original_targets)
	first.family_affinity=0.0
	village.role_changed(false)
	check("leaving LAN restores local household memory and live planning",first.is_physics_processing() and is_equal_approx(first.family_affinity,local_affinity) and village.reservations.is_empty())
	village.storage_path="user://village-qa-%d.json"%OS.get_process_id()
	village.save_enabled=true
	var fatigue: float=first.fatigue
	check("bounded village memory writes successfully",village.save_memory()==OK)
	first.fatigue=0.99
	village._load_memory()
	check("local need and family memory survive reload",is_equal_approx(first.fatigue,fatigue) and village.family_memory.has(first.household_id))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(village.storage_path))
	village.save_enabled=false
	# Closing a scene before navigation finishes must not leave an awaited
	# function retaining PhysicsShapeQueryParameters3D or a GodotShape3D RID.
	var short_life:=Life.new()
	short_life.save_enabled=false
	world.add_child(short_life)
	short_life.setup(observer,func(_x:float,_z:float)->float:return Layout.LEVEL,settlement,climate,false)
	await frames(3)
	check("short-lived scene actually has unfinished incremental navigation",not short_life.nav_ready and short_life._nav_query!=null)
	var query_ref: WeakRef=weakref(short_life._nav_query)
	var shape_ref: WeakRef=weakref(short_life._nav_query.shape)
	short_life.free()
	await frames(2)
	check("early scene destruction releases navigation query and shape",query_ref.get_ref()==null and shape_ref.get_ref()==null)
	await finish()

func finish() -> void:
	var passed:=true
	for result in results: passed=passed and bool(result.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/village-life.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":results,"source":Engine.get_version_info().string,"maximum_physics_step_m":maximum_step,"scope":"Actual settlement collision, doors and furniture with real CharacterBody locomotion; supported seated night rest, no lying animation or physical-device performance claim"},"\t"))
	file.close()
	if is_instance_valid(world): world.queue_free()
	await frames(4)
	print("OROM_VILLAGE_LIFE_OK "+str(results.size()) if passed else "OROM_VILLAGE_LIFE_FAILED")
	quit(0 if passed else 1)
