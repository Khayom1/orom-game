extends Node3D
## Stable rural lives: physical capsules near observers, bounded route walking
## and needs far away. No elapsed-wall-clock catch-up, fake voices or teleport
## to scheduled destinations. Host authority and offline history are separate.
signal subtitle_requested(text: String, speaker: String, duration: float)
signal voice_requested(path: String, at: Vector3, pitch: float)
signal stepped(at: Vector3, facing: float, foot: float, water: bool)
const Layout=preload("res://game/rural_layout.gd")
const Anchors=preload("res://game/rural_anchors.gd")
const Profiles=preload("res://game/rural_profiles.gd")
const HouseholdRoutine=preload("res://game/rural_household_schedule.gd")
const Near=preload("res://game/rural_residents.gd")
const RuralResident=preload("res://game/rural_resident.gd")
const Vehicle=preload("res://game/vehicle.gd")
const TRIP_ACTOR:="bog_aziz"
const TRIP_VEHICLE:="bogiston_pickup"
const TRIP_STATES: Array=["car_approach","car_board","car_drive","car_exit"]
const NEAR_DISTANCE:=225.0
const FAR_DISTANCE:=250.0
const STEP:=0.5
const ACTIVITIES: Array=["walk","home_rest","night_rest","family_time","tea","phone","conversation","shelter","flee","yield","meal","work","garden","shop"]
const STATES: Array=["walk","rest","shelter","phone","attend","flee","yield"]
var player: CharacterBody3D
var rural_world: Node3D
var climate: RefCounted
var visuals_enabled:=true
var save_enabled:=true
var storage_path:="user://OROM-rural.bin"
var records: Dictionary={}
var profile_by_id: Dictionary={}
var sites: Dictionary={}
var anchors: Dictionary={}
var near_sites: Dictionary={}
var families: Dictionary={}
var services: Dictionary={}
var observers: Array[Vector3]=[]
var inventory: Dictionary={"bread":0,"meals":0,"last_service":-100.0,"tea_visits":0}
var clock_seconds:=0.0
var hour:=8.2
var day:=0
var rain:=0.0
var wind:=.28
var fog:=0.0
var _conditions: Dictionary={}
var _replica:=false
var _offline_state: Dictionary={}
var _step_accumulator:=0.0
var _transition_clock:=0.0
var _save_clock:=0.0
var _initialized:=false
var _logical_steps:=0
var _activations:=0
var _deactivations:=0
var _maximum_logical_step:=0.0
var _rejected_snapshots:=0
var _last_error:=""
var _peer_inventories: Dictionary={}
var _service_silent:=false
var _conversation_silent:=false
var _peer_memories: Dictionary={}
var _network_received:=false
var _trip_actors: Dictionary={}
var delivery: Node
var driver: Node:
	get:return delivery.driver if delivery!=null else null
var humans: Array[CharacterBody3D]:
	get:
		var result: Array[CharacterBody3D]=[]
		for simulation in near_sites.values():result.append_array(simulation.humans)
		for person in _trip_actors.values():result.append(person)
		return result

func setup(observer: CharacterBody3D, world: Node3D, climate_model: RefCounted, visuals:=true) -> void:
	if _initialized:return
	_initialized=true
	player=observer;rural_world=world;climate=climate_model;visuals_enabled=visuals
	for definition: Dictionary in Layout.VILLAGES:
		var id:=str(definition.id)
		sites[id]=definition
		anchors[id]=Anchors.describe(definition)
		services[id]={"stock":12,"capacity":24,"produced_today":0,"production_seconds":0.0,"day":0,"served":0,"inspection_count":0,"incoming":0}
		for home: Dictionary in definition.homes:
			families[str(home.household)]={"site":id,"home":str(home.id),"pantry":8,"capacity":12,"conversations":0,"last_conversation":-100.0,"meals":0,"harvest_today":0,"harvest_seconds":0.0,"day":0}
	for i in Profiles.PEOPLE.size():
		var profile: Dictionary=Profiles.PEOPLE[i]
		profile_by_id[str(profile.id)]=profile
		var home: Dictionary=anchors[profile.site].homes[profile.home]
		var at: Vector3=home.yard+Vector3(-.7 if i%2==0 else .7,0,0)
		records[str(profile.id)]={"id":str(profile.id),"site":str(profile.site),"home":str(profile.home),"family":str(profile.family),"relative":str(profile.relative),"job":str(profile.job),"bed":str(home.beds[i%2].id),"position":at,"velocity":Vector3.ZERO,"yaw":0.0,"route":[],"goal":"","reservation":"","activity":"walk","state":"walk","arrived":false,"seated":false,"arrival_at":-1.0,"plan_until":0.0,"next_decision":float(i)*.13,"fatigue":.16+float(i%3)*.07,"social":.30+float(i%2)*.20,"wander":.50,"home_need":.18,"hunger":.22+float(i%3)*.08,"relationship":0.0,"affinity":.65,"alarm":0.0,"visits":0,"encounters":0,"last_seen":-100.0,"recent":[],"heard":[],"meals":0,"meal_goal":"","work_seconds":0.0,"blocked_seconds":0.0,"food_carried":0,"trip_active":false,"vehicle_id":"","vehicle_seat":-1,"mode":"logical"}
	if climate!=null:apply_conditions(climate.conditions)
	delivery=preload("res://game/rural_delivery.gd").new();delivery.name="VillageDelivery";add_child(delivery);delivery.setup(self)
	if save_enabled:load_memory()
	if rural_world.has_signal("site_loaded"):rural_world.site_loaded.connect(_site_loaded)
	if rural_world.has_signal("site_unloading"):rural_world.site_unloading.connect(_site_unloading)
	set_observers([player.global_position] if player!=null else [])
	_update_near_sites()

func set_observers(values: Array) -> void:
	observers.clear()
	for point in values:
		if point is Vector3 and point.is_finite() and observers.size()<16:observers.append(point)
	if observers.is_empty() and is_instance_valid(player):observers.append(player.global_position)

func _site_loaded(_id: String,_site: Node3D) -> void:
	_transition_clock=.4

func _site_unloading(id: String,_site: Node3D) -> void:
	_deactivate(id)

func _nearest_observer(id: String) -> float:
	var best:=INF
	for at in observers:
		var center: Vector2=sites[id].center
		best=minf(best,Vector2(at.x-center.x,at.z-center.y).length())
		for person: Dictionary in records.values():
			if person.site==id:best=minf(best,at.distance_to(person.position))
	return best

func _update_near_sites() -> void:
	if not is_instance_valid(rural_world):return
	for id: String in sites:
		var distance:=_nearest_observer(id)
		var loaded: bool=rural_world.sites.has(id) and is_instance_valid(rural_world.sites[id]) and bool(rural_world.sites[id].is_built)
		if near_sites.has(id):
			if not loaded or distance>FAR_DISTANCE:_deactivate(id)
		elif loaded and distance<=NEAR_DISTANCE and (not _replica or _network_received):
			var ready:=true
			for person: Dictionary in records.values():
				if person.site==id and not rural_world.is_ground_ready(person.position):ready=false;break
			if ready:_activate(id,rural_world.sites[id])

