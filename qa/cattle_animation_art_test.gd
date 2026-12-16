extends SceneTree
## Exact candidate rig proof without Main, renderer, or physics.
const Rig = preload("res://game/fauna_art/cattle_rig.gd")
const Animator = preload("res://game/fauna_art/cattle_animation.gd")
const Profiles = preload("res://game/fauna_art/cattle_profiles.gd")
const DT := 1.0 / 120.0
const WATCH := [3, 4, 5, 11, 12, 15, 16, 19, 21, 23, 25]

var checks := 0
var failures := 0
var measured: Array[Dictionary] = []

func _initialize() -> void:
	_main.call_deferred()

func _check(ok: bool, label: String, details: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label, " ", details)

func _main() -> void:
	var reference := {}
	for age: StringName in [&"adult", &"calf"]:
		for choice in range(4):
			var sample := _run_profile(age, choice)
			measured.append(sample)
			if choice == 0:
				reference[age] = sample
	var adult: Dictionary = reference[&"adult"]
	var calf: Dictionary = reference[&"calf"]
	_check(float(calf.stride_m) < float(adult.stride_m)*.74 and float(calf.cycles_hz) > float(adult.cycles_hz)*1.36,
		"same speed yields shorter and quicker calf gait", [adult.cycles_hz, calf.cycles_hz])
	var out := FileAccess.open("res://build/cattle-animation.json", FileAccess.WRITE)
	if out == null:
		_check(false, "private evidence directory exists")
	else:
		out.store_string(JSON.stringify({"checks": checks, "failures": failures, "profiles": measured,
			"scope": "Exact native Skeleton3D limb/pose bounds, not rendered gameplay, IK contacts, or device performance"}, "  "))
		out.close()
	print("CATTLE_ANIMATION ", checks-failures, "/", checks)
	quit(0 if failures == 0 else 1)

