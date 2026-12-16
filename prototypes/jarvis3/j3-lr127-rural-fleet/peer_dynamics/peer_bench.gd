extends SceneTree

const Chassis := preload("lanes/chassis/road_chassis_3d.gd")
const PT := preload("lanes/powertrain/powertrain.gd")
const Frame := preload("lanes/powertrain/powertrain_input.gd")
const Output := preload("lanes/powertrain/powertrain_output.gd")
const DT := 1.0 / 60.0
const RPM := 60.0 / TAU
const QUARTER := 402.336
const V100 := 100.0 / 3.6

class Rig:
	var key: StringName
	var node: Node3D
	var car: Chassis
	var pt: PT
	var f: Frame
	var out: Output
	var spec: Dictionary
	var auto := false
	var start := Vector3.ZERO
	var course_fwd := Vector3.FORWARD
	var gear := 0
	var selected := 0
	var shift_left := 0.0
	var engaged_age := 0.0
	var prev_requested := 0.0
	var prev_was_routed := false
	var routing_errors := 0
	var sample_errors := 0
	var input_errors: Dictionary = {}
	var guard_counts: Dictionary = {}
	var due_to_late_feedback := 0
	var samples := 0
	var peak_feedback_omega := 0.0
	var peak_torque := 0.0
	var peak_coupling := 0.0
	var peak_load := 0.0
	var peak_long_force := 0.0
	var peak_normal_sum := 0.0
	var peak_partial_slip := 0.0
	var peak_converter := 1.0
	var peak_lock := 0.0
	var peak_rpm := 0.0
	var stalls := 0
	var prior_stalled := false
	var latch_count := 0
	var torque_active_ticks := 0
	var brake_work_ticks := 0
	var shift_trace: Array = []
	var trace: Array = []
	var max_torque_join_error := 0.0
	var max_feedback_join_error := 0.0
	var max_shaft_speed_error := 0.0
	var peak_friction_circle_over_n := 0.0

var bay: Node3D
var ordinal := 0
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func must(ok: bool, name: String) -> void:
	checks += 1
	if not ok and not failures.has(name):
		failures.append(name)
		printerr("PEER_FAIL ", name)

func number(x: float) -> float:
	return snappedf(x, 0.0001)

func wheel_data(r: Rig) -> Array:
	return r.car.get_telemetry().get("wheels", [])

func make_box(parent: Node3D, pose: Transform3D, size: Vector3, road: String) -> void:
	var sl := StaticBody3D.new()
	sl.collision_layer = 1
	sl.collision_mask = 0
	sl.transform = pose
	if not road.is_empty():
		sl.set_meta(&"road_surface", road)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	sl.add_child(collider)
	parent.add_child(sl)

func build(model: StringName, degrees := 0.0, road := "", sprint := false) -> Rig:
	var r := Rig.new()
	r.key = model
	r.pt = PT.new()
	must(r.pt.configure(model), String(model) + " exact powertrain config")
	r.spec = r.pt.metadata()
	r.auto = r.spec["gearbox"] == "automatic"
	r.car = Chassis.new()
	must(r.car.configure(String(model), "model", r.spec["trim_id"]), String(model) + " exact chassis/engine join")
	r.f = Frame.new()
	r.f.delta_s = DT
	r.node = Node3D.new()
	var columns := 8
	r.node.position = Vector3(float(ordinal % columns) * 84.0, 0.0,
		floorf(float(ordinal) / float(columns)) * (185.0 if not sprint else 920.0))
	ordinal += 1
	bay.add_child(r.node)
	var basis := Basis(Vector3.RIGHT, deg_to_rad(degrees))
	r.course_fwd = -basis.z
	var depth := 870.0 if sprint else 160.0
	var mid := r.course_fwd * (depth * 0.5 - 23.0) - basis.y * 0.5
	make_box(r.node, Transform3D(basis, mid), Vector3(70.0, 1.0, depth), road)
	r.car.transform = Transform3D(basis, basis.y * (r.car.get_spawn_origin_height_m() + 0.008))
	r.node.add_child(r.car)
	r.start = r.car.position
	return r

func reset_bays() -> void:
	if is_instance_valid(bay):
		bay.queue_free()
		await physics_frame
		await physics_frame
	bay = Node3D.new()
	root.add_child(bay)
	ordinal = 0

