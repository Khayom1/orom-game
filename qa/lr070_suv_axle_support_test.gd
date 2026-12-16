extends SceneTree
## Passive observer of the real Sarband solver. Identical fixture carries to a
## candidate; no alteration of original physics or authored input after launch.
const Stock = preload("res://game/vehicle.gd")
const BASE_Y := 10.80
const START := Vector3(0, BASE_Y, 80)
const NORMAL_CAP := 26000.0
const NS := 9
var checks: Array[Dictionary] = []
var samples := {}
var mode_candidate := false
var rate := 60

class WatchedSUV extends "res://game/vehicle.gd":
	var records: Array[Dictionary] = []
	var record_limit := 0
	var compare_mode := false

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		if records.size() >= record_limit or not network_authority:
			super._integrate_forces(state)
			return
		var up := state.transform.basis.orthonormalized().y
		var raw: Array[float] = [0.0,0.0,0.0,0.0]
		var observed: Array[float] = [-.12,-.12,-.12,-.12]
		var normal_y: Array[float] = [0.0,0.0,0.0,0.0]
		var surfaces: Array[float] = [0.0,0.0,0.0,0.0]
		var grounded: Array[bool] = [false,false,false,false]
		var patch_v: Array[float] = [0.0,0.0,0.0,0.0]
		var longitudinal_speed: Array[float] = [0.0,0.0,0.0,0.0]
		var space := state.get_space_state()
		# Independently observe the same four real ray contacts immediately
		# before the actual parent integrator. Never inject a result into it.
		for i in 4:
			var location: Vector3 = state.transform * ANCHORS[i]
			var ray := PhysicsRayQueryParameters3D.create(location, location - up * (SPRING_TRAVEL + WHEEL_RADIUS), 1 | 16)
			ray.exclude = [get_rid()]
			for door in doors:
				ray.exclude.append(door.leaf.get_rid())
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or (hit.normal as Vector3).dot(up) <= .18:
				continue
			grounded[i] = true
			observed[i] = SPRING_REST - clampf(location.distance_to(hit.position) - WHEEL_RADIUS,.08,SPRING_TRAVEL)
			var arm: Vector3 = hit.position - state.transform.origin
			var speed := state.get_velocity_at_local_position(arm)
			patch_v[i] = speed.dot(up)
			longitudinal_speed[i] = speed.dot(-state.transform.basis.orthonormalized().z)
			raw[i] = clampf(observed[i] * SPRING_RATE - patch_v[i] * SPRING_DAMPER, 0.0, 26000.0)
			normal_y[i] = maxf(0.0, up.dot(hit.normal))
			surfaces[i] = surface_grip(Rural.surface(hit.position))
		# Interpret original signed contributions from the real measured state
		# using stock lines 465, 473, 491–496. Not an independent load cell.
		var stock_net := raw.duplicate()
		var requested: Array[float] = [0.0,0.0]
		for axle in [0, 2]:
			if grounded[axle] and grounded[axle + 1]:
				var old_transfer := (observed[axle] - observed[axle + 1]) * 9000.0
				requested[0 if axle == 0 else 1] = old_transfer
				stock_net[axle] -= old_transfer
				stock_net[axle + 1] += old_transfer
		var pre_tire: Array[float] = []
		for i in 4:
			pre_tire.append(raw[i] * normal_y[i] * surfaces[i])
		var prior := state.linear_velocity
		var prior_roll := state.angular_velocity
		var start := state.transform.origin
		super._integrate_forces(state)
		var agree := wheel_contacts == grounded
		for i in 4:
			agree = agree and absf(compression[i] - observed[i]) <= .00002
		var ran_solver := engine_running and occupants.has(0) and network_authority and not allow_unoccupied_input
		var row := {"actual_solver_and_driver":ran_solver, "queries_match_official":agree,
			"position":start, "velocity":prior, "angular_velocity":prior_roll, "contacts":grounded,
			"compression":observed, "point_vertical_mps":patch_v, "forward_patch_mps":longitudinal_speed,
			"up_dot_n":normal_y, "mu":surfaces, "raw_load_n":raw, "legacy_budget_n":pre_tire,
			"legacy_effective_n":stock_net, "signed_requested_n":requested}
		if compare_mode and has_method("axle_support_diagnostics"):
			# Optional method is invoked only by this bounded QA subclass.
			row["candidate_force"] = call("axle_support_diagnostics")
		records.append(row)

func _initialize()->void:
	run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "")->bool:
	checks.append({"label":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))
	return passed

func frames(n: int)->void:
	for i in n:
		await physics_frame

func floor_tile(parent: Node3D, title: String, x: float, top: float, z: float, width: float, length_m: float)->void:
	var road := StaticBody3D.new()
	road.name = title
	road.collision_layer = 1
	road.position = Vector3(x,top - .18,z)
	var tile := BoxShape3D.new()
	tile.size = Vector3(width,.36,length_m)
	var col := CollisionShape3D.new()
	col.shape = tile
	road.add_child(col)
	parent.add_child(road)

