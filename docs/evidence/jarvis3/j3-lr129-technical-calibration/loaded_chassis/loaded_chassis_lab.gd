extends SceneTree

const Chassis := preload("runtime/chassis/road_chassis_3d.gd")
const OffsetChassis := preload("offset_ballast_chassis.gd")
const DT := 1.0 / 60.0
const G := 9.81

class Rig:
	var car: Chassis
	var bay: Node3D
	var row: Dictionary
	var model: Dictionary
	var load: String
	var ballast_kg := 0.0
	var ballast_center_z := 0.0
	var load_reference: Dictionary = {}
	var grade_normal := Vector3.UP
	var course_forward := Vector3.FORWARD
	var plane_anchor := Vector3.ZERO
	var hull: CollisionShape3D
	var service := false
	var done := false
	var tick_start := 0
	var entry_v := 0.0
	var previous_v := 0.0
	var previous_s := 0.0
	var start_position := Vector3.ZERO
	var minimum_hull_m := INF
	var peak_slip := 0.0
	var peak_compression := 0.0
	var max_tyre_circle_over_n := 0.0
	var peak_hull_hits := 0
	var hull_body_entered: Dictionary = {}
	var positive_grounded_samples := 0
	var lock_count := 0
	var stopped_m := -1.0
	var stopped_s := -1.0
	var max_decel := 0.0
	var load_share_peak := 0.0
	var state: Dictionary

var land: Node3D
var tests := 0
var ordinal := 0
var fails: Array[String] = []
var scope: Dictionary
var setup: Dictionary
var bounds: Dictionary

func _initialize() -> void:
	call_deferred("run")

func p(v: float, digits := 0.00001) -> float:
	return snappedf(v, digits)

func ck(ok: bool, message: String) -> void:
	tests += 1
	if not ok and not fails.has(message):
		fails.append(message)
		printerr("LR129_FAIL ", message)

func frames(n: int) -> void:
	for _i in range(n):
		await physics_frame

func new_map() -> void:
	if is_instance_valid(land):
		land.queue_free()
		await frames(2)
	land = Node3D.new()
	root.add_child(land)
	ordinal = 0

func box(parent: Node3D, where: Transform3D, dims: Vector3, surface: String = "", role: String = "BasePlane") -> void:
	var floor := StaticBody3D.new()
	floor.name = role
	floor.collision_layer = 1
	floor.collision_mask = 0
	floor.transform = where
	if not surface.is_empty():
		floor.set_meta(&"road_surface", surface)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dims
	collider.shape = shape
	floor.add_child(collider)
	parent.add_child(floor)

