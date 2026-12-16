extends SceneTree
const F = preload("res://motion_input.gd")
const R = preload("res://motion_readback.gd")
const B = preload("res://rig.gd")
const CMD := F.Command
const ST := R.Stage
const OUT := R.Outcome
const G := R.Gesture
const TICK := 10_000
const SEAT := Vector3(0.10,0.46,0.08)
const PICK := Vector3(0.245,1.02,-0.255)
const EPS := 0.00002
const SOCKETS := ["head_look", "grip_l", "grip_r", "sole_l", "sole_r", "seat_contact"]
const BONES := ["pelvis", "spine", "chest", "neck", "head", "upper_arm_l", "forearm_l", "hand_l",
    "upper_arm_r", "forearm_r", "hand_r", "thigh_l", "shin_l", "foot_l", "toe_l",
    "thigh_r", "shin_r", "foot_r", "toe_r"]

var actor
var skel: Skeleton3D
var meshes: Dictionary = {}
var errors: Array[String] = []
var stats := {}
var trace := PackedStringArray()
var frames: Array = []
var frame_count := 0
var floor_min := INF
var limb_error := 0.0
var marker_error := 0.0
var tracked_step := 0.0
var previous: Array[Vector3] = []
var anchor_calls := 0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, label: String) -> void:
    if not ok and not errors.has(label):
        errors.append(label)
        print("REJECTED ", label)

func frame(speed := 0.0, floor := true, cmd: F.Command = CMD.NONE, token := 0) -> F:
    var f := F.new()
    f.delta_us = TICK
    f.speed_mps = speed
    f.grounded = floor
    f.command = cmd
    f.token = token
    return f

func spawn() -> void:
    if is_instance_valid(actor):
        actor.free()
    actor = load("res://human_rig.tscn").instantiate()
    root.add_child(actor)
    actor.transform = Transform3D(Basis(Vector3.UP, 0.71), Vector3(4.1,2.04,-1.5))
    skel = actor.get_node("Rig/Skeleton3D")
    meshes.clear()
    check(skel.get_bone_count() == BONES.size(), "bone count")
    for i in BONES.size():
        check(skel.get_bone_name(i) == BONES[i], "bone identity / order")
    for part in skel.find_children("*", "MeshInstance3D", true, false):
        meshes[str(part.name)] = part
    check(meshes.size() == 32, "original geometry inventory")
    previous.clear()

func min_mesh_y(key: String) -> float:
    if not meshes.has(key):
        check(false, "missing foot mesh")
        return INF
    var mesh := meshes[key] as MeshInstance3D
    var xform: Transform3D = actor.global_transform.affine_inverse() * mesh.global_transform
    var bottom := INF
    for vertex in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
        bottom = minf(bottom, (xform * vertex).y)
    return bottom

func own_socket(key: String) -> Vector3:
    var socket := skel.get_node(key + "/Anchor") as Marker3D
    return actor.to_local(socket.global_position)

func quant(v: float) -> int:
    return roundi(v * 1_000_000.0)

