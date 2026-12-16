extends Node3D
## Visual-only overlay for the pinned J3 human. Never advances host body/world transforms.
const InputFrame = preload("environment_input.gd")
const Output = preload("environment_readback.gd")
const Pose = preload("poses.gd")
const Body = preload("../producer/rig.gd")
const CMD := InputFrame.Command
const OC := InputFrame.Occupancy
const S := Output.Stage
const R := Output.Result
const WATER_US := 580_000
const SEAT_US := 1_380_000
const TURN := 1_000_000
const TOL := 0.002
const OUT_L := 1
const OUT_R := 2
const SILL_L := 4
const SILL_R := 8
const GRIP_L := 16
const GRIP_R := 32
const SEATED := 64
const WELL_L := 128
const WELL_R := 256
const UNDER_L := 512
const UNDER_R := 1024
const HEAD_ABOVE := 2048

@onready var body: Body = $Motion/Rig
var poses := Pose.new()
var neutral: Array[Transform3D] = []
var stage: Output.Stage = S.IDLE
var fault: Output.Result = R.NONE
var last_sequence := 0
var seen_token := 0
var locked_id := 0
var lock_revision := 0
var lock_water_y := 0.0
var lock_seat := PackedVector3Array()
var lock_has_blocker := false
var lock_blocker := AABB()
var water_clock := 0
var seat_clock := 0
var phase := 0
var effort := 0.4
var previous_contact := 0

func _ready() -> void:
    for i in body.skeleton.get_bone_count():
        neutral.append(body.skeleton.get_bone_global_pose(i))
    previous_contact = compute_contact(0)

func action_context() -> int:
    if stage in [S.ENTER_WATER,S.SWIMMING,S.LEAVE_WATER]:
        return 1
    if stage in [S.ENTER_SEAT,S.SEATED,S.EXIT_SEAT]:
        return 2
    return 0

func finite_profile(f: InputFrame, context: int) -> Output.Result:
    if f.geometry_sequence != f.sequence:
        return R.STALE_GEOMETRY
    if f.fixture_id <= 0 or f.revision <= 0:
        return R.INVALID_GEOMETRY
    if context == 1:
        if not is_finite(f.water_y) or f.water_y < 0.52 or f.water_y > 1.03:
            return R.INVALID_GEOMETRY
        if not f.water_safe:
            return R.UNSAFE
        return R.NONE
    if f.occupancy == OC.OTHER:
        return R.OCCUPIED
    if not (f.stationary and f.door_clear and f.trajectory_clear):
        return R.UNSAFE
    var e := f.seat_surface
    var g := f.sill_top
    var w := f.footwell
    var b := f.brace_grip
    if not (e.is_finite() and g.is_finite() and w.is_finite() and b.is_finite()):
        return R.INVALID_GEOMETRY
    var side := signf(e.x)
    if absf(e.x) < 0.58 or absf(e.x) > 0.76 or e.y < 0.41999 or e.y > 0.50001 or absf(e.z) > 0.12:
        return R.INVALID_GEOMETRY
    if g.x*side < 0.36 or g.x*side > 0.52 or e.x*side-g.x*side < 0.15 or (
        g.y < 0.12 or g.y > 0.22 or absf(g.z) > 0.12):
        return R.INVALID_GEOMETRY
    if absf(w.x - e.x) > 0.075 or w.y < 0.02 or w.y > 0.11 or (
        e.z - w.z < 0.39 or e.z - w.z > 0.53):
        return R.INVALID_GEOMETRY
    if b.x*side < 0.23 or b.x*side > 0.40 or b.y < 0.92 or b.y > 1.17 or absf(b.z+0.19) > 0.14:
        return R.INVALID_GEOMETRY
    if g.distance_to(w) > 0.66 or absf(w.z-g.z) < 0.23:
        return R.INVALID_GEOMETRY
    if f.has_blocker:
        var a := f.blocker
        if not a.is_finite() or not AABB(Vector3(-1.3,0,-1.0),Vector3(2.6,1.8,2.0)).encloses(a):
            return R.INVALID_GEOMETRY
        for axis in 3:
            if a.size[axis] < 0.005 or a.size[axis] > 0.60:
                return R.INVALID_GEOMETRY
    return R.NONE