func coupled(r: Rig, steer: float, brake: float, wetness: float,
		diagnostic_multiplier := 1.0) -> Output:
	var car := r.car
	var telemetry := car.get_telemetry()
	var shares := car.get_driven_wheel_shares()
	var omegas := car.get_wheel_angular_speed_rad_s()
	var exact_mean := 0.0
	for w in range(4):
		exact_mean += shares[w] * omegas[w]
	var measured_mean := car.get_driven_wheel_angular_speed_rad_s()
	r.max_feedback_join_error = maxf(r.max_feedback_join_error, absf(exact_mean - measured_mean))
	r.peak_feedback_omega = maxf(r.peak_feedback_omega, absf(measured_mean))
	if r.prev_was_routed:
		var applied: PackedFloat64Array = telemetry["wheel_torque_nm"]
		var torque_sum := 0.0
		var this_error := 0.0
		for w in range(4):
			torque_sum += applied[w]
			this_error = maxf(this_error, absf(applied[w] - r.prev_requested * shares[w]))
		this_error = maxf(this_error, absf(torque_sum - r.prev_requested))
		r.max_torque_join_error = maxf(r.max_torque_join_error, this_error)
		if this_error > 0.00001:
			r.routing_errors += 1
	r.f.wheel_rad_s = measured_mean
	r.f.vehicle_speed_mps = car.get_longitudinal_speed_mps()
	r.f.service_brake = brake
	r.out = r.pt.tick(r.f)
	var q := r.out
	r.samples += 1
	if not q.ok or not is_finite(q.drive_torque_nm) or not is_finite(q.engine_rpm):
		r.input_errors[String(q.error)] = int(r.input_errors.get(String(q.error), 0)) + 1
		r.sample_errors += 1
		if absf(measured_mean) > 350.0:
			r.due_to_late_feedback += 1
	if not q.guard.is_empty():
		var g := String(q.guard)
		r.guard_counts[g] = int(r.guard_counts.get(g, 0)) + 1
	var torque := q.drive_torque_nm if q.ok and is_finite(q.drive_torque_nm) else 0.0
	car.set_driver_inputs(steer, brake, 0.0, "dry_asphalt", wetness)
	var accepted := car.set_total_wheel_drive_torque_nm(torque * diagnostic_multiplier)
	if not accepted:
		r.routing_errors += 1
	r.prev_requested = torque
	r.prev_was_routed = true
	r.peak_torque = maxf(r.peak_torque, absf(torque))
	r.torque_active_ticks += int(absf(torque) > 1.0)
	r.peak_coupling = maxf(r.peak_coupling, absf(q.coupling_torque_nm))
	r.peak_load = maxf(r.peak_load, q.engine_load)
	r.peak_rpm = maxf(r.peak_rpm, q.engine_rpm)
	r.peak_converter = maxf(r.peak_converter, q.converter_torque_ratio)
	r.peak_lock = maxf(r.peak_lock, q.converter_lock)
	if r.f.clutch_engagement > 0.04 and r.f.clutch_engagement < 0.95:
		r.peak_partial_slip = maxf(r.peak_partial_slip, absf(q.clutch_slip))
	r.latch_count += int(q.limiter)
	r.brake_work_ticks += int(q.engine_braking and torque * measured_mean < -0.5)
	if q.stalled and not r.prior_stalled:
		r.stalls += 1
	r.prior_stalled = q.stalled
	if q.ok:
		var expected_shaft := measured_mean * r.pt.ratio_for(q.gear) * RPM
		r.max_shaft_speed_error = maxf(r.max_shaft_speed_error, absf(expected_shaft - q.shaft_rpm))
	var wheels := wheel_data(r)
	var f_sum := 0.0
	var n_sum := 0.0
	for w in wheels:
		f_sum += float(w["longitudinal_force_n"])
		n_sum += float(w["load_n"])
		r.peak_friction_circle_over_n = maxf(r.peak_friction_circle_over_n,
			Vector2(w["longitudinal_force_n"], w["lateral_force_n"]).length() - float(w["load_n"]) * float(w["mu"]))
	r.peak_long_force = maxf(r.peak_long_force, absf(f_sum))
	r.peak_normal_sum = maxf(r.peak_normal_sum, n_sum)
	if r.shift_trace.is_empty() or int(r.shift_trace[-1]["gear"]) != q.gear:
		r.shift_trace.append({
			"time_s": number(r.samples * DT), "gear": q.gear, "rpm": number(q.engine_rpm),
			"body_mps": number(r.f.vehicle_speed_mps), "total_torque_nm": number(torque),
		})
	return q

func neutral(r: Rig, brake := 1.0) -> void:
	r.f.manual_gear = 0
	r.f.automatic_range = 0
	r.f.clutch_engagement = 0.0
	r.f.throttle = 0.0
	coupled(r, 0.0, brake, 0.0)

func prelaunch(r: Rig, target_rpm: float) -> void:
	if r.auto:
		neutral(r)
		return
	r.f.manual_gear = 1
	r.f.clutch_engagement = 0.0
	var sensed := r.out.engine_rpm if is_instance_valid(r.out) else float(r.spec["idle_rpm"])
	r.f.throttle = clampf(0.09 + (target_rpm - sensed) / 1800.0, 0.03, 0.78)
	coupled(r, 0.0, 1.0, 0.0)