func rig(row: Dictionary, load: String, slant := 0.0) -> Rig:
	var item := Rig.new()
	item.row = row
	item.load = load
	item.car = OffsetChassis.new() if load == "source_axle_laden" else Chassis.new()
	ck(item.car.configure(row["id"], "model", row["trim_id"]), row["id"] + " published exact trim")
	item.model = item.car.get_vehicle_spec()
	ck(absf(item.car.mass - float(row["predecessor_mass_kg"])) <= float(bounds["actual_mass_kg"]), row["id"] + " curb source/physics binding")
	if load == "laden" or load == "source_axle_laden":
		item.ballast_kg = float(row["laden_kg"]) - item.car.mass
		ck(item.ballast_kg > 0.0, row["id"] + " positive source-bounded loaded increment")
		var d: Array = setup["ballast_box_width_height_length_m"]
		var dx: float = d[0]
		var dy: float = d[1]
		var dz: float = d[2]
		var inertia := item.car.inertia + (item.ballast_kg / 12.0) * Vector3(
			dy * dy + dz * dz, dx * dx + dz * dz, dx * dx + dy * dy)
		var m0 := item.car.mass
		var m1: float = row["laden_kg"]
		if load == "source_axle_laden":
			item.load_reference = row["axle_source"]
			var target_front: float = item.load_reference["tested_front_target_kg"]
			var target_rear: float = item.load_reference["tested_rear_target_kg"]
			ck(is_equal_approx(m1, target_front + target_rear), row["id"] + " source axle target matches imposed gross")
			var wheelbase: float = item.model["wb"]
			var new_com_z := (float(item.model["front_share"]) - target_front / m1) * wheelbase
			item.ballast_center_z = new_com_z * m1 / item.ballast_kg
			var original_shift := m0 * new_com_z * new_com_z
			var cargo_shift := item.ballast_kg * pow(item.ballast_center_z - new_com_z, 2.0)
			inertia += Vector3(original_shift + cargo_shift, original_shift + cargo_shift, 0.0)
			item.car.center_of_mass = Vector3(0.0, 0.0, new_com_z)
		item.car.inertia = inertia
		item.car.mass = m1
	if load != "source_axle_laden":
		ck(item.car.center_of_mass == Vector3.ZERO, row["id"] + " same exact predecessor CoM origin")
	item.hull = item.car.get_node("LowerCollision") as CollisionShape3D
	item.bay = Node3D.new()
	item.bay.position = Vector3(float(ordinal % 8) * 31.0, 0.0, floorf(float(ordinal) / 8.0) * 255.0)
	ordinal += 1
	land.add_child(item.bay)
	var basis := Basis(Vector3.RIGHT, deg_to_rad(slant))
	item.grade_normal = basis.y
	item.course_forward = -basis.z
	item.plane_anchor = item.bay.global_position
	box(item.bay, Transform3D(basis, -basis.y * 0.5 + item.course_forward * 98.0), Vector3(26.0, 1.0, 238.0))
	item.car.transform = Transform3D(basis, basis.y * (item.car.get_spawn_origin_height_m() + 0.009))
	item.car.body_entered.connect(func(obstacle: Node) -> void:
		var what := String(obstacle.name)
		item.hull_body_entered[what] = int(item.hull_body_entered.get(what, 0)) + 1
	)
	item.bay.add_child(item.car)
	return item

func label(r: Rig) -> String:
	return String(r.row["id"]) + "/" + r.load

func clearance(r: Rig) -> float:
	var bounds_box := r.hull.shape as BoxShape3D
	var ext := bounds_box.size * 0.5
	var limit := INF
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var corner := Vector3(x * ext.x, y * ext.y, z * ext.z)
				var w := r.hull.global_transform * corner
				limit = minf(limit, r.grade_normal.dot(w - r.plane_anchor))
	return limit

func axle_summary(r: Rig) -> Array:
	var ts: Dictionary = r.car.get_telemetry()
	var w: Array = ts.get("wheels", [])
	if w.size() != 4:
		return []
	return w

func sample(r: Rig) -> void:
	var ts := r.car.get_telemetry()
	var wheels := axle_summary(r)
	r.minimum_hull_m = minf(r.minimum_hull_m, clearance(r))
	r.peak_hull_hits = maxi(r.peak_hull_hits, int(ts.get("hull_contacts", 0)))
	if wheels.size() != 4:
		return
	var n_front := 0.0
	var n_total := 0.0
	for i in range(4):
		var v: Dictionary = wheels[i]
		var n: float = v["load_n"]
		var force := Vector2(v["longitudinal_force_n"], v["lateral_force_n"]).length()
		r.max_tyre_circle_over_n = maxf(r.max_tyre_circle_over_n, force - n * float(v["mu"]))
		r.peak_slip = maxf(r.peak_slip, absf(v["slip_ratio"]))
		r.peak_compression = maxf(r.peak_compression, v["compression_m"])
		n_total += n
		if i < 2:
			n_front += n
		if v["grounded"]:
			r.positive_grounded_samples += 1
			if float(v["slip_ratio"]) < -0.80 and r.car.get_longitudinal_speed_mps() > 3.0:
				r.lock_count += 1
	if n_total > 1000.0:
		r.load_share_peak = maxf(r.load_share_peak, n_front / n_total)

