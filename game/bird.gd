extends Node3D
## Rigged sparrows: independently timed foraging, drinking, calls and alarm flights.
const Flight = preload("res://game/fauna_quality_bird_flight.gd")
const Contact = preload("res://game/fauna_quality_bird_contact.gd")
const Senses = preload("res://game/fauna_quality_bird_senses.gd")
const Water = preload("res://game/rural_layout.gd")
const FEED_CROUCH_M := 0.008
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
var contact := Contact.new()
var _flight := Flight.new()
var _senses := Senses.new()
var _model: Node3D
var _simulation_authority := true
var _support: Dictionary = {}
var _contact_state: Dictionary = {}
var _stance: Dictionary = {}
var _sweep_state: Dictionary = {}
var _support_timer := 0.0
var _vehicle_timer := 0.0
var _vehicles: Array = []
var _ground_phase := 0.0
var _body_crouch := 0.0
var _peck_weight := 0.0
var _bill_adjust := 0.0
var _feed_surface: Dictionary = {}
var _food_contact := false
var _water_contact := false
var _flight_blocked := false
var _blocked_age := 0.0
var _replan_timer := 0.0
var _flight_requested_target := Vector3.ZERO
var _flight_requested_state := "rest"
var _waypoint_active := false
var _alternate_side := 1.0
var _landing_pending := false
var _landing_wait := 0.0
var _takeoff_settling := false
var _flight_velocity := Vector3.ZERO
var _last_physics_position := Vector3.ZERO
var _drink_direction := Vector3.FORWARD
var _settle_timer := 0.0
var _ground_sweep_timer := 0.0
var _application_paused := false
var _application_unfocused := false
var _needs_pose_rebase := false
var _missing_support_age := 0.0
var _replica_last_position := Vector3.ZERO
var _replica_has_position := false
var _feeding_ray := PhysicsRayQueryParameters3D.new()
var _last_food_cycle := -1
var _last_water_cycle := -1
var _contact_mode := "unavailable"
var _last_drinking_pose := false
var _ground_pose_held := false
var quality_metrics := {"flight_steps": 0, "blocked_steps": 0, "replans": 0,
	"landings": 0, "landing_rejections": 0, "ground_queries": 0,
	"sweep_queries": 0, "water_queries": 0, "food_seconds": 0.0,
	"drink_seconds": 0.0, "authority_clears": 0, "water_goal_queries": 0,
	"food_bites": 0, "water_sips": 0}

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
	_senses.setup(self, bird_id, _clock())
	if visuals_enabled and ResourceLoader.exists("res://assets/wildlife/sparrow.glb"):
		var scene: PackedScene = load("res://assets/wildlife/sparrow.glb")
		var model := scene.instantiate() as Node3D
		add_child(model)
		_model = model
		# Asset is authored in meters; no geometric substitute or giant scaled bird.
		skeleton = _find_skeleton(model)
		if skeleton != null:
			for bone_name in ["sparrow L UpperArm", "sparrow R UpperArm", "sparrow L Forearm", "sparrow R Forearm", "sparrow Spine", "sparrow Head", "sparrow Neck", "sparrow Mouth", "sparrow Tail", "sparrow L Thigh", "sparrow R Thigh", "sparrow L Calf", "sparrow R Calf", "sparrow L HorseLink", "sparrow R HorseLink", "sparrow L Foot", "sparrow R Foot"]:
				var index := skeleton.find_bone(bone_name)
				if index >= 0:
					_bones[bone_name] = index
					_base_rotations[bone_name] = skeleton.get_bone_pose_rotation(index)
					_bone_frames[bone_name] = (global_basis.inverse() * skeleton.global_basis * skeleton.get_bone_global_pose(index).basis).orthonormalized()
	goal = global_position
	perch_position = global_position
	_last_physics_position = global_position
	_feeding_ray.collision_mask = 1
	_feeding_ray.collide_with_areas = false
	_feeding_ray.collide_with_bodies = true
	contact.configure(self, _model, skeleton)
	_contact_mode = str(contact.diagnostics().get("mode", "unavailable"))

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _clock() -> float:
	return float(ecosystem.get("clock_seconds")) if is_instance_valid(ecosystem) else 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_application_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_application_paused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_application_unfocused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_application_unfocused = false

func set_simulation_authority(enabled: bool) -> void:
	# An explicit session boundary clears private state even when the role is
	# unchanged. The shared adapter may keep its existing process toggle too.
	set_process(enabled)
	var received_landing: String = _landing_state if _landing_state in ["forage", "drink", "alert", "rest", "perch"] else "rest"
	_simulation_authority = enabled
	_pending_alarm_at = -1.0
	_pending_strength = 0.0
	_food_contact = false
	_water_contact = false
	_support.clear()
	_contact_state.clear()
	_feed_surface.clear()
	_replica_has_position = false
	_bill_adjust = 0.0
	_last_drinking_pose = false
	_ground_pose_held = false
	_last_food_cycle = -1
	_last_water_cycle = -1
	_support_timer = 0.0
	_ground_sweep_timer = 0.0
	_landing_pending = false
	_landing_wait = 0.0
	_takeoff_settling = false
	_waypoint_active = false
	_flight_blocked = false
	_blocked_age = 0.0
	_replan_timer = 0.0
	_body_crouch = 0.0
	_peck_weight = 0.0
	_flight_velocity = Vector3.ZERO
	_flight_requested_target = Vector3.ZERO
	_flight_requested_state = received_landing
	_landing_state = received_landing
	_needs_pose_rebase = enabled
	contact.invalidate("authority_changed")
	_senses.set_authority(enabled, _clock())
	if enabled and state == "fly":
		# Legacy snapshots carry landing state and the current curve endpoint;
		# only our final target behind an intermediate waypoint is private.
		# Resume from the received transform and retain the existing wire fields.
		if not is_finite(flight_duration) or not is_finite(flight_elapsed) or not is_finite(flight_height):
			flight_duration = 1.0
			flight_elapsed = 0.0
			flight_height = 0.35
		var received_progress: float = clampf(flight_elapsed / maxf(flight_duration, 0.001), 0.0, 1.0)
		var remaining: float = clampf(flight_duration - flight_elapsed, 0.35, 5.2)
		if not flight_end.is_finite():
			flight_end = global_position
		_flight_requested_target = flight_end
		if is_instance_valid(ecosystem):
			if received_landing == "perch":
				_flight_requested_target = ecosystem.call("bird_perch_point", bird_id)
			elif received_landing == "drink":
				_flight_requested_target = _choose_water_goal(flight_end.x)
			else:
				var ground_target: Vector3 = ecosystem.call("bird_ground_point", flight_end)
				if ground_target.is_finite() and flight_end.y > ground_target.y + 0.06:
					_flight_requested_target = ground_target
		if not _flight_requested_target.is_finite():
			_flight_requested_target = global_position
		flight_end = _flight_requested_target
		_flight_requested_state = _landing_state
		flight_start = global_position
		flight_duration = remaining
		flight_elapsed = 0.0
		flight_height = minf(maxf(flight_height, 0.0), 0.65) * (1.0 - received_progress)
	elif enabled:
		# The legacy row has no ground goal. A received stationary activity
		# must not resume a stale goal from this peer's previous session.
		goal = global_position
		if state == "perch":
			perch_position = global_position
	quality_metrics.authority_clears += 1

