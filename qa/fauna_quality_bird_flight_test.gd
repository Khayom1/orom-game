extends SceneTree
## Public helper contract on genuine native solids, not a replay of bird AI.
## The small driver consumes ordinary physics delta and accepted transforms;
## it holds elapsed time on an obstructed sample. No existing gate or deadline
## is changed. This proves neither animated feather clearance nor LAN behavior.
const Flight = preload("res://game/fauna_quality_bird_flight.gd")
const Writer = preload("res://qa/fauna_quality_json.gd")

class Driver:
	extends Node3D
	const Helper = preload("res://game/fauna_quality_bird_flight.gd")
	var flight: RefCounted = Helper.new()
	var start: Vector3
	var finish: Vector3
	var duration: float = 0.8
	var height: float = 0.2
	var elapsed: float = 0.0
	var active: bool = false
	var arrived: bool = false
	var maximum_step: float = 0.0
	var last: Dictionary = {}
	var history: Array[Dictionary] = []
	func _physics_process(delta: float) -> void:
		if not active: return
		var next_elapsed: float = minf(duration, elapsed + delta)
		var curve: Dictionary = Helper.sample(start, finish, next_elapsed, duration, height)
		var previous: Vector3 = global_position
		last = flight.sweep(get_world_3d().direct_space_state, global_transform, Transform3D(global_basis, curve.position))
		if last.valid:
			global_transform = last.accepted_transform
			if not last.blocked and float(last.fraction) == 1.0: elapsed = next_elapsed
		maximum_step = maxf(maximum_step, previous.distance_to(global_position))
		history.append({"physics_frame": Engine.get_physics_frames(), "delta": delta, "elapsed": elapsed,
			"wanted_elapsed": next_elapsed, "position": global_position, "curve": curve, "sweep": last.duplicate(true)})
		arrived = elapsed >= duration and global_position.distance_to(finish) < 0.00001
		if arrived: active = false

var world: Node3D
var flight: RefCounted = Flight.new()
var checks: Array[Dictionary] = []
var observations: Array[Dictionary] = []
var query_bounds: bool = true
var run_tag: String = ""

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks.append({"test": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))

func settle(count: int = 2) -> void:
	for i in count: await physics_frame