func static_summary(r: Rig) -> Dictionary:
	var wheels := axle_summary(r)
	var axle_n := Vector2.ZERO
	var comp := Vector2.ZERO
	var measured := []
	for i in range(4):
		var w: Dictionary = wheels[i]
		var n: float = w["load_n"]
		var deflection: float = w["compression_m"]
		if i < 2:
			axle_n.x += n
			comp.x += deflection * 0.5
		else:
			axle_n.y += n
			comp.y += deflection * 0.5
		measured.append({"position": w["id"], "supported": w["grounded"], "compression_m": p(deflection),
			"normal_n": p(n), "normal_equivalent_kg": p(n/G), "radius_basis": "predecessor_effective_rolling_constant"})
	var sum_n := axle_n.x + axle_n.y
	var mg := r.car.mass * G
	var delta := absf(sum_n - mg) / mg
	var freq: Vector2 = r.model["freq"]
	var curb: float = r.row["predecessor_mass_kg"]
	var curb_front := curb * float(r.model["front_share"])
	var curb_rear := curb - curb_front
	var front_increment := r.ballast_kg * float(r.model["front_share"])
	var rear_increment := r.ballast_kg - front_increment
	if not r.load_reference.is_empty():
		front_increment = float(r.load_reference["tested_front_target_kg"]) - curb_front
		rear_increment = float(r.load_reference["tested_rear_target_kg"]) - curb_rear
	var spring := Vector2(front_increment * G / curb_front / pow(TAU * freq.x, 2.0),
		rear_increment * G / curb_rear / pow(TAU * freq.y, 2.0))
	var error := Vector2(absf(comp.x - spring.x), absf(comp.y - spring.y))
	var available: Vector2 = r.model["bump"]
	var rel_position := clearance(r)
	ck(wheels.size() == 4 and r.car.linear_velocity.length() < 0.08, label(r) + " static rig settled")
	ck(absf(r.car.mass - (float(r.row["laden_kg"]) if r.load != "curb" else curb)) <=
		float(bounds["actual_mass_kg"]), label(r) + " exact native applied mass")
	var static_result := {
		"load_mode": r.load, "native_mass_kg": r.car.mass, "ballast_kg": r.ballast_kg,
		"ballast_center_z_from_curb_com_m": p(r.ballast_center_z), "shifted_native_com_z_m": p(r.car.center_of_mass.z),
		"axle_front_rear_normal_n": [p(axle_n.x), p(axle_n.y)],
		"axle_front_rear_equivalent_kg": [p(axle_n.x/G), p(axle_n.y/G)],
		"normal_sum_n": p(sum_n), "expected_mg_n": p(mg), "tyre_support_relative_error": p(delta),
		"tyre_support_within_model_bound": delta <= float(bounds["static_tyre_support_relative"]),
		"actual_front_rear_compression_m": [p(comp.x), p(comp.y)],
		"predicted_centered_linear_spring_compression_m": [p(spring.x), p(spring.y)],
		"within_independent_linear_prediction_bound": maxf(error.x, error.y) <= float(bounds["spring_prediction_m_per_axle"]),
		"front_rear_remaining_bump_before_hard_stop_m": [p(available.x-comp.x), p(available.y-comp.y)],
		"body_hull_box_min_plane_clearance_m": p(rel_position), "source_not_parts_specific": true,
		"fixed_model_effective_rolling_radius_m": r.model["radius"],
		"native_hull_contact_count": r.car.get_telemetry()["hull_contacts"],
		"wheel_evidence": measured,
	}
	return static_result

func modes_for(row: Dictionary) -> Array:
	return ["curb", "laden", "source_axle_laden"] if row.has("axle_source") else ["curb", "laden"]

func static_matrix() -> Dictionary:
	await new_map()
	var cars: Array[Rig] = []
	for row in scope["models"]:
		for load in modes_for(row):
			cars.append(rig(row, load))
	await frames(160)
	var result := {}
	for r in cars:
		var key: String = r.row["id"]
		if not result.has(key):
			result[key] = {}
		result[key][r.load] = static_summary(r)
	return result

func speed(r: Rig) -> float:
	return r.car.get_longitudinal_speed_mps()

