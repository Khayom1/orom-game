#!/usr/bin/env python3
"""Independent, read-only audit of the LR-092 general-store canopy contract."""
from collections import Counter
from copy import deepcopy
from hashlib import sha1, sha256
from itertools import combinations
from math import hypot, isclose, isfinite
from pathlib import Path
import argparse
import json
import re
from struct import unpack_from

STOCK_BLOBS = {
    "general-near.glb": "920e4ff341fcf37ad609daafa427556eb8aabb9b",
    "general-far.glb": "c412e837a7d7a6c41886559fcd34a4ed876c3ba8",
    "shop-proxies.json": "ff28564e6779c3bfbc2b6b56ad6ce06c771f6688",
}
DOOR_BLOBS = {
    "general-door-leaf-v2.glb": "15ed842c3f62f7883e4b028fa9eb32d8387f2c48",
    "general-proxies-v2.json": "d255be405bcd3dd12112c69002b5d981c53f0c0c",
}
MOTION_BLOBS = {
    "game/player.gd": "d8b9732c6b012af0120ff8aba281c6d8dac9e9fb",
    "project.godot": "c90ac9d53b1f0496f0be56d97e7eeec7ee993338",
}
NEAR = "general-near.glb"
FAR = "general-far.glb"
DOOR = "general-door-leaf-v2.glb"
EPS = 2e-6


def check(condition, why):
    if not condition:
        raise ValueError(why)


def pins(root, remote_git_blobs):
    sources = {path: (root/path).read_bytes() for path in remote_git_blobs}
    for path, data in sources.items():
        key = sha1(f"blob {len(data)}\0".encode()+data).hexdigest()
        check(key == remote_git_blobs[path], "Git blob mismatch: " + path)
    return sources


def triangle_stream(blob):
    magic, version, size = unpack_from("<4sII", blob)
    check((magic, version, size) == (b"glTF", 2, len(blob)), "gltf container")
    h, kind = unpack_from("<I4s", blob, 12)
    check(kind == b"JSON", "gltf JSON")
    doc = json.loads(blob[20:20+h])
    n, kind = unpack_from("<I4s", blob, 20+h)
    check(kind == b"BIN\0" and n+28+h == len(blob), "gltf BIN")
    check(len(doc["nodes"])==1 and set(doc["nodes"][0])=={"name","mesh"}
          and doc["nodes"][0]["mesh"]==0, "unaltered transform")
    prim, = doc["meshes"][0]["primitives"]
    check(prim.get("mode",4)==4, "triangle topology")
    bin = memoryview(blob)[28+h:]
    def get(i, fmt):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        stride = v.get("byteStride", 12 if fmt == "<fff" else 2)
        start = v.get("byteOffset",0)+a.get("byteOffset",0)
        return [unpack_from(fmt,bin,start+stride*j) for j in range(a["count"])]
    p = get(prim["attributes"]["POSITION"],"<fff")
    q = [v for (v,) in get(prim["indices"],"<H")]
    check(len(q)%3==0 and len(p)==max(q)+1 and all(isfinite(x) for v in p for x in v),
          "gltf positions/indices")
    return list(zip((p[i] for i in q[0::3]),(p[i] for i in q[1::3]),(p[i] for i in q[2::3])))


def sub(u,v): return tuple(a-b for a,b in zip(u,v))
def dot(u,v): return sum(a*b for a,b in zip(u,v))
def cross(u,v): return (u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0])


def convex_support_planes(pts):
    # Enumerate triples and recognize independent support planes by coplanar
    # vertex signatures; no assumed eight-point order and no precision rounding.
    planes = {}
    for a,b,c in combinations(pts,3):
        n = cross(sub(b,a),sub(c,a))
        norm = hypot(*n)
        if norm < 1e-9:
            continue
        n = tuple(x/norm for x in n)
        offset = dot(a,n)
        ds = [dot(p,n)-offset for p in pts]
        if min(ds)<-EPS and max(ds)>EPS:
            continue
        if max(ds)>EPS:
            n = tuple(-x for x in n)
            offset = -offset
        face = frozenset(p for p,d in zip(pts,ds) if abs(d)<EPS)
        planes.setdefault(face,(n,offset))
    return planes


