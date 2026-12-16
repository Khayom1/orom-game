#!/usr/bin/env python3
"""Read-only LR-092 static canopy generator and guard checks, Python 3.10+ stdlib.

Run in this folder with its pinned sibling grocery-door-v2/:
  python3 -I -B verify_canopy.py --emit contract > /tmp/grocery-canopy-contract.json
  python3 -I -B verify_canopy.py --emit evidence > /tmp/static-evidence.json
  python3 -I -B verify_canopy.py
Optional: --motion-root PATH checks the exact upstream player/project Git blobs.
No engine, APK, Git operations, network calls, or writes happen in this program.
"""
import argparse
from collections import Counter
from hashlib import sha1, sha256
import json
import math
from pathlib import Path
import re
import struct

HERE = Path(__file__).resolve().parent
SHOP = "284c82db8791059681ddfcd6a5e246d19b034108"
DOOR = "f21a40f2d8a8445ab4b461e7dab7401870dd663a"
MOTION = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
DOOR_PINS = {
    "grocery-near-v2.glb": "18c6554f8dd4d7ea965b5b828247dff00bd77758e10e6f9a7016de4b7cc560d7",
    "grocery-far-v2.glb": "09077a691996f99c8a2e94563be5eff96ce14415425e186a1fad307f7ef95487",
    "grocery-door-leaf-v2.glb": "e202b979a750ddb6775c309e1856d7fd90df5e434c1f77d853178eac45db6498",
    "grocery-proxies-v2.json": "3bb16c9c357a265ed6bb079dbbd9b7c93c53c7d05e795731afd1c64b2a17755b",
}
DOOR_BLOBS = {
    "grocery-near-v2.glb": "1db7f52b465f5b1b642096f93fa0eef6155a8d07",
    "grocery-far-v2.glb": "0654bf422999e5e30f78130934d0817d2159e146",
    "grocery-door-leaf-v2.glb": "7c5e1f90fe39ff6f3a8a35ec504771ac4a1c0f3f",
    "grocery-proxies-v2.json": "5319bc9a21c6e51fb7f85783938843f1b5a2a0ab"
}
MOTION_BLOBS = {
    "game/player.gd": "d8b9732c6b012af0120ff8aba281c6d8dac9e9fb",
    "project.godot": "c90ac9d53b1f0496f0be56d97e7eeec7ee993338",
}
RADIUS = .29
STAND = 1.74
GRAVITY = 18.
IMPULSE = 5.7
HZ = 60
TOL = 2e-6


def need(ok, message):
    if not ok:
        raise ValueError(message)


def hash256(b):
    return sha256(b).hexdigest()