func forward_selector(r: Rig, elapsed: float, throttle: float, shift_allowed: bool) -> void:
	r.f.automatic_range = 1
	r.f.throttle = throttle
	if r.auto:
		return
	if r.selected <= 0:
		r.selected = 1
	var rpm := r.out.engine_rpm if is_instance_valid(r.out) else float(r.spec["idle_rpm"])
	var idle := float(r.spec["idle_rpm"])
	var predicted_shaft := maxf(0.0, r.car.get_driven_wheel_angular_speed_rad_s()) * r.pt.ratio_for(r.selected) * RPM
	r.engaged_age += DT
	if r.shift_left <= 0.0 and shift_allowed and r.selected < r.spec["gear_ratios"].size():
		var next := r.selected + 1
		var next_shaft := maxf(0.0, r.car.get_driven_wheel_angular_speed_rad_s()) * r.pt.ratio_for(next) * RPM
		if elapsed > 1.1 and r.engaged_age > 0.65 and predicted_shaft > minf(float(r.spec["limiter_rpm"]) - 280.0, float(r.spec["power_rpm"]) + 500.0) and next_shaft > idle * 1.45:
			r.selected = next
			r.shift_left = 0.29
			r.engaged_age = 0.0
	r.f.manual_gear = r.selected
	if r.shift_left > 0.0:
		r.shift_left = maxf(0.0, r.shift_left - DT)
		var blend := clampf((0.19 - r.shift_left) / 0.19, 0.0, 1.0)
		r.f.clutch_engagement = blend
		r.f.throttle *= blend
	elif elapsed < 2.35 and predicted_shaft < idle * 1.44:
		var demand := lerpf(0.25, 0.91, clampf(elapsed / 1.6, 0.0, 1.0))
		r.f.clutch_engagement = demand * clampf((rpm - idle * 0.54) / (idle * 1.25), 0.16, 1.0)
	else:
		r.f.clutch_engagement = 1.0

func bridge_summary(r: Rig, require_clean := true) -> Dictionary:
	if require_clean:
		must(r.routing_errors == 0 and r.max_torque_join_error < 0.00001, String(r.key) + " exact one-time torque split")
		must(r.max_feedback_join_error < 0.00001 and r.max_shaft_speed_error < 0.00005, String(r.key) + " signed wheel-speed return")
		must(r.peak_friction_circle_over_n < 0.01, String(r.key) + " combined native force inside grip bound")
	return {
		"model": String(r.key), "trim_id": r.spec["trim_id"], "samples": r.samples,
		"routing_errors": r.routing_errors, "powertrain_input_errors": r.input_errors,
		"powertrain_invalid_samples": r.sample_errors, "samples_outside_powertrain_wheel_omega_limit": r.due_to_late_feedback,
		"peak_abs_omega_rad_s": number(r.peak_feedback_omega),
		"peak_total_requested_torque_nm": number(r.peak_torque), "peak_coupling_torque_nm": number(r.peak_coupling),
		"peak_engine_load": number(r.peak_load), "peak_body_longitudinal_tire_force_n": number(r.peak_long_force),
		"peak_total_normal_load_n": number(r.peak_normal_sum), "peak_partial_clutch_slip_rad_s": number(r.peak_partial_slip),
		"peak_converter_torque_ratio": number(r.peak_converter), "peak_converter_lock": number(r.peak_lock),
		"peak_rpm": number(r.peak_rpm), "limit_ticks": r.latch_count, "stall_events": r.stalls,
		"wheel_overrun_ticks": r.brake_work_ticks, "nonzero_torque_ticks": r.torque_active_ticks,
		"max_torque_sum_or_slot_error_nm": number(r.max_torque_join_error),
		"max_weighted_wheel_speed_error_rad_s": number(r.max_feedback_join_error),
		"max_shaft_rpm_error": number(r.max_shaft_speed_error), "native_guard_counts": r.guard_counts,
		"shift_trace": r.shift_trace, "peak_friction_circle_over_n": number(r.peak_friction_circle_over_n),
	}

func crop_cross(last_value: float, value: float, target: float, t: float) -> float:
	return t - DT + DT * clampf((target - last_value) / maxf(1e-9, value - last_value), 0.0, 1.0)

