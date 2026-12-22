extends Node3D
## Bounded offline simulation. Perception and decisions are staggered; the scene never pauses at idle.
signal subtitle_requested(text: String, speaker: String, duration: float)
signal voice_requested(resource_path: String, at: Vector3, pitch: float)
var _speech_until := -1.0
var _reply := {}
signal bird_called(at: Vector3, variant: int)
const NPC = preload("res://game/npc.gd")
const Bird = preload("res://game/bird.gd")
const Dialogue = preload("res://game/dialogue.gd")
const CELL := 1.0
const REGION := Rect2i(-27, -4, 55, 37)
const Shore = preload("res://game/shore.gd")
const PEOPLE := ["farzona", "daler", "manizha", "kamol", "nilufar", "firuz"]
const ORIGINS := [Vector2(-4,7),Vector2(5.7,8.4),Vector2(-11.5,5.5),Vector2(12,4.8),Vector2(-3,15.8),Vector2(9.4,15.6)]
const ROUTINES := [
	["shore","social","view","walk","rest","phone"],
	["fish","rest","view","fish","social","walk"],
	["phone","view","shore","social","rest","walk"],
	["swim","shore","social","walk","swim","rest"],
	["social","walk","phone","view","rest","shore"],
	["car","phone","walk","fish","car","view"]
]
const WATER_BAYS := [-13.0, 13.0]
var car: Node3D
var music_on := false
var player_fishing := false
var player_bay := -1
var _warning_at := -30.0
var player: Node3D
var lodges: Node3D
var terrain_height: Callable
var humans: Array[CharacterBody3D] = []
var birds: Array[Node3D] = []
# Optional, current host observations only. The bird reads its local player
# directly even without ProductWorld, e.g. standalone offline simulations.
var bird_observer_provider := Callable()
var dialogue := Dialogue.new()
var clock_seconds := 0.0
var hour := 8.2
var wind := 0.28
var rain := 0.0
var fog := 0.0
var storm_approaching := false
var season := 1
var time_scale := 0.01
var automatic_weather := true
var nav_ready := false
var save_enabled := true
var nav := AStarGrid2D.new()
var _rng := RandomNumberGenerator.new()
var _last_conversation := -100.0
var _pair_timer := 7.0
var _nav_build_pending := false
var seats: Array[Dictionary] = []

func register_seat(feet_origin: Vector3, facing: float = 0.0) -> void:
	seats.append({"position": feet_origin, "facing": facing})

func setup(player_ref: Node3D, height_callback: Callable, visuals := true) -> void:
	if not humans.is_empty():
		return
	player = player_ref
	terrain_height = height_callback
	_rng.seed = 837461
	for index in PEOPLE.size():
		var npc := NPC.new()
		npc.ecosystem = self
		npc.actor_id = PEOPLE[index]
		npc.display_name = dialogue.actor_name(npc.actor_id)
		npc.model_index = index + 1
		npc.visuals_enabled = visuals
		if index == 1:
			npc.courage = 0.30
			npc.sociability = 0.26
			npc.fatigue = 0.72
			npc.wander_need = 0.23
			npc.social_need = 0.19
			npc.interest = 0.45
			npc.personal_space = 1.55
			npc.state = "rest"
		if index >= 2:
			npc.courage = [0.55,0.83,0.44,0.62][index-2]
			npc.sociability = [0.69,0.49,0.91,0.76][index-2]
			npc.interest = [0.79,0.92,0.71,0.56][index-2]
			npc.personal_space = [1.12,1.34,1.18,1.49][index-2]
		var at := Vector3(ORIGINS[index].x, 0.0, ORIGINS[index].y)
		at.y = ground(at.x, at.z) + 0.1
		npc.position = at
		add_child(npc)
		humans.append(npc)
	for index in range(7):
		var bird := Bird.new()
		bird.ecosystem = self
		bird.bird_id = index
		bird.visuals_enabled = visuals
		var x: float = -7.5 + float(index) * 2.25 + _rng.randf_range(-0.4, 0.4)
		bird.position = bird_ground_point(Vector3(x, 0.0, 3.4 + _rng.randf_range(-0.4, 3.4)))
		bird.started_alarm_flight.connect(_on_alarm_flight)
		add_child(bird)
		birds.append(bird)
	if save_enabled:
		_load_memory()
	_nav_build_pending = true
	_build_navigation.call_deferred()

