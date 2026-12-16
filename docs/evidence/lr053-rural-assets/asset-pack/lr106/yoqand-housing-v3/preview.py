"""Pure offline read-only display of exact frozen Yo'qand triangles and proxy plan.

This is not a Godot tool: no project, scene/resource cache, node import, callbacks,
mount, dynamic map registration, profile or collision object is read or produced.
"""
from __future__ import annotations

import base64
from array import array
from dataclasses import dataclass
from hashlib import sha256
from html import escape
import json
import math
from pathlib import Path
import re
import struct
import zlib

ROOT = Path(__file__).resolve().parent
SHARED = ROOT.parents[1]
GEOMETRY = "geometry/yoqand_geometry_v1.json"
LAYOUT = "geometry/yoqand_housing_v1.json"
SOURCE = {
    GEOMETRY: "85c9a2afe4d7cb5ce10d54b71745ac6cb43caa33764514765a2f7ec6d18a9904",
    LAYOUT: "2ca377588384307de2cc49108476bafa5c9c4e7296955a4f76bbfd535c9655ed",
}
HOUSES = SHARED / "orom-lr093-asset-mobile/houses"
THRESHOLD = SHARED / "orom-lr093-house-threshold/houses-threshold-v1"
ASSET_TRIANGLES = {
    "du_hujra_far.glb": 672, "du_hujra_near.glb": 2040, "du_hujra_ramp.glb": 32,
    "havlii_bogh_far.glb": 594, "havlii_bogh_near.glb": 2014, "havlii_bogh_ramp.glb": 32,
}
DOC_KEYS = {"asset", "scene", "scenes", "nodes", "meshes", "materials", "accessors", "bufferViews", "buffers"}
LIGHT = (-.308484, .796862, .519621)
BG = (235, 239, 232)
INK = "#142e29"
MUTED = "#4e675f"
ACCENT = "#1b755e"
ROAD = "#ded6be"
ROUTES = ("#007f7b", "#7142be", "#b84a31")


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(raw):
    return sha256(raw).hexdigest()


def _no_dupes(pairs):
    out = {}
    for key, val in pairs:
        require(key not in out, "duplicate JSON key")
        out[key] = val
    return out


def _bad_constant(value):
    raise ValueError("nonfinite JSON constant " + value)


def parse_json(raw):
    return json.loads(raw, object_pairs_hook=_no_dupes, parse_constant=_bad_constant)


def exact_file(path, expected, limit):
    # These assets are deliberately not looked up in a project or user profile.
    require(path.is_file() and not path.is_symlink() and path.stat().st_size <= limit,
            "missing, indirect or oversize pinned input: " + path.name)
    raw = path.read_bytes()
    require(len(raw) <= limit and digest(raw) == expected, "changed pinned input: " + path.name)
    return raw


def keys(data, expected, reason):
    require(type(data) is dict and set(data) == expected, reason)


def index(value, count, reason):
    require(type(value) is int and 0 <= value < count, reason)
    return value


@dataclass(frozen=True, slots=True)
class Face:
    p: tuple
    n: tuple
    c: tuple
    kind: str


