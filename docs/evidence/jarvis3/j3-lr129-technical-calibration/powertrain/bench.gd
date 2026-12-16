extends SceneTree
## LR-129 detached sustained speed/reproducibility bench. Neither producer is patched.
const PT := preload("lanes/powertrain/powertrain.gd")
const Frame := preload("lanes/powertrain/powertrain_input.gd")
const Readback := preload("lanes/powertrain/powertrain_output.gd")
const Catalog := preload("lanes/chassis/chassis_catalog.gd")
const RPM_PER_RAD_S := 60.0 / TAU
const AIR := 1.225
const ZERO_100 := 100.0 / 3.6
const SAMPLE_TIMES := [0,5,10,15,20,30,60,90,120,150,180,210,220,230,240]

class BenchChassis extends "lanes/chassis/road_chassis_3d.gd":
	var extra_cda_m2 := 0.0
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		super._integrate_forces(state)
		if extra_cda_m2 != 0.0:
			var horizontal := state.linear_velocity.slide(Vector3.UP)
			state.apply_central_force(-0.5 * 1.225 * extra_cda_m2 * horizontal.length() * horizontal)

class Rig:
	var id: StringName
	var case_id := "baseline"
	var car: BenchChassis
	var pt: PT
	var f: Frame
	var out: Readback
	var engine: Dictionary
	var geometry: Dictionary
	var auto := false
	var start := Vector3.ZERO
	var shift_to := 1
	var shift_age := 9.0
	var speed_prev := 0.0
	var zero_100_s := -1.0
	var top_raw := 0.0
	var top_count := 0
	var top_sum := 0.0
	var top_min := 1e9
	var top_max := 0.0
	var top_start := 0.0
	var last_total_nm := 0.0
	var cumulative_distance_m := 0.0
	var max_abs_lateral_m := 0.0
	var shaft_error_rpm := 0.0
	var passed_frames := 0
	var stall_frames := 0
	var limiter_frames := 0
	var prev_gear := -9
	var samples: Array[Dictionary] = []
	var shifts: Array[Dictionary] = []

var failures: Array[String] = []
var hz := 60
var dt := 1.0 / 60.0
var negative := ""
var plan: Dictionary
var motors: Array[Rig] = []
var backend := ""

func _initialize() -> void:
	call_deferred("main")

func tick_error(ok: bool, why: String) -> void:
	if not ok and not failures.has(why):
		failures.append(why)

func q(n: float, places := 0.00001) -> float:
	return snappedf(n, places)

func build(id: StringName, case_id: String) -> Rig:
	var r := Rig.new()
	r.id = id
	r.case_id = case_id
	r.pt = PT.new()
	tick_error(r.pt.configure(id), "exact engine setup "+str(id))
	r.engine = r.pt.metadata()
	r.geometry = Catalog.get_spec(String(id))
	r.auto = r.engine["gearbox"] == "automatic"
	r.f = Frame.new()
	r.f.delta_s = dt
	r.car = BenchChassis.new()
	tick_error(r.car.configure(String(id), "model", r.engine["trim_id"]), "exact engine to chassis trim "+str(id))
	var cda := float(r.geometry["cda"])
	if case_id == "cda_low":
		r.car.extra_cda_m2 = cda * (float(plan.sensitivity.common_independent_test_only_cdA_scale[0])-1.0)
	if case_id == "cda_high":
		r.car.extra_cda_m2 = cda * (float(plan.sensitivity.common_independent_test_only_cdA_scale[1])-1.0)
	# Center coordinates start at local x=0 for stable lateral error; lanes do not overlap.
	var bay := Node3D.new()
	bay.position.x = float(motors.size()) * 26.0
	var course_m := float(plan.common_course.flat_dry_track_m)
	var deck := StaticBody3D.new()
	deck.collision_layer = 1
	deck.collision_mask = 0
	deck.position = Vector3(0.0,-0.5,-course_m*0.5 + 10.0)
	deck.set_meta(&"road_surface","dry_asphalt")
	var def := BoxShape3D.new()
	def.size = Vector3(23.0,1.0,course_m)
	var shape := CollisionShape3D.new()
	shape.shape = def
	deck.add_child(shape)
	bay.add_child(deck)
	r.car.position.y = r.car.get_spawn_origin_height_m() + 0.008
	bay.add_child(r.car)
	root.add_child(bay)
	motors.append(r)
	return r