func ground(x: float, z: float) -> float:
	return float(terrain_height.call(x, z)) if terrain_height.is_valid() else 0.0

func _build_navigation() -> void:
	# Wait for the freshly created terrain and obstacles to reach the physics space.
	await get_tree().physics_frame
	nav.region = REGION
	nav.cell_size = Vector2(CELL, CELL)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.update()
	var shape := SphereShape3D.new()
	shape.radius = 0.42
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	var space := get_world_3d().direct_space_state
	for z in range(REGION.position.y, REGION.end.y):
		for x in range(REGION.position.x, REGION.end.x):
			var px := float(x) * CELL
			var pz := float(z) * CELL
			var y := ground(px, pz)
			var blocked := y < -0.26
			for offset in [Vector2(CELL, 0.0), Vector2(0.0, CELL)]:
				if absf(ground(px + offset.x, pz + offset.y) - y) > 0.8:
					blocked = true
			if not blocked:
				query.transform = Transform3D(Basis.IDENTITY, Vector3(px, y + 0.58, pz))
				blocked = not space.intersect_shape(query, 1).is_empty()
			nav.set_point_solid(Vector2i(x, z), blocked)
	nav_ready = true
	_nav_build_pending = false
	for npc in humans:
		npc.state_age = npc.state_duration + 1.0

func _nearest_cell(at: Vector3) -> Vector2i:
	var initial := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL))
	initial.x = clampi(initial.x, REGION.position.x, REGION.end.x - 1)
	initial.y = clampi(initial.y, REGION.position.y, REGION.end.y - 1)
	if not nav.is_point_solid(initial):
		return initial
	for radius in range(1, 7):
		for z in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if absi(x) != radius and absi(z) != radius:
					continue
				var candidate := initial + Vector2i(x, z)
				if REGION.has_point(candidate) and not nav.is_point_solid(candidate):
					return candidate
	return initial

