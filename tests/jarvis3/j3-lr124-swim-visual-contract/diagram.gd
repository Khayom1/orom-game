extends RefCounted
## Offline plot of actual native marker heights. No live display or visual command.
const STROKES := ["eab75e","66c5c4","e5ebdd"]
const X := 122
const Y := 193
const W := 910
const H := 285
const TOP := 145000.0
const BOTTOM := -330000.0

func py(value: float) -> float:
    return Y+H*(TOP-value)/(TOP-BOTTOM)

func make(values: Array) -> String:
    var svg := PackedStringArray()
    svg.append('<svg xmlns="http://www.w3.org/2000/svg" width="1136" height="584" viewBox="0 0 1136 584" font-family="DejaVu Sans, sans-serif">')
    svg.append('<title>OROM swim contract: actual native markers in the predeclared toy plane</title>')
    svg.append('<rect width="1136" height="584" fill="#15363e"/>')
    svg.append('<text x="31" y="36" fill="#eab75e" font-size="13" font-weight="bold">OROM   /   LR-124   /   SWIM VISUAL CONTRACT</text>')
    svg.append('<text x="30" y="83" fill="#e5ebdd" font-size="34" font-weight="bold">Hands across a toy waterline</text>')
    svg.append('<text x="31" y="117" fill="#bad6cc" font-size="14">200 native frames • 10 ms per step • pinned C5 rig • local y relative to the fixed 0.78 m plane</text>')
    svg.append('<rect x="104" y="172" width="952" height="321" rx="14" fill="#204750"/>')
    for h in [100000,0,-100000,-200000,-300000]:
        var y := py(h)
        svg.append('<path d="M%d %.2f H%d" stroke="#67847e" stroke-width="%s" stroke-dasharray="2 6"/>' % [X,y,X+W,("2" if h==0 else "1")])
        svg.append('<text x="32" y="%.2f" fill="#b9d3c8" font-size="12">%d mm</text>' % [y+4,int(h/1000.0)])
    for signal_index in 3:
        var points := PackedStringArray()
        for i in values.size():
            points.append("%.2f %.2f" % [X+W*float(i)/(values.size()-1),py(values[i][signal_index])])
        svg.append('<path d="M%s" fill="none" stroke="#%s" stroke-width="2.1" stroke-linecap="round"/>' % [" ".join(points),STROKES[signal_index]])
        var labels := ["left palm","right palm","head-look"]
        svg.append('<text x="%d" y="152" fill="#%s" font-size="13">%s</text>' % [744+102*signal_index,STROKES[signal_index],labels[signal_index]])
    svg.append('<text x="124" y="522" fill="#b9d3c8" font-size="12">0 s</text><text x="1007" y="522" fill="#b9d3c8" font-size="12">1.99 s</text>')
    svg.append('<text x="31" y="558" fill="#e5ebdd" font-size="14">toy_swim_pose_agrees  /  fixed offline label only; no water, input, camera, or actor permission.</text>')
    svg.append('</svg>')
    return "\n".join(svg)+"\n"