def json_bytes(d):
    return (json.dumps(d, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode()


def pinned(directory, pins):
    result = {}
    for name, expect in pins.items():
        b = (directory / name).read_bytes()
        need(hash256(b) == expect, f"wrong SHA-256 for {name}")
        need(sha1(f"blob {len(b)}\0".encode()+b).hexdigest()==DOOR_BLOBS[name], f"wrong immutable Git blob for {name}")
        result[name] = b
    return result


def prove_motion_inputs(path):
    source = {}
    for name, expect in MOTION_BLOBS.items():
        b = (path / name).read_bytes()
        need(sha1(f"blob {len(b)}\0".encode()+b).hexdigest() == expect, "wrong upstream motion blob "+name)
        source[name] = b.decode()
    player = source["game/player.gd"]
    for field, expect in (("JUMP_SPEED", IMPULSE), ("GRAVITY", GRAVITY),
                          ("_standing_height", STAND), (r"capsule\.radius", RADIUS)):
        pattern = rf"(?m)^\s*(?:const |var )?{field}\s*:?=\s*([0-9.]+)\s*$"
        f = re.search(pattern, player)
        need(f and float(f[1]) == expect, "changed source constant "+field)
    need(f"common/physics_ticks_per_second={HZ}\n" in source["project.godot"], "changed source Hz")
    need("velocity.y = JUMP_SPEED * (0.68 if in_water else 1.0)" in player
         and "elif not is_on_floor():\n\t\t_jump_prepare_time = -1.0\n\t\tvelocity.y -= GRAVITY * delta" in player
         and "move_and_slide()" in player and "capsule.height = _standing_height" in player,
         "changed dry jumping order")


def triangles(data):
    need(struct.unpack_from("<4sII",data)==(b"glTF",2,len(data)), "GLB header")
    n,tag = struct.unpack_from("<I4s",data,12)
    need(tag==b"JSON" and n%4==0,"JSON chunk")
    j=json.loads(data[20:20+n])
    sz,tag=struct.unpack_from("<I4s",data,20+n)
    need(tag==b"BIN\0" and 28+n+sz==len(data),"BIN chunk")
    b=memoryview(data)[28+n:]
    need(j["scene"]==0 and j["scenes"]==[{"nodes":[0]}] and j["buffers"]==[{"byteLength":sz}], "direct embedded scene")
    need(len(j["nodes"])==len(j["meshes"])==1 and
         j["nodes"][0]["mesh"]==0 and not(set(j["nodes"][0])-{"mesh","name"}), "node transforms")
    need(not ({"extensions","skins","animations","images","textures"} & j.keys()), "unexpected data")
    p,=j["meshes"][0]["primitives"]
    need(p.get("mode",4)==4 and not(set(p)-{"attributes","indices","material","mode"}), "static triangles only")
    def access(index,kind,component,fmt):
        q=j["accessors"][index]; v=j["bufferViews"][q["bufferView"]]
        need(q["type"]==kind and q["componentType"]==component and "sparse" not in q,"accessor schema")
        need(v["buffer"]==0 and "extensions" not in v,"buffer provenance")
        start=q.get("byteOffset",0); width=struct.calcsize(fmt)
        stride=v.get("byteStride",width)
        need(start+stride*(q["count"]-1)+width<=v["byteLength"],"buffer extent")
        start+=v.get("byteOffset",0)
        return [struct.unpack_from(fmt,b,start+i*stride) for i in range(q["count"])]
    verts=access(p["attributes"]["POSITION"],"VEC3",5126,"<3f")
    ix=[v for v, in access(p["indices"],"SCALAR",5123,"<H")]
    need(len(ix)%3==0 and set(ix)==set(range(len(verts))) and
         all(math.isfinite(v) for p in verts for v in p),"triangles")
    return [tuple(verts[k] for k in ix[i:i+3]) for i in range(0,len(ix),3)]


def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])


