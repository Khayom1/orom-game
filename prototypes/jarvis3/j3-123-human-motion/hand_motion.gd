extends RefCounted
## One visual right-hand prop channel. Its input anchor must be provided by a host.
## No object binding, registry, ownership, game state, camera or input handling.
const F = preload("motion_input.gd")
const R = preload("motion_readback.gd")
const B = preload("rig.gd")
const G := R.Gesture
const OUT := R.Outcome
const CMD := F.Command
const REACH_US := 330_000
const LIFT_US := 350_000
const PHONE_US := 300_000
const RETURN_US := 240_000
var gesture: R.Gesture = G.FREE
var elapsed_us := 0
var anchor := Vector3.ZERO
var return_pose := Transform3D.IDENTITY

func active() -> bool:
    return gesture != G.FREE

func presentation_attached() -> bool:
    return gesture in [G.LIFT, G.HOLD, G.PHONE_UP, G.PHONE_HELD, G.PHONE_DOWN]

func go(next: R.Gesture) -> void:
    gesture = next
    elapsed_us = 0

func request(frame: F, body: B, speed_visual: float) -> R.Outcome:
    if frame.command == CMD.RELEASE:
        if not presentation_attached():
            return OUT.WRONG_STAGE
        return_start(body)
        return OUT.ACCEPTED
    if maxf(frame.speed_mps, speed_visual) > 0.15:
        return OUT.MOVING
    if frame.command == CMD.PICKUP:
        if active():
            return OUT.BUSY
        var target_pos := frame.grip_target_local
        var wrist := target_pos - B.GRIP_OFFSET
        # Stationary small-prop height window and conservative reach against a
        # neutral shoulder. A finite but unreachable vector is not clamped.
        if not frame.has_grip_target or not target_pos.is_finite() or target_pos.x < 0.115 or target_pos.x > 0.35 or (
            target_pos.y < 0.83 or target_pos.y > 1.19) or target_pos.z > -0.13 or target_pos.z < -0.41 or (
            wrist.distance_to(Vector3(0.204,1.417,0)) > B.L_ARM + B.L_FOREARM - 0.035):
            return OUT.TARGET_INVALID
        anchor = target_pos
        go(G.REACH)
        return OUT.ACCEPTED
    if gesture == G.HOLD or gesture == G.PHONE_HELD:
        go(G.PHONE_UP if gesture == G.HOLD else G.PHONE_DOWN)
        return OUT.ACCEPTED
    return OUT.WRONG_STAGE

func return_start(body: B) -> void:
    return_pose = body.pose_globals[10]
    go(G.RETURN)

func step(delta_us: int, can_pick: bool, body: B) -> void:
    if gesture == G.REACH and not can_pick:
        return_start(body)
    if gesture == G.PHONE_HELD and not can_pick:
        go(G.PHONE_DOWN)
    elapsed_us = mini(elapsed_us + delta_us, 1_000_000_000)
    if gesture == G.LIFT and elapsed_us >= LIFT_US:
        go(G.HOLD)
    elif gesture == G.PHONE_UP and elapsed_us >= PHONE_US:
        go(G.PHONE_HELD if can_pick else G.PHONE_DOWN)
    elif gesture == G.PHONE_DOWN and elapsed_us >= PHONE_US:
        go(G.HOLD)
    elif gesture == G.RETURN and elapsed_us >= RETURN_US:
        go(G.FREE)

func confirm_reach(body: B) -> void:
    # Transfer the visual cue only after the updated native palm really
    # reaches the latched target. Timing alone cannot authorize the cue.
    if gesture == G.REACH and elapsed_us >= REACH_US:
        if body.socket_in_rig("grip_r").distance_to(anchor) <= 0.002:
            go(G.LIFT)
        else:
            return_start(body)

func eased(duration_us: int) -> float:
    return smoothstep(0.0, duration_us, elapsed_us)

func target(body: B, neutral_wrist: Vector3) -> Transform3D:
    var reach := Transform3D(Basis.IDENTITY, anchor - B.GRIP_OFFSET)
    var hold := Transform3D(Basis(Vector3.RIGHT, -0.67),
        body.pose_globals[2] * Vector3(0.207,-0.22,-0.28))
    var phone_basis := Basis(Vector3.RIGHT, -2.65)
    var ear := body.pose_globals[4] * Vector3(0.132,0.093,-0.005)
    var phone := Transform3D(phone_basis, ear - phone_basis * B.GRIP_OFFSET)
    match gesture:
        G.REACH:
            return Transform3D(Basis.IDENTITY, neutral_wrist).interpolate_with(reach,eased(REACH_US))
        G.LIFT:
            return reach.interpolate_with(hold,eased(LIFT_US))
        G.HOLD:
            return hold
        G.PHONE_UP:
            return hold.interpolate_with(phone,eased(PHONE_US))
        G.PHONE_HELD:
            return phone
        G.PHONE_DOWN:
            return phone.interpolate_with(hold,eased(PHONE_US))
        G.RETURN:
            return return_pose.interpolate_with(Transform3D(Basis.IDENTITY, neutral_wrist),eased(RETURN_US))
    return Transform3D(Basis.IDENTITY, neutral_wrist)