func hear_event(at: Vector3, strength: float, clock: float, from_flock := false, kind: StringName = &"generic") -> void:
	# Shared role transitions should call set_simulation_authority explicitly.
	# This local guard also prevents a disabled replica from retaining local
	# footsteps/alarms until a later offline handoff.
	if is_inside_tree() and not is_processing():
		set_simulation_authority(false)
		return
	if not _simulation_authority:
		return
	_senses.hear_event(at, strength, clock, from_flock, kind)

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
	if not is_instance_valid(ecosystem) or not is_finite(delta) or delta <= 0.0:
		return
	# Compatibility with the existing set_process role adapter. The explicit
	# set_simulation_authority callback additionally clears a handoff before
	# either this authoritative tick or a replica presentation tick arrives.
	if not _simulation_authority:
		set_simulation_authority(true)
	var clock: float = _clock()
	state_age += delta
	fear = maxf(0.0, fear - delta * 0.06)
	hunger = clampf(hunger + delta * 0.006, 0.0, 1.0)
	thirst = clampf(thirst + delta * 0.004, 0.0, 1.0)
	var alarm: Dictionary = _senses.consume_due(clock, state)
	if not alarm.is_empty():
		var alarm_strength: float = float(alarm.strength)
		fear = maxf(fear, alarm_strength * (1.15 - courage * 0.45))
		if state == "fly":
			if bool(alarm.get("redirect_recommended", false)):
				_redirect_from(alarm.position, alarm_strength)
		elif alarm_strength > 0.35 + courage * 0.31 and (state != "perch" or alarm_strength > 0.73):
			_flee_from(alarm.position, alarm_strength, bool(alarm.from_flock))
		elif alarm_strength > 0.12 and state != "perch":
			state = "alert"
			state_age = 0.0
			state_duration = rng.randf_range(1.3, 3.2)
			goal = global_position + (global_position - alarm.position).normalized() * rng.randf_range(0.25, 0.70)
			goal = ecosystem.call("bird_ground_point", goal)
			contact.invalidate("alarm_goal")
	if state == "fly":
		_fly(delta)
	else:
		_ground_motion(delta)
	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = 0.30 + rng.randf_range(0.0, 0.15)
		_perceive_player(clock)
		var roost: bool = ecosystem.storm_approaching or ecosystem.rain > 0.018 or ecosystem.wind > 0.73 or ecosystem.hour < 5.5 or ecosystem.hour > 19.6
		if _quiet != roost:
			_quiet = roost
			state_duration = state_age + rng.randf_range(0.25, 3.7)
		if state_age > state_duration and state != "fly":
			_choose_next()
	_animate(delta, clock)
	if _landing_pending:
		_commit_supported_landing(clock)
	_update_consumption(delta, clock)
	# Logical calls still reach the existing bird_call/soundscape path. Its
	# Nature mute, volume and playback enable controls retain their authority.
	var variant: int = _senses.call_variant(clock, {"hour": float(ecosystem.hour),
		"wind": float(ecosystem.wind), "rain": float(ecosystem.rain),
		"storm": bool(ecosystem.storm_approaching), "quiet": _quiet,
		"fear": fear, "state": state, "contact": _supported_call_contact(),
		"audio_allowed": not get_tree().paused and _simulation_authority and not _application_paused and not _application_unfocused})
	if variant >= 0:
		ecosystem.call("bird_call", global_position, variant)
	_last_physics_position = global_position

func _supported_call_contact() -> bool:
	if bool(_contact_state.get("contact_valid", false)):
		return true
	# Deliberately assetless original simulations can emit logical calls.
	# Their mode remains logical; no imported-skin or mixer proof is implied.
	return not visuals_enabled and _contact_state.get("mode", "") == "logical" and bool(_contact_state.get("supported", false)) and bool(_contact_state.get("footprint_ready", false))

func _distance_to_goal() -> float:
	return Vector2(global_position.x - goal.x, global_position.z - goal.z).length()

func _probe(at: Transform3D, clock: float, footprint: bool) -> Dictionary:
	var result: Dictionary = contact.probe_support(at, clock, footprint)
	quality_metrics.ground_queries += int(result.get("queries", 0))
	return result

func _support_basis(yaw: float, normal: Vector3) -> Basis:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	# Retain the horizontal azimuth while satisfying the contact tangent.
	# Repeated orthogonal projection would drift an oblique heading downhill.
	forward.y = -(normal.x * forward.x + normal.z * forward.z) / maxf(normal.y, 0.001)
	forward = forward.normalized()
	return Basis(forward.cross(normal).normalized(), normal, -forward).orthonormalized()