def minus(a,b):
    return tuple(x-y for x,y in zip(a,b))


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def canopy_source(mesh):
    # Selection is geometric, not hard-coded mesh-index slicing or source regeneration.
    def slab_corner(p):
        x,y,z=p
        return (abs(x+3.38)<TOL or abs(x-.46)<TOL) and (
            abs(z-2.337)<TOL or abs(z-3.49)<TOL) and 2.35<y<2.61
    chosen=[(i,t) for i,t in enumerate(mesh) if all(slab_corner(p) for p in t)]
    need(len(chosen)==12,"expected 12 exact common shell triangles")
    pts=sorted({p for _,t in chosen for p in t})
    need(len(pts)==8,"one 8-point prism")
    xs=sorted({p[0] for p in pts})
    zs=sorted({p[2] for p in pts})
    need(len(xs)==len(zs)==2 and xs[0]<xs[1] and zs[0]<zs[1],"X/Z spans")
    ys={z: sorted({p[1] for p in pts if p[2]==z}) for z in zs}
    need(all(len(b)==2 for b in ys.values()),"bottom and top at both edges")
    need(pts==sorted((x,y,z) for z in zs for x in xs for y in ys[z]),"cross-section corners")
    z0,z1=zs
    slope=(ys[z1][0]-ys[z0][0])/(z1-z0)
    need(-.169<slope<-.167 and ys[z1][0]<ys[z0][0], "unexpected canopy slope")
    need(all(abs(v[1]-v[0]-.062)<TOL for v in ys.values()), "expected vertical thickness")
    need(abs((ys[z1][1]-ys[z0][1])/(z1-z0)-slope)<TOL, "parallel face mismatch")
    center=tuple(sum(c)/8 for c in zip(*pts))
    labels=({p for p in pts if p[0]==xs[0]}, {p for p in pts if p[0]==xs[1]},
            {p for p in pts if p[2]==z0}, {p for p in pts if p[2]==z1},
            {p for p in pts if p[1]==ys[p[2]][0]}, {p for p in pts if p[1]==ys[p[2]][1]})
    edges=Counter()
    faces=[[] for _ in labels]
    for _,t in chosen:
        a,b,c=t
        normal=cross(minus(b,a),minus(c,a))
        need(len(set(t))==3 and dot(normal,minus(a,center))>1e-8,"prism outward winding")
        m=[i for i,l in enumerate(labels) if set(t)<=l]
        need(len(m)==1,"wrong face topology")
        faces[m[0]].append(set(t))
        edges.update(tuple(sorted(v)) for v in ((a,b),(b,c),(c,a)))
    need(set(edges.values())=={2} and len(edges)==18,"not a closed manifold")
    for label, ff in zip(labels,faces):
        need(len(ff)==2 and ff[0]|ff[1]==label and len(ff[0]&ff[1])==2,"two triangles per face")
    return dict(vertices=pts, face_triangles=[tuple(sorted(t)) for _,t in chosen],
                triangle_ids=[i for i,_ in chosen], x=xs,z=zs,bottom=[ys[z][0] for z in zs],
                top=[ys[z][1] for z in zs],slope=slope)


def validate_shape(shape, prism):
    need(shape["kind"]=="static_convex_hull" and shape["shape_count"]==1,"one convex shape")
    need(shape["point_space"]=="unmirrored_grocery_local_m" and
         shape["local_transform"]=={"origin_m":[0,0,0],"yaw_degrees":0,"scale":[1,1,1]},"wrong local transform")
    pts=[tuple(v) for v in shape["points_m"]]
    need(len(pts)==len(set(pts))==8 and sorted(pts)==prism["vertices"],"points drift from exact common canopy skin")
    ts=sorted(tuple(sorted(t)) for t in prism["face_triangles"])
    need(len(ts)==12 and {p for t in ts for p in t}==set(pts),"source face witness")


def sliced_y(prism,z,label="bottom"):
    a,b=prism["z"]
    low,high=prism[label]
    return low+(high-low)*(z-a)/(b-a)


def distance_axis(x,lo,hi):
    return max(0.,lo-x,x-hi)


def capsule_aabb_gap(x,z,foot_initial,foot_final,box):
    # Union over continuous stationary-XZ rise: one capsule with the same
    # radius, whose spine runs from the initial bottom sphere to the final
    # top sphere. Its exact gap from an AABB equals distance to spine - R.
    lo,hi=box["min_m"],box["max_m"]
    dx=distance_axis(x,lo[0],hi[0]); dz=distance_axis(z,lo[2],hi[2])
    dy=max(0.,lo[1]-(foot_final+STAND-RADIUS),(foot_initial+RADIUS)-hi[1])
    return math.sqrt(dx*dx+dy*dy+dz*dz)-RADIUS


def jump_rise(tick):
    # State zero is after grounded preload, immediately before first launch move.
    # Launch applies the full dry impulse; later airborne ticks first subtract gravity.
    return (tick*IMPULSE-(GRAVITY/HZ)*(tick*(tick-1)/2))/HZ