func motion_summary(r: Rig) -> Dictionary:
	ck(r.max_tyre_circle_over_n <= float(bounds["friction_circle_absolute_n"]), label(r) + " measured combined friction-circle integrity")
	return {
		"peak_abs_tyre_slip_ratio": p(r.peak_slip), "peak_signed_wheel_compression_m": p(r.peak_compression),
		"minimum_body_hull_box_plane_m": p(r.minimum_hull_m), "native_max_hull_contact_count": r.peak_hull_hits,
		"maximum_force_over_model_friction_circle_n": p(r.max_tyre_circle_over_n),
		"wheel_grounded_samples": r.positive_grounded_samples,
		"longitudinal_slip_below_minus_0_80_samples_above_3mps": r.lock_count,
		"native_hull_body_entered": r.hull_body_entered.duplicate(),
		"peak_front_axle_fraction": p(r.load_share_peak),
	}

func stop_matrix() -> Dictionary:
	await new_map()
	var cases: Array[Rig] = []
	for row in scope["models"]:
		for load in modes_for(row):
			for surface in setup["surfaces"]:
				var r := rig(row, load)
				r.state = surface
				cases.append(r)
	await frames(110)
	var target := float(setup["brake_from_kmh"]) / 3.6
	var limit := float(setup["stop_threshold_mps"])
	var start_cap := roundi(float(setup["launch_deadline_s"]) / DT)
	var brake_cap := roundi(float(setup["service_brake_deadline_s"]) / DT)
	for n in range(1, start_cap + brake_cap):
		await physics_frame
		var finished := 0
		for r in cases:
			if r.done:
				finished += 1
				continue
			var u := speed(r)
			if not r.service:
				if u >= target:
					r.service = true
					r.tick_start = n
					r.entry_v = u
					r.previous_v = u
					r.start_position = r.car.position
					r.previous_s = 0.0
					r.car.set_total_wheel_drive_torque_nm(0.0)
					r.car.set_driver_inputs(0.0, 1.0, 0.0, r.state["tag"], r.state["wetness"])
				elif n >= start_cap:
					r.done = true
				else:
					# Equal target longitudinal acceleration; no powertrain model.
					var control_a := clampf((target + 0.17 - u) * 5.0, 0.15, 4.85)
					r.car.set_total_wheel_drive_torque_nm(r.car.mass * control_a * float(r.model["radius"]))
					r.car.set_driver_inputs(0.0, 0.0, 0.0)
				continue
			sample(r)
			var distance := (r.car.position - r.start_position).dot(r.course_forward)
			r.max_decel = maxf(r.max_decel, (r.previous_v-u)/DT)
			if u <= limit:
				var fraction := clampf((r.previous_v-limit) / maxf(0.000001, r.previous_v-u), 0.0, 1.0)
				r.stopped_m = lerpf(r.previous_s, distance, fraction)
				r.stopped_s = (float(n-r.tick_start)-1.0+fraction) * DT
				r.done = true
			elif n - r.tick_start >= brake_cap:
				r.done = true
			r.previous_s = distance
			r.previous_v = u
		if finished == cases.size():
			break
	var result := {}
	for r in cases:
		var key: String = r.row["id"]
		if not result.has(key):
			result[key] = {"curb": {}, "laden": {}}
		if not result[key].has(r.load):
			result[key][r.load] = {}
		var state_label: String = r.state["name"]
		ck(absf(r.entry_v-target) <= float(bounds["brake_entry_absolute_mps"]), label(r) + "/" + state_label + " actual 80km/h entry")
		ck(r.stopped_m > 0.0 and r.stopped_s > 0.0, label(r) + "/" + state_label + " native observed stop")
		var result_row := motion_summary(r)
		var equivalent_decel := r.entry_v*r.entry_v/maxf(0.001,2.0*r.stopped_m) if r.stopped_m > 0.0 else 0.0
		result_row.merge({"surface": r.state["tag"], "wetness": r.state["wetness"],
			"entry_mps": p(r.entry_v), "stop_distance_m": p(r.stopped_m), "stop_duration_s": p(r.stopped_s),
			"distance_equivalent_decel_mps2": p(equivalent_decel), "peak_one_tick_decel_mps2": p(r.max_decel)})
		result[key][r.load][state_label] = result_row
	for key in result.keys():
		for surface in setup["surfaces"]:
			var name: String = surface["name"]
			for load in result[key].keys():
				if load == "curb":
					continue
				ck(absf(float(result[key]["curb"][name]["entry_mps"])-float(result[key][load][name]["entry_mps"])) <=
					float(bounds["brake_pair_absolute_mps"]), key + "/" + name + "/" + load + " matched against curb brake entry")
	return result

