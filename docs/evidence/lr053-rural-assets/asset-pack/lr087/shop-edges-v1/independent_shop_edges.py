#!/usr/bin/env python3
"""Independent LR-097 peer review; never imports the authored verifier."""
from collections import Counter
from itertools import product
from pathlib import Path
from statistics import mean
import argparse
import hashlib
import json
import math
import struct
import subprocess
import sys

FROZEN = {
 "README.md": "6d59d4e9a7f27c85328715c6eca612f52b8755687e6acd43a85990f2261a9716",
 "check_shop_edges.py": "c098927626a6979d4d0d4fad35456148031aecd1c09c72d776e23f1e93bef389",
 "shop-edge-contract.json": "2f17718b885acdd77312cf7e094af8bad91d1f49903e083023db7850b84e437a",
 "test_shop_edges.py": "7efcaa7dd7056f457692637b65d896a61e7e561b7af31a276181c4c15ce2f0ea",
}
RAD, HT = 0.29, 1.74
PACK = "docs/evidence/lr053-rural-assets/asset-pack/lr087/"
EPS = 3e-7


def need(ok,n):
    if not ok:
        raise ValueError(n)


def sha(x):
    return hashlib.sha256(x).hexdigest()


def oid(x):
    return hashlib.sha1(b"blob " + str(len(x)).encode() + b"\0" + x).hexdigest()


def uniq(x):
    d=dict(x)
    need(len(d)==len(x),"duplicate JSON key")
    return d


def doc(b):
    return json.loads(b,object_pairs_hook=uniq)


def xyz(b):
    n=struct.unpack_from("<I",b,12)[0]
    need(struct.unpack_from("<4sII",b)==(b"glTF",2,len(b)) and b[16:20]==b"JSON","GLB")
    j=doc(b[20:20+n]); r=b[28+n:]
    need(b[24+n:28+n]==b"BIN\0" and j["buffers"]==[{"byteLength":len(r)}],"GLB bytes")
    need(j["scenes"]==[{"nodes":[0]}] and j["nodes"][0].keys()=={"mesh","name"} and
         len(j["meshes"])==1 and len(j["meshes"][0]["primitives"])==1,"nonlocal part")
    p=j["meshes"][0]["primitives"][0]
    def stream(i,fmt,kind,type_):
        a=j["accessors"][i]; v=j["bufferViews"][a["bufferView"]]; l=struct.calcsize(fmt)
        need(a["componentType"]==kind and a["type"]==type_ and v["buffer"]==0 and "sparse" not in a,"format")
        start=v["byteOffset"]+a.get("byteOffset",0)
        stride=v.get("byteStride",l)
        bounds=(start,start+stride*(a["count"]-1)+l)
        need(v["byteOffset"]<=bounds[0]<bounds[1]<=v["byteOffset"]+v["byteLength"]<=len(r),"stream extent")
        return [struct.unpack_from(fmt,r,start+i*stride) for i in range(a["count"])]
    verts=stream(p["attributes"]["POSITION"],"<fff",5126,"VEC3")
    idx=stream(p["indices"],"<H",5123,"SCALAR")
    out=[tuple(round(v,6) for v in verts[i]) for i, in idx]
    need(all(math.isfinite(v) for a in out for v in a) and len(out)%3==0 and p["mode"]==4,"bad triangle")
    return list(zip(out[::3],out[1::3],out[2::3]))


def closed_faces(points):
    lo,hi=tuple(map(min,zip(*points))),tuple(map(max,zip(*points)))
    need(len(points)==8,"not eight shape corners")
    flat=[]
    for axis in (0,2):
        flat += [{p for p in points if p[axis]==a} for a in (lo[axis],hi[axis])]
    # Both sloping top and lower face can be defined by ordering the two
    # heights at each XZ corner, independent of any claimed ramp math.
    layers=[set(),set()]
    for x,z in product((lo[0],hi[0]),(lo[2],hi[2])):
        ys=sorted(p[1] for p in points if p[0]==x and p[2]==z)
        need(len(ys)==2 and ys[0]<ys[1],"bad corner height")
        for layer,y in zip(layers,ys):
            layer.add((x,y,z))
    return flat+layers


