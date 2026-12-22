extends Node3D
## Finite households with real collision walking, furniture reservations and
## authored social behaviour. No remote intelligence, offline time jump or fake
## driving/sleeping. At night people rest on their own supported bed edge.
signal subtitle_requested(text: String, speaker: String, duration: float)
signal voice_requested(path: String, at: Vector3, pitch: float)
signal stepped(at: Vector3, facing: float, foot: float, water: bool)
const Resident = preload("res://game/village_resident.gd")
const Dialogue = preload("res://game/dialogue.gd")
const Activity = preload("res://game/resident_activity.gd")
const Layout = preload("res://game/village_layout.gd")
const CELL := 1.0
const WATER_BAYS := [-13.0, 13.0] # Existing locomotion interface; villagers never choose swimming.
const PROFILES := [
	{"id":"navruz","name":"Наврӯз","home":"home_01","family":"family_01","relative":"mehrona","relative_name":"Меҳрона","model":2,"voice":"daler","social":0.54,"courage":0.65},
	{"id":"mehrona","name":"Меҳрона","home":"home_01","family":"family_01","relative":"navruz","relative_name":"Наврӯз","model":1,"voice":"farzona","social":0.86,"courage":0.53},
	{"id":"farhod","name":"Фарҳод","home":"home_02","family":"family_02","relative":"shirin","relative_name":"Ширин","model":4,"voice":"kamol","social":0.63,"courage":0.72},
	{"id":"shirin","name":"Ширин","home":"home_02","family":"family_02","relative":"farhod","relative_name":"Фарҳод","model":3,"voice":"manizha","social":0.71,"courage":0.46},
	{"id":"bahrom","name":"Баҳром","home":"home_03","family":"family_03","relative":"gulnora","relative_name":"Гулнора","model":6,"voice":"firuz","social":0.48,"courage":0.77},
	{"id":"gulnora","name":"Гулнора","home":"home_03","family":"family_03","relative":"bahrom","relative_name":"Баҳром","model":5,"voice":"nilufar","social":0.91,"courage":0.58}
]
var profiles: Array = PROFILES
var resident_script: Script = Resident
var accepted_activities: Array = ACTIVITIES
var minimum_altitude := 0.0
var maximum_altitude := 35.0
const ACTIVITIES := ["walk","home_rest","night_rest","family_time","tea","phone","conversation","shelter","flee","yield"]
const MOTION_STATES := ["walk","rest","shelter","phone","attend","flee","yield"]
var player: CharacterBody3D
var terrain_height: Callable
var lodges: Node3D
var climate: RefCounted
var humans: Array[CharacterBody3D] = []
var nav_ready := false
var save_enabled := true
var storage_path := "user://OROM-village.json"
var nav := AStarGrid2D.new()
var region := Layout.NAV_REGION
var homes: Dictionary = {}
var furniture: Dictionary = {}
var reservations: Dictionary = {}
var family_memory: Dictionary = {}
var clock_seconds := 0.0
var hour := 8.2
var rain := 0.0
var wind := 0.28
var fog := 0.0
var storm_approaching := false
var dialogue := Dialogue.new()
var _replica := false
var _social_clock := 0.0
var _save_clock := 0.0
var _speech_until := 0.0
var _network_targets: Dictionary = {}
var _local_memory: Dictionary = {}
var _navigation_queries := 0
var _routes_found := 0
var _routes_failed := 0
var _dialogue_clock := -100.0
var _static_solid: Dictionary = {}
var _vehicle_cells: Dictionary = {}
var _vehicle_rebuild_at := -100.0
var _nav_cursor := 0
var _nav_building := false
var _nav_wait_ticks := 0
var _nav_query: PhysicsShapeQueryParameters3D