func observe(f: F) -> R:
    var b: R = actor.advance(f)
    check(b.frame_ok, "valid frame")
    frame_count += 1
    check(b.gait_phase_us >= 0 and b.gait_phase_us < 1_000_000, "bounded phase")
    check(actor.transform.is_equal_approx(Transform3D(Basis(Vector3.UP, 0.71), Vector3(4.1,2.04,-1.5))), "host transform changed")
    var p: Array[Vector3] = [b.grip_left_local, b.grip_right_local, b.sole_left_local,
        b.sole_right_local, b.seat_contact_local, own_socket("head_look")]
    if not previous.is_empty():
        for i in p.size():
            tracked_step = maxf(tracked_step, p[i].distance_to(previous[i]))
    previous = p
    for j in p.size():
        check(p[j].is_finite(), "finite socket")
        if j == 5:
            continue
        var key: String = ["grip_l", "grip_r", "sole_l", "sole_r", "seat_contact"][j]
        marker_error = maxf(marker_error, p[j].distance_to(own_socket(key)))
        anchor_calls += 1
    for pair in [[5,6,0.275], [6,7,0.265], [8,9,0.275], [9,10,0.265],
                 [11,12,0.435], [12,13,0.430], [15,16,0.435], [16,17,0.430]]:
        var a := skel.get_bone_global_pose(pair[0]).origin
        var k := skel.get_bone_global_pose(pair[1]).origin
        limb_error = maxf(limb_error, absf(a.distance_to(k) - pair[2]))
    for i in BONES.size():
        var g := skel.get_bone_global_pose(i)
        check(g.is_finite() and g.basis.is_conformal() and absf(g.basis.determinant() - 1.0) < EPS, "rigid bone orientation")
    for i in 2:
        var suffix := "_l" if i == 0 else "_r"
        var actual := minf(min_mesh_y("tread" + suffix), min_mesh_y("toe_tread" + suffix))
        floor_min = minf(actual, floor_min)
        check(absf(actual - p[2+i].y) <= EPS, "sole mesh mismatch")
        if b.contacts & (1 << i):
            check(absf(actual) <= 0.001 + EPS, "contact above floor")
    trace.append(str([b.stage, b.outcome, b.mode, b.gait_phase_us, b.contacts, b.gesture, b.held_preview,
        quant(p[0].y), quant(p[1].y), quant(p[2].y), quant(p[2].z), quant(p[3].y), quant(p[3].z),
        quant(p[4].y), quant(p[5].y), quant(b.sit_weight)]))
    return b

func ground() -> void:
    spawn()
    var lo := INF
    var hi := -INF
    for _i in 245:
        var b := observe(frame())
        check(b.mode == R.Mode.STAND and b.contacts == 3, "stand support")
        var y := own_socket("head_look").y
        lo = minf(lo, y)
        hi = maxf(hi, y)
    stats.breath_range_um = quant(hi - lo)
    check(hi - lo >= 0.022 and hi - lo <= 0.031, "breathing motion")
    frames.append(["STAND", "breathing / both feet", capture()])
    var mode_walk := 0
    var padded_walk := 0
    var walk_peak := 0.0
    var run_peak := 0.0
    var flight := 0
    var modes := []
    var walk_pose: Array = []
    var run_pose: Array = []
    var walk_score := -INF
    var run_score := -INF
    for i in 540:
        var b := observe(frame(1.35 if i < 270 else 3.65))
        if modes.is_empty() or modes[-1] != b.mode:
            modes.append(b.mode)
        var peak := maxf(b.sole_left_local.y, b.sole_right_local.y)
        if i >= 46 and i < 270:
            check(b.mode == R.Mode.WALK and (b.contacts & 3) != 0, "walk loses both supports")
            mode_walk += int(b.mode == R.Mode.WALK)
            padded_walk += int(b.contacts == 3)
            walk_peak = maxf(walk_peak, peak)
            var score := absf(b.sole_left_local.z - b.sole_right_local.z) + peak * 1.5
            if score > walk_score:
                walk_score = score
                walk_pose = capture()
        if i > 337:
            check(b.mode == R.Mode.RUN, "run blend")
            flight += int((b.contacts & 3) == 0)
            run_peak = maxf(run_peak, peak)
            if b.contacts == 0:
                var score := minf(b.sole_left_local.y, b.sole_right_local.y)
                if score > run_score:
                    run_score = score
                    run_pose = capture()
    check(not walk_pose.is_empty() and not run_pose.is_empty(), "missing gait poses")
    frames.append(["WALK", "one stride phase", walk_pose])
    frames.append(["RUN", "sample with both feet lifted", run_pose])
    check(modes == [R.Mode.WALK, R.Mode.RUN] and mode_walk == 224 and padded_walk >= 40, "stand / walk / run thresholds")
    check(walk_peak > 0.071 and walk_peak < 0.083 and run_peak > 0.17 and run_peak <= 0.176 and flight >= 6, "stride amplitudes / run flight")
    stats.walk_lift_um = quant(walk_peak)
    stats.run_lift_um = quant(run_peak)
    stats.walk_double_support = padded_walk
    stats.run_flight_samples = flight