func validate_live(f: InputFrame, context: int) -> Output.Result:
    var valid := finite_profile(f,context)
    if valid != R.NONE:
        return valid
    if f.fixture_id != locked_id or f.revision != lock_revision:
        return R.REVISED
    if context == 1 and absf(f.water_y-lock_water_y) > 0.00001:
        return R.REVISED
    if context == 2 and (PackedVector3Array([f.sill_top,f.seat_surface,f.footwell,f.brace_grip]) != lock_seat
        or f.has_blocker != lock_has_blocker or (f.has_blocker and f.blocker != lock_blocker)):
        return R.REVISED
    if stage == S.LEAVE_WATER and not f.shore_clear:
        return R.UNSAFE
    if stage == S.EXIT_SEAT and f.occupancy != OC.THIS_PREVIEW:
        return R.OWNER_REQUIRED
    return R.NONE

func latch(f: InputFrame, context: int) -> void:
    locked_id = f.fixture_id
    lock_revision = f.revision
    if context == 1:
        lock_water_y = f.water_y
    else:
        lock_seat = PackedVector3Array([f.sill_top,f.seat_surface,f.footwell,f.brace_grip])
        lock_has_blocker = f.has_blocker
        lock_blocker = f.blocker if f.has_blocker else AABB()

func release_visual() -> void:
    stage = S.IDLE
    fault = R.NONE
    locked_id = 0
    lock_revision = 0
    water_clock = 0
    seat_clock = 0
    phase = 0

func request(f: InputFrame) -> Output.Result:
    if f.command == CMD.NONE:
        return R.NONE
    if f.token <= seen_token:
        return R.DUPLICATE_TOKEN
    seen_token = f.token
    match f.command:
        CMD.RESET_VISUAL:
            if stage != S.FAULT_HOLD:
                return R.WRONG_STAGE
            if not f.reset_clear:
                return R.UNSAFE
            release_visual()
            return R.ACCEPTED
        CMD.ENTER_WATER, CMD.ENTER_SEAT:
            if stage != S.IDLE:
                return R.WRONG_STAGE
            var context := 1 if f.command == CMD.ENTER_WATER else 2
            var result := finite_profile(f,context)
            if result != R.NONE:
                return result
            if context == 2:
                if f.occupancy != OC.EMPTY:
                    return R.OCCUPIED
                var route := PackedVector3Array([f.sill_top,f.seat_surface,f.footwell,f.brace_grip])
                if not poses.sampled_seat_clearance(neutral,route,f.has_blocker,f.blocker):
                    return R.UNSAFE
            latch(f,context)
            stage = S.ENTER_WATER if context == 1 else S.ENTER_SEAT
            return R.ACCEPTED
        CMD.EXIT_WATER:
            if stage != S.SWIMMING:
                return R.WRONG_STAGE
            if not f.shore_clear:
                return R.UNSAFE
            stage = S.LEAVE_WATER
            return R.ACCEPTED
        CMD.EXIT_SEAT:
            if stage != S.SEATED:
                return R.WRONG_STAGE
            if f.occupancy != OC.THIS_PREVIEW:
                return R.OWNER_REQUIRED
            stage = S.EXIT_SEAT
            return R.ACCEPTED
    return R.WRONG_STAGE