func sprint() -> Array[Dictionary]:
	await reset_bays()
	var cars: Array[Rig] = []
	var m: Array[Dictionary] = []
	for model in PT.MODELS:
		var r := build(model, 0.0, "", true)
		cars.append(r)
		m.append({"previous_speed": 0.0, "previous_dist": 0.0, "peak_mps": 0.0,
			"t_60": -1.0, "t_100": -1.0, "quarter_s": -1.0, "quarter_mps": -1.0,
			"done": false, "finish_m": 0.0, "prelaunch_rpm": 0.0})
	for pre in range(48):
		await physics_frame
		for r in cars:
			prelaunch(r, 2.35 * float(r.spec["idle_rpm"]))
	for i in range(cars.size()):
		m[i]["prelaunch_rpm"] = cars[i].out.engine_rpm
		m[i]["start"] = cars[i].car.position
	var update_n := 0
	var finished := 0
	while update_n < 2700 and finished < cars.size():
		await physics_frame
		update_n += 1
		var time := update_n * DT
		for i in range(cars.size()):
			var r := cars[i]
			var e := m[i]
			if e["done"]:
				neutral(r, 1.0)
				continue
			var before_speed: float = e["previous_speed"]
			var before_dist: float = e["previous_dist"]
			var speed := r.car.get_longitudinal_speed_mps()
			var start: Vector3 = e["start"]
			var distance := (r.car.position - start).dot(r.course_fwd)
			e["peak_mps"] = maxf(e["peak_mps"], speed)
			if e["t_60"] < 0.0 and speed >= 60.0 / 3.6:
				e["t_60"] = crop_cross(before_speed, speed, 60.0 / 3.6, time)
			if e["t_100"] < 0.0 and speed >= V100:
				e["t_100"] = crop_cross(before_speed, speed, V100, time)
			if e["quarter_s"] < 0.0 and distance >= QUARTER:
				e["quarter_s"] = crop_cross(before_dist, distance, QUARTER, time)
				e["quarter_mps"] = speed
			e["finish_m"] = distance
			e["previous_speed"] = speed
			e["previous_dist"] = distance
			if update_n % 120 == 0:
				r.trace.append([number(time), number(distance), number(3.6 * speed), number(r.out.engine_rpm), r.out.gear,
					number(r.out.drive_torque_nm), number(r.out.engine_load), number(r.out.clutch_slip)])
			if (float(e["quarter_s"]) >= 0.0 and float(e["t_100"]) >= 0.0) or distance >= 800.0:
				e["done"] = true
				finished += 1
				neutral(r, 1.0)
			else:
				forward_selector(r, time, 1.0, true)
				coupled(r, 0.0, 0.0, 0.0)
	var result: Array[Dictionary] = []
	for i in range(cars.size()):
		var r := cars[i]
		var e := m[i]
		must(e["t_60"] > 0.0 and r.peak_load > 0.2 and r.peak_long_force > 1000.0, String(r.key) + " real launch causal speed/force/load")
		must(e["t_100"] > 5.0 and e["t_100"] < 30.0 and e["quarter_s"] > 12.0
			and e["quarter_s"] < 31.0 and r.sample_errors == 0 and r.stalls == 0,
			String(r.key) + " bounded uncensored straight witnesses, no sample/stall fault")
		var forward_gears := []
		for change in r.shift_trace:
			if change["gear"] > 0:
				forward_gears.append(change["gear"])
		var sequential := forward_gears.size() >= 3
		for gear_index in range(forward_gears.size()):
			sequential = sequential and forward_gears[gear_index] == gear_index + 1
		must(sequential, String(r.key) + " measured loaded upshifts with no skips or hunted reversals")
		must(r.peak_coupling > 70.0 and (r.peak_converter > 1.7 if r.auto else r.peak_partial_slip > 15.0),
			String(r.key) + " actual clutch-slip or converter multiplication under load")
		var row := bridge_summary(r)
		row.merge({
			"prelaunch_rpm": number(e["prelaunch_rpm"]), "distance_at_end_m": number(e["finish_m"]),
			"t_60_kmh_s": number(e["t_60"]), "t_100_kmh_s": number(e["t_100"]),
			"quarter_402_336_m_s": number(e["quarter_s"]), "quarter_trap_kmh": number(e["quarter_mps"] * 3.6) if e["quarter_mps"] >= 0.0 else -1.0,
			"peak_measured_kmh": number(e["peak_mps"] * 3.6),
			"complete_both_metrics": e["quarter_s"] >= 0.0 and e["t_100"] >= 0.0,
			"coarse_trace_columns": ["s", "m", "kmh", "rpm", "gear", "total_nm", "load", "clutch_slip_rad_s"],
			"coarse_trace": r.trace,
		})
		result.append(row)
	print("PEER_SPRINT_READY")
	return result

func warm_pairs(cases: Array, frames: int) -> void:
	for _n in range(frames):
		await physics_frame
		for pair in cases:
			for r in pair["rigs"]:
				prelaunch(r, 1.95 * float(r.spec["idle_rpm"]))