def witness(prism,record):
    stand=record["ramp"]["rise_m"]
    near_foot=record["approach"]["straight_path_xz_m"][0]
    far_foot=record["approach"]["straight_path_xz_m"][1]
    x,z=near_foot[0],3.05
    need(near_foot==[-1.45,5.8] and far_foot==[-1.45,.36] and stand==.12,"original route")
    need(record["approach"]["target_width_m"]==.90 and stand+STAND<2.12,"capsule in stock route")
    need(record["landing"]["width_m"]==1.66 and record["landing"]["depth_m"]==1.62,"stock landing")
    landing=next(b for b in record["collision_boxes"] if b["name"]=="approach_landing")
    need(landing["max_m"][1]==stand and landing["min_m"][2]+RADIUS<z<landing["max_m"][2]-RADIUS,
         "jump start not on landing")
    physical_box_count=len(record["collision_boxes"])
    need(physical_box_count==19,"baseline fixed proxies")
    head_margin=min(prism["bottom"])-(stand+STAND)
    need(head_margin>.49,"walking headroom")
    # Entire 0.90 m strip and interior turn remain free of this new shape for every
    # supported foot Y<=0.12: vertical separation for all X/Z, in either direction.
    pitch=prism["slope"]
    plane_normal_len=math.hypot(1,pitch)
    y_under=sliced_y(prism,z,"bottom")
    need(abs(y_under-2.426950)<TOL,"legacy underside witness")
    # Plane y - pitch*z - intercept = 0: projected support of the capsule sphere
    # includes the slight frontward direction of the underside normal.
    capsule_tip_support=STAND-RADIUS+RADIUS*plane_normal_len
    xz_contact=(x,z-RADIUS*pitch/plane_normal_len)
    need(prism["x"][0]<xz_contact[0]<prism["x"][1] and prism["z"][0]<xz_contact[1]<prism["z"][1],
         "not an underside contact")
    foot_before,foot_after=stand+jump_rise(7),stand+jump_rise(8)
    before=(y_under-foot_before-capsule_tip_support)/plane_normal_len
    after=(y_under-foot_after-capsule_tip_support)/plane_normal_len
    need(before>0 and after<0,"not a crossing between ticks 7 and 8")
    crossing=7+before/(before-after)
    y_contact=sliced_y(prism,xz_contact[1],"bottom")
    rise=max(jump_rise(t) for t in range(HZ+1))
    apex_ticks=[t for t in range(HZ+1) if math.isclose(jump_rise(t),rise,abs_tol=1e-10)]
    expected_apex=stand+STAND+rise
    need(abs(expected_apex-2.81)<TOL,"stock 2.810 m capsule-top apex")
    # Ground and landing contact are intentional. All other fixed boxes
    # must miss the complete swept vertical capsule, not just the endpoints.
    above=[b for b in record["collision_boxes"] if b["max_m"][1]>stand+TOL]
    support=[b["name"] for b in record["collision_boxes"] if b not in above]
    need(set(support)=={"approach_landing","foundation"},"unexpected original support geometry")
    stock_proxy_min=min(capsule_aabb_gap(x,z,stand,stand+rise,b) for b in above)
    need(stock_proxy_min>.45,"different baseline overhead blocker")
    hinge=record["door"]["hinge_when_closed_m"]
    leaf_spec=record["door"]["leaf"]["local_boxes_m"]
    need(hinge==[-2.029,.12,2.22] and len(leaf_spec)==6,"hinge scope")
    leaf_max_y=max(b["max_m"][1]+hinge[1] for b in leaf_spec)
    leaf_gap=min(prism["bottom"])-leaf_max_y
    need(leaf_gap>.09,"new canopy obstructs accepted leaf sweep")
    # Full-open leaf world X = hinge X minus local Z. The capsule stays clear.
    leaf_open_max_x=hinge[0]-min(b["min_m"][2] for b in leaf_spec)
    open_leaf_capsule_gap=x-RADIUS-leaf_open_max_x
    need(open_leaf_capsule_gap>.22,"hinge blocks modeled capsule")
    # An open-sky control within the same unchanged ramp supports unrestricted motion:
    # first show the complete horizontal capsule footprint is past the finite outer edge.
    sky_z=4.65
    sky_foot=stand*(5.71-sky_z)/1.60
    need(0<sky_foot<stand and sky_z-RADIUS>prism["z"][1]+TOL,"jump-outside control")
    return {
        "walking_both_directions": {"capsule_top_cap_m":round(stand+STAND,9),
          "new_canopy_min_vertical_gap_m":round(head_margin,9), "strip_width_m":.90,
          "landing_to_ramp_foot_y_m":[0,.12]},
        "central_stationary_jump": {"start_xz_m":[x,z],"start_foot_y_m":stand,
          "underside_y_at_start_center_m":round(y_under,9),
          "stock_undisturbed_capsule_top_apex_m":round(expected_apex,9),
          "apex_ticks":apex_ticks,
          "clear_tick_7_normal_gap_m":round(before,9),"cross_tick_8_normal_gap_m":round(after,9),
          "linear_motion_first_contact_tick":round(crossing,9),
          "exact_underside_contact_xyz_m":[x,round(y_contact,9),round(xz_contact[1],9)],
          "matched_17_non_support_boxes_continuous_jump_gap_m":round(stock_proxy_min,9),
          "matched_2_support_boxes_not_overhead":sorted(support),
          "accepted_open_leaf_capsule_x_clearance_m":round(open_leaf_capsule_gap,9)},
        "accepted_leaf_sweep_min_vertical_gap_m":round(leaf_gap,9),
        "unobstructed_jump_off_canopy": {"start_z_m":sky_z,"closest_capsule_z_m":round(sky_z-RADIUS,9),
          "finite_canopy_final_z_m":round(prism["z"][1],9),
          "stock_airborne_rise_m":round(rise,9)}
    }


