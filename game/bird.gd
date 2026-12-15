extends Node3D
## Rigged sparrows: independently timed foraging, drinking, calls and alarm flights.
signal started_alarm_flight(bird: Node3D, at: Vector3, strength: float)
var ecosystem: Node3D
var bird_id := 0
var visuals_enabled := true
var state := "forage"
var state_age := 0.0
var state_duration := 5.0
var courage := 0.35
var hunger := 0.7
var thirst := 0.4
var fear := 0.0
var flight_start := Vector3.ZERO
var flight_end := Vector3.ZERO
var flight_duration := 2.0
var flight_elapsed := 0.0
var flight_height := 2.0
var heading := 0.0
var perch_position := Vector3.ZERO
var goal := Vector3.ZERO
var skeleton: Skeleton3D
var rng := RandomNumberGenerator.new()
var _decision_timer := 0.0
var _call_timer := 2.0
var _animation_timer := 0.0
var _pending_alarm_at := -1.0
var _pending_strength := 0.0
var _pending_position := Vector3.ZERO
var _flock_alarm := false
var _last_flap := 0.0
var _bones: Dictionary = {}
var _base_rotations: Dictionary = {}
var _bone_frames: Dictionary = {}
var _flight_weight := 0.0
var _landing_state := "rest"
var _quiet := false

func _ready() -> void:
	name = "Sparrow%d" % bird_id
	add_to_group("orom_bird")
	set_meta("orom_kind", "bird")
	set_meta("display_name", "Гунҷишк")
	set_meta("interaction_label", "Мушоҳида")
	rng.seed = 197331 + bird_id * 733
	courage = 0.16 + float(bird_id % 4) * 0.19
	hunger = rng.randf_range(0.25, 0.90)
	thirst = rng.randf_range(0.20, 0.75)
	state_duration = rng.randf_range(4.0, 10.0)
	_decision_timer = float(bird_id) * 0.07
	_call_timer = rng.randf_range(3.0, 12.0)
	if visuals_enabled and ResourceLoader.exists("res://assets/wildlife/sparrow.glb"):
		var scene: PackedScene = load("res://assets/wildlife/sparrow.glb")
		var model := scene.instantiate() as Node3D
		add_child(model)
		# Asset is authored in meters; no geometric substitute or giant scaled bird.
		skeleton = _find_skeleton(model)
		if skeleton != null:
			for bone_name in ["sparrow L UpperArm", "sparrow R UpperArm", "sparrow L Forearm", "sparrow R Forearm", "sparrow Head", "sparrow Neck", "sparrow Tail", "sparrow L Thigh", "sparrow R Thigh", "sparrow L Calf", "sparrow R Calf"]:
				var index := skeleton.find_bone(bone_name)
				if index >= 0:
					_bones[bone_name] = index
					_base_rotations[bone_name] = skeleton.get_bone_pose_rotation(index)
					_bone_frames[bone_name] = (global_basis.inverse() * skeleton.global_basis * skeleton.get_bone_global_pose(index).basis).orthonormalized()
	goal = global_position
	perch_position = global_position

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func hear_event(at: Vector3, strength: float, clock: float, from_flock := false) -> void:
	if strength < 0.05 or state == "fly":
		return
	if strength > _pending_strength:
		_pending_strength = strength
		_pending_position = at
		_pending_alarm_at = clock + rng.randf_range(0.09, 0.40) + global_position.distance_to(at) * 0.025
		_flock_alarm = from_flock

func choose_activity(hour: float, wind: float, season: int) -> String:
	if _quiet or fear > 0.50 - courage * 0.18:
		return "perch"
	if hour < 5.5 or hour > 20.5 or wind > 0.78 or season == 3:
		return "perch"
	if thirst > hunger + 0.10:
		return "drink"
	if hunger > 0.40:
		return "forage"
	return "rest"

