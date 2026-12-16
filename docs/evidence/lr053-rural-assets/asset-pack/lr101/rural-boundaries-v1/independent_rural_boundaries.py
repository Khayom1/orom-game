#!/usr/bin/env python3
"""Independent #64 timber / LR101 static boundary geometry check; no author imports."""
import argparse
import hashlib
import itertools
import json
import math
import re
import struct
import subprocess
import sys
from pathlib import Path

STOCK = "bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c"
ROOT = "assets/rural/reference_pack_lr053/lr061/timber/"
MOTION = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
PLAYER = "d8b9732c6b012af0120ff8aba281c6d8dac9e9fb"
IDS = {
    "inventory.json": "7b544652602e5da8b89a36546b82d82aaee5f287",
    "hurdle_far.glb": "0a1fcb9a417dc2b1938d0e463e6950299bbb3ab1",
    "hurdle_near.glb": "b0ee61d29640b57f3d69133f5261bef292fc4436",
    "gate_far.glb": "0658d48f6b2917be0d8ef4265f8e63a660542a3a",
    "gate_near.glb": "73da3048bbb8dd18e6fa6cbb5483b35b527ae09e",
}
NAMES = {"hurdle": 12, "gate": 13}
FILES = ("README.md", "rural-boundary-contract.json", "rural-boundary-evidence.json", "verify_rural_boundaries.py")
EPS = 3e-8
AREA_MIN = 1e-13
AXIS = ((1,0,0),(0,1,0),(0,0,1))
SIDES = ((-1, -1, -1), (-1, -1, 1), (-1, 1, -1), (-1, 1, 1),
         (1, -1, -1), (1, -1, 1), (1, 1, -1), (1, 1, 1))


def need(ok, why):
    if not ok:
        raise ValueError(why)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def read_git(repo, commit, path, oid):
    data = subprocess.check_output(["git", "--no-replace-objects", "--git-dir="+str(repo),
                                    "-c", "protocol.allow=never", "cat-file", "blob", commit+":"+path],
                                   env={"PATH":"/usr/bin:/bin:/usr/local/bin","LC_ALL":"C",
                                        "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1",
                                        "GIT_CONFIG_GLOBAL":"/dev/null","GIT_CONFIG_NOSYSTEM":"1",
                                        "GIT_ALLOW_PROTOCOL":""}, timeout=20)
    need(hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest()==oid, "stock blob mismatch: "+path)
    return data


def plus(a,b):
    return tuple(a[i]+b[i] for i in range(3))


def minus(a,b):
    return tuple(a[i]-b[i] for i in range(3))


def scaled(a,t):
    return tuple(u*t for u in a)


def dot(a,b):
    return sum(a[i]*b[i] for i in range(3))


def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def norm(a):
    return math.sqrt(dot(a,a))


def area(poly):
    return sum(norm(cross(minus(poly[i],poly[0]),minus(poly[i+1],poly[0])))
               for i in range(1,len(poly)-1))*.5


