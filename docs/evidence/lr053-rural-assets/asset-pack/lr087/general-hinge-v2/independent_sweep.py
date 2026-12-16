#!/usr/bin/env python3
"""Independent read-only LR-087 general store doorway test (stdlib, no game runtime).
Usage: python3 -I -B independent_sweep.py STOCK_SHOPS_DIR [GENERAL_HINGE_V2_DIR]

Geometry, not source regeneration. Only a direct, untransformed glTF triangle mesh is
accepted. The candidate must retain the pinned shell meshes, approach and static
boxes. Each solid triangle pair must separate on at least one world axis over each
certified angle interval; any unresolved pair fails closed. The bounds enclose
all points of each filled triangle by linearity, not just a set of samples.
Nonintersection of the surfaces is checked against the known separated closed
assembly and split proxy solids. These are source-space guarantees, not proof of
native collision behaviour, mounted hinges, body clearance, FPS, or terrain fit.
"""
import hashlib
import json
import math
import struct
import itertools
import sys
from pathlib import Path

STOCK = "284c82db8791059681ddfcd6a5e246d19b034108"
PINS = {
    "general-door-leaf.glb": "34a42d9e1acc55fed51a39e6614435ea9ecdf863d036a782c7089cdadf3a672e",
    "general-far.glb": "b74b11cd1e4abfe847dbb5b095bfccc801d9131c923f4da9bf2a1eae4e58f960",
    "general-near.glb": "b8c57f23f96b9e3b43fb632637524003dca6c695b3bd781567e685c66cad28a3",
    "shop-proxies.json": "bf318705fa02954a41a8f4381d6fa2128e1cc75f29b28518e30f8e3ebf1e3899",
}
RIGHT = math.pi/2
EPS = 1e-10
PAD = 0.005                 # static engineering margin, not a construction standard
EXTRA = 0.010               # stronger horizontal wall separation to demonstrate
Y_PROBE = 0.554321          # interior of panel and wall, away from hinges/diagonals


def require(condition, what):
    if not condition:
        raise ValueError(what)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def mesh(data):
    require(struct.unpack_from("<4sII", data)==(b"glTF", 2, len(data)), "header")
    n, tag = struct.unpack_from("<I4s", data, 12)
    require(tag==b"JSON", "json")
    j = json.loads(data[20:20+n])
    m, tag = struct.unpack_from("<I4s", data, 20+n)
    require(tag==b"BIN\x00" and 28+n+m==len(data), "binary")
    require(j["buffers"]==[{"byteLength":m}], "only embedded buffer")
    require(len(j["meshes"])==len(j["nodes"])==1 and j["scenes"]==[{"nodes":[0]}], "mesh")
    require(j["nodes"][0]["mesh"]==0 and not set(j["nodes"][0])-{"name","mesh"}, "transform")
    require(not set(j)-{"asset","scene","scenes","nodes","meshes","materials","buffers","bufferViews","accessors"}, "extra graph data")
    blob = memoryview(data)[28+n:]
    primitives = j["meshes"][0]["primitives"]
    require(len(primitives)==1 and primitives[0].get("mode",4)==4, "triangle primitive")
    p = primitives[0]
    require(not set(p)-{"attributes","indices","material","mode"}, "dynamic geometry")
    def read(i, kind, t, fmt):
        a = j["accessors"][i]
        view = j["bufferViews"][a["bufferView"]]
        require(a["componentType"]==t and a["type"]==kind and "sparse" not in a, "accessor")
        require(view["buffer"]==0 and not view.get("extensions"), "buffer view")
        step = view.get("byteStride", struct.calcsize(fmt))
        start = a.get("byteOffset",0)
        require(start+step*(a["count"]-1)+struct.calcsize(fmt)<=view["byteLength"], "extent")
        start += view.get("byteOffset",0)
        return [struct.unpack_from(fmt,blob,start+k*step) for k in range(a["count"])]
    verts = read(p["attributes"]["POSITION"],"VEC3",5126,"<3f")
    idx = [x for (x,) in read(p["indices"],"SCALAR",5123,"<H")]
    require(len(idx)%3==0 and set(idx)==set(range(len(verts))), "indices")
    require(all(math.isfinite(c) for v in verts for c in v), "nonfinite")
    return [tuple(verts[k] for k in idx[i:i+3]) for i in range(0,len(idx),3)]