func box(at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var collision: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size; collision.shape = shape
	body.add_child(collision); world.add_child(body); body.position = at
	return body

func record(label: String, value: Dictionary) -> void:
	var queries: Dictionary = value.queries
	query_bounds = query_bounds and int(queries.cast_motion) <= 2 and int(queries.overlap) <= 4 and int(queries.contact) <= 1
	query_bounds = query_bounds and int(queries.total) == int(queries.cast_motion) + int(queries.overlap) + int(queries.contact) and int(queries.total) <= 7
	var copy: Dictionary = value.duplicate(true)
	var transform: Transform3D = value.accepted_transform
	copy.accepted_transform = {"origin": transform.origin, "basis": [transform.basis.x, transform.basis.y, transform.basis.z]}
	observations.append({"label": label, "physics_frame": Engine.get_physics_frames(), "result": copy})

func _analytic_checks() -> void:
	var starts: Array[Vector3] = [Vector3(1.0, 0.02, 2.0), Vector3.ZERO, Vector3(-2.0, 1.0, 3.0)]
	var finishes: Array[Vector3] = [Vector3(-3.0, 0.99, -1.0), Vector3(0.0, 0.4, 0.0), Vector3(2.0, 0.02, -3.0)]
	var durations: Array[float] = [1.2, 2.4, 5.2]
	var heights: Array[float] = [1.2, 2.7, 1.4]
	var endpoints: bool = true
	var continuity: bool = true
	var derivatives: bool = true
	var midpoint: bool = true
	var maximum_velocity_error: float = 0.0
	var maximum_acceleration_error: float = 0.0
	for i in 3:
		var start: Vector3 = starts[i]; var finish: Vector3 = finishes[i]
		var duration: float = durations[i]; var height: float = heights[i]
		for elapsed: float in [-0.1, 0.0, duration, duration + 0.1]:
			var point: Dictionary = Flight.sample(start, finish, elapsed, duration, height)
			endpoints = endpoints and point.valid and point.position == (start if elapsed <= 0.0 else finish) and point.velocity == Vector3.ZERO and point.acceleration == Vector3.ZERO
		for end: bool in [false, true]:
			var outer: Dictionary = Flight.sample(start, finish, duration * (0.998 if end else 0.002), duration, height)
			var inner: Dictionary = Flight.sample(start, finish, duration * (0.999 if end else 0.001), duration, height)
			continuity = continuity and (inner.velocity as Vector3).length() < (outer.velocity as Vector3).length() * 0.3 and (inner.acceleration as Vector3).length() < (outer.acceleration as Vector3).length() * 0.65
		var middle: Dictionary = Flight.sample(start, finish, duration * 0.5, duration, height)
		midpoint = midpoint and middle.valid and (middle.position as Vector3).distance_to(start.lerp(finish, 0.5) + Vector3.UP * height) < 0.00001
		# Independent finite differences of positions check the reported analytic
		# derivatives. The step is large enough to avoid float32 cancellation.
		var h: float = duration * 0.01
		for u: float in [0.2, 0.4, 0.7, 0.9]:
			var left: Dictionary = Flight.sample(start, finish, duration * u - h, duration, height)
			var center: Dictionary = Flight.sample(start, finish, duration * u, duration, height)
			var right: Dictionary = Flight.sample(start, finish, duration * u + h, duration, height)
			var numerical_velocity: Vector3 = ((right.position as Vector3) - (left.position as Vector3)) / (2.0 * h)
			var numerical_acceleration: Vector3 = ((right.position as Vector3) - 2.0 * (center.position as Vector3) + (left.position as Vector3)) / (h * h)
			var velocity_error: float = numerical_velocity.distance_to(center.velocity)
			var acceleration_error: float = numerical_acceleration.distance_to(center.acceleration)
			maximum_velocity_error = maxf(maximum_velocity_error, velocity_error)
			maximum_acceleration_error = maxf(maximum_acceleration_error, acceleration_error)
			derivatives = derivatives and velocity_error < 0.02 * (1.0 + (center.velocity as Vector3).length()) and acceleration_error < 0.02 * (1.0 + (center.acceleration as Vector3).length())
	check("clamped curve endpoints have exact position and zero velocity and acceleration", endpoints)
	check("takeoff and landing derivatives continuously approach zero", continuity)
	check("the curve reaches the requested midpoint height", midpoint)
	check("analytic motion derivatives agree with finite differences of positions", derivatives, {"maximum_velocity_error_m_s": maximum_velocity_error, "maximum_acceleration_error_m_s2": maximum_acceleration_error})
	var invalid: Array[Dictionary] = [Flight.sample(Vector3(NAN, 0.0, 0.0), Vector3.ZERO, 0.1, 1.0, 1.0), Flight.sample(Vector3.ZERO, Vector3.ZERO, NAN, 1.0, 1.0), Flight.sample(Vector3.ZERO, Vector3.ZERO, 0.1, 0.0, 1.0), Flight.sample(Vector3.ZERO, Vector3.ZERO, 0.1, 1.0, -1.0)]
	var rejected: bool = true
	for value: Dictionary in invalid:
		rejected = rejected and not value.valid and (value.position as Vector3).is_finite() and value.velocity == Vector3.ZERO and value.acceleration == Vector3.ZERO
	check("invalid curve inputs return a finite rejected result", rejected)

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="): run_tag = argument.get_slice("=", 1)
	for i in run_tag.length():
		var code: int = run_tag.unicode_at(i)
		if not ((code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code in [45, 95]):
			push_error("Bird flight QA run tag requires letters, digits, hyphen or underscore"); quit(2); return
	_analytic_checks()
	world = Node3D.new(); root.add_child(world)
	box(Vector3(0.0, -0.1, 0.0), Vector3(12.0, 0.2, 12.0), 1)
	await settle()
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var ground: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.02, 2.0))
	var yaw_goal: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5), ground.origin)
	var yaw: Dictionary = flight.sweep(space, ground, yaw_goal)
	record("stationary_ground_yaw", yaw)
	check("a stationary upright bird safely yaws above the real floor", yaw.valid and not yaw.blocked and not yaw.rotation_deferred and yaw.rotation_envelope == "yaw_box" and yaw.position == ground.origin and (yaw.accepted_transform as Transform3D).basis.is_equal_approx(yaw_goal.basis) and int(yaw.queries.cast_motion) == 0, yaw)
	var pitched: Transform3D = Transform3D(Basis(Vector3.RIGHT, 0.3), ground.origin + Vector3.UP * 0.1)
	var pitch: Dictionary = flight.sweep(space, ground, pitched)
	record("floor_rotation_deferral_with_clear_lift", pitch)
	check("a conservative pitch-floor overlap holds rotation but permits checked lift", pitch.valid and not pitch.blocked and pitch.rotation_deferred and (pitch.accepted_transform as Transform3D).basis == ground.basis and (pitch.position as Vector3).distance_to(pitched.origin) < 0.00001 and int(pitch.queries.cast_motion) == 2, pitch)
	var from: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.5))
	var wanted: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, -0.5))
	var barrier: StaticBody3D = box(Vector3(0.0, 0.3, 0.0), Vector3(0.5, 0.6, 0.02), 1)
	var all_layers: bool = true
	var hit: Dictionary = {}
	for layer: int in [1, 2, 4, 8, 16]:
		barrier.collision_layer = layer; await settle()
		hit = flight.sweep(space, from, wanted); record("thin_wall_layer_%d" % layer, hit)
		all_layers = all_layers and hit.valid and hit.blocked and not hit.initial_overlap and float(hit.fraction) > 0.0 and float(hit.fraction) < 0.8 and hit.blocker_known and int(hit.blocker.collider_id) == barrier.get_instance_id() and int(hit.queries.cast_motion) == 2
	check("capsule sweeps stop before a thin actual solid on every required layer", all_layers)
	var overlapping: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0))
	var overlap: Dictionary = flight.sweep(space, overlapping, wanted); record("true_initial_overlap", overlap)
	check("initial solid overlap holds the transform instead of escaping through cast_motion", overlap.valid and overlap.blocked and overlap.initial_overlap and overlap.accepted_transform == overlapping and overlap.fraction == 0.0 and int(overlap.queries.cast_motion) == 0 and int(overlap.blocker.collider_id) == barrier.get_instance_id(), overlap)
	var excluded: Array[RID] = [barrier.get_rid()]
	var exclusion: Dictionary = flight.sweep(space, from, wanted, excluded); record("explicit_rid_exclusion", exclusion)
	check("an explicit native RID exclusion is respected without altering the mask", exclusion.valid and not exclusion.blocked and exclusion.fraction == 1.0 and exclusion.collision_mask == 31)
	barrier.collision_layer = 64; await settle()
	var outside_mask: Dictionary = flight.sweep(space, from, wanted); record("layer_64_outside_mask", outside_mask)
	check("the body query excludes unrelated layers", outside_mask.valid and not outside_mask.blocked and outside_mask.fraction == 1.0)
	barrier.queue_free(); await settle()
	var side: StaticBody3D = box(Vector3(0.04, 0.3, 0.0), Vector3(0.02, 0.6, 0.02), 8)
	await settle()
	var volume: Dictionary = flight.sweep(space, from, wanted); record("off_axis_shape_hit", volume)
	check("an off-axis obstacle is caught by body volume although the root line misses", volume.valid and volume.blocked and volume.blocker_known and int(volume.blocker.collider_id) == side.get_instance_id(), volume)
	side.queue_free(); await settle()
	# Endpoints of this turn are genuinely clear. The intermediate tail/body
	# crosses a real small post, so an endpoint-only angular test would fail.
	var turning: Transform3D = Transform3D(Basis.IDENTITY, Vector3(2.0, 0.5, 2.0))
	var turning_end: Transform3D = Transform3D(Basis(Vector3.UP, PI), turning.origin)
	var turning_mid: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5), turning.origin)
	var post: StaticBody3D = box(Vector3(2.135, 0.55, 2.0), Vector3(0.02, 0.04, 0.02), 16)
	await settle()
	var start_clear: Dictionary = flight.sweep(space, turning, turning); record("turn_start", start_clear)
	var end_clear: Dictionary = flight.sweep(space, turning_end, turning_end); record("turn_end", end_clear)
	var middle_hit: Dictionary = flight.sweep(space, turning_mid, turning_mid); record("turn_actual_middle_overlap", middle_hit)
	var turn: Dictionary = flight.sweep(space, turning, turning_end); record("full_turn_envelope", turn)
	check("the angular envelope catches a real intermediate obstacle between clear endpoints", not start_clear.blocked and not end_clear.blocked and middle_hit.initial_overlap and turn.valid and turn.rotation_deferred and turn.accepted_transform == turning, turn)
	post.queue_free(); await settle()
	# One disclosed real obstacle removal. The driver, goal and flight curve
	# are unchanged after launch; ordinary physics callbacks own every step.
	barrier = box(Vector3(0.0, 0.3, 0.0), Vector3(0.5, 0.6, 0.02), 16)
	var driver: Driver = Driver.new(); world.add_child(driver)
	driver.start = from.origin; driver.finish = wanted.origin; driver.global_transform = from
	await settle(); driver.active = true
	var blocked_elapsed: float = -1.0
	var blocked_frame: int = -1
	for i in 120:
		await physics_frame
		if not driver.last.is_empty() and driver.last.blocked:
			blocked_elapsed = driver.elapsed; blocked_frame = Engine.get_physics_frames(); break
	check("ordinary physics sampling encounters the actual transient blocker", blocked_frame >= 0 and not driver.arrived and is_instance_valid(barrier), {"elapsed": blocked_elapsed, "physics_frame": blocked_frame})
	await settle(3)
	check("obstruction does not consume untraversed flight time", blocked_frame >= 0 and driver.elapsed == blocked_elapsed and not driver.arrived, {"elapsed_at_first_block": blocked_elapsed, "elapsed_after_three_ticks": driver.elapsed})
	barrier.queue_free()
	for i in 120:
		await physics_frame
		if driver.arrived: break
	for value: Dictionary in driver.history: record("ordinary_physics_step", value.sweep)
	check("after physical removal the same flight continuously reaches its original goal", driver.arrived and driver.start == from.origin and driver.finish == wanted.origin and driver.maximum_step < 0.12 and not is_instance_valid(barrier), {"maximum_physics_step_m": driver.maximum_step, "elapsed": driver.elapsed, "position": driver.global_position, "goal": driver.finish, "steps": driver.history.size()})
	var invalid_basis: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3(2.0, 1.0, 1.0)), from.origin)
	var invalid_sweep: Dictionary = flight.sweep(space, from, invalid_basis); record("rejected_scaled_basis", invalid_sweep)
	check("unsupported scaled transforms are rejected before any native query", not invalid_sweep.valid and invalid_sweep.blocked and invalid_sweep.accepted_transform == from and int(invalid_sweep.queries.total) == 0)
	check("all native steps retain two sweeps and bounded overlap/contact work", query_bounds, flight.envelope_metadata())
	var failed: int = checks.filter(func(item: Dictionary) -> bool: return not item.passed).size()
	var path: String = "res://build/fauna-quality-bird-flight" + ("-" + run_tag if not run_tag.is_empty() else "") + ".json"
	DirAccess.make_dir_recursive_absolute("res://build")
	var receipt: Dictionary = Writer.write_atomic(path, {"checks": checks, "failed": failed, "observations": observations,
		"driver_history": driver.history, "envelope": flight.envelope_metadata(), "engine": Engine.get_version_info(),
		"argv": OS.get_cmdline_args(), "user_args": OS.get_cmdline_user_args(), "physics_ticks_per_second": Engine.physics_ticks_per_second,
		"source_sha256": {"game/fauna_quality_bird_flight.gd": FileAccess.get_sha256("res://game/fauna_quality_bird_flight.gd"), "qa/fauna_quality_bird_flight_test.gd": FileAccess.get_sha256("res://qa/fauna_quality_bird_flight_test.gd")},
		"scope": "Analytic flight sampler plus real native floor, thin walls on all five solid layers, an off-axis post, initial overlap, intermediate angular obstruction and a removed barrier. A small Node3D driver consumes actual physics delta and accepted transforms. This is a helper contract fixture, not evidence for imported animation, bird AI deadlines, network authority, visual quality or device performance."})
	world.queue_free(); await settle(6)
	if not receipt.ok:
		push_error("Bird flight QA evidence write failed: " + str(receipt)); quit(2); return
	print("OROM_FAUNA_QUALITY_BIRD_FLIGHT_OK checks=", checks.size(), " failures=", failed)
	quit(0 if failed == 0 else 1)