def naked_glb(raw) -> tuple[tuple[Face, ...], dict]:
    """Closed reader for these exact flat static GLBs, not a general importer.

    Static group and mesh *data* only. Do not instantiate any external class or
    honor names as type tags; reject every extension, script/import hint,
    secondary scene, pointer, unknown field, unexpected accessor or record.
    """
    require(type(raw) is bytes and 52 <= len(raw) <= 240_000, "GLB outside bounded subset")
    require(struct.unpack_from("<4sII", raw) == (b"glTF", 2, len(raw)), "GLB header")
    jlen, tag = struct.unpack_from("<I4s", raw, 12)
    require(tag == b"JSON" and 64 <= jlen <= 18_000 and not jlen % 4 and 28 + jlen <= len(raw),
            "GLB JSON envelope")
    d = parse_json(raw[20:20+jlen])
    bn, tag = struct.unpack_from("<I4s", raw, 20+jlen)
    data = raw[28+jlen:]
    require(tag == b"BIN\0" and bn == len(data) and not bn % 4, "GLB BIN envelope")
    keys(d, DOC_KEYS, "GLB exact static schema")
    keys(d["asset"], {"generator", "version"}, "GLB asset metadata")
    require(d["asset"]["version"] == "2.0" and type(d["asset"]["generator"]) is str
            and 0 < len(d["asset"]["generator"]) < 100, "GLB asset version/generator")
    require(type(d["scene"]) is int and d["scene"] == 0 and type(d["scenes"]) is list
            and len(d["scenes"]) == 1, "secondary/missing scenes")
    count = len(d["nodes"]) if type(d["nodes"]) is list else 0
    require(1 <= count <= 4 and type(d["meshes"]) is list and len(d["meshes"]) == count,
            "bounded static geometry groups")
    keys(d["scenes"][0], {"nodes"}, "scene metadata or activity")
    nodes = d["scenes"][0]["nodes"]
    require(type(nodes) is list and nodes == list(range(count)) and all(type(v) is int for v in nodes),
            "scene must have exact flat root nodes")
    require(type(d["materials"]) is list and len(d["materials"]) == 1, "only one static material")
    material = d["materials"][0]
    keys(material, {"name","pbrMetallicRoughness"} | ({"doubleSided"} if "doubleSided" in material else set()),
         "unsupported material or texture")
    keys(material["pbrMetallicRoughness"], {"metallicFactor","roughnessFactor"}, "material must be a vertex palette")
    mr = material["pbrMetallicRoughness"]
    require(type(material["name"]) is str and
            ("doubleSided" not in material or type(material["doubleSided"]) is bool) and
            type(mr["metallicFactor"]) is int and mr["metallicFactor"] == 0 and
            type(mr["roughnessFactor"]) is float and .85 <= mr["roughnessFactor"] <= 1,
            "unexpected material value")
    require(type(d["buffers"]) is list and len(d["buffers"]) == 1, "only exact embedded buffer")
    keys(d["buffers"][0], {"byteLength"}, "external GLB buffer")
    require(type(d["buffers"][0]["byteLength"]) is int and d["buffers"][0]["byteLength"] == bn,
            "wrong declared GLB buffer size")
    ac, views = d["accessors"], d["bufferViews"]
    require(type(ac) is list and type(views) is list and len(ac) == len(views) == count * 3,
            "exact accessible flat vertex/normal/color channels")
    seen = []
    for k, view in enumerate(views):
        keys(view, {"buffer","byteOffset","byteLength","target"}, "strided/external GLB view")
        require(all(type(v) is int for v in view.values()) and view["buffer"] == 0 and view["target"] == 34962,
                "non-vertex GLB buffer view")
        start, size = view["byteOffset"], view["byteLength"]
        require(start == (seen[-1][1] if seen else 0) and start % 4 == 0 and 0 < size <= bn-start,
                "GLB view overlap, padding or overflow")
        seen.append((start, start+size))
    require(seen[-1][1] == bn, "unused GLB payload")

    def channel(n, channel_id, expected_count=None):
        a = ac[n]
        shape = ("VEC3", 5126, "<fff") if channel_id < 2 else ("VEC4", 5121, "<BBBB")
        flags = ({"min","max"} if channel_id == 0 else {"normalized"} if channel_id == 2 else set())
        keys(a, {"bufferView","count","type","componentType"} | flags, "extra/unqualified GLB accessor")
        require(index(a["bufferView"], len(views), "GLB accessor pointer") == n and a["type"] == shape[0]
                and type(a["componentType"]) is int and a["componentType"] == shape[1],
                "wrong typed channel")
        major = a["count"]
        require(type(major) is int and 0 < major <= 6300 and major % 3 == 0
                and (expected_count is None or major == expected_count), "bad static vertex count")
        require(channel_id != 2 or a["normalized"] is True, "palette is not normalized RGBA")
        low, high = seen[n]
        require(high-low == struct.calcsize(shape[2]) * major, "channel/buffer width mismatch")
        result = tuple(struct.iter_unpack(shape[2], data[low:high]))
        if channel_id == 0:
            for val in result:
                require(all(math.isfinite(q) and abs(q) <= 20 for q in val), "nonfinite/outside fixed house domain")
            for comparator, name in ((min,"min"),(max,"max")):
                bound = a[name]
                require(type(bound) is list and len(bound) == 3 and
                        all(type(q) in (int,float) and math.isfinite(q) and
                            abs(q-comparator(column)) <= 1e-5 for q,column in zip(bound,zip(*result))),
                        "accessor extrema not grounded in raw vertices")
        elif channel_id == 1:
            require(all(abs(sum(u*u for u in v)-1) < .00005 for v in result), "invalid normals")
        else:
            require(all(row[3] == 255 for row in result), "unexpected alpha / transparency")
        return result

    output, labels = [], []
    for i, node in enumerate(d["nodes"]):
        keys(node, {"name","mesh"}, "node is not static mesh data")
        label = node["name"]
        require(type(label) is str and re.fullmatch(r"compound|courtyard_open_gate|door_(?:асосӣ[01]|канорӣ0)|optional_threshold_addon", label)
                and label not in labels, "unknown static mesh name")
        labels.append(label)
        require(index(node["mesh"],count,"mesh pointer") == i, "repeated or reordered mesh")
        mesh = d["meshes"][i]
        keys(mesh, {"primitives"} if label == "optional_threshold_addon" else {"name","primitives"},
             "unknown morph/mesh metadata")
        require(mesh.get("name",label) == label and type(mesh["primitives"]) is list
                and len(mesh["primitives"]) == 1, "unrecognized static mesh")
        prim = mesh["primitives"][0]
        keys(prim, {"attributes","material"} | ({"mode"} if "mode" in prim else set()),
             "non-static triangle primitive")
        attrs = prim["attributes"]
        keys(attrs, {"POSITION","NORMAL","COLOR_0"}, "unknown mesh attribute")
        require(index(prim["material"],1,"GLB material pointer") == 0 and
                ("mode" not in prim or type(prim["mode"]) is int and prim["mode"] == 4), "mesh mode/material")
        p, n, c = (index(attrs[k],len(ac),"attribute pointer") for k in ("POSITION","NORMAL","COLOR_0"))
        require((p,n,c) == (3*i,3*i+1,3*i+2), "cross-wired vertex semantics")
        p = channel(p,0)
        n = channel(n,1,len(p))
        c = channel(c,2,len(p))
        for j in range(0,len(p),3):
            output.append(Face(p[j:j+3],n[j:j+3],c[j:j+3],label))
    return tuple(output), {"nodes":labels,"triangles":len(output),"render_convention":"opaque vertex RGB + authored normals, offline Lambert annotation (not Godot)"}