func setup(observer: CharacterBody3D, height_callback: Callable, settlement: Node3D, climate_model: RefCounted, visuals := true) -> void:
	if not humans.is_empty(): return
	player = observer
	terrain_height = height_callback
	lodges = settlement
	climate = climate_model
	if settlement.get("nav_region") is Rect2i: region = settlement.nav_region
	for value in settlement.homes:
		var home: Dictionary = value
		homes[str(home.id)] = home
		for seat in home.get("seats", []): _register_furniture(seat, "seat", str(home.id))
		for bed in home.get("beds", []): _register_furniture(bed, "bed", str(home.id))
	if settlement.get("community_seats") is Array:
		for seat in settlement.community_seats: _register_furniture(seat, "seat", "community")
	_configure_dialogue()
	for i in profiles.size():
		var profile: Dictionary = profiles[i]
		if not homes.has(profile.home):
			push_error("Village resident home is missing: " + str(profile.home))
			continue
		var home: Dictionary = homes[profile.home]
		var resident = resident_script.new()
		resident.ecosystem = self
		resident.actor_id = profile.id
		resident.display_name = profile.name
		resident.household_id = profile.family
		resident.home_id = profile.home
		resident.relative_id = profile.relative
		resident.model_index = profile.model
		resident.sociability = profile.social
		resident.courage = profile.courage
		resident.fatigue = 0.12 + float(i % 3) * 0.09
		resident.social_need = 0.27 + float(i % 2) * 0.24
		resident.wander_need = 0.43 + float(i % 3) * 0.12
		resident.home_need = 0.15 + float(i % 2) * 0.08
		resident.visuals_enabled = visuals
		var beds: Array = home.get("beds", [])
		if i % 2 < beds.size(): resident.assigned_bed = str(beds[i % 2].id)
		var spawn: Vector3 = home.yard + Vector3(-0.7 if i % 2 == 0 else 0.7, 0.07, 0)
		spawn.y = ground(spawn.x, spawn.z) + 0.07
		resident.position = spawn
		add_child(resident)
		resident.stepped.connect(func(at: Vector3, yaw: float, foot: float, water: bool): stepped.emit(at, yaw, foot, water))
		humans.append(resident)
		if visuals:
			var activity := Activity.new()
			resident.add_child(activity)
			activity.setup(resident, player)
	if climate != null: apply_conditions(climate.conditions)
	if save_enabled: _load_memory()
	_build_navigation.call_deferred()

func _register_furniture(marker: Dictionary, kind: String, home_id: String) -> void:
	var id := str(marker.get("id", ""))
	var point: Variant = marker.get("approach" if kind == "bed" else "feet")
	if id.is_empty() or not point is Vector3 or not point.is_finite():
		push_error("Invalid village furniture marker")
		return
	furniture[id] = {"id":id,"kind":kind,"home":home_id,"feet":point,"yaw":float(marker.get("yaw",0.0)),"inside":bool(marker.get("inside",true))}

func ground(x: float, z: float) -> float:
	if lodges != null and lodges.has_method("ground_height"):
		return float(lodges.ground_height(x,z))
	return float(terrain_height.call(x,z)) if terrain_height.is_valid() else Layout.LEVEL

func _build_navigation() -> void:
	if not is_inside_tree(): return
	nav_ready=false
	_nav_cursor=0
	_nav_wait_ticks=1
	_static_solid.clear()
	nav.region = region
	nav.cell_size = Vector2.ONE * CELL
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.update()
	var shape := SphereShape3D.new()
	shape.radius = 0.42
	_nav_query = PhysicsShapeQueryParameters3D.new()
	_nav_query.shape = shape
	_nav_query.collision_mask = 1
	_nav_building=true
	set_physics_process(true)

func _physics_process(_delta: float) -> void:
	if not _nav_building: return
	if _nav_wait_ticks>0:
		_nav_wait_ticks-=1
		return
	var total:=region.size.x*region.size.y
	var stop:=mini(total,_nav_cursor+192)
	var space:=get_world_3d().direct_space_state
	while _nav_cursor<stop:
		var x: int=region.position.x+_nav_cursor%region.size.x
		var z: int=region.position.y+_nav_cursor/region.size.x
		var y:=ground(float(x),float(z))
		var blocked:=not is_finite(y) or y<0.0
		for offset in [Vector2(1,0),Vector2(0,1)]:
			blocked=blocked or absf(ground(x+offset.x,z+offset.y)-y)>0.56
		if not blocked:
			_nav_query.transform=Transform3D(Basis.IDENTITY,Vector3(x,y+0.58,z))
			blocked=not space.intersect_shape(_nav_query,1).is_empty()
			_navigation_queries+=1
		nav.set_point_solid(Vector2i(x,z),blocked)
		if blocked: _static_solid[Vector2i(x,z)]=true
		_nav_cursor+=1
	if _nav_cursor>=total:
		nav_ready=true
		_nav_building=false
		_nav_query=null
		set_physics_process(false)
		for resident in humans: resident._decision_timer=0.04*resident.model_index

func _exit_tree() -> void:
	# No suspended coroutine retains its query/shape after a quick scene close.
	_nav_building=false
	_nav_query=null
	set_physics_process(false)