def exact_closed(mesh,points):
    """Return triangle IDs by geometry, not authored slot number."""
    faces=closed_faces(points)
    selected=[]
    for facet in faces:
        r=[i for i,f in enumerate(mesh) if len(set(f))==3 and set(f).issubset(facet)]
        need(len(r)==2 and set().union(*(set(mesh[i]) for i in r))==facet,"incomplete support solid")
        selected+=r
    need(len(set(selected))==12,"shared or missing faces")
    directed=Counter((a,b) for i in selected for a,b in zip(mesh[i],mesh[i][1:]+mesh[i][:1]))
    need(len(directed)==36 and all(n==1 and directed[b,a]==1 for (a,b),n in directed.items()),"solid is not watertight")
    return set(selected)


def rectangle(pair):
    lo,hi=pair
    need(all(a<b for a,b in zip(lo,hi)), "invalid box")
    return set(product(*zip(lo,hi)))


def poly_rect(lo,hi):
    return [(lo[0],lo[2]),(hi[0],lo[2]),(hi[0],hi[2]),(lo[0],hi[2])],lo[1],hi[1]


def project_hull(points):
    def half(seq):
        out=[]
        for p in seq:
            while len(out)>1 and determinant(out[-2],out[-1],p)<=0:
                out.pop()
            out.append(p)
        return out
    s=sorted(set(points))
    return s if len(s)<=2 else half(s)[:-1]+half(reversed(s))[:-1]


def determinant(a,b,c):
    return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])


def linear(a,b,t):
    return tuple(x+t*(y-x) for x,y in zip(a,b))


def pp_segment(p,a,b):
    dx,dz=(b[i]-a[i] for i in (0,1))
    q=dx*dx+dz*dz
    if not q:return math.dist(p,a)
    t=((p[0]-a[0])*dx+(p[1]-a[1])*dz)/q
    return math.dist(p,linear(a,b,max(0,min(1,t))))


def on(p,a,b):
    return abs(determinant(a,b,p))<1e-10 and all(min(a[k],b[k])-1e-10<=p[k]<=max(a[k],b[k])+1e-10 for k in (0,1))


def crosses(a,b,c,d):
    x=determinant(a,b,c);y=determinant(a,b,d)
    u=determinant(c,d,a);v=determinant(c,d,b)
    return x*y<0 and u*v<0 or on(a,c,d) or on(b,c,d) or on(c,a,b) or on(d,a,b)


def gap(a,b,p):
    l=list(zip(p,p[1:]+p[:1]))
    if len(p)>2 and any(all(determinant(c,d,q)>=-1e-11 for c,d in l) for q in (a,b)):return 0.
    if any(crosses(a,b,c,d) for c,d in l):return 0.
    return min(min(pp_segment(a,c,d),pp_segment(b,c,d),pp_segment(c,a,b),pp_segment(d,a,b)) for c,d in l)


def trim(vertices,axis,height,keep):
    def allowed(p):return (p[axis]-height)*keep>=0
    out=[]
    for p,q in zip(vertices,vertices[1:]+vertices[:1]):
        if allowed(p):out.append(p)
        if allowed(p)!=allowed(q):out.append(linear(p,q,(height-p[axis])/(q[axis]-p[axis])))
    return out


def near_wall(cells,triangles):
    best=math.inf
    for a,b,lo,hi in cells:
        for t in triangles:
            y0,y1=min(v[1] for v in t),max(v[1] for v in t)
            if y1<=lo+EPS or y0>hi+EPS:continue
            # Conservative cheap AABB lower bound, followed by convex projection.
            if any(max(min(p[k*2] for p in t)-max(a[k],b[k]),
                       min(a[k],b[k])-max(p[k*2] for p in t))>=best for k in (0,1)):continue
            q=trim(trim(list(t),1,lo+EPS,1),1,hi+EPS,-1)
            if q:
                best=min(best,gap(a,b,project_hull([(p[0],p[2]) for p in q])))
    return best-RAD