def frame(raw):
    head = struct.unpack_from("<4sII",raw)
    need(head==(b"glTF",2,len(raw)), "GLB framing")
    size, kind = struct.unpack_from("<I4s",raw,12)
    doc = json.loads(raw[20:20+size])
    length, typ = struct.unpack_from("<I4s",raw,20+size)
    data = raw[28+size:]
    need(kind==b"JSON" and typ==b"BIN\0" and length==len(data), "GLB chunks")
    need(len(doc["nodes"])==1 and doc["scenes"][doc["scene"]]["nodes"]==[0] and
         doc["nodes"][0].keys()=={"name","mesh"} and doc["nodes"][0]["mesh"]==0 and
         len(doc["meshes"])==1 and len(doc["meshes"][0]["primitives"])==1 and
         len(doc["materials"])==1 and len(doc["buffers"])==1 and
         set(doc["buffers"][0])=={"byteLength"} and 0<=len(data)-doc["buffers"][0]["byteLength"]<=3,
         "unexpected visual transform, geometry, or material topology")
    primitive=doc["meshes"][0]["primitives"][0]
    need(primitive.get("mode",4)==4 and primitive["material"]==0, "triangle primitive")
    def values(key, spec, gltftype, fmt):
        a=doc["accessors"][key]; v=doc["bufferViews"][a["bufferView"]]
        width=struct.calcsize("<"+fmt)
        off=v.get("byteOffset",0)+a.get("byteOffset",0)
        end=off+a["count"]*width
        need(a["componentType"]==spec and a["type"]==gltftype and not a.get("sparse") and
             v["buffer"]==0 and v.get("byteStride",width)==width and
             end<=v.get("byteOffset",0)+v["byteLength"]<=len(data), "unexpected source accessor")
        return tuple(struct.iter_unpack("<"+fmt,data[off:end]))
    vertices=values(primitive["attributes"]["POSITION"],5126,"VEC3","3f")
    ids=[x[0] for x in values(primitive["indices"],5123,"SCALAR","H")]
    need(len(vertices)>0 and len(ids)%3==0 and len(vertices)==len(set(ids)) and
         min(ids)==0 and max(ids)==len(vertices)-1 and all(math.isfinite(x) for v in vertices for x in v),
         "bad topology")
    return [tuple(vertices[ids[i+j]] for j in range(3)) for i in range(0,len(ids),3)], len(vertices)


def wall_box(raw):
    need(raw["kind"]=="box" and raw["name"],"non-box or unnamed proxy")
    p, half, axes = raw["center_m"], raw["half_extents_m"], raw["local_axis_columns"]
    need(len(p)==len(half)==len(axes)==3 and all(len(a)==3 for a in axes) and
         all(math.isfinite(x) for x in list(p)+list(half)+list(itertools.chain.from_iterable(axes))) and
         all(.0001<r<2 for r in half), "invalid shape dimensions")
    for i in range(3):
        for j in range(3):
            need(abs(dot(axes[i],axes[j])-int(i==j))<3e-8, "non-orthonormal proxy basis")
    need(dot(cross(axes[0],axes[1]),axes[2])>1-3e-8, "reflected or left-handed proxy basis")
    planes=[]
    cloud=[]
    for sign in SIDES:
        cloud.append(plus(p,tuple(sum(axes[j][i]*half[j]*sign[j] for j in range(3)) for i in range(3))))
    for ah, basis in zip(half,axes):
        for s in (-1,1):
            n=scaled(basis,s);planes.append((n,dot(p,n)+ah+EPS))
    bounds=tuple((min(q[i] for q in cloud),max(q[i] for q in cloud)) for i in range(3))
    return {"name":raw["name"],"planes":planes,"bounds":bounds,
            "volume":8*math.prod(half),"raw":raw}


def side_values(poly, plane):
    n,d=plane
    return [dot(q,n)-d for q in poly]


def contains(poly, box):
    return all(max(side_values(poly,p))<=0 for p in box["planes"])


def bisect(poly, plane):
    signs=side_values(poly,plane); a,b=[],[]
    for i,q in enumerate(poly):
        p=poly[i-1]; old,new=signs[i-1],signs[i]
        if (old>0)!=(new>0):
            intercept=plus(p,scaled(minus(q,p),old/(old-new)))
            a.append(intercept);b.append(intercept)
        (a if new<=0 else b).append(q)
    return a,b


def box_subtraction(poly, shape):
    outside=[]
    for pl in shape["planes"]:
        if len(poly)<3:
            break
        poly, other = bisect(poly,pl)
        if len(other)>=3 and area(other)>AREA_MIN:
            outside.append(other)
    return outside


