#!/usr/bin/env python3
"""Independent static LR-092 grocery v2 acceptance, stdlib only, no writes.

  python3 -I -B independent_grocery.py ../shops .

The checker reads exact GLBs, not generator output or the main verifier.
Axis-projected complete shape sweeps enclose every vertex continuously;
any world-axis separation proof that cannot be made receives no pass.
The geometric contract is strictly matched shell + six solids + paired pivot.
"""
from collections import Counter
from hashlib import sha1, sha256
from pathlib import Path
import itertools
import json
import math
import struct
import sys

RIGHT=math.pi/2
EPS=1e-10
PAD=.007999
STOCK="284c82db8791059681ddfcd6a5e246d19b034108"
GIT={"grocery-door-leaf.glb":"56f6f5b2c92ebc2c6cd2180a033650edad10c66d","grocery-far.glb":"9457a5500c316307cbdf778f56a950e80a9b0c12","grocery-near.glb":"d5865d0355b38ab69a201f3a61f42dd452b18fb4","shop-proxies.json":"ff28564e6779c3bfbc2b6b56ad6ce06c771f6688"}
EXPECTED={
 "grocery-near-v2.glb":"18c6554f8dd4d7ea965b5b828247dff00bd77758e10e6f9a7016de4b7cc560d7",
 "grocery-far-v2.glb":"09077a691996f99c8a2e94563be5eff96ce14415425e186a1fad307f7ef95487",
 "grocery-door-leaf-v2.glb":"e202b979a750ddb6775c309e1856d7fd90df5e434c1f77d853178eac45db6498",
 "grocery-proxies-v2.json":"3bb16c9c357a265ed6bb079dbbd9b7c93c53c7d05e795731afd1c64b2a17755b",
}


def require(condition,what):
    if not condition:
        raise ValueError(what)


def digest(b):
    return sha256(b).hexdigest()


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




def colors_normals(data):
    # Independently checks unchanged material attributes per indexed triangle
    # corner, not just per unique vertex (updated planes change dedup count).
    n=struct.unpack_from("<I",data,12)[0]; j=json.loads(data[20:20+n])
    o=28+n; bv,ib=j["bufferViews"]; pc=j["meshes"][0]["primitives"][0]
    p,norm,c,ind=j["accessors"]
    require(pc["attributes"]=={"POSITION":0,"NORMAL":1,"COLOR_0":2} and pc["indices"]==3 and
        len(j["materials"])==1 and bv["byteStride"]==28 and p["byteOffset"]==0 and
        norm["byteOffset"]==12 and c["byteOffset"]==24 and bv["byteOffset"]==0,"opaque layout")
    require(j["materials"][0].get("alphaMode","OPAQUE")=="OPAQUE","not opaque")
    return tuple(data[o+i*28+12:o+i*28+28] for i, in struct.iter_unpack("<H",data[o+ib["byteOffset"]:o+ib["byteOffset"]+ib["byteLength"]]))


def shell_diff(src, dst, sbytes, dbytes):
    require(len(src)==len(dst) and box(p for t in src for p in t)==box(p for t in dst for p in t),"outer extent")
    counts=Counter()
    known={(-1.99,-2.05),(-.91,-.85),(-2.06,-2.12),(-.84,-.78)}
    diffs=0
    for a,b in zip(src,dst):
        if a!=b:
            diffs+=1
        for u,v in zip(a,b):
            if u!=v:
                x0,x1=round(u[0],6),round(v[0],6)
                require((x0,x1) in known and u[1:]==v[1:],"non-entrance geometry changed")
                require(2.119<u[2]<2.352 and .119<u[1]<2.881,"outside front wall")
                counts[(x0,x1)]+=1
    require(diffs==68 and sorted(counts.values())==[36,36,54,54],"unexpected vertex change")
    require(colors_normals(sbytes)==colors_normals(dbytes),"winding palette or normal drift")
    return {"edited_jamb_trim_triangles":diffs,"unchanged_triangles":len(src)-diffs}


