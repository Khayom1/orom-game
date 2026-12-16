extends Node3D
## Deterministic, visual-only input consumer. The host owns all world state.
const InputFrame = preload("motion_input.gd")
const Readback = preload("motion_readback.gd")
const Body = preload("rig.gd")
const Hand = preload("hand_motion.gd")
const CMD := InputFrame.Command
const OUT := Readback.Outcome
const ST := Readback.Stage
const MODE := Readback.Mode
const PHASE := 1_000_000
const BREATH_US := 2_400_000
const SIT_US := 460_000
const TAKEOFF_US := 235_000
const LAND_US := 190_000
const MAX_DELTA_US := 50_000
const GRACE_SPEED := 0.15
const RELEASE_SPEED := 0.42
const NEUTRAL_SPEED := 0.04
const S_L := 1
const S_R := 2
const H_L := 4
const H_R := 8
const SEAT := 16
@onready var body: Body = $Rig
var stage: Readback.Stage = ST.LOCOMOTION
var stage_us := 0
var clock_us := 0
var phase_us := 0
var seen_token := 0
var accepted_token := 0
var speed_visual := 0.0
var sit_clock := 0
var air_clock := 0
var seat_anchor := Vector3.ZERO
var lap_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var grounded := true
var crouch_visual := 0.0
var hand_motion := Hand.new()

func _ready() -> void:
    render_pose()

func bed(frame: InputFrame) -> bool:
    var a := frame.seat_local
    return frame.has_seat and a.is_finite() and a.y >= 0.409999 and a.y <= 0.520001 and absf(a.x) <= 0.120001 and absf(a.z) <= 0.120001

func go(next_stage: Readback.Stage) -> void:
    stage = next_stage
    stage_us = 0

func transition(speed: float) -> void:
    if stage == ST.TAKEOFF:
        if not grounded:
            go(ST.AIR)
        elif stage_us >= TAKEOFF_US:
            go(ST.LOCOMOTION)
    elif stage == ST.AIR:
        if grounded:
            go(ST.LAND)
    elif not grounded:
        go(ST.AIR)
    elif stage == ST.LAND and stage_us >= LAND_US:
        go(ST.LOCOMOTION)
    elif (stage == ST.LOWER or stage == ST.SEATED) and speed > RELEASE_SPEED:
        go(ST.RISE)
    elif stage == ST.LOWER and sit_clock == SIT_US:
        go(ST.SEATED)
    elif stage == ST.RISE and sit_clock == 0:
        go(ST.LOCOMOTION)

func request(frame: InputFrame) -> Readback.Outcome:
    if frame.command == CMD.NONE:
        return OUT.NONE
    if frame.token <= seen_token:
        return OUT.DUPLICATE
    seen_token = frame.token
    if frame.command == CMD.SWIM or frame.command == CMD.VEHICLE:
        return OUT.UNSUPPORTED
    if not grounded:
        return OUT.AIRBORNE
    if frame.command in [CMD.PHONE, CMD.PICKUP, CMD.RELEASE]:
        if stage != ST.LOCOMOTION or sit_clock != 0:
            return OUT.BUSY
        var hand_outcome := hand_motion.request(frame, body, speed_visual)
        if hand_outcome == OUT.ACCEPTED:
            accepted_token = frame.token
        return hand_outcome
    if hand_motion.active():
        return OUT.BUSY
    if frame.command == CMD.STAND:
        if not (stage == ST.LOWER or stage == ST.SEATED):
            return OUT.WRONG_STAGE
        go(ST.RISE)
    else:
        if stage != ST.LOCOMOTION or sit_clock != 0:
            return OUT.BUSY
        if frame.command == CMD.SIT:
            if maxf(frame.speed_mps, speed_visual) > GRACE_SPEED:
                return OUT.MOVING
            if not bed(frame):
                return OUT.SEAT_INVALID
            seat_anchor = frame.seat_local
            go(ST.LOWER)
        else:
            go(ST.TAKEOFF)
    accepted_token = frame.token
    return OUT.ACCEPTED