func coupling(r: Rig, phase: String, age: float) -> void:
	var wheels: PackedFloat64Array = r.car.get_wheel_angular_speed_rad_s()
	var shares: PackedFloat64Array = r.car.get_driven_wheel_shares()
	var reported: Dictionary = r.car.get_telemetry()
	var mean := 0.0
	for i in range(4):
		mean += wheels[i]*shares[i]
	var wheel_feedback := r.car.get_driven_wheel_angular_speed_rad_s()
	var speed := r.car.get_longitudinal_speed_mps()
	tick_error(absf(wheel_feedback-mean)<1e-8,"weighted actual driven feedback")
	if not reported.is_empty():
		var previous_slots: PackedFloat64Array = reported["wheel_torque_nm"]
		for i in range(4):
			tick_error(absf(previous_slots[i]-r.last_total_nm*shares[i])<1e-5,"single signed wheel torque delivery")
	r.f.vehicle_speed_mps = speed
	r.f.wheel_rad_s = wheel_feedback
	r.f.automatic_range = 0
	r.f.manual_gear = 0
	r.f.clutch_engagement = 0.0
	r.f.throttle = 0.0
	r.f.service_brake = 1.0
	r.f.crank_parasitic_nm = 0.0
	if phase == "prelaunch" and not r.auto:
		var last_rpm := r.out.engine_rpm if r.out != null else float(r.engine["idle_rpm"])
		r.f.throttle = clampf(0.09 + (float(plan.common_course.manual_prelaunch_rpm)-last_rpm)/1800.0,0.03,0.78)
		r.f.manual_gear = 1
	if phase == "sprint":
		r.f.service_brake = 0.0
		r.f.throttle = 1.0
		if r.case_id == "crank_loss":
			r.f.crank_parasitic_nm = float(plan.sensitivity.common_independent_test_only_crank_loss_nm)
		if r.auto:
			r.f.automatic_range = 1
		else:
			var open_s := float(plan.common_course.manual_shift_clutch_open_s)
			var reengage_s := float(plan.common_course.manual_shift_engagement_s)
			var shift_rpm := minf(float(r.engine["limiter_rpm"])-250.0,float(r.engine["power_rpm"])+420.0)
			r.shift_age += dt
			if r.out != null and r.out.engine_rpm > shift_rpm and r.shift_to < r.engine["gear_ratios"].size() and r.shift_age > 0.70 and age > 0.6:
				r.shift_to += 1
				r.shift_age = 0.0
			r.f.manual_gear = r.shift_to
			r.f.clutch_engagement = minf(smoothstep(0.0,float(plan.common_course.manual_launch_engagement_s),age),
				smoothstep(open_s,open_s+reengage_s,r.shift_age))
			r.f.throttle *= lerpf(0.30,1.0,r.f.clutch_engagement)
	if negative == "wheel_feedback" and phase == "sprint":
		r.f.wheel_rad_s = speed / float(r.geometry["radius"])
	r.out = r.pt.tick(r.f)
	if not r.out.ok or not is_finite(r.out.drive_torque_nm) or not is_finite(r.out.engine_rpm):
		tick_error(false,"valid response "+str(r.id)+" "+str(r.out.error))
		return
	var expected_rpm := mean*r.pt.ratio_for(r.out.gear)*RPM_PER_RAD_S
	r.shaft_error_rpm = maxf(r.shaft_error_rpm,absf(expected_rpm-r.out.shaft_rpm))
	tick_error(r.shaft_error_rpm<=float(plan.gates.native_shaft_formula_max_rpm_delta),"actual wheel and shaft RPM linkage")
	r.car.set_driver_inputs(0.0,r.f.service_brake,0.0,"dry_asphalt",0.0)
	r.last_total_nm = r.out.drive_torque_nm
	var multiplier := 2.0 if negative=="duplicate_torque" and phase=="sprint" else 1.0
	tick_error(r.car.set_total_wheel_drive_torque_nm(r.last_total_nm*multiplier),"chassis accepted finite torque")
	if phase != "sprint":
		return
	r.passed_frames += 1
	r.stall_frames += int(r.out.stalled)
	r.limiter_frames += int(r.out.limiter)
	var distance := r.car.position-r.start
	r.cumulative_distance_m = -distance.z
	r.max_abs_lateral_m = maxf(r.max_abs_lateral_m,absf(distance.x))
	tick_error(absf(distance.x)<8.0 and -distance.z < float(plan.common_course.flat_dry_track_m)-20.0 and r.car.position.y>0.15,"no course edge or lateral escape")
	if age>0.5:
		for wi in reported.get("wheels",[]):
			tick_error(bool(wi["grounded"]),"four contacts on level course")
		tick_error(int(reported.get("hull_contacts",0))==0,"no hull contact on level course")
	if r.zero_100_s<0.0 and speed>=ZERO_100 and r.speed_prev<ZERO_100:
		r.zero_100_s = age-dt+dt*(ZERO_100-r.speed_prev)/(speed-r.speed_prev)
	r.speed_prev = speed
	var kmh := speed*3.6
	r.top_raw = maxf(r.top_raw,kmh)
	if age>220.0:
		if r.top_count==0:
			r.top_start=kmh
		r.top_count+=1
		r.top_sum+=kmh
		r.top_min=minf(r.top_min,kmh)
		r.top_max=maxf(r.top_max,kmh)
	var total_cda: float = float(r.geometry["cda"])+r.car.extra_cda_m2
	if r.prev_gear!=r.out.gear or int(round(age*hz))%hz==0 and int(round(age)) in SAMPLE_TIMES:
		var traction_n := 0.0
		var contact_normals_n := 0.0
		for wi in reported.get("wheels",[]):
			traction_n+=float(wi["longitudinal_force_n"])
			contact_normals_n+=float(wi["load_n"])
		var sample := {
			"time_s":q(age),"speed_kmh":q(kmh),"gear":r.out.gear,"engine_rpm":q(r.out.engine_rpm),
			"shaft_rpm":q(r.out.shaft_rpm),"wheel_rad_s":q(mean),
			"wheel_torque_nm":q(r.out.drive_torque_nm),"wheel_power_kw":q(r.out.drive_torque_nm*mean/1000.0),
			"crank_net_power_kw":q(r.out.crank_torque_nm*r.out.engine_rpm/RPM_PER_RAD_S/1000.0),
			"contact_traction_n":q(traction_n),"contact_normals_n":q(contact_normals_n),
			"drag_n":q(0.5*AIR*total_cda*pow(r.car.linear_velocity.slide(Vector3.UP).length(),2.0)),
			"converter_lock":q(r.out.converter_lock),"converter_torque_ratio":q(r.out.converter_torque_ratio),
			"wheel_to_body_slip_fraction":q((mean*float(r.geometry["radius"])-speed)/maxf(speed,1.65))
		}
		if r.prev_gear!=r.out.gear:
			r.shifts.append(sample)
		else:
			r.samples.append(sample)
	r.prev_gear=r.out.gear