func _accepted_heading(basis: Basis) -> float:
	var forward := -basis.z
	return atan2(-forward.x, -forward.z) if Vector2(forward.x, forward.z).length_squared() > 0.000001 else heading

func _ground_motion(delta: float) -> void:
	_ground_pose_held = false
	# A relocated root (for example after receiving a world snapshot) cannot
	# reuse the old bank's cached height even for one tick. Otherwise a high
	# stale target can lift the bird out of probing range and trigger escape.
	if not _needs_pose_rebase and global_position.distance_squared_to(_last_physics_position) > 0.000009:
		contact.invalidate("external_relocation")
		_support.clear()
		_contact_state.clear()
		_feed_surface.clear()
		_missing_support_age = 0.0
		_ground_sweep_timer = 0.0
		_settle_timer = 0.0
		_body_crouch = 0.0
	var clock: float = _clock()
	var offset: Vector3 = goal - global_position
	offset.y = 0.0
	var walking: bool = state != "perch" and offset.length() > 0.009
	var arrived: bool = not walking
	var raw_peck: float = maxf(0.0, sin(clock * 3.5 + float(bird_id) * 1.7))
	_peck_weight = raw_peck * raw_peck if arrived and state in ["forage", "drink"] and skeleton != null else 0.0
	var prior_crouch: float = _body_crouch
	var crouch_target: float = FEED_CROUCH_M * _peck_weight if bool(_support.get("footprint_ready", false)) else 0.0
	var desired_crouch: float = move_toward(prior_crouch, crouch_target, delta * 0.09)
	var wanted: Transform3D = global_transform
	if walking:
		desired_crouch = 0.0
		var speed: float = 0.48 if state in ["alert", "forage", "drink"] else 0.22
		var step: float = minf(speed * delta, offset.length())
		wanted.origin += offset.normalized() * step
		var facing: float = atan2(-offset.x, -offset.z)
		heading = lerp_angle(heading, facing, minf(delta * 5.0, 1.0))
		_ground_phase += step / 0.10 * PI
	else:
		_ground_phase = move_toward(_ground_phase, ceilf(_ground_phase / PI) * PI, delta * 14.0)
		if state == "drink":
			var downhill: Vector3 = _drink_direction
			if downhill.length_squared() > 0.0:
				heading = lerp_angle(heading, atan2(-downhill.x, -downhill.z), minf(delta * 4.0, 1.0))
	wanted.basis = Basis(Vector3.UP, heading)
	_support_timer -= delta
	if walking or not bool(_support.get("footprint_ready", false)) or not bool(_contact_state.get("supported", false)) or _support_timer <= 0.0:
		_support_timer = 0.1
		_support = _probe(wanted, clock, not walking)
	if bool(_support.get("supported", false)):
		_missing_support_age = 0.0
		if _needs_pose_rebase:
			var received_crouch: float = float(_support.root_y) - global_position.y
			if received_crouch >= 0.0 and received_crouch <= 0.014:
				prior_crouch = received_crouch
				_body_crouch = received_crouch
				desired_crouch = move_toward(prior_crouch, crouch_target, delta * 0.09)
			_needs_pose_rebase = false
		var hop: float = sin(_ground_phase) * sin(_ground_phase) * 0.018 if walking else 0.0
		wanted.origin.y = float(_support.root_y) + hop
		wanted.basis = _support_basis(heading, _support.normal)
		# Move the conservative rest envelope before applying a stationary
		# crouch. A feeding bird restores its rest height before takeoff.
		var from: Transform3D = global_transform
		from.origin.y += prior_crouch
		# Split an elevated root's tilt and descent into separate checked
		# steps. Inflating the angular capsule *during* descent can hit an
		# oblique floor early and leave the feet suspended indefinitely.
		# Keep the same sweep, margins, and single-query-set frame budget.
		if not walking and from.origin.y > wanted.origin.y + 0.001:
			var turn := from.basis.get_rotation_quaternion().angle_to(wanted.basis.get_rotation_quaternion())
			if turn > 0.002:
				wanted.origin.y = from.origin.y
				wanted.basis = from.basis.slerp(wanted.basis, minf(1.0, 0.030 / turn))
				desired_crouch = 0.0
		_ground_sweep_timer -= delta
		var changed: bool = from.origin.distance_squared_to(wanted.origin) > 0.00000001 or not from.basis.is_equal_approx(wanted.basis)
		# A skipped unchanged idle check retains the previous checked transform;
		# it never applies a small unqueried move hidden by the change threshold.
		var tested: Dictionary = {"valid": bool(_sweep_state.get("valid", true)),
			"initial_overlap": bool(_sweep_state.get("initial_overlap", false)),
			"rotation_deferred": bool(_sweep_state.get("rotation_deferred", false)), "accepted_transform": from}
		if walking or changed or _ground_sweep_timer <= 0.0:
			_ground_sweep_timer = 0.10
			tested = _flight.sweep(get_world_3d().direct_space_state, from, wanted)
			_sweep_state = tested
			quality_metrics.sweep_queries += int(tested.get("queries", {}).get("total", 0))
		if bool(tested.get("valid", false)) and not bool(tested.get("initial_overlap", false)):
			global_transform = tested.accepted_transform
			_body_crouch = desired_crouch
			global_position.y -= _body_crouch
			heading = _accepted_heading(global_basis)
			var needs_settle: bool = not walking and bool(tested.get("rotation_deferred", false)) and not bool(_contact_state.get("contact_valid", false))
			_settle_timer = _settle_timer + delta if needs_settle else 0.0
			if _settle_timer > 0.25:
				# A conservative angular envelope can touch the floor even when
				# its endpoints fit. Gain real clearance, then turn and settle.
				var settle_point := Vector3(global_position.x, float(_support.root_y), global_position.z)
				_start_flight(settle_point, 0.9, 0.16, state)
				_settle_timer = 0.0
		else:
			# If the virtual standing envelope is obstructed, retain the actual
			# crouched pose too. Otherwise an idle peck could raise its head into
			# the roof while translation correctly remained held.
			_ground_pose_held = true
			if walking:
				goal = global_position
				state_duration = state_age + 0.4
	else:
		_missing_support_age += delta
		_food_contact = false
		_water_contact = false
		if _missing_support_age > 0.12 and (state == "perch" or _body_crouch > 0.0 or not walking):
			var nearby: Vector3 = ecosystem.call("bird_ground_point", global_position + Vector3(0.0, 0.0, -0.7))
			_start_flight(nearby, 1.2, 0.65, "rest")