func _activate(id: String,settlement: Node3D) -> void:
	if near_sites.has(id):return
	var simulation:=Near.new()
	simulation.name=id.capitalize()+"Residents"
	var profiles: Array=Profiles.for_site(id).filter(func(profile):return not _trip_actors.has(str(profile.id)))
	simulation.configure(self,sites[id],profiles)
	add_child(simulation)
	simulation.setup(player,rural_world.ground_height,settlement,climate,visuals_enabled)
	simulation.import_records(records,_replica)
	simulation.apply_conditions(_conditions)
	simulation.subtitle_requested.connect(func(text: String,speaker: String,duration: float):
		if not _conversation_silent:subtitle_requested.emit(text,speaker,duration))
	simulation.voice_requested.connect(func(path: String,at: Vector3,pitch: float):voice_requested.emit(path,at,pitch))
	simulation.stepped.connect(func(at: Vector3,yaw: float,foot: float,water: bool):stepped.emit(at,yaw,foot,water))
	near_sites[id]=simulation
	for record: Dictionary in records.values():
		if record.site==id:record.mode="physical" if not _replica else "replica"
	_activations+=1

func _deactivate(id: String,force:=false) -> void:
	if not near_sites.has(id):return
	if not force and id in retained_sites():return
	var simulation: Node3D=near_sites[id]
	if not _replica:
		for person in simulation.humans:sync_person(person)
	for person in simulation.humans:person.set_physics_process(false)
	remove_child(simulation)
	simulation.queue_free()
	near_sites.erase(id)
	for record: Dictionary in records.values():
		if record.site==id:record.mode="logical" if not _replica else "replica"
	_deactivations+=1

func live_record(person: Node3D) -> Dictionary:
	var value: Dictionary=records[person.actor_id].duplicate(false)
	value.position=person.global_position;value.velocity=person.velocity;value.yaw=person.facing
	value.fatigue=person.fatigue;value.social=person.social_need;value.wander=person.wander_need;value.home_need=person.home_need
	value.activity=person.daily_activity;value.goal=person.goal_id;value.arrived=person.arrived;value.alarm=person.alarm
	value.route=person.route.duplicate()
	value.sees_player=person.sees_player;value.player_distance=person.perceived_distance;value.personal_space=person.personal_space
	value.conversation_until=person.conversation_until
	return value

func sync_person(person: Node3D) -> void:
	if not is_instance_valid(person) or not records.has(person.actor_id):return
	var record: Dictionary=records[person.actor_id]
	for pair in [["position","global_position"],["velocity","velocity"],["yaw","facing"],["fatigue","fatigue"],["social","social_need"],["wander","wander_need"],["home_need","home_need"],["relationship","relationship"],["affinity","family_affinity"],["alarm","alarm"],["visits","completed_visits"],["activity","daily_activity"],["state","state"],["goal","goal_id"],["arrived","arrived"],["seated","seated"],["reservation","reservation_id"],["arrival_at","arrived_at"],["plan_until","plan_until"]]:record[pair[0]]=person.get(pair[1])
	record.yaw=wrapf(float(record.yaw),-PI,PI)
	record.route=person.route.duplicate()
	record.heard=person.heard_memory.duplicate(true)
	record.trip_active=bool(person.get_meta("npc_trip_active",false))
	record.vehicle_id=str(person.get_meta("npc_vehicle_id","")) if record.trip_active else ""
	record.vehicle_seat=int(person.get_meta("npc_vehicle_seat",-1)) if record.trip_active else -1
	if record.trip_active:
		record.activity="work"
		record.goal="";record.reservation="";record.arrived=false;record.route=[]
	person.hunger=float(record.hunger)
	person.food_carried=int(record.food_carried)

func _sync_near() -> void:
	if _replica:return
	for simulation in near_sites.values():
		for person in simulation.humans:sync_person(person)
	for person in _trip_actors.values():sync_person(person)

func apply_conditions(value: Dictionary) -> void:
	_conditions=value.duplicate(false)
	hour=clampf(float(value.get("hour",hour)),0,24)
	day=maxi(0,int(value.get("day",day)))
	rain=clampf(float(value.get("rain",rain)),0,1)
	wind=clampf(float(value.get("wind",wind)),0,1)
	fog=clampf(float(value.get("fog",fog)),0,1)
	for simulation in near_sites.values():simulation.apply_conditions(value)

func _night(value: Dictionary) -> bool:
	var model: int=profile_by_id[value.id].model
	return hour>=21.0+float(model%3)*.12 or hour<5.6+float(model%3)*.15

func _shelter() -> bool:return rain>.08 or wind>.73 or fog>.55

func scheduled_open(id: String) -> bool:
	return hour>=6.5 and hour<16.5 if sites[id].service=="bakery" else hour>=9.0 and hour<17.5

func choose_activity(value: Dictionary,simulation: Node3D=null) -> String:
	if float(value.get("conversation_until",0))>clock_seconds:return "conversation"
	if float(value.alarm)>.55:return "flee"
	if value.route.is_empty() and bool(value.get("sees_player",false)) and float(value.get("player_distance",100))<float(value.get("personal_space",1.25))*.57:return "yield"
	if _night(value):return "night_rest"
	if _shelter():return "shelter"
	if float(value.hunger)>.57:
		if int(families[value.family].pantry)>0:return "meal"
		if sites[value.site].service=="bakery" and service_status(value.site).open and int(services[value.site].stock)>0:return "shop"
	# A long home/work commute must not repeatedly reverse at the same fatigue
	# threshold. Finish recovery before leaving a real resting place; a seated
	# meal may remain the same plan after its one finite portion was consumed.
	if value.activity=="meal" and bool(value.seated) and float(value.fatigue)>.38:return "meal"
	if value.activity=="home_rest" and float(value.fatigue)>.38:return "home_rest"
	if float(value.fatigue)>.79 or int(value.get("food_carried",0))>0:return "home_rest"
	if str(value.job) in ["baker","shopkeeper","mechanic","tea_host"] and scheduled_open(value.site):return "work"
	if (hour>=6.6 and hour<8.1) or (hour>=12.1 and hour<13.4) or (hour>=18.3 and hour<19.6) or float(value.home_need)>.75:return "family_time"
	if str(value.job) in ["garden","household"] and ((hour>=8.1 and hour<11.8) or (hour>=14.0 and hour<16.0)):
		if value.job=="garden" or float(value.wander)>.35:return "garden"
	if sites[value.site].service=="bakery" and int(families[value.family].pantry)<3 and service_status(value.site).open and int(services[value.site].stock)>0:return "shop"
	if float(value.social)>.48:return "tea"
	if float(value.fatigue)>.50:return "home_rest"
	if float(value.wander)<.35:return "phone"
	return "walk"

func _goal_available(value: Dictionary,goal: Dictionary,simulation: Node3D) -> bool:
	for other: Dictionary in records.values():
		if other.id==value.id or other.site!=value.site:continue
		if str(other.goal)==str(goal.id) and (not other.route.is_empty() or bool(other.arrived)):return false
	if simulation!=null and bool(goal.seat):
		for person in simulation.humans:
			if person.actor_id==value.id:return simulation.furniture_available(str(goal.id),person)
	return true