func body_on(parent: Node3D, at: Vector3, watch: int) -> WatchedSUV:
	var car := WatchedSUV.new()
	car.audio_enabled = false
	car.position = at
	car.record_limit = watch
	car.compare_mode = mode_candidate
	parent.add_child(car)
	var driver := Node3D.new()
	driver.name = "IsolatedNativeDriver"
	parent.add_child(driver)
	driver.global_position = car.get_seat_position(0)
	if car.board(driver,0) and not car.doors.is_empty():
		car.doors[0].set_open(false,1.8)
	return car

func diagonal(mirror_sign: int, missing: bool) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	var compressed := 0 if mirror_sign == 1 else 1
	var light := 1 - compressed
	# Staggered real rectangles with known footprint. Heights are only test
	# geometry choices, not changes to assets, car, tyre state or deflection data.
	var rest_compression: Array[float] = [.075,.075,.126,.126]
	rest_compression[compressed] = .32
	rest_compression[3 if mirror_sign == 1 else 2] = .173
	for i in 4:
		if missing and i == light:
			continue
		var anchor: Vector3 = Stock.ANCHORS[i]
		var top := START.y + anchor.y - Stock.WHEEL_RADIUS - (Stock.SPRING_REST - rest_compression[i])
		floor_tile(world,"DiagonalPad%d" % i,START.x + anchor.x,top,START.z + anchor.z,1.24,2.34)
	await frames(4)
	var car := body_on(world,START,NS)
	# One disclosed initial real-body state after normal stationary boarding.
	# There are no subsequent velocity, rotation or transform writes. Gravity,
	# tyre, body, collision and vehicle input remain the stock integrator.
	car.linear_velocity = Vector3(.0,1.736,-4.0)
	car.angular_velocity = Vector3(.0,.0,-1.465 * mirror_sign)
	car.set_drive_input(0.0, .23 * mirror_sign,.67)
	await frames(NS + 1)
	var goal_step := maxf(0.0, START.z - car.position.z)
	var rows := car.records.duplicate(true)
	var ready := car.art != null and car.wheels.size() == 4
	var body_delta := car.position - START
	var speed := car.linear_velocity
	var current_rate := car.mass
	world.queue_free()
	await frames(6)
	return {"expected_donor":compressed,"missing_index":light if missing else -1,
		"has_real_model":ready,"mass_kg":current_rate,"forward_displacement_m":goal_step,
		"body_delta":body_delta,"final_velocity":speed,"rows":rows}

func level_drive()->Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	floor_tile(world,"FlatLegacyRoad",0.0,10.0,40.0,15.0,116.0)
	await frames(4)
	var at := Vector3(0,10.68,80)
	var car := body_on(world,at,0)
	await frames(roundi(1.55 * rate))
	car.record_limit = 6
	await frames(7)
	var start := car.position
	car.set_drive_input(.70,0,0)
	await frames(roundi(1.65 * rate))
	var reached := car.position
	var peak := car.speed_mps
	car.set_drive_input(0,0,1)
	await frames(roundi(2.35 * rate))
	var finish := car.position
	var result := {"travel_m":start.z - reached.z,"stop_displacement_m":reached.distance_to(finish),
		"peak_mps":peak,"stopped_mps":car.linear_velocity.length(),
		"final_contacts":car.wheel_contacts.count(true),"lateral_m":absf(start.x - finish.x),
		"asset_ready":car.art != null and car.wheels.size() == 4,
		"actual_seat":car.occupants.has(0) and not car.allow_unoccupied_input,"rows":car.records.duplicate(true)}
	world.queue_free()
	await frames(6)
	return result

func stock_violation(row: Dictionary, donor: int)->bool:
	return row.actual_solver_and_driver and row.queries_match_official and row.contacts[0] and row.contacts[1] \
		and row.legacy_effective_n[donor] < -100.0 and row.raw_load_n[donor] > 40.0 \
		and row.legacy_budget_n[donor] > 28.0 and row.forward_patch_mps[donor] > 2.4

func driver_witness(result: Dictionary)->bool:
	return result.has_real_model and result.mass_kg == 2600.0 and result.forward_displacement_m > .22 \
		and result.rows.size() == NS and result.rows.all(func(r: Dictionary):return r.actual_solver_and_driver and r.queries_match_official)

func case_summary(result: Dictionary)->Dictionary:
	var compressed: int = result.expected_donor
	var evidence: Array = result.rows.filter(func(r: Dictionary):return stock_violation(r,compressed))
	return {"ticks":result.rows.size(),"old_negative_with_pre_grip_ticks":evidence.size(),
		"forward_translation_m":result.forward_displacement_m,"first":evidence[0] if not evidence.is_empty() else {}}