def near_proxies(cells,items):
    return min(gap(a,b,poly)-RAD for a,b,low,high in cells for poly,y0,y1 in items if y1>low+EPS and y0<=high+EPS)


def turned(box,hinge,theta):
    g,y0,y1=poly_rect(*box)
    c,s=math.cos(theta),math.sin(theta)
    return [(hinge[0]+x*c-z*s,hinge[2]+x*s+z*c) for x,z in g],hinge[1]+y0,hinge[1]+y1


def sweep_z(box,hinge):
    far=[]
    for x,z in product(*((box[0][axis],box[1][axis]) for axis in (0,2))):
        critical=math.atan2(x,z)
        ts=(0,math.pi/2,critical) if 0<critical<math.pi/2 else (0,math.pi/2)
        far.extend(hinge[2]+x*math.sin(t)+z*math.cos(t) for t in ts)
    return max(far)


def make_spans(way,crest,seam,toe,width,inside,standing=.12):
    for x,z in way:
        need(width[0]+RAD+EPS<x<width[1]-RAD-EPS and inside+RAD<z<toe-RAD-EPS,"unsupported foot disk")
    def floor(z):
        return standing if z<=crest else standing*(toe-z)/(toe-crest)
    cells=[]
    for a,b in zip(way,way[1:]):
        offsets=[0,1]
        if a[1]!=b[1]:
            offsets.extend((edge-a[1])/(b[1]-a[1]) for edge in (crest,seam) if min(a[1],b[1])<edge<max(a[1],b[1]))
        points=[linear(a,b,t) for t in sorted(offsets)]
        for x,z in zip(points,points[1:]):
            f,g=floor(x[1]),floor(z[1]);cells.append((x,z,min(f,g),max(f,g)+HT))
    return cells


def ray_cover(mesh,x,zstart,zend):
    pieces=[]
    for tri in mesh:
        if max(t[1] for t in tri)<2.12:continue
        poly=trim(list(tri),1,2.12,1)
        q=[]
        for u,v in zip(poly,poly[1:]+poly[:1]):
            if abs(u[0]-x)<=EPS:q.append(u[2])
            if (u[0]-x)*(v[0]-x)<0:q.append(linear(u,v,(x-u[0])/(v[0]-u[0]))[2])
        if not q:continue
        a,b=max(min(q),zstart),min(max(q),zend)
        if b-a>EPS:pieces.append([a,b])
    result=[]
    for a,b in sorted(pieces):
        if result and result[-1][1]>=a-EPS:
            result[-1][1]=max(b,result[-1][1])
        else:result.append([a,b])
    return [[round(a,6),round(b,6)] for a,b in result]