func choose_goal(value: Dictionary,activity: String,simulation: Node3D=null) -> Dictionary:
	var data: Dictionary=anchors[value.site]
	var home: Dictionary=data.homes[value.home]
	if activity=="night_rest":
		var goal: Dictionary=data.goals[value.bed]
		if _goal_available(value,goal,simulation):return goal.duplicate()
	# Daytime hospitality uses pre-existing porch markers. Old goals and
	# needs still win if the seat belongs to someone else or weather turns.
	var porch_id:=HouseholdRoutine.preferred_seat(value,activity,hour,_shelter())
	if not porch_id.is_empty() and data.goals.has(porch_id):
		var porch:Dictionary=data.goals[porch_id]
		if _goal_available(value,porch,simulation):return porch.duplicate()
	if activity in ["night_rest","shelter","home_rest","family_time","meal"]:
		for suffix in (["sofa_a","sofa_b"] if int(profile_by_id[value.id].model)%2==0 else ["sofa_b","sofa_a"]):
			var goal: Dictionary=data.goals[str(value.home)+"_"+suffix]
			if _goal_available(value,goal,simulation):return goal.duplicate()
		return data.goals[str(value.home)+"_yard"].duplicate()
	if activity=="work":
		return data.goals[str(value.site)+("_staff" if value.job in ["baker","mechanic"] else "_assistant")].duplicate()
	if activity=="garden":return data.goals[str(value.home)+("_garden" if int(profile_by_id[value.id].model)%2==0 else "_garden_b")].duplicate()
	if activity=="shop":
		var goal: Dictionary=data.goals[str(value.site)+"_counter"]
		if _goal_available(value,goal,simulation):return goal.duplicate()
		return data.goals[str(value.home)+"_yard"].duplicate()
	if activity=="tea":
		var start:=int(profile_by_id[value.id].model)%6
		for offset in 6:
			var index: int=(start+offset)%6
			var goal: Dictionary=data.goals[str(value.site)+"_tea_%d_%d"%[index/2,index%2]]
			if _goal_available(value,goal,simulation):return goal.duplicate()
	if activity in ["flee","yield"] and simulation!=null:
		for person in simulation.humans:
			if person.actor_id==value.id:
				var threat: Vector3=person.last_danger if activity=="flee" else player.global_position
				var away: Vector3=person.global_position-threat;away.y=0
				if away.length_squared()<.01:away=Vector3.BACK
				var at: Vector3=person.global_position+away.normalized()*(4.0 if activity=="flee" else 1.6)
				at.x=clampf(at.x,simulation.region.position.x+1,simulation.region.end.x-2);at.z=clampf(at.z,simulation.region.position.y+1,simulation.region.end.y-2);at.y=simulation.ground(at.x,at.z)
				return {"id":activity+"_"+str(value.id),"at":at,"seat":false,"yaw":person.facing}
	var goal_id:=str(value.home)+"_yard"
	if activity=="walk":
		var options: Array=[]
		for id: String in data.goals:
			if id.ends_with("_yard") and not "tea_yard" in id:options.append(id)
		if not options.is_empty():goal_id=options[(int(value.visits)+int(profile_by_id[value.id].model))%options.size()]
	return data.goals[goal_id].duplicate()

func goal_at(site_id: String,id: String,fallback: Vector3) -> Vector3:
	return anchors[site_id].goals[id].at if anchors[site_id].goals.has(id) else fallback

func _process(delta: float) -> void:
	if not _initialized:return
	clock_seconds+=maxf(0,delta)
	_maintain_trip_actors(delta)
	_transition_clock+=delta
	if _transition_clock>=.4:
		_transition_clock=0
		_update_near_sites()
	if _replica:return
	_step_accumulator+=delta
	_save_clock+=delta
	var count:=0
	while _step_accumulator>=STEP and count<4:
		_step_accumulator-=STEP;count+=1
		_sync_near()
		_simulate_step(STEP)
	if _save_clock>=40.0:
		_save_clock=0
		if save_enabled:save_memory()

func _simulate_step(delta: float) -> void:
	_logical_steps+=1
	for family: Dictionary in families.values():
		if int(family.day)!=day:family.day=day;family.harvest_today=0
	for service: Dictionary in services.values():
		if int(service.day)!=day:service.day=day;service.produced_today=0
	for value: Dictionary in records.values():
		var near:=near_sites.has(value.site)
		if not near:_advance_far(value,delta)
		value.hunger=clampf(float(value.hunger)+delta*.0016,0,1)
		_step_activity(value,delta)
	_family_far()

func _advance_far(value: Dictionary,delta: float) -> void:
	if bool(value.get("trip_active",false)):return
	var resting: bool=bool(value.seated) and bool(value.arrived) and value.activity in ["night_rest","home_rest","shelter","family_time","meal","tea"]
	value.fatigue=clampf(float(value.fatigue)+delta*(-.024 if resting else .0025),0,1)
	value.wander=clampf(float(value.wander)+delta*(.006 if value.route.is_empty() else -.009),0,1)
	value.social=clampf(float(value.social)+delta*.002,0,1)
	var at_home: bool=(anchors[value.site].homes[value.home].indoor_bounds as AABB).has_point(value.position+Vector3.UP*.8)
	value.home_need=clampf(float(value.home_need)+delta*(-.011 if at_home and value.route.is_empty() else .0014),0,1)
	value.alarm=maxf(0,float(value.alarm)-delta*.055)
	if clock_seconds>=float(value.next_decision):
		value.next_decision=clock_seconds+2.0+float(int(profile_by_id[value.id].model)%3)*.12
		var wanted:=choose_activity(value)
		var continuing: bool=not value.route.is_empty()
		if not continuing and (wanted!=value.activity or str(value.goal).is_empty() or clock_seconds>=float(value.plan_until)):
			var goal:=choose_goal(value,wanted)
			if not goal.is_empty():
				value.route=Anchors.route(anchors[value.site],value.position,str(goal.id))
				value.goal=str(goal.id);value.activity=wanted
				value.state="shelter" if wanted=="shelter" else ("rest" if bool(goal.seat) else ("phone" if wanted=="phone" else "walk"))
				value.reservation=str(goal.id) if bool(goal.seat) else ""
				value.seated=false;value.arrived=false;value.arrival_at=-1.0
				value.plan_until=clock_seconds+45.0
	var before: Vector3=value.position
	var travel:=delta*(1.63 if value.state=="shelter" else 1.17)
	while travel>0.0001 and not value.route.is_empty():
		var point: Vector3=value.route[0]
		var span: Vector3=point-value.position
		var distance:=span.length()
		if distance<=travel:
			value.position=point;value.route.pop_front();travel-=distance
		else:
			value.position+=span/distance*travel;travel=0
		if span.length_squared()>.0001:value.yaw=atan2(-span.x,-span.z)
	value.velocity=(value.position-before)/maxf(delta,.001)
	_maximum_logical_step=maxf(_maximum_logical_step,before.distance_to(value.position))
	if value.route.is_empty() and not str(value.goal).is_empty() and not bool(value.arrived):
		value.arrived=true;value.seated=not str(value.reservation).is_empty();value.arrival_at=clock_seconds;value.visits=mini(99999,int(value.visits)+1)
		if anchors[value.site].goals.has(value.goal):value.yaw=float(anchors[value.site].goals[value.goal].yaw)

