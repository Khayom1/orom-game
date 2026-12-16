extends SceneTree
const F = preload("res://extension/environment_input.gd")
const O = preload("res://extension/environment_readback.gd")
const P = preload("res://extension/sample_profiles.gd")
const C := F.Command
const OC := F.Occupancy
const R := O.Result
const S := O.Stage
const EPS := 0.00002
const YAWED := Transform3D(Basis(Vector3.UP,0.52),Vector3(-3.1,2.0,4.7))
var view
var skel: Skeleton3D
var mesh_map: Dictionary
var errors: Array[String] = []
var stats := {}
var captured: Array = []
var trace := PackedStringArray()
var seq := 0
var frames := 0
var sockets := 0
var max_socket_error := 0.0
var max_bone_error := 0.0

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, msg: String) -> void:
    if not ok and not errors.has(msg):
        errors.append(msg)
        print("REJECTED ",msg)

func quant(n: float) -> int:
    return roundi(n*1e6)

func spawn() -> void:
    if is_instance_valid(view):
        view.free()
    view = load("res://extension/extension.tscn").instantiate()
    root.add_child(view)
    view.transform = YAWED
    skel = view.get_node("Motion/Rig/Skeleton3D")
    check(skel.get_bone_count() == 19 and skel.get_bone_name(4) == "head", "producer ABI")
    mesh_map = {}
    for m in skel.find_children("*","MeshInstance3D",true,false):
        mesh_map[str(m.name)] = m
    check(mesh_map.size() == 32, "producer mesh count")
    seq = 0

func number() -> int:
    seq += 1
    return seq

func observe(f: F) -> O:
    var a: O = view.advance(f)
    frames += 1
    var values := point_values(a)
    var keys := ["grip_l","grip_r","sole_l","sole_r","seat_contact","head_look"]
    check(view.transform.is_equal_approx(YAWED), "changed host transform")
    check(a.phase_us >= 0 and a.phase_us < 1_000_000 and a.stage_fraction >= 0.0 and a.stage_fraction <= 1.0, "phase bound")
    var row := [a.stage,a.result,a.fault,a.contacts,a.phase_us,quant(a.stage_fraction)]
    for i in values.size():
        var observed: Vector3 = values[i]
        var actual := skel.get_node(keys[i]+"/Anchor") as Marker3D
        var e: float = observed.distance_to(view.to_local(actual.global_position))
        check(observed.is_finite() and is_finite(e), "finite socket")
        max_socket_error = maxf(max_socket_error,e)
        sockets += 1
        row.append(quant(observed.x))
        row.append(quant(observed.y))
        row.append(quant(observed.z))
    for rule in [[5,6,0.275],[6,7,0.265],[8,9,0.275],[9,10,0.265],
                 [11,12,0.435],[12,13,0.43],[15,16,0.435],[16,17,0.43]]:
        var l := skel.get_bone_global_pose(rule[0])
        var r := skel.get_bone_global_pose(rule[1])
        var err := absf(l.origin.distance_to(r.origin)-rule[2])
        max_bone_error = maxf(max_bone_error,err)
        check(l.is_finite() and l.basis.is_conformal() and absf(l.basis.determinant()-1.0) <= EPS, "nonrigid bone")
    trace.append(str(row))
    return a

func point_values(a: O) -> Array:
    return [a.hand_l,a.hand_r,a.sole_l,a.sole_r,a.pelvis_seat,a.head_look]

func max_change(a: Array,b: Array) -> float:
    var max_err := 0.0
    for i in a.size():
        max_err = maxf(max_err,a[i].distance_to(b[i]))
    return max_err

func capture(label: String, caption: String, style: int) -> void:
    var triangles: Array = []
    var space: Transform3D = view.global_transform.affine_inverse()
    for src in mesh_map.values():
        var m := src as MeshInstance3D
        var transform := space*m.global_transform
        var rows: Array = m.mesh.surface_get_arrays(0)
        var ids: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
        var verts: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array = rows[Mesh.ARRAY_NORMAL]
        for i in range(0, ids.size(), 3):
            triangles.append([transform*verts[ids[i]],transform*verts[ids[i+1]],transform*verts[ids[i+2]],
                (transform.basis.inverse().transposed()*normals[ids[i]]).normalized(),m.mesh.material.albedo_color])
    captured.append([label,caption,style,triangles])