def inputs(root=ROOT,houses=HOUSES,threshold=THRESHOLD):
    g = parse_json(exact_file(root/GEOMETRY,SOURCE[GEOMETRY],100_000))
    layout = parse_json(exact_file(root/LAYOUT,SOURCE[LAYOUT],16_000))
    faces, proof = {}, {}
    for kind, tiers in sorted(g["resources"].items()):
        for lod, asset in sorted(tiers.items()):
            name = asset["mount_name"]
            require(name == f"{kind}_{lod}.glb" and name in ASSET_TRIANGLES and (kind,lod) not in faces,
                    "unexpected frozen geometry asset binding")
            rel = Path(asset["leaf"])
            require(not rel.is_absolute() and not {"..","."}.intersection(rel.parts) and len(rel.parts) <= 4,
                    "invalid finite source asset path")
            raw = exact_file((houses if asset["source"]=="houses" else threshold)/rel,asset["sha256"],240_000)
            faces[kind,lod], details = naked_glb(raw)
            require(len(faces[kind,lod]) == ASSET_TRIANGLES[name], "triangle count differs from accepted geometry")
            proof[name] = dict(details,sha256=digest(raw),bytes=len(raw))
    require(set(proof) == set(ASSET_TRIANGLES), "expected six exact binaries")
    return g, layout, faces, proof


def painted(a,b,c,rgb,kind):
    normal = ((0.,1.,0.),)*3
    color = (tuple(rgb)+(255,),)*3
    return Face((tuple(a),tuple(b),tuple(c)),normal,color,kind)