func _nearest_cell(at: Vector3) -> Vector2i:
	var initial := Vector2i(roundi(at.x),roundi(at.z))
	initial.x = clampi(initial.x,region.position.x,region.end.x-1)
	initial.y = clampi(initial.y,region.position.y,region.end.y-1)
	# Furniture often sits between grid nodes. The first free cell may be BEHIND
	# its sofa, so require a real clear connection to the exact feet position.
	for radius in range(0,5):
		var best := Vector2i(-10000,-10000)
		var best_distance := INF
		for z in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if absi(x) != radius and absi(z) != radius: continue
				var candidate := initial + Vector2i(x,z)
				if not region.has_point(candidate) or nav.is_point_solid(candidate): continue
				var point:=Vector3(candidate.x,ground(candidate.x,candidate.y),candidate.y)
				var distance:=point.distance_squared_to(at)
				if distance<best_distance and _final_step_clear(point,at):
					best=candidate
					best_distance=distance
		if best.x!=-10000: return best
	return Vector2i(-10000,-10000)

func route_for(from: Vector3, to: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if not nav_ready or not from.is_finite() or not to.is_finite(): return result
	if not region.has_point(Vector2i(roundi(to.x),roundi(to.z))): return result
	_refresh_vehicle_obstacles()
	var start := _nearest_cell(from)
	var end := _nearest_cell(to)
	if not region.has_point(start) or not region.has_point(end): return result
	if nav.is_point_solid(start) or nav.is_point_solid(end): return result
	var path: Array[Vector2i] = nav.get_id_path(start,end,false)
	if path.is_empty():
		_routes_failed += 1
		return result
	var start_point := Vector3(start.x,ground(start.x,start.y),start.y)
	if from.distance_to(start_point) > 0.35 and _final_step_clear(from,start_point): result.append(start_point)
	for i in range(1,path.size()):
		result.append(Vector3(path[i].x,ground(path[i].x,path[i].y),path[i].y))
	var exact := Vector3(to.x,ground(to.x,to.z),to.z)
	var last: Vector3 = from if result.is_empty() else result.back()
	if last.distance_to(exact) > 0.025:
		if not _final_step_clear(last,exact):
			_routes_failed += 1
			return []
		result.append(exact)
	_routes_found += 1
	return result

func guide(resident: Node3D, destination: Vector3) -> Array[Vector3]:
	return route_for(resident.global_position,destination)

func _refresh_vehicle_obstacles() -> void:
	if clock_seconds-_vehicle_rebuild_at<0.2: return
	_vehicle_rebuild_at=clock_seconds
	for cell in _vehicle_cells: nav.set_point_solid(cell,_static_solid.has(cell))
	_vehicle_cells.clear()
	# Rebuild only this tiny dynamic overlay when a route is requested. The
	# envelope comes from the actual transformed body/door collision shapes,
	# including a car moved by the player, not a fixed decorative parking box.
	for car in get_tree().get_nodes_in_group("orom_vehicle"):
		if not car is Node3D: continue
		var bounds:=AABB()
		var found:=false
		for node in car.find_children("*","CollisionShape3D",true,false):
			if node.disabled or not node.shape is BoxShape3D: continue
			var size: Vector3=node.shape.size
			var box: AABB=node.global_transform*AABB(-size*0.5,size)
			bounds=bounds.merge(box) if found else box
			found=true
		if not found: continue
		bounds=bounds.grow(0.43)
		for z in range(maxi(region.position.y,floori(bounds.position.z)),mini(region.end.y,ceili(bounds.end.z)+1)):
			for x in range(maxi(region.position.x,floori(bounds.position.x)),mini(region.end.x,ceili(bounds.end.x)+1)):
				var cell:=Vector2i(x,z)
				nav.set_point_solid(cell,true)
				_vehicle_cells[cell]=true

func _final_step_clear(from: Vector3, to: Vector3) -> bool:
	if absf(to.y-ground(from.x,from.z)) > 0.8: return false
	var shape := CapsuleShape3D.new()
	shape.radius = 0.30
	shape.height = 1.64
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1|16
	# Walking requests these building doors to open. Vehicle panels remain real
	# obstacles in both the route overlay and this exact capsule sweep.
	var excluded: Array[RID]=[]
	for door in lodges.doors:
		if is_instance_valid(door.leaf): excluded.append(door.leaf.get_rid())
	query.exclude=excluded
	query.transform = Transform3D(Basis.IDENTITY,to+Vector3.UP*0.88)
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query,1).is_empty(): return false
	query.transform.origin = Vector3(from.x,ground(from.x,from.z)+0.88,from.z)
	query.motion = to+Vector3.UP*0.88-query.transform.origin
	var fractions := space.cast_motion(query)
	return fractions.size() == 2 and fractions[0] >= 0.999

