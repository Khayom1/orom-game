extends "res://game/village_residents.gd"
## The near representation of one rural site's stable records. All walking,
## furniture approach and collision remain the tested household implementation.
var manager: Node3D
var site_id := ""
var startup_pending: Dictionary={}
var _driver_targets: Dictionary={}

func configure(owner_life: Node3D, site: Dictionary, people: Array) -> void:
	manager=owner_life
	site_id=str(site.id)
	profiles=people
	resident_script=preload("res://game/rural_resident.gd")
	accepted_activities=ACTIVITIES+["meal","work","garden","shop"]
	minimum_altitude=float(site.level)-3.0
	maximum_altitude=float(site.level)+5.0
	save_enabled=false

func import_records(records: Dictionary, replica: bool) -> void:
	clock_seconds=manager.clock_seconds
	_replica=replica
	for person in humans:
		var value: Dictionary=records[person.actor_id]
		person.set_physics_process(false)
		person.position=value.position
		person._last_position=value.position
		person.facing=float(value.yaw)
		person.velocity=value.velocity
		person.site_id=site_id
		person.assigned_bed=str(value.bed)
		person.job=str(value.job)
		person.hunger=float(value.hunger)
		person.food_carried=int(value.get("food_carried",0))
		person.fatigue=float(value.fatigue)
		person.social_need=float(value.social)
		person.wander_need=float(value.wander)
		person.home_need=float(value.home_need)
		person.relationship=float(value.relationship)
		person.family_affinity=float(value.affinity)
		person.completed_visits=int(value.visits)
		person.daily_activity=str(value.activity)
		person.state=str(value.state)
		person.goal_id=str(value.goal)
		person.destination=manager.goal_at(site_id,person.goal_id,value.position)
		person.route.assign(value.route)
		person.arrived=bool(value.arrived)
		person.arrived_at=float(value.arrival_at)
		person._arrived_goal=person.goal_id if person.arrived else ""
		person.reservation_id=str(value.reservation)
		person.has_seat=not person.reservation_id.is_empty()
		person.seated=bool(value.seated)
		person.plan_until=float(value.plan_until)
		person.plan_started=clock_seconds
		person.replica=replica
		person.heard_memory.assign(value.get("heard",[]))
		if person.has_seat:
			reservations[person.reservation_id]=person.actor_id
			person.seat_position=furniture[person.reservation_id].feet
			person.seat_facing=furniture[person.reservation_id].yaw
		if bool(value.get("trip_active",false)):
			person.set_meta("npc_trip_active",true);person.set_meta("npc_driving",true);person.set_meta("npc_driver_reserved",true)
			person.set_meta("npc_vehicle_id",str(value.vehicle_id));person.set_meta("npc_vehicle_seat",int(value.vehicle_seat));person.set_meta("rural_resume_after_trip",true)
			person.collision_layer=0;person.collision_mask=0
		elif not replica:startup_pending[person.actor_id]=true
		if person.avatar!=null: person.avatar.visible=false
	for family: String in manager.families:
		if str(manager.families[family].site)==site_id:
			family_memory[family]={"conversations":int(manager.families[family].conversations),"last":float(manager.families[family].last_conversation)}
	if replica: _install_network_records(records)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _replica or not nav_ready or startup_pending.is_empty():return
	for person in humans:
		if not startup_pending.has(person.actor_id):continue
		var target: Vector3=person.route[0] if not person.route.is_empty() else person.position
		lodges.passage(person.position,target)
		# Loading a saved doorway pose requests the actual door first. A moving
		# vehicle can delay activation; the resident is never relocated around it.
		if not manager.rural_world.is_ground_ready(person.position) or not _spawn_clear(person):continue
		person.set_physics_process(true)
		person._decision_timer=0.15+float(person.model_index)*.06
		startup_pending.erase(person.actor_id)
	set_physics_process(not startup_pending.is_empty())

func _spawn_clear(person: CharacterBody3D) -> bool:
	var shape:=CapsuleShape3D.new()
	shape.radius=.29;shape.height=1.65
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.transform=Transform3D(Basis.IDENTITY,person.global_position+Vector3.UP*.87)
	query.collision_mask=1|16
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _process(delta: float) -> void:
	if _replica:
		_update_replicas(delta)
		for person in humans:
			if _driver_targets.has(person.actor_id):manager.update_driver_replica(person,_driver_targets[person.actor_id],delta)
		return
	clock_seconds=manager.clock_seconds
	_social_clock+=delta
	if _social_clock>=1.0:
		_social_clock=0.0
		_family_conversations()
		for family: String in family_memory:
			if manager.families.has(family):
				manager.families[family].conversations=int(family_memory[family].conversations)
				manager.families[family].last_conversation=float(family_memory[family].last)

func select_activity(resident: Node3D) -> String:
	return manager.choose_activity(manager.live_record(resident),self)

