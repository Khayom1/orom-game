extends RefCounted
## Native transformed preview triangles, CPU projection. Not rendered GPU pixels.
var svg := PackedStringArray()
var inks: Dictionary = {}

func label(x: int, y: int, size: int, color: String, s: String, bold := false) -> void:
    svg.append('<text x="%d" y="%d" font-size="%d" font-weight="%d" fill="#%s">%s</text>' % [
        x,y,size,(700 if bold else 400),color,s])

func make(frames: Array) -> String:
    svg.append('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1220 782" width="1220" height="782" font-family="DejaVu Sans, sans-serif">')
    svg.append('<title>OROM ground, air and rest: native human motion study</title>')
    svg.append('<rect width="1220" height="782" fill="#16353e"/>')
    label(24, 27, 12, "e5b66e", "OROM    /    LR-123    /    RIG STUDIES  05", true)
    label(23, 64, 32, "f2ecd7", "Ground, Air, Rest", true)
    label(764, 44, 14, "d2e4d9", "7 poses from a 19-bone original metric rig")
    for i in frames.size():
        var x := 24 + (i % 4) * 296
        var y := 85 + floori(i / 4.0) * 316
        var panel := frames[i] as Array
        svg.append('<rect x="%d" y="%d" width="284" height="304" rx="13" fill="#e9ede0"/>' % [x,y])
        label(x + 16,y + 25, 14, "1b514f", "0%d   %s" % [i+1,panel[0]], true)
        label(x + 16,y + 283, 12, "416769", panel[1])
        var cx := float(x + 142)
        var cy := float(y + 247)
        svg.append('<ellipse cx="%d" cy="%d" rx="75" ry="11" fill="#c7d4c6"/>' % [cx,cy+1])
        if i == 4:
            svg.append('<path fill="#aa8768" d="M%d %d h64 v5 h-64zM%d %d h6 v48 h-6zM%d %d h6 v48 h-6z"/>' % [
                cx-28,cy-55,cx-24,cy-51,cx+29,cy-51])
        var eye := Vector3(0.8,0.18,-1.0) if i == 0 or i == 5 or i == 6 else Vector3(1.0,0.18,-0.58)
        var pose_x := cx + (12.0 if i == 4 else 0.0)
        svg.append('<g stroke-width=".48" stroke-linejoin="round">')
        project(panel[2], Vector2(pose_x,cy), eye)
        svg.append('</g>')
    var xx := 24 + 3 * 296
    var yy := 401
    svg.append('<rect x="%d" y="%d" width="284" height="304" rx="13" fill="#2a4c53"/>' % [xx,yy])
    label(xx + 18, yy + 31, 13, "e6b76a", "READING THE STUDY", true)
    label(xx + 18, yy + 69, 13, "edf2df", "Local poses; +Y up, -Z forward.")
    label(xx + 18, yy + 96, 13, "edf2df", "Foot and palm hints, not physics.")
    label(xx + 18, yy + 123, 13, "edf2df", "Phone is a rigid visual stand-in.")
    label(xx + 18, yy + 150, 13, "edf2df", "Host motion and inventory excluded.")
    label(xx + 18, yy + 199, 12, "b8d7cb", "Geometry from Godot’s")
    label(xx + 18, yy + 221, 12, "b8d7cb", "actual sampled transforms.")
    label(xx + 18, yy + 255, 12, "b8d7cb", "Static diagram, not GPU output.")
    label(24, 747, 14, "d6e3d7", "Rigid low-poly preview / 4.6.3 Linux headless")
    var style := PackedStringArray()
    for color in inks:
        style.append(".%s{fill:#%s;stroke:#%s}" % [inks[color],color,color])
    svg.insert(2, '<style>' + "".join(style) + '</style>')
    svg.append('</svg>')
    return "\n".join(svg) + "\n"

func project(faces: Array, origin: Vector2, eye: Vector3) -> void:
    var axes := Basis.looking_at(-eye, Vector3.UP)
    var list: Array = []
    var light := (axes.z*0.67 + axes.y - axes.x*0.35).normalized()
    for triangle in faces:
        var n: Vector3 = triangle[3]
        if n.dot(axes.z) <= 0.0:
            continue
        var color: Color = triangle[4]
        var shading := clampf(0.58 + 0.52 * n.dot(light),0.43,1.08)
        var rgba := (color.srgb_to_linear() * shading).linear_to_srgb()
        var d := PackedStringArray()
        var depth := 0.0
        for i in 3:
            var v: Vector3 = triangle[i]
            var p := origin + 112.0 * Vector2(v.dot(axes.x),-v.dot(axes.y))
            d.append("%d %d" % [roundi(p.x),roundi(p.y)])
            depth += v.dot(axes.z)
        var color_key := rgba.to_html(false)
        if not inks.has(color_key):
            inks[color_key] = "p%d" % inks.size()
        list.append([depth,'<path class="%s" d="M%sZ"/>' % [inks[color_key]," ".join(d)]])
    list.sort_custom(func(a,b): return a[0] < b[0])
    for face in list:
        svg.append(face[1])