func apply_conditions(state: Dictionary) -> void:
	var before := needs_shelter()
	hour = float(state.get("hour",hour))
	rain = float(state.get("rain",rain))
	wind = float(state.get("wind",wind))
	fog = float(state.get("fog",fog))
	storm_approaching = float(state.get("rain_in",96.0)) > 0.0 and float(state.get("rain_in",96.0)) < 0.8
	if before != needs_shelter():
		for resident in humans: resident._decision_timer = minf(resident._decision_timer,0.10)

func needs_shelter() -> bool:
	return rain > 0.08 or wind > 0.73 or fog > 0.55

func home_contains(home_id: String, at: Vector3) -> bool:
	return homes.has(home_id) and (homes[home_id].indoor_bounds as AABB).has_point(at+Vector3.UP*0.8)

func _night(resident: Node3D) -> bool:
	return hour >= 21.0 + float(resident.model_index % 3)*0.12 or hour < 5.6 + float(resident.model_index % 3)*0.15

func decision_context(resident: Node3D) -> Dictionary:
	return {"clock":clock_seconds,"hour":hour,"rain":rain,"wind":wind,"fog":fog,"peer_available":_relative(resident)!=null,"shelter":needs_shelter()}

func select_activity(resident: Node3D) -> String:
	if clock_seconds < resident.conversation_until: return "conversation"
	if resident.alarm > 0.55: return "flee"
	if resident.route.is_empty() and resident.sees_player and resident.perceived_distance < resident.personal_space*0.57: return "yield"
	if _night(resident): return "night_rest"
	if needs_shelter(): return "shelter"
	if resident.fatigue > 0.79: return "home_rest"
	if resident.home_need > 0.72: return "family_time"
	if (hour >= 6.6 and hour < 8.1) or (hour >= 12.1 and hour < 13.4) or (hour >= 18.3 and hour < 19.6): return "family_time"
	var period := floori((hour+float(resident.model_index)*0.19)*1.1) % 4
	if resident.social_need > 0.47 and period != 2: return "tea" if period == 1 else "family_time"
	if period == 2 and resident.wander_need < 0.61: return "phone"
	if resident.fatigue > 0.52: return "home_rest"
	return "walk"

func plan_resident(resident: Node3D) -> void:
	if _replica or not nav_ready or clock_seconds < resident.next_retry: return
	var activity := select_activity(resident)
	if activity == "conversation": return
	var urgent: bool = activity in ["flee","yield","shelter","night_rest"] or (resident.daily_activity=="night_rest" and not _night(resident)) or (resident.daily_activity=="shelter" and not needs_shelter())
	if activity == resident.daily_activity and not resident.goal_id.is_empty():
		if resident.arrived and clock_seconds < resident.plan_until: return
		if not resident.route.is_empty() and clock_seconds-resident.plan_started < 110.0: return
		if resident.has_seat and resident.seated and activity in ["night_rest","shelter"]: return
	if not urgent and not resident.goal_id.is_empty() and clock_seconds < resident.plan_until:
		if not resident.route.is_empty() or resident.arrived: return
	var goal := choose_goal(resident,activity)
	if goal.is_empty():
		resident.next_retry = clock_seconds + 2.0
		return
	if not _begin_plan(resident,activity,goal):
		resident.plan_failures += 1
		resident.next_retry = clock_seconds + minf(4.0,0.8+resident.plan_failures*0.35)