def box(points):
    cols = list(zip(*points))
    return tuple(min(v) for v in cols),tuple(max(v) for v in cols)


def gap(A,B):
    a,b = A
    c,d = B
    return max(max(c[i]-b[i],a[i]-d[i]) for i in range(3))


def transform(p,hinge,t):
    x,y,z = p
    c,s = math.cos(t),math.sin(t)
    return hinge[0]+x*c-z*s,hinge[1]+y,hinge[2]+x*s+z*c


def support(a,b,t0,t1):
    # Extrema of a cos(t) + b sin(t) on any subset of [0,pi/2].
    v = [a*math.cos(t)+b*math.sin(t) for t in (t0,t1)]
    if a*b>0:
        t = math.atan2(abs(b),abs(a))
        if t0<=t<=t1:
            v.append(math.copysign(math.hypot(a,b),a))
    return min(v),max(v)


def envelope(tri,hinge,t0,t1):
    hx,hy,hz = hinge
    xr = [support(x,-z,t0,t1) for x,y,z in tri]
    zr = [support(z,x,t0,t1) for x,y,z in tri]
    return ((hx+min(a for a,b in xr),hy+min(y for x,y,z in tri),hz+min(a for a,b in zr)),
            (hx+max(b for a,b in xr),hy+max(y for x,y,z in tri),hz+max(b for a,b in zr)))


def certified(leaf,hinge,obstacles,end=RIGHT,pad=PAD,horizontal=False):
    # If a whole interval cannot be separated, bisect. A proof is one-sided:
    # AABB overlap alone is not physical contact, and can never authorize a pass.
    require(0<=end<=RIGHT,"angle range")
    stats = dict(sweep_pairs=0,interval_tests=0,subdivisions=0)
    def pair(tri,B,t0,t1,depth):
        stats["interval_tests"]+=1
        A = envelope(tri,hinge,t0,t1)
        if gap(A,B)>pad+EPS:
            return True
        if depth>=27:
            return False
        stats["subdivisions"]+=1
        tm = (t0+t1)/2
        return pair(tri,B,t0,tm,depth+1) and pair(tri,B,tm,t1,depth+1)
    for i,tri in enumerate(leaf):
        A = envelope(tri,hinge,0,end)
        for j,B in enumerate(obstacles):
            if horizontal and (A[1][1]<B[0][1] or B[1][1]<A[0][1]):
                continue
            stats["sweep_pairs"]+=1
            if gap(A,B)>pad+EPS:
                continue
            if not pair(tri,B,0,end,0):
                return dict(stats,certified=False,unresolved_leaf_tri=i,unresolved_shell_tri_or_proxy=j)
    return dict(stats,certified=True)


def ray(triangles,y,z):
    # Actual triangle surface intersections of the +X line, not box hits.
    hits = set()
    for (ax,ay,az),(bx,by,bz),(cx,cy,cz) in triangles:
        d = (by-ay)*(cz-az)-(cy-ay)*(bz-az)
        if abs(d)<=1.e-12:
            continue
        u = ((y-ay)*(cz-az)-(cy-ay)*(z-az))/d
        v = ((by-ay)*(z-az)-(y-ay)*(bz-az))/d
        if min(u,v,1-u-v)>=-1e-9:
            hits.add(round(ax+u*(bx-ax)+v*(cx-ax),10))
    return sorted(hits)


def posed(leaf,hinge,theta):
    return [tuple(transform(v,hinge,theta) for v in tri) for tri in leaf]


def witness(shell,leaf,hinge):
    # This line traverses the left front wall and only the hinge-side plain
    # panel, never the glass, cladding or handles. Positive = separated.
    z = 2.7371
    shell_hits = ray(shell,Y_PROBE,z)
    leaf_hits = ray(posed(leaf,hinge,RIGHT),Y_PROBE,z)
    jamb_hits = [x for x in shell_hits if 1.09<x<1.125]
    require(len(jamb_hits)==1 and len(leaf_hits)==2, "expected solid intervals")
    jamb = jamb_hits[0]
    return dict(yz_m=[Y_PROBE,z],jamb_right_m=jamb,plate_interval_m=leaf_hits,
                signed_panel_jamb_mm=round(1000*(leaf_hits[0]-jamb),6))


