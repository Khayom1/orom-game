extends RefCounted
## Original art-space gait and posture driver for one configured cattle rig.
## The caller owns movement, life-cycle cadence, footing and state authority.
const Rig = preload("res://game/fauna_art/cattle_rig.gd")
const Profiles = preload("res://game/fauna_art/cattle_profiles.gd")
const IDLE := &"idle"
const WALK := &"walk"
const FORAGE := &"forage"
const DRINK := &"drink"
const REST := &"rest"
const PUBLISH_STEP := 1.0 / 30.0
const MAX_SAMPLE_DT := .125
const MAX_WALK_MPS := 1.45
const LEGS := [11, 15, 19, 23] # FL, FR, RL, RR
const LAND_PHASE := [.24, .74, 0.0, .50] # left rear, left fore, right rear, right fore

var _rig: Rig
var _skeleton: Skeleton3D
var _joints: Array[Vector3] = []
var _angles := PackedVector3Array()
var _leg_a := PackedVector2Array()
var _leg_b := PackedVector2Array()
var _leg_c := PackedVector2Array()
var _leg_reach := PackedVector2Array()
var _stance := PackedFloat32Array()
var _hock := PackedFloat32Array()
var _muzzle := Vector3.ZERO
var _neck_base := Vector3.ZERO
var _withers := 0.0
var _barrel := 0.0
var _forage_drop := 0.0
var _calf := false
var _seed := 0.0
var _phase := 0.0
var _clock := 0.0
var _since_pose := 0.0
var _walk := 0.0
var _forage := 0.0
var _drink := 0.0
var _rest := 0.0
var _water := .36
var _writes := 0
var _planted := 15

func configure(rig: Rig, individual_phase: float = 0.0) -> bool:
	if _rig != null or not is_instance_valid(rig) or not is_instance_valid(rig.skeleton):
		return false
	if not is_finite(individual_phase):
		return false
	var anatomy: Dictionary = Profiles.get_profile(rig.cohort, rig.variant)
	if anatomy.is_empty() or rig.skeleton.get_bone_count() != Profiles.NAMES.size():
		return false
	for i in Profiles.NAMES.size():
		if rig.skeleton.get_bone_name(i) != Profiles.NAMES[i]:
			return false
	_rig = rig
	_skeleton = rig.skeleton
	_joints = Profiles.landmarks(anatomy)
	_neck_base = _skeleton.get_bone_rest(3).origin
	_withers = anatomy.frame.y
	_barrel = anatomy.frame.z
	_muzzle = Vector3(0.0, -float(anatomy.head) * .245, -float(anatomy.head) * .82)
	_calf = rig.cohort == &"calf"
	# Same visible grazing reach across differently proportioned morphs.
	# Solve the neutral lowered muzzle once; don't over-lower a long face.
	var low_muzzle_y := _joints[3].y - .007*_withers
	low_muzzle_y += (Basis(Vector3.RIGHT, -1.38) * (_joints[4] - _joints[3])).y
	low_muzzle_y += (Basis(Vector3.RIGHT, -1.57) * _muzzle).y
	_forage_drop = clampf(low_muzzle_y - _withers*(.25 if _calf else .18), .19*_withers, .38*_withers)
	_seed = fposmod(individual_phase, 1.0)
	_phase = _seed
	_angles.resize(Profiles.NAMES.size())
	_leg_reach.resize(4)
	_hock.resize(4)
	for i in range(4):
		var upper: int = LEGS[i]
		_leg_a.append(_sagittal(_joints[upper + 1] - _joints[upper]))
		_leg_b.append(_sagittal(_joints[upper + 2] - _joints[upper + 1]))
		_leg_c.append(_sagittal(_joints[upper + 3] - _joints[upper + 2]))
		_stance.append((.635 if i < 2 else .610) if _calf else (.67 if i < 2 else .64))
	_draw_pose()
	return true

