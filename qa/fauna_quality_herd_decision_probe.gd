extends RefCounted
## QA-only component inputs, not a driving, collision or gameplay fixture.
## Three synchronous production-planner calls isolate two exposure branches.
## No simulation frame, actor update, asset, random input or physics query is
## used. The caller runs this before constructing its ordinary SUV worlds.

const Fauna = preload("res://game/rural_fauna.gd")
const Navigation = preload("res://game/fauna_quality_navigation.gd")
const IDS: Array[String] = ["pasture_01", "pasture_02", "pasture_03", "pasture_04"]
const FOCUS := Vector3(365.0, 0.0, 1380.0)
const WALK := Vector3(0.85, 0.0, 0.0)
const HORIZON := 2.8

class ComponentVehicle extends RigidBody3D:
	var network_authority := true
	var doors: Array[Node3D] = []
	func movement_speed() -> float:
		return linear_velocity.length()


static func _check(result: Dictionary, label: String, passed: bool, detail: Variant = null) -> void:
	result.checks.append({"test": "synthetic planner: " + label, "passed": passed, "detail": detail})


static func _remember(references: Array[WeakRef], node: Node) -> void:
	var reference: WeakRef = weakref(node)
	references.append(reference)


static func _manager(owner: Node, references: Array[WeakRef]) -> Fauna:
	var manager: Fauna = Fauna.new()
	manager.process_mode = Node.PROCESS_MODE_DISABLED
	manager.visuals_enabled = false
	owner.add_child(manager)
	_remember(references, manager)
	# Do not call setup(): this component needs neither audio nor resident goats.
	return manager


static func _state(manager: Fauna, paired: bool) -> Dictionary:
	var state: Dictionary = manager.default_state()
	state.clock = 10.0
	var positions: Array[Vector3] = [FOCUS, Vector3(377, 0, 1388),
		Vector3(381, 0, 1392), Vector3(385, 0, 1396)]
	if paired:
		positions[0] = FOCUS + Vector3(1.50, 0, 0)
		positions[1] = FOCUS
	for index in 4:
		var row: Dictionary = state.goats[index]
		row.position = manager.ground(positions[index])
		row.goal = row.position
		row.velocity = Vector3.ZERO
		row.state = "rest"
		row.yaw = -PI * 0.5
		row.until = 100.0
		row.arrived = true
	var focus: Dictionary = state.goats[1 if paired else 0]
	focus.goal = manager.ground(focus.position + Vector3(6, 0, 0))
	focus.velocity = WALK if paired else Vector3.ZERO
	focus.state = "walk"
	focus.arrived = false
	if paired:
		var leader: Dictionary = state.goats[0]
		leader.goal = manager.ground(leader.position + Vector3(0.30, 0, 0))
		leader.velocity = WALK
		leader.state = "walk"
		leader.arrived = false
	return state


static func _install(manager: Fauna, state: Dictionary) -> void:
	manager.records = state.goats.duplicate(true)
	manager.clock = float(state.clock)


static func _vehicle(manager: Fauna, car: ComponentVehicle) -> Dictionary:
	var vehicle: Dictionary = manager._vehicle_bounds(car)
	if vehicle.is_empty():
		return vehicle
	var reference: WeakRef = weakref(car)
	vehicle.merge({"body": reference, "velocity": Navigation.horizontal(car.linear_velocity),
		"vertical_velocity": car.linear_velocity.y, "distance": 5.0, "clock": manager.clock})
	return vehicle


static func _time(value: float) -> Dictionary:
	return {"finite": is_finite(value), "seconds": value if is_finite(value) else null}


static func _exposure(manager: Fauna, row: Dictionary, vehicle: Dictionary) -> Dictionary:
	var target: Vector3 = manager._travel_target(row)
	var desired: Vector3 = manager._base_velocity(row, target)
	var current: Vector3 = row.velocity
	var desired_time: float = manager._vehicle_time(row, row.position, desired, vehicle,
		manager._route_stop_time(row, target, desired))
	var current_time: float = manager._vehicle_time(row, row.position, current, vehicle, HORIZON)
	var stopped_time: float = manager._vehicle_time(row, row.position, Vector3.ZERO, vehicle, HORIZON)
	# For this declared axis-aligned input the reviewed production projection is
	# centred +0.22m X, half-width 0.98m X and 0.32m Z. The observed box bounds
	# supply the other slab extents. This scalar witness also excludes a case in
	# which desired-safe merely means the vehicle never reaches the goat.
	var half: Vector2 = vehicle.half
	var lateral_exit: float = (0.98 + half.x - 0.22) / WALK.x
	var stationary_entry: float = (5.0 - (0.32 + half.y)) / 2.0
	return {"desired_velocity": desired, "current_velocity": current,
		"desired": _time(desired_time), "current": _time(current_time), "stationary": _time(stopped_time),
		"lateral_slab_exit_seconds": lateral_exit, "stationary_slab_entry_seconds": stationary_entry,
		"analytic_nonvacuous": lateral_exit > 0.0 and lateral_exit < stationary_entry and stationary_entry < HORIZON
			and is_finite(stopped_time) and absf(stopped_time - stationary_entry) < 0.00001}


