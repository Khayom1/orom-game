#!/usr/bin/env python3
"""Bit-exact LR-093/094 vertex replay and static overhead handoff; Python 3.10+."""
from collections import Counter, OrderedDict
from copy import deepcopy
from itertools import product
import argparse
import json
import math
from pathlib import Path
import struct
import sys
HERE = Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from optimize import (PARENT, PINS, KEYS, ASSETS, digest, document, git, load_sources,
                      need, output_name, pack, products, unpack)

MOTION = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
MOTION_PINS = {"game/player.gd":"d8b9732c6b012af0120ff8aba281c6d8dac9e9fb",
               "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338"}
EXPECTED = {"gil_i_safed":(1,10,1,0,0),
            "havlii_bogh":(1,15,2,11,7),
            "du_hujra":(1,11,2,11,7)}
KINDS = ("porch", "rafter", "lintel", "trellis_lath", "trellis_crossbar")
AXES = range(3)
CORNERS = {"POSITION":("VEC3",5126,12), "NORMAL":("VEC3",5126,12),
           "COLOR_0":("VEC4",5121,4), "indices":("SCALAR",5123,2)}


def decode(raw, indexed):
    d, b = unpack(raw)
    need(set(d) == {"asset","scene","scenes","nodes","meshes","materials",
                    "buffers","bufferViews","accessors"}, "document layout")
    ranges = []
    def read(attr, tag):
        shape, fmt, width = CORNERS[tag]
        acc = d["accessors"][attr]
        need((acc["componentType"], acc["type"], acc.get("normalized",False))
             == (fmt,shape,tag=="COLOR_0"), "component type")
        view = d["bufferViews"][acc["bufferView"]]
        n = acc["count"]
        start, end = view["byteOffset"], view["byteOffset"]+view["byteLength"]
        need(0 <= start < end <= len(b) and start%4 == 0 and n*width==end-start
             and not acc.get("byteOffset",0) and "sparse" not in acc
             and view.get("byteStride",width)==width and view["buffer"]==0
             and view["target"] == (34963 if tag=="indices" else 34962), "layout")
        ranges.append((start,end))
        return list(struct.iter_unpack(f"<{width}s",b[start:end]))

    result = []
    for m in d["meshes"]:
        need(len(m["primitives"])==1 and set(m)=={"name","primitives"},"primitive")
        p = m["primitives"][0]
        need(set(p) == ({"attributes","material","indices"} if indexed
                         else {"attributes","material"}) and p["material"]==0
             and set(p["attributes"])==set(KEYS),"primitive contract")
        arrays = [read(p["attributes"][tag],tag) for tag in KEYS]
        need(len(set(map(len, arrays)))==1, "attribute count")
        records = [b"".join(x[0] for x in row) for row in zip(*arrays)]
        num = len(records)
        if indexed:
            ids = [int.from_bytes(v[0],"little") for v in read(p["indices"], "indices")]
            need(num<65535 and set(ids)==set(range(num)) and len(set(records))==num,
                 "index range or unreferenced vertex")
            xyz = tuple(zip(*(struct.unpack_from("<3f",v) for v in records)))
            a = d["accessors"][p["attributes"]["POSITION"]]
            need([min(q) for q in xyz]==a["min"] and [max(q) for q in xyz]==a["max"],
                 "float32 position bounds")
        else:
            ids = list(range(num))
        need(len(ids)%3==0,"triangle count")
        expanded = [records[i] for i in ids]
        pts = [struct.unpack_from("<3f",v) for v in expanded]
        need(all(all(map(math.isfinite,pt)) for pt in pts), "nonfinite")
        result.append((m["name"], expanded, ids, pts))
    need(all(a[1]==b[0] for a,b in zip(sorted(ranges),sorted(ranges)[1:]))
         and min(ranges)[0]==0 and max(ranges)[1]==len(b),"aliased or orphan data")
    return d,result


def misses(ids, cap):
    cache, misses = OrderedDict(),0
    for i in ids:
        if i in cache:
            cache.move_to_end(i)
        else:
            misses+=1
            cache[i]=True
            if len(cache)>cap:
                cache.popitem(last=False)
    return misses