def annotation_faces(plot, gp):
    flat = []
    for strip in gp["yard_paving_convex_slices"]:
        p = strip["vertices"]
        flat += [painted(p[i],p[j],p[k],(157,153,128),"reviewed continuous paving")
                 for i,j,k in ((0,1,2),(0,2,3))]
    lo,hi = gp["plaque_box"]
    p = [(lo[0],lo[1],hi[2]),(hi[0],lo[1],hi[2]),(hi[0],hi[1],hi[2]),(lo[0],hi[1],hi[2])]
    flat += [painted(p[i],p[j],p[k],(220,188,130),"plaque face from authored bounds")
             for i,j,k in ((0,1,2),(0,2,3))]
    return tuple(flat)


def camera(p):
    x,y,z = p
    return ((.866*x-.5*z),(.279*x-.829*y+.482*z),(.4145*x+.557*y+.718*z))


def screen_fit(faces,w,h):
    pos = tuple(camera(p) for face in faces for p in face.p)
    a,b = zip(*((min(v),max(v)) for v in zip(*pos)))
    scale = min((w-34)/(b[0]-a[0]),(h-19)/(b[1]-a[1]))
    def place(p):
        x,y,z = camera(p)
        return (x-(a[0]+b[0])/2)*scale+w/2,(y-(a[1]+b[1])/2)*scale+h/2,z
    return place


def _rgb(v,n):
    dot = abs(sum(a*b for a,b in zip(n,LIGHT)))
    diffuse = .65 + .34*min(dot,1.)
    return tuple(round(255*((value/255)*diffuse)**(1/2.2)) for value in v[:3])


def _png(w,h,raw):
    def chunk(tag,payload):
        return struct.pack(">I",len(payload))+tag+payload+struct.pack(">I",zlib.crc32(tag+payload))
    row = w*3
    lines = b"".join(b"\0"+raw[off:off+row] for off in range(0,h*row,row))
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+\
        chunk(b"IDAT",zlib.compress(lines,9))+chunk(b"IEND",b"")


def raster(faces,reference,w,h):
    orient = screen_fit(reference,w,h)
    raw = bytearray(BG)*(w*h)
    depth = array("d",[-math.inf])*(w*h)
    coverage = set()
    rendered = 0
    for f in faces:
        (ax,ay,az),(bx,by,bz),(cx,cy,cz) = [orient(v) for v in f.p]
        denom = (by-cy)*(ax-cx)+(cx-bx)*(ay-cy)
        if abs(denom)<1e-10:
            continue
        rendered += 1
        fill = [_rgb(color,normal) for color,normal in zip(f.c,f.n)]
        f0,f1,f2 = fill
        minx,maxx = max(0,math.floor(min(ax,bx,cx))),min(w-1,math.ceil(max(ax,bx,cx)))
        miny,maxy = max(0,math.floor(min(ay,by,cy))),min(h-1,math.ceil(max(ay,by,cy)))
        for y in range(miny,maxy+1):
            py = y+.5-cy
            for x in range(minx,maxx+1):
                px = x+.5-cx
                u=((by-cy)*px+(cx-bx)*py)/denom
                v=((cy-ay)*px+(ax-cx)*py)/denom
                t=1-u-v
                if min(u,v,t) < -1e-9:
                    continue
                q = y*w+x
                z = u*az+v*bz+t*cz
                if z > depth[q]+1e-10:
                    depth[q] = z
                    raw[3*q:3*q+3] = bytes(min(255,max(0,round(u*a+v*b+t*c))) for a,b,c in zip(f0,f1,f2))
                    coverage.add(q)
    require(len(coverage) >= w*h*.11,"render blank or does not show enough actual geometry")
    return _png(w,h,raw), {"pixel_sha256":digest(raw),"dimensions":[w,h],"covered_pixels":len(coverage),
                           "projected_nondegenerate_triangles":rendered,
                           "all_submitted_triangles":len(faces)}


def ft(x):
    return f"{x:.3f}".rstrip("0").rstrip(".") if abs(x)>=.0005 else "0"


def au(x):
    return escape(str(x),quote=True)


def svg_text(x,y,value,size=16,color=INK,weight=400,align="start"):
    return f'<text x="{ft(x)}" y="{ft(y)}" font-family="DejaVu Sans, sans-serif" font-size="{size}" font-weight="{weight}" fill="{color}" text-anchor="{align}">{au(value)}</text>'