func choose_goal(resident: Node3D, activity: String) -> Dictionary:
	var home: Dictionary = homes[resident.home_id]
	if activity == "night_rest" and furniture.has(resident.assigned_bed) and furniture_available(resident.assigned_bed,resident):
		return _furniture_goal(resident.assigned_bed)
	if activity in ["night_rest","shelter","home_rest","family_time"]:
		var candidates: Array = home.get("seats",[])
		for j in candidates.size():
			var item: Dictionary = candidates[(resident.model_index%2+j)%candidates.size()]
			if activity in ["night_rest","shelter"] and not bool(item.get("inside",true)): continue
			if furniture_available(str(item.id),resident): return _furniture_goal(str(item.id))
		# A busy home does not cause a false seated pose or a stolen reservation.
		var entry: Vector3 = home.entry
		return {"id":str(home.id)+"_waiting","at":entry,"seat":false,"yaw":0.0}
	if activity == "tea":
		var ids: Array = furniture.keys()
		for j in ids.size():
			var item: Dictionary = furniture[ids[(resident.model_index+j)%ids.size()]]
			if item.home == "community" and furniture_available(item.id,resident): return _furniture_goal(item.id)
		return {"id":str(home.id)+"_yard","at":home.yard,"seat":false,"yaw":0.0}
	if activity in ["flee","yield"]:
		var threat: Vector3 = resident.last_danger if activity == "flee" else player.global_position
		var away: Vector3 = resident.global_position-threat
		away.y = 0.0
		if away.length_squared() < 0.01: away=Vector3.BACK
		var target: Vector3 = resident.global_position+away.normalized()*(5.0 if activity=="flee" else 1.6)
		target.x=clampf(target.x,region.position.x+1,region.end.x-2)
		target.z=clampf(target.z,region.position.y+1,region.end.y-2)
		target.y=ground(target.x,target.z)
		return {"id":activity+"_"+str(floori(clock_seconds)),"at":target,"seat":false,"yaw":resident.facing}
	if activity == "phone":
		return {"id":str(home.id)+"_phone_"+resident.actor_id,"at":home.yard+Vector3(1.2 if resident.model_index%2 else -1.2,0,0),"seat":false,"yaw":0.0}
	var points: Array = []
	if lodges.get("walk_points") is Array: points=lodges.walk_points
	if not points.is_empty():
		var index: int = (resident.model_index+resident.completed_visits)%points.size()
		return {"id":"walk_"+str(index),"at":points[index],"seat":false,"yaw":0.0}
	return {"id":str(home.id)+"_yard","at":home.yard,"seat":false,"yaw":0.0}

func _furniture_goal(id: String) -> Dictionary:
	var item: Dictionary=furniture[id]
	return {"id":id,"at":item.feet,"seat":true,"yaw":item.yaw}

func furniture_available(id: String, resident: Node3D) -> bool:
	if not furniture.has(id): return false
	if reservations.has(id) and str(reservations[id]) != resident.actor_id: return false
	var item: Dictionary=furniture[id]
	if item.kind == "bed" and id != resident.assigned_bed: return false
	var at: Vector3=item.feet
	if player != null and player.global_position.distance_to(at) < 0.90: return false
	for other in humans:
		if other != resident and other.global_position.distance_to(at) < 0.62: return false
	return true

func reserve(id: String, resident: Node3D) -> bool:
	if not furniture_available(id,resident): return false
	reservations[id]=resident.actor_id
	return true

func release_reservation(resident: Node3D) -> void:
	var id: String=resident.reservation_id
	if not id.is_empty() and str(reservations.get(id,"")) == resident.actor_id: reservations.erase(id)
	resident.reservation_id=""
	resident.has_seat=false
	resident.seated=false

func _begin_plan(resident: Node3D, activity: String, goal: Dictionary) -> bool:
	var at: Vector3=goal.at
	at.y=ground(at.x,at.z)
	var path:=route_for(resident.global_position,at)
	if path.is_empty() and resident.global_position.distance_to(at)>0.08: return false
	var id:=str(goal.id)
	if bool(goal.seat) and not reserve(id,resident): return false
	var old: String=resident.reservation_id
	if old != id and str(reservations.get(old,"")) == resident.actor_id: reservations.erase(old)
	resident.reservation_id=id if bool(goal.seat) else ""
	resident.has_seat=bool(goal.seat)
	resident.seat_position=goal.at
	resident.seat_facing=float(goal.yaw)
	resident.seated=false
	resident.bay=-1
	resident.daily_activity=activity
	resident.state="shelter" if activity=="shelter" else ("rest" if bool(goal.seat) else ("phone" if activity=="phone" else activity if activity in ["flee","yield"] else "walk"))
	resident.state_age=0.0
	resident.state_duration=1000.0
	resident.goal_id=id
	resident.destination=goal.at
	resident.route=path
	resident.arrived=false
	resident.arrived_at=-1.0
	resident.plan_started=clock_seconds
	resident.plan_until=clock_seconds+120.0
	resident.plan_failures=0
	resident.next_retry=0.0
	return true

func resident_arrived(resident: Node3D) -> void:
	resident.plan_until=clock_seconds+(25.0+float(resident.model_index%3)*5.0)
	if resident.daily_activity in ["shelter","night_rest"]: resident.plan_until=clock_seconds+60.0

