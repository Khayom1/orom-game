#!/usr/bin/env python3
"""Independent LR-093 stock house overhead contract replay, no indexed-mesh equivalence."""
import argparse
from collections import Counter
from copy import deepcopy
from hashlib import sha1, sha256
from itertools import product
import json
import math
from pathlib import Path
import re
import struct

PIN="ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3"
MOTION="1cefb799ad4b6519b02ead0aded31d546c5cdf31"
CANDIDATE="f6885e14cd280e7fc8c99df2b0dec8e85ee72780b5399d70fb62ac8ee9bdab0e"
PINS={
"du_hujra_near.glb":"0c7d6dd6c234ac338c277105bbeef8b9d7abb427",
"du_hujra_far.glb":"11f10f13c1b4e7f0ebc565649028d88a4449da5b",
"gil_i_safed_near.glb":"e01acff3c649d5056be8ca9a5caee9872808ce66",
"gil_i_safed_far.glb":"bf4b94e014b92532fd4d0860ab26dcfdac174c10",
"havlii_bogh_near.glb":"b4fc1b9f0b8c3985d86bbea2763f3b3ad667b17a",
"havlii_bogh_far.glb":"1911aefd03c63898c87b9496a869ccd6d2d2d104",
"inventory.json":"391b064ad1aa302c01ba456d859207f4ddb447c4"}
MOTION_BLOBS={"game/player.gd":"d8b9732c6b012af0120ff8aba281c6d8dac9e9fb",
              "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338"}
HEIGHTS={(2.180,2.275):"porch",(2.130,2.210):"rafter",(2.155,2.237):"lintel",
         (2.260,2.355):"trellis_lath",(2.310,2.358):"trellis_crossbar"}


def need(ok,msg):
    if not ok: raise ValueError(msg)


def original(where,path,digest):
    d=(where/path).read_bytes()
    need(sha1(f"blob {len(d)}\0".encode()+d).hexdigest()==digest,"pinned bytes: "+path)
    return d


def triangles(b):
    need(struct.unpack_from("<4sII",b)==(b"glTF",2,len(b)),"GLB header")
    length,kind=struct.unpack_from("<I4s",b,12)
    need(kind==b"JSON" and length%4==0,"GLB JSON")
    doc=json.loads(b[20:20+length])
    length2,kind2=struct.unpack_from("<I4s",b,20+length)
    binary=b[28+length:]
    need(kind2==b"BIN\0" and len(binary)==length2,"GLB buffer")
    (node,)=tuple(n for n in doc["nodes"] if n["name"]=="compound")
    need(set(node)=={"name","mesh"},"compound transform")
    (p,)=doc["meshes"][node["mesh"]]["primitives"]
    need(p.get("mode",4)==4 and "indices" not in p,"stock triangle order")
    a=doc["accessors"][p["attributes"]["POSITION"]]
    v=doc["bufferViews"][a["bufferView"]]
    start=v.get("byteOffset",0)+a.get("byteOffset",0)
    end=start+12*a["count"]
    need(a["componentType"]==5126 and a["type"]=="VEC3" and v["buffer"]==0
         and a["count"]%3==0 and "sparse" not in a and v.get("byteStride",12)==12
         and 0<=start<end<=v.get("byteOffset",0)+v["byteLength"]<=len(binary),"stock POSITION")
    points=list(struct.iter_unpack("<3f",binary[start:end]))
    return [tuple(points[i:i+3]) for i in range(0,len(points),3)]


def box_span(tris):
    pts=set(v for t in tris for v in t)
    coords=[sorted(set(q)) for q in zip(*pts)]
    if len(tris)!=12 or len(pts)!=8 or not all(len(c)==2 for c in coords) or pts!=set(product(*coords)):
        return None
    lo,hi=map(tuple,zip(*coords))
    if min(y-x for x,y in zip(lo,hi))<=0:
        return None
    directed=Counter((a,b) for t in tris for a,b in zip(t,t[1:]+t[:1]))
    if len(directed)!=36 or any(c!=directed[b,a] or c!=1 for (a,b),c in directed.items()):
        return None
    for ax in range(3):
        other=[k for k in range(3) if k!=ax]
        for sign,f in ((-1,lo[ax]),(1,hi[ax])):
            face=[t for t in tris if all(p[ax]==f for p in t)]
            if len(face)!=2 or len(set().union(*map(set,face)))!=4:
                return None
            for a,b,c in face:
                n=(b[other[0]]-a[other[0]])*(c[other[1]]-a[other[1]])-(b[other[1]]-a[other[1]])*(c[other[0]]-a[other[0]])
                if n*sign*(-1)**ax<=0:
                    return None
    return lo,hi