def svg_rect(x,y,w,h,color,stroke="none",radius=0,opacity=1):
    return f'<rect x="{ft(x)}" y="{ft(y)}" width="{ft(w)}" height="{ft(h)}" rx="{radius}" fill="{color}" stroke="{stroke}" opacity="{opacity}"/>'


def svg_line(points, color, width=2, dash=None):
    vals = " ".join(ft(x)+","+ft(y) for x,y in points)
    args = "" if dash is None else f' stroke-dasharray="{dash}"'
    return f'<polyline points="{vals}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linejoin="round" stroke-linecap="round"{args}/>'


def svg_marker(x,y,color,r=5):
    return f'<circle cx="{ft(x)}" cy="{ft(y)}" r="{r}" fill="{color}" stroke="#ffffff" stroke-width="1.5"/>'


def svg_image(x,y,w,h,data):
    payload=base64.b64encode(data).decode("ascii")
    return f'<image x="{x}" y="{y}" width="{w}" height="{h}" href="data:image/png;base64,{payload}"/>'


def floor_plan(plot, geometry, x, y):
    draw = []
    scale=17.4
    def p(a,b):
        return (x+280+a*scale,y+(11.45-b)*scale)
    def rect(lo,hi,color,opacity=1):
        px,py=p(lo[0],hi[2]); xx,yy=p(hi[0],lo[2])
        return svg_rect(px,py,xx-px,yy-py,color,opacity=opacity)
    draw.append(svg_rect(x,y-14,560,350,"#f5f5ec",radius=10))
    road=p(0,plot["shoulder_z"])[1]
    draw.append(svg_rect(x+12,road-14,536,19,ROAD,radius=5))
    draw.append(svg_text(x+20,road, "Канори роҳи мавҷуда",12,MUTED,500))
    for v in geometry["fixed_boxes"]:
        lo,hi=v["minimum"],v["maximum"]
        if v["kind"]=="walkable_floor":
            draw.append(rect(lo,hi,"#d4ded4"))
        elif lo[1]<1.30 and hi[1]>.14:
            draw.append(rect(lo,hi,"#3c5048",.94))
    for v in geometry["yard_paving_convex_slices"]:
        pts = v["vertices"]
        polygon=" ".join(ft(px)+","+ft(py) for px,py in [p(z[0],z[2]) for z in pts[:4]])
        draw.append(f'<polygon points="{polygon}" fill="#acb7a5"/>')
    for hull in geometry["room_ramp_convex_shapes"]:
        vertices=hull["vertices"]
        lo,hi=tuple(map(min,zip(*vertices))),tuple(map(max,zip(*vertices)))
        draw.append(rect(lo,hi,"#e5ad64",.92))
    for i, (bed, source) in enumerate(zip(plot["beds"],geometry["bed_collision_boxes"])):
        lo,hi=source["bounds"]
        draw.append(rect(lo,hi,ROUTES[i],.30))
        px,py=p((lo[0]+hi[0])/2,(lo[2]+hi[2])/2)
        draw.append(svg_text(px,py+4,str(i+1),13,INK,700,"middle"))
        path=[p(*v) for v in bed["path"]]
        draw.append(svg_line(path,ROUTES[i],2.4,("7 3","5 4","3 4")[i]))
        draw.append(svg_marker(*path[-1],ROUTES[i],3))
    front = p(plot["gate_x"],plot["lot_front_z"]+.10)
    draw.append(svg_marker(*front,ACCENT,7))
    draw.append(svg_text(front[0]+14,front[1]+4, "Дарвоза",12,INK,700))
    key=p(0,-7.38)[1]
    draw.append(svg_text(x+16,key-2,"1–3",12,INK,700))
    draw.append(svg_text(x+54,key-2,"Катҳо ва масири пиёдагард",12,MUTED))
    draw.append(svg_line([(x+456,key-4),(x+456+2*scale,key-4)],INK,2))
    draw.append(svg_text(x+500,key,"2 м",12,INK))
    return draw


def world(plot,local):
    x,y,z=local
    ox,oy,oz=plot["center_m"]
    require(plot["yaw_degrees"] in (-90,90),"noncanonical plan heading")
    s=1 if plot["yaw_degrees"]==90 else -1
    return [round(ox+s*z,6),round(oy+y,6),round(oz-s*x,6)]