func swim() -> void:
    spawn()
    var neutral := observe(P.dry(number()))
    var n := observe(P.water(number(),C.ENTER_WATER,1))
    check(n.result == R.ACCEPTED and n.stage == S.ENTER_WATER and n.stage_fraction > 0.0, "enter water")
    var last := n
    var previous_phase := n.phase_us
    var previous_contacts := n.contacts
    var changes_l := 0
    var changes_r := 0
    var wraps := 0
    var head := INF
    var highest := [-INF,-INF]
    var lowest := [INF,INF]
    var flutter_min := INF
    var flutter_max := -INF
    var max_step := 0.0
    var mask_both := 0
    var full_samples := 0
    for i in 560:
        var f := P.water(number())
        f.stroke_effort = 0.22 if i < 280 else 0.88
        n = observe(f)
        max_step = maxf(max_step,max_change(point_values(n),point_values(last)))
        last = n
        if n.stage == S.SWIMMING:
            full_samples += 1
            check(n.contacts & 511 == 0 and n.contacts & 2048 != 0, "dry contacts or head below water")
            head = minf(head,n.head_look.y-P.LEVEL)
            for j in 2:
                var hand := n.hand_l if j == 0 else n.hand_r
                highest[j] = maxf(highest[j],hand.y-P.LEVEL)
                lowest[j] = minf(lowest[j],hand.y-P.LEVEL)
                check(bool(n.contacts & (512 << j)) == (hand.y < P.LEVEL), "water cue mismatch")
            changes_l += int((previous_contacts & 512) != (n.contacts & 512))
            changes_r += int((previous_contacts & 1024) != (n.contacts & 1024))
            wraps += int(n.phase_us < previous_phase)
            mask_both += int(n.contacts & 1536 == 1536)
            flutter_min = minf(flutter_min,n.sole_l.y-n.sole_r.y)
            flutter_max = maxf(flutter_max,n.sole_l.y-n.sole_r.y)
            if i == 172:
                capture("FRONT CRAWL", "Synthetic waterline and opposite recovery",1)
        previous_contacts = n.contacts
        previous_phase = n.phase_us
    check(n.stage == S.SWIMMING and full_samples == 504 and wraps >= 5 and changes_l >= 9 and changes_r >= 9 and mask_both > 60, "stroke sequencing")
    check(head > 0.055 and head < 0.090, "head clearance")
    stats.water_hand_above_um = [quant(highest[0]),quant(highest[1])]
    stats.water_hand_below_um = [quant(lowest[0]),quant(lowest[1])]
    check(highest[0] > 0.062 and highest[1] > 0.062 and lowest[0] < -0.248 and lowest[1] < -0.248, "stroke amplitude")
    check(flutter_min < -0.167 and flutter_max > 0.167, "flutter alternation")
    var denied := observe(P.water(number(),C.EXIT_WATER,2))
    check(denied.result == R.UNSAFE and denied.stage == S.SWIMMING, "exit without shore")
    var portal := P.water(number(),C.EXIT_WATER,3)
    portal.shore_clear = true
    n = observe(portal)
    check(n.result == R.ACCEPTED and n.stage == S.LEAVE_WATER, "exit water")
    for i in 57:
        portal = P.water(number())
        portal.shore_clear = true
        var prior := n
        n = observe(portal)
        max_step = maxf(max_step,max_change(point_values(n),point_values(prior)))
        if i == 14:
            capture("EXIT WATER", "Host shore support still required",1)
    check(n.stage == S.IDLE and n.contacts == 3 and max_change(point_values(n),point_values(neutral)) <= EPS, "water returns to neutral")
    check(max_step < 0.123, "water transition continuity")
    stats.water_head_clearance_um = quant(head)
    stats.water_left_hand_range_um = quant(highest[0]-lowest[0])
    stats.water_right_hand_range_um = quant(highest[1]-lowest[1])
    stats.water_crossings = [changes_l,changes_r]
    stats.water_wraps = wraps
    stats.water_flutter_peak_um = quant(maxf(flutter_max,-flutter_min))
    stats.water_step_um = quant(max_step)