func route_for(from: Vector3, to: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if not nav_ready:
		return result
	# Deep swimmers return along their unobstructed lane before joining the
	# walking grid. Pond water remains blocked for all ordinary destinations.
	var coast_entry := from
	if ground(from.x,from.z)<-0.26:
		coast_entry = bird_water_point(from.x)+Vector3.BACK*0.34
		result.append(coast_entry)
	var start := _nearest_cell(coast_entry)
	var end := _nearest_cell(to)
	if nav.is_point_solid(start) or nav.is_point_solid(end):
		return result
	var cells: Array[Vector2i] = nav.get_id_path(start, end, true)
	if cells.size()>1:
		var first := Vector3(start.x*CELL,ground(start.x*CELL,start.y*CELL),start.y*CELL)
		if first.distance_to(coast_entry)>0.34:
			result.append(first)
	for index in range(1, cells.size()):
		var x := float(cells[index].x) * CELL
		var z := float(cells[index].y) * CELL
		result.append(Vector3(x, ground(x, z), z))
	var exact := Vector3(to.x, ground(to.x, to.z), to.z)
	# A coarse grid may consider two different feet positions the same node. The
	# final approach still needs a real waypoint, especially for an occupied seat.
	if start == end and from.distance_to(exact) > 0.04 and _final_step_clear(from, exact):
		result.append(exact)
	elif not result.is_empty() and exact.distance_to(result.back()) < CELL and _final_step_clear(result.back(), exact):
		result.append(exact)
	return result

func _final_step_clear(from: Vector3, to: Vector3) -> bool:
	if to.y < -0.26 or absf(to.y - ground(from.x, from.z)) > 0.8:
		return false
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.30
	capsule.height = 1.64
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	# Leave a small sole clearance above the sampled floor. The normal walking
	# solver supplies gravity and floor contact; this sweep checks solid obstacles.
	var start := Vector3(from.x, ground(from.x, from.z) + 0.88, from.z)
	var finish := to + Vector3.UP * 0.88
	var space := get_world_3d().direct_space_state
	query.transform = Transform3D(Basis.IDENTITY, finish)
	if not space.intersect_shape(query, 1).is_empty():
		return false
	query.transform.origin = start
	query.motion = finish - start
	var fractions := space.cast_motion(query)
	return fractions.size() == 2 and fractions[0] >= 0.999

func decision_context(npc: Node3D) -> Dictionary:
	var available := false
	for other in humans:
		if other != npc and other.global_position.distance_to(npc.global_position) < 15.0 and other.state not in ["flee", "attend", "yield"]:
			available = true
	var context := {"clock": clock_seconds, "hour": hour, "wind": wind, "rain": rain, "season": season,
		"peer_available": available, "fog":fog, "approaching":storm_approaching, "music": music_on,
		"relationship":npc.relationship}
	if lodges != null:
		context["shelter"] = needs_shelter()
		var offset: int = npc.model_index - 1
		var period: int = floori(fposmod(hour - 8.1 + offset * 0.13, 24.0)/1.46) % ROUTINES[offset].size()
		var preferred: String = ROUTINES[offset][period]
		if preferred in ["fish","swim"] and (storm_approaching or water_bay(npc,preferred)<0):
			preferred = "view"
		if preferred == "car" and car == null: preferred = "phone"
		context["routine"] = preferred
	return context

func needs_shelter() -> bool:
	return rain>0.08 or wind>0.73 or fog>0.55 or hour<5.48 or hour>18.96

func water_bay(npc: Node3D, activity: String) -> int:
	var preferred := 0 if activity=="fish" else 1
	for i in 2:
		var index := (preferred+i)%2
		var taken := player_fishing and player_bay==index
		if player!=null and player.global_position.z < 2.0 and absf(player.global_position.x-WATER_BAYS[index]) < 4.5 and activity=="fish":
			taken=true
		for other in humans:
			if other!=npc and other.bay==index and other.state in ["swim","fish"]:
				taken=true
			if activity=="fish" and other!=npc and other.global_position.z<0.1 and absf(other.global_position.x-WATER_BAYS[index])<4.5:
				taken=true
		if not taken: return index
	return -1

func guide(npc: Node3D, destination: Vector3) -> Array[Vector3]:
	if npc.state=="swim" and npc.bay>=0:
		var entrance := bird_water_point(destination.x)+Vector3.BACK*0.40
		var path := route_for(npc.global_position,entrance)
		if not path.is_empty() or npc.global_position.distance_to(entrance)<0.6:
			path.append(destination)
		return path
	return route_for(npc.global_position,destination)

func _nearest_friend(npc: Node3D) -> Node3D:
	var nearest: Node3D
	var best := INF
	for other in humans:
		if other==npc or other.state in ["swim","shelter","fish","flee","ride"]: continue
		var d := other.global_position.distance_squared_to(npc.global_position)
		if d<best:
			best=d
			nearest=other
	return nearest

func choose_destination(npc: Node3D, activity: String) -> Vector3:
	var at := npc.global_position
	match activity:
		"rest":
			var supported := false
			for offset in range(seats.size()):
				var seat: Dictionary = seats[(npc.model_index - 1 + offset) % seats.size()]
				var point: Vector3 = seat.position
				if player != null and player.global_position.distance_to(point) < 1.1:
					continue
				var occupied := false
				for other in humans:
					if other != npc and other.has_seat and other.seat_position.distance_to(point) < 0.1:
						occupied = true
				if occupied:
					continue
				npc.has_seat = true
				npc.seat_position = point
				npc.seat_facing = float(seat.facing)
				at = point
				supported = true
				break
			if not supported:
				at += Vector3(_rng.randf_range(-1.8, 1.8), 0.0, _rng.randf_range(-0.5, 1.5))
		"shore":
			at = bird_water_point(_rng.randf_range(-12.0, 12.0)) + Vector3(0.0, 0.0, 1.2)
		"social":
			var other := _nearest_friend(npc)
			if other!=null:
				at = other.global_position + Vector3(1.45 if at.x>=other.global_position.x else -1.45, 0.0, 0.5)
		"phone":
			at = Vector3(-6+npc.model_index*1.1, 0, 8.64)
			if npc.model_index==3: at=Vector3(-9,0,4.8)
		"view":
			at = Vector3(_rng.randf_range(-7.4,7.4),0,_rng.randf_range(3,5.5))
		"car":
			if car!=null: at = car.global_position + car.global_basis.x*2.0
		"swim", "fish":
			npc.bay = water_bay(npc,activity)
			if npc.bay >= 0:
				at = bird_water_point(WATER_BAYS[npc.bay]) + Vector3.BACK*0.74
				if activity=="swim":
					at.z = -9.1
					at.y = -0.75
					return at
				at.y = ground(at.x,at.z)
				return at
		"shelter":
			if lodges!=null:
				var seat: Node3D = lodges.rooms[npc.model_index-1]
				npc.has_seat = player==null or player.global_position.distance_to(seat.global_position) > 0.9
				npc.seat_position = seat.global_position
				npc.seat_facing = 0.0
				if npc.has_seat: return seat.global_position
				return seat.global_position + Vector3(-0.94 if npc.model_index%2 else 0.94,0,-0.22)
			at = Vector3(-10.0 if npc.model_index == 1 else 11.0, 0.0, 18.0)
		"flee", "yield":
			var threat: Vector3 = npc.last_danger if activity == "flee" else player.global_position
			var away := at - threat
			away.y = 0.0
			if away.length_squared() < 0.05:
				away = Vector3(0.5, 0.0, 1.0)
			at += away.normalized() * (7.0 if activity == "flee" else 2.0)
		"attend", "alert":
			return at
		_:
			at = Vector3(_rng.randf_range(-15.0, 15.0), 0.0, _rng.randf_range(4.0, 22.0))
	# Remember where a recent disturbance occurred rather than immediately walking
	# back into it as soon as the strongest alarm has faded.
	if activity in ["walk", "rest", "shore"] and not npc.has_seat:
		for event: Dictionary in npc.heard_memory:
			if event.kind in ["stone", "throw", "impact", "collision"] and clock_seconds - float(event.at) < 40.0:
				var event_position: Vector3 = event.position
				if at.distance_to(event_position) < 3.0:
					at.z += 3.0
	at.x = clampf(at.x, -23.0, 23.0)
	at.z = clampf(at.z, 2.0, 29.0)
	at.y = ground(at.x, at.z)
	return at

func candidates() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for human in humans:
		result.append(human)
	for bird in birds:
		result.append(bird)
	return result

func can_interact(target: Node3D, observer: Node3D) -> bool:
	if not is_instance_valid(target) or observer == null:
		return false
	var max_distance := 3.0 if target.is_in_group("orom_human") else 4.5
	if target.global_position.distance_to(observer.global_position) > max_distance:
		return false
	var target_height := 1.3 if target.is_in_group("orom_human") else 0.12
	var query := PhysicsRayQueryParameters3D.create(observer.global_position + Vector3.UP * 1.3, target.global_position + Vector3.UP * target_height, 1 | 16)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return false
	return target.state != "flee" if target.is_in_group("orom_human") else true

func action_available(target: Node3D, observer: Node3D = null) -> bool:
	var subject: Node3D = observer if observer != null else player
	if not can_interact(target, subject):
		return false
	if target.is_in_group("orom_human"):
		return clock_seconds - _last_conversation >= 1.7 and clock_seconds>=_speech_until
	return target.is_in_group("orom_bird")

func interact(target: Node3D, kind: StringName = &"talk", observer: Node3D = null) -> Dictionary:
	var subject: Node3D = observer if observer != null else player
	if not can_interact(target, subject):
		return {"ok": false, "reason": "unreachable"}
	if target.is_in_group("orom_bird"):
		var observed: String = target.call("observation")
		subtitle_requested.emit(observed, "", 4.0)
		return {"ok": true, "kind": "observe", "text": observed, "voice_available": false}
	if not target.is_in_group("orom_human"):
		return {"ok": false, "reason": "not_a_living_actor"}
	# A person is never a pickup or throw target, even if an invalid action is requested.
	if kind not in [&"talk", &"greet", &"reassure", &"help", &"interact"]:
		return {"ok": false, "reason": "incompatible_action"}
	if clock_seconds - _last_conversation < 1.7 or clock_seconds<_speech_until:
		return {"ok": false, "reason": "listening"}
	var topic := "quiet"
	if target.alarm > 0.25:
		topic = "reassure" if kind in [&"reassure", &"help"] else "warning"
	elif dialogue.encounters(target.actor_id) == 0 or kind == &"greet":
		topic = "greeting"
	elif lodges!=null and lodges.cabin_index(target.global_position)>=0:
		topic = "room"
	elif storm_approaching:
		topic = "forecast"
	elif rain > 0.3 or wind > 0.6:
		topic = "weather"
	elif music_on and _rng.randf()<0.62:
		topic = "music"
	elif car!=null and car.global_position.distance_to(target.global_position)<4.0:
		topic = "driver"
	elif target.state == "shore" or _rng.randf() < 0.25:
		topic = "water"
	var line: Dictionary = dialogue.choose(target.actor_id, topic, decision_context(target))
	if line.is_empty():
		return {"ok": false, "reason": "dialogue_unavailable"}
	target.call("begin_conversation", subject.global_position, clock_seconds)
	if kind in [&"reassure", &"help"]:
		target.alarm = maxf(0.0, target.alarm - 0.20)
	_last_conversation = clock_seconds
	if lodges!=null and topic=="greeting":
		var hello:=dialogue.choose("player","player")
		speak(hello,subject)
		_reply={"actor":target, "line":line}
	else:
		speak(line,target)
	line["ok"] = true
	line["kind"] = "talk"
	return line

func speak(line: Dictionary, actor: Node3D) -> void:
	if line.is_empty() or not is_instance_valid(actor): return
	subtitle_requested.emit(line.text,line.speaker,line.duration)
	if bool(line.voice_available):
		voice_requested.emit(line.voice_path,actor.global_position+Vector3.UP*1.4,line.pitch)
	if lodges!=null:
		_speech_until=clock_seconds+maxf(1.62,float(line.voice_seconds))+0.18
		var rig: Node = actor.get("avatar") if actor is CharacterBody3D else null
		if rig!=null and rig.has_method("speak"): rig.speak(line.voice_seconds)

func notify_event(at: Vector3, loudness: float, kind: StringName) -> void:
	var strength := clampf(loudness, 0.0, 1.0)
	var radius := 2.0 + strength * 16.0
	var normalized_kind := str(kind)
	if normalized_kind in ["stone_throw", "stone_impact"]:
		normalized_kind = "stone"
	elif normalized_kind == "threat":
		normalized_kind = "impact"
	for npc in humans:
		var distance := npc.global_position.distance_to(at)
		if distance >= radius:
			continue
		var perceived := strength * pow(1.0 - distance / radius, 1.2)
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, npc.global_position + Vector3.UP * 1.3, 1 | 16)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			perceived *= 0.45
		npc.call("hear_event", at, perceived, normalized_kind, clock_seconds)
	notify_birds(at, strength, kind)