def prove_onset(shell,leaf,h,wall):
    # Confirm the first contact derives from a real vertical panel edge, not
    # the bounding box of a handle hanging outside the jamb's depth interval.
    edges = [(a,b) for tri in leaf for a,b in zip(tri,tri[1:]+tri[:1])
             if a[0]==b[0]==0 and a[2]==b[2] and a[2]>0 and
             min(a[1],b[1])+h[1]<Y_PROBE<max(a[1],b[1])+h[1]]
    require(edges,"hinge edge")
    depth = max(v[0][2] for v in edges)
    contact = math.asin((h[0]-wall)/depth)
    dt = math.radians(0.00001)
    require(certified(leaf,h,[box(tri) for tri in shell],contact-dt,0)["certified"],"earlier contact")
    x,y,z = transform((0,Y_PROBE-h[1],depth),h,contact+dt)
    xs = ray(shell,y,z)
    require(any(.04<p<.08 for p in xs) and any(abs(p-wall)<EPS for p in xs) and 0.06<x<wall,"after-onset penetration")
    return round(math.degrees(contact),7)


def route(shell,leaf,h,rec):
    ap = rec["approach"]
    (cx,z1),(x2,z0) = ap["straight_path_xz_m"]
    require([cx,z1,x2,z0,ap["target_width_m"]]==[1.69,6.3,1.69,.36,.90],"changed route")
    left = cx-.45
    right = cx+.45
    # Not a floor/support check: include all original walls, trim, furnishings
    # and all additional high-level geometry reaching the body prism.
    walkway = ((left,.120001,z0),(right,2.12,z1))
    shell_boxes = [box(tri) for tri in shell]
    proxies = [(b["min_m"],b["max_m"]) for b in rec["collision_boxes"]]
    for b in shell_boxes+proxies:
        if b[1][1]<=.120001:
            continue
        require(gap(walkway,b)>PAD+EPS, "shell or proxy blocks route")
    verts = set(v for tri in leaf for v in tri)
    lim = lambda t:max(transform(v,h,t)[0] for v in verts)
    require(lim(RIGHT)<left-PAD and lim(0)>right,"leaf endpoints")
    lo,hi = math.radians(80),RIGHT
    require(lim(lo)>left,"unexpected early clearance")
    for _ in range(60):
        mid = (lo+hi)/2
        if lim(mid)>left:
            lo=mid
        else:
            hi=mid
    for tri in leaf:
        A = envelope(tri,h,hi,RIGHT)
        require(A[1][0]<=left+EPS and z0<A[0][2]<=A[1][2]<z1,"path re-entry")
    p = max((transform(v,h,lo) for v in verts),key=lambda x:x[0])
    require(.120001<p[1]<2.12 and z0<p[2]<z1,"route support")
    return dict(end_clearance_mm=round(1000*(left-lim(RIGHT)),6),
                clears_from_deg=round(math.degrees(hi),7),support_vertex_m=[round(v,7) for v in p],
                test_prism_m=walkway)