def render(g,layout,faces):
    draw=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1280 1504" width="1280" height="1504" role="img" aria-labelledby="t d">',
          '<title id="t">Ёҳғанд — ду пешниҳоди хона</title>',
          '<desc id="d">Намоиши офлайнии сатҳҳои аслии хонаҳо ва нақшаҳои пиёдагард. Хонаҳо дар бозӣ фаъол нестанд.</desc>',
          svg_rect(0,0,1280,1504,"#e5eae1"),svg_rect(0,0,1280,191,"#14342d"),
          svg_text(54,46,"OROM  /  LR-106  /  ДАЛЕЛИ МУҲАНДИСӢ",15,"#9bd3b6",700),
          svg_text(54,109,"Ёҳғанд · ду пешниҳоди хона",47,"#f4f2e6",700),
          svg_text(57,149,"Намоиши геометрия аз манбаъ, на сабти бозӣ.  ·  Шаш кати ҷудогона, ду дарвоза, роҳҳои мавҷуда дастнохӯрда.",16,"#d1e1d4"),
          svg_text(55,229,"01  /  НАМУДИ НАЗДИК ВА ДУР",16,ACCENT,700)]
    receipt={}
    for k,plot in enumerate(layout["plots"]):
        kind=plot["template"]
        home=plot["home_id"]
        pg=g["plots"][home]
        px=(54,652)[k]
        add=annotation_faces(plot,pg)
        near=faces[kind,"near"]+faces[kind,"ramp"]+add
        far=faces[kind,"far"]+faces[kind,"ramp"]+add
        combined=near+far
        render0,stats0=raster(near,combined,558,310)
        render1,stats1=raster(far,combined,558,310)
        gate=world(plot,(plot["gate_x"],-.024,plot["lot_front_z"]+.1))
        truth={"sar_home_p011":[-18.70,6.55,153.95],"sar_home_p013":[18.,6.55,154.52]}
        require(gate == truth[home],"gate plan not pinned to actual authored gate")
        receipt[home]={"gate_world_m":gate,"center_world_m":plot["center_m"],"bed_ids":[b["bed_id"] for b in plot["beds"]],
                       "walk_routes_drawn":len(plot["beds"]),"near":stats0,"far":stats1,
                       "shared_paving_triangles":len(add)-2,"paired_threshold_triangles":len(faces[kind,"ramp"])}
        draw.extend([
            svg_rect(px,249,574,689,"#f8f9f1","#d5ddd0",19),
            svg_text(px+20,281,plot["name_tg"],23,INK,700),
            svg_text(px+554,280,home,12,MUTED,500,"end"),
            svg_image(px+8,292,558,310,render0),
            svg_rect(px+20,305,48,25,"#f4f6ed",radius=7),
            svg_text(px+44,322,"наздик",10,INK,700,"middle"),
            svg_image(px+8,612,558,310,render1),
            svg_rect(px+20,622,48,25,"#f4f6ed",radius=7),
            svg_text(px+44,640,"дур",10,INK,700,"middle"),
        ])
    draw.extend([svg_text(55,973,"02  /  НАҚШАИ РОҲ, ДАРВОЗА ВА КАТҲО",16,ACCENT,700)])
    for k,plot in enumerate(layout["plots"]):
        px=(54,652)[k]
        draw.append(svg_rect(px,991,574,407,"#f8f9f1","#d5ddd0",19))
        draw.append(svg_text(px+20,1023,plot["name_tg"],21,INK,700))
        draw.extend(floor_plan(plot,g["plots"][plot["home_id"]],px+7,1057))
        gate=receipt[plot["home_id"]]["gate_world_m"]
        draw.append(svg_text(px+554,1022,"Дарвоза (м): "+", ".join(ft(a) for a in gate),12,MUTED,400,"end"))
    draw.extend([svg_rect(54,1420,1172,52,"#d7e3d7",radius=11),
                 svg_text(72,1452,"Ҳолат: танҳо нақша. Хона, бархӯрд ва нишонаи харита дар бозӣ фаъол нестанд. Сабтҳои пешина тағйир наёфтаанд.",14,INK,600),
                 '</svg>'])
    return ("\n".join(draw)+"\n").encode("utf-8"),receipt