func bird_authority_observers() -> Array:
	return bird_observer_provider.call() if bird_observer_provider.is_valid() else []

func notify_birds(at: Vector3, loudness: float, kind: StringName) -> void:
	if not is_processing() or not at.is_finite() or not is_finite(loudness):
		return
	var strength := clampf(loudness, 0.0, 1.0)
	var radius := 2.0 + strength * 16.0
	for bird in birds:
		var distance := bird.global_position.distance_to(at)
		if distance < radius:
			bird.call("hear_event", at, strength * (1.0 - distance / radius), clock_seconds, false, kind)

func bird_ground_point(at: Vector3) -> Vector3:
	at.x = clampf(at.x, -24.0, 24.0)
	at.z = clampf(at.z, -1.9, 14.3)
	while ground(at.x, at.z) < 0.015 and at.z < 28.0:
		at.z += 0.20
	at.y = ground(at.x, at.z) + 0.02
	return at

func bird_water_point(x: float) -> Vector3:
	var z := 0.0
	for step in range(80):
		z = -2.0 + float(step) * 0.1
		if ground(x, z) >= 0.025:
			break
	return Vector3(x, ground(x, z) + 0.02, z)

func bird_perch_point(index: int) -> Vector3:
	if lodges != null and not lodges.marker_perches.is_empty():
		var count: int = lodges.marker_perches.size()
		var point: Vector3 = lodges.marker_perches[index%count]
		# A pair can share one of the long rails.
		if index >= count: point.x += 0.57
		return point
	return bird_ground_point(Vector3(-13.0 + float(index) * 4.0, 0.0, 15.0 + float(index % 3) * 2.0))