def components(t):
    out={}
    for i,tri in enumerate(t):
        if min(p[1] for p in tri)<2.12 or max(p[1] for p in tri)>2.36:
            continue
        shape=box_span(t[i:i+12])
        if shape:
            lo,hi=shape
            kind=HEIGHTS.get((round(lo[1],3),round(hi[1],3)))
            if kind:
                out[i]=(kind,lo,hi)
    need(all(b-a>=12 for a,b in zip(out,list(out)[1:])),"overlapping selected component indexes")
    return out


def vert(x,z,box,r):
    d=math.hypot(*(max(lo-q,0,q-hi) for q,lo,hi in ((x,box[0][0],box[1][0]),
                                                   (z,box[0][2],box[1][2]))))
    return box[0][1]+r-math.sqrt(r*r-d*d) if d<r else math.inf


def point_segment_box_gap(a,b,l,h):
    # Gate first route is axis aligned. Use the exact disjoint interval distance.
    need(a[0]==b[0] or a[2]==b[2],"gate route no longer axis-aligned")
    return math.hypot(*(max(0.,l[i]-max(a[i],b[i]),min(a[i],b[i])-h[i]) for i in (0,2)))


def group(key,entry,lot,near,far,flight,r):
    shape_ids=components(near)
    far_ids=components(far)
    boxes=entry["additive_local_aabbs"]
    given={x["first_triangle"]:(x["kind"],tuple(x["min"]),tuple(x["max"])) for x in boxes}
    need(given==shape_ids and len(given)==len(boxes),"proxy missing, unsafe, duplicate, or not source geometry")
    porch=next(idx for idx,(kind,lo,hi) in given.items() if kind=="porch")
    far_porch=entry["far_common_porch_first_triangle"]
    need(far_ids.get(far_porch)==given[porch] and
         {frozenset(t) for t in near[porch:porch+12]}=={frozenset(t) for t in far[far_porch:far_porch+12]},
         "common porch is not actual near/far geometry")
    need(entry["old_boxes_unchanged"]==len(lot["proxy_boxes"]),"stock inventory modified")
    overhead=[(lo,hi) for _,lo,hi in given.values()]
    lowest=min(l[1] for l,h in overhead)
    need(lowest-1.9>.229,"added blocker reaches standing walk")
    route=lot["route_segments"][0]
    gate_gap=min(point_segment_box_gap(a,b,lo,hi)-r for a,b in zip(route,route[1:])
                 for lo,hi in overhead)
    need(gate_gap>0 and entry["gate_clear_of_new_overheads"] is True,"gate approach obstructed")
    old=[(b["min"],b["max"]) for b in lot["proxy_boxes"] if b["kind"]!="walkable_floor"]
    slab=given[porch]
    floor=next(b for b in lot["proxy_boxes"] if b["kind"]=="walkable_floor" and b["max"][1]==0
               and slab[1][2] < b["min"][2] < b["max"][2] < slab[2][2])
    # Verify the visible matching support face from the actual near triangle set.
    lo,hi=bounds_floor(floor,near)
    seen=[]
    expected={e["id"] for e in lot["entrances"] if e["id"].startswith("асосӣ_")}
    witnesses=entry["stock_proxy_jump_was_unblocked"]
    need({w["id"] for w in witnesses}==expected and len(witnesses)==len(expected),
         "missing/expanded primary-porch witness scope")
    for w in witnesses:
        x,z=w["xz_m"]
        demand_support=min(x-lo[0],hi[0]-x,z-lo[1],hi[1]-z)-r
        need(demand_support>.01,"modeled jump lost polygon support")
        need(min(vert(x,z,o,r) for o in old)>max(flight),"old proxy was not a clean overhead witness")
        limit=min(vert(x,z,o,r) for o in overhead)
        k=next(i for i,y in enumerate(flight) if y>limit)
        need(k==w["first_crossed_tick"] and abs(limit-w["capsule_limit_m"])<1e-6
             and flight[k-1]<limit,"wrong sphere/box first contact")
        seen.append({"id":w["id"],"support_margin_m":round(demand_support,6),
                     "top_contact_m":round(limit,6),"first_normal_jump_tick_past_limit":k})
    return {"source_closed_solids":len(boxes),"stock_proxy_count":len(lot["proxy_boxes"]),
            "minimum_added_height_m":round(lowest,6),"gate_swept_disk_clearance_m":round(gate_gap,6),
            "witnesses":seen,"near_far_common_porch_triangle_count":12}


