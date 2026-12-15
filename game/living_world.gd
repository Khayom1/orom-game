extends Node3D
## Bounded offline simulation. Perception and decisions are staggered; the scene never pauses at idle.
signal subtitle_requested(text: String, speaker: String, duration: float)
signal voice_requested(resource_path: String, at: Vector3)
signal bird_called(at: Vector3, variant: int)
const NPC = preload("res://game/npc.gd")
const Bird = preload("res://game/bird.gd")
const Dialogue = preload("res://game/dialogue.gd")
const CELL := 1.5
const REGION := Rect2i(-18, -5, 37, 29)
var player: Node3D
var lodges: Node3D
var terrain_height: Callable
var humans: Array[CharacterBody3D] = []
var birds: Array[Node3D] = []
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
	for index in range(2):
		var npc := NPC.new()
		npc.ecosystem = self
		npc.actor_id = "farzona" if index == 0 else "daler"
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
		var at := Vector3(-4.0, 0.0, 7.0) if index == 0 else Vector3(6.0, 0.0, 11.0)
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
	shape.radius = 0.38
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
				query.transform = Transform3D(Basis.IDENTITY, Vector3(px, y + 0.65, pz))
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
	var start := _nearest_cell(from)
	var end := _nearest_cell(to)
	if nav.is_point_solid(start) or nav.is_point_solid(end):
		return result
	var cells: Array[Vector2i] = nav.get_id_path(start, end, true)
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
	return {"clock": clock_seconds, "hour": hour, "wind": wind, "rain": rain, "season": season, "peer_available": available}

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
			for other in humans:
				if other != npc:
					at = other.global_position + Vector3(1.6 if npc.model_index == 1 else -1.6, 0.0, 0.55)
		"shelter":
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
		return clock_seconds - _last_conversation >= 1.7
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
	if clock_seconds - _last_conversation < 1.7:
		return {"ok": false, "reason": "listening"}
	var topic := "quiet"
	if target.alarm > 0.25:
		topic = "reassure" if kind in [&"reassure", &"help"] else "warning"
	elif dialogue.encounters(target.actor_id) == 0 or kind == &"greet":
		topic = "greeting"
	elif rain > 0.3 or wind > 0.6:
		topic = "weather"
	elif target.state == "shore" or _rng.randf() < 0.25:
		topic = "water"
	var line: Dictionary = dialogue.choose(target.actor_id, topic, decision_context(target))
	if line.is_empty():
		return {"ok": false, "reason": "dialogue_unavailable"}
	target.call("begin_conversation", subject.global_position, clock_seconds)
	if kind in [&"reassure", &"help"]:
		target.alarm = maxf(0.0, target.alarm - 0.20)
	_last_conversation = clock_seconds
	subtitle_requested.emit(str(line.text), str(line.speaker), float(line.duration))
	if bool(line.voice_available):
		voice_requested.emit(str(line.voice_path), target.global_position + Vector3.UP * 1.35)
	line["ok"] = true
	line["kind"] = "talk"
	return line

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
	for bird in birds:
		var distance := bird.global_position.distance_to(at)
		if distance < radius:
			bird.call("hear_event", at, strength * (1.0 - distance / radius), clock_seconds, false)

func bird_ground_point(at: Vector3) -> Vector3:
	at.x = clampf(at.x, -24.0, 24.0)
	at.z = clampf(at.z, 1.8, 28.0)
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
	# Quiet patches under the future canopy are true ground positions, not invisible floating perches.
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
			other.call("hear_event", at, strength * 0.75 * (1.0 - distance / 10.0), clock_seconds, true)

func _process(delta: float) -> void:
	clock_seconds += delta
	hour = fposmod(hour + delta * time_scale, 24.0)
	if automatic_weather:
		wind = 0.28 + sin(clock_seconds * 0.007) * 0.12 + sin(clock_seconds * 0.021) * 0.07
	_pair_timer -= delta
	if _pair_timer <= 0.0:
		_pair_timer = _rng.randf_range(18.0, 30.0)
		_pair_conversation()

func _pair_conversation() -> void:
	if humans.size() < 2 or humans[0].global_position.distance_to(humans[1].global_position) > 2.4:
		return
	if humans[0].state in ["flee", "attend"] or humans[1].state in ["flee", "attend"]:
		return
	for npc in humans:
		npc.social_need = maxf(0.0, npc.social_need - 0.18)
		if npc.avatar != null and npc.avatar.has_method("play_action"):
			npc.avatar.call("play_action", "talk" if npc.model_index == 1 else "listen")
	if player != null and player.global_position.distance_to(humans[0].global_position) < 5.0 and clock_seconds - _last_conversation > 12.0:
		var speaker: Node3D = humans[_rng.randi_range(0, 1)]
		var line: Dictionary = dialogue.choose(speaker.actor_id, "pair", decision_context(speaker))
		if not line.is_empty():
			subtitle_requested.emit(str(line.text), str(line.speaker), float(line.duration))
			_last_conversation = clock_seconds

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