func choose_goal(resident: Node3D, activity: String) -> Dictionary:
	return manager.choose_goal(manager.live_record(resident),activity,self)

func plan_resident(resident: Node3D) -> void:
	if startup_pending.has(resident.actor_id) or manager.driving_controlled(resident):return
	var wanted:=select_activity(resident)
	# Working hours, hunger and a completed meal release a retained plan. This
	# changes only the destination request; standing up/walking stays physical.
	if wanted!=resident.daily_activity and (wanted in ["meal","work","shop"] or resident.daily_activity in ["meal","work","shop"]):
		resident.plan_until=0.0
	super.plan_resident(resident)

func _begin_plan(resident: Node3D, activity: String, goal: Dictionary) -> bool:
	var ok:=super._begin_plan(resident,activity,goal)
	if ok:
		# Reusing the same chair for a new meal is a new arrival. Without this,
		# the old marker identity could leave arrived_at=-1 and consume a
		# portion without the required seated interval.
		resident._arrived_goal=""
		manager.sync_person(resident)
	return ok

func resident_arrived(resident: Node3D) -> void:
	super.resident_arrived(resident)
	if resident.daily_activity=="work": resident.plan_until=clock_seconds+45.0
	manager.sync_person(resident)

func action_available(actor: Node3D, observer: Node3D=null) -> bool:
	var who: Node3D=observer if observer!=null else player
	if not owns(actor) or who==null or actor.state=="flee" or bool(actor.get_meta("npc_trip_active",false)):return false
	return actor.global_position.distance_to(who.global_position)<2.8 and _line_clear(who.global_position,actor.global_position) and (_replica or clock_seconds>=_speech_until)

func interact(actor: Node3D, kind: StringName=&"talk", observer: Node3D=null) -> Dictionary:
	if _replica:return {"ok":false,"reason":"host_authority"}
	if kind not in [&"talk",&"observe",&"greet",&"reassure",&"help",&"interact"] or not action_available(actor,observer):return {"ok":false,"reason":"unreachable_or_busy"}
	if kind==&"observe":
		var known: Dictionary=manager.profile_by_id[actor.actor_id]
		return {"ok":true,"text":str(known.name)+" — "+str(known.job_name)+". "+str(known.relative_name)+" ҳамхонаи ӯст.","speaker":"","duration":4.5,"voice_available":false,"voice_path":""}
	var record: Dictionary=manager.records[actor.actor_id]
	var profile: Dictionary=manager.profile_by_id[actor.actor_id]
	var text: String
	if actor.alarm>.25:
		text="Каме фосила нигоҳ доред, илтимос. Мо мехоҳем ором бошем."
		if kind in [&"help",&"reassure"]:actor.alarm=maxf(0.0,actor.alarm-.2)
	elif int(record.encounters)==0:
		text="Ман %s ҳастам, %s. Бо %s дар ҳамин деҳа зиндагӣ мекунем."%[profile.name,profile.job_name,profile.relative_name]
	elif needs_shelter():text="Борон омад. Дар хона паноҳ мегирем; баъд боз суҳбат мекунем."
	elif int(record.encounters)%3==1:
		var status: Dictionary=manager.service_status(site_id)
		text="Шуморо ба ёд дорам. "+("Ҳоло ҳамдеҳагон дар чойхона ҷамъ мешаванд." if status.open else "Ҳоло вақти кор нест ё корманд ҳанӯз нарасидааст. Дертар биёед.")
	else:text="Хуш омадед. Имрӯз ҳам бо аҳли хона ва боғча машғулем. Шитобе нест."
	record.encounters=mini(99999,int(record.encounters)+1)
	record.last_seen=manager.clock_seconds
	record.recent.append("greet" if int(record.encounters)==1 else "return")
	while record.recent.size()>8:record.recent.pop_front()
	var who: Node3D=observer if observer!=null else player
	actor.set_conversation_observer(who)
	actor.begin_conversation(who.global_position,clock_seconds)
	manager.sync_person(actor)
	var line: Dictionary={"ok":true,"text":text,"speaker":actor.display_name,"duration":clampf(text.length()*.052,4,8),"voice_available":false,"voice_path":""}
	_speak(line,actor)
	return line

func _install_network_records(records: Dictionary) -> void:
	var people: Array=[]
	_driver_targets.clear()
	for person in humans:
		var value: Dictionary=records[person.actor_id]
		person.food_carried=int(value.get("food_carried",0))
		if bool(value.get("trip_active",false)):
			_driver_targets[person.actor_id]=value.duplicate(true)
			continue
		manager.clear_driver_replica(person)
		people.append({"id":person.actor_id,"position":value.position,"velocity":value.velocity,"yaw":value.yaw,"state":value.state,"activity":value.activity,"seated":value.seated,"goal":value.goal,"reservation":value.reservation,"arrived":value.arrived})
	receive_state({"version":1,"people":people})
