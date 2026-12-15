extends CharacterBody3D
## Staggered activity selection and collision-aware locomotion for each guest.
var ecosystem: Node3D
var actor_id := "farzona"
var model_index := 1
var display_name := ""
var courage := 0.72
var sociability := 0.78
var fatigue := 0.18
var wander_need := 0.82
var social_need := 0.55
var interest := 0.62
var relationship := 0.0
var alarm := 0.0
var personal_space := 1.25
var state := "walk"
var bay := -1
var seated := false
var swimming := false
var _last_routine := ""
var _next_outing := 0.0
var _step_distance := 0.0
var _left_foot := false
signal stepped(at: Vector3, facing: float, foot: float, water: bool)
var state_age := 0.0
var state_duration := 15.0
var facing := 0.0
var sees_player := false
var perceived_distance := 1000.0
var conversation_until := 0.0
var conversation_observer: WeakRef
var last_danger := Vector3.ZERO
var last_heard_kind := ""
var heard_memory: Array[Dictionary] = []
var route: Array[Vector3] = []
var destination := Vector3.ZERO
var avatar: Node3D
var visuals_enabled := true
var rng := RandomNumberGenerator.new()
var _decision_timer := 0.0
var _animation_timer := 0.0
var _blocked_seconds := 0.0
var _greeting_cooldown := 0.0
var _last_position := Vector3.ZERO
var has_seat := false
var seat_position := Vector3.ZERO
var seat_facing := 0.0

func _ready() -> void:
	name = actor_id.capitalize()
	add_to_group("orom_human")
	set_meta("orom_kind", "human")
	set_meta("display_name", display_name)
	set_meta("interaction_label", "Суҳбат")
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 16
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(45.0)
	floor_stop_on_slope = true
	rng.seed = 3317 + model_index * 4381
	_decision_timer = float(model_index) * 0.13
	var shape := CapsuleShape3D.new()
	shape.radius = 0.30
	shape.height = 1.70
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.85
	add_child(collider)
	if visuals_enabled and ResourceLoader.exists("res://game/character_visual.gd"):
		var visual_script: Script = load("res://game/character_visual.gd")
		avatar = visual_script.new() as Node3D
		avatar.set("model_index", model_index)
		add_child(avatar)
	_last_position = global_position

func decision_scores(context: Dictionary) -> Dictionary:
	var hour := float(context.get("hour", 9.0))
	var rain := float(context.get("rain", 0.0))
	var wind := float(context.get("wind", 0.25))
	var late := 0.25 if hour < 6.0 or hour > 20.0 else 0.0
	var nearby_peer := bool(context.get("peer_available", false))
	var space_needed := personal_space + maxf(0.0, -relationship) * 0.45
	var scores := {
		"walk": 0.20 + wander_need * 0.84 - fatigue * 0.18 - rain * 0.35,
		"rest": 0.12 + fatigue * 0.95 + late - rain * 0.4,
		"shore": 0.10 + interest * 0.65 - rain * 0.45 - wind * 0.2,
		"social": (0.10 + social_need * 0.65 + sociability * 0.15 + relationship * 0.10) if nearby_peer else -1.0,
		"shelter": rain * 1.12 + maxf(0.0, wind - 0.7) * 0.65,
		"alert": 0.22 + alarm * (1.05 + courage * 0.7) if alarm > 0.17 else -1.0,
		"flee": alarm * 2.1 - courage * 0.65 if alarm > 0.30 else -1.0,
		"attend": 1.40 if float(context.get("clock", 0.0)) < conversation_until else -1.0,
		"yield": 1.2 if sees_player and perceived_distance < space_needed * 0.68 else -1.0
	}
	var routine := str(context.get("routine",""))
	if routine != "" and (routine != _last_routine or float(context.clock)>_next_outing):
		scores[routine] = 1.04 + sociability*0.06
	if bool(context.get("shelter",false)):
		scores["shelter"] = 1.32
	if alarm > 0.87:
		scores["flee"] = 2.5
	return scores

func preferred_state(context: Dictionary) -> String:
	var scores := decision_scores(context)
	var best := "rest"
	var highest := -INF
	for option: String in scores:
		var score := float(scores[option])
		if score > highest:
			highest = score
			best = option
	return best