func advance(delta: float, posture: StringName, speed_mps: float = 0.0, water_height_fraction: float = .36) -> bool:
	# Invalid requests leave time, skeleton and transition state intact.
	if not is_instance_valid(_rig) or not is_instance_valid(_skeleton):
		return false
	if not is_finite(delta) or not is_finite(speed_mps) or not is_finite(water_height_fraction):
		return false
	if delta < 0.0 or speed_mps < 0.0 or posture not in [IDLE, WALK, FORAGE, DRINK, REST]:
		return false
	if delta == 0.0:
		return true
	# Avoid catch-up spikes after suspended/streamed frames. No background clock.
	var dt := minf(delta, MAX_SAMPLE_DT)
	var speed := minf(speed_mps, MAX_WALK_MPS) if posture == WALK else 0.0
	var step_mix := 1.0 - exp(-dt * 5.2)
	var head_mix := 1.0 - exp(-dt * 1.75)
	_walk = lerpf(_walk, smoothstep(.06, .56 if _calf else .68, speed), step_mix)
	_forage = lerpf(_forage, 1.0 if posture == FORAGE else 0.0, head_mix)
	_drink = lerpf(_drink, 1.0 if posture == DRINK else 0.0, head_mix)
	_water = lerpf(_water, clampf(water_height_fraction, .15, .70), head_mix)
	# Half-pose trajectory folds the forequarters before the hindquarters.
	# Reverse the existing trajectory when interrupted, rather than snap to idle.
	_rest = move_toward(_rest, 1.0 if posture == REST else 0.0, dt / (1.46 if _calf else 1.82))
	_phase = fposmod(_phase + dt * speed / stride_length_m(), 1.0)
	_clock = fposmod(_clock + dt, 120.0)
	_since_pose += dt
	if _since_pose + .000001 >= PUBLISH_STEP:
		_since_pose = fposmod(_since_pose + .000001, PUBLISH_STEP)
		_draw_pose()
	return true

func stride_length_m() -> float:
	return maxf(.42, _barrel * (.60 if _calf else .66))

func cycle_phase() -> float:
	return _phase

func pose_publications() -> int:
	return _writes

func support_hint_mask() -> int:
	# FL/FR/RL/RR bits, last published pose. This is authoring phase metadata,
	# not collision, audio events, planted-world feet, or load measurements.
	return _planted

func muzzle_hint() -> Vector3:
	# Skeleton-local point on the muzzle, not a water/grass proximity query.
	if not is_instance_valid(_skeleton):
		return Vector3.ZERO
	return _skeleton.get_bone_global_pose(4) * _muzzle

static func _sagittal(p: Vector3) -> Vector2:
	return Vector2(-p.y, -p.z)

static func _hoof_curve(phase: float, duty: float, reach: float, height: float) -> Vector2:
	# x: forward travel, y: swing lift. Hermite endpoints match the stance
	# velocity in the phase parameter, including the loop seam.
	if phase < duty:
		return Vector2(lerpf(reach, -reach, phase / duty), 0.0)
	var t := (phase - duty) / (1.0 - duty)
	var t2 := t * t
	var t3 := t2 * t
	var tangent := -2.0 * reach * (1.0 - duty) / duty
	var travel := (-reach) * (2.0*t3 - 3.0*t2 + 1.0) + reach * (-2.0*t3 + 3.0*t2) + tangent * (2.0*t3 - 3.0*t2 + t)
	var lift := sin(PI * t)
	return Vector2(travel, height * lift * lift)