func summary(r: Rig) -> Dictionary:
	var coast := r.samples[-1] if not r.samples.is_empty() else {}
	var converged := r.top_count == 20*hz and r.top_max-r.top_min<=0.5 and absf(r.speed_prev*3.6-r.top_start)<=0.3
	return {
		"trial":r.case_id,"zero_100_s":q(r.zero_100_s),"top_kmh":q(r.top_sum/maxi(1,r.top_count)) if converged else null,
		"max_observed_kmh":q(r.top_raw),"top_window_delta_kmh":q(r.top_max-r.top_min),
		"top_window_endpoint_delta_kmh":q(r.speed_prev*3.6-r.top_start),"top_samples":r.top_count,
		"top_gear":r.out.gear,"top_engine_rpm":q(r.out.engine_rpm),"top_shaft_rpm":q(r.out.shaft_rpm),
		"top_wheel_rad_s":q(r.f.wheel_rad_s),"top_power_kw":coast.get("wheel_power_kw"),
		"distance_m":q(r.cumulative_distance_m),"max_abs_lateral_m":q(r.max_abs_lateral_m),
		"max_shaft_error_rpm":q(r.shaft_error_rpm),"frames":r.passed_frames,
		"stall_frames":r.stall_frames,"limiter_frames":r.limiter_frames,
		"mass_kg":r.car.mass,"tire_rolling_radius_m":r.geometry["radius"],
		"nominal_dry_rr_c":q(0.012*float(r.geometry["rolling_factor"])),
		"cda_m2":q(float(r.geometry["cda"])+r.car.extra_cda_m2),
		"extra_crank_loss_nm":q(r.f.crank_parasitic_nm),"samples":r.samples,"shifts":r.shifts
	}