func hear_event(at: Vector3, strength: float, kind: String, clock: float) -> void:
	if strength < 0.035:
		return
	last_heard_kind = kind
	last_danger = at
	heard_memory.append({"kind": kind, "position": at, "at": clock, "strength": strength})
	while heard_memory.size() > 10:
		heard_memory.pop_front()
	if kind in ["stone", "throw", "impact", "collision"]:
		alarm = clampf(alarm + strength * (1.0 - courage * 0.28), 0.0, 1.0)
		if at.distance_to(global_position) < 3.0:
			relationship = clampf(relationship - strength * 0.18, -1.0, 1.0)
	elif kind in ["splash", "footstep", "water"]:
		interest = clampf(interest + strength * 0.13, 0.0, 1.0)
		if strength > 0.7 and at.distance_to(global_position) < 2.0:
			alarm = minf(1.0, alarm + strength * 0.35)
	_decision_timer = minf(_decision_timer, 0.08 + rng.randf() * 0.18)

func set_conversation_observer(observer: Node3D) -> void:
	conversation_observer=weakref(observer) if is_instance_valid(observer) else null

func _attended_observer(fallback: Node3D) -> Node3D:
	if conversation_observer!=null:
		var observed: Variant=conversation_observer.get_ref()
		if is_instance_valid(observed) and observed is Node3D:return observed
	return fallback

func begin_conversation(at: Vector3, clock: float) -> void:
	conversation_until = clock + 7.0
	state = "attend"
	bay = -1
	has_seat = false
	state_age = 0.0
	route.clear()
	relationship = clampf(relationship + 0.035, -1.0, 1.0)
	facing = atan2(-(at.x - global_position.x), -(at.z - global_position.z))
	if avatar != null:
		if avatar.has_method("set_gaze_target"):
			avatar.call("set_gaze_target", at + Vector3.UP * 1.40)
		if avatar.has_method("play_action"):
			avatar.call("play_action", "greet" if _greeting_cooldown <= 0.0 else "talk")
	_greeting_cooldown = 45.0