func _draw_pose() -> void:
	# Slow bounded procedural offsets, no node/process allocation per sample.
	# The 120-second clock is an exact period of these background rates.
	var t := _clock + _seed * 4.0
	var breathing := sin(TAU * t * .25)
	var chew := sin(TAU * t * .75)
	var sip := sin(TAU * t * .60)
	var tail := sin(TAU * t * .35) * (.72 + .28 * sin(TAU * t * .10))
	var fold_front := smoothstep(.04, .75, _rest)
	var fold_rear := smoothstep(.30, .97, _rest)
	var resting := smoothstep(.06, .98, _rest)
	var weight := _walk * (1.0 - resting)
	var head_low := clampf(_forage + _drink * lerpf(.92, .48, inverse_lerp(.15, .70, _water)), 0.0, 1.0)
	head_low *= 1.0 - resting
	var body_y := -_withers * (.007 + .004 * breathing + .33 * (.58 * fold_front + .42 * fold_rear))
	body_y -= _withers * .008 * (.5 + .5*cos(TAU * 2.0 * _phase)) * weight
	var gait_length := stride_length_m() * weight
	_planted = 0
	for i in range(4):
		var p := fposmod(_phase - float(LAND_PHASE[i]), 1.0)
		var fore := i < 2
		var folded := fold_front if fore else fold_rear
		var foot := _hoof_curve(p, _stance[i], gait_length * _stance[i] * .5, _withers * (.092 if _calf else .068) * weight)
		foot.x -= _withers * (.20 if fore else -.25) * folded
		foot.y += _withers * (.011 if fore else .022) * folded
		_leg_reach[i] = foot
		# Lower-hindleg hock flex is independent of the shorter fore pastern.
		var relative_lift := foot.y / _withers
		_hock[i] = (relative_lift * (.74 if fore else 2.22)) + folded * (-.07 if fore else 1.30)
		if (p < _stance[i] or weight < .08) and folded < .06:
			_planted |= 1 << i
		# Limit hip height, not lift, when the authored leg would overextend.
		var a := _leg_a[i]
		var b := _leg_b[i] + _leg_c[i].rotated(_hock[i])
		var upper: int = LEGS[i]
		var rest_delta := _sagittal(_joints[upper + 3] - _joints[upper])
		var reach := a.length() + b.length() - .0004
		var forward := rest_delta.y + foot.x
		body_y = minf(body_y, sqrt(maxf(.0001, reach * reach - forward * forward)) - rest_delta.x + foot.y)

	for i in range(4):
		_solve_leg(i, body_y)
	_angles[3] = Vector3(-1.38*head_low + .018*breathing + .057*sin(TAU*_phase)*weight + .13*resting, .018*tail*(1.0-head_low), 0.0)
	_angles[4] = Vector3(-.19*head_low - .036*breathing - .052*sin(TAU*_phase)*weight - .14*resting + .022*chew*_forage + .016*sip*_drink, .029*sin(TAU*t*.15)*(1.0-head_low), 0.0)
	var jaw_fraction := .5 + .5*chew
	_angles[5] = Vector3(-jaw_fraction * (.026 + .098*_forage + .030*resting) - (.5 + .5*sip) * .019*_drink, 0.0, .021*chew*(.25+.75*_forage))
	var ear_l := pow(.5+.5*sin(TAU*t*.20+.4), 12.0)
	var ear_r := pow(.5+.5*sin(TAU*t*.225+1.2), 12.0)
	_angles[9] = Vector3(.035*sin(TAU*t*.30), .19*ear_l, -.035*resting)
	_angles[10] = Vector3(.025*cos(TAU*t*.30), -.18*ear_r, .035*resting)
	_angles[6] = Vector3(.035*weight + .14*resting, .06*tail, tail*(.32 if _calf else .25))
	_angles[7] = Vector3(.018*breathing, -.10*tail, tail*.20)
	_angles[8] = Vector3(-.045*weight, 0.0, tail*.29)
	_skeleton.set_bone_pose_position(0, Vector3(0.0, body_y, 0.0))
	# Head articulation plus a small local neck slide uses the rig's weighted
	# neck; adapt collision separately in the eventual actor.
	_skeleton.set_bone_pose_position(3, _neck_base + Vector3(0.0, -_forage_drop*head_low, -.083*_barrel*head_low))
	for i in range(1, _angles.size()):
		_skeleton.set_bone_pose_rotation(i, Quaternion.from_euler(_angles[i]))
	_writes += 1

func _solve_leg(i: int, body_y: float) -> void:
	var upper: int = LEGS[i]
	var rest_delta := _sagittal(_joints[upper + 3] - _joints[upper])
	var foot := _leg_reach[i]
	var ankle := rest_delta + Vector2(body_y - foot.y, foot.x)
	var a := _leg_a[i]
	var b := _leg_b[i] + _leg_c[i].rotated(_hock[i])
	var l1 := a.length()
	var l2 := b.length()
	var target := clampf(ankle.length(), absf(l1 - l2) + .0004, l1 + l2 - .0004)
	var q := -acos(clampf((target * target - l1*l1 - l2*l2) / (2.0*l1*l2), -1.0, 1.0))
	var heading := ankle.angle() - atan2(l2 * sin(q), l1 + l2*cos(q))
	var hip := heading - a.angle()
	var knee := q + a.angle() - b.angle()
	_angles[upper] = Vector3(hip, 0.0, 0.0)
	_angles[upper + 1] = Vector3(knee, 0.0, 0.0)
	_angles[upper + 2] = Vector3(_hock[i], 0.0, 0.0)
	_angles[upper + 3] = Vector3(-hip-knee-_hock[i], 0.0, 0.0)