func _run_profile(age: StringName, choice: int) -> Dictionary:
	var rig := Rig.new()
	var distant := Rig.new()
	root.add_child(rig)
	root.add_child(distant)
	var planted_origin := Vector3(21., 3., -19.)
	rig.position = planted_origin
	var setup := rig.configure(age, choice, true) and distant.configure(age, choice, false)
	var animator := Animator.new()
	var far_animation := Animator.new()
	setup = setup and animator.configure(rig, .061) and far_animation.configure(distant, .061)
	var name_id := rig.morph_id
	_check(setup, name_id+" original near/far rigs bind to adapter")
	if not setup:
		rig.free()
		distant.free()
		return {"id": name_id, "stride_m": 0.0, "cycles_hz": 0.0}
	var anatomy: Dictionary = Profiles.get_profile(age, choice)
	var withers: float = anatomy.frame.y
	var rest_head := animator.muzzle_hint().y
	var idle_foot := rig.hoof_tips()
	var source := rig.skeleton
	var body := source.get_bone_pose_position(0)
	var phase := animator.cycle_phase()
	var n := animator.pose_publications()
	var obeys := not animator.configure(rig, .03) and not animator.advance(-.1, &"walk", .8)
	obeys = obeys and not animator.advance(.05, &"flap", .8) and not animator.advance(NAN, &"walk", .7)
	obeys = obeys and not animator.advance(.05, &"walk", INF) and not animator.advance(.05, &"drink", 0.0, NAN)
	obeys = obeys and animator.advance(0.0, &"rest")
	_check(obeys and n == animator.pose_publications() and phase == animator.cycle_phase()
		and body == source.get_bone_pose_position(0), name_id+" invalid and zero steps atomic")

	var speed := .79
	var order: Array[int] = []
	var support := animator.support_hint_mask()
	var gait_y: Array[float] = [0., 0., 0., 0.]
	var high_walk := 0.0
	var skim := 1.0
	var peak_hoof_jump := 0.0
	var seam_jump := 0.0
	var biggest_angle := 0.0
	var ready := true
	var far_agrees := true
	var max_foot_error := 0.0
	var last_hoof := idle_foot
	var last_phase := animator.cycle_phase()
	var last_pose := animator.pose_publications()
	var support_schedule := true
	for frame in range(648):
		ready = animator.advance(DT, &"walk", speed) and far_animation.advance(DT, &"walk", speed) and ready
		var hips := rig.hoof_tips()
		var far_hips := distant.hoof_tips()
		if animator.pose_publications() != last_pose:
			var support_now := animator.support_hint_mask()
			if frame > 158:
				for leg in range(4):
					var diff := hips[leg].distance_to(last_hoof[leg])
					var lifted := hips[leg].y - idle_foot[leg].y
					peak_hoof_jump = maxf(peak_hoof_jump, diff)
					seam_jump = maxf(seam_jump, diff) if animator.cycle_phase()<last_phase else seam_jump
					gait_y[leg] = maxf(gait_y[leg], lifted)
					max_foot_error = maxf(max_foot_error, absf(lifted)) if support_now & (1 << leg) else max_foot_error
					far_agrees = far_agrees and hips[leg].distance_to(far_hips[leg]) < .00001
					if support_now & (1 << leg) and not (support & (1 << leg)):
						order.append(leg)
				var count := 0
				for leg in range(4):
					if support_now & (1 << leg):
						count += 1
				support_schedule = support_schedule and count in [2, 3]
				high_walk = maxf(high_walk, source.get_bone_pose_position(0).y)
				skim = minf(skim, source.get_bone_pose_position(0).y)
			support = support_now
			last_hoof = hips
			last_phase = animator.cycle_phase()
			last_pose = animator.pose_publications()
			for bone: int in WATCH:
				var rot := source.get_bone_pose_rotation(bone)
				far_agrees = far_agrees and rot.is_equal_approx(distant.skeleton.get_bone_pose_rotation(bone))
				biggest_angle = maxf(biggest_angle, Quaternion.IDENTITY.angle_to(rot))
				ready = ready and rot.is_finite() and is_equal_approx(rot.length_squared(), 1.0)
	var four_beat := true
	var each_seen := 0
	var successor := [3, 2, 0, 1]
	for i in order.size():
		each_seen |= 1 << order[i]
		if i > 0:
			four_beat = four_beat and order[i] == successor[order[i-1]]
	var count_writes := animator.pose_publications() - n
	_check(ready and count_writes in [161, 162, 163] and biggest_angle < 1.46
		and rig.position == planted_origin and rig.get_child_count() == 2, name_id+" 30 Hz cap, bounded walk and no actor movement", [count_writes,biggest_angle])
	_check(four_beat and each_seen == 15 and order.size() >= 12 and support_schedule,
		name_id+" separate lateral four-beat support sequence", order)
	var raised := true
	for h: float in gait_y:
		raised = raised and h > withers*.055 and h < withers*.102
	_check(raised and max_foot_error < .008 and skim > -.19*withers and high_walk < .01,
		name_id+" measured stance height and four swing arcs", [gait_y,max_foot_error,skim])
	var frozen := source.get_bone_pose_rotation(12)
	rig.set_lod(false)
	var sticky_pose := frozen.is_equal_approx(source.get_bone_pose_rotation(12))
	rig.set_lod(true)
	_check(far_agrees and sticky_pose and seam_jump > .001 and seam_jump < .086 and peak_hoof_jump < .151,
		name_id+" near/far exact pose and continuous moving wrap", [seam_jump,peak_hoof_jump])

	var mouth_prev := animator.muzzle_hint()
	var hoof_prev := rig.hoof_tips()
	var muzzle_delta := 0.0
	var hoof_delta := 0.0
	var forage_low := 5.0
	var high_jaw := 0.0
	var lowest_jaw := 5.0
	var water := {}
	var postures: Array[StringName] = [&"forage", &"drink", &"drink", &"rest", &"idle"]
	var durations := [420, 330, 330, 360, 360]
	var rest_body := 0.0
	var min_joint := 1.0
	var deck_min := 1.0
	var knee_heights: Array[float] = []
	var far_posture_agrees := true
	for index in postures.size():
		var posture := postures[index]
		for frame in range(durations[index]):
			ready = animator.advance(DT, posture, 0.0, .25 if index == 1 else .66) and ready
			ready = far_animation.advance(DT, posture, 0.0, .25 if index == 1 else .66) and ready
			var mouth := animator.muzzle_hint()
			far_posture_agrees = far_posture_agrees and mouth.distance_to(far_animation.muzzle_hint()) < .00001
			far_posture_agrees = far_posture_agrees and source.get_bone_pose_position(0).distance_to(distant.skeleton.get_bone_pose_position(0)) < .00001
			var feet := rig.hoof_tips()
			muzzle_delta = maxf(muzzle_delta, mouth.distance_to(mouth_prev))
			mouth_prev = mouth
			for leg in range(4):
				hoof_delta = maxf(hoof_delta, feet[leg].distance_to(hoof_prev[leg]))
				deck_min = minf(deck_min, feet[leg].y)
			hoof_prev = feet
			if index == 0 and frame > 260:
				forage_low = minf(forage_low, mouth.y)
				var jaw_angle := Quaternion.IDENTITY.angle_to(source.get_bone_pose_rotation(5))
				high_jaw = maxf(high_jaw, jaw_angle)
				lowest_jaw = minf(lowest_jaw, jaw_angle)
			if index == 3:
				for bone: int in [12, 16, 21, 25]:
					min_joint = minf(min_joint, source.get_bone_global_pose(bone).origin.y)
		match index:
			1: water.low = mouth_prev.y
			2: water.high = mouth_prev.y
			3:
				rest_body = source.get_bone_pose_position(0).y
				for bone: int in [12, 16, 21, 25]:
					knee_heights.append(source.get_bone_global_pose(bone).origin.y)
	var final_body := source.get_bone_pose_position(0).y
	_check(ready and forage_low > .095 and forage_low < withers*.35
		and rest_head - forage_low > withers*.61 and high_jaw-lowest_jaw > .06,
		name_id+" sustained lowered grazing muzzle and separate jaw pulses", [forage_low,high_jaw-lowest_jaw])
	_check(float(water.low) > forage_low+.04 and float(water.high) > float(water.low)+.14
		and rest_head > float(water.high)+.11,
		name_id+" trough-height intention is distinct from forage and idle", [water,rest_head])
	var rear_tucks := knee_heights.size() == 4
	for j: float in knee_heights:
		rear_tucks = rear_tucks and j > .024 and j < .119
	_check(rear_tucks and min_joint > .022 and rest_body < -withers*.31 and rest_body > -withers*.39
		and final_body > -withers*.02 and mouth_prev.y > rest_head-.025,
		name_id+" staged knee/hock folding, rise and upright recovery", [rest_body, final_body, knee_heights, min_joint])
	_check(deck_min > -.009 and muzzle_delta < .096 and hoof_delta < .092 and rig.position == planted_origin,
		name_id+" smooth behavior transitions keep anchors above floor plane", [deck_min,muzzle_delta,hoof_delta])

	_check(far_posture_agrees, name_id+" same forage, trough, rest and rise pose across simultaneous LODs")
	var before_spike := animator.pose_publications()
	var old_cycle := animator.cycle_phase()
	var paused := animator.advance(300.0, &"walk", .8)
	var after_spike := animator.pose_publications()
	_check(paused and after_spike - before_spike == 1
		and absf(fposmod(animator.cycle_phase()-old_cycle, 1.0)-.8*.125/animator.stride_length_m()) < .00001,
		name_id+" suspension catch-up bounded to one pose and 125 ms")
	rig.free()
	distant.free()
	_check(not animator.advance(.2, &"idle"), name_id+" freed visual rig cannot be advanced")
	return {"id": name_id, "age": age, "stride_m": animator.stride_length_m(),
		"cycles_hz": speed/animator.stride_length_m(), "stance_error_m": max_foot_error, "swing_lift_m": gait_y,
		"seam_jump_m": seam_jump, "largest_hoof_sample_m": peak_hoof_jump, "published_in_5_4s": count_writes,
		"forage_muzzle_m": forage_low, "drink_muzzle_m": water, "pose_max_muzzle_delta_m": muzzle_delta,
		"pose_max_hoof_delta_m": hoof_delta, "rest_root_y_m": rest_body, "rest_knees_m": knee_heights}