func _process(delta: float) -> void:
	if ecosystem == null:
		return
	var clock := float(ecosystem.get("clock_seconds"))
	state_age += delta
	fear = maxf(0.0, fear - delta * 0.06)
	hunger = clampf(hunger + delta * (-0.045 if state == "forage" else 0.006), 0.0, 1.0)
	thirst = clampf(thirst + delta * (-0.09 if state == "drink" and global_position.distance_to(goal)<0.14 else 0.004), 0.0, 1.0)
	if _pending_alarm_at >= 0.0 and clock >= _pending_alarm_at:
		var alarm_strength := _pending_strength
		fear = maxf(fear, alarm_strength * (1.15 - courage * 0.45))
		_pending_alarm_at = -1.0
		_pending_strength = 0.0
		if alarm_strength > 0.35 + courage * 0.31 and (state!="perch" or alarm_strength>0.73):
			_flee_from(_pending_position, alarm_strength, _flock_alarm)
		elif alarm_strength > 0.12 and state!="perch":
			# Confident birds pause or make a short hop instead of a synchronized flock takeoff.
			state = "alert"
			state_age = 0.0
			state_duration = rng.randf_range(1.3, 3.2)
			goal = global_position + (global_position - _pending_position).normalized() * rng.randf_range(0.25, 0.70)
			goal = ecosystem.call("bird_ground_point", goal)
	if state == "fly":
		_fly(delta)
	else:
		_ground_motion(delta)
	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = 0.30 + rng.randf_range(0.0, 0.15)
		_perceive_player(clock)
		var roost: bool = ecosystem.storm_approaching or ecosystem.rain>0.018 or ecosystem.wind>0.73 or ecosystem.hour<5.5 or ecosystem.hour>19.6
		if _quiet != roost:
			_quiet = roost
			state_duration = state_age + rng.randf_range(0.25, 3.7)
		if state_age > state_duration and state != "fly":
			_choose_next()
	_call_timer -= delta
	if _call_timer <= 0.0:
		var hour := float(ecosystem.get("hour"))
		_call_timer = rng.randf_range(6.0, 16.0) * (0.65 if hour < 9.0 else 1.0)
		if not _quiet and fear < 0.25 and state in ["forage","rest","drink"] and hour >= 5.5 and hour < 19.6:
			ecosystem.call("bird_call", global_position, (bird_id + rng.randi_range(0,1)) % 3)
	_animate(delta, clock)

func _ground_motion(delta: float) -> void:
	if state == "perch": return
	var offset := goal - global_position
	offset.y = 0.0
	if offset.length() > 0.045:
		var speed := 0.48 if state in ["alert", "forage", "drink"] else 0.22
		var step := minf(speed * delta, offset.length())
		global_position += offset.normalized() * step
		heading = lerp_angle(heading, atan2(-offset.x, -offset.z), minf(delta * 5.0, 1.0))
		var ground_point: Vector3 = ecosystem.call("bird_ground_point", global_position)
		global_position.y = ground_point.y + absf(sin(state_age * 13.0)) * 0.025
	rotation.y = heading

func _perceive_player(clock: float) -> void:
	if state == "fly":
		return
	var player_ref: Node3D = ecosystem.get("player") as Node3D if ecosystem != null else null
	if player_ref == null:
		return
	var distance := global_position.distance_to(player_ref.global_position)
	var personal_radius := 1.9 + (1.0 - courage) * 1.35
	if distance < personal_radius:
		var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.14, player_ref.global_position + Vector3.UP * 0.65, 1)
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			hear_event(player_ref.global_position, clampf(1.0 - distance / (personal_radius + 1.0), 0.0, 1.0), clock)

func _choose_next() -> void:
	var next := choose_activity(float(ecosystem.get("hour")), float(ecosystem.get("wind")), int(ecosystem.get("season")))
	if state=="perch" and next!="perch":
		var shore: Vector3 = ecosystem.bird_ground_point(Vector3(global_position.x+rng.randf_range(-4,4),0,rng.randf_range(2.4,6.1)))
		_start_flight(shore, rng.randf_range(2.1,3.5), 1.8)
		return
	state = next
	state_age = 0.0
	state_duration = rng.randf_range(4.5, 12.0)
	if state == "drink":
		goal = ecosystem.call("bird_water_point", global_position.x + rng.randf_range(-2.0, 2.0))
		if goal.distance_to(global_position)>2.0:
			_start_flight(goal,clampf(goal.distance_to(global_position)*0.24,1.2,3.7),1.2,"drink")
	elif state == "perch":
		var landing: Vector3 = ecosystem.call("bird_perch_point", bird_id)
		if landing.distance_to(global_position) > 0.12:
			_start_flight(landing, clampf(landing.distance_to(global_position)*0.22,1.3,5.2), 1.4,"perch")
	else:
		goal = ecosystem.call("bird_ground_point", global_position + Vector3(rng.randf_range(-1.5, 1.5), 0.0, rng.randf_range(-1.0, 1.4)))
		if state == "rest":
			goal = global_position

func _flee_from(at: Vector3, strength: float, from_flock: bool) -> void:
	var away := global_position - at
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3(rng.randf_range(-1.0, 1.0), 0.0, 1.0)
	away = away.normalized().rotated(Vector3.UP, rng.randf_range(-0.65, 0.65))
	var landing: Vector3 = ecosystem.call("bird_ground_point", global_position + away * rng.randf_range(6.0, 11.0))
	_start_flight(landing, rng.randf_range(2.4, 3.4), rng.randf_range(2.1, 4.3))
	if not from_flock:
		started_alarm_flight.emit(self, global_position, strength)

func _start_flight(landing: Vector3, duration: float, arc_height: float, on_landing := "rest") -> void:
	_landing_state = on_landing
	flight_start = global_position
	flight_end = landing
	flight_duration = duration
	flight_elapsed = 0.0
	flight_height = arc_height
	state = "fly"
	state_age = 0.0