static func _unchanged(before: Dictionary, after: Dictionary) -> bool:
	if before.version != 1 or after.version != 1 or before.clock != after.clock or before.goats.size() != 4 or after.goats.size() != 4:
		return false
	for index in 4:
		var original: Dictionary = before.goats[index]
		var actual: Dictionary = after.goats[index]
		var old_keys: Array = original.keys()
		var new_keys: Array = actual.keys()
		old_keys.sort()
		new_keys.sort()
		if old_keys != new_keys or actual.id != IDS[index] or actual.index != index:
			return false
		for key: Variant in old_keys:
			# Planning may revoke arrival while a temporary hazard intent is active.
			if key != "arrived" and original[key] != actual[key]:
				return false
	return true


static func _response(manager: Fauna, row: Dictionary) -> Dictionary:
	var intent: Dictionary = manager._motion_intents.get(row.id, {}).duplicate(true)
	var velocity: Vector3 = manager._intent_velocity(row)
	var target: Vector3 = intent.get("target", Vector3.INF)
	var contact: float = manager._all_vehicle_time(row, target, velocity) if target.is_finite() else INF
	var speed: float = float(intent.get("speed", 0.0))
	var until: float = float(intent.get("until", 0.0))
	var safe: bool = intent.get("kind", "") == "vehicle_yield" and target.is_finite() and velocity.is_finite()
	safe = safe and velocity.length() > 0.05 and speed > 0.0 and speed <= 2.2
	safe = safe and until > manager.clock and until <= manager.clock + 2.4 and not is_finite(contact)
	return {"passed": safe, "intent": intent, "selected_velocity": velocity, "selected_exposure": _time(contact)}