func _physics_process(delta: float) -> void:
	if ecosystem == null:
		return
	state_age += delta
	_greeting_cooldown = maxf(0.0, _greeting_cooldown - delta)
	alarm = maxf(0.0, alarm - delta * (0.035 + courage * 0.020))
	var is_resting := state in ["rest", "shelter"] and route.is_empty()
	fatigue = clampf(fatigue + delta * (-0.024 if is_resting else 0.0025), 0.0, 1.0)
	wander_need = clampf(wander_need + delta * (0.006 if route.is_empty() else -0.009), 0.0, 1.0)
	social_need = clampf(social_need + delta * (-0.025 if state in ["social", "attend"] else 0.002), 0.0, 1.0)
	interest = clampf(interest + delta * (-0.018 if state == "shore" else 0.0015), 0.0, 1.0)
	var player_ref: Node3D = ecosystem.get("player") as Node3D
	var distance_to_player := global_position.distance_to(player_ref.global_position) if player_ref != null else 100.0
	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = (0.32 if distance_to_player < 24.0 else 1.3) + rng.randf_range(0.0, 0.09)
		_perceive(player_ref)
		_decide()
	var direction := Vector3.ZERO
	var final_seat_distance := -1.0
	while not route.is_empty():
		var difference := route[0] - global_position
		difference.y = 0.0
		var seat_offset := route[0] - seat_position
		seat_offset.y = 0.0
		var final_seat_step := state in ["rest","shelter"] and has_seat and route.size() == 1 and seat_offset.length() < 0.05
		if difference.length() < (0.035 if final_seat_step else 0.28):
			route.pop_front()
		else:
			direction = difference.normalized()
			if final_seat_step:
				final_seat_distance = difference.length()
			break
	if not route.is_empty() and ecosystem.lodges != null:
		ecosystem.lodges.passage(global_position,route[0])
	if state == "attend":
		direction = Vector3.ZERO
		var attended:=_attended_observer(player_ref)
		if attended != null:
			var to_player := attended.global_position - global_position
			facing = lerp_angle(facing, atan2(-to_player.x, -to_player.z), minf(delta * 2.4, 1.0))
	if route.is_empty() and state in ["view","fish","phone","shore"]:
		facing = lerp_angle(facing, sin(model_index*1.65)*0.13, minf(1.0,delta*2.0))
	if route.is_empty() and state=="swim" and bay>=0:
		var lane: float = ecosystem.WATER_BAYS[bay]
		direction.x = cos(state_age*0.63)
		direction.z = sin(state_age*0.63)*0.22
		direction.x += (lane-global_position.x)*0.31
		direction.z += (-9.1-global_position.z)*0.51
		direction = direction.limit_length(1.0)
	var speed := 3.45 if state == "flee" else (0.76 if state == "shore" else 1.17)
	if state == "shelter": speed = 1.63
	if swimming: speed=1.13
	# Keep a following distance at shared doorways. A stopped actor yields the
	# approach to the person already passing through, avoiding reciprocal pushes.
	if not route.is_empty() and ecosystem.lodges != null:
		for peer in ecosystem.humans:
			if peer==self: continue
			var offset: Vector3 = peer.global_position-global_position
			offset.y=0
			var gap := offset.length()
			if gap>1.14 or gap<0.01 or direction.dot(offset/gap)<0.62: continue
			if not peer.route.is_empty() and direction.dot(peer.velocity)>0.1:
				speed *= smoothstep(0.65,1.11,gap)
			elif gap<0.92:
				# Remove inward motion before passing. A fixed turn relative to
				# the goal can point directly at an off-centre crossing person,
				# pinning both capsules together on the porch approach.
				var toward := offset/gap
				var lateral := direction.slide(toward)
				if lateral.length_squared()<0.04:
					lateral=Vector3(-toward.z,0,toward.x)
				direction=(lateral.normalized()-toward*maxf(0.0,0.70-gap)*3.0).normalized()
	if final_seat_distance >= 0.0:
		# Brake toward the actual foot marker, not the coarse path tolerance.
		speed = minf(speed, final_seat_distance * 3.5)
	velocity.x = move_toward(velocity.x, direction.x * speed, delta * 5.5)
	velocity.z = move_toward(velocity.z, direction.z * speed, delta * 5.5)
	if direction.length_squared() > 0.01:
		facing = lerp_angle(facing, atan2(-direction.x, -direction.z), minf(delta * 4.0, 1.0))
	var ground_y: float = ecosystem.ground(global_position.x,global_position.z)
	swimming = ground_y < -1.15 and global_position.y < -0.45
	if swimming:
		velocity.y = clampf((-0.72-global_position.y)*4.2,-1.6,1.6)
	else:
		velocity.y = -0.5 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
	seated = _settle_at_seat()
	var moved := Vector2(global_position.x - _last_position.x, global_position.z - _last_position.z).length()
	_blocked_seconds = _blocked_seconds + delta if direction.length_squared() > 0.1 and moved < 0.0015 else 0.0
	_last_position = global_position
	_step_distance += moved
	if _step_distance> (1.10 if swimming else 0.73):
		_step_distance=0.0
		_left_foot = not _left_foot
		if distance_to_player<14.0:
			stepped.emit(global_position,facing,-1.0 if _left_foot else 1.0, swimming or global_position.y < 0.0)
	if route.is_empty() and state=="shelter" and has_seat and not seated and global_position.distance_to(seat_position)>0.06:
		_blocked_seconds+=delta
		if state_age>3.0 and _decision_timer<delta*1.3:
			route=ecosystem.guide(self,seat_position)
	if _blocked_seconds > 1.4:
		# A dynamic obstacle may occupy a valid static route: yield, then choose another goal.
		route.clear()
		state_age = state_duration + 1.0
		_blocked_seconds = 0.0
		_decision_timer = 0.0
	_animation_timer += delta
	var animation_interval := 0.0 if distance_to_player < 12.0 else (0.066 if distance_to_player<26.0 else 0.18)
	if avatar != null and _animation_timer >= animation_interval:
		if avatar.has_method("update_motion"):
			if avatar.has_method("set_swimming"): avatar.set_swimming(swimming)
			var wading := global_position.y < -0.04 and float(ecosystem.call("ground", global_position.x, global_position.z)) < -0.06
			if avatar.has_method("activity"):
				avatar.activity(state if route.is_empty() else "walk", swimming, ecosystem.rain, ecosystem.wind)
			avatar.call("update_motion", _animation_timer, velocity, seated, wading, is_on_floor(), facing, false, 0.8 if state == "flee" else 0.0)
		_animation_timer = 0.0
		if avatar.has_method("set_gaze_target") and state=="attend" and _attended_observer(player_ref)!=null:
			avatar.call("set_gaze_target", _attended_observer(player_ref).global_position + Vector3.UP * 1.40)
		elif avatar.has_method("set_gaze_target") and sees_player and distance_to_player < 5.0:
			avatar.call("set_gaze_target", player_ref.global_position + Vector3.UP * 1.40)
		elif avatar.has_method("clear_gaze_target"):
			avatar.call("clear_gaze_target")