func _perceive_player(clock: float) -> void:
	_vehicle_timer -= _decision_timer
	if _vehicle_timer <= 0.0:
		_vehicle_timer = 0.6
		_vehicles.clear()
		for candidate: Node in get_tree().get_nodes_in_group("orom_vehicle"):
			if candidate is Node3D and _vehicles.size() < 16:
				_vehicles.append(candidate)
	var observers: Array = []
	if ecosystem.has_method("bird_authority_observers"):
		var supplied: Variant = ecosystem.call("bird_authority_observers")
		if supplied is Array:
			observers = supplied
	var local_player: Node3D = ecosystem.get("player") as Node3D
	# perceive queues its one strongest visible stimulus; the returned value
	# is diagnostic only and must not be enqueued or attenuated a second time.
	_senses.perceive(clock, courage, local_player, _vehicles, observers)

func _choose_next() -> void:
	var next := choose_activity(float(ecosystem.hour), float(ecosystem.wind), int(ecosystem.season))
	if state == "perch" and next != "perch":
		var shore: Vector3 = ecosystem.call("bird_ground_point", Vector3(global_position.x + rng.randf_range(-4.0, 4.0), 0.0, rng.randf_range(2.4, 6.1)))
		_start_flight(shore, rng.randf_range(2.1, 3.5), 1.8, next)
		return
	state = next
	state_age = 0.0
	state_duration = rng.randf_range(4.5, 12.0)
	_feed_surface.clear()
	_bill_adjust = 0.0
	if state == "drink":
		goal = _choose_water_goal(global_position.x + rng.randf_range(-2.0, 2.0))
		if goal.distance_to(global_position) > 2.0:
			_start_flight(goal, clampf(goal.distance_to(global_position) * 0.24, 1.2, 3.7), 1.2, "drink")
	elif state == "perch":
		var landing: Vector3 = ecosystem.call("bird_perch_point", bird_id)
		# Even a nearby marker must establish real support before perching.
		if landing.distance_to(global_position) > 0.045 or not bool(_contact_state.get("contact_valid", false)):
			_start_flight(landing, clampf(landing.distance_to(global_position) * 0.22, 1.3, 5.2), 1.4, "perch")
		else:
			goal = landing
	else:
		goal = ecosystem.call("bird_ground_point", global_position + Vector3(rng.randf_range(-1.5, 1.5), 0.0, rng.randf_range(-1.0, 1.4)))
		if state == "rest":
			goal = global_position
	contact.invalidate("new_activity")

func _water_direction(at: Vector3) -> Vector3:
	# The shared height function is only a direction hint. Actual physics and
	# the water authority below still decide arrival and consumption.
	var dx: float = float(ecosystem.call("ground", at.x + 0.05, at.z)) - float(ecosystem.call("ground", at.x - 0.05, at.z))
	var dz: float = float(ecosystem.call("ground", at.x, at.z + 0.05)) - float(ecosystem.call("ground", at.x, at.z - 0.05))
	var down := Vector3(-dx, 0.0, -dz)
	return down.normalized() if down.is_finite() and down.length_squared() > 0.00000001 else Vector3.FORWARD

func _choose_water_goal(x: float) -> Vector3:
	var coarse: Vector3 = ecosystem.call("bird_water_point", x)
	_drink_direction = _water_direction(coarse)
	var best := coarse
	var best_score := INF
	var near_advance := 0.0
	var far_advance := 0.40
	# Eight bounded real shoreline samples per activity decision, not frame.
	# A deck or an absent bank cannot become drinking support by analytic Y.
	# The immutable neck/bill chain cannot reach13mm below a safe flat stance;
	# target a real6mm dry bank rather than stretch bones or bury the breast.
	for index in 8:
		var advance: float = 0.0 if index == 0 else (far_advance if index == 1 else (near_advance + far_advance) * 0.5)
		var at: Vector3 = coarse + _drink_direction * advance
		var water_y: float = Water.water_height(at.x, at.z)
		if not is_finite(water_y):
			break
		_feeding_ray.from = at + Vector3.UP * 0.15
		_feeding_ray.to = at - Vector3.UP * 0.22
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_feeding_ray)
		quality_metrics.water_goal_queries += 1
		if hit.is_empty():
			if index == 0:
				break
			far_advance = advance
			continue
		var height_above: float = (hit.position as Vector3).y - water_y
		if height_above > 0.006:
			near_advance = advance
			if index == 1:
				far_advance = 0.80
		else:
			far_advance = advance
		if (hit.normal as Vector3).dot(Vector3.UP) < Contact.MIN_NORMAL_UP or height_above < 0.0035 or height_above > 0.009:
			continue
		var score: float = absf(height_above - 0.006)
		if score < best_score:
			best_score = score
			best = hit.position + Vector3.UP * 0.02
	return best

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
	if not landing.is_finite() or not is_finite(duration) or duration <= 0.0 or not is_finite(arc_height) or arc_height < 0.0 or on_landing not in ["forage", "drink", "alert", "rest", "perch"]:
		return
	_landing_state = on_landing
	_flight_requested_target = landing
	_flight_requested_state = on_landing
	_waypoint_active = false
	_landing_pending = false
	_landing_wait = 0.0
	_takeoff_settling = _body_crouch > 0.0001
	_ground_pose_held = false
	_peck_weight = 0.0
	_food_contact = false
	_water_contact = false
	_feed_surface.clear()
	_bill_adjust = 0.0
	_flight_blocked = false
	_blocked_age = 0.0
	_replan_timer = 0.0
	flight_start = global_position
	flight_end = landing
	flight_duration = duration
	flight_elapsed = 0.0
	flight_height = arc_height
	state = "fly"
	state_age = 0.0
	contact.invalidate("takeoff")
	_support.clear()
	_contact_state.clear()