func pose_transaction() -> void:
    spawn()
    var no := frame(0, true, CMD.PHONE, 3)
    var b := observe(no)
    check(b.outcome == OUT.WRONG_STAGE and b.seen_token == 3 and b.accepted_token == 0, "phone guard without prop")
    check(observe(frame(0, true, CMD.JUMP, 2)).outcome == OUT.DUPLICATE, "older token")
    check(observe(frame(0, true, CMD.JUMP, 3)).outcome == OUT.DUPLICATE, "same token replay")
    for c in [CMD.SWIM, CMD.VEHICLE]:
        var tick := 4 if c == CMD.SWIM else 5
        check(observe(frame(0,true,c,tick)).outcome == OUT.UNSUPPORTED, "unsupported command mutates stage")
    var hold := observe(frame())
    var invalid: Array[F] = [null, frame(), frame(), frame(), frame(0,true,CMD.SIT,0), frame(0,true,CMD.NONE,99)]
    invalid[1].delta_us = 50_001
    invalid[2].speed_mps = NAN
    invalid[3].speed_mps = 6.01
    for f in invalid:
        var bad: R = actor.advance(f)
        check(not bad.frame_ok and bad.frame_error != &"" and bad.gait_phase_us == hold.gait_phase_us
            and bad.stage == hold.stage and bad.stage_us == hold.stage_us and bad.contacts == hold.contacts
            and bad.seen_token == hold.seen_token and bad.sole_left_local == hold.sole_left_local, "invalid frame mutated pose")
    stats.invalid_frames = invalid.size()

func air() -> void:
    spawn()
    var b := observe(frame(1.3,true,CMD.JUMP,1))
    check(b.stage == ST.TAKEOFF and b.outcome == OUT.ACCEPTED, "jump cue")
    for _i in 9:
        observe(frame(1.3))
    b = observe(frame(1.3,true,CMD.JUMP,2))
    check(b.stage == ST.TAKEOFF and b.outcome == OUT.BUSY, "repeat takeoff")
    b = observe(frame(0,false,CMD.SIT,3))
    check(b.stage == ST.AIR and b.outcome == OUT.AIRBORNE, "air guard")
    var lifted := -INF
    for i in 65:
        b = observe(frame(0,false))
        check(b.stage == ST.AIR and b.contacts == 0, "air contact / early landing")
        lifted = maxf(lifted, maxf(b.sole_left_local.y, b.sole_right_local.y))
        if i == 25:
            frames.append(["JUMP", "host airborne signal", capture()])
    stats.air_lift_um = quant(lifted)
    check(lifted > 0.22 and lifted < 0.31, "jump silhouette")
    b = observe(frame())
    check(b.stage == ST.LAND, "no host-driven landing")
    for _i in 22:
        b = observe(frame())
    check(b.stage == ST.LOCOMOTION and b.contacts == 3, "recover from landing")
    b = observe(frame(0,true,CMD.JUMP,4))
    check(b.stage == ST.TAKEOFF, "second takeoff")
    for _i in 24:
        b = observe(frame())
    check(b.stage == ST.LOCOMOTION, "takeoff timed out without host departure")

func top_of_part(mesh_name: String, point: Vector3) -> float:
    var m := meshes[mesh_name] as MeshInstance3D
    var xf: Transform3D = actor.global_transform.affine_inverse() * m.global_transform
    var a := m.mesh.surface_get_arrays(0)
    var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX]
    var xyz: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    var max_y := -INF
    for i in range(0, ids.size(), 3):
        var hit = Geometry3D.segment_intersects_triangle(point + Vector3.UP * 0.15, point + Vector3.DOWN * 0.15,
            xf * xyz[ids[i]], xf * xyz[ids[i+1]], xf * xyz[ids[i+2]])
        if hit is Vector3:
            max_y = maxf(max_y, hit.y)
    return max_y