func advance(frame: InputFrame) -> Readback:
    var failure: StringName = &""
    if frame == null:
        failure = &"missing_frame"
    elif frame.delta_us <= 0 or frame.delta_us > MAX_DELTA_US:
        failure = &"delta_us"
    elif not is_finite(frame.speed_mps) or frame.speed_mps < 0.0 or frame.speed_mps > 6.0:
        failure = &"speed_mps"
    elif frame.command < CMD.NONE or frame.command > CMD.RELEASE:
        failure = &"command"
    elif (frame.command == CMD.NONE and frame.token != 0) or (frame.command != CMD.NONE and frame.token <= 0):
        failure = &"token"
    if failure != &"":
        var invalid := observe(OUT.NONE)
        invalid.frame_ok = false
        invalid.frame_error = failure
        return invalid

    grounded = frame.grounded
    stage_us = mini(stage_us + frame.delta_us, 1_000_000_000)
    transition(frame.speed_mps)
    var outcome := request(frame)
    hand_motion.step(frame.delta_us, grounded and stage == ST.LOCOMOTION and frame.speed_mps <= RELEASE_SPEED, body)
    var sit_step := frame.delta_us if stage == ST.LOWER or stage == ST.SEATED else -frame.delta_us
    sit_clock = clampi(sit_clock + sit_step, 0, SIT_US)
    if stage == ST.LOWER and sit_clock == SIT_US:
        go(ST.SEATED)
    if stage == ST.RISE and sit_clock == 0:
        go(ST.LOCOMOTION)
    air_clock = clampi(air_clock + (frame.delta_us if stage == ST.AIR else -frame.delta_us), 0, 120_000)
    var bend := 0.0
    if stage == ST.TAKEOFF:
        bend = 0.072 * sin(PI * float(stage_us) / TAKEOFF_US)
    elif stage == ST.LAND:
        bend = 0.062 * sin(PI * float(stage_us) / LAND_US)
    crouch_visual = move_toward(crouch_visual, bend, frame.delta_us / 1e6 * 1.25)
    clock_us = (clock_us + frame.delta_us) % BREATH_US
    var target := frame.speed_mps if stage == ST.LOCOMOTION or stage == ST.TAKEOFF else 0.0
    speed_visual = move_toward(speed_visual, target, 6.0 * frame.delta_us / 1e6)
    phase_us = (phase_us + roundi(frame.delta_us * (0.86 + 0.36 * speed_visual))) % PHASE
    render_pose()
    hand_motion.confirm_reach(body)
    return observe(outcome)

func sit_fraction() -> float:
    return smoothstep(0, SIT_US, sit_clock)

func observe(outcome: Readback.Outcome) -> Readback:
    var r := Readback.new()
    r.stage = stage
    r.mode = MODE.STAND
    if stage == ST.AIR or stage == ST.TAKEOFF or stage == ST.LAND:
        r.mode = MODE.JUMP
    elif stage != ST.LOCOMOTION:
        r.mode = MODE.SIT
    elif speed_visual >= 2.45:
        r.mode = MODE.RUN
    elif speed_visual > NEUTRAL_SPEED:
        r.mode = MODE.WALK
    r.outcome = outcome
    r.seen_token = seen_token
    r.accepted_token = accepted_token
    r.stage_us = stage_us
    r.gait_phase_us = phase_us
    r.speed_visual_mps = speed_visual
    r.sit_weight = sit_fraction()
    r.sole_left_local = body.socket_in_rig("sole_l")
    r.sole_right_local = body.socket_in_rig("sole_r")
    r.grip_left_local = body.socket_in_rig("grip_l")
    r.grip_right_local = body.socket_in_rig("grip_r")
    r.seat_contact_local = body.socket_in_rig("seat_contact")
    r.gesture = hand_motion.gesture
    r.gesture_us = hand_motion.elapsed_us
    r.held_preview = hand_motion.presentation_attached()
    r.grip_target_contact = hand_motion.gesture == Readback.Gesture.LIFT and r.grip_right_local.distance_to(hand_motion.anchor) <= 0.002
    if grounded and stage != ST.AIR:
        # Cues are measured from the authored sole points in local coordinates,
        # not physical contacts, collision or requests to pin world-space feet.
        if absf(r.sole_left_local.y) <= 0.001:
            r.contacts |= S_L
        if absf(r.sole_right_local.y) <= 0.001:
            r.contacts |= S_R
        if stage == ST.SEATED and r.seat_contact_local.distance_to(seat_anchor) <= 0.001:
            r.contacts |= SEAT
            if r.grip_left_local.distance_to(lap_targets[0]) <= 0.002:
                r.contacts |= H_L
            if r.grip_right_local.distance_to(lap_targets[1]) <= 0.002:
                r.contacts |= H_R
    return r

func orient(y_up: Vector3) -> Basis:
    var y := y_up.normalized()
    var x := Vector3.RIGHT - y * y.x
    if x.length_squared() < 0.00001:
        x = Vector3.FORWARD - y * y.dot(Vector3.FORWARD)
    x = x.normalized()
    return Basis(x, y, x.cross(y).normalized())