def evaluate(shells,leaf,rec,expect_stock):
    d = rec["door"]
    h = d["hinge_when_closed_m"]
    require(d["open_pose_degrees_y"]==-90 and d["leaf_local_x_positive"] is True,"pose")
    require(len(h)==3 and all(math.isfinite(x) for x in h),"hinge")
    require(len(leaf)==72,"leaf budget changed")
    proxies = [(b["min_m"],b["max_m"]) for b in rec["collision_boxes"]]
    summary = {"hinge":h,"leaf_triangles":len(leaf)}
    for k,shell in shells.items():
        obstacles = [box(t) for t in shell]
        witness90 = witness(shell,leaf,h)
        test = certified(leaf,h,obstacles)
        ptest = certified(leaf,h,proxies)
        routecheck = route(shell,leaf,h,rec)
        out = dict(shell_triangles=len(shell),binary_line_witness=witness90,
                   sweep_5mm=test,proxy_sweep_5mm=ptest,route=routecheck)
        if expect_stock:
            require(not test["certified"] and not ptest["certified"], "unexpected stock pass")
            require(abs(witness90["signed_panel_jamb_mm"]+3)<.0001, "stock witness mismatch")
            out["contact_start_deg"] = prove_onset(shell,leaf,h,witness90["jamb_right_m"])
            require(out["contact_start_deg"]<routecheck["clears_from_deg"],"stock angle ordering")
        else:
            require(test["certified"] and ptest["certified"],"sweep failed 5mm exclusion")
            require(witness90["signed_panel_jamb_mm"]>5,"wall contact")
            out["sweep_10mm_y_overlapping"] = certified(leaf,h,obstacles,pad=EXTRA,horizontal=True)
            require(out["sweep_10mm_y_overlapping"]["certified"], "10mm horizontal exclusion")
            require(routecheck["end_clearance_mm"]>=48.99,"lost existing path reserve")
        summary[k]=out
    return summary


def solid_check(shells,triangles,stockrec,rec,data):
    # Match triangles to local cuboids by actual corners, independent of
    # emitted primitive, vertex and triangle ordering. Each of six faces
    # must be exactly two triangles meeting on a full diagonal.
    door = rec["door"]
    moving = door["leaf"]
    require(moving["sha256"]==digest(data) and moving["bytes"]==len(data) and
            moving["file"]=="general-door-leaf-v2.glb" and moving["triangles"]==72 and
            moving["draw_primitives"]==1,"inconsistent moving leaf spec")
    require(rec["stock_inputs"]==dict(commit=STOCK,relative_dir="../shops",sha256=PINS),"unbound source")
    require(all(rec[k]==v for k,v in stockrec.items() if k!="door"),"replaced static inputs")
    require(all(door[k]==v for k,v in stockrec["door"].items() if k!="hinge_when_closed_m"),"changed passage")
    h=door["hinge_when_closed_m"]
    require(h==[1.131,.12,2.72] and door["yaw_range_degrees_y"]==[-90,0] and
            door["route_witness_degrees_y"]==[-90,-89],"wrong hinge/yaw contract")
    boxes=moving["local_boxes_m"]
    require(len(boxes)==6 and {b["name"] for b in boxes}==
        {"panel","lightwood","glass","lower-inset","outer-pull","inner-pull"},"moving solids")
    parts=[]
    real=[]
    used=set()
    for b in boxes:
        lo,hi = b["min_m"],b["max_m"]
        require(len(lo)==len(hi)==3 and all(a<c for a,c in zip(lo,hi)),"invalid solid")
        points = tuple(itertools.product(*zip(lo,hi)))
        parts.append(points)
        actual=[]
        faces={}
        for i,t in enumerate(triangles):
            ids=[]
            for v in t:
                found=[n for n,pt in enumerate(points) if max(abs(a-c) for a,c in zip(v,pt))<2e-7]
                if len(found)!=1:
                    break
                ids.append(found[0])
            if len(ids)!=3:
                continue
            require(len(set(ids))==3 and i not in used,"nonunique moving face")
            used.add(i)
            actual.extend(t)
            axes = [(k,points[ids[0]][k]) for k in range(3)
                    if len(set(points[n][k] for n in ids))==1]
            require(len(axes)==1,"not a face")
            faces.setdefault(axes[0],[]).append(set(ids))
        require(len(faces)==6 and len(set(actual))==8,"incomplete solid")
        for pair in faces.values():
            require(len(pair)==2 and len(pair[0]|pair[1])==4,"face coverage")
            a,c = pair[0]&pair[1]
            require(sum(u!=v for u,v in zip(points[a],points[c]))==2,"not a diagonal")
        real.append(tuple(sorted(set(actual))))
    require(used==set(range(72)),"unclaimed triangle")
    obstacles=[(b["min_m"],b["max_m"]) for b in rec["collision_boxes"]]
    result={}
    for name,solid in (("proxy",parts),("binary",real)):
        stats = {}
        for k,obs in [(k,[box(t) for t in shell]) for k,shell in shells.items()]+[("fixed_proxy",obstacles)]:
            all_axes=certified(solid,h,obs)
            lateral=certified(solid,h,obs,pad=EXTRA,horizontal=True)
            require(all_axes["certified"] and lateral["certified"],"moving solid blocked "+k)
            stats[k]={"all_5mm":True,"lateral_10mm":True,"solid_obstacle_pairs":all_axes["sweep_pairs"]}
        left = min(1.24-envelope(part,h,math.radians(89),RIGHT)[1][0] for part in solid)
        require(left>.030,"30 mm operating reserve at 89..90 degrees")
        result[name]=dict(sweep=stats,smallest_strip_margin_89_90_mm=round(1000*left,6))
    return result