func position_distance(from: Vector3, r: Rig) -> float:
	return (r.car.position - from).dot(r.course_fwd)

func heading(r: Rig) -> float:
	var fwd := -r.car.transform.basis.z
	return atan2(fwd.x, -fwd.z)

func surface_probe(r: Rig) -> float:
	var summed := 0.0
	var count := 0
	for w in wheel_data(r):
		if w["grounded"]:
			summed += float(w["mu"])
			count += 1
	return summed / maxf(1, float(count))

func turn_and_brake() -> Dictionary:
	await reset_bays()
	var cases: Array[Dictionary] = []
	for key in PT.MODELS:
		for mode in ["turn", "brake"]:
			var dry := build(key)
			var wet := build(key)
			cases.append({"key": key, "rigs": [dry, wet], "mode": mode, "state": "attack",
				"duration": 0, "launch_speeds": [], "start": [], "stop_distances": [-1.0, -1.0],
				"stop_ticks": [-1, -1], "mu": [-1.0, -1.0], "turns": [], "course_done": false})
	await warm_pairs(cases, 40)
	for n in range(1, 677):
		await physics_frame
		var done := 0
		var time := float(n) * DT
		for e in cases:
			var a: Rig = e["rigs"][0]
			var b: Rig = e["rigs"][1]
			if e["state"] == "done":
				neutral(a)
				neutral(b)
				done += 1
				continue
			if e["state"] == "attack" and (
					minf(a.car.get_longitudinal_speed_mps(), b.car.get_longitudinal_speed_mps()) >= 11.5 or n >= 420):
				e["state"] = "sweep"
				e["launch_speeds"] = [a.car.get_longitudinal_speed_mps(), b.car.get_longitudinal_speed_mps()]
				e["start"] = [a.car.position, b.car.position]
			if e["state"] == "attack":
				for r in e["rigs"]:
					forward_selector(r, time, 1.0, true)
					coupled(r, 0.0, 0.0, 0.0)
				continue
			e["duration"] += 1
			var t: int = e["duration"]
			if t == 20:
				e["mu"] = [surface_probe(a), surface_probe(b)]
			if e["mode"] == "turn" and t == 78:
				for r in e["rigs"]:
					var v: Rig = r
					e["turns"].append({
						"east_delta_m": number(v.car.position.x - float(e["start"][0].x if v == a else e["start"][1].x)),
						"long_mps": number(v.car.get_longitudinal_speed_mps()), "heading_rad": number(heading(v)),
						"brake_work_ticks": v.brake_work_ticks, "engine_running": v.out.engine_running,
					})
				e["state"] = "done"
				continue
			for i in range(2):
				var r: Rig = e["rigs"][i]
				if e["mode"] == "brake":
					var speed := r.car.get_longitudinal_speed_mps()
					if t > 1 and e["stop_ticks"][i] < 0 and speed < 0.38:
						e["stop_ticks"][i] = t
						e["stop_distances"][i] = position_distance(e["start"][i], r)
					r.f.clutch_engagement = 0.0
					r.f.throttle = 0.0
					coupled(r, 0.0, 1.0, float(i))
				else:
					r.f.throttle = 0.10
					coupled(r, 0.70, 0.0, float(i))
			if e["mode"] == "brake" and (mini(e["stop_ticks"][0], e["stop_ticks"][1]) >= 0 or t >= 215):
				e["state"] = "done"
		if done == cases.size():
			break
	var turns: Array[Dictionary] = []
	var brake: Array[Dictionary] = []
	for e in cases:
		var key := String(e["key"])
		var mode := String(e["mode"])
		var a: Rig = e["rigs"][0]
		var b: Rig = e["rigs"][1]
		var entry_a: float = e["launch_speeds"][0]
		var entry_b: float = e["launch_speeds"][1]
		var bridge_a := bridge_summary(a)
		var bridge_b := bridge_summary(b)
		must(absf(entry_a - entry_b) < 0.075 and minf(entry_a, entry_b) >= 11.5,
			key + " matched " + mode + " entry")
		must(e["mu"][0] > e["mu"][1] and e["mu"][1] > 0.0, key + " wet friction sampled in " + mode)
		must(a.sample_errors == 0 and b.sample_errors == 0, key + " no interface sample rejection during " + mode)
		var row := {"model": key, "trim_id": a.spec["trim_id"],
			"dry_wet_entry_mps": [number(entry_a), number(entry_b)],
			"dry_wet_mean_mu": [number(e["mu"][0]), number(e["mu"][1])],
			"dry_wet_bridge": [bridge_a, bridge_b],
		}
		if mode == "turn":
			var d: Dictionary = e["turns"][0]
			var w: Dictionary = e["turns"][1]
			must(d["heading_rad"] > 0.35 and w["heading_rad"] > 0.22
				and d["east_delta_m"] > w["east_delta_m"] + 0.20 and d["heading_rad"] > w["heading_rad"] + 0.025,
				key + " dry versus wet matched turn grip trend")
			row.merge({"dry": d, "wet": w, "wheel_angle_input": 0.70, "duration_s": 1.3})
			turns.append(row)
		else:
			var d: float = e["stop_distances"][0]
			var w: float = e["stop_distances"][1]
			must(d > 4.0 and w > d * 1.19 and w < 24.0, key + " dry versus wet brake-distance order")
			must(a.stalls == 0 and b.stalls == 0, key + " correct clutch-open matched brake avoids stall")
			row.merge({"dry_stop_m": number(d), "wet_stop_m": number(w),
				"dry_stop_s": number(float(e["stop_ticks"][0]) * DT),
				"wet_stop_s": number(float(e["stop_ticks"][1]) * DT), "manual_clutch_open_at_brake": not a.auto, "automatic_range_held_drive": a.auto})
			brake.append(row)
	print("PEER_SURFACES_READY")
	return {"turns": turns, "brake": brake}

