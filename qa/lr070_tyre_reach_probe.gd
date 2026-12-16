extends SceneTree
## Isolated observation only. No game actor, driving logic or force solver changes.
## Probes exact game travel/radius against actual finite synthetic colliders.
const Vehicle = preload("res://game/vehicle.gd")
const R := Vehicle.WHEEL_RADIUS
const MAX_STROKE := Vehicle.SPRING_TRAVEL
const MIN_STROKE := .08
const REST := Vehicle.SPRING_REST
const RATE := Vehicle.SPRING_RATE
const RAMP_RUN := 2.0
const RAMP_RISE := .55
const WHEEL_MASK := 1
const MIN_NORMAL_DOT := .65
var world: Node3D
var sample_hz := 60
var checks: Array[Dictionary] = []
var rows := {}
var sphere := SphereShape3D.new()

func _initialize() -> void:
	run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> bool:
	checks.append({"label":label, "passed":passed, "detail":detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))
	return passed

func step(count: int) -> void:
	for i in count:
		await physics_frame

func road(label: String, at: Vector3, slope: float, kind: String = "fixed") -> StaticBody3D:
	var body: StaticBody3D = AnimatableBody3D.new() if kind == "animatable" else StaticBody3D.new()
	body.name = label
	body.collision_layer = WHEEL_MASK
	body.collision_mask = 0
	if kind == "moving":
		body.constant_linear_velocity = Vector3(.60, 0, 0)
	var b := Basis(Vector3.RIGHT, -atan(slope))
	body.transform = Transform3D(b, at - b.y * .10)
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0,.20,RAMP_RUN * sqrt(1.0 + slope * slope))
	var surface := CollisionShape3D.new()
	surface.shape = shape
	body.add_child(surface)
	world.add_child(body)
	return body