func _step_activity(value: Dictionary,delta: float) -> void:
	if bool(value.get("trip_active",false)) or not bool(value.arrived):return
	var family: Dictionary=families[value.family]
	var service: Dictionary=services[value.site]
	if value.activity=="meal" and bool(value.seated) and clock_seconds-float(value.arrival_at)>=8.0 and str(value.meal_goal)!=str(value.goal)+":"+str(value.arrival_at):
		if int(family.pantry)>0:
			family.pantry=int(family.pantry)-1;family.meals=mini(99999,int(family.meals)+1)
			value.hunger=maxf(0,float(value.hunger)-.62);value.meals=mini(99999,int(value.meals)+1)
			value.meal_goal=str(value.goal)+":"+str(value.arrival_at)
			value.plan_until=clock_seconds+4.0
	elif value.activity=="shop" and str(value.goal)==str(value.site)+"_counter" and clock_seconds-float(value.arrival_at)>=2.0:
		if service_status(value.site).open and int(service.stock)>0 and int(family.pantry)<int(family.capacity):
			var amount:=mini(4,mini(int(service.stock),int(family.capacity)-int(family.pantry)))
			service.stock=int(service.stock)-amount;family.pantry=int(family.pantry)+amount
			service.served=mini(99999,int(service.served)+1)
			value.plan_until=clock_seconds
	elif value.activity=="work" and scheduled_open(value.site):
		value.work_seconds=minf(999999,float(value.work_seconds)+delta)
		if value.job in ["baker","tea_host"] and int(service.produced_today)<24:
			service.production_seconds=minf(30.0,float(service.production_seconds)+delta)
			if float(service.production_seconds)>=30.0 and int(service.stock)<int(service.capacity)-int(service.get("incoming",0)):
				service.production_seconds=0.0
				var amount:=mini(4,mini(int(service.capacity)-int(service.stock)-int(service.get("incoming",0)),24-int(service.produced_today)))
				service.stock=int(service.stock)+amount;service.produced_today=int(service.produced_today)+amount
	elif value.activity=="garden" and int(family.harvest_today)<6:
		family.harvest_seconds=minf(60.0,float(family.harvest_seconds)+delta)
		if float(family.harvest_seconds)>=60.0 and int(family.pantry)<int(family.capacity):
			family.harvest_seconds=0.0;family.harvest_today=int(family.harvest_today)+1;family.pantry=int(family.pantry)+1

func _family_far() -> void:
	for value: Dictionary in records.values():
		if near_sites.has(value.site) or value.id>value.relative:continue
		var other: Dictionary=records[value.relative]
		if not bool(value.arrived) or not bool(other.arrived) or value.activity=="night_rest" or other.activity=="night_rest":continue
		if value.position.distance_to(other.position)>3.6:continue
		# A shared room or the explicitly authorized paired porch is required.
		# Mere proximity across a bedroom partition is never enough.
		var same_room: bool=str(value.goal).begins_with(str(value.home)+"_sofa") and str(other.goal).begins_with(str(value.home)+"_sofa")
		if not same_room and not HouseholdRoutine.pair_on_porch(value,other,hour,_shelter()):continue
		var family: Dictionary=families[value.family]
		if clock_seconds-float(family.last_conversation)<20:continue
		family.last_conversation=clock_seconds;family.conversations=mini(99999,int(family.conversations)+1)
		for member in [value,other]:member.social=maxf(0,float(member.social)-.16);member.affinity=minf(1,float(member.affinity)+.008)

func owns(actor: Node3D) -> bool:
	if not is_instance_valid(actor):return false
	for simulation in near_sites.values():
		if simulation.owns(actor):return true
	return false

func action_available(actor: Node3D,observer: Node3D=null) -> bool:
	return owns(actor) and actor.ecosystem.action_available(actor,observer)

func interact(actor: Node3D,kind: StringName=&"talk",observer: Node3D=null) -> Dictionary:
	if not owns(actor):return {"ok":false,"reason":"unknown_resident"}
	return actor.ecosystem.interact(actor,kind,observer)

func interact_for_peer(profile_key: String,actor: Node3D,kind: StringName,observer: Node3D) -> Dictionary:
	if _replica or not owns(actor) or not is_instance_valid(observer):return {"ok":false,"reason":"host_authority"}
	if profile_key.is_empty() or profile_key.length()>80:return {"ok":false,"reason":"invalid_profile"}
	if not _peer_memories.has(profile_key):
		if _peer_memories.size()>=16:return {"ok":false,"reason":"memory_limit"}
		_peer_memories[profile_key]={}
	var memories: Dictionary=_peer_memories[profile_key]
	var private: Dictionary=memories.get(actor.actor_id,{"encounters":0,"relationship":0.0,"last_seen":-100.0,"recent":[]})
	var record: Dictionary=records[actor.actor_id]
	var original: Dictionary={"encounters":record.encounters,"last_seen":record.last_seen,"recent":record.recent.duplicate(),"relationship":record.relationship,"actor_relationship":actor.relationship}
	for field in ["encounters","last_seen","recent","relationship"]:record[field]=private[field]
	actor.relationship=float(private.relationship)
	_conversation_silent=true
	var result: Dictionary=actor.ecosystem.interact(actor,kind,observer)
	_conversation_silent=false
	if bool(result.get("ok",false)):
		for field in ["encounters","last_seen","recent","relationship"]:private[field]=record[field]
		memories[actor.actor_id]=private.duplicate(true)
	for field in ["encounters","last_seen","recent","relationship"]:record[field]=original[field]
	actor.relationship=float(original.actor_relationship)
	return result

func notify_event(at: Vector3,loudness: float,kind: StringName) -> void:
	if _replica or not at.is_finite():return
	for simulation in near_sites.values():simulation.notify_event(at,loudness,kind)

func service_status(id: String) -> Dictionary:
	if not sites.has(id):return {"open":false,"reason":"unknown_site"}
	var staffed:=false
	var staff_ids: Array=[]
	for value: Dictionary in records.values():
		if value.site!=id or value.job not in ["baker","shopkeeper","mechanic","tea_host"]:continue
		var goal_id:=id+("_staff" if value.job in ["baker","mechanic"] else "_assistant")
		if value.activity=="work" and bool(value.arrived) and value.goal==goal_id and value.position.distance_to(anchors[id].goals[goal_id].at)<.65:
			staffed=true;staff_ids.append(str(value.id))
	return {"id":id,"kind":sites[id].service,"name":sites[id].service_name,"open":scheduled_open(id) and staffed,"scheduled":scheduled_open(id),"staff_present":staffed,"staff":staff_ids,"stock":int(services[id].stock),"capacity":int(services[id].capacity),"hours":"06:30–16:30" if sites[id].service=="bakery" else "09:00–17:30","reason":"ready" if scheduled_open(id) and staffed else ("closed_hours" if not scheduled_open(id) else "staff_away")}

func service_request(id: String,actor: Node3D,action: String="bread") -> Dictionary:
	var result:=_perform_service(id,actor,action,inventory)
	result["inventory"]=inventory.duplicate(true)
	return result