func directional() -> Array[Dictionary]:
	await reset_bays()
	var cases: Array[Dictionary] = []
	for key in PT.MODELS:
		var rise := build(key, 10.0, "packed_dirt")
		var free := build(key, 10.0, "packed_dirt")
		var rev := build(key)
		cases.append({"key": key, "rise": rise, "free": free, "rev": rev,
			"rise_start": Vector3.ZERO, "free_start": Vector3.ZERO, "rev_start": Vector3.ZERO,
			"initial_rev": "", "grade_low": 0.0, "grade_high": 0.0, "rev_low": 0.0,
		})
	for _n in range(48):
		await physics_frame
		for e in cases:
			prelaunch(e["rise"], 2.1 * float(e["rise"].spec["idle_rpm"]))
			neutral(e["free"])
			neutral(e["rev"])
	for e in cases:
		e["rise_start"] = e["rise"].car.position
		e["free_start"] = e["free"].car.position
		e["rev_start"] = e["rev"].car.position
	for n in range(1, 202):
		await physics_frame
		var t := float(n) * DT
		for e in cases:
			var rise: Rig = e["rise"]
			var free: Rig = e["free"]
			var rev: Rig = e["rev"]
			forward_selector(rise, t, 0.82, false)
			coupled(rise, 0.0, 0.0, 0.35)
			neutral(free, 0.0)
			rev.f.manual_gear = -1
			rev.f.automatic_range = -1
			rev.f.throttle = 0.0 if n == 1 else 0.42
			rev.f.clutch_engagement = 0.0 if n == 1 else lerpf(0.24, 0.65, clampf(t / 1.3, 0.0, 1.0))
			var q := coupled(rev, 0.0, 0.30 if n == 1 else 0.0, 0.0)
			if n == 1:
				e["initial_rev"] = "reverse" if q.gear == -1 and q.guard.is_empty() else String(q.guard)
			e["grade_low"] = minf(e["grade_low"], rise.car.get_longitudinal_speed_mps())
			e["grade_high"] = maxf(e["grade_high"], rise.car.get_longitudinal_speed_mps())
			e["rev_low"] = minf(e["rev_low"], rev.car.get_longitudinal_speed_mps())
	var rows: Array[Dictionary] = []
	for e in cases:
		var key := String(e["key"])
		var rise: Rig = e["rise"]
		var free: Rig = e["free"]
		var rev: Rig = e["rev"]
		var climb_distance := position_distance(e["rise_start"], rise)
		var roll_distance := position_distance(e["free_start"], free)
		var rev_distance := position_distance(e["rev_start"], rev)
		must(climb_distance > 1.0 and roll_distance < -3.0 and e["grade_high"] > 1.0,
			key + " grade real climb vs same grade neutral rollback")
		must(e["initial_rev"] == "reverse" and rev_distance < -2.0 and e["rev_low"] < -1.6
			and rev.car.get_driven_wheel_angular_speed_rad_s() < -3.0 and rev.out.drive_torque_nm < 0.0,
			key + " native coupled reverse motion/torque/omega signs")
		must(rise.sample_errors == 0 and rev.sample_errors == 0, key + " no input fault on grade/reverse")
		rows.append({
			"model": key, "trim_id": rise.spec["trim_id"], "climb_10_degree_wet_packed_dirt_m": number(climb_distance),
			"neutral_rollback_m": number(roll_distance), "grade_signed_end_mps": number(rise.car.get_longitudinal_speed_mps()),
			"reverse_distance_m": number(rev_distance), "reverse_end_mps": number(rev.car.get_longitudinal_speed_mps()),
			"reverse_end_omega_rad_s": number(rev.car.get_driven_wheel_angular_speed_rad_s()),
			"reverse_end_torque_nm": number(rev.out.drive_torque_nm),
			"grade_bridge": bridge_summary(rise), "neutral_grade_bridge": bridge_summary(free),
			"reverse_bridge": bridge_summary(rev),
		})
	print("PEER_DIRECTION_READY")
	return rows