func seated() -> void:
    spawn()
    var packet := frame(1.0,true,CMD.SIT,1)
    packet.has_seat = true
    packet.seat_local = SEAT
    check(observe(packet).outcome == OUT.MOVING, "sit accepted at speed")
    for _i in 24:
        observe(frame())
    packet.speed_mps = 0
    packet.token = 2
    packet.seat_local = Vector3(1, 0.46, 0)
    check(observe(packet).outcome == OUT.SEAT_INVALID, "invalid seat accepted")
    packet.token = 3
    packet.seat_local = SEAT
    var b := observe(packet)
    check(b.stage == ST.LOWER and b.outcome == OUT.ACCEPTED and b.sit_weight > 0, "sit rejected")
    var prev := b.sit_weight
    for _i in 47:
        var ignored := frame()
        ignored.has_seat = true
        ignored.seat_local = Vector3(0,0.9,0)
        b = observe(ignored)
        check(b.sit_weight >= prev, "sit blend reversed")
        prev = b.sit_weight
    check(b.stage == ST.SEATED and b.sit_weight == 1.0 and b.contacts == 31, "seat or palms not grounded")
    # The chair top is represented by the bottom of the pelvis mesh, not by
    # the furthest seat point. Verify its mesh independently of the readback.
    check(absf(min_mesh_y("hips") - SEAT.y) <= EPS and b.seat_contact_local.distance_to(SEAT) <= EPS, "seat geometry mismatch")
    var lap_l := absf(top_of_part("thigh_l", b.grip_left_local) - b.grip_left_local.y)
    var lap_r := absf(top_of_part("thigh_r", b.grip_right_local) - b.grip_right_local.y)
    var lap := maxf(lap_l, lap_r)
    stats.lap_max_error_um = quant(lap)
    check(lap < 0.022 and absf(min_mesh_y("palm_l") - b.grip_left_local.y) < EPS
        and absf(min_mesh_y("palm_r") - b.grip_right_local.y) < EPS, "palm does not meet lap proxy")
    frames.append(["SEATED", "palm and seat cues", capture()])
    check(observe(frame(0,true,CMD.JUMP,4)).outcome == OUT.BUSY, "seated jump bypass")
    b = observe(frame(0,true,CMD.STAND,5))
    check(b.stage == ST.RISE and b.outcome == OUT.ACCEPTED, "stand command")
    prev = b.sit_weight
    for _i in 47:
        b = observe(frame())
        check(b.sit_weight <= prev, "rise blend reversed")
        prev = b.sit_weight
    check(b.stage == ST.LOCOMOTION and b.sit_weight == 0.0 and b.contacts == 3, "standing still holds seat")
    packet.token = 6
    check(observe(packet).outcome == OUT.ACCEPTED, "second sit")
    for _i in 52:
        b = observe(frame())
    b = observe(frame(0.9))
    check(b.stage == ST.RISE and b.sit_weight < 1.0, "stale seated cue while moving")