func _perform_service(id: String,actor: Node3D,action: String,bag: Dictionary) -> Dictionary:
	if _replica:return _service_result(false,"host_authority","Ин хизматро мизбони ҷаҳон идора мекунад.")
	if not sites.has(id) or not is_instance_valid(actor):return _service_result(false,"unknown_site","Ҷои хизмат ёфт нашуд.")
	if not near_sites.has(id) or not rural_world.sites.has(id):return _service_result(false,"unloaded","Ба пештахта наздик шавед.")
	var at: Vector3=anchors[id].goals[id+"_counter"].at
	if actor.global_position.distance_to(at)>2.6:return _service_result(false,"too_far","Ба пештахта наздиктар биёед.")
	var query:=PhysicsRayQueryParameters3D.create(actor.global_position+Vector3.UP*1.2,at+Vector3.UP*1.2,1|16)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():return _service_result(false,"obstructed","Аз даромадгоҳ ба пештахта биёед.")
	_sync_near()
	var status:=service_status(id)
	if not status.open:
		return _service_result(false,str(status.reason),"Соати хизмат: "+str(status.hours)+"." if not status.scheduled else "Корманд ҳоло назди пештахта нест. Каме дертар биёед.")
	if clock_seconds-float(bag.last_service)<20:return _service_result(false,"courtesy_wait","Чой ё нонатонро оромона ҳаловат баред; баъд боз биёед.")
	if action=="bread" and sites[id].service=="bakery":
		if int(bag.bread)>=4:return _service_result(false,"bag_full","Ҳоло чор порча нон ҳамроҳ доред. Аввал аз ҳамон истифода кунед.")
		if int(services[id].stock)<=0:return _service_result(false,"out_of_stock","Нони тайёр тамом шуд. Нонпаз дастаи навбатиро омода мекунад.")
		services[id].stock=int(services[id].stock)-1;bag.bread=int(bag.bread)+1
		services[id].served=mini(99999,int(services[id].served)+1);bag.last_service=clock_seconds
		return _service_result(true,"bread_received","Марҳамат, як порча нон. Он дар телефони шумо, бахши «Ҳамроҳ», нигоҳ дошта шуд.",{"bread":int(bag.bread)})
	if action=="tea":
		if int(services[id].stock)<=0:return _service_result(false,"out_of_stock","Захираи чой барои имрӯз тамом шуд. Боз дертар биёед.")
		services[id].stock=int(services[id].stock)-1;bag.tea_visits=mini(99999,int(bag.tea_visits)+1);bag.last_service=clock_seconds
		services[id].served=mini(99999,int(services[id].served)+1)
		return _service_result(true,"tea_served","Марҳамат, чой. Барои нишастан дар чойхона ҷой ҳаст.")
	return _service_result(false,"incompatible_service","Ин амал дар ин ҷо пешниҳод намешавад.")

func _service_result(ok: bool,reason: String,text: String,extra: Dictionary={}) -> Dictionary:
	var result: Dictionary={"ok":ok,"reason":reason,"text":text}
	result.merge(extra)
	if not _service_silent:subtitle_requested.emit(text,"",5.0)
	return result

func eat_food(actor: Node3D=null) -> Dictionary:
	if actor!=null and actor!=player:return {"ok":false,"reason":"local_inventory"}
	var result:=_perform_eat(inventory)
	result["inventory"]=inventory.duplicate(true)
	return result

func _perform_eat(bag: Dictionary) -> Dictionary:
	if _replica:return _service_result(false,"host_authority","Ин захира ба ҷаҳони якнафараи шумо тааллуқ дорад.")
	if int(bag.bread)<=0:return _service_result(false,"empty","Ҳоло нон ҳамроҳ надоред.")
	bag.bread=int(bag.bread)-1;bag.meals=mini(99999,int(bag.meals)+1)
	return _service_result(true,"bread_eaten","Як порча нон хӯрдед. Лаҳзае истироҳат кунед.",{"bread":int(bag.bread)})

func _peer_inventory(key: String) -> Dictionary:
	if key.is_empty() or key.length()>80:return {}
	if not _peer_inventories.has(key):
		if _peer_inventories.size()>=16:return {}
		_peer_inventories[key]={"bread":0,"meals":0,"last_service":-100.0,"tea_visits":0}
	return _peer_inventories[key]

func service_for_peer(profile_key: String,id: String,actor: Node3D,action: String="bread") -> Dictionary:
	if _replica:return {"ok":false,"reason":"host_authority"}
	var bag:=_peer_inventory(profile_key)
	if bag.is_empty():return {"ok":false,"reason":"inventory_limit"}
	_service_silent=true
	var result:=_perform_service(id,actor,action,bag)
	_service_silent=false
	result["inventory"]=bag.duplicate(true)
	return result

func eat_for_peer(profile_key: String,actor: Node3D=null) -> Dictionary:
	if _replica or not is_instance_valid(actor):return {"ok":false,"reason":"host_authority"}
	var bag:=_peer_inventory(profile_key)
	if bag.is_empty():return {"ok":false,"reason":"inventory_limit"}
	_service_silent=true
	var result:=_perform_eat(bag)
	_service_silent=false
	result["inventory"]=bag.duplicate(true)
	return result

func apply_service_inventory(value: Dictionary) -> bool:
	if not _replica or not _valid_inventory(value):return false
	inventory=value.duplicate(true)
	return true

func _valid_inventory(bag: Dictionary) -> bool:
	return bag.get("bread") is int and bag.get("meals") is int and bag.get("tea_visits") is int and _valid_number(bag.get("bread"),0,4) and _valid_number(bag.get("meals"),0,99999) and _valid_number(bag.get("tea_visits"),0,99999) and _valid_number(bag.get("last_service"),-1000,1.0e9)

func role_changed(replica: bool) -> void:
	if replica==_replica:return
	if replica:
		_sync_near()
		_offline_state=save_state()
	for id: String in near_sites.keys():_deactivate(id,true)
	for id: String in _trip_actors.keys():_remove_trip_actor(id)
	_replica=replica
	_network_received=false
	if not replica and not _offline_state.is_empty():
		_restore_validated(_offline_state)
		_offline_state.clear()
	_transition_clock=.4

func capture_state() -> Dictionary:
	_sync_near()
	var people: Array=[]
	for value: Dictionary in records.values():
		var person: Dictionary={}
		for field in ["id","site","position","velocity","yaw","state","activity","seated","goal","reservation","arrived","hunger","fatigue","trip_active","vehicle_id","vehicle_seat","food_carried"]:person[field]=value[field]
		people.append(person)
	var shops: Dictionary={}
	for id: String in services:shops[id]={"stock":int(services[id].stock),"served":int(services[id].served)}
	return {"version":1,"people":people,"services":shops}

func receive_state(value: Dictionary) -> bool:
	if not _replica or int(value.get("version",0))!=1 or not value.get("people") is Array or value.people.size()!=records.size():return _reject_snapshot()
	var updates: Dictionary={}
	var occupied: Dictionary={}
	for person in value.people:
		if not person is Dictionary:return _reject_snapshot()
		var id:=str(person.get("id",""))
		if not records.has(id) or updates.has(id) or str(person.get("site",""))!=str(records[id].site):return _reject_snapshot()
		if not _valid_pose(person,records[id],occupied):return _reject_snapshot()
		for field in ["hunger","fatigue"]:
			if not _valid_number(person.get(field),0,1):return _reject_snapshot()
		if not person.get("food_carried") is int or int(person.food_carried)<0 or int(person.food_carried)>4:return _reject_snapshot()
		updates[id]=person.duplicate(true)
	var shop_values: Variant=value.get("services")
	if not shop_values is Dictionary or shop_values.size()!=services.size():return _reject_snapshot()
	for id: String in shop_values:
		if not services.has(id) or not shop_values[id] is Dictionary or not _valid_number(shop_values[id].get("stock"),0,24) or not _valid_number(shop_values[id].get("served"),0,99999):return _reject_snapshot()
	for id: String in updates:
		for field in ["id","site","position","velocity","yaw","state","activity","seated","goal","reservation","arrived","hunger","fatigue","trip_active","vehicle_id","vehicle_seat","food_carried"]:records[id][field]=updates[id][field]
		records[id].route=[];records[id].mode="replica"
	for id: String in shop_values:
		services[id].stock=int(shop_values[id].stock);services[id].served=int(shop_values[id].served)
	_network_received=true
	for simulation in near_sites.values():simulation._install_network_records(records)
	return true