def coverage(tris, boxes):
    multi, low, uncovered, error = 0, 0, 0, 0.0
    for t in tris:
        if area(t)<=AREA_MIN:
            low+=1
            continue
        relevant=[b for b in boxes if all(max(v[i] for v in t)+EPS>=lo
                                          and min(v[i] for v in t)-EPS<=hi
                                          for i,(lo,hi) in enumerate(b["bounds"]))]
        if any(contains(t,x) for x in relevant):
            continue
        pieces=[t]
        for box in relevant:
            pieces=[right for left in pieces for right in box_subtraction(left,box)]
            if not pieces:
                break
        if pieces:
            uncovered+=1
            error+=sum(area(p) for p in pieces)
        else:
            multi+=1
    return {"triangles":len(tris),"non_surface_degenerate_triangles":low,
            "covered_only_by_shape_union":multi,"uncovered_triangles":uncovered,
            "uncovered_surface_area_m2":round(error,12)}


def intersects(triangle,a,b):
    # Moller-Trumbore, all faces (no backface cull); fractions along closed segment.
    v0,v1,v2=triangle;ray=minus(b,a); e1,e2=minus(v1,v0),minus(v2,v0)
    d=cross(ray,e2); divisor=dot(e1,d)
    if abs(divisor)<1e-11:
        return False
    p=minus(a,v0);u=dot(p,d)/divisor;h=cross(p,e1);v=dot(ray,h)/divisor
    return min(u,v,1-u-v)>=-1e-9 and -1e-9<=dot(e2,h)/divisor<=1+1e-9


def as_segment(shape,a,b):
    lo,hi=0,1
    for plane in shape["planes"]:
        p,q=side_values((a,b),plane)
        if p>0 and q>0:
            return False
        if (p>0)!=(q>0):
            t=p/(p-q)
            if p>0:
                lo=max(lo,t)
            else:
                hi=min(hi,t)
    return lo<=hi


def traces(visuals, parts, a,b):
    return {
        "near": [i for i,t in enumerate(visuals["near"]) if intersects(t,a,b)],
        "far": [i for i,t in enumerate(visuals["far"]) if intersects(t,a,b)],
        "fixed": [q["name"] for q in parts if as_segment(q,a,b)],
    }


def hulls(parts):
    return tuple((min(b["bounds"][i][0] for b in parts),max(b["bounds"][i][1] for b in parts)) for i in range(3))