func slope_matrix() -> Dictionary:
	await new_map()
	var cases: Array[Dictionary] = []
	var grade: Dictionary = setup["grade"]
	for row in scope["models"]:
		for load in modes_for(row):
			var a := rig(row, load, grade["degrees"])
			var b := rig(row, load, grade["degrees"])
			a.car.set_driver_inputs(0.0, 1.0, 0.0, grade["surface"], grade["wetness"])
			b.car.set_driver_inputs(0.0, 1.0, 0.0, grade["surface"], grade["wetness"])
			cases.append({"powered": a, "free": b})
	await frames(110)
	for pair in cases:
		var a: Rig = pair["powered"]
		var b: Rig = pair["free"]
		a.start_position = a.car.position
		b.start_position = b.car.position
		var u := float(a.row["predecessor_mass_kg"]) * float(a.model["radius"]) * float(grade["torque_normalized_by_curb_accel_mps2"])
		pair["wheel_total_nm"] = u
		a.car.set_driver_inputs(0.0, 0.0, 0.0, grade["surface"], grade["wetness"])
		b.car.set_driver_inputs(0.0, 0.0, 0.0, grade["surface"], grade["wetness"])
		ck(a.car.set_total_wheel_drive_torque_nm(u), label(a) + " same curb-reference grade torque")
	for _i in range(roundi(float(grade["time_s"]) / DT)):
		await physics_frame
		for pair in cases:
			sample(pair["powered"])
			sample(pair["free"])
	var result := {}
	for pair in cases:
		var a: Rig = pair["powered"]
		var b: Rig = pair["free"]
		var key: String = a.row["id"]
		if not result.has(key):
			result[key] = {}
		var climb := (a.car.position-a.start_position).dot(a.course_forward)
		var roll := (b.car.position-b.start_position).dot(b.course_forward)
		ck(roll < -2.0, label(b) + " actual gravity neutral-control rollback")
		var result_row := motion_summary(a)
		result_row.merge({"surface":grade["surface"], "wetness":grade["wetness"],
			"grade_deg": grade["degrees"], "sweep_s":grade["time_s"], "applied_total_wheel_nm":p(pair["wheel_total_nm"]),
			"powered_signed_distance_m":p(climb), "powered_exit_signed_mps":p(speed(a)),
			"neutral_signed_distance_m":p(roll), "neutral_exit_signed_mps":p(speed(b)),
			"powered_climbs_relative_to_level_datum":climb > 0.0,
			"actual_drive_minus_neutral_m":p(climb-roll)})
		result[key][a.load] = result_row
	return result