def same_mesh_hull(geometry, points):
    check(len(points) == len(set(points)) == 8,"wrong hull point count")
    pset = set(points)
    planes = convex_support_planes(points)
    check(len(planes)==6 and all(len(f)==4 for f in planes),"expected six quad support planes")
    matching = [tuple(t) for t in geometry if set(t)<=pset]
    check(len(matching)==12,"expected 12 triangles with contract's exact vertices")
    grouped = {k:[] for k in planes}
    directed = Counter()
    for tri in matching:
        candidates = [k for k in planes if set(tri)<=k]
        check(len(candidates)==1,"triangle not on unique hull side")
        (key,) = candidates
        a,b,c = tri
        check(dot(planes[key][0],cross(sub(b,a),sub(c,a)))>1e-7,"inverted triangle")
        grouped[key].append(frozenset(tri))
        directed.update(((a,b),(b,c),(c,a)))
    check(len(directed)==36 and set(directed.values())=={1}
          and all((b,a) in directed for a,b in directed),"open directed edge or duplicate face")
    for face, tris in grouped.items():
        check(len(tris)==2 and len(tris[0]&tris[1])==2 and (tris[0]|tris[1])==face,
              "quad triangulation mismatch")
    return Counter(frozenset(t) for t in matching),planes


def accept(contract,shells):
    shape = contract["shape"]
    check(shape["shape_count"]==1 and shape["kind"]=="static_convex_hull", "not one static convex shape")
    check(shape["point_space"]=="unmirrored_general_shop_local_m" and
          shape["local_transform"]==dict(origin_m=[0,0,0],yaw_degrees=0,scale=[1,1,1]),
          "double translation/mirroring/rotation/scale")
    check(contract["integration"]["keep_two_lods_shared"] is True
          and contract["integration"]["no_lod_switch_instantiation"] is True,
          "must not spawn a second shape with an LOD")
    pts = list(map(tuple,shape["points_m"]))
    nf,np = same_mesh_hull(shells[NEAR],pts)
    ff,fp = same_mesh_hull(shells[FAR],pts)
    check(nf == ff and set(np) == set(fp), "LOD changes the convex skin")
    return pts,np