def prop_check(name, source, rec, author, geo, model):
    radius,height=model
    expected=NAMES[name]
    need(rec["fixed_shapes_count"]==len(rec["fixed_boxes"])==expected and
         len({q["name"] for q in rec["fixed_boxes"]})==expected, "wrong fixed shape count or duplicate")
    need(rec["replaces_optional_old_single_shape"] is True and rec["operate_or_climb"] is False and
         rec["historic_hint_retained_for_offline_evidence"]==source["proxy_hint"], "scope or old hint changed")
    boxes=[wall_box(q) for q in rec["fixed_boxes"]]
    old=source["proxy_hint"]
    legacy=wall_box({"name":"old", "kind":"box", "local_axis_columns":AXIS,
                     "center_m":old["center_m"],"half_extents_m":[s/2 for s in old["size_m"]]})
    axis, x, off=(0,1.34,1.44) if name=="hurdle" else (1,-.961,-1.03)
    end_clear=abs(x-legacy["bounds"][0][1-axis])-radius
    off_gap=abs(off-hulls(boxes)[0][1-axis])-radius
    need(end_clear>.020 and off_gap>.035, "historical gap/clear off-end insufficient")
    report={"old_single_hint_clear_mm":round(1000*end_clear,6),
            "clear_wider_side_for_fixed_compound_min_mm":round(1000*off_gap,6),
            "source_union_coverage":{},"actual_near_far_penetration":{},
            "rays_through_real_nonwalkable_air":{},"near_only_visible_hardware":[]}
    need(abs(author["continuous_body_side_approach_counterexample"]["legacy_nominal_hint_clear_gap_mm"]-
             report["old_single_hint_clear_mm"])<1e-5, "published old clearance mismatch")
    for lod,t in geo.items():
        # Every point on the surface is bounded by extreme X. Attaining that
        # bound inside the actual swept capsule spine rectangle gives exact
        # minimum distance to the full continuous swept upright capsule.
        ref_extreme=(max if axis==0 else min)(p[0] for tri in t for p in tri)
        usable=[(i,p) for i,tri in enumerate(t) for p in tri
                if p[0]==ref_extreme and radius<=p[1]<=height-radius and -.25<=p[2]<=.25]
        need(usable,"actual surface extreme not on swept center spine span")
        actual_index,point=next((i,p) for i,p in usable if any(contains((p,),q) for q in boxes))
        penetration=(radius-abs(x-ref_extreme))*1000
        claimed=author["continuous_body_side_approach_counterexample"]["lod"][lod]
        need(penetration>10 and abs(claimed["capsule_penetration_at_witness_mm"]-penetration)<2e-6,
             "side false-clear not reproduced on GLB")
        report["actual_near_far_penetration"][lod]={"penetration_mm":round(penetration,6),
               "independently_selected_corner_triangle":actual_index,"point_m":list(point)}
        record=coverage(t,boxes)
        need(record["uncovered_triangles"]==0,"an actual triangle portion escapes fixed union: "+name+"."+lod)
        report["source_union_coverage"][lod]=record
    for key,v in author["nonfilled_openings"].items():
        x2,y2=v["ray_x_y_m"];a,b=(x2,y2,-.4),(x2,y2,.4)
        r=traces(geo,boxes,a,b)
        need(not(r["near"] or r["far"] or r["fixed"]),"proxy plugs actual open ray: "+str(key))
        need(as_segment(legacy,a,b)==v["old_hint_hit"],"old hint ray differs")
        report["rays_through_real_nonwalkable_air"][key]={"actual_pair_and_compound_clear":True,
                                                          "old_hint_hit":as_segment(legacy,a,b)}
    for ray in author["near_only_appearance_counterexamples"]:
        a,b=ray["segment_m"];r=traces(geo,boxes,a,b)
        need(r["near"]==ray["actual_near_triangle_ids"] and not r["far"] and
             r["fixed"]==ray["retained_fixed_proxies"],"near-only actual hardware/retained box mismatch")
        for deg in (37,90,180):
            ang=math.radians(deg); c,s=math.cos(ang),math.sin(ang)
            def rotate(v):
                return (c*v[0]+s*v[2],v[1],-s*v[0]+c*v[2])
            def turn(v):
                return plus((1.3,-.4,2.1),rotate(v))
            baked={k:[tuple(turn(v) for v in tri) for tri in geom] for k,geom in geo.items()}
            objects=[wall_box({**q["raw"],"center_m":turn(q["raw"]["center_m"]),
                              "local_axis_columns":[rotate(n) for n in q["raw"]["local_axis_columns"]]})
                     for q in boxes]
            need(traces(baked,objects,turn(a),turn(b))==r,"single-rigid transform changed rays")
        report["near_only_visible_hardware"].append(r)
    if name=="gate":
        slats=sorted((b["bounds"][0] for b in boxes if b["name"].startswith("slat_")))
        need(len(slats)==9,"wrong slat count")
        gap=min(slats[i+1][0]-slats[i][1] for i in range(len(slats)-1))
        need(0<gap<radius/10,"slat helper mislabeled walkable")
        report["minimum_slats_gap_mm_not_a_walkway"]=round(gap*1000,6)
    else:
        bounds={a["name"]:a["bounds"] for a in boxes}
        gap=bounds["rail_2_left"][1][0]-bounds["rail_1_left"][1][1]
        need(0<gap<height,"rail aperture mislabeled walkable")
        report["center_rail_nominal_vertical_gap_mm_not_a_walkway"]=round(gap*1000,6)
    # A guard with finite fit tolerance is intentionally conservative.
    # This line is entirely outside both authored extreme X coordinates,
    # while still inside a diagnostic sliver of the envelope. It is an
    # honest counterexample to any universal collision-free-air claim.
    air_x, air_y = (1.1055, .340) if name=="hurdle" else (-.6935, 1.075)
    sliver=traces(geo,boxes,(air_x,air_y,-.4),(air_x,air_y,.4))
    need(not(sliver["near"] or sliver["far"]) and sliver["fixed"],
         "expected conservative envelope edge control")
    report["submillimetre_outer_ray_collision_is_conservative_not_zero_air_overfill"] = {
        "ray_x_y_m":[air_x,air_y],"line_mesh_misses_both":True,"guard_hits":sliver["fixed"]}
    # Sum of individual volumes is an upper bound on union volume, not exact
    # free space or CPU cost. Keep the consciously scoped interpretation.
    total=sum(b["volume"] for b in boxes);encasing=math.prod(hi-lo for lo,hi in hulls(boxes))
    need(abs(total-author["approx_shape_union_volume_upper_bound_m3"])<1e-8 and
         abs(encasing-author["same_encasing_single_aabb_volume_m3"])<1e-8 and
         total<encasing*.7,"fixed shape volume accounting differs")
    report["compound_vol_upper_bound_m3"]=round(total,9)
    report["encasing_aabb_m3"]=round(encasing,9)
    return report,boxes