func cleat_matrix() -> Dictionary:
	await new_map()
	var cases: Array[Dictionary] = []
	var height: float = setup["cleat_height_m"]
	for row in scope["models"]:
		for load in modes_for(row):
			var patch := rig(row, load)
			var flat := rig(row, load)
			var x: float = patch.car.get_wheel_mounts_local_m()[1].x
			box(patch.bay, Transform3D(Basis.IDENTITY, Vector3(x, height*0.5, -6.5)),
				Vector3(0.34, height, 1.16), "packed_dirt", "FrontRightCleat")
			cases.append({"patch":patch, "level":flat, "tagged_samples":0,
				"compression_extra":0.0, "right_load_ratio_peak":0.0, "relative_heave":0.0, "entry":0.0})
	await frames(130)
	for _i in range(265):
		await physics_frame
		for pair in cases:
			var patch: Rig = pair["patch"]
			var flat: Rig = pair["level"]
			var wp := axle_summary(patch)
			var wf := axle_summary(flat)
			if wp.size() == 4 and wf.size() == 4 and wp[1]["surface_id"] == "packed_dirt":
				pair["tagged_samples"] += 1
				if pair["tagged_samples"] == 1:
					pair["entry"] = speed(patch)
				pair["compression_extra"] = maxf(pair["compression_extra"],
					float(wp[1]["compression_m"]) - float(wf[1]["compression_m"]))
				pair["right_load_ratio_peak"] = maxf(pair["right_load_ratio_peak"],
					float(wp[1]["load_n"]) / maxf(1.0, wf[1]["load_n"]))
			pair["relative_heave"] = maxf(pair["relative_heave"], patch.car.position.y-flat.car.position.y)
			sample(patch)
			for car in [patch, flat]:
				var r: Rig = car
				var torque: float = float(r.model["radius"]) * r.car.mass * clampf((7.0-speed(r))*2.2, -2.0, 3.1)
				r.car.set_total_wheel_drive_torque_nm(torque)
	var result := {}
	for pair in cases:
		var patch: Rig = pair["patch"]
		var key: String = patch.row["id"]
		if not result.has(key):
			result[key] = {}
		ck(pair["tagged_samples"] >= 4 and pair["entry"] > 2.0, label(patch) + " native cleat/pad witness; no silent drop")
		var m := motion_summary(patch)
		m.merge({"isolated_front_right_patch_h_m":height, "tagged_tyre_samples":pair["tagged_samples"],
			"entry_mps":p(pair["entry"]), "peak_incremental_compression_m":p(pair["compression_extra"]),
			"peak_patch_over_plane_right_load_ratio":p(pair["right_load_ratio_peak"]),
			"peak_incremental_body_heave_m":p(pair["relative_heave"])})
		result[key][patch.load] = m
	return result

func source_context(row: Dictionary, observations: Dictionary) -> Dictionary:
	var result := {
		"allowed_test_mass_reference_kg": row["laden_kg"],
		"mass_basis": row["laden_basis"],
		"source_url":row["source_url"],
		"round_trip_real_road_claim":false,
		"wet_gravel_grade_physical_source":"no matched published protocol",
		"centered_load_distribution":"mass-only stress; not a declared legal axle arrangement",
	}
	if row.has("clearance_min_m"):
		var rv: float = observations["static"]["laden"]["body_hull_box_min_plane_clearance_m"]
		var ref: float = row["clearance_min_m"]
		result["clearance_context"] = {
			"source_protocol":row["clearance_protocol"], "documented_m":ref, "lower_hull_proxy_m":rv,
			"signed_proxy_minus_reference_m":p(rv-ref),
			"proxy_shortfall_beyond_resolution_margin":rv-ref < -float(bounds["clearance_proxy_resolution_margin_m"]),
			"status":"UNMATCHED_MEASUREMENT_BASIS_NO_SOURCE_PASS"
		}
	else:
		result["clearance_context"] = {"status":"SOURCE_HOLD_NO_MATCHED_LADEN_CLEARANCE"}
	if row.has("brake_80_dry_max_m"):
		var rv: float = observations["brakes_80_kmh"]["laden"]["dry"]["stop_distance_m"]
		var ref: float = row["brake_80_dry_max_m"]
		result["brake_context"] = {
			"source_protocol":row["brake_protocol"], "comparison_class":row["brake_grade"],
			"source_max_m":ref, "native_synthetic_m":rv, "signed_synthetic_minus_bound_m":p(rv-ref),
			"synthetic_below_bound_with_resolution_margin":rv > 0.0 and rv <= ref+float(bounds["brake_upper_bound_resolution_margin_m"]),
			"status":"NONHOMOLOGATION_OUTER_CONTEXT"
		}
	else:
		result["brake_context"] = {"status":"SOURCE_HOLD_NO_EXACT_DRY_80_LADEN_PROTOCOL"}
	if row.has("axle_source"):
		var ax: Dictionary = row["axle_source"]
		var centered: Array = observations["static"]["laden"]["axle_front_rear_equivalent_kg"]
		var offset: Array = observations["static"]["source_axle_laden"]["axle_front_rear_equivalent_kg"]
		result["axle_context"] = {
			"source":ax, "centered_gross_sim_axle_kg":centered, "source_constrained_native_axle_kg":offset,
			"maximum_offset_case_target_error_kg":p(maxf(absf(float(offset[0])-float(ax["tested_front_target_kg"])),
				absf(float(offset[1])-float(ax["tested_rear_target_kg"]))))}
		var declared_tol := float(bounds["source_axle_target_absolute_kg"])
		result["axle_context"]["offset_static_target_within_trial_margin"] = float(result["axle_context"]["maximum_offset_case_target_error_kg"]) <= declared_tol
		if ax.has("front_cap_kg"):
			result["axle_context"]["centered_exceeds_published_axle_cap"] = centered[0] > ax["front_cap_kg"] or centered[1] > ax["rear_cap_kg"]
			result["axle_context"]["source_constrained_estimate_exceeds_published_cap"] = offset[0] > ax["front_cap_kg"] or offset[1] > ax["rear_cap_kg"]
	else:
		result["axle_context"] = {"status":"SOURCE_HOLD_NO_EXACT_LOAD_DISTRIBUTION"}
		if row.has("adjacent_axle_context"):
			result["axle_context"]["adjacent_source_not_adopted"] = row["adjacent_axle_context"]
	return result