func _reject_snapshot() -> bool:
	_rejected_snapshots+=1
	return false

func _valid_number(value: Variant,minimum: float,maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=minimum and float(value)<=maximum

func _valid_position(at: Variant,site_id: String) -> bool:
	if not at is Vector3 or not at.is_finite():return false
	var site: Dictionary=sites[site_id]
	return site.region.grow(4).has_point(Vector2i(roundi(at.x),roundi(at.z))) and at.y>=float(site.level)-3 and at.y<=float(site.level)+5

func _valid_pose(value: Dictionary,known: Dictionary,occupied: Dictionary) -> bool:
	if not value.get("trip_active",false) is bool:return false
	var trip:=bool(value.get("trip_active",false))
	if trip:
		if str(known.id)!=TRIP_ACTOR or str(value.get("vehicle_id",""))!=TRIP_VEHICLE or int(value.get("vehicle_seat",-2)) not in [-1,0]:return false
		if not value.get("position") is Vector3 or not Layout.contains_position(value.position,1.0):return false
		if str(value.get("state","")) not in TRIP_STATES or not str(value.get("reservation","")).is_empty() or bool(value.get("arrived",false)):return false
	else:
		if not str(value.get("vehicle_id","")).is_empty() or int(value.get("vehicle_seat",-1))!=-1:return false
		if not _valid_position(value.get("position"),str(known.site)) or str(value.get("state","")) not in STATES:return false
	if not value.get("velocity") is Vector3 or not value.velocity.is_finite() or value.velocity.length()>(40.0 if trip else 12.0):return false
	if not _valid_number(value.get("yaw"),-TAU*2,TAU*2) or str(value.get("activity","")) not in ACTIVITIES:return false
	if not value.get("seated") is bool or not value.get("arrived") is bool:return false
	if trip:return not bool(value.seated) or int(value.vehicle_seat)==0
	var goal:=str(value.get("goal",""))
	if goal.length()>80 or (not goal.is_empty() and not anchors[known.site].goals.has(goal) and not goal.begins_with("flee_") and not goal.begins_with("yield_") and not (str(known.id)==TRIP_ACTOR and goal in ["trip_approach","trip_unload","trip_delivery"])):return false
	var reservation:=str(value.get("reservation",""))
	if not reservation.is_empty():
		if not anchors[known.site].furniture.has(reservation) or occupied.has(reservation):return false
		var item: Dictionary=anchors[known.site].furniture[reservation]
		if item.kind=="bed" and reservation!=known.bed:return false
		if bool(value.seated) and (value.position.distance_to(item.feet)>.14 or not bool(value.arrived)):return false
		occupied[reservation]=known.id
	elif bool(value.seated):return false
	if bool(value.arrived) and not goal.is_empty() and anchors[known.site].goals.has(goal) and value.position.distance_to(anchors[known.site].goals[goal].at)>.65:return false
	return true

func save_state() -> Dictionary:
	_sync_near()
	return {"version":1,"clock":clock_seconds,"records":records.duplicate(true),"families":families.duplicate(true),"services":services.duplicate(true),"inventory":inventory.duplicate(true),"peer_inventories":_peer_inventories.duplicate(true),"peer_memories":_peer_memories.duplicate(true),"delivery":delivery.save_state() if delivery!=null else {}}

func restore_state(value: Dictionary) -> bool:
	if _replica or not _validate_saved(value) or (driver!=null and driver.is_active()):return false
	for id: String in near_sites.keys():_deactivate(id,true)
	for id: String in _trip_actors.keys():_remove_trip_actor(id)
	_restore_validated(value)
	return true

func _validate_saved(value: Dictionary) -> bool:
	if value.has("delivery") and delivery!=null and (not value.delivery is Dictionary or not delivery.validate_saved(value.delivery)):return false
	if int(value.get("version",0))!=1 or not _valid_number(value.get("clock"),0,1.0e9):return false
	if not value.get("records") is Dictionary or value.records.size()!=records.size():return false
	var occupied: Dictionary={}
	for id: String in value.records:
		if not records.has(id) or not value.records[id] is Dictionary:return false
		var item: Dictionary=value.records[id]
		for field in ["id","site","home","family","relative","job","bed"]:
			if str(item.get(field,""))!=str(records[id][field]):return false
		if not _valid_pose(item,records[id],occupied):return false
		for field in ["fatigue","social","wander","home_need","hunger","affinity","alarm"]:
			if not _valid_number(item.get(field),0,1):return false
		if not _valid_number(item.get("relationship"),-1,1):return false
		for field in ["visits","encounters","meals"]:
			if not _valid_number(item.get(field),0,99999):return false
		for field in ["arrival_at","plan_until","next_decision","last_seen","work_seconds","blocked_seconds"]:
			if not _valid_number(item.get(field),-1000,1.0e9):return false
		if not item.get("route") is Array or item.route.size()>256:return false
		for point in item.route:
			if not _valid_position(point,str(item.site)):return false
		if not item.get("recent") is Array or item.recent.size()>8 or not item.get("heard") is Array or item.heard.size()>10:return false
		for word in item.recent:
			if not word is String or word.length()>64:return false
		for event in item.heard:
			if not event is Dictionary or str(event.get("kind","")).length()>24 or not event.get("position") is Vector3 or not Layout.contains_position(event.position,5) or not _valid_number(event.get("strength"),0,1) or not _valid_number(event.get("at"),-1000,1.0e9):return false
		if not item.get("meal_goal") is String or item.meal_goal.length()>120 or not _valid_number(item.get("food_carried"),0,4):return false
	if not value.get("families") is Dictionary or value.families.size()!=families.size():return false
	for id: String in value.families:
		if not families.has(id) or not value.families[id] is Dictionary:return false
		var item: Dictionary=value.families[id]
		if str(item.get("site"))!=str(families[id].site) or str(item.get("home"))!=str(families[id].home) or int(item.get("capacity",0))!=12:return false
		for field in ["pantry","harvest_today"]:
			if not _valid_number(item.get(field),0,12):return false
		for field in ["conversations","meals","day"]:
			if not _valid_number(item.get(field),0,99999):return false
		if not _valid_number(item.get("last_conversation"),-1000,1.0e9) or not _valid_number(item.get("harvest_seconds"),0,120):return false
	if not value.get("services") is Dictionary or value.services.size()!=services.size():return false
	for id: String in value.services:
		if not services.has(id) or not value.services[id] is Dictionary:return false
		var item: Dictionary=value.services[id]
		if int(item.get("capacity",0))!=24 or not _valid_number(item.get("incoming",0),0,4):return false
		for field in ["stock","produced_today"]:
			if not _valid_number(item.get(field),0,24):return false
		for field in ["served","inspection_count","day"]:
			if not _valid_number(item.get(field),0,99999):return false
		if not _valid_number(item.get("production_seconds"),0,120):return false
	if not value.get("inventory") is Dictionary:return false
	var bag: Dictionary=value.inventory
	if not _valid_inventory(bag):return false
	var peer_bags: Variant=value.get("peer_inventories",{})
	if not peer_bags is Dictionary or peer_bags.size()>16:return false
	for key in peer_bags:
		if not key is String or key.is_empty() or key.length()>80 or not peer_bags[key] is Dictionary or not _valid_inventory(peer_bags[key]):return false
	var peer_memories: Variant=value.get("peer_memories",{})
	if not peer_memories is Dictionary or peer_memories.size()>16:return false
	for key in peer_memories:
		if not key is String or key.is_empty() or key.length()>80 or not peer_memories[key] is Dictionary or peer_memories[key].size()>12:return false
		for actor_id in peer_memories[key]:
			if not records.has(actor_id) or not peer_memories[key][actor_id] is Dictionary:return false
			var memory: Dictionary=peer_memories[key][actor_id]
			if not _valid_number(memory.get("encounters"),0,99999) or not _valid_number(memory.get("relationship"),-1,1) or not _valid_number(memory.get("last_seen"),-1000,1.0e9) or not memory.get("recent") is Array or memory.recent.size()>8:return false
			for word in memory.recent:
				if not word is String or word.length()>64:return false
	return true

func _restore_validated(value: Dictionary) -> void:
	clock_seconds=float(value.clock)
	records=value.records.duplicate(true);families=value.families.duplicate(true);services=value.services.duplicate(true);inventory=value.inventory.duplicate(true)
	_peer_inventories=value.get("peer_inventories",{}).duplicate(true)
	_peer_memories=value.get("peer_memories",{}).duplicate(true)
	if delivery!=null and value.get("delivery") is Dictionary:delivery.restore_state(value.delivery)
	for record: Dictionary in records.values():
		record.mode="logical"
		# An interrupted approach never acquired a seat. Resume at the saved
		# walking position, while a seated/exit phase awaits real car recovery.
		if bool(record.get("trip_active",false)) and int(record.get("vehicle_seat",-1))<0:
			record.trip_active=false;record.vehicle_id="";record.vehicle_seat=-1
			record.state="walk";record.activity="walk";record.goal="";record.reservation="";record.arrived=false;record.seated=false;record.route=[]

func save_memory() -> Error:
	if not save_enabled or _replica:return ERR_UNAVAILABLE
	var value:=save_state()
	if not _validate_saved(value):
		_last_error="The live rural state failed its own bounded persistence contract."
		return ERR_INVALID_DATA
	var file:=FileAccess.open(storage_path+".tmp",FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_var(value,false)
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(storage_path+".tmp"),ProjectSettings.globalize_path(storage_path))

func load_memory() -> bool:
	if not FileAccess.file_exists(storage_path):return false
	var file:=FileAccess.open(storage_path,FileAccess.READ)
	if file==null or file.get_length()>524288:return false
	var value: Variant=file.get_var(false)
	file.close()
	return restore_state(value) if value is Dictionary else false

func diagnostics() -> Dictionary:
	_sync_near()
	var people: Array=[]
	var native_bodies:=0
	for simulation in near_sites.values():native_bodies+=simulation.humans.size()
	native_bodies+=_trip_actors.size()
	for value: Dictionary in records.values():
		people.append({"id":value.id,"site":value.site,"home":value.home,"job":value.job,"mode":value.mode,"position":value.position,"activity":value.activity,"goal":value.goal,"arrived":value.arrived,"seated":value.seated,"route_points":value.route.size(),"hunger":value.hunger,"fatigue":value.fatigue,"encounters":value.encounters,"visits":value.visits,"work_seconds":value.work_seconds})
	var shops: Dictionary={}
	for id: String in sites:shops[id]=service_status(id)
	return {"people":people,"stable_residents":records.size(),"households":families.size(),"physical_bodies":native_bodies,"near_sites":near_sites.keys(),"logical_steps":_logical_steps,"maximum_logical_step":_maximum_logical_step,"activations":_activations,"deactivations":_deactivations,"services":shops,"families":families.duplicate(true),"inventory":inventory.duplicate(true),"rejected_snapshots":_rejected_snapshots,"replica":_replica,"last_error":_last_error,"delivery":delivery.diagnostics() if delivery!=null else {},"far_physics":false,"teleport_routines":false,"lying_sleep":false,"new_recorded_voices":false,"wall_clock_catchup":false}

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST] and _initialized and save_enabled and not _replica:save_memory()

