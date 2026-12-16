extends RefCounted
## CPU orthographic diagram from the actual producer meshes read after the native pose.
var svg := PackedStringArray()
var colors: Dictionary = {}

func label(x: int,y: int,size: int,color: String,t: String,bold := false) -> void:
    svg.append('<text x="%d" y="%d" font-size="%d" font-weight="%d" fill="#%s">%s</text>' % [
        x,y,size,(700 if bold else 400),color,t])

func to_2d(v: Vector3, origin: Vector2, axes: Basis, scale: float) -> Vector2:
    return origin + Vector2(v.dot(axes.x),-v.dot(axes.y))*scale

func project_path(points: Array, origin: Vector2, axes: Basis, scale: float, color: String) -> void:
    var path := PackedStringArray()
    for raw in points:
        var p := to_2d(raw,origin,axes,scale)
        path.append("%d %d" % [roundi(p.x),roundi(p.y)])
    svg.append('<path fill="#%s" d="M%sZ"/>' % [color," ".join(path)])

func frame_faces(faces: Array, origin: Vector2, axes: Basis, scale: float) -> void:
    var painter: Array = []
    var light := (axes.z*0.62 + axes.y - axes.x*0.31).normalized()
    for tri in faces:
        var normal: Vector3 = tri[3]
        if normal.dot(axes.z) <= 0.0:
            continue
        var base: Color = tri[4]
        var color := (base.srgb_to_linear()*clampf(0.62+0.49*normal.dot(light),0.43,1.07)).linear_to_srgb().to_html(false)
        if not colors.has(color):
            colors[color] = "p%d" % colors.size()
        var contour := PackedStringArray()
        var depth := 0.0
        for i in 3:
            var p := to_2d(tri[i],origin,axes,scale)
            contour.append("%d %d" % [roundi(p.x),roundi(p.y)])
            depth += tri[i].dot(axes.z)
        painter.append([depth,'<path class="%s" d="M%sZ"/>' % [colors[color]," ".join(contour)]])
    painter.sort_custom(func(a,b): return a[0] < b[0])
    svg.append('<g stroke-width=".5" stroke-linejoin="round">')
    for row in painter:
        svg.append(row[1])
    svg.append('</g>')

func make(stills: Array) -> String:
    svg.append('<svg xmlns="http://www.w3.org/2000/svg" width="1176" height="733" viewBox="0 0 1176 733" font-family="DejaVu Sans, sans-serif">')
    svg.append('<title>OROM waterline and threshold: unmodified human shell in native visual fixtures</title>')
    svg.append('<rect width="1176" height="733" fill="#15363e"/>')
    label(25,26,13,"e6b46d","OROM   /   LR-123   /   C5 INTEGRATION STUDY",true)
    label(24,65,34,"eef0de","Waterline and Threshold",true)
    label(743,53,14,"c4e3d9","Pinned human rig   /   19 bones   /   visual only")
    for i in stills.size():
        var x := 24+(i%2)*572
        var y := 83+floori(i/2.0)*304
        var row: Array = stills[i]
        var in_water: bool = row[2] == 1
        var axes := Basis.looking_at(-Vector3(0.87,0.20,-0.49) if in_water else -Vector3(0.54,0.19,-0.85),Vector3.UP)
        var origin := Vector2(x+258,y+(242 if in_water else 224))
        var scale := 126.0 if in_water else 116.0
        svg.append('<rect x="%d" y="%d" width="552" height="285" rx="14" fill="#e9ecdF"/>' % [x,y])
        label(x+18,y+26,14,"20504e","0%d   %s" % [i+1,row[0]],true)
        if in_water:
            project_path([Vector3(-0.9,0.78,-0.99),Vector3(0.9,0.78,-0.99),
                Vector3(0.9,0.78,1.04),Vector3(-0.9,0.78,1.04)],origin,axes,scale,"b3dcd7")
        else:
            project_path([Vector3(-0.4,0,-0.63),Vector3(1.06,0,-0.63),
                Vector3(1.06,0,0.36),Vector3(-0.4,0,0.36)],origin,axes,scale,"cad7c8")
            project_path([Vector3(0.345,0.17,-0.094),Vector3(0.455,0.17,-0.094),
                Vector3(0.455,0.17,0.058),Vector3(0.345,0.17,0.058)],origin,axes,scale,"d8a16d")
            project_path([Vector3(0.43,0.46,-0.07),Vector3(0.85,0.46,-0.07),
                Vector3(0.85,0.46,0.24),Vector3(0.43,0.46,0.24)],origin,axes,scale,"b58c6b")
            project_path([Vector3(0.43,0.05,-0.50),Vector3(0.87,0.05,-0.50),
                Vector3(0.87,0.05,-0.23),Vector3(0.43,0.05,-0.23)],origin,axes,scale,"86a0a1")
        frame_faces(row[3],origin,axes,scale)
        if in_water:
            var w := to_2d(Vector3(-0.9,0.78,-0.99),origin,axes,scale)
            label(roundi(w.x)-12,roundi(w.y)-7,10,"527979","WATERLINE")
        label(x+18,y+266,12,"486163",row[1])
    label(25,709,14,"d7e7df","Projection from native Godot pose transforms  /  no gameplay water, vehicle, collision or GPU evidence")
    var css := PackedStringArray()
    for key in colors:
        css.append(".%s{fill:#%s;stroke:#%s}" % [colors[key],key,key])
    svg.insert(2,"<style>"+"".join(css)+"</style>")
    svg.append('</svg>')
    return "\n".join(svg)+"\n"