func _redirect_from(at: Vector3, strength: float) -> void:
	if strength <= 0.35 + courage * 0.31 or _replan_timer > 0.0 or not at.is_finite():
		return
	var away := global_position - at
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = -global_basis.z
	var landing: Vector3 = ecosystem.call("bird_ground_point", global_position + away.normalized() * 7.0)
	_start_flight(landing, clampf(global_position.distance_to(landing) * 0.25, 1.6, 3.5), 1.1, "rest")
	_replan_timer = 0.6
	quality_metrics.replans += 1

func _begin_segment(target: Vector3, duration: float, height: float, waypoint: bool) -> void:
	flight_start = global_position
	flight_end = target
	flight_duration = duration
	flight_elapsed = 0.0
	flight_height = height
	_waypoint_active = waypoint
	_landing_pending = false
	_landing_wait = 0.0
	_blocked_age = 0.0
	contact.invalidate("new_flight_segment")
	_support.clear()
	_contact_state.clear()

func _replan_blocked() -> void:
	if _replan_timer > 0.0:
		return
	_replan_timer = 0.55
	_alternate_side *= -1.0
	var toward := _flight_requested_target - global_position
	toward.y = 0.0
	if toward.length_squared() < 0.01:
		toward = -global_basis.z
	toward = toward.normalized()
	var sideways := toward.cross(Vector3.UP) * _alternate_side
	# This is a proposed waypoint, never an unchecked move. Every subsequent
	# segment step still uses the same body/head sweep and accepted transform.
	var waypoint := global_position + sideways * 0.65 + Vector3.UP * 0.55
	_begin_segment(waypoint, 0.75, 0.16, true)
	quality_metrics.replans += 1

func _fly(delta: float) -> void:
	_replan_timer = maxf(0.0, _replan_timer - delta)
	if _needs_pose_rebase:
		# Legacy peers can receive fly during the brief supported stand-up.
		# Recover only a physically measured small crouch; an airborne sample
		# is not snapped to the floor or given a fabricated support state.
		_needs_pose_rebase = false
		_support = _probe(global_transform, _clock(), true)
		if bool(_support.get("supported", false)):
			var received_crouch: float = float(_support.root_y) - global_position.y
			if received_crouch > 0.0001 and received_crouch <= 0.014:
				_body_crouch = received_crouch
				_takeoff_settling = true
	if _landing_pending:
		_landing_wait += delta
		_support = _probe(global_transform, _clock(), true)
		return
	if _takeoff_settling:
		if _flight_blocked and _replan_timer > 0.0:
			return
		# The previous feeding crouch is a supported pose, not an airborne
		# rest-envelope transform. Stand up at the same footprint before flight.
		_support = _probe(global_transform, _clock(), true)
		if bool(_support.get("supported", false)):
			# A valid floor does not establish overhead clearance. Check the
			# intended standing rest envelope before raising the applied crouch.
			# Starting a sweep in the crouched rest envelope would falsely put
			# that conservative capsule below the floor.
			var standing := global_transform
			standing.origin.y = float(_support.root_y)
			var clearance: Dictionary = _flight.sweep(get_world_3d().direct_space_state, standing, standing)
			_sweep_state = clearance
			quality_metrics.sweep_queries += int(clearance.get("queries", {}).get("total", 0))
			if not bool(clearance.get("valid", false)) or bool(clearance.get("initial_overlap", false)):
				_flight_blocked = true
				_replan_timer = maxf(_replan_timer, 0.10)
				quality_metrics.blocked_steps += 1
				return
			_flight_blocked = false
			_body_crouch = move_toward(_body_crouch, 0.0, delta * 0.12)
			global_position.y = float(_support.root_y) - _body_crouch
		else:
			_body_crouch = 0.0
		if _body_crouch > 0.0001:
			return
		_takeoff_settling = false
		flight_start = global_position
		contact.invalidate("standing_takeoff")
	var next_elapsed: float = minf(flight_duration, flight_elapsed + delta)
	var sample: Dictionary = Flight.sample(flight_start, flight_end, next_elapsed, flight_duration, flight_height)
	if not bool(sample.get("valid", false)):
		_flight_blocked = true
		return
	var velocity: Vector3 = sample.velocity
	var horizontal := Vector2(velocity.x, velocity.z).length()
	var wanted_heading := heading
	if horizontal > 0.0001:
		wanted_heading = atan2(-velocity.x, -velocity.z)
	var yaw_step: float = wrapf(wanted_heading - heading, -PI, PI)
	var next_heading: float = lerp_angle(heading, wanted_heading, minf(delta * 8.0, 1.0))
	var progress: float = sample.progress
	var air_weight: float = smoothstep(0.03, 0.20, progress) * (1.0 - smoothstep(0.66, 0.88, progress))
	var pitch: float = clampf(atan2(velocity.y, maxf(horizontal, 0.001)), -0.46, 0.46) * air_weight
	var bank: float = clampf(-yaw_step * 0.45, -0.22, 0.22) * air_weight
	var wanted := Transform3D(Basis.from_euler(Vector3(pitch, next_heading, bank)), sample.position)
	if not _waypoint_active and progress >= 0.64:
		var landing_frame := Transform3D(Basis(Vector3.UP, next_heading), flight_end)
		_support = _probe(landing_frame, _clock(), true)
		if bool(_support.get("supported", false)):
			# Correct the final 20mm legacy marker clearance continuously during
			# approach. The curve's complete first/second endpoint smoothness is
			# retained; no root snap occurs when its clock expires.
			var correction: float = float(_support.root_y) - flight_end.y
			wanted.origin.y += correction * smoothstep(0.64, 0.92, progress)
			if progress > 0.76:
				var landed_basis: Basis = _support_basis(next_heading, _support.normal)
				wanted.basis = wanted.basis.slerp(landed_basis, smoothstep(0.76, 0.92, progress))
	var before := global_transform
	var tested: Dictionary = _flight.sweep(get_world_3d().direct_space_state, before, wanted)
	_sweep_state = tested
	quality_metrics.flight_steps += 1
	quality_metrics.sweep_queries += int(tested.get("queries", {}).get("total", 0))
	_flight_blocked = not bool(tested.get("valid", false)) or bool(tested.get("blocked", true)) or bool(tested.get("initial_overlap", false))
	if bool(tested.get("valid", false)):
		global_transform = tested.accepted_transform
		var fraction: float = float(tested.get("fraction", 0.0))
		# Partial travel advances only the matching fraction of this time step.
		# A held path does not silently reach its destination by wall-clock time.
		flight_elapsed += (next_elapsed - flight_elapsed) * fraction
		heading = _accepted_heading(global_basis)
	_flight_velocity = (global_position - before.origin) / delta
	if _flight_blocked:
		quality_metrics.blocked_steps += 1
		_blocked_age += delta
		if _blocked_age >= 0.35:
			_replan_blocked()
		return
	_blocked_age = 0.0
	if flight_elapsed >= flight_duration - 0.000001:
		if _waypoint_active:
			var distance: float = global_position.distance_to(_flight_requested_target)
			_begin_segment(_flight_requested_target, clampf(distance * 0.24, 1.0, 4.0), 0.65, false)
		else:
			_landing_pending = true
			_landing_wait = 0.0