func wall(at: Vector3) -> void:
	var obstruction := StaticBody3D.new()
	obstruction.name = "WallAtStart"
	obstruction.collision_layer = WHEEL_MASK
	obstruction.collision_mask = 0
	obstruction.position = at + Vector3(.49,.42,0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(.20,1.80,1.60)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	obstruction.add_child(collider)
	world.add_child(obstruction)

func is_fixed_road(body: Object, n: Vector3) -> bool:
	return body is StaticBody3D and not body is AnimatableBody3D \
		and body.constant_linear_velocity.is_zero_approx() and body.constant_angular_velocity.is_zero_approx() \
		and (body.collision_layer & WHEEL_MASK) != 0 and n.dot(Vector3.UP) >= MIN_NORMAL_DOT

func probe(anchor: Vector3) -> Dictionary:
	var physics := world.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(anchor, anchor - Vector3.UP * (MAX_STROKE + R), WHEEL_MASK)
	var direct := physics.intersect_ray(ray)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.collision_mask = WHEEL_MASK
	q.margin = 0.0
	var begin := anchor - Vector3.UP * MIN_STROKE
	q.transform = Transform3D(Basis.IDENTITY, begin)
	var ambiguous := not physics.intersect_shape(q, 1).is_empty()
	var out := {"ray":not direct.is_empty(), "geometry_hit":false, "start_overlap":ambiguous,
		"fixed_road":false, "shape_length":-1.0, "safe_fraction":1.0, "unsafe_fraction":1.0,
		"normal_y":-1.0, "stationary_spring_only_N":0.0, "projected_point":[]}
	if ambiguous:
		return out
	var travel := MAX_STROKE - MIN_STROKE
	q.motion = Vector3.DOWN * travel
	var fractions := physics.cast_motion(q)
	if fractions.size() != 2:
		return out
	out.safe_fraction = fractions[0]
	out.unsafe_fraction = fractions[1]
	if fractions[1] >= 1.0:
		return out
	out.geometry_hit = true
	out.shape_length = MIN_STROKE + fractions[1] * travel
	# Ask for an actual contact normal *just inside* the native unsafe end.
	# The extra rest-info sample may never pass the original travel limit.
	q.motion = Vector3.ZERO
	var sampled := minf(fractions[1] * travel + .003, travel)
	q.transform = Transform3D(Basis.IDENTITY, begin + Vector3.DOWN * sampled)
	var rest := physics.get_rest_info(q)
	if rest.is_empty():
		return out
	var road_body: Object = instance_from_id(int(rest.collider_id))
	var normal: Vector3 = rest.normal
	var point: Vector3 = rest.point
	out.normal_y = normal.y
	out.projected_point = [point.x, point.y, point.z]
	out.fixed_road = is_fixed_road(road_body, normal)
	if out.fixed_road:
		# No forces are applied. This term answers only whether the stationary
		# spring could exert compressive load at the sampled extension.
		out.stationary_spring_only_N = maxf(0.0, (REST - out.shape_length) * RATE)
	return out

func dynamic_ball(label: String, p: Vector3, contacts: bool) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = label
	body.mass = 38.0 # Synthetic wheel-scale witness, not an actual vehicle parameter.
	body.collision_layer = 0
	body.collision_mask = WHEEL_MASK if contacts else 0
	body.contact_monitor = true
	body.max_contacts_reported = 4
	body.linear_damp = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 0.0
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	var material := PhysicsMaterial.new()
	material.friction = .8
	material.bounce = 0.0
	body.physics_material_override = material
	body.position = p
	var collider := CollisionShape3D.new()
	collider.shape = sphere
	body.add_child(collider)
	world.add_child(body)
	return body

func native_positive_control(norm: Vector3) -> void:
	var base := Vector3(64,0,0)
	var p := base + norm * (R + .055)
	var solid := dynamic_ball("PhysicsContact", p, true)
	var ghost := dynamic_ball("NoLayerContact", p + Vector3.RIGHT * 8.0, false)
	var solid_contacts := 0
	var ghost_contacts := 0
	# Query no wheel data and apply no forces to either dynamic body.
	# Both are genuine falling rigid bodies; contact is solved only for one.
	for i in roundi(float(sample_hz) * .40):
		await physics_frame
		solid_contacts += 1 if solid.get_contact_count() > 0 else 0
		ghost_contacts += 1 if ghost.get_contact_count() > 0 else 0
	rows["engine_contact_control"] = {"solid_ticks":solid_contacts, "ghost_ticks":ghost_contacts,
		"solid_y":solid.position.y, "ghost_y":ghost.position.y,
		"gravity_pair_gap_m":solid.position.y - ghost.position.y,
		"no_added_force":solid.get_constant_force().is_zero_approx() and ghost.get_constant_force().is_zero_approx()}
	var measured: Dictionary = rows.engine_contact_control
	check("Native solver supports the physical sphere, not the identical layer-disabled control",
		solid_contacts >= 3 and ghost_contacts == 0 and measured.gravity_pair_gap_m > .14 and measured.no_added_force,
		measured)

func run() -> void:
	sample_hz = 30 if "--30hz" in OS.get_cmdline_user_args() else 60
	Engine.physics_ticks_per_second = sample_hz
	Engine.max_fps = 0
	world = Node3D.new()
	root.add_child(world)
	sphere.radius = R
	var gradient := RAMP_RISE / RAMP_RUN
	var cosine := 1.0 / sqrt(1.0 + gradient * gradient)
	var expected_length := 1.109 - R / cosine
	check("Exact stock Sarband geometry locked; fixture does not alter or instantiate chassis",
		is_equal_approx(R,.44) and is_equal_approx(MAX_STROKE,.66) and is_equal_approx(REST,.54)
		and Vehicle.ANCHORS.size() == 4 and is_equal_approx(Vehicle.ANCHORS[0].z,-1.45))
	road("StaticSlope",Vector3.ZERO,gradient)
	road("BeyondReach",Vector3(8,0,0),gradient)
	road("FlatMiss",Vector3(16,0,0),0.0)
	road("FlatNormalLoad",Vector3(24,0,0),0.0)
	road("MovingSlope",Vector3(32,0,0),gradient,"moving")
	road("AnimatableSlope",Vector3(40,0,0),gradient,"animatable")
	wall(Vector3(48,0,0))
	road("NativeContactSlope",Vector3(64,0,0),gradient)
	road("FiniteAwayFromPatch",Vector3(80,0,0),gradient)
	await step(4)
	rows["analytic"] = {"normal_dot":cosine, "ray_max":MAX_STROKE + R,
		"sphere_axial_max":MAX_STROKE + R / cosine, "target_spring_length":expected_length,
		"target_axial_distance":1.109, "gap_at_max_travel":R - (1.109 - MAX_STROKE) * cosine}
	rows["slope"] = probe(Vector3(0,1.109,0))
	rows["beyond"] = probe(Vector3(8,1.125,0))
	rows["flat_miss"] = probe(Vector3(16,1.109,0))
	rows["flat_loaded"] = probe(Vector3(24,.960,0))
	rows["moving"] = probe(Vector3(32,1.109,0))
	rows["animatable"] = probe(Vector3(40,1.109,0))
	rows["wall"] = probe(Vector3(48,0,0))
	rows["finite"] = probe(Vector3(80,1.109,1.80))
	var reach: Dictionary = rows.slope
	check("Finite 0.55/2 m stationary ramp: stock center ray misses, real finite sphere reaches inside travel",
		not reach.ray and reach.geometry_hit and reach.fixed_road and not reach.start_overlap
			and absf(reach.shape_length - expected_length) < .009
			and absf(reach.normal_y - cosine) < .020,
		{"engine":reach, "analytic":rows.analytic})
	check("Ray miss plus geometric reach at droop is not stationary load",
		reach.geometry_hit and reach.shape_length > REST and reach.stationary_spring_only_N == 0.0, reach)
	check("Beyond physical stroke or outside finite road: do not synthesize a support plane",
		not rows.beyond.ray and not rows.beyond.geometry_hit and not rows.finite.ray and not rows.finite.geometry_hit,
		[rows.beyond,rows.finite])
	check("Matched flat miss and ordinary flat positive-load controls remain discriminated",
		not rows.flat_miss.ray and not rows.flat_miss.geometry_hit and rows.flat_loaded.ray and rows.flat_loaded.geometry_hit
			and rows.flat_loaded.fixed_road and rows.flat_loaded.stationary_spring_only_N > 400.0,
		[rows.flat_miss,rows.flat_loaded])
	check("Neither physically hit conveyor nor animatable surface is a fixed-road extrapolation",
		rows.moving.geometry_hit and not rows.moving.fixed_road and rows.moving.stationary_spring_only_N == 0.0
			and rows.animatable.geometry_hit and not rows.animatable.fixed_road and rows.animatable.stationary_spring_only_N == 0.0,
		[rows.moving,rows.animatable])
	check("Native sphere already overlaps the vertical wall and must fail closed",
		not rows.wall.ray and rows.wall.start_overlap and not rows.wall.fixed_road and rows.wall.stationary_spring_only_N == 0.0, rows.wall)
	await native_positive_control(Vector3(0.0,cosine,-gradient*cosine))
	var failed := checks.filter(func(c: Dictionary):return not c.passed).size()
	var out := FileAccess.open("user://lr070-tyre-reach.json",FileAccess.WRITE)
	if out == null:
		push_error("Cannot write isolated LR-070 receipt")
		failed += 1
	else:
		out.store_string(JSON.stringify({"physics_hz":sample_hz,"engine":Engine.get_version_info().string,
			"checks":checks,"observations":rows,"failure_count":failed},"  "))
		out.close()
	world.queue_free()
	await step(4)
	print("OROM_LR070_TYRE_REACH_" + ("OK" if failed == 0 else "REFUSED") + " checks=" + str(checks.size()) + " failed=" + str(failed))
	quit(0 if failed == 0 else 1)