func _fly(delta: float) -> void:
	flight_elapsed += delta
	var t := clampf(flight_elapsed / flight_duration, 0.0, 1.0)
	var ease := smoothstep(0.0, 1.0, t)
	global_position = flight_start.lerp(flight_end, ease) + Vector3.UP * sin(PI * t) * flight_height
	var direction := flight_end - flight_start
	heading = lerp_angle(heading, atan2(-direction.x, -direction.z), minf(delta * 8.0, 1.0))
	rotation = Vector3(-0.45 - cos(t * PI) * 0.13, heading, sin(t * TAU) * 0.08)
	if t >= 1.0:
		state = _landing_state
		if state=="perch": perch_position=flight_end
		state_age = 0.0
		state_duration = rng.randf_range(2.5, 5.0)
		goal = flight_end
		rotation.x = 0.0
		rotation.z = 0.0

func _animate(delta: float, clock: float) -> void:
	if skeleton == null:
		return
	var player_ref: Node3D = ecosystem.get("player") as Node3D if ecosystem != null else null
	var distance := global_position.distance_to(player_ref.global_position) if player_ref != null else 0.0
	_animation_timer += delta
	if distance > 23.0 and _animation_timer < 0.10:
		return
	_flight_weight = move_toward(_flight_weight, 1.0 if state == "fly" else 0.0, _animation_timer * 6.0)
	_animation_timer = 0.0
	var wing: float = sin(clock * 31.0 + float(bird_id)) * 0.70 * _flight_weight
	var spread := _flight_weight
	_wing_pose("sparrow L UpperArm", -spread, wing)
	_wing_pose("sparrow R UpperArm", spread, -wing)
	_wing_pose("sparrow L Forearm", spread * 0.55, wing * 0.15)
	_wing_pose("sparrow R Forearm", -spread * 0.55, -wing * 0.15)
	var peck := maxf(0.0, sin(clock * 3.5 + float(bird_id) * 1.7)) * (0.65 if state == "drink" else 0.38) if state in ["forage", "drink"] else 0.0
	_axis_pose("sparrow Head", Vector3.UP, sin(clock * 0.9 + float(bird_id)) * 0.16)
	_axis_pose("sparrow Neck", Vector3.RIGHT, -peck)
	_axis_pose("sparrow Tail", Vector3.RIGHT, sin(clock * 2.1 + float(bird_id)) * 0.06)
	for side in ["L", "R"]:
		_axis_pose("sparrow " + side + " Thigh", Vector3.RIGHT, -0.70 * _flight_weight)
		_axis_pose("sparrow " + side + " Calf", Vector3.RIGHT, 1.1 * _flight_weight)

func _pose(bone_name: String, euler: Vector3) -> void:
	if _bones.has(bone_name):
		skeleton.set_bone_pose_rotation(int(_bones[bone_name]), _base_rotations[bone_name] * Quaternion.from_euler(euler))

func _axis_pose(bone_name: String, axis: Vector3, angle: float) -> void:
	if not _bones.has(bone_name):
		return
	var frame: Basis = _bone_frames[bone_name]
	var local_axis := (frame.inverse() * axis).normalized()
	var rest_rotation: Quaternion = _base_rotations[bone_name]
	skeleton.set_bone_pose_rotation(int(_bones[bone_name]), rest_rotation * Quaternion(local_axis, angle))

func _wing_pose(bone_name: String, open_angle: float, flap_angle: float) -> void:
	if not _bones.has(bone_name):
		return
	# Imported FBX joints have arbitrary local axes. Convert the bird's anatomical
	# up/forward axes into the artist's bone frame; never replace the bind rotation.
	var frame: Basis = _bone_frames[bone_name]
	var up_axis := (frame.inverse() * Vector3.UP).normalized()
	var forward_axis := (frame.inverse() * Vector3.FORWARD).normalized()
	var rotation_delta := Quaternion(forward_axis, flap_angle) * Quaternion(up_axis, open_angle)
	var rest_rotation: Quaternion = _base_rotations[bone_name]
	skeleton.set_bone_pose_rotation(int(_bones[bone_name]), rest_rotation * rotation_delta)

func observation() -> String:
	match state:
		"fly": return "Гунҷишк парвоз мекунад. Беҳтар аст, ором истем."
		"drink": return "Гунҷишк назди об ташнагиашро мешиканад."
		"forage": return "Гунҷишк миёни алафу сангҳо дон меҷӯяд."
		"alert": return "Гунҷишк садоеро шунид. Каме ба ӯ фурсат диҳед."
		"perch": return "Гунҷишк дар паноҳи боми айвон нишастааст."
		_: return "Гунҷишк истироҳат мекунад. Аз дур мушоҳида кардан мумкин аст."