def controls(shells,leaf,rec,stock):
    # Recreate the rejected raised-decoration geometry in memory only.
    # The panel still clears the structural jamb; glass hits the visual
    # trim that the proxy does not include. A proxy-only check misses this.
    h=rec["door"]["hinge_when_closed_m"]
    bad=[tuple((x-.078 if round(x,6) in (.165,.18) else x,y,z) for x,y,z in tri) for tri in leaf]
    proxies=[(b["min_m"],b["max_m"]) for b in rec["collision_boxes"]]
    require(certified(bad,h,proxies)["certified"],"trim control confounded")
    result={}
    for k,shell in shells.items():
        obs=[box(t) for t in shell]
        require(not certified(bad,h,obs,pad=0)["certified"],"failed to reject trim")
        require(not certified(stock,h,obs,pad=0)["certified"],"mixed stock leaf")
        shits=ray(shell,1.35,2.8371)
        bhits=ray(posed(bad,h,RIGHT),1.35,2.8371)
        require(any(abs(x-1.110)<2e-7 for x in shits) and
                any(abs(x-1.040)<2e-7 for x in shits) and
                any(abs(x-1.103)<2e-7 for x in bhits),"trim witness")
        # One narrow intermediate obstruction: neither endpoint may touch,
        # but a complete sweep must fail near 45 degrees.
        center=transform((.63,1.33,0),h,math.pi/4)
        blocked=[(tuple(q-.004 for q in center),tuple(q+.004 for q in center))]
        for t in (0,RIGHT):
            require(all(gap(box(tr),blocked[0])>.005 for tr in posed(leaf,h,t)),"endpoint obstacle")
        require(not certified(leaf,h,blocked,pad=0)["certified"],"missed intermediate obstacle")
        result[k]={"trim_only_regression":"rejected","mixed_stock_leaf":"rejected",
                   "intermediate_obstruction":"rejected"}
    return result


def main(stock,candidate=None):
    data = {f:(Path(stock)/f).read_bytes() for f in PINS}
    require(all(digest(data[f])==p for f,p in PINS.items()),"stock hash mismatch")
    shells = {lod:mesh(data["general-"+lod+".glb"]) for lod in ("near","far")}
    rec = json.loads(data["shop-proxies.json"])["general"]
    leaf = mesh(data["general-door-leaf.glb"])
    result = {"input_commit":STOCK,"pinned_sha256":PINS,"stock_expected_rejection":evaluate(shells,leaf,rec,True)}
    if candidate is not None:
        cd = Path(candidate)
        cf = cd/"general-door-leaf-v2.glb"
        cp = cd/"general-proxies-v2.json"
        alt = mesh(cf.read_bytes())
        v2 = json.loads(cp.read_bytes())
        require(all(v2[k]==v for k,v in rec.items() if k in ("approach","collision_boxes","footprint_xz_m","landing","ramp")), "changed fixed geometry contract")
        result["candidate_sha256"]={f.name:digest(f.read_bytes()) for f in [cf,cp]}
        result["candidate"] = evaluate(shells,alt,v2,False)
        result["moving_solids"] = solid_check(shells,alt,rec,v2,cf.read_bytes())
        result["negative_controls"] = controls(shells,alt,v2,leaf)
    print(json.dumps(result,sort_keys=True,indent=2))


if __name__=="__main__":
    main(*sys.argv[1:])