func _commit_supported_landing(clock: float) -> void:
	if not _landing_pending or state != "fly":
		return
	var actual: Dictionary = contact.contact_snapshot(clock)
	var near_target: bool = Vector2(global_position.x - flight_end.x, global_position.z - flight_end.z).length() <= 0.008
	var root_error: float = absf(global_position.y - float(_support.get("root_y", INF)))
	var real_contact: bool = bool(actual.get("contact_valid", false))
	var logical_contact: bool = actual.get("mode", "") == "logical" and bool(actual.get("supported", false)) and bool(actual.get("footprint_ready", false))
	if near_target and root_error <= 0.003 and (real_contact or logical_contact):
		state = _landing_state
		goal = global_position
		if state == "perch":
			perch_position = global_position
		state_age = 0.0
		state_duration = rng.randf_range(2.5, 5.0)
		_landing_pending = false
		_flight_velocity = Vector3.ZERO
		_contact_state = actual
		quality_metrics.landings += 1
		return
	# Complete footprints need six bounded probe calls; give a stationary
	# approach time to validate them. Missing/removed rails trigger a go-around.
	if _landing_wait > 0.45:
		quality_metrics.landing_rejections += 1
		_replan_blocked()

func _animate(delta: float, clock: float) -> void:
	var authoritative: bool = is_processing() and _simulation_authority
	if not is_processing() and _simulation_authority:
		set_simulation_authority(false)
	# The shared replica adapter calls this method directly. It remains pose
	# presentation only: no goals, clocks, needs, calls, RNG or root movement.
	var presentation_walking := false
	if not authoritative:
		presentation_walking = _replica_has_position and Vector2(global_position.x - _replica_last_position.x, global_position.z - _replica_last_position.z).length() > 0.001
		_replica_last_position = global_position
		_replica_has_position = true
	if skeleton == null:
		_contact_state = contact.contact_snapshot(clock)
		return
	if authoritative and (_ground_pose_held or (_takeoff_settling and _flight_blocked)):
		# Keep the already applied head/body pose while the real standing
		# envelope is obstructed; clearing the floor cannot unfold into a roof.
		_stance = contact.solve_stance(clock)
		_contact_state = contact.contact_snapshot(clock)
		return
	var player_ref: Node3D = ecosystem.get("player") as Node3D if ecosystem != null else null
	var distance := global_position.distance_to(player_ref.global_position) if player_ref != null else 0.0
	_animation_timer += delta
	var active_contact: bool = _landing_pending or _takeoff_settling or state in ["forage", "drink"]
	if distance > 23.0 and not active_contact and state != "fly" and _animation_timer < 0.10:
		return
	var elapsed: float = _animation_timer
	var progress: float = clampf(flight_elapsed / maxf(flight_duration, 0.001), 0.0, 1.0)
	var presentation_crouch := 0.0
	if not authoritative and state == "fly" and progress <= 0.03:
		# A legacy row can contain fly before its host has stood up. Infer a
		# bounded supported presentation pose from real local support, without
		# changing the received root, state, clock or any authority decision.
		_support = _probe(global_transform, clock, true)
		if bool(_support.get("supported", false)):
			var measured_crouch: float = float(_support.root_y) - global_position.y
			if measured_crouch > 0.0001 and measured_crouch <= 0.014:
				presentation_crouch = clampf(measured_crouch / FEED_CROUCH_M, 0.0, 1.0)
	var airborne: bool = state == "fly" and not _takeoff_settling and presentation_crouch <= 0.0
	var flare: float = smoothstep(0.74, 1.0, progress) if airborne and not _waypoint_active else 0.0
	var wing_target: float = (1.0 - flare * 0.70) if airborne else 0.0
	_flight_weight = move_toward(_flight_weight, wing_target, elapsed * 6.0)
	_animation_timer = 0.0
	var cruise: float = smoothstep(0.30, 0.45, progress) * (1.0 - smoothstep(0.56, 0.72, progress))
	var flap_strength: float = lerpf(0.70, 0.22, cruise) * (1.0 - flare * 0.60)
	var wing: float = sin(clock * 31.0 + float(bird_id)) * flap_strength * _flight_weight
	var spread := _flight_weight
	_wing_pose("sparrow L UpperArm", -spread, wing)
	_wing_pose("sparrow R UpperArm", spread, -wing)
	_wing_pose("sparrow L Forearm", spread * 0.55, wing * 0.15)
	_wing_pose("sparrow R Forearm", -spread * 0.55, -wing * 0.15)
	var peck: float = _peck_weight if authoritative else pow(maxf(0.0, sin(clock * 3.5 + float(bird_id) * 1.7)), 2.0)
	if presentation_crouch > 0.0:
		peck = presentation_crouch
	elif state not in ["forage", "drink"] or (not authoritative and presentation_walking):
		peck = 0.0
	var supported_crouch: float = clampf(_body_crouch / FEED_CROUCH_M, 0.0, 1.0) if authoritative else peck
	if state == "drink" and peck > 0.25 and not _feeding_surface_current(clock):
		# Slow ordinary process ticks must not depend on an expired previous
		# frame. One extra bounded intention ray can select the pose; the final
		# posed ray below still independently decides consumption/presentation.
		_feed_surface = _sample_feeding_surface(contact.contact_snapshot(clock).get("bill", {}), clock)
	# Both activities retain the same body/leg clearance. Deeper neck flexion
	# is used only after an actual ray establishes exposed water below the bank.
	var drinking_pose: bool = state == "drink" and bool(_feed_surface.get("water_accessible", false)) and _feeding_surface_current(clock)
	if drinking_pose != _last_drinking_pose:
		_bill_adjust = 0.0
		_last_drinking_pose = drinking_pose
	var neck_lean: float = 1.0 if drinking_pose else 0.65
	_axis_pose("sparrow Spine", Vector3.RIGHT, -0.45 * maxf(peck, supported_crouch))
	_axis_pose("sparrow Neck", Vector3.RIGHT, -neck_lean * peck)
	var head_pitch: float = -(0.28422454 if drinking_pose else 0.5274966) * peck
	var head_yaw: float = sin(clock * 0.9 + float(bird_id)) * 0.16 * (1.0 - peck)
	_head_pose(head_pitch + _bill_adjust * peck, head_yaw)
	_axis_pose("sparrow Mouth", Vector3.RIGHT, -0.05 * peck)
	_axis_pose("sparrow Tail", Vector3.RIGHT, sin(clock * 2.1 + float(bird_id)) * 0.06)
	var leg_fold: float = _flight_weight * (1.0 - smoothstep(0.66, 0.88, progress)) if airborne else 0.0
	for side in ["L", "R"]:
		_axis_pose("sparrow " + side + " Thigh", Vector3.RIGHT, -0.70 * leg_fold)
		_axis_pose("sparrow " + side + " Calf", Vector3.RIGHT, 1.1 * leg_fold)
		_axis_pose("sparrow " + side + " HorseLink", Vector3.RIGHT, 0.0)
		_axis_pose("sparrow " + side + " Foot", Vector3.RIGHT, 0.0)
	if airborne and not _landing_pending:
		_contact_state = {"mode": _contact_mode, "calibrated": _contact_mode == "skin",
			"supported": false, "footprint_ready": false, "contact_valid": false,
			"reason": "airborne", "bill": {"valid": false}}
		return
	var hopping: bool = not airborne and authoritative and _distance_to_goal() > 0.009 and sin(_ground_phase) * sin(_ground_phase) * 0.018 > 0.002
	if not authoritative and not airborne:
		_support = _probe(global_transform, clock, true)
	if (not airborne or _landing_pending) and not hopping:
		_stance = contact.solve_stance(clock)
	_contact_state = contact.contact_snapshot(clock)
	if peck > 0.25 and bool(_contact_state.get("contact_valid", false)):
		_adjust_bill_pose(clock, head_pitch, head_yaw, peck, elapsed)
	if not authoritative:
		# Replica presentation can sense the actual exposed water at its bill.
		# It does not credit needs, change goals, emit calls or move the root.
		# The current final pose supplies the one ray used on the next tick.
		if state == "drink" and peck > 0.25 and bool(_contact_state.get("contact_valid", false)):
			_feed_surface = _sample_feeding_surface(_contact_state.get("bill", {}), clock)
			if not bool(_feed_surface.get("water_accessible", false)):
				_apply_dry_bill_pose(clock, peck)
		else:
			_feed_surface.clear()