func joint(a: Vector3, b: Vector3, l1: float, l2: float, preferred: Vector3) -> PackedVector3Array:
    # Safe clamp of a two-link chain, no stretch at unreachable targets.
    var diff := b - a
    var d := clampf(diff.length(), absf(l1 - l2) + 0.0001, l1 + l2 - 0.0001)
    var axis := diff.normalized() if diff.length_squared() > 0.000001 else Vector3.DOWN
    var y := (preferred - axis * preferred.dot(axis)).normalized()
    if y.length_squared() < 0.9:
        y = (Vector3.RIGHT - axis * axis.x).normalized()
    var along := (l1 * l1 + d * d - l2 * l2) / (2.0 * d)
    return PackedVector3Array([a + axis * along + y * sqrt(maxf(l1 * l1 - along * along, 0.0)), a + axis * d])

func render_pose() -> void:
    var sit := sit_fraction()
    var air := smoothstep(0, 120_000, air_clock)
    var gait := smoothstep(NEUTRAL_SPEED, 0.85, speed_visual) * (1.0 - sit)
    var run := smoothstep(1.85, 3.05, speed_visual)
    var f := float(phase_us) / PHASE
    var breath := sin(TAU * float(clock_us) / BREATH_US)
    var sway := Vector3(0.014 * gait * sin(TAU * f), 0, 0)
    var hips := (Vector3.UP * (Body.HIP_Y - lerpf(0.026, 0.081, run) * gait
        + 0.005 * breath - crouch_visual + 0.026 * air) + sway).lerp(seat_anchor - Body.SEAT_OFFSET, sit)
    var tilt := -0.15 * gait - 0.12 * sit + 0.06 * air
    var torso := Basis(Vector3.RIGHT, tilt)
    body.bone_world(0, hips)
    body.bone_world(1, hips + torso * Vector3(0,0.13,0), torso)
    var chest := hips + torso * Vector3(0,0.36 + 0.009 * breath,0)
    var twist := torso * Basis(Vector3.UP, -0.11 * gait * sin(TAU * f))
    body.bone_world(2, chest, twist)
    var neck := chest + twist * Vector3(0,0.188,0)
    body.bone_world(3, neck, torso)
    body.bone_world(4, neck + torso * Vector3(0,0.068,0),
        Basis(Vector3.UP, 0.056 * breath * (1.0 - gait)) * Basis(Vector3.RIGHT, -0.018 * breath))

    for i in 2:
        var side := -1.0 if i == 0 else 1.0
        var leg := 11 + 4 * i
        var start := hips + Vector3(side * 0.101,0,0)
        var q := fposmod(f + 0.5 * i, 1.0)
        var duty := lerpf(0.64, 0.44, run)
        var swing := clampf((q - duty) / (1.0 - duty), 0.0, 1.0)
        var sweep := -1.0 + 2.0 * smoothstep(0, duty, q) - 2.0 * smoothstep(0, 1.0, swing)
        var z := lerpf(0.235, 0.358, run) * sweep * gait
        var y := Body.ANKLE_Y + lerpf(0.078, 0.175, run) * pow(sin(PI * swing), 2) * gait
        var foot := Vector3(side * 0.128, y, z)
        foot = foot.lerp(Vector3(side*0.127, Body.ANKLE_Y, -0.46) + seat_anchor * Vector3(1,0,1), sit)
        foot += Vector3(0, 0.19 + side * 0.04, 0.12 + side * 0.055) * air
        var k := joint(start, foot, Body.L_THIGH, Body.L_SHIN, Vector3.FORWARD)
        var thigh_basis := orient(start - k[0])
        body.bone_world(leg, start, thigh_basis)
        body.bone_world(leg + 1, k[0], orient(k[0] - k[1]))
        body.bone_world(leg + 2, k[1])
        body.bone_world(leg + 3, k[1] + Body.REST[leg + 3])
        lap_targets[i] = start + thigh_basis * Vector3(0, -0.28, -0.068)

    for i in 2:
        var side := -1.0 if i == 0 else 1.0
        var arm := 5 + 3 * i
        var shoulder := chest + twist * Vector3(side * 0.204,0.125,0)
        var step := sin(TAU * (f + 0.5 * i))
        var hand := shoulder + Vector3(side * 0.038,
            -0.497 + absf(step * gait) * lerpf(0.045, 0.105, run),
            step * gait * lerpf(0.15,0.228,run))
        hand += Vector3(side * 0.087,0.156,-0.167) * air
        hand = hand.lerp(lap_targets[i] - Body.GRIP_OFFSET, sit)
        var palm_basis := Basis.IDENTITY
        if i == 1 and hand_motion.active():
            var wrist := hand_motion.target(body, hand)
            palm_basis = wrist.basis
            hand = wrist.origin
        var elbow := joint(shoulder, hand, Body.L_ARM, Body.L_FOREARM, Vector3(side * 0.45,0,1).normalized())
        body.bone_world(arm, shoulder, orient(shoulder - elbow[0]))
        body.bone_world(arm + 1, elbow[0], orient(elbow[0] - elbow[1]))
        body.bone_world(arm + 2, elbow[1], palm_basis)
    body.apply()