func resident_by_id(id: String) -> CharacterBody3D:
	for simulation in near_sites.values():
		for person in simulation.humans:
			if person.actor_id==id:return person
	return _trip_actors.get(id) as CharacterBody3D

func retained_sites() -> Array[String]:
	var result: Array[String]=[]
	if _replica:return result
	if delivery!=null and delivery.retained():result.append("bogiston")
	for person in humans:
		if bool(person.get_meta("npc_trip_active",false)) and records.has(person.actor_id):
			var id:=str(records[person.actor_id].site)
			if id not in result:result.append(id)
	return result

func _trip_vehicle() -> RigidBody3D:
	for car in get_tree().get_nodes_in_group("orom_owned_vehicle"):
		if str(car.get("vehicle_id"))==TRIP_VEHICLE and str(car.get("owner_id"))==TRIP_ACTOR:return car as RigidBody3D
	return null

func ensure_trip_actor(actor_id: String,car: RigidBody3D) -> CharacterBody3D:
	if actor_id!=TRIP_ACTOR or not records.has(actor_id) or not is_instance_valid(car) or str(car.get("vehicle_id"))!=TRIP_VEHICLE or str(car.get("owner_id"))!=actor_id:return null
	var value: Dictionary=records[actor_id]
	if not bool(value.get("trip_active",false)) or value.position.distance_to(car.global_position)>3.5:return null
	var existing:=resident_by_id(actor_id)
	if existing!=null:return existing
	var profile: Dictionary=profile_by_id[actor_id]
	var person:=RuralResident.new()
	person.actor_id=actor_id;person.display_name=profile.name;person.model_index=profile.model
	person.home_id=profile.home;person.household_id=profile.family;person.relative_id=profile.relative
	person.site_id=profile.site;person.job=profile.job;person.assigned_bed=value.bed
	person.visuals_enabled=visuals_enabled;person.ecosystem=self;person.position=value.position
	person.facing=float(value.yaw);person.state=str(value.state);person.daily_activity=str(value.activity)
	person.fatigue=float(value.fatigue);person.social_need=float(value.social);person.wander_need=float(value.wander)
	person.home_need=float(value.home_need);person.hunger=float(value.hunger);person.relationship=float(value.relationship);person.family_affinity=float(value.affinity);person.completed_visits=int(value.visits)
	person.seated=bool(value.seated);person.replica=_replica
	add_child(person)
	person.set_physics_process(false)
	person.collision_layer=0;person.collision_mask=0
	person.set_meta("npc_trip_active",true);person.set_meta("npc_driving",true);person.set_meta("npc_driver_reserved",true)
	person.set_meta("npc_vehicle_id",TRIP_VEHICLE);person.set_meta("npc_vehicle_seat",int(value.vehicle_seat));person.set_meta("rural_resume_after_trip",true)
	_trip_actors[actor_id]=person
	return person