func advance(f: InputFrame) -> Output:
    if f == null or f.sequence <= 0 or f.delta_us <= 0 or f.delta_us > 50_000 or (
        not is_finite(f.stroke_effort) or f.stroke_effort < 0.0 or f.stroke_effort > 1.0) or (
        f.command < CMD.NONE or f.command > CMD.RESET_VISUAL) or (
        f.occupancy < OC.EMPTY or f.occupancy > OC.OTHER) or (
        (f.command == CMD.NONE and f.token != 0) or (f.command != CMD.NONE and f.token <= 0)):
        return observe(R.INVALID_FRAME)
    if f.sequence <= last_sequence:
        return observe(R.STALE_SEQUENCE)
    last_sequence = f.sequence
    var context := action_context()
    if context != 0:
        var validated := validate_live(f,context)
        if validated != R.NONE:
            fault = validated
            stage = S.FAULT_HOLD
            previous_contact = 0
            return observe(validated)
    var result := request(f)
    if stage == S.FAULT_HOLD:
        return observe(result)
    if action_context() == 1:
        effort = move_toward(effort,f.stroke_effort,float(f.delta_us)/1e6*4)
        phase = (phase + roundi(f.delta_us*(0.68+0.72*effort))) % TURN
        if stage == S.ENTER_WATER:
            water_clock = mini(water_clock+f.delta_us,WATER_US)
            if water_clock == WATER_US:
                stage = S.SWIMMING
        elif stage == S.LEAVE_WATER:
            water_clock = maxi(water_clock-f.delta_us,0)
            if water_clock == 0:
                release_visual()
    elif action_context() == 2:
        if stage == S.ENTER_SEAT:
            seat_clock = mini(seat_clock+f.delta_us,SEAT_US)
            if seat_clock == SEAT_US:
                stage = S.SEATED
        elif stage == S.EXIT_SEAT:
            seat_clock = maxi(seat_clock-f.delta_us,0)
            if seat_clock == 0:
                release_visual()
    render()
    return observe(result)

func render() -> void:
    var context := action_context()
    if context == 1:
        poses.swim(body,neutral,lock_water_y,float(phase)/TURN,float(water_clock)/WATER_US,effort)
    elif context == 2:
        poses.seat(body,neutral,lock_seat,float(seat_clock)/SEAT_US)
    else:
        for i in neutral.size():
            body.bone_world(i,neutral[i].origin,neutral[i].basis)
        body.apply()
    previous_contact = compute_contact(context)

func compute_contact(context: int) -> int:
    var flags := 0
    var sockets := [body.socket_in_rig("sole_l"),body.socket_in_rig("sole_r"),
        body.socket_in_rig("grip_l"),body.socket_in_rig("grip_r")]
    if context == 1:
        if sockets[2].y < lock_water_y:
            flags |= UNDER_L
        if sockets[3].y < lock_water_y:
            flags |= UNDER_R
        if body.socket_in_rig("head_look").y > lock_water_y:
            flags |= HEAD_ABOVE
        return flags
    for i in 2:
        if absf(sockets[i].y) <= TOL:
            flags |= OUT_L << i
        if context == 2:
            if sockets[i].distance_to(lock_seat[0]) <= TOL:
                flags |= SILL_L << i
            var end := lock_seat[2] + Vector3(-0.116 if i == 0 else 0.116,0,0)
            if sockets[i].distance_to(end) <= TOL:
                flags |= WELL_L << i
            if sockets[2+i].distance_to(lock_seat[3]) <= TOL:
                flags |= GRIP_L << i
    if context == 2 and body.socket_in_rig("seat_contact").distance_to(lock_seat[1]) <= TOL:
        flags |= SEATED
    return flags

func observe(result: Output.Result) -> Output:
    var o := Output.new()
    o.stage = stage
    o.result = result
    o.fault = fault
    o.sequence = last_sequence
    o.seen_token = seen_token
    o.fixture_id = locked_id
    o.phase_us = phase
    o.stage_fraction = float(water_clock)/WATER_US if water_clock != 0 else float(seat_clock)/SEAT_US
    o.contacts = previous_contact
    o.hand_l = body.socket_in_rig("grip_l")
    o.hand_r = body.socket_in_rig("grip_r")
    o.sole_l = body.socket_in_rig("sole_l")
    o.sole_r = body.socket_in_rig("sole_r")
    o.pelvis_seat = body.socket_in_rig("seat_contact")
    o.head_look = body.socket_in_rig("head_look")
    return o