def bounds_floor(proxy,faces):
    # Derive the support face from actual rectangles at the nominal deck height.
    a,b=proxy["min"],proxy["max"]
    choices=[]
    for t in faces:
        if max(abs(v[1]) for v in t)>1e-6: continue
        x=[p[0] for p in t]; z=[p[2] for p in t]
        if abs(min(x)-a[0])<.08 and abs(max(x)-b[0])<.08 and \
           abs(min(z)-a[2])<.08 and abs(max(z)-b[2])<.08:
            choices.append(t)
    need(len(choices)==2,"no visual top face anchored at stock porch")
    pts=set(p for t in choices for p in t)
    xs=sorted({p[0] for p in pts}); zs=sorted({p[2] for p in pts})
    need(len(pts)==4 and len(xs)==len(zs)==2 and pts==set(product(xs,(0.,),zs)),
         "missing entire supporting geometry")
    return (max(xs[0],a[0]),max(zs[0],a[2])),(min(xs[1],b[0]),min(zs[1],b[2]))


def verify(data,stock,motion):
    doc=json.loads(data)
    need(doc["source"]==PIN and doc["motion"]["git_commit"]==MOTION
         and doc["motion"]["blob_ids"]==MOTION_BLOBS and "threshold holds remain" in doc["integration"]
         and "J1 native" in doc["integration"] and "never duplicate" in doc["mode"] and
         "Force near" in doc["mode"],"stale or expanded contract")
    source={n:original(stock,n,h) for n,h in PINS.items()}
    mov={n:original(motion,n,h) for n,h in MOTION_BLOBS.items()}
    txt=mov["game/player.gd"].decode()
    def read(pattern,s=txt):return float(re.search(pattern,s).group(1))
    r=read(r"capsule.radius = ([\d.]+)")
    h=read(r"_standing_height := ([\d.]+)")
    jump=read(r"JUMP_SPEED := ([\d.]+)")
    g=read(r"GRAVITY := ([\d.]+)")
    hz=read(r"common/physics_ticks_per_second=([\d.]+)",mov["project.godot"].decode())
    need((r,h,jump,g,hz,doc["motion"]["support_m"])==(.29,1.74,5.7,18.,60.,0)
         and "collision_shape.position.y = _standing_height * 0.5" in txt,"stale dry capsule motion")
    flight=[h+i*jump/hz-g*i*(i-1)/(2*hz*hz) for i in range(int(hz))]
    lot=json.loads(source["inventory.json"])["compounds"]
    cases={k:(triangles(source[k+"_near.glb"]),triangles(source[k+"_far.glb"])) for k in lot}
    need(set(doc["compounds"])==set(lot),"incomplete compound scope")
    out={k:group(k,doc["compounds"][k],v,*cases[k],flight,r) for k,v in lot.items()}
    need(sum(x["source_closed_solids"] for x in out.values())==80 and
         sum(x["stock_proxy_count"] for x in out.values())==114,"revised scope")
    controls=[]
    def refuse(label,fn):
        try: fn()
        except (ValueError,StopIteration): controls.append(label)
        else: raise ValueError("accepted negative "+label)
    k="gil_i_safed"; e=doc["compounds"][k]
    for case in ("missing rafter","shifted porch bound","far porch index drift","wrong hit tick"):
        bad=deepcopy(e)
        if case=="missing rafter": bad["additive_local_aabbs"].pop(2)
        if case=="shifted porch bound": bad["additive_local_aabbs"][1]["max"][0]+=.001
        if case=="far porch index drift": bad["far_common_porch_first_triangle"]+=1
        if case=="wrong hit tick": bad["stock_proxy_jump_was_unblocked"][0]["first_crossed_tick"]-=1
        refuse(case,lambda:group(k,bad,lot[k],*cases[k],flight,r))
    need(sha256(data).hexdigest()==CANDIDATE,"wrong reviewed candidate hash")
    return {"contract_sha256":CANDIDATE,"stock_commit":PIN,"motion_commit":MOTION,
            "modeled_free_dry_capsule_apex_m":round(max(flight),6),"compounds":out,
            "negative_controls":controls,
            "scope":"Only stock source overhead shapes. No ramp, threshold, moving door, native, or device claim."}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("overhead",type=Path); p.add_argument("stock",type=Path); p.add_argument("motion",type=Path)
    a=p.parse_args()
    print(json.dumps(verify(a.overhead.read_bytes(),a.stock,a.motion),sort_keys=True,indent=2))