func _relative(resident: Node3D) -> Node3D:
	for other in humans:
		if other.actor_id == resident.relative_id: return other
	return null

func owns(actor: Node3D) -> bool:
	return is_instance_valid(actor) and actor.get("ecosystem") == self

func _line_clear(a: Vector3, b: Vector3) -> bool:
	var query:=PhysicsRayQueryParameters3D.create(a+Vector3.UP*1.3,b+Vector3.UP*1.3,1|16)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func action_available(actor: Node3D, observer: Node3D=null) -> bool:
	var who:=observer if observer!=null else player
	if not owns(actor) or who==null or actor.state=="flee" or actor.global_position.distance_to(who.global_position)>=2.8 or not _line_clear(who.global_position,actor.global_position): return false
	# A replica may propose an explicit loan request through ProductWorld's
	# host-validated RPC. It still cannot run a local authoritative conversation.
	if _replica: return not actor.lending_offer().is_empty()
	return clock_seconds>=_speech_until

func interact(actor: Node3D, kind: StringName=&"talk", observer: Node3D=null) -> Dictionary:
	if _replica: return {"ok":false,"reason":"host_authority"}
	if kind not in [&"talk",&"greet",&"reassure",&"help",&"interact"]: return {"ok":false,"reason":"incompatible_action"}
	if not action_available(actor,observer): return {"ok":false,"reason":"unreachable_or_busy"}
	var who:=observer if observer!=null else player
	var topic:="village_home" if dialogue.encounters(actor.actor_id)%3==1 else "village_quiet"
	if actor.alarm>0.25: topic="reassure" if kind in [&"help",&"reassure"] else "warning"
	elif needs_shelter(): topic="village_weather"
	var line:=dialogue.choose(actor.actor_id,topic,decision_context(actor))
	if line.is_empty(): return {"ok":false,"reason":"dialogue_unavailable"}
	actor.begin_conversation(who.global_position,clock_seconds)
	if kind in [&"help",&"reassure"]: actor.alarm=maxf(0.0,actor.alarm-0.2)
	_speak(line,actor)
	line["ok"]=true
	return line

func _configure_dialogue() -> void:
	var actors: Dictionary={}
	var home_lines: Array=[]
	for profile in profiles:
		actors[profile.id]={"name":profile.name,"profile":profile.voice}
		home_lines.append({"id":"village_home_"+profile.id,"actor":profile.id,"text":"Ман "+profile.name+" ҳастам. Бо "+profile.relative_name+" дар ҳамин хона зиндагӣ мекунем."})
	dialogue.data.actors=actors
	# Generic licensed clips retain their exact words. New household facts are
	# authored subtitles with voice_available=false, never another person's name.
	dialogue.data.topics["village_home"]=home_lines
	var quiet: Array=[]
	for line in dialogue.data.topics.get("quiet",[]):
		if str(line.id) in ["quiet_02","quiet_03"]: quiet.append(line)
	for line in dialogue.data.topics.get("greeting",[]):
		if str(line.id) in ["greet_02","greet_03","greet_return"]: quiet.append(line)
	dialogue.data.topics["village_quiet"]=quiet
	dialogue.data.topics["village_weather"]=[{"id":"village_weather_home","text":"Биёед ба хона дароем. Даруни хона оромтар аст."}]

func _speak(line: Dictionary, actor: Node3D) -> void:
	_speech_until=clock_seconds+float(line.get("duration",3.0))
	subtitle_requested.emit(str(line.text),str(line.speaker),float(line.duration))
	if bool(line.get("voice_available",false)):
		voice_requested.emit(str(line.voice_path),actor.global_position+Vector3.UP*1.4,float(line.pitch))
	if actor.avatar!=null and not actor.seated: actor.avatar.play_action("talk")

