extends RefCounted
## CPU diagram only. Uses imported flat colours and normals, back-face rejection
## and a centroid painter's sort. Not a GPU render, Z-buffer or shadow test.
const TIMES := [125000, 2500000, 2875000]
const LABELS := ["RAISED   /   IDLE", "EXTENDED   /   WALK", "LOWERED   /   WALK"]
var lines := PackedStringArray()

func label(x: int, y: int, size: int, color: String, value: String, heavy := false) -> void:
    lines.append('<text x="%d" y="%d" font-size="%d" font-weight="%d" fill="#%s">%s</text>' % [
        x, y, size, (700 if heavy else 400), color, value])

func draw_meshes(meshes: Array[MeshInstance3D], ids: Array, centre: Vector3,
        anchor: Vector2, eye: Vector3, scale: float) -> void:
    var axes := Basis.looking_at(-eye, Vector3.UP)
    var faces: Array = []
    var light := (axes.z * 0.65 + axes.y - axes.x * 0.58).normalized()
    for id in ids:
        var mi := meshes[id]
        var arrays := mi.mesh.surface_get_arrays(0)
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        for j in range(0, indices.size(), 3):
            var k := indices[j]
            var norm: Vector3 = mi.global_basis * arrays[Mesh.ARRAY_NORMAL][k]
            if norm.dot(axes.z) <= 0.0:
                continue
            var color: Color = arrays[Mesh.ARRAY_COLOR][k]
            color = color * (0.45 + 0.93 * maxf(norm.dot(light), 0.0)) + Color(0.007, 0.011, 0.014, 0)
            var rgb := color.linear_to_srgb().to_html(false)
            var shape := PackedStringArray()
            var z := 0.0
            for h in 3:
                var vertex: Vector3 = arrays[Mesh.ARRAY_VERTEX][indices[j + h]]
                var v := mi.to_global(vertex) - centre
                var p := anchor + scale * Vector2(axes.x.dot(v), -axes.y.dot(v))
                shape.append("%.1f %.1f" % [p.x, p.y])
                z += v.dot(axes.z)
            faces.append([z, '<path fill="#%s" stroke="#%s" d="M%sZ"/>' % [rgb, rgb, " ".join(shape)]])
    faces.sort_custom(func(a, b): return a[0] < b[0])
    for face in faces:
        lines.append(face[1])

func make(stage: Node3D, meshes: Array[MeshInstance3D]) -> String:
    lines.append('<svg xmlns="http://www.w3.org/2000/svg" width="1168" height="650" viewBox="0 0 1168 650" font-family="DejaVu Sans, sans-serif" stroke-width=".45">')
    lines.append('<title>OROM: three poses from the imported J3-014 rigid animation</title>')
    lines.append('<rect width="1168" height="650" fill="#112c32"/>')
    label(28, 31, 13, "edbd72", "OROM    /    RIG STUDIES    +    014", true)
    label(26, 72, 34, "f3f3dc", "Feather &amp; Fleece", true)
    label(840, 63, 15, "a6c9be", "8 s loop     /     2 Hz flap     /     1 Hz gait")
    for i in TIMES.size():
        var x := 24 + 376 * i
        var cx := x + 184
        stage.pose(TIMES[i])
        lines.append('<rect x="%d" y="96" width="368" height="483" rx="16" fill="#e8f0e6"/>' % x)
        label(x + 17, 127, 13, "144047", LABELS[i], true)
        label(x + 282, 127, 13, "3c6e6b", "%.3f s" % (TIMES[i] * 0.000001))
        lines.append('<path d="M%d 247h328M%d 330h328" stroke="#9dbeb2" stroke-dasharray="4 5"/>' % [x + 20, x + 20])
        draw_meshes(meshes, [0, 1, 2, 3], Vector3(-1.15, 1.06, 0.0),
            Vector2(cx, 247), Vector3(0.19, 0.32, -1.0), 139.0)
        lines.append('<ellipse cx="%d" cy="514" rx="119" ry="18" fill="#c2d8cb"/>' % cx)
        draw_meshes(meshes, [4, 5, 6, 7, 8, 9], Vector3(1.05, 0, -0.1),
            Vector2(cx, 513), Vector3(-1.0, 0.23, -0.62), 126.0)
        label(x + 72, 557, 11, "3c6e6b", "HOOF CONTACT", true)
        for j in 4:
            var low := INF
            var m := meshes[j + 6]
            for v in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
                low = minf(low, m.to_global(v).y)
            var fill := "1c6b5a" if low < 0.00001 else "edbd72"
            lines.append('<circle cx="%d" cy="553" r="6" fill="#%s"/>' % [x + 206 + 24 * j, fill])
    label(28, 615, 14, "e4e6ce", "Legs 0–3, left to right:   green = grounded   /   gold = lifted")
    label(720, 615, 14, "a6c9be", "Orthographic mesh projections, not GPU screenshots")
    lines.append('</svg>')
    return "\n".join(lines) + "\n"