func bird_call(at: Vector3, variant: int) -> void:
	if player != null and at.distance_to(player.global_position) < 28.0:
		bird_called.emit(at, variant)

func _on_alarm_flight(source: Node3D, at: Vector3, strength: float) -> void:
	for other in birds:
		if other == source:
			continue
		var distance := other.global_position.distance_to(at)
		if distance < 7.0:
			other.call("hear_event", at, strength * 0.75 * (1.0 - distance / 10.0), clock_seconds, true, &"flock")

func _process(delta: float) -> void:
	clock_seconds += delta
	hour = fposmod(hour + delta * time_scale, 24.0)
	if automatic_weather:
		wind = 0.28 + sin(clock_seconds * 0.007) * 0.12 + sin(clock_seconds * 0.021) * 0.07
	if not _reply.is_empty() and clock_seconds>=_speech_until:
		speak(_reply.line,_reply.actor)
		_reply.clear()
	if clock_seconds - _warning_at > 15.0 and player != null and clock_seconds>=_speech_until:
		for npc in humans:
			if npc.state == "fish" and npc.bay>=0 and npc.route.is_empty() and player.global_position.z<1.95 and absf(player.global_position.x-WATER_BAYS[npc.bay])<3.6:
				_warning_at=clock_seconds
				var line := dialogue.choose(npc.actor_id,"fish",decision_context(npc))
				speak(line,npc)
				npc.state_age=100.0
				break
	_pair_timer -= delta
	if _pair_timer <= 0.0:
		_pair_timer = _rng.randf_range(18.0, 30.0)
		_pair_conversation()