func _family_conversations() -> void:
	for resident in humans:
		var other:=_relative(resident)
		if other==null or resident.actor_id>other.actor_id: continue
		if not resident.arrived or not other.arrived or resident.state in ["flee","attend"] or other.state in ["flee","attend"]: continue
		if resident.daily_activity=="night_rest" or other.daily_activity=="night_rest": continue
		if resident.global_position.distance_to(other.global_position)>3.6 or not _line_clear(resident.global_position,other.global_position): continue
		var record: Dictionary=family_memory.get(resident.household_id,{"conversations":0,"last":-100.0})
		if clock_seconds-float(record.last)<20.0: continue
		record.conversations=mini(99999,int(record.conversations)+1)
		record.last=clock_seconds
		family_memory[resident.household_id]=record
		for person in [resident,other]:
			person.social_need=maxf(0.0,person.social_need-0.16)
			person.family_affinity=minf(1.0,person.family_affinity+0.008)
			var partner: Node3D=other if person==resident else resident
			person.social_look_target=partner.global_position+Vector3.UP*(1.05 if partner.seated else 1.45)
			person.social_look_until=clock_seconds+4.0
			# The shipped talk/listen clips are standing full-body motion. Keep the
			# supported sitting clip and use head/gaze while a seated family talks.
			if person.avatar!=null and not person.seated: person.avatar.play_action("talk" if person==resident else "listen")
		if player!=null and player.global_position.distance_to(resident.global_position)<5.0 and clock_seconds>_speech_until+10.0:
			_speak(dialogue.choose(resident.actor_id,"village_quiet",decision_context(resident)),resident)

func notify_event(at: Vector3, loudness: float, kind: StringName) -> void:
	if _replica: return
	var strength:=clampf(loudness,0.0,1.0)
	var radius:=2.0+strength*16.0
	var event:=str(kind)
	if event in ["stone_throw","stone_impact"]: event="stone"
	if event=="threat": event="impact"
	for resident in humans:
		var distance: float=resident.global_position.distance_to(at)
		if distance>=radius: continue
		var heard:=strength*pow(1.0-distance/radius,1.2)
		if not _line_clear(at,resident.global_position): heard*=0.45
		resident.hear_event(at,heard,event,clock_seconds)

func _process(delta: float) -> void:
	if _replica:
		_update_replicas(delta)
		return
	clock_seconds+=delta
	_social_clock+=delta
	_save_clock+=delta
	if _social_clock>=1.0:
		_social_clock=0.0
		_family_conversations()
	if _save_clock>=35.0:
		_save_clock=0.0
		if save_enabled: save_memory()

func _memory_snapshot() -> Dictionary:
	var residents: Dictionary={}
	for person in humans:
		residents[person.actor_id]={"fatigue":person.fatigue,"social":person.social_need,"wander":person.wander_need,"home":person.home_need,"affinity":person.family_affinity,"relationship":person.relationship,"visits":person.completed_visits}
	var families: Dictionary={}
	for id in family_memory: families[id]={"conversations":int(family_memory[id].get("conversations",0))}
	return {"version":1,"residents":residents,"families":families,"dialogue":dialogue.snapshot()}

func _restore_memory(value: Dictionary) -> void:
	if int(value.get("version",0))!=1: return
	var records: Dictionary=value.get("residents",{}) if value.get("residents") is Dictionary else {}
	for person in humans:
		var entry: Dictionary=records.get(person.actor_id,{}) if records.get(person.actor_id) is Dictionary else {}
		for pair in [["fatigue","fatigue"],["social","social_need"],["wander","wander_need"],["home","home_need"],["affinity","family_affinity"],["relationship","relationship"]]:
			var number:=float(entry.get(pair[0],person.get(pair[1])))
			if is_finite(number): person.set(pair[1],clampf(number,-1.0 if pair[0]=="relationship" else 0.0,1.0))
		person.completed_visits=clampi(int(entry.get("visits",0)),0,99999)
	var families: Dictionary=value.get("families",{}) if value.get("families") is Dictionary else {}
	for home: Dictionary in homes.values():
		var item: Variant=families.get(home.household)
		if item is Dictionary: family_memory[home.household]={"conversations":clampi(int(item.get("conversations",0)),0,99999),"last":clock_seconds}
	if value.get("dialogue") is Dictionary: dialogue.restore(value.dialogue)

func save_memory() -> Error:
	if not save_enabled or _replica: return ERR_UNAVAILABLE
	var file:=FileAccess.open(storage_path+".tmp",FileAccess.WRITE)
	if file==null: return FileAccess.get_open_error()
	file.store_string(JSON.stringify(_memory_snapshot()))
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(storage_path+".tmp"),ProjectSettings.globalize_path(storage_path))

func _load_memory() -> void:
	if not FileAccess.file_exists(storage_path): return
	var file:=FileAccess.open(storage_path,FileAccess.READ)
	if file==null or file.get_length()>262144: return
	var value: Variant=JSON.parse_string(file.get_as_text())
	if value is Dictionary: _restore_memory(value)