func run() -> void:
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://load_protocol.json"))
	if not cfg is Dictionary or cfg.get("schema") != "orom.lr129.loaded-chassis-protocol/1":
		printerr("LR129_FAIL invalid or missing experiment protocol")
		quit(2)
		return
	scope = cfg
	setup = scope["setup"]
	bounds = scope["native_integrity_bounds"]
	var s := await static_matrix()
	print("LR129_STATIC_READY")
	var b := await stop_matrix()
	print("LR129_STOP_READY")
	var g := await slope_matrix()
	print("LR129_GRADE_READY")
	var c := await cleat_matrix()
	print("LR129_CLEAT_READY")
	var rows: Array[Dictionary] = []
	for row in scope["models"]:
		var key: String = row["id"]
		var baseline: Dictionary = s[key]
		var brakes: Dictionary = b[key]
		var relations := {}
		for load in modes_for(row):
			var dry: float = brakes[load]["dry"]["stop_distance_m"]
			var wet: float = brakes[load]["wet"]["stop_distance_m"]
			var gravel: float = brakes[load]["gravel"]["stop_distance_m"]
			# Direction is reported, not imposed on producer calibration.
			relations[load] = {"dry_shorter_than_wet":dry<wet,"dry_shorter_than_gravel":dry<gravel}
		relations["laden_minus_curb_hull_clearance_m"] = p(float(baseline["laden"]["body_hull_box_min_plane_clearance_m"])-
			float(baseline["curb"]["body_hull_box_min_plane_clearance_m"]))
		var out := {"id":key, "trim_id":row["trim_id"], "static":baseline, "brakes_80_kmh":brakes,
			"grade_10deg":g[key], "cleat":c[key], "relative_observations":relations}
		out["source_comparisons"] = source_context(row,out)
		rows.append(out)
	var runtime: String = land.get_world_3d().direct_space_state.get_class()
	ck(runtime == scope["backend"] and Engine.physics_ticks_per_second == int(scope["physics_hz"]), "actual pinned backend and physics cadence")
	var evidence := {
		"schema":"orom.lr129.native-loaded-chassis/1", "checks":tests, "execution_failures":fails, "models":rows,
		"engine":Engine.get_version_info()["string"], "native_backend":runtime, "physics_hz":Engine.physics_ticks_per_second,
		"predecessor_commit":scope["published_predecessor_commit"], "predecessor_tree":scope["published_predecessor_tree"],
		"scope":"detached synthetic native physics; centered mass-only stress, separate source-constrained ballast cases; not stock, real vehicle, device branding, or certification",
	}
	print("LR129_RECEIPT_BEGIN")
	print(JSON.stringify(evidence,"",true,true))
	quit(0 if fails.is_empty() else 1)