static func run(parent: Node) -> Dictionary:
	var started_usec: int = Time.get_ticks_usec()
	var physics_start: int = Engine.get_physics_frames()
	var process_start: int = Engine.get_process_frames()
	var result: Dictionary = {"passed": false, "checks": [], "cases": [], "synthetic_inputs": true,
		"scope": "Production planner component decisions only; no physical driving, integration, collision, audio or gameplay acceptance",
		"planner_calls": 0, "direct_probe_physics_queries": 0, "physics_query_count_measured": false, "owned_nodes_released": false}
	var parent_valid: bool = is_instance_valid(parent) and parent.is_inside_tree()
	_check(result, "component parent is live", parent_valid)
	if not parent_valid:
		result.wall_usec = Time.get_ticks_usec() - started_usec
		result.physics_frames_elapsed = Engine.get_physics_frames() - physics_start
		result.process_frames_elapsed = Engine.get_process_frames() - process_start
		return result
	var references: Array[WeakRef] = []
	var owner := Node3D.new()
	owner.name = "HerdDecisionProbeComponent"
	owner.process_mode = Node.PROCESS_MODE_DISABLED
	parent.add_child(owner)
	_remember(references, owner)
	var first: Fauna = _manager(owner, references)
	var state_a: Dictionary = _state(first, false)
	_install(first, state_a)
	var car := ComponentVehicle.new()
	car.process_mode = Node.PROCESS_MODE_DISABLED
	car.gravity_scale = 0.0
	car.collision_layer = 16
	car.collision_mask = 0
	car.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	car.center_of_mass = Vector3.ZERO
	car.position = first.ground(FOCUS) + Vector3(0, 0.5, 5.0)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.0, 1.2)
	collision.shape = box
	car.add_child(collision)
	owner.add_child(car)
	_remember(references, car)
	_remember(references, collision)
	car.linear_velocity = Vector3(0, 0, -2)
	car.angular_velocity = Vector3.ZERO
	var vehicle: Dictionary = _vehicle(first, car)
	var shape_ready: bool = not vehicle.is_empty() and int(vehicle.get("shape_count", 0)) == 1 and int(vehicle.get("panel_bodies", -1)) == 0
	_check(result, "one actual owned box supplies the finite synthetic vehicle bound", shape_ready,
		{"declared_box_size": box.size, "linear_velocity": car.linear_velocity, "angular_velocity": car.angular_velocity,
			"shape_count": vehicle.get("shape_count", 0), "half": vehicle.get("half", null)})
	if shape_ready:
		first._moving_vehicles.append(vehicle)
		var row_a: Dictionary = first.records[0]
		var exposure_a: Dictionary = _exposure(first, row_a, vehicle)
		_check(result, "A desired walking route is safe but measured zero motion is exposed",
			first.valid_state(state_a) and bool(exposure_a.analytic_nonvacuous) and not bool(exposure_a.desired.finite)
			and bool(exposure_a.current.finite) and (exposure_a.current_velocity as Vector3).is_zero_approx(), exposure_a)
		var before_a: Dictionary = first.capture_state()
		first._plan_herd_motion()
		result.planner_calls += 1
		var response_a: Dictionary = _response(first, row_a)
		var after_a: Dictionary = first.capture_state()
		_check(result, "A production planner selects a bounded safe vehicle escape", bool(response_a.passed), response_a)
		_check(result, "A keeps all four v1 rows and durable fields unchanged", _unchanged(before_a, after_a) and first.valid_state(after_a))
		result.cases.append({"case": "A_actual_stopped", "exposure": exposure_a, "response": response_a, "before": before_a, "after": after_a})

		var pair_only: Fauna = _manager(owner, references)
		var state_b: Dictionary = _state(pair_only, true)
		_install(pair_only, state_b)
		var before_pair: Dictionary = pair_only.capture_state()
		# The vehicle-free control proves that the ordinary pair planner itself
		# produces the wait; no waiting intent, private deadline or flag is forced.
		pair_only._plan_herd_motion()
		result.planner_calls += 1
		var pair_row: Dictionary = pair_only.records[1]
		var pair_intent: Dictionary = pair_only._motion_intents.get(pair_row.id, {}).duplicate(true)
		var pair_velocity: Vector3 = pair_only._intent_velocity(pair_row)
		var wait_contact: float = pair_only._vehicle_time(pair_row, pair_row.position, pair_velocity, vehicle, HORIZON)
		var pair_proof: Dictionary = {"intent": pair_intent, "velocity": pair_velocity, "exposure": _time(wait_contact)}
		_check(result, "B ordinary pair decision creates a stationary exposed herd wait",
			pair_intent.get("kind", "") == "herd_wait" and pair_velocity.is_zero_approx() and is_finite(wait_contact)
			and wait_contact > 0.0 and wait_contact < HORIZON, pair_proof)
		_check(result, "B vehicle-free control preserves its four durable rows", _unchanged(before_pair, pair_only.capture_state()))

		var final_pair: Fauna = _manager(owner, references)
		_install(final_pair, state_b)
		var final_vehicle: Dictionary = _vehicle(final_pair, car)
		final_pair._moving_vehicles.append(final_vehicle)
		var row_b: Dictionary = final_pair.records[1]
		var exposure_b: Dictionary = _exposure(final_pair, row_b, final_vehicle)
		_check(result, "B desired and measured routes are initially safe while stopping is exposed",
			final_pair.valid_state(state_b) and bool(exposure_b.analytic_nonvacuous) and not bool(exposure_b.desired.finite)
			and not bool(exposure_b.current.finite) and bool(exposure_b.stationary.finite)
			and (exposure_b.current_velocity as Vector3).is_equal_approx(WALK), exposure_b)
		var before_b: Dictionary = final_pair.capture_state()
		final_pair._plan_herd_motion()
		result.planner_calls += 1
		var response_b: Dictionary = _response(final_pair, row_b)
		var after_b: Dictionary = final_pair.capture_state()
		_check(result, "B final production decision replaces the unsafe wait with a bounded safe vehicle escape", bool(response_b.passed), response_b)
		_check(result, "B keeps all four v1 rows and durable fields unchanged", _unchanged(before_b, after_b) and final_pair.valid_state(after_b))
		result.cases.append({"case": "B_final_pair_wait", "exposure": exposure_b, "vehicle_free_pair": pair_proof,
			"response": response_b, "before": before_b, "after": after_b})
	owner.free()
	var released := true
	for reference: WeakRef in references:
		released = released and reference.get_ref() == null
	result.owned_nodes_released = released
	result.physics_frames_elapsed = Engine.get_physics_frames() - physics_start
	result.process_frames_elapsed = Engine.get_process_frames() - process_start
	_check(result, "all owned nodes are removed with dead weak references", released, {"nodes": references.size()})
	_check(result, "component consumes no simulation frame and exactly three bounded planner calls",
		int(result.physics_frames_elapsed) == 0 and int(result.process_frames_elapsed) == 0 and int(result.planner_calls) == 3,
		{"physics_frames_elapsed": result.physics_frames_elapsed, "process_frames_elapsed": result.process_frames_elapsed, "planner_calls": result.planner_calls})
	var passed := true
	for check: Dictionary in result.checks:
		passed = passed and bool(check.passed)
	result.passed = passed
	result.wall_usec = Time.get_ticks_usec() - started_usec
	return result