func _head_pose(pitch: float, yaw: float) -> void:
	var name := "sparrow Head"
	if not _bones.has(name):
		return
	var frame: Basis = _bone_frames[name]
	var right: Vector3 = (frame.inverse() * Vector3.RIGHT).normalized()
	var up: Vector3 = (frame.inverse() * Vector3.UP).normalized()
	skeleton.set_bone_pose_rotation(int(_bones[name]), _base_rotations[name] * Quaternion(up, yaw) * Quaternion(right, pitch))

func _bill_clearance(bill: Dictionary, surface: Dictionary) -> float:
	var normal: Vector3 = surface.get("normal", Vector3.UP)
	var point: Vector3 = surface.get("position", Vector3.ZERO)
	if state == "drink" and bool(surface.get("water_accessible", false)):
		return (bill.upper as Vector3).y - float(surface.water_y) - 0.001
	var lower := minf(((bill.upper as Vector3) - point).dot(normal), ((bill.lower as Vector3) - point).dot(normal))
	return minf(lower, ((bill.underside as Vector3) - point).dot(normal)) - 0.0005

func _adjust_bill_pose(clock: float, base_pitch: float, yaw: float, peck: float, elapsed: float) -> void:
	if not _feeding_surface_current(clock):
		return
	var bill: Dictionary = _contact_state.get("bill", {})
	if not bool(bill.get("valid", false)):
		return
	var point: Vector3 = bill.upper
	var probed: Vector3 = _feed_surface.get("cast_position", point)
	if Vector2(point.x - probed.x, point.z - probed.z).length() > 0.035:
		return
	var error: float = _bill_clearance(bill, _feed_surface)
	var current: float = base_pitch + _bill_adjust * peck
	_head_pose(current + 0.01, yaw)
	var shifted: Dictionary = contact.contact_snapshot(clock).bill
	var derivative: float = (_bill_clearance(shifted, _feed_surface) - error) / 0.01
	if is_finite(derivative) and absf(derivative) > 0.002:
		var step: float = clampf(-error / derivative, -elapsed * 7.0, elapsed * 7.0)
		_bill_adjust = clampf(_bill_adjust + step / maxf(peck, 0.25), -0.95, 0.75)
	_head_pose(base_pitch + _bill_adjust * peck, yaw)
	_contact_state = contact.contact_snapshot(clock)