func _settle_at_seat() -> bool:
	if state not in ["rest","shelter"] or not has_seat or not route.is_empty() or not is_on_floor():
		return false
	var correction := seat_position - global_position
	if absf(correction.y) > 0.12:
		return false
	correction.y = 0.0
	if correction.length() > 0.05:
		return false
	if correction.length_squared() > 0.000001:
		# The last few centimetres still pass through real collision checks.
		# Moving actors are covered by this body's mask as well as static geometry.
		if not bool(ecosystem.call("_final_step_clear", global_position, seat_position)) or test_move(global_transform, correction):
			return false
		move_and_collide(correction)
	var remaining := seat_position - global_position
	remaining.y = 0.0
	if remaining.length() > 0.01:
		return false
	velocity.x = 0.0
	velocity.z = 0.0
	facing = seat_facing
	return true

func _perceive(player_ref: Node3D) -> void:
	sees_player = false
	if player_ref == null:
		return
	perceived_distance = global_position.distance_to(player_ref.global_position)
	if perceived_distance > 20.0:
		return
	var offset := player_ref.global_position - global_position
	var forward := Vector3(-sin(facing), 0.0, -cos(facing))
	if perceived_distance > 2.3 and forward.dot(offset.normalized()) < -0.15:
		return
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.4, player_ref.global_position + Vector3.UP * 1.25, 1 | 16)
	query.exclude = [get_rid()]
	sees_player = get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _decide() -> void:
	var context: Dictionary = ecosystem.call("decision_context", self)
	var now := float(context.get("clock", 0.0))
	while not heard_memory.is_empty() and now - float(heard_memory[0].at) > 90.0:
		heard_memory.pop_front()
	var desired := preferred_state(context)
	var urgent := desired in ["flee", "yield", "attend","shelter"] or (state=="shelter" and not bool(context.get("shelter",false)))
	if not ecosystem.nav_ready: return
	if state_age < 3.5 and not urgent: return
	if desired==state and state=="shelter" and seated: return
	if desired == state and state_age < state_duration: return
	if not urgent and state in ["view","phone","fish","swim","car"] and state_age<state_duration and not bool(context.get("approaching",false)):
		return
	if state == context.get("routine","") and state_age>=state_duration and not urgent:
		_last_routine=state
		_next_outing=now+rng.randf_range(24.0,47.0)
		context.erase("routine")
		desired=preferred_state(context)
	state = desired
	state_age = 0.0
	has_seat = false
	bay = -1
	state_duration = rng.randf_range(10.0, 24.0)
	if state in ["swim","fish"]: state_duration=rng.randf_range(35.0,57.0)
	if state=="shelter": state_duration=65.0
	destination = ecosystem.call("choose_destination", self, state)
	route = ecosystem.call("guide", self, destination)
	if state == "attend":
		route.clear()
	if state == "alert":
		route.clear()
		var offset := last_danger - global_position
		facing = atan2(-offset.x, -offset.z)
	if state in ["rest", "shore"] and not has_seat and global_position.distance_to(destination) < 0.7:
		route.clear()
		facing = rng.randf_range(-0.30, 0.30)
	if avatar != null and avatar.has_method("play_action") and state in ["alert", "social"]:
		avatar.call("play_action", "listen" if state == "alert" else "talk")