func clutch_control() -> Array[Dictionary]:
	await reset_bays()
	var cases: Array[Dictionary] = []
	for key in [&"opel_astra_g", &"vaz_2110"]:
		cases.append({"rigs": [build(key), build(key)], "dry_entry": [0.0, 0.0],
			"mode": "launch", "start_sample": 0, "first_stall": {}})
	await warm_pairs(cases, 43)
	for n in range(1, 470):
		await physics_frame
		for e in cases:
			var open: Rig = e["rigs"][0]
			var held: Rig = e["rigs"][1]
			if e["mode"] == "launch":
				var speed_open := open.car.get_longitudinal_speed_mps()
				var speed_held := held.car.get_longitudinal_speed_mps()
				if minf(speed_open, speed_held) >= 11.5 or n > 320:
					e["mode"] = "brake"
					e["start_sample"] = n
					e["dry_entry"] = [speed_open, speed_held]
				else:
					for r in e["rigs"]:
						forward_selector(r, float(n) * DT, 1.0, false)
						coupled(r, 0.0, 0.0, 0.0)
					continue
			open.f.clutch_engagement = 0.0
			held.f.clutch_engagement = 1.0
			open.f.throttle = 0.0
			held.f.throttle = 0.0
			coupled(open, 0.0, 1.0, 1.0)
			var o := coupled(held, 0.0, 1.0, 1.0)
			if e["first_stall"].is_empty() and o.stalled:
				e["first_stall"] = {
					"elapsed_since_brake_s": number(float(n - int(e["start_sample"])) * DT),
					"body_mps": number(held.f.vehicle_speed_mps), "wheel_rad_s": number(held.f.wheel_rad_s),
					"rpm": number(o.engine_rpm),
				}
	var rows: Array[Dictionary] = []
	for e in cases:
		var open: Rig = e["rigs"][0]
		var held: Rig = e["rigs"][1]
		var key := String(open.key)
		must(e["dry_entry"][0] >= 11.5 and e["dry_entry"][1] >= 11.5
			and absf(e["dry_entry"][0] - e["dry_entry"][1]) < 0.075, key + " matched clutch-control entry")
		must(open.stalls == 0 and open.out.engine_running and held.stalls > 0 and not held.out.engine_running,
			key + " engaged-clutch wet-braking stall vs open-clutch negative")
		must(e["first_stall"].get("body_mps", 0.0) > 0.38
			and absf(e["first_stall"].get("wheel_rad_s", INF)) < 7.0,
			key + " locked driven wheels can stall the engine while the body is still rolling")
		rows.append({
			"model": key, "enter_open_held_mps": [number(e["dry_entry"][0]), number(e["dry_entry"][1])],
			"first_held_clutch_stall": e["first_stall"], "open_clutch_stalls": open.stalls, "held_clutch_stalls": held.stalls,
			"open_clutch_bridge": bridge_summary(open), "held_clutch_bridge": bridge_summary(held),
		})
	return rows