def fixed_proxies(src,rec):
    require(all(rec[k]==v for k,v in src.items() if k not in ("door","collision_boxes")),"route or site drift")
    old={q["name"]:q for q in src["collision_boxes"]}
    new={q["name"]:q for q in rec["collision_boxes"]}
    require(old.keys()==new.keys() and len(old)==19,"fixed proxy list changed")
    changed={k for k in old if old[k]!=new[k]}
    require(changed=={"door-header","front-door-left","front-window-left"},"scope of collision changes")
    edits={"door-header":[-2.05,-.85],"front-door-left":[-3.02,-2.05],"front-window-left":[-.85,.09]}
    for name in changed:
        q,p=old[name],new[name]
        lo,hi=p["min_m"],p["max_m"]
        require([round(lo[0],6),round(hi[0],6)]==edits[name] and
                lo[1:]==q["min_m"][1:] and hi[1:]==q["max_m"][1:],"non-aperture proxy geometry")
    return [(b["min_m"],b["max_m"]) for b in new.values()]


def moving_solids(leaf,record):
    # Derive current binary solids without assuming the generator's order.
    bxs=record["local_boxes_m"]
    require(len(bxs)==6 and len({q["name"] for q in bxs})==6,"six distinct parts")
    res=[]; used=set()
    for b in bxs:
        corners=tuple(itertools.product(*zip(b["min_m"],b["max_m"])))
        seen=set(); faces=Counter()
        for i,t in enumerate(leaf):
            ids=[]
            for v in t:
                xs=[k for k,p in enumerate(corners) if max(abs(a-c) for a,c in zip(v,p))<2e-7]
                if len(xs)!=1: break
                ids.append(xs[0])
            if len(ids)!=3: continue
            require(i not in used and len(set(ids))==3,"multiple proxy or degenerate face")
            used.add(i); seen.update(ids)
            coordinate=[(k,corners[ids[0]][k]) for k in range(3) if len({corners[j][k] for j in ids})==1]
            require(len(coordinate)==1,"not a cube face")
            faces[coordinate[0]]+=1
        require(len(seen)==8 and len(faces)==6 and set(faces.values())=={2},"unaligned cuboid")
        res.append(corners)
    require(used==set(range(72)),"not exact same 72 distinct faces")
    return res


def ray_witness(shell,leaf,h,is_stock):
    y,z=.554321,2.2371
    xs=ray(shell,y,z)
    jamb=-1.99 if is_stock else -2.05
    rhs=-.91 if is_stock else -.85
    l,r=(min(xs,key=lambda x:abs(x-a)) for a in (jamb,rhs))
    require(abs(jamb-l)<1e-7 and abs(rhs-r)<1e-7,"jamb source cross section")
    leaf_hits=ray(posed(leaf,h,RIGHT),y,z)
    require(len(leaf_hits)==2,"stock panel expected")
    result=dict(structural_open_width_mm=round(1000*(r-l),6),
                panel_jamb_signed_mm=round(1000*(leaf_hits[0]-l),6), probe_yz_m=[y,z])
    require(abs(result["panel_jamb_signed_mm"]-(-3 if is_stock else 12))<.001,"jamb witness")
    return result


def route(prisms,obstacles,solids,h,lo,hi,guard):
    blockers=[b for b in obstacles if b[1][1]>.120002]
    for s in solids:
        blockers.append(envelope(s,h,math.radians(lo),math.radians(hi)))
    clearance=min(gap(a,b) for a in prisms for b in blockers)
    require(clearance>=guard,"route clearance refused")
    return round(1000*clearance,6)