func dexterity() -> void:
    spawn()
    var p := frame(0,true,CMD.PICKUP,1)
    p.has_grip_target = true
    p.grip_target_local = Vector3(0.28,0.81,-0.40)
    check(observe(p).outcome == OUT.TARGET_INVALID, "unreachable pickup accepted")
    p.token = 2
    p.grip_target_local = PICK
    var b := observe(p)
    check(b.outcome == OUT.ACCEPTED and b.gesture == G.REACH and not b.held_preview, "reach guard")
    for _i in 10:
        observe(frame())
    b = observe(frame(0,false))
    check(b.gesture == G.RETURN and not b.held_preview, "airborne reach attached")
    for _i in 30:
        observe(frame())
    p.token = 3
    b = observe(p)
    check(b.outcome == OUT.ACCEPTED and b.gesture == G.REACH, "second reach")
    var contacts := 0
    var pickup_error := INF
    for i in 78:
        b = observe(frame())
        if b.grip_target_contact:
            contacts += 1
            pickup_error = minf(pickup_error, b.grip_right_local.distance_to(PICK))
            check(b.held_preview and b.gesture == G.LIFT, "premature object binding")
        if i == 36:
            frames.append(["PICKUP", "right-palm IK at shelf", capture(true)])
    check(contacts >= 1 and pickup_error <= EPS and b.gesture == G.HOLD and b.held_preview, "pickup grip endpoint")
    stats.pickup_error_um = quant(pickup_error)
    check(observe(frame(0,true,CMD.JUMP,4)).outcome == OUT.BUSY, "held-object jump bypass")
    b = observe(frame(0,true,CMD.PHONE,5))
    check(b.outcome == OUT.ACCEPTED and b.gesture == G.PHONE_UP, "phone target did not start")
    for _i in 34:
        b = observe(frame())
    var ear := skel.get_bone_global_pose(4) * Vector3(0.132,0.093,-0.005)
    var err := ear.distance_to(b.grip_right_local)
    check(b.gesture == G.PHONE_HELD and b.held_preview and err <= EPS, "phone grip endpoint")
    stats.phone_error_um = quant(err)
    frames.append(["PHONE", "right hand at ear", capture(true)])
    b = observe(frame(0,true,CMD.PHONE,6))
    check(b.outcome == OUT.ACCEPTED and b.gesture == G.PHONE_DOWN, "phone cannot lower")
    for _i in 33:
        b = observe(frame())
    check(b.gesture == G.HOLD and b.held_preview, "lost hold after phone")
    b = observe(frame(0,true,CMD.RELEASE,7))
    check(b.outcome == OUT.ACCEPTED and b.gesture == G.RETURN and not b.held_preview, "release guard")
    for _i in 24:
        b = observe(frame())
    check(b.gesture == G.FREE and not b.held_preview, "release did not settle")

func capture(has_prop := false) -> Array:
    var faces: Array = []
    var xform: Transform3D = actor.global_transform.affine_inverse()
    for mesh in meshes.values():
        var mi := mesh as MeshInstance3D
        var loc := xform * mi.global_transform
        var a := mi.mesh.surface_get_arrays(0)
        var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX]
        var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
        var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
        var col: Color = mi.mesh.material.albedo_color
        for i in range(0, ids.size(), 3):
            faces.append([loc * verts[ids[i]], loc * verts[ids[i+1]],loc * verts[ids[i+2]],
                (loc.basis.inverse().transposed() * norms[ids[i]]).normalized(), col])
    if has_prop:
        var attachment := skel.get_node("grip_r/Anchor") as Marker3D
        var body_xf := xform * attachment.global_transform
        var h := Vector3(0.032,0.057,0.011)
        for side in [-1.0, 1.0]:
            var a := body_xf * Vector3(-h.x,-h.y,side*h.z)
            var b := body_xf * Vector3(h.x,-h.y,side*h.z)
            var c := body_xf * Vector3(h.x,h.y,side*h.z)
            var d := body_xf * Vector3(-h.x,h.y,side*h.z)
            var n := body_xf.basis * Vector3(0,0,side)
            var col := Color("#e8a655") if side > 0 else Color("#526e77")
            faces.append([a,b,c,n,col])
            faces.append([a,c,d,n,col])
    return faces

func run() -> void:
    ground()
    pose_transaction()
    air()
    seated()
    dexterity()
    check(floor_min >= -EPS and marker_error <= EPS, "floor or same-frame attachment drift")
    check(limb_error < EPS, "limb stretch")
    check(tracked_step < 0.060, "pose continuity")
    stats.min_floor_um = quant(floor_min)
    stats.max_socket_error_um = quant(marker_error)
    stats.max_chain_error_um = quant(limb_error)
    stats.max_step_um = quant(tracked_step)
    stats.frames = frame_count
    stats.socket_checks = anchor_calls
    stats.bones = BONES.size()
    stats.meshes = meshes.size()
    stats.trace_sha256 = "\n".join(trace).sha256_text()
    if errors.is_empty():
        var svg: String = load("res://sheet.gd").new().make(frames)
        var f := FileAccess.open("res://poses.svg", FileAccess.WRITE)
        f.store_string(svg)
        f.close()
        stats.sheet_sha256 = svg.sha256_text()
    actor.free()
    print("HUMAN_PROBE ", JSON.stringify({"stats":stats, "errors":errors}))
    quit(0 if errors.is_empty() else 2)