func auto_cruise() -> Array[Dictionary]:
	await reset_bays()
	var cases: Array[Dictionary] = [
		{"car": build(&"mercedes_s_class_1999", 0.0, "", true), "cruise_at": 0, "held_lock": 0.0,
			"coast_low_nm": 0.0, "coast_braking_ticks": 0, "released_min_lock": 1.0, "gear_before": 0, "kickdown_min_gear": 9},
		{"car": build(&"toyota_prado_120", 0.0, "", true), "cruise_at": 0, "held_lock": 0.0,
			"coast_low_nm": 0.0, "coast_braking_ticks": 0, "released_min_lock": 1.0, "gear_before": 0, "kickdown_min_gear": 9},
	]
	for _n in range(32):
		await physics_frame
		for e in cases:
			neutral(e["car"])
	for n in range(1, 1230):
		await physics_frame
		for e in cases:
			var r: Rig = e["car"]
			var speed := r.car.get_longitudinal_speed_mps()
			if e["cruise_at"] == 0 and (speed > 24.0 or n >= 700):
				e["cruise_at"] = n
			var held := 0 if e["cruise_at"] == 0 else n - int(e["cruise_at"])
			var throttle := 1.0
			if e["cruise_at"] > 0:
				if held < 260:
					throttle = clampf(0.21 + (26.0 - speed) * 0.085, 0.10, 0.49)
				elif held < 342:
					throttle = 0.0
				elif held < 466:
					throttle = 0.97
				else:
					neutral(r)
					continue
			forward_selector(r, float(n) * DT, throttle, false)
			var q := coupled(r, 0.0, 0.0, 0.0)
			if held > 180 and held < 260:
				e["held_lock"] = maxf(e["held_lock"], q.converter_lock)
				e["gear_before"] = q.gear
			elif held >= 260 and held < 342:
				e["coast_low_nm"] = minf(e["coast_low_nm"], q.drive_torque_nm)
				e["coast_braking_ticks"] += int(q.engine_braking)
			elif held >= 342 and held < 466:
				e["released_min_lock"] = minf(e["released_min_lock"], q.converter_lock)
				e["kickdown_min_gear"] = mini(e["kickdown_min_gear"], q.gear)
	var rows: Array[Dictionary] = []
	for e in cases:
		var r: Rig = e["car"]
		must(e["held_lock"] > 0.9 and e["gear_before"] >= 3 and e["coast_low_nm"] < -25.0
			and e["coast_braking_ticks"] >= 15,
			String(r.key) + " coupled native lock-up produces overrun wheel braking")
		must(e["released_min_lock"] < 0.1 and e["kickdown_min_gear"] < e["gear_before"],
			String(r.key) + " coupled kickdown unlocks and selects lower gear")
		rows.append({"model": String(r.key), "cruise_locked_fraction": number(e["held_lock"]),
			"cruise_gear": e["gear_before"], "coast_min_wheel_nm": number(e["coast_low_nm"]),
			"coast_braking_ticks": e["coast_braking_ticks"], "kickdown_min_lock_fraction": number(e["released_min_lock"]),
			"kickdown_min_gear": e["kickdown_min_gear"], "bridge": bridge_summary(r)})
	return rows

func controls() -> Dictionary:
	await reset_bays()
	var manual := build(&"opel_astra_g")
	var automatic := build(&"mercedes_s_class_1999")
	var duplicate := build(&"vaz_2107")
	for _i in range(46):
		await physics_frame
		for r in [manual, automatic, duplicate]:
			prelaunch(r, 1.9 * float(r.spec["idle_rpm"]))
	for tick in range(1, 127):
		await physics_frame
		for r in [manual, automatic, duplicate]:
			forward_selector(r, float(tick) * DT, 0.81, false)
			coupled(r, 0.0, 0.0, 0.0, 2.0 if r == duplicate else 1.0)
	var negative := bridge_summary(duplicate, false)
	must(duplicate.routing_errors > 30 and duplicate.max_torque_join_error > 100.0,
		"negative control deliberately doubles total wheel torque and is detected by bridge witness")
	var out: Dictionary = {"deliberate_duplicate": negative}
	for r in [manual, automatic]:
		var v: Rig = r
		v.f.manual_gear = -1
		v.f.automatic_range = -1
		v.f.clutch_engagement = 0.0
		v.f.throttle = 0.0
		var speed := v.car.get_longitudinal_speed_mps()
		var q := coupled(v, 0.0, 0.30, 0.0)
		must(speed > 2.0 and q.guard == &"direction_interlock" and q.gear > 0,
			String(v.key) + " moving reverse request fails closed using observed body speed")
		out[String(v.key)] = {"speed_mps": number(speed), "guard": q.guard, "retained_gear": q.gear}
	return out

func run() -> void:
	var launches := await sprint()
	var surfaces := await turn_and_brake()
	var distinct_directions := await directional()
	var clutch := await clutch_control()
	var automatics := await auto_cruise()
	var falsifiers := await controls()
	var backend: String = bay.get_world_3d().direct_space_state.get_class()
	must(Engine.physics_ticks_per_second == 60 and backend == "JoltPhysicsDirectSpaceState3D", "live 60 Hz Jolt")
	var receipt := {
		"schema": "orom.lr127.peer-dynamics/1", "engine": Engine.get_version_info()["string"], "backend": backend,
		"checks": checks, "failures": failures, "tick_hz": Engine.physics_ticks_per_second,
		"sprint": launches, "matched_surfaces": surfaces, "directional": distinct_directions, "clutch_falsifier": clutch, "auto_cruise": automatics, "controls": falsifiers,
		"scope": "actual detached Godot/Jolt coupled on synthetic fixtures; uncalibrated human driver; not real vehicle, stock game, graphics or device FPS",
	}
	print("PEER_RECEIPT_BEGIN")
	print(JSON.stringify(receipt, "", true, true))
	quit(0 if failures.is_empty() else 1)
