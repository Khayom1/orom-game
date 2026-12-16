extends SceneTree
## Observe transformed mesh vertices, not just the controller's angle variables.
const PERIOD := 8_000_000
const DT := 2_500
const N := 3200
const EPS := 0.00001
const PATHS := ["Bird", "Bird/LeftWing", "Bird/RightWing", "Bird/Tail",
    "Sheep", "Sheep/Head", "Sheep/Leg0", "Sheep/Leg1", "Sheep/Leg2", "Sheep/Leg3"]

var stage
var parts: Array[Node3D] = []
var meshes: Array[MeshInstance3D] = []
var vertices: Array[PackedVector3Array] = []
var errors: Array[String] = []
var stats := {}
var trace := PackedStringArray()

func _initialize() -> void:
    call_deferred("probe")

func check(condition: bool, label: String) -> void:
    if not condition and not errors.has(label):
        errors.append(label)
        print("REJECTED ", label)

func read_rigs() -> bool:
    var rig: Node3D = stage.get_node("Rigs")
    check(rig.find_children("*", "MeshInstance3D", true, false).size() == 10, "mesh count")
    var triangle_count := 0
    for path in PATHS:
        var part := rig.get_node_or_null(path) as Node3D
        if part == null:
            check(false, "missing " + path)
            return false
        var own := part.find_children("*", "MeshInstance3D", false, false)
        if own.size() != 1 or own[0].mesh == null:
            check(false, "no unique mesh at " + path)
            return false
        var mi := own[0] as MeshInstance3D
        check(mi.mesh.get_surface_count() == 1 and mi.is_visible_in_tree(), "hidden/split mesh")
        var arrays := mi.mesh.surface_get_arrays(0)
        var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        check(points.size() > 0 and indices.size() > 0 and indices.size() % 3 == 0, "empty/invalid mesh")
        triangle_count += int(indices.size() / 3.0)
        parts.append(part)
        meshes.append(mi)
        vertices.append(points)
    stats.triangles_instanced = triangle_count
    check(triangle_count == 450, "unexpected triangle count")
    return errors.is_empty()

func tip(index: int, direction: Vector3) -> Vector3:
    var farthest := vertices[index][0]
    for vertex in vertices[index]:
        if vertex.dot(direction) > farthest.dot(direction):
            farthest = vertex
    return farthest

func snapshot(t: int) -> Array[Transform3D]:
    stage.pose(t)
    var transforms: Array[Transform3D] = []
    for mi in meshes:
        transforms.append(mi.global_transform)
    return transforms

func test_clock() -> void:
    # Literal reference residues, including both extremes of a signed 64-bit counter.
    var cases := [[-1, 7999999], [PERIOD, 0], [2 * PERIOD + 123456, 123456],
        [9223372036854775807, 6775807], [-9223372036854775807 - 1, 1224192],
        [72057594039162503, 7162503]]
    for pair in cases:
        var reference := snapshot(pair[1])
        snapshot(3333333)
        var actual := snapshot(pair[0])
        check(stage.playhead_us == pair[1] and actual == reference, "clock reduction / seek")
    stats.clock_cases = cases.size()
    stage.pose(0)
    for test in [[KEY_LEFT, 7975000, false], [KEY_RIGHT, 0, false],
                 [KEY_SPACE, 0, true], [KEY_RIGHT, 25000, false], [KEY_HOME, 0, false]]:
        var event := InputEventKey.new()
        event.keycode = test[0]
        event.pressed = true
        stage._unhandled_key_input(event)
        check(stage.playhead_us == test[1] and stage.playing == test[2], "preview keys")
    stats.key_cases = 5