func role_changed(replica: bool) -> void:
	if replica==_replica: return
	if replica: _local_memory=_memory_snapshot()
	_replica=replica
	reservations.clear()
	_network_targets.clear()
	for person in humans:
		person.replica=replica
		person.set_physics_process(not replica)
		person.route.clear()
		person.reservation_id=""
		person.has_seat=false
		person.seated=false
		person.goal_id=""
		person.plan_until=0.0
		person._decision_timer=0.0
	if not replica and not _local_memory.is_empty():
		_restore_memory(_local_memory)
		_local_memory.clear()

func capture_state() -> Dictionary:
	var people: Array=[]
	for person in humans:
		people.append({"id":person.actor_id,"position":person.global_position,"velocity":person.velocity,"yaw":person.facing,"state":person.state,"activity":person.daily_activity,"seated":person.seated,"goal":person.goal_id,"reservation":person.reservation_id,"arrived":person.arrived})
	return {"version":1,"people":people}

func receive_state(value: Dictionary) -> void:
	if not _replica or int(value.get("version",0))!=1 or not value.get("people") is Array or value.people.size()>profiles.size(): return
	var targets: Dictionary={}
	var claims: Dictionary={}
	for state in value.people:
		if not state is Dictionary: return
		var id:=str(state.get("id",""))
		var known: Node3D
		for person in humans:
			if person.actor_id==id: known=person;break
		if known==null or targets.has(id): return
		if not state.get("position") is Vector3 or not state.position.is_finite() or not state.get("velocity") is Vector3 or not state.velocity.is_finite(): return
		if not region.grow(5).has_point(Vector2i(roundi(state.position.x),roundi(state.position.z))) or state.position.y<minimum_altitude or state.position.y>maximum_altitude or state.velocity.length()>12.0: return
		if not is_finite(float(state.get("yaw",0.0))) or str(state.get("activity","")) not in accepted_activities or str(state.get("state","")) not in MOTION_STATES: return
		if str(state.get("goal","")).length()>80: return
		var reservation:=str(state.get("reservation",""))
		if not reservation.is_empty():
			if not furniture.has(reservation) or claims.has(reservation): return
			if furniture[reservation].kind=="bed" and reservation!=known.assigned_bed: return
			if bool(state.get("seated",false)) and state.position.distance_to(furniture[reservation].feet)>0.14: return
			claims[reservation]=id
		elif bool(state.get("seated",false)): return
		targets[id]=state.duplicate(true)
	_network_targets=targets
	reservations=claims

func _update_replicas(delta: float) -> void:
	for person in humans:
		if not _network_targets.has(person.actor_id): continue
		var state: Dictionary=_network_targets[person.actor_id]
		person.global_position=person.global_position.lerp(state.position,1.0-exp(-delta*12.0))
		person.velocity=state.velocity
		person.facing=float(state.yaw)
		person.state=str(state.state)
		person.daily_activity=str(state.activity)
		person.seated=bool(state.get("seated",false))
		person.arrived=bool(state.get("arrived",false))
		person.goal_id=str(state.get("goal",""))
		person.reservation_id=str(state.get("reservation",""))
		person.has_seat=not person.reservation_id.is_empty()
		if person.has_seat:
			person.seat_position=furniture[person.reservation_id].feet
			person.seat_facing=furniture[person.reservation_id].yaw
		person.refresh_replica(delta)

func map_points() -> Array[Dictionary]:
	if is_instance_valid(lodges) and lodges.has_method("map_points"): return lodges.map_points()
	return Layout.points()

func diagnostics() -> Dictionary:
	var people: Array=[]
	for person in humans:
		people.append({"id":person.actor_id,"household":person.household_id,"home":person.home_id,"bed":person.assigned_bed,"activity":person.daily_activity,"goal":person.goal_id,"arrived":person.arrived,"seated":person.seated,"route_points":person.route.size(),"completed_visits":person.completed_visits,"position":person.global_position,"inside_home":home_contains(person.home_id,person.global_position),"fatigue":person.fatigue,"social":person.social_need,"home_need":person.home_need})
	return {"people":people,"households":homes.size(),"navigation_ready":nav_ready,"navigation_queries":_navigation_queries,"routes_found":_routes_found,"routes_failed":_routes_failed,"reservations":reservations.duplicate(),"family_memory":family_memory.duplicate(true),"replica":_replica,"teleport_routines":false,"lying_sleep":false,"external_services":false}

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_CLOSE_REQUEST] and save_enabled and not _replica: save_memory()