func characterize(r: Rig) -> Dictionary:
	var s := r.engine
	var ratios: Array[float] = []
	for gear in range(-1,s["gear_ratios"].size()+1):
		ratios.append(q(r.pt.ratio_for(gear)))
	var samples: Array[Dictionary] = []
	var rr: Array[float] = [float(s["idle_rpm"]),float(s["peak_torque_rpm"]),float(s["power_rpm"]),float(s["limiter_rpm"])]
	for rpm in range(1000,int(s["limiter_rpm"]),500):
		if not rr.has(float(rpm)):
			rr.append(float(rpm))
	rr.sort()
	for rpm in rr:
		var nm := r.pt.net_torque_at(rpm)
		samples.append({"rpm":rpm,"net_crank_nm":q(nm),"shaft_power_kw":q(nm*rpm/RPM_PER_RAD_S/1000.0)})
	var pk_nm := r.pt.net_torque_at(float(s["peak_torque_rpm"]))
	var pk_kw := r.pt.net_torque_at(float(s["power_rpm"]))*float(s["power_rpm"])/RPM_PER_RAD_S/1000.0
	tick_error(absf(pk_nm/float(s["peak_torque_nm"])-1.0)<=float(plan.gates.peak_rated_torque_relative),"calibration torque anchor")
	tick_error(absf(pk_kw/float(s["power_kw"])-1.0)<=float(plan.gates.peak_rated_power_relative),"calibration power anchor")
	return {"gear_ratios":s["gear_ratios"],"reverse_ratio_magnitude":s["reverse_ratio"],"final_drive":s["final_drive"],
		"transfer_high":s["transfer_high"],"signed_total_ratios_neg1_through_top":ratios,"calibration_curve":samples,
		"peak_nm_at_rated_torque_rpm":q(pk_nm),"power_kw_at_rated_power_rpm":q(pk_kw),
		"rated_torque_rpm":s["peak_torque_rpm"],"rated_power_rpm":s["power_rpm"],"limiter_rpm":s["limiter_rpm"],
		"calibrated_wot_axle_efficiency":s["efficiency"],"drive_layout":s["drive_layout"]}

func main() -> void:
	var args := OS.get_cmdline_user_args()
	hz = int(args[0]) if not args.is_empty() else 60
	negative = args[1] if args.size()>1 else ""
	if hz not in [60,120] or negative not in ["","duplicate_torque","wheel_feedback"]:
		quit(3)
		return
	Engine.physics_ticks_per_second = hz
	dt = 1.0 / hz
	plan = JSON.parse_string(FileAccess.get_file_as_string("res://plan.json"))
	for id in PT.MODELS:
		if negative.is_empty() or id==&"mercedes_s_class_1999":
			build(id,"baseline")
	if hz==60 and negative.is_empty():
		for id in plan.sensitivity.models:
			for kind in ["cda_low","cda_high","crank_loss"]:
				build(StringName(id),kind)
	# Ensure observer has one complete telemetry frame before checking previous torque.
	await physics_frame
	await physics_frame
	backend = root.world_3d.direct_space_state.get_class()
	tick_error(backend=="JoltPhysicsDirectSpaceState3D","native Jolt backend")
	for phase in ["settle","prelaunch"]:
		var sec := float(plan.common_course.neutral_settle_s if phase=="settle" else plan.common_course.manual_prelaunch_s)
		for s in range(roundi(sec*hz)):
			for r in motors:
				coupling(r,phase,float(s)*dt)
			await physics_frame
	for r in motors:
		r.start = r.car.position
		tick_error(absf(r.car.get_longitudinal_speed_mps())<0.02,"launch from settled stop")
	var sprint := int(plan.common_course.sprint_duration_s) if negative.is_empty() else 2
	for frame in range(0,hz*sprint+1):
		for r in motors:
			coupling(r,"sprint",float(frame)/float(hz))
		if not failures.is_empty() and not negative.is_empty():
			break
		if frame<hz*sprint:
			await physics_frame
	var baseline := {}
	var sensitivity := {}
	if negative.is_empty():
		for r in motors:
			tick_error(r.zero_100_s>0.0 and r.top_raw>=100.0,"complete measurable acceleration "+str(r.id))
			tick_error(r.stall_frames==0,"no WOT stall "+str(r.id))
			var data := summary(r)
			if r.case_id=="baseline":
				baseline[String(r.id)] = {"trim_id":r.engine["trim_id"],"bench":data,"native_powertrain":characterize(r)}
			else:
				if not sensitivity.has(String(r.id)):
					sensitivity[String(r.id)] = {}
				sensitivity[String(r.id)][r.case_id] = data
	print("LR129_SPEED ",JSON.stringify({"backend":backend,"hz":hz,"negative":negative,
		"failures":failures,"observations":baseline,"diagnostics":sensitivity}))
	quit(0 if failures.is_empty() else 2)