def proof(path, git):
    raw={f:(path/f).read_bytes() for f in FILES}
    need(set(p.name for p in path.iterdir())==set(FILES),"frozen rural candidate allowlist")
    contract=json.loads(raw["rural-boundary-contract.json"])
    author=json.loads(raw["rural-boundary-evidence.json"])
    need(author["contract_sha256"]==sha(raw["rural-boundary-contract.json"]) and author["source"]==STOCK and
         author["native_integration_verified"] is False and author["apk_authorized"] is False and
         set(contract["props"])==set(NAMES),"asset-only and provenance scope")
    select=contract["selection"];install=contract["installation"]
    need(select["modeled_only"] is True and select["no_hiding_collision_on_visual_swap"] is True and
         select["require_fixed_stock_pair_hashes"] is True and select["one_compound_through_lod"] is True and
         select["native_far_requires_fresh_positive_exclusion_and_validated_readmission_lead"] is True and
         install["erase_old_hint_if_adding_variant"] is True and install["no_simultaneous_shape_sets"] is True and
         "do not install the short nominal hint" in install["rollback"] and "No accepted site" in install["native_hold"],
         "fixed proxy preservation, rollback or native hold lost")
    need(contract["immutable_visual_source"]["commit"]==STOCK and
         {k:contract["immutable_visual_source"]["all_git_blob_ids"][k] for k in IDS}==IDS,
         "contract source pins differ")
    originals={f:read_git(git,STOCK,ROOT+f,git_id) for f,git_id in IDS.items()}
    need(sha(originals["inventory.json"])==contract["immutable_visual_source"]["inventory_sha256"],"source inventory")
    motion=read_git(git,MOTION,"game/player.gd",PLAYER).decode()
    radius=float(re.search(r"capsule\.radius\s*=\s*(\d+\.\d+)",motion)[1])
    height=float(re.search(r"_standing_height\s*:=\s*(\d+\.\d+)",motion)[1])
    need(author["body_dimensions_source_reference"]["commit"]==MOTION and
         author["body_dimensions_source_reference"]["git_blob"]==PLAYER and (radius,height)==(.29,1.74),
         "historical capsule source not the exact witness")
    stock=json.loads(originals["inventory.json"])["assets"]
    result, validated = {},{}
    for name in NAMES:
        geom={}
        for lod in ("near","far"):
            raw_lod=originals[f"{name}_{lod}.glb"]; tris, vertices=frame(raw_lod)
            old=stock[name]["lod"][lod]; claimed=contract["props"][name]["source_lods"][lod]
            need(claimed["sha256"]==old["sha256"]==sha(raw_lod) and claimed["bytes"]==old["bytes"]==len(raw_lod)
                 and claimed["triangles"]==old["triangles"]==len(tris) and old["vertices"]==vertices,
                 "visual inventory mismatch")
            geom[lod]=tris
        result[name], validated[name]=prop_check(name,stock[name],contract["props"][name],
                                                 author["scopes"][name],geom,(radius,height)),geom
    controls={}
    hurdle_boxes=result["hurdle"][1]; gate_boxes=result["gate"][1]
    controls["omitted_right_hurdle_rail_uncovered_near"] = coverage(
        validated["hurdle"]["near"],[b for b in hurdle_boxes if b["name"]!="rail_1_right"])["uncovered_triangles"]
    controls["omitted_oriented_gate_brace_uncovered_near"] = coverage(
        validated["gate"]["near"],[b for b in gate_boxes if b["name"]!="diagonal_brace"])["uncovered_triangles"]
    rotated_wrong=[wall_box({**b["raw"],"local_axis_columns":AXIS}) if b["name"]=="diagonal_brace" else b
                   for b in gate_boxes]
    controls["diagonal_brace_axis_aligned_mutant_uncovered_near"] = coverage(
        validated["gate"]["near"],rotated_wrong)["uncovered_triangles"]
    controls["cross_prop_proxy_swap_uncovered_hurdle_near"] = coverage(
        validated["hurdle"]["near"],gate_boxes)["uncovered_triangles"]
    need(all(isinstance(v,int) and v>0 for v in controls.values()),"proxy mutant not distinguished")
    gate_gap=(.0735,.39)
    ((x0,x1),(y0,y1),(z0,z1))=hulls(gate_boxes)
    broad=wall_box({"name":"whole-object box", "kind":"box","center_m":[(x0+x1)/2,(y0+y1)/2,(z0+z1)/2],
                    "half_extents_m":[(x1-x0)/2,(y1-y0)/2,(z1-z0)/2],"local_axis_columns":AXIS})
    need(as_segment(broad,(*gate_gap,-.4),(*gate_gap,.4)), "overfilled broad box does not plug slat control")
    controls["oversized_whole_object_aabb_plugs_real_gate_ray"]=True
    need(sha(originals["gate_near.glb"]) != sha(originals["gate_far.glb"]),
         "LOD exchange indistinguishable")
    controls["near_far_exchange_refused_by_actual_blob_digest"]=True
    # Reconstruct truth table from the declared single permitted trial pattern,
    # independently of the author evaluator. This is modeled policy only.
    modeled_trials=set()
    states=list(itertools.product((None,False,True),repeat=5))
    for signs in states:
        for resident, exact, separately_approved in itertools.product((False,True),repeat=3):
            if separately_approved and exact and tuple(type(v) for v in signs)==(bool,)*5 and list(signs)==[False]*4+[True]:
                modeled_trials.add((signs,resident,exact,separately_approved))
    need(len(states)*8==author["tri_state_cases"]==1944 and len(modeled_trials)==2
         and len(select["trial_gates"])==5 and "quiet_with_validated_near_readmission_lead" in select["trial_gates"],
         "selection proof boundary")
    return {"schema":"orom.j2.lr101.independent-rural-boundary-peer/1","source_commit":STOCK,
            "source_git_blob_ids":IDS,"geometry":{k:v[0] for k,v in result.items()},
            "historical_body_source":MOTION,"historical_body_git_blob":PLAYER,
            "candidate_files_sha256":{f:sha(d) for f,d in raw.items()},
            "negative_controls":controls,
            "selection":{"static_modeled_states":len(states)*8,"separately_approved_trial_candidates":len(modeled_trials),
                         "source_or_native_far_activated_by_proof":False},
            "verdict":"ACCEPT_SOURCE_ONLY_STATIC_REPLACEMENT",
            "limits":["diagnostic air rays are not actor paths or clear in all locations",
                      "no moving gate/hurdle, hinge or climb acceptance",
                      "no native approach, collision-free placement, quality, handset, save, or APK"],
            "convex_difference_epsilon_m":EPS}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("candidate",type=Path)
    p.add_argument("timber_git_db",type=Path)
    a=p.parse_args()
    try:
        out=proof(a.candidate,a.timber_git_db)
    except (ValueError, OSError, KeyError, subprocess.SubprocessError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        return 2
    print(json.dumps(out,indent=2,sort_keys=True,allow_nan=False))
    return 0


if __name__=="__main__":
    sys.exit(main())