func real_candidate_loads(row: Dictionary) -> bool:
	if not row.has("candidate_force"):
		return false
	var f: Dictionary = row.candidate_force
	if not f.has_all(["normal_n","tyre_limit_n","tyre_force_sq_n2","transfer_n"]):
		return false
	if f.normal_n.size() != 4 or f.tyre_limit_n.size() != 4 or f.tyre_force_sq_n2.size() != 4 or f.transfer_n.size() != 2:
		return false
	for i in 4:
		var force_n: float = f.normal_n[i]
		var radius_n: float = f.tyre_limit_n[i]
		var tangential_squared: float = f.tyre_force_sq_n2[i]
		if not is_finite(force_n) or not is_finite(radius_n) or not is_finite(tangential_squared) \
				or force_n < -.0001 or force_n > NORMAL_CAP + .0001 \
				or absf(radius_n - force_n * row.up_dot_n[i] * row.mu[i]) > .002 \
				or tangential_squared > pow(radius_n + .002,2) or tangential_squared < -.0001:
			return false
		if not row.contacts[i] and (force_n != 0.0 or radius_n != 0.0 or tangential_squared != 0.0):
			return false
	for i in [0,2]:
		if absf(f.normal_n[i] + f.normal_n[i+1] - row.raw_load_n[i] - row.raw_load_n[i+1]) > .002:
			return false
		var slot := 0 if i == 0 else 1
		var expected := float(row.signed_requested_n[slot])
		expected = clampf(expected, maxf(-row.raw_load_n[i+1],row.raw_load_n[i]-NORMAL_CAP),
			minf(row.raw_load_n[i],NORMAL_CAP-row.raw_load_n[i+1])) if row.contacts[i] and row.contacts[i+1] else 0.0
		if absf(f.transfer_n[slot] - expected) > .002 or absf(f.normal_n[i] - (row.raw_load_n[i] - expected)) > .002:
			return false
	return true

func missing_good(result: Dictionary) -> bool:
	var absent: int = result.missing_index
	var grounded_count := 0
	for row: Dictionary in result.rows:
		if not row.contacts[absent] and row.contacts[1 - absent] and row.signed_requested_n[0] == 0.0 \
				and row.legacy_budget_n[absent] == 0.0 and row.legacy_effective_n[absent] == 0.0:
			grounded_count += 1
	return grounded_count >= 2

func run()->void:
	mode_candidate = "--candidate" in OS.get_cmdline_user_args()
	rate = 30 if "--30hz" in OS.get_cmdline_user_args() else 60
	Engine.physics_ticks_per_second = rate
	Engine.max_fps = 0
	var left := await diagonal(1,false)
	var right := await diagonal(-1,false)
	var gap := await diagonal(1,true)
	var level := await level_drive()
	samples = {"left":left,"right":right,"single_contact":gap,"flat":level}
	check("Production stock-Sarband chassis, real asset and occupied brake/steer integrator drove both mirrored cases",
		driver_witness(left) and driver_witness(right), [left.has_real_model,right.has_real_model,left.forward_displacement_m,right.forward_displacement_m])
	var ls := case_summary(left)
	var rs := case_summary(right)
	check("Measured simultaneous dual tire contact on diagonal rebound exposes old signed support below zero with positive legacy grip",
		ls.old_negative_with_pre_grip_ticks >= 1 and rs.old_negative_with_pre_grip_ticks >= 1, [ls,rs])
	check("A genuinely missing road patch leaves single-contact axle transfer and absent tyre force zero",
		driver_witness(gap) and missing_good(gap), {"motions":gap.forward_displacement_m,"first":gap.rows[0] if not gap.rows.is_empty() else {}})
	check("Ordinary real-driver flat accelerate and brake control retains forward motion, straightness and final four contacts",
		level.asset_ready and level.actual_seat and level.travel_m > 2.0 and level.peak_mps > 2.5 and level.stopped_mps < .09
			and level.final_contacts == 4 and level.lateral_m < .12,
		{"travel":level.travel_m,"peak":level.peak_mps,"stopped":level.stopped_mps,"contacts":level.final_contacts,"lateral":level.lateral_m})
	if mode_candidate:
		var all_match := true
		for scenario: Dictionary in samples.values():
			all_match = all_match and not scenario.rows.is_empty() and scenario.rows.all(real_candidate_loads)
		check("Both actual candidate axles conserve support, respect normal/load cap, and use one applied load for the traction circle",
			all_match)
	var failed := checks.filter(func(item: Dictionary): return not item.passed).size()
	var file := FileAccess.open("user://lr070-suv-axle-support.json",FileAccess.WRITE)
	if file == null:
		push_error("Cannot write exact isolated axle receipt")
		failed += 1
	else:
		file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"physics_hz":rate,
			"mode":"candidate" if mode_candidate else "stock-observer","checks":checks,"records":samples,"failed":failed},"  "))
		file.close()
	print("OROM_LR070_SUV_AXLE_" + ("OK" if failed == 0 else "REFUSED") + " checks=" + str(checks.size()) + " failed=" + str(failed))
	quit(0 if failed == 0 else 1)