func _feeding_surface_current(clock: float) -> bool:
	var age: float = clock - float(_feed_surface.get("clock", -INF))
	var at: Vector3 = _feed_surface.get("bird_position", Vector3.INF)
	return not _feed_surface.is_empty() and _feed_surface.get("activity", "") == state and age >= 0.0 and age <= 0.10 and at.is_finite() and Vector2(at.x - global_position.x, at.z - global_position.z).length() <= 0.003 and absf(at.y - global_position.y) <= 0.014

func _sample_feeding_surface(bill: Dictionary, clock: float) -> Dictionary:
	if not bool(bill.get("valid", false)):
		return {}
	var tip: Vector3 = bill.upper
	_feeding_ray.from = tip + Vector3.UP * 0.07
	_feeding_ray.to = tip - Vector3.UP * 0.24
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_feeding_ray)
	quality_metrics.water_queries += 1
	if hit.is_empty():
		return {}
	var water_y: float = Water.water_height(tip.x, tip.z)
	var exposed: bool = is_finite(water_y) and (hit.position as Vector3).y <= water_y - 0.0005
	return {"clock": clock, "cast_position": tip, "bird_position": global_position,
		"activity": state, "position": hit.position, "normal": hit.normal,
		"collider_id": int(hit.collider_id), "water_y": water_y, "water_accessible": exposed}

func _apply_dry_bill_pose(clock: float, peck: float) -> void:
	_bill_adjust = 0.0
	_last_drinking_pose = false
	_axis_pose("sparrow Neck", Vector3.RIGHT, -0.65 * peck)
	_head_pose(-0.5274966 * peck, sin(clock * 0.9 + float(bird_id)) * 0.16 * (1.0 - peck))
	_contact_state = contact.contact_snapshot(clock)

func _update_consumption(delta: float, clock: float) -> void:
	_food_contact = false
	_water_contact = false
	if _ground_pose_held or state not in ["forage", "drink"] or _distance_to_goal() > 0.009 or _peck_weight < 0.25 or not bool(_contact_state.get("contact_valid", false)):
		return
	var bill: Dictionary = _contact_state.get("bill", {})
	if not bool(bill.get("valid", false)):
		return
	_feed_surface = _sample_feeding_surface(bill, clock)
	if _feed_surface.is_empty():
		return
	var water_y: float = float(_feed_surface.water_y)
	var exposed: bool = bool(_feed_surface.water_accessible)
	var clearance: float = _bill_clearance(bill, _feed_surface)
	if not exposed and (state == "drink" or clearance < -0.001):
		# A newly covered water surface must not retain yesterday's deeper pose.
		# Revert to the source-checked dry peck before the frame is drawn; the
		# feet do not change because Neck/Head are not their ancestors.
		_apply_dry_bill_pose(clock, _peck_weight)
		# The pose changed the bill's X/Z after the ray. Defer all consumption
		# until the next ordinary frame supplies a fresh final-pose ray.
		return
	var cycle: int = int(floor((clock * 3.5 + float(bird_id) * 1.7) / TAU))
	if state == "drink":
		# Water under a bridge/deck is still water, but an intervening solid
		# surface cannot be consumed through it. Both feet already have skin
		# contact; these are actual posed bill vertices, not animated targets.
		var lower: Vector3 = bill.lower
		var underside: Vector3 = bill.underside
		_water_contact = exposed and absf(clearance) <= 0.003 and lower.y >= water_y - 0.012 and underside.y >= water_y - 0.012
		if _water_contact:
			quality_metrics.drink_seconds += delta
			if cycle != _last_water_cycle:
				_last_water_cycle = cycle
				thirst = maxf(0.0, thirst - 0.055)
				quality_metrics.water_sips += 1
	else:
		_food_contact = not exposed and absf(clearance) <= 0.0025
		if _food_contact:
			quality_metrics.food_seconds += delta
			# A grain is a contact event, not time spent with the bill in air.
			# One credit per peck also makes the result independent of render FPS.
			if cycle != _last_food_cycle:
				_last_food_cycle = cycle
				hunger = maxf(0.0, hunger - 0.035)
				quality_metrics.food_bites += 1

func quality_snapshot() -> Dictionary:
	return {"state": state, "authority": _simulation_authority, "position": global_position,
		"goal": goal, "flight_elapsed": flight_elapsed, "flight_duration": flight_duration,
		"requested_target": _flight_requested_target, "waypoint": _waypoint_active,
		"landing_pending": _landing_pending, "takeoff_settling": _takeoff_settling,
		"ground_pose_held": _ground_pose_held,
		"flight_blocked": _flight_blocked, "flight_velocity": _flight_velocity,
		"sweep": _sweep_state.duplicate(true), "support": _support.duplicate(true),
		"stance": _stance.duplicate(true), "contact": _contact_state.duplicate(true),
		"crouch_m": _body_crouch, "peck_weight": _peck_weight,
		"food_contact": _food_contact, "water_contact": _water_contact,
		"feeding_surface": _feed_surface.duplicate(true), "metrics": quality_metrics.duplicate(true)}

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