func _remove_trip_actor(id: String) -> void:
	if not _trip_actors.has(id):return
	var person: Node3D=_trip_actors[id]
	clear_driver_replica(person)
	remove_child(person);person.queue_free();_trip_actors.erase(id)

func _maintain_trip_actors(delta: float) -> void:
	for simulation in near_sites.values():
		for person in simulation.humans:
			if bool(person.get_meta("rural_resume_after_trip",false)) and not bool(person.get_meta("npc_trip_active",false)):
				person.remove_meta("rural_resume_after_trip")
				if not _replica:
					simulation.startup_pending[person.actor_id]=true
					simulation.set_physics_process(true)
	if _replica and _network_received:
		var value: Dictionary=records[TRIP_ACTOR]
		if bool(value.trip_active) and resident_by_id(TRIP_ACTOR)==null:
			var distance:=INF
			for at in observers:distance=minf(distance,at.distance_to(value.position))
			var car:=_trip_vehicle()
			if distance<NEAR_DISTANCE and car!=null:ensure_trip_actor(TRIP_ACTOR,car)
	for id: String in _trip_actors.keys():
		var person: CharacterBody3D=_trip_actors[id]
		var value: Dictionary=records[id]
		if _replica:
			if bool(value.trip_active):update_driver_replica(person,value,delta)
			elif near_sites.has(value.site):_adopt_trip_actor(id,near_sites[value.site])
			else:_remove_trip_actor(id)
		elif bool(person.get_meta("npc_trip_active",false)):
			sync_person(person)
		else:
			sync_person(person)
			value.goal="";value.reservation="";value.arrived=false;value.seated=false;value.activity="walk";value.state="walk";value.plan_until=0.0
			if near_sites.has(value.site):_adopt_trip_actor(id,near_sites[value.site])
			else:
				var distance:=INF
				for at in observers:distance=minf(distance,at.distance_to(person.position))
				if distance>78.0:_remove_trip_actor(id);value.mode="logical"

func _adopt_trip_actor(id: String,simulation: Node3D) -> void:
	if not _trip_actors.has(id):return
	var person: CharacterBody3D=_trip_actors[id]
	clear_driver_replica(person)
	person.reparent(simulation,true)
	person.ecosystem=simulation
	person.replica=_replica
	person._decision_timer=0.0
	person.goal_id="";person.reservation_id="";person.has_seat=false;person.arrived=false;person.plan_until=0.0
	simulation.humans.append(person)
	if not simulation.profiles.any(func(profile):return str(profile.id)==id):simulation.profiles.append(profile_by_id[id])
	simulation._configure_dialogue()
	if not _replica:
		simulation.startup_pending[id]=true
		simulation.set_physics_process(true)
	person.stepped.connect(func(at: Vector3,yaw: float,foot: float,water: bool):stepped.emit(at,yaw,foot,water))
	if visuals_enabled:
		var activity:=preload("res://game/resident_activity.gd").new();person.add_child(activity);activity.setup(person,player)
	_trip_actors.erase(id)

func update_driver_replica(person: Node3D,value: Dictionary,delta: float) -> void:
	if not _replica:return
	person.set_meta("npc_trip_active",true);person.set_meta("npc_driving",true);person.set_meta("npc_driver_reserved",true)
	person.set_meta("npc_vehicle_id",str(value.vehicle_id));person.set_meta("npc_vehicle_seat",int(value.vehicle_seat))
	person.collision_layer=0;person.collision_mask=0;person.set_physics_process(false)
	person.state=str(value.state);person.daily_activity=str(value.activity);person.facing=float(value.yaw)
	person.seated=bool(value.seated);person.arrived=false;person.has_seat=false;person.reservation_id=""
	var car:=_trip_vehicle()
	var seated_in_car:=car!=null and int(value.vehicle_seat)==0 and str(value.state)=="car_drive"
	person.global_position=car.seat_transform(0).origin if seated_in_car else person.global_position.lerp(value.position,1.0-exp(-delta*12.0))
	if person.avatar!=null:
		var near:=false
		for at in observers:near=near or person.global_position.distance_squared_to(at)<78.0*78.0
		person.avatar.visible=near
		if seated_in_car:
			person.avatar.global_position=person.global_position+car.global_basis*Vehicle.SEAT_ANIMATION_OFFSET
			person.facing=car.global_rotation.y
			var hands: Array=car.steering_hand_targets()
			person.avatar.set_driving_pose(hands[0],hands[1],1.0)
		else:person.avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
		if near:person.avatar.update_motion(delta,value.velocity,bool(value.seated),false,true,person.facing,false)

func clear_driver_replica(person: Node3D) -> void:
	if not bool(person.get_meta("npc_trip_active",false)):return
	for key in ["npc_trip_active","npc_driving","npc_driver_reserved","npc_vehicle_id","npc_vehicle_seat"]:person.remove_meta(key)
	person.collision_layer=4;person.collision_mask=1|2|4|16
	if person.avatar!=null:
		person.avatar.position=Vector3.ZERO
		person.avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)

func capture_trip_state() -> Dictionary:
	return delivery.capture_trip_state() if delivery!=null else {"version":1,"phase":"idle"}

func restore_trip_state(value: Dictionary) -> bool:
	return delivery.restore_trip_state(value) if delivery!=null else false

func driving_controlled(actor: Node3D) -> bool:
	return bool(actor.get_meta("npc_driving",false)) or bool(actor.get_meta("npc_driver_reserved",false)) or (delivery!=null and delivery.controls(actor))

func valid_trip_state(value: Dictionary,life_state: Dictionary,car_states: Array) -> bool:
	var people: Variant=life_state.get("records")
	if not people is Dictionary or not people.get(TRIP_ACTOR) is Dictionary:return false
	var person: Dictionary=people[TRIP_ACTOR]
	var active:=bool(person.get("trip_active",false))
	if value.is_empty() or str(value.get("phase","idle"))=="idle":return not active
	if int(value.get("version",0))!=1 or str(value.get("actor_id",""))!=TRIP_ACTOR or str(value.get("vehicle_id",""))!=TRIP_VEHICLE or not value.get("seated") is bool:return false
	if str(value.get("phase","")) not in ["approach","opening","boarding","closing","drive","parking","exit_opening","exiting"]:return false
	var array: Variant=value.get("position")
	if not array is Array or array.size()!=3:return false
	for number in array:
		if not _valid_number(number,-10000,10000):return false
	var at:=Vector3(array[0],array[1],array[2])
	if not Layout.contains_position(at,1) or not active or not person.get("position") is Vector3 or at.distance_to(person.position)>.15:return false
	if str(person.get("vehicle_id",""))!=TRIP_VEHICLE or int(person.get("vehicle_seat",-2))!=(0 if bool(value.seated) else -1):return false
	for car in car_states:
		if car is Dictionary and str(car.get("id",""))==TRIP_VEHICLE and car.get("transform") is Transform3D:
			return at.distance_to(car.transform.origin)<(3.5 if bool(value.seated) else 28.0)
	return false

func prepare_world_restore() -> bool:
	return delivery.prepare_world_restore() if delivery!=null else true