def main(stockpath,target):
    stockpath=Path(stockpath); target=Path(target)
    src={k:(stockpath/k).read_bytes() for k in GIT}
    for k,b in src.items():
        require(sha1(f"blob {len(b)}\0".encode()+b).hexdigest()==GIT[k],"wrong stock "+k)
    cur={k:(target/k).read_bytes() for k in EXPECTED}
    require({k:digest(b) for k,b in cur.items()}==EXPECTED,"wrong v2 artifact readback")
    rec=json.loads(cur["grocery-proxies-v2.json"])
    src_rec=json.loads(src["shop-proxies.json"])["grocery"]
    fixed=fixed_proxies(src_rec,rec)
    base=[(b["min_m"],b["max_m"]) for b in src_rec["collision_boxes"]]
    a=rec["approach"]; d=rec["door"]
    (x,f),(xx,r)=a["straight_path_xz_m"]
    require(x==xx==-1.45 and f==5.8 and r==.36 and a["target_width_m"]==.90,"stock center route")
    x0,z0,x1,z1=a["interior_turn_xz_m"]
    route_prisms=(((x-.45,.12,r),(x+.45,2.12,f)),((x0,.12,z0),(x1,2.12,z1)))
    h0=src_rec["door"]["hinge_when_closed_m"]; h=d["hinge_when_closed_m"]
    require(d["clear_w_h_m"]==[1.2,2.16] and h==[-2.029,.12,2.22] and
            d["open_pose_degrees_y"]==-90 and d["yaw_range_degrees_y"]==[-90,0] and
            d["route_witness_degrees_y"]==[-90,-88],"door dimensions and yaw")
    fn="grocery-door-leaf-v2.glb"; leaf=mesh(cur[fn]); stock_leaf=mesh(src["grocery-door-leaf.glb"])
    require(len(leaf)==len(stock_leaf)==72 and d["leaf"]["file"]==fn and d["leaf"]["sha256"]==digest(cur[fn]),"exact 72-triangle leaf")
    solids=moving_solids(leaf,d["leaf"])
    summary={}
    for lod,nt in (("near",1476),("far",720)):
        f0=f"grocery-{lod}.glb"; fn=f"grocery-{lod}-v2.glb"
        s0=mesh(src[f0]); sh=mesh(cur[fn])
        need_info=rec["shells"][lod]
        require(len(sh)==nt and need_info["sha256"]==digest(cur[fn]) and need_info["file"]==fn,"exact shell")
        b0=[box(t) for t in s0]; b1=[box(t) for t in sh]
        proof={
            "rendered_triangles":certified(leaf,h,b1),
            "compounded_collision_solids_vs_render_shell":certified(solids,h,b1),
            "compounded_collision_solids_vs_fixed_boxes":certified(solids,h,fixed),
        }
        require(all(r["certified"] for r in proof.values()),"0..90 sweep refused "+lod)
        lateral=certified(solids,h,b1,pad=.010,horizontal=True)
        require(lateral["certified"],"10mm horizon guard refused")
        geom=ray_witness(sh,leaf,h,False)
        source=ray_witness(s0,stock_leaf,h0,True)
        old_space=route(route_prisms,b0+base,stock_leaf,h0,90,90,.001)
        opening=route(route_prisms,b1+fixed,solids,h,90,90,.025)
        usage=route(route_prisms,b1+fixed,solids,h,88,90,.025)
        require(abs(old_space-9)<.001 and abs(opening-69)<.001 and abs(usage-30.822381)<.01,"route evidence mismatch")
        wrong_trim=[tuple((x-.078 if round(x,6) in (.165,.18) else x,y,z) for x,y,z in t) for t in leaf]
        expanded=tuple(itertools.product(*zip(*box(v for t in leaf for v in t))))
        # The three geometry-specific confirmations are independent of author's verifier.
        controls={k:not certified(sol,hg,obs,pad=.000001)["certified"] for k,sol,hg,obs in (
          ("original_shell_leaf_pair",stock_leaf,h0,b0),
          ("new_leaf_mixed_stock_shell",leaf,h,b0),
          ("unrecessed_architrave",wrong_trim,h,b1),
          ("merged_leaf_envelope", [expanded],h,b1))}
        for theta in (0,86.5):
            try:
                route(route_prisms,b1+fixed,solids,h,theta,theta,.025)
            except ValueError:
                controls[f"premature_route_{theta}"]=True
            else:
                controls[f"premature_route_{theta}"]=False
        require(all(controls.values()),"false-pass controls "+str(controls))
        summary[lod]={"edited_front":shell_diff(s0,sh,src[f0],cur[fn]),"old":source,"new":geom,
                     "stock_route_extra_90_mm":old_space,"v2_route_extra_90_mm":opening,
                     "v2_route_extra_88_90_mm":usage,"proof_7_999mm":proof,"proof_lateral_10mm":lateral,
                     "controls_refused":controls}
    print(json.dumps({"stock_commit":STOCK,"stock_git_blobs":GIT,"artifacts_sha256":EXPECTED,
      "scope":"Grocery door asset geometry, not a native site or player run.",
      "lod":summary},indent=2,sort_keys=True))


if __name__=="__main__":
    main(*sys.argv[1:])