func _pair_conversation() -> void:
	for npc in humans:
		if not npc.route.is_empty() or npc.state not in ["social","view","walk","shore"]: continue
		var peer := _nearest_friend(npc)
		if peer==null or not peer.route.is_empty() or peer.state in ["attend","alert","rest","phone"]: continue
		if npc.global_position.distance_to(peer.global_position)>2.65 or not can_interact(npc,peer): continue
		for member in [npc,peer]:
			member.social_need = maxf(0.0, member.social_need - 0.18)
			var other: Node3D = peer if member==npc else npc
			member.facing = atan2(member.global_position.x-other.global_position.x, member.global_position.z-other.global_position.z)
			if member.avatar != null and member.avatar.has_method("play_action"):
				member.avatar.play_action("talk" if member==npc else "listen")
		if player != null and player.global_position.distance_to(npc.global_position) < 5.0 and clock_seconds - _last_conversation > 12.0 and clock_seconds>=_speech_until:
			var line: Dictionary = dialogue.choose(npc.actor_id, "pair", decision_context(npc))
			if not line.is_empty():
				speak(line,npc)
				_last_conversation = clock_seconds
		return

func save_memory() -> void:
	if not save_enabled:
		return
	var config := ConfigFile.new()
	config.set_value("dialogue", "memory", dialogue.snapshot())
	for npc in humans:
		config.set_value("relationships", npc.actor_id, npc.relationship)
	config.save("user://orom-life.cfg")

func _load_memory() -> void:
	var config := ConfigFile.new()
	if config.load("user://orom-life.cfg") != OK:
		return
	var saved: Variant = config.get_value("dialogue", "memory", {})
	if saved is Dictionary:
		dialogue.restore(saved)
	for npc in humans:
		npc.relationship = clampf(float(config.get_value("relationships", npc.actor_id, 0.0)), -1.0, 1.0)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]:
		save_memory()