def compare(source, target):
    a, old = decode(source,False)
    b, new = decode(target,True)
    for tag in ("scene","scenes","nodes","materials"):
        need(a[tag]==b[tag], tag+" changed")
    need(len(old)==len(new),"mesh count")
    stats = Counter()
    for (name,original,_,_), (node,corners,ids,_) in zip(old,new):
        need(name==node and original==corners, "changed corner bytes or primitive")
        stats.update({"v_before":len(original),"v_after":len(set(ids)),
                      "lru16_after":misses(ids,16),"lru32_after":misses(ids,32),
                      "triangles":len(ids)//3,"primitives":1})
    need(stats["v_after"]*100<75*stats["v_before"] and len(target)*100<82*len(source),
         "cost regression")
    stats.update({"glb_before":len(source),"glb_after":len(target),
                  "bin_before":a["buffers"][0]["byteLength"],
                  "bin_after":b["buffers"][0]["byteLength"]})
    return stats, new


def closed_box(corners):
    # Require the complete closed triangulation, not just guessed bounds.
    if len(set(corners))!=8:
        return None
    dims = [sorted(set(q)) for q in zip(*corners)]
    if any(len(axis)!=2 for axis in dims) or set(corners)!=set(product(*dims)):
        return None
    faces, edges = Counter(),Counter()
    for i in range(0,36,3):
        a,b,c = corners[i:i+3]
        fixed = [d for d in AXES if a[d]==b[d]==c[d]]
        if len(fixed)!=1 or len({a,b,c})!=3:
            return None
        d = fixed[0]
        faces[(d,a[d])]+=1
        edges.update([(a,b),(b,c),(c,a)])
    if len(faces)!=6 or set(faces.values())!={2} or len(edges)!=36 or any(
            edges[(b,a)]!=1 for a,b in edges):
        return None
    return tuple(axis[0] for axis in dims),tuple(axis[1] for axis in dims)


def shapes(pts):
    # Select only these authored solids above 2.1 m, never the wall or posts.
    heights={(2.180,2.275):"porch", (2.130,2.210):"rafter",
             (2.155,2.237):"lintel", (2.260,2.355):"trellis_lath",
             (2.310,2.358):"trellis_crossbar"}
    out=[]
    for i in range(0,len(pts)-35,3):
        if pts[i][1]<2.10 or pts[i][1]>2.37:
            continue
        found=closed_box(pts[i:i+36])
        if not found:
            continue
        lo,hi=found
        kind = heights.get((round(lo[1],3),round(hi[1],3)))
        if kind is not None:
            out.append({"kind":kind,"first_triangle":i//3,
                        "min":list(lo),"max":list(hi)})
    return out


def top_contact(x,z,b,r=.29):
    # Lowest top-of-capsule Y at which the rounded head meets this box.
    dx=max(x-b["max"][0],b["min"][0]-x,0)
    dz=max(z-b["max"][2],b["min"][2]-z,0)
    if dx*dx+dz*dz>=r*r:
        return math.inf
    return b["min"][1]+r-math.sqrt(r*r-dx*dx-dz*dz)


def jump_tops():
    # Dry launch, 60 Hz; gravity begins after launch tick.
    y,speed=1.74,5.7
    for tick in range(1,21):
        y+=speed/60
        yield y
        speed-=18/60


def overhead(key,lot,tiers):
    near,far = (shapes(tiers[t][0][3]) for t in ("near","far"))
    need(tuple(sum(b["kind"]==k for b in near) for k in KINDS)==EXPECTED[key],
         "unexpected overhead solids")
    slab = next(b for b in near if b["kind"]=="porch")
    far_slab = [b for b in far if b["kind"]=="porch"]
    need(len(far_slab)==1 and all(far_slab[0][t]==slab[t] for t in ("min","max")),
         "porch skin drift")
    need(all(b["min"][1]>2.1299 and b["max"][1]<2.36 for b in near),
         "walk volume obstruction")
    old = lot["proxy_boxes"]
    floor=next(b for b in old if b["kind"]=="walkable_floor" and
               abs(b["max"][1])<1e-5 and b["min"][2]>slab["min"][2]
               and b["max"][2]<slab["max"][2])
    air=[b for b in old if b["kind"]!="walkable_floor"]
    tops = list(jump_tops())
    need(abs(max(tops)-2.69)<1e-8, "air apex")
    witnesses=[]
    for entrance in lot["entrances"]:
        if not entrance["id"].startswith("асосӣ_"):
            continue
        x=entrance["hinge"][0]+.52
        z=floor["min"][2]+.65
        need(all(floor["min"][d]+.29<q<floor["max"][d]-.29
                 for d,q in [(0,x),(2,z)]), "support")
        need(min(top_contact(x,z,b) for b in air)>max(tops), "stock blocker")
        limit=min(top_contact(x,z,b) for b in near)
        need(1.90<limit<max(tops),"overhead coverage")
        tick=next(i for i,top in enumerate(tops,1) if top>limit)
        need(tick>1 and tops[tick-2]<limit,"jump bracket")
        witnesses.append({"id":entrance["id"], "xz_m":[round(x,5),round(z,5)],
                          "first_crossed_tick":tick,"capsule_limit_m":round(limit,6)})
    outside=lot["route_segments"][0][1]
    need(min(top_contact(outside[0],outside[2],b) for b in near)==math.inf,
         "roof extends to yard gate")
    need(witnesses,"porch witness missing")
    return {"additive_local_aabbs":near,"old_boxes_unchanged":len(old),
            "far_common_porch_first_triangle":far_slab[0]["first_triangle"],
            "stock_proxy_jump_was_unblocked":witnesses,
            "gate_clear_of_new_overheads":True}


def reports(src, candidates):
    inventory=json.loads(src["inventory.json"])
    bind={"schema":"orom.lr093.houses.index-v1", "commit":PARENT, "git_blobs":PINS,
          "license":"CC0-1.0 (see ../houses/LICENSE.txt)",
          "rule":"Atomic indexed near+far by compound. Use exact pinned original inventory; do not "
                 "mix with alternate geometry or thresholds. Preserve transforms, order, doors and tints.",
          "state":"STATIC_ONLY; native integration, thresholds and physical A35 unverified",
          "compounds":{}}
    proof={"schema":"orom.lr093.houses.overhead-v1", "source":PARENT,
           "motion":{"git_commit":MOTION,"blob_ids":MOTION_PINS,"dry_apex_top_m":2.69,
                     "gravity_m_s2":18,"impulse_m_s":5.7,"height_m":1.74,
                     "radius_m":.29,"hz":60,"support_m":0},
           "mode":"Use exact near solids once; never duplicate on LOD swap. Force near before "
                  "approach, occupancy, interaction or ambiguous visibility. No far-only interaction.",
           "integration":"Append exact static boxes to existing local proxies, no ground/nav remap. "
                         "Separate entrance and threshold holds remain. J1 native verification required.",
           "box_space":"metres; static compound mesh; zero-based near triangle IDs, 12 per solid",
           "compounds":{}}
    total=Counter()
    for key in sorted(EXPECTED):
        lot=inventory["compounds"][key]
        pair,tiers={},{}
        for t in ("near","far"):
            old = lot[t]["file"]
            new = output_name(old)
            data = candidates[new]
            s,tiers[t] = compare(src[old],data)
            need(digest(src[old])==lot[t]["sha256"] and s["triangles"]==lot[t]["triangles"]
                 and s["primitives"]==lot[t]["primitive_count"], "inventory drift")
            pair[t]={"file":new,"sha256":digest(data),"cost":dict(s)}
            total.update(s)
        bind["compounds"][key]=pair
        proof["compounds"][key]=overhead(key,lot,tiers)
    bind["total"]=dict(total)
    bind["overhead_contract_sha256"]=digest(document(proof))
    return {"index.json":document(bind),"overhead.json":document(proof)}


def negatives(src, candidates, reports_now):
    count=0
    def refuse(fn):
        nonlocal count
        try:
            fn()
        except ValueError:
            count+=1
            return
        raise ValueError("negative control accepted")
    for name in ASSETS:
        raw = candidates[output_name(name)]
        doc,b = unpack(raw)
        p = doc["meshes"][0]["primitives"][0]
        def offset(k):
            return doc["bufferViews"][doc["accessors"][k]["bufferView"]]["byteOffset"]
        for a in KEYS:
            blob = bytearray(b)
            blob[offset(p["attributes"][a])]^=1
            refuse(lambda: compare(src[name],pack(deepcopy(doc),blob)))
        for tag in ("rewind", "overflow"):
            blob=bytearray(b)
            start=offset(p["indices"])
            if tag=="overflow":
                blob[start:start+2]=b"\xff\xff"
            else:
                blob[start:start+4]=blob[start+2:start+4]+blob[start:start+2]
            refuse(lambda: compare(src[name],pack(deepcopy(doc),blob)))
        other = deepcopy(doc)
        other["nodes"][0]["translation"]=[0,0,.01]
        refuse(lambda: compare(src[name],pack(other,b)))
        other = deepcopy(doc)
        other["materials"][0]["doubleSided"]=False
        refuse(lambda: compare(src[name],pack(other,b)))
    for key in EXPECTED:
        a=key+"_near.glb"
        other=candidates[output_name(key+"_far.glb")]
        refuse(lambda:compare(src[a],other))
        for mode in ("drop","duplicate","broad","shift"):
            patch = json.loads(reports_now["overhead.json"])
            group = patch["compounds"][key]["additive_local_aabbs"]
            if mode=="drop": group.pop()
            elif mode=="duplicate":group.append(group[0])
            elif mode=="broad":group[0]["min"][1]=1.1
            else:group[0]["min"][0]+=.0001
            refuse(lambda:need(document(patch)==reports_now["overhead.json"],"wrong shape"))
    return count


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--source",type=Path,default=HERE.parent/"houses")
    cli.add_argument("--motion-root",type=Path)
    cli.add_argument("--emit",choices=("index.json","overhead.json"))
    args=cli.parse_args()
    if args.motion_root:
        for name,sha in MOTION_PINS.items():
            need(git((args.motion_root/name).read_bytes())==sha, "wrong player reference")
    src=load_sources(args.source)
    actual={output_name(k):(HERE/output_name(k)).read_bytes() for k in ASSETS}
    current=reports(src,actual)
    need(actual==products(src),"regeneration changed")
    if args.emit:
        sys.stdout.buffer.write(current[args.emit])
        return
    for file,payload in current.items():
        need((HERE/file).read_bytes()==payload, "invalid "+file)
    count=negatives(src,actual,current)
    print("PASS: six exact replays; identical expanded corners, doors and LOD pairs;",
          count,"negative guards")
    print(json.loads(current["index.json"])["total"])


if __name__=="__main__":
    main()