func shoe_clear(m: MeshInstance3D, sill: Vector3) -> Vector2:
    var min_floor := INF
    var sill_min := INF
    var xf: Transform3D = view.global_transform.affine_inverse()*m.global_transform
    for v in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
        var t: Vector3 = xf*v
        min_floor = minf(min_floor,t.y)
        if absf(t.x-sill.x) <= 0.055 and absf(t.z-sill.z) <= 0.076:
            sill_min = minf(sill_min,t.y-sill.y)
    return Vector2(min_floor,sill_min)

func sole_at(position: Vector3, suffix: String) -> float:
    var bottom := INF
    for label in ["tread","toe_tread"]:
        var m := mesh_map[label+suffix] as MeshInstance3D
        var xf: Transform3D = view.global_transform.affine_inverse()*m.global_transform
        var a := m.mesh.surface_get_arrays(0)
        var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX]
        var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
        for k in range(0,ids.size(),3):
            var hit = Geometry3D.segment_intersects_triangle(position+Vector3.UP*0.17,position-Vector3.UP*0.17,
                xf*points[ids[k]],xf*points[ids[k+1]],xf*points[ids[k+2]])
            if hit is Vector3:
                bottom = minf(bottom,hit.y)
    return bottom

func seat_one(side: float) -> void:
    spawn()
    var n := observe(P.dry(number()))
    var initial := point_values(n)
    var all: Array = [initial]
    var mirrored := Vector3(side,1,1)
    var sill := P.SILL*mirrored
    var brace := P.BRACE*mirrored
    var well := P.WELL*mirrored
    var seat := P.SEAT*mirrored
    var brace_count := 0
    var sill_count := [0,0]
    var support := 0
    var max_step := 0.0
    var no_penetration := INF
    var sill_touch := 0.0
    var min_floor := INF
    for i in 138:
        var f := P.seat(number(),C.ENTER_SEAT if i == 0 else C.NONE,1 if i == 0 else 0,side)
        n = observe(f)
        check(n.stage == (S.SEATED if i == 137 else S.ENTER_SEAT), "seat entry phase")
        if i == 0:
            check(n.result == R.ACCEPTED, "seat entry request")
        max_step = maxf(max_step,max_change(all[-1],point_values(n)))
        all.append(point_values(n))
        if n.contacts & 399 != 0:
            support += 1
        var sole := [n.sole_l,n.sole_r]
        for j in 2:
            var suffix := "_l" if j == 0 else "_r"
            for name in ["tread","toe_tread"]:
                var q := shoe_clear(mesh_map[name+suffix],sill)
                min_floor = minf(min_floor,q.x)
                no_penetration = minf(no_penetration,q.y)
            if n.contacts & (4 << j):
                check(sole[j].distance_to(sill) <= 0.002 + EPS, "sill contact cue")
                sill_count[j] += 1
                sill_touch = maxf(sill_touch,absf(sole_at(sill,suffix)-sill.y))
            if n.contacts & (128 << j):
                check(sole[j].distance_to(well + Vector3(-0.116 if j==0 else 0.116,0,0)) <= 0.002 + EPS, "footwell contact cue")
        if n.contacts & (16 if side < 0 else 32):
            var hand := n.hand_l if side < 0 else n.hand_r
            check(hand.distance_to(brace) <= 0.002 + EPS, "brace point not reached")
            brace_count += 1
            if side > 0 and i == 26:
                capture("BRACED ENTRY", "Palms and sole use named fixture anchors",2)
    check(support == 138 and sill_count[0] >= 4 and sill_count[1] >= 4 and brace_count >= 36, "seat support phases")
    check(min_floor >= -EPS and no_penetration >= -0.002 and sill_touch <= 0.002+EPS and n.contacts == 448
        and n.pelvis_seat.distance_to(seat) <= EPS, "seat mesh clearance or endpoint")
    if side > 0:
        capture("SEATED", "Pelvis and both feet meet their proxies",3)
    var rejected := observe(P.seat(number(),C.EXIT_SEAT,2,side))
    check(rejected.result == R.OWNER_REQUIRED and rejected.stage == S.SEATED, "exit without occupant")
    var f := P.seat(number(),C.EXIT_SEAT,3,side)
    f.occupancy = OC.THIS_PREVIEW
    var last := n
    var reverse_max := 0.0
    for i in 138:
        n = observe(f)
        if i == 0:
            check(n.result == R.ACCEPTED, "seat exit request")
        var err := max_change(point_values(n),all[137-i])
        reverse_max = maxf(reverse_max,err)
        max_step = maxf(max_step,max_change(point_values(n),point_values(last)))
        last = n
        f = P.seat(number(),C.NONE,0,side)
        f.occupancy = OC.THIS_PREVIEW
    check(n.stage == S.IDLE and n.contacts == 3 and reverse_max <= EPS, "seat exit must reverse")
    check(max_step < 0.110, "seat transition continuity")
    var slot := "left" if side < 0 else "right"
    stats["seat_"+slot+"_brace_samples"] = brace_count
    stats["seat_"+slot+"_sill_samples"] = sill_count
    stats["seat_"+slot+"_support_samples"] = support
    stats["seat_"+slot+"_joint_step_um"] = quant(max_step)
    stats["seat_"+slot+"_reverse_error_um"] = quant(reverse_max)
    stats["seat_"+slot+"_sill_um"] = quant(no_penetration)
    stats["seat_"+slot+"_sill_touch_um"] = quant(sill_touch)