def build(door_path):
    src=pinned(door_path,DOOR_PINS)
    v2=json.loads(src["grocery-proxies-v2.json"])
    d=v2["door"]
    leaf=src["grocery-door-leaf-v2.glb"]
    need(d["leaf"]["sha256"]==hash256(leaf) and d["yaw_range_degrees_y"]==[-90,0] and
         len(triangles(leaf))==72,"wrong-pair corrected door leaf")
    parsed={lod:triangles(src[f"grocery-{lod}-v2.glb"]) for lod in ("near","far")}
    need({k:len(v) for k,v in parsed.items()}=={"near":1476,"far":720},"unexpected corrected shell density")
    for lod in ("near","far"):
        name=f"grocery-{lod}-v2.glb"
        need(v2["shells"][lod]["sha256"]==hash256(src[name]) and v2["shells"][lod]["file"]==name,
             "grocery-v2 contract does not pin exact corrected "+lod)
    plates={k:canopy_source(v) for k,v in parsed.items()}
    near,far=plates["near"],plates["far"]
    need(near["vertices"]==far["vertices"] and sorted(near["face_triangles"])==sorted(far["face_triangles"]),
         "canopy collision would change at LOD switch")
    shape={"name":"grocery-canopy-skin-v1","kind":"static_convex_hull","shape_count":1,
           "point_space":"unmirrored_grocery_local_m",
           "local_transform":{"origin_m":[0,0,0],"yaw_degrees":0,"scale":[1,1,1]},
           "points_m":near["vertices"]}
    validate_shape(shape,near)
    validate_shape(shape,far)
    docs={
      "schema":"orom.lr092.grocery.canopy/1","scope":"additive static grocery collision contract",
      "original_grocery_commit":SHOP,
      "required_grocery_door_package":{"commit":DOOR,"relative_dir":"../grocery-door-v2","sha256":DOOR_PINS,"git_blobs":DOOR_BLOBS},
      "integration":{"operation":"append exactly one shape to the unchanged 19 fixed shell shapes",
         "shape_engine_hint":"ConvexPolygonShape3D on the same static shop-local collision installation",
         "keep_two_lods_shared":True,"no_lod_switch_instantiation":True,
         "navigation": "Do not bake this canopy into ground walkability or replace static posts.",
         "scope": "common main sloped skin only; shallow corrugation is decorative; no broadened box/plane",
         "transform": "Use the same rigid world transform as either shell. No extra point rotation, scaling or translation.",
         "doors": "Keep the complete accepted grocery-v2 shell+leaf+hinge pairing and all six moving leaf boxes separate.",
         "native_gate": "J1 must verify bidirectional walking, actual player jump head contact, NPC and vehicle collision policy, camera, LOD toggle, and removal/rollback. Do not modify locomotion or jump physics."},
      "shape":shape}
    # Deliberately wrong candidates must fail, not converge to a useful-looking receipt.
    negatives={}
    def refuses(name,action):
        try:
            action()
        except ValueError:
            negatives[name]="rejected"
        else:
            raise AssertionError("bad control passed: "+name)
    def alternate(points): return dict(shape,points_m=points)
    pts=shape["points_m"]
    lo=tuple(min(p[i] for p in pts) for i in range(3))
    hi=tuple(max(p[i] for p in pts) for i in range(3))
    cuboid=[(x,y,z) for x in (lo[0],hi[0]) for y in (lo[1],hi[1]) for z in (lo[2],hi[2])]
    refuses("over_broad_flat_aabb",lambda:validate_shape(alternate(cuboid),near))
    refuses("missing_point",lambda:validate_shape(alternate(pts[:-1]),near))
    refuses("duplicate_point",lambda:validate_shape(alternate(pts[:-1]+[pts[0]]),near))
    drift=list(pts)
    a,b,c=drift[0]
    drift[0]=(a,b-.001,c)
    refuses("one_mm_point_drift",lambda:validate_shape(alternate(drift),near))
    refuses("double_shape",lambda:validate_shape(dict(shape,shape_count=2),near))
    refuses("local_offset",lambda:validate_shape(dict(shape,local_transform={"origin_m":[0,0,.01],
            "yaw_degrees":0,"scale":[1,1,1]}),near))
    def changed_lod():
        altered=dict(far,face_triangles=far["face_triangles"][:-1])
        need(near["vertices"]==altered["vertices"] and sorted(near["face_triangles"])==sorted(altered["face_triangles"]),
             "LOD no longer has the complete verified shell")
    refuses("far_lod_missing_visible_triangle",changed_lod)
    metric=witness(near,v2)
    evidence={
       "input":{"original_grocery_commit":SHOP,"matched_grocery_v2_commit":DOOR,"source_motion_commit":MOTION,
          "source_motion_blobs":MOTION_BLOBS,"source_motion":{"radius_m":RADIUS,"standing_height_m":STAND,
             "jump_speed_m_s":IMPULSE,"gravity_m_s2":GRAVITY,"ticks_per_second":HZ}},
       "source_canopy":{"identical_prism_both_lods":True,"near_triangle_ids_zero_based":near["triangle_ids"],
          "far_triangle_ids_zero_based":far["triangle_ids"],"watertight_shared_triangles":12,
          "points":8,"lower_edge_y_m":[round(x,9) for x in near["bottom"]],
          "z_edges_m":[round(x,9) for x in near["z"]],"slope_dy_dz":round(near["slope"],9),
          "source_skin_vertical_thickness_m":[round(a-b,9) for a,b in zip(near["top"],near["bottom"])]},
       "exact_contract_sha256":hash256(json_bytes(docs)),
       "guards":negatives,"witness":metric,
       "scope":"static source-space proof only, not a Godot collision or tested player path"}
    return docs,evidence


def main():
    pa=argparse.ArgumentParser(description=__doc__)
    pa.add_argument("--door-package",type=Path,default=HERE.parent/"grocery-door-v2")
    pa.add_argument("--motion-root",type=Path)
    pa.add_argument("--emit",choices=("contract","evidence"))
    a=pa.parse_args()
    if a.motion_root:
        prove_motion_inputs(a.motion_root)
    contract,evidence=build(a.door_package)
    if a.emit:
        import sys
        sys.stdout.buffer.write(json_bytes(contract if a.emit=="contract" else evidence))
    else:
        need((HERE/"grocery-canopy-contract.json").read_bytes()==json_bytes(contract),"contract did not replay")
        need((HERE/"static-evidence.json").read_bytes()==json_bytes(evidence),"evidence did not replay")
        print("PASS: exact common convex canopy, stock motion witness, paired leaf and walk clear, 7 negative guards")


if __name__=="__main__":
    main()