def vault(source, canonical, motions):
    pinned_motion = ("game/player.gd","project.godot")
    player,project = (motions[n].decode() for n in pinned_motion)
    names = {key:float(re.search(p,player)[1]) for key,p in {
        "r":r"capsule\.radius = (\d+\.\d+)",
        "height":r"_standing_height := (\d+\.\d+)",
        "g":r"const GRAVITY := (\d+\.\d+)",
        "v":r"const JUMP_SPEED := (\d+\.\d+)",
    }.items()}
    r,h,g,v = map(names.get,("r","height","g","v"))
    hz = int(re.search(r"common/physics_ticks_per_second=(\d+)",project)[1])
    # Solve against the actual outward-underface plane obtained by convex
    # hull enumeration. Lower support axis points outward and predominantly -Y.
    bottom = next((n,w) for n,w in canonical.values() if n[1]<-.80)
    n,w = bottom
    pts, rec, leaf = source
    cx = rec["approach"]["straight_path_xz_m"][0][0]
    z = 3.90
    floor = rec["ramp"]["rise_m"]
    top_spine = floor+h-r
    plane_y = (w-n[0]*cx-n[2]*z)/n[1]
    curve = [0.0]
    rate = v
    for step in range(hz):
        curve.append(curve[-1]+rate/hz)
        rate -= g/hz
    clearance = [dot(n,(cx,top_spine+rise,z))-w-r for rise in curve]
    hit = next(i for i,x in enumerate(clearance) if x<0)
    time = hit-1+clearance[hit-1]/(clearance[hit-1]-clearance[hit])
    inside = (cx-r*n[0], z-r*n[2])
    check(all(min(p[i] for p in pts)<c<max(p[i] for p in pts)
              for i,c in zip((0,2),inside)),"first hit outside underside facet")
    min_y = min(p[1] for p in pts)
    walk_gap = min_y-(floor+h)
    leaf_y = max(p[1] for t in leaf for p in t)
    leaf_gap = min_y-(rec["door"]["hinge_when_closed_m"][1]+leaf_y)
    sky_gap = 5.15-r-max(p[2] for p in pts)
    # Test the v2 proxy count and coordinate provenance independently.
    d = rec["door"]["leaf"]["local_boxes_m"]
    check(len(d)==6 and len(leaf)==72 and len(rec["collision_boxes"])==20,"baseline proxy topology")
    for i,box in enumerate(d):
        local = [p for t in leaf[12*i:12*i+12] for p in t]
        for j,coords in enumerate(zip(*local)):
            check(abs(min(coords)-box["min_m"][j])<EPS and
                  abs(max(coords)-box["max_m"][j])<EPS,"v2 proxy drift")
    return {"landing_bottom_y_m":plane_y, "tick8_normal_gap_m":clearance[8],
            "tick9_normal_gap_m":clearance[9], "first_contact_tick":time,
            "walk_gap_m":walk_gap, "leaf_gap_m":leaf_gap,
            "apex_without_canopy_m":floor+h+max(curve),"clear_ramp_gap_m":sky_gap,
            "jump_airborne_rise_m":max(curve),"first_negative_tick":hit}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate",type=Path,required=True)
    p.add_argument("--shops",type=Path,required=True)
    p.add_argument("--hinge",type=Path,required=True)
    p.add_argument("--motion-root",type=Path,required=True)
    a=p.parse_args()
    contract_payload=(a.candidate/"canopy-contract.json").read_bytes()
    c = json.loads(contract_payload)
    ev = json.loads((a.candidate/"static-evidence.json").read_bytes())
    check(sha256(contract_payload).hexdigest()==ev["exact_contract_sha256"],"receipt mismatch")
    s,d,m = pins(a.shops,STOCK_BLOBS),pins(a.hinge,DOOR_BLOBS),pins(a.motion_root,MOTION_BLOBS)
    for plan,raw in ((c["base_shop"],s),(c["required_door_pair"],d)):
        check({k:sha256(v).hexdigest() for k,v in raw.items()}==plan["sha256"],"contract altered source pins")
    stock,door=json.loads(s["shop-proxies.json"])["general"],json.loads(d["general-proxies-v2.json"])
    check(all(v==door[k] for k,v in stock.items() if k!="door"),"fixed proxy, route or exterior drift")
    shells={k:triangle_stream(s[k]) for k in (NEAR,FAR)}
    pts,planes=accept(c,shells)
    result=vault((pts,door,triangle_stream(d[DOOR])),planes,m)
    e=ev["witness"]
    center=e["central_stationary_jump"]
    claims = {"landing_bottom_y_m":center["underside_y_at_start_center_m"],
              "tick8_normal_gap_m":center["clear_tick_8_normal_gap_m"],
              "tick9_normal_gap_m":center["cross_tick_9_normal_gap_m"],
              "first_contact_tick":center["linear_motion_first_contact_tick"],
              "walk_gap_m":e["walking_both_directions"]["new_canopy_min_vertical_gap_m"],
              "leaf_gap_m":e["accepted_leaf_sweep_min_vertical_gap_m"],
              "apex_without_canopy_m":center["stock_undisturbed_capsule_top_apex_m"],
              "clear_ramp_gap_m":e["unobstructed_jump_off_canopy"]["closest_capsule_z_m"]-
                                  e["unobstructed_jump_off_canopy"]["finite_canopy_final_z_m"],
              "jump_airborne_rise_m":e["unobstructed_jump_off_canopy"]["stock_airborne_rise_m"],
              "first_negative_tick":9}
    check(all(isclose(result[k],v,abs_tol=EPS) for k,v in claims.items()),"witness disagreement")
    cases={}
    def refusal(label,change,adjacent=None):
        altered=deepcopy(c)
        change(altered)
        try:
            accept(altered,adjacent or shells)
        except ValueError:
            cases[label]="rejected"
        else:
            raise ValueError("did not reject "+label)
    def corners(x): return x["shape"]["points_m"]
    def local(x): return x["shape"]["local_transform"]
    x,y,z=([min(p[j] for p in pts),max(p[j] for p in pts)] for j in range(3))
    refusal("flat_box",lambda t: corners(t).__setitem__(slice(None),[[a,b,d] for a in x for b in y for d in z]))
    refusal("missing_corner",lambda t: corners(t).pop())
    refusal("duplicate_corner",lambda t: corners(t).__setitem__(7,corners(t)[0]))
    refusal("corner_1_mm_drift",lambda t: corners(t)[0].__setitem__(1,corners(t)[0][1]+.001))
    refusal("duplicate_collider",lambda t: t["shape"].__setitem__("shape_count",2))
    refusal("unexpected_translation",lambda t: local(t).__setitem__("origin_m",[0,0,.01]))
    refusal("unexpected_rotation",lambda t: local(t).__setitem__("yaw_degrees",90))
    refusal("reflection",lambda t: local(t).__setitem__("scale",[-1,1,1]))
    refusal("lod_collider_duplication",lambda t: t["integration"].__setitem__("no_lod_switch_instantiation",False))
    bad=dict(shells)
    fset=set(pts)
    bad[FAR]=[t for i,t in enumerate(shells[FAR]) if i!=next(j for j,k in enumerate(shells[FAR]) if set(k)<=fset)]
    refusal("one_lod_hull_face_missing",lambda t: None,bad)
    print(json.dumps({"contract_sha256":sha256(contract_payload).hexdigest(),
                      "verified_immutable_git_blobs":len(s)+len(d)+len(m),
                      "triangle_counts":{k:len(v) for k,v in shells.items()},
                      "convex_planes":len(planes),"continuous_release_witness":result,
                      "negative_controls":cases, "native_claim":False},indent=2,sort_keys=True))


if __name__=="__main__":
    main()