func fault_isolation() -> void:
    spawn()
    var initial := observe(P.dry(number()))
    var sample := P.water(number(),C.ENTER_WATER,1)
    sample.geometry_sequence = sample.sequence-1
    var n := observe(sample)
    check(n.result == R.STALE_GEOMETRY and n.stage == S.IDLE and n.seen_token == 1, "stale geometry allowed entry")
    sample = P.water(number(),C.ENTER_WATER,1)
    check(observe(sample).result == R.DUPLICATE_TOKEN, "duplicate command replay")
    var invalid := P.water(number(),C.ENTER_WATER,2)
    invalid.stroke_effort = NAN
    n = observe(invalid)
    check(n.result == R.INVALID_FRAME and n.stage == S.IDLE and n.seen_token == 1, "invalid envelope mutation")
    sample = P.water(number(),C.ENTER_WATER,2)
    n = observe(sample)
    var old := n
    sample = P.water(seq,C.ENTER_SEAT,3)
    n = observe(sample)
    check(n.result == R.STALE_SEQUENCE and n.seen_token == old.seen_token
        and n.phase_us == old.phase_us and max_change(point_values(n),point_values(old)) == 0, "replayed sample advanced pose")
    sample = P.water(number())
    sample.water_y += 0.021
    n = observe(sample)
    check(n.result == R.REVISED and n.stage == S.FAULT_HOLD and n.contacts == 0 and n.fault == R.REVISED
        and max_change(point_values(n),point_values(old)) == 0, "waterline revision did not hold")
    var reset := P.dry(number(),C.RESET_VISUAL,4)
    n = observe(reset)
    check(n.result == R.UNSAFE and n.stage == S.FAULT_HOLD, "unsafe reset")
    reset = P.dry(number(),C.RESET_VISUAL,5)
    reset.reset_clear = true
    n = observe(reset)
    check(n.result == R.ACCEPTED and n.stage == S.IDLE and n.contacts == 3
        and max_change(point_values(n),point_values(initial)) <= EPS, "host-approved visual reset")

    sample = P.seat(number(),C.ENTER_SEAT,6)
    sample.stationary = false
    check(observe(sample).result == R.UNSAFE, "moving vehicle accepted")
    sample = P.seat(number(),C.ENTER_SEAT,7)
    sample.occupancy = OC.OTHER
    check(observe(sample).result == R.OCCUPIED, "occupied seat entry")
    sample = P.seat(number(),C.ENTER_SEAT,8)
    sample.trajectory_clear = false
    check(observe(sample).result == R.UNSAFE, "host denial bypassed")
    sample = P.seat(number(),C.ENTER_SEAT,9)
    sample.sill_top.x = -0.44
    check(observe(sample).result == R.INVALID_GEOMETRY, "wrong-side sill accepted")
    sample = P.seat(number(),C.ENTER_SEAT,10)
    sample.has_blocker = true
    sample.blocker = AABB(Vector3(0.19,0.20,-0.092),Vector3(0.13,0.09,0.14))
    n = observe(sample)
    check(n.result == R.UNSAFE and n.stage == S.IDLE and max_change(point_values(n),point_values(initial)) == 0, "sampled blocker accepted")
    sample = P.seat(number(),C.ENTER_SEAT,11)
    sample.has_blocker = true
    sample.blocker = AABB(Vector3(-1.19,0.24,0.86),Vector3(0.07,0.06,0.06))
    n = observe(sample)
    check(n.result == R.ACCEPTED and n.stage == S.ENTER_SEAT, "clear blocker falsely rejected")
    old = n
    sample = P.seat(number())
    sample.has_blocker = true
    sample.blocker = AABB(Vector3(-1.19,0.24,0.86),Vector3(0.07,0.06,0.06))
    sample.occupancy = OC.OTHER
    n = observe(sample)
    check(n.result == R.OCCUPIED and n.stage == S.FAULT_HOLD and n.contacts == 0
        and max_change(point_values(n),point_values(old)) == 0, "occupied midroute did not hold")
    reset = P.dry(number(),C.RESET_VISUAL,12)
    reset.reset_clear = true
    check(observe(reset).result == R.ACCEPTED, "second reset")
    old = observe(P.seat(number(),C.ENTER_SEAT,13))
    sample = P.seat(number())
    sample.sill_top.x = 0.43
    n = observe(sample)
    check(n.result == R.REVISED and n.stage == S.FAULT_HOLD and n.contacts == 0
        and max_change(point_values(n),point_values(old)) == 0, "changed seat anchors did not hold")