def verify_support(mesh, proposal, expected, record):
    shapes=proposal["support_additions"]
    cap,wedge=shapes
    need(cap["name"]=="indoor-floor-cap-v1" and cap["shape"]=="box"
         and wedge["name"]=="exact-approach-wedge-v1" and wedge["shape"]=="convex_hull","incorrect support shapes")
    foundation,floor,landing=[expected[k] for k in ("foundation","floor","landing")]
    solids=[rectangle(q) for q in (foundation,floor,landing)]+[set(map(tuple,wedge["points_m"]))]
    pts=[exact_closed(mesh,p) for p in solids]
    need(len(set.union(*pts))==48,"duplicated support triangles")
    ftop,floor_top,landtop=foundation[1][1],floor[1][1],landing[1][1]
    need((ftop,floor_top,landtop)==(.116,.12,.12),"wrong support datum")
    cap_lo,cap_hi=cap["minimum_m"],cap["maximum_m"]
    need(cap_lo==[floor[0][0],ftop,floor[0][2]] and cap_hi==floor[1],"cap exceeds or leaves visible floor")
    need(len(wedge["points_m"])==8 and len(solids[-1])==8,"wrong wedge count")
    for name,pair in (("foundation",foundation),("approach_landing",landing)):
        box,=[b for b in record["collision_boxes"] if b["name"]==name]
        need([[round(v,6) for v in box[k]] for k in ("min_m","max_m")]==pair,"unreviewed fixed "+name)
    q=solids[-1]
    x0,x1=min(p[0] for p in q),max(p[0] for p in q)
    crest,toe=min(p[2] for p in q),max(p[2] for p in q)
    lateral=[x0,x1]
    need(sorted({a[1] for a in q if a[2]==crest})==[.095,.12] and
         sorted({a[1] for a in q if a[2]==toe})==[-.025,0] and
         round(toe-crest,6)==1.60 and round(x1-x0,6)==1.42 and
         toe==expected["toe"] and crest==expected["crest"] and
         floor[1][2]==foundation[1][2]==landing[0][2] and
         crest==landing[1][2] and landing[0][0]<=x0<x1<=landing[1][0],"bad ramp-to-floor continuity")
    basex,basez=record["approach"]["straight_path_xz_m"][0]
    need(x0<basex<x1 and abs(basez-toe-.09)<EPS,"altered old unsupported endpoint")
    return {"toe":toe,"crest":crest,"seam":floor[1][2],"inner_end":floor[0][2],
            "lateral":lateral,"ramp_slope":.12/(toe-crest),
            "legacy_start_offset_m":round(basez-toe,6),"selected_ids":set.union(*pts)}