func test_motion() -> void:
    var camera := stage.get_node("Camera") as Camera3D
    var plinth := stage.get_node("Plinth") as MeshInstance3D
    var ground := plinth.to_global(plinth.get_aabb().end).y
    check(absf(ground) <= EPS and camera.current, "stage reference")
    var view := root.get_visible_rect().grow(-8.0)
    var left_tip := tip(1, Vector3.RIGHT)
    var right_tip := tip(2, Vector3.LEFT)
    var tail_tip := tip(3, Vector3.BACK)
    var muzzle := tip(5, Vector3.FORWARD)
    var last: Array[Vector3] = []
    var lowest := INF
    var mirror_error := 0.0
    var wing_low := INF
    var wing_high := -INF
    var tail_low := INF
    var tail_high := -INF
    var idle_low := INF
    var idle_high := -INF
    var peak := [0.0, 0.0, 0.0, 0.0]
    var peak_time := [0, 0, 0, 0]
    var z_min := [INF, INF, INF, INF]
    var z_max := [-INF, -INF, -INF, -INF]
    var min_support := 4
    var jump := 0.0
    var projected := 0
    var beats := 0
    var prev_elevation := 0.0
    var seam := 0.0
    var verified_stances := 0
    var verified_swings := 0
    for frame in range(N + 1):
        var t := frame * DT
        stage.pose(t)
        var l := meshes[1].to_global(left_tip)
        var r := meshes[2].to_global(right_tip)
        var tail := meshes[3].to_global(tail_tip)
        var nose := meshes[5].to_global(muzzle)
        var current: Array[Vector3] = [l, r, tail, nose]
        var centre := parts[0].global_position
        check(parts[1].position == Vector3(0.21, 0.55, 0) and parts[2].position == Vector3(-0.21, 0.55, 0), "wing pivots")
        check(parts[3].position == Vector3(0, 0.52, 0.32) and parts[5].position == Vector3(0, 0.68, -0.52), "head / tail pivots")
        mirror_error = maxf(mirror_error, Vector3(l.x + r.x - 2 * centre.x, l.y - r.y, l.z - r.z).length())
        wing_low = minf(wing_low, l.y)
        wing_high = maxf(wing_high, l.y)
        var elevation := l.y - centre.y - 0.68
        if frame > 0 and elevation > 0.0 and prev_elevation <= 0.0:
            beats += 1
        prev_elevation = elevation
        tail_low = minf(tail_low, tail.y - centre.y)
        tail_high = maxf(tail_high, tail.y - centre.y)
        if t <= 1500000:
            idle_low = minf(idle_low, nose.y)
            idle_high = maxf(idle_high, nose.y)
        var support := 0
        var row := PackedInt32Array([t, roundi(l.y * 1000000), roundi(r.y * 1000000),
            roundi(tail.y * 1000000), roundi(nose.y * 1000000)])
        for i in 4:
            var idx := 6 + i
            var xf := meshes[idx].global_transform
            var bottom := INF
            for vertex in vertices[idx]:
                bottom = minf(bottom, (xf * vertex).y - ground)
            var sole := xf * Vector3(0, -0.68, 0)
            current.append(sole)
            lowest = minf(lowest, bottom)
            row.append(roundi(bottom * 1000000))
            row.append(roundi(sole.z * 1000000))
            if bottom <= EPS:
                support += 1
            if t <= 1500000 or t >= 7500000:
                var initial_z := -0.30 if i % 2 == 0 else 0.31
                check(absf(bottom) <= EPS and absf(sole.z - initial_z) <= EPS, "idle foot slide")
            if t >= 2000000 and t < 7000000:
                var phase_us := (t + i * 250000) % 1000000
                if phase_us <= 625000:
                    check(absf(bottom) <= EPS, "stance loss")
                    verified_stances += 1
                elif phase_us >= 630000 and phase_us <= 995000:
                    check(bottom > EPS, "missing swing")
                    verified_swings += 1
            if t >= 2000000 and t < 3000000:
                if bottom > peak[i]:
                    peak[i] = bottom
                    peak_time[i] = t - 2000000
                z_min[i] = minf(z_min[i], sole.z)
                z_max[i] = maxf(z_max[i], sole.z)
        min_support = mini(support, min_support)
        trace.append(str(row))
        if not last.is_empty():
            for i in current.size():
                var step := current[i].distance_to(last[i])
                jump = maxf(jump, step)
                if frame == N:
                    seam = maxf(seam, step)
        last = current
        if frame % 16 == 0:
            for i in meshes.size():
                var xf := meshes[i].global_transform
                check(xf.is_finite() and xf.basis.is_conformal() and absf(xf.basis.determinant() - 1.0) < EPS, "nonrigid pose")
                for vertex in vertices[i]:
                    var world := xf * vertex
                    check(not camera.is_position_behind(world) and view.has_point(camera.unproject_position(world)), "camera crop")
                    projected += 1
    check(wing_high - wing_low > 0.95 and beats == 16, "wing stroke / frequency")
    check(mirror_error < EPS, "mirrored wings")
    check(tail_high - tail_low > 0.13, "tail lag movement")
    check(idle_high - idle_low > 0.06, "idle head")
    check(lowest >= -EPS and min_support >= 2, "floor penetration / support")
    check(peak_time == [812500, 562500, 312500, 62500], "four-beat order")
    check(jump < 0.024 and seam < 0.024, "discontinuous movement")
    stats.hoof_lift_um = []
    stats.hoof_sweep_um = []
    for i in 4:
        check(absf(peak[i] - 0.067) <= EPS and z_max[i] - z_min[i] > 0.32, "stride amplitude")
        stats.hoof_lift_um.append(roundi(peak[i] * 1000000))
        stats.hoof_sweep_um.append(roundi((z_max[i] - z_min[i]) * 1000000))
    stats.swing_peaks_us = peak_time
    stats.support_min = min_support
    stats.ground_min_um = roundi(lowest * 1000000)
    stats.mirror_max_um = roundi(mirror_error * 1000000)
    stats.wing_range_um = roundi((wing_high - wing_low) * 1000000)
    stats.tail_range_um = roundi((tail_high - tail_low) * 1000000)
    stats.idle_muzzle_range_um = roundi((idle_high - idle_low) * 1000000)
    stats.step_max_um = roundi(jump * 1000000)
    stats.seam_step_um = roundi(seam * 1000000)
    stats.stance_checks = verified_stances
    stats.swing_checks = verified_swings
    stats.flaps = beats
    stats.projected_vertices = projected
    stats.samples = trace.size()
    stats.period_us = PERIOD
    stats.sample_us = DT
    stats.trace_sha256 = "\n".join(trace).sha256_text()

func probe() -> void:
    stage = load("res://preview.tscn").instantiate()
    root.add_child(stage)
    var wing := stage.get_node("Rigs/Bird/LeftWing") as Node3D
    var initial := wing.global_transform
    var advanced := false
    for i in 4:
        await process_frame
        if stage.playhead_us > 0 and wing.global_transform != initial:
            advanced = true
    check(advanced, "live process stalled")
    stats.live_process = advanced
    stage.set_process(false)
    if read_rigs():
        test_clock()
        test_motion()
        var svg: String = load("res://sheet.gd").new().make(stage, meshes)
        var output := FileAccess.open("res://poses.svg", FileAccess.WRITE)
        output.store_string(svg)
        output.close()
        stats.sheet_sha256 = svg.sha256_text()
    stage.free()
    print("ANIMATION_PROBE ", JSON.stringify({"stats":stats, "errors":errors}))
    quit(0 if errors.is_empty() else 2)