func preview_cycle() -> void:
    var preview := load("res://extension/preview.tscn").instantiate() as Node3D
    root.add_child(preview)
    preview.set_process(false)
    var exhibit := preview.get_node("PreviewRig")
    var observed := {}
    for _i in 549:
        preview.playback()
        var r: O = exhibit.observe(R.NONE)
        observed[r.stage] = int(observed.get(r.stage,0))+1
    check(not observed.has(S.FAULT_HOLD) and observed.size() == 7, "preview did not show all phases")
    stats.preview_stages = observed.size()
    stats.preview_presentation_ticks = 549
    preview.free()

func run() -> void:
    swim()
    seat_one(1)
    seat_one(-1)
    fault_isolation()
    preview_cycle()
    check(max_socket_error <= EPS, "same-frame socket drift")
    check(max_bone_error <= EPS, "limb length drift")
    stats.frames = frames
    stats.sockets = sockets
    stats.max_socket_error_um = quant(max_socket_error)
    stats.max_bone_error_um = quant(max_bone_error)
    stats.trace_sha256 = "\n".join(trace).sha256_text()
    if errors.is_empty():
        var diagram: String = load("res://sheet.gd").new().make(captured)
        var f := FileAccess.open("res://poses.svg",FileAccess.WRITE)
        f.store_string(diagram)
        f.close()
        stats.sheet_sha256 = diagram.sha256_text()
    view.free()
    print("ENVIRONMENT_PROBE ",JSON.stringify({"errors":errors,"stats":stats}))
    quit(0 if errors.is_empty() else 2)