def evaluate(raw, result):
    record=doc(raw["door"]); canopy=doc(raw["canopy"])
    mesh={k:xyz(raw[k]) for k in ("near","far","leaf")}
    proposed=result["paired_proposal"]; reference=result["support"]
    need(proposed["unchanged_yaw_stop_degrees"]==-90 and proposed["leaf_hinge_m"]==record["door"]["hinge_when_closed_m"]
         and record["door"]["yaw_range_degrees_y"]==[-90.0,0.0]
         and proposed["one_static_set_across_visual_lods"] is True
         and proposed["all_colliders_use_same_rigid_shell_transform"] is True
         and proposed["mirroring_allowed"] is proposed["scaling_allowed"] is False,
         "wrong hinge or shared frame")
    need(proposed["moving_shape_count"]==len(record["door"]["leaf"]["local_boxes_m"])==6 and
         proposed["static_shape_count_after_including_canopy_and_support"]==len(record["collision_boxes"])+3,
         "wrong moving/static shape count")
    need(len(mesh["leaf"])==72,"wrong leaf triangle budget")
    covered=set();leaf=[]
    for q in record["door"]["leaf"]["local_boxes_m"]:
        box=[[round(v,6) for v in q[k]] for k in ("min_m","max_m")]
        i=exact_closed(mesh["leaf"],rectangle(box))
        need(not covered.intersection(i),"duplicated leaf shape")
        covered.update(i);leaf.append(box)
    h=proposed["leaf_hinge_m"]
    static=[poly_rect(x["min_m"],x["max_m"]) for x in record["collision_boxes"]
            if x["name"] not in ("foundation","approach_landing")]
    convex=canopy["shape"]
    v0=list(map(min,zip(*convex["points_m"])));v1=list(map(max,zip(*convex["points_m"])))
    need(v0[1]>.12+HT and len({tuple(x) for x in convex["points_m"]})==8 and convex["shape_count"]==1 and
         canopy["integration"]["keep_two_lods_shared"] is True and canopy["integration"]["no_lod_switch_instantiation"] is True,
         "overhead witness unsafe")
    static.append(poly_rect(v0,v1))
    data={}
    poses={}
    for tier in ("near","far"):
        support=verify_support(mesh[tier],proposed,reference,record)
        cells=make_spans(result["off_axis_path_xz_m"],support["crest"],support["seam"],
                         support["toe"],support["lateral"],support["inner_end"])
        need(len(cells)==result["route_subspans"]==19,"route coverage")
        fixed=near_proxies(cells,static)
        combined=near_proxies(cells,static+[turned(b,h,math.pi/2) for b in leaf])
        shell=near_wall(cells,[t for i,t in enumerate(mesh[tier]) if i not in support["selected_ids"]])
        proof=result["near_far_pass_margins"][tier]
        need(round(shell,6)==proof["rendered_shell_only"]["reserve_m"] and
             round(combined,6)==proof["shared_collision"]["reserve_m"] and
             round(fixed,6)==proof["fixed_without_leaf"]["reserve_m"],"different continuous cylinder gap")
        closed=near_proxies(cells,static+[turned(b,h,0) for b in leaf])
        p=result["movement_control"]["x_z_m"]
        station=[(p,p,.12,.12+HT)]
        mid=near_proxies(station,static+[turned(b,h,math.pi/4) for b in leaf])
        opened=near_proxies(station,static+[turned(b,h,math.pi/2) for b in leaf])
        need(closed<0 and mid<0 and opened>0,"negative door-angle controls did not fail")
        need(round(opened,6)==result["movement_control"]["clear_when_fully_open"]["reserve_m"] and
             round(mid,6)==result["movement_control"]["obstructed_at_minus_45_degrees"]["reserve_m"] and
             round(closed,6)==result["movement_control"]["closed"]["reserve_m"],"wrong live-mid-swing refusal")
        cap_gap=h[1]+min(b[0][1] for b in leaf)-.12
        z_gap=support["crest"]-max(sweep_z(b,h) for b in leaf)
        radial_z=h[2]+max(math.hypot(x,z) for b in leaf for x,z in product((b[0][0],b[1][0]),(b[0][2],b[1][2])))
        conservative_gap=support["crest"]-radial_z
        need(round(cap_gap,6)==reference["cap_to_leaf_min_vertical_m"] and
             round(conservative_gap,6)==reference["wedge_to_sweep_min_separating_z_m"]
             and z_gap>=conservative_gap>.73 and cap_gap>=.00799,
             "support/leaf sweep crosses")
        doorx,_,doorz=record["door"]["opening_center_m"]
        rain=result["rain_overlay"]
        spans=[ray_cover(mesh[tier],doorx+offset,doorz,support["toe"]) for offset in (-.63,-.33,0,.33,.63)]
        expected=rain["continuous_vertical_occlusion_through_z_m"]
        need(spans==[[expected]]*5 and expected==[round(doorz,6),round(v1[2],6)] and
             v1[2]+RAD<support["crest"],"rain fixture changed")
        data[tier]=dict(mesh_capsule_reserve_m=round(shell,6),
                        all_fixed_reserve_m=round(fixed,6), selected_moving_envelope_reserve_m=round(combined,6),
                        closed_mesh_support_triangle_count=len(support["selected_ids"]),vertical_coverage_z_m=expected)
        poses=dict(fully_open_reserve_m=round(opened,6),intermediate_overlap_m=round(mid,6),
                   closed_route_overlap_m=round(closed,6),minimum_cap_to_leaf_m=round(cap_gap,6),
                   minimum_wedge_to_full_leaf_z_m=round(z_gap,6),
                   conservative_radial_wedge_to_leaf_m=round(conservative_gap,6))
    need(data["near"]==data["far"],"LOD-dependent support")
    return {"source_support": {key: support[key] for key in ("toe","crest","seam","lateral","legacy_start_offset_m")},
            "modeled_footprint_margin_at_toe_m":round(support["toe"]-max(p[1] for p in result["off_axis_path_xz_m"])-RAD,6),
            "headroom_above_capsule_from_canopy_aabb_m":round(v0[1]-.12-HT,6),
            "tests_by_tier":data,"door_poses":poses,"shared_fixed_count":len(record["collision_boxes"])+3,"moving_count":len(leaf)}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("artifact","assets","player-file","remote-tree-receipt"):
        p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args()
    need({p.name for p in a.artifact.iterdir()} == FROZEN.keys(),"frozen scope altered")
    for k,v in FROZEN.items():
        need(sha((a.artifact/k).read_bytes())==v,"changed artifact: "+k)
    contract=doc((a.artifact/"shop-edge-contract.json").read_bytes())
    remote=doc(a.remote_tree_receipt.read_bytes())
    need(contract["native_ready"] is contract["apk_authorized"] is contract["siting_authorized"] is False
         and contract["physical_A35"]=="unverified","promotion refused")
    m=contract["historical_capsule_input"]
    mraw=a.player_file.read_bytes()
    mremote,=remote[m["commit"]]["values"]
    need(sha(mraw)==m["sha256"] and oid(mraw)==m["oid"] and
         mremote["mode"]=="100644" and mremote["sha"]==m["oid"] and mremote["path"]==m["path"]
         and b"capsule.radius = 0.29" in mraw and b"_standing_height := 1.74" in mraw,
         "historical reference not exact")
    shops={}; negatives=[]
    for name, roles in contract["inputs"].items():
        result=contract["shops"][name]
        raw={}
        for role,item in roles.items():
            q,=[q for q in remote[item["commit"]]["values"] if q["path"]==PACK+item["file"]]
            b=(a.assets/item["file"]).read_bytes()
            need(q["mode"]=="100644" and q["sha"]==item["oid"]==oid(b)
                 and q["size"]==item["size"]==len(b) and remote[item["commit"]]["tree"]==item["tree"]
                 and sha(b)==item["sha256"],"nonmatching remote slot")
            raw[role]=b
        shops[name]=evaluate(raw,result)
        import copy
        bad=copy.deepcopy(result)
        for tag,alter in [
            ("invalid/duplicate wedge corner",lambda t:t["paired_proposal"]["support_additions"][1]["points_m"].pop()),
            ("cap blocks leaf",lambda t:t["paired_proposal"]["support_additions"][0]["maximum_m"].__setitem__(1,.128)),
            ("off-pad legacy start",lambda t:t["off_axis_path_xz_m"][0].__setitem__(1,t["support"]["toe"]+.09)),
            ("overshoot permitted",lambda t:t["paired_proposal"].__setitem__("unchanged_yaw_stop_degrees",-91)),
            ("incorrect rain footprint",lambda t:t["rain_overlay"]["continuous_vertical_occlusion_through_z_m"].__setitem__(1,t["support"]["crest"])),
            ("double static set",lambda t:t["paired_proposal"].__setitem__("one_static_set_across_visual_lods",False)),
        ]:
            bad=copy.deepcopy(result)
            alter(bad)
            try:
                evaluate(raw,bad)
            except ValueError:
                negatives.append(name+"/"+tag)
            else:raise ValueError("bad peer control accepted: "+tag)
    run=subprocess.run([sys.executable,"-IB",str(a.artifact/"test_shop_edges.py"),
                        "--assets",str(a.assets),"--player-file",str(a.player_file)],check=True,capture_output=True,text=True)
    need("89 refusals" in run.stdout,"author negatives not verified")
    out=dict(schema="orom.lr097.shop-edge-peer/1",frozen_artifact_sha256=FROZEN,
             reviewed_remote_trees=len(remote),verified_asset_slots=10,verified_motion_slots=1,
             authored_negative_controls=89,independent_in_memory_refusals=negatives,
             shops=shops,native_ready=False,placement_authorized=False,device_verified=False,
             scope="Exact static proposal only. Actual terrain join, imported floor support/margins, door timing, weather and device pending.")
    print(json.dumps(out,indent=2,sort_keys=True))


if __name__=="__main__":
    main()
