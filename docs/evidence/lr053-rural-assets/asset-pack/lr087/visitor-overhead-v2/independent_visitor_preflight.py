#!/usr/bin/env python3
"""Independent read-only audit, LR-092 fictional visitor-office contract."""
from collections import Counter
from copy import deepcopy
from hashlib import sha1, sha256
from itertools import product
from math import hypot, isfinite, sqrt
from pathlib import Path
import argparse
import json
import re
from struct import unpack_from

GIT = {
    "placement.json":"7ab606155a7838a7625869bdf1753c9f9e601bc3",
    "public-office-near.glb":"7b648e2c95e1bc9eb7010b74c3b8eabe06b02f77",
    "public-office-far.glb":"e10d0a4cdcc64975e52b5f4a3c0ced704628a1ce",
    "game/player.gd":"2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
}
SOURCE_COMMIT="2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b"
EPS=8e-7
KNOWN_RULES={
    "entrance_or_lobby_visible_or_about_to_be_visible_in_any_view",
    "entrance_or_lobby_occupied_by_any_actor_or_camera",
    "actor_or_camera_approaching_or_crossing_the_portal_or_porch",
    "streaming_or_visibility_uncertain",
}


def need(ok, text):
    if not ok:
        raise ValueError(text)


def blob_hash(data):
    return sha1(f"blob {len(data)}\0".encode()+data).hexdigest()


def box(points):
    columns=tuple(zip(*points))
    return tuple(map(min,columns)),tuple(map(max,columns))


def minus(a,b): return tuple(x-y for x,y in zip(a,b))
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])


def decode(raw):
    stamp, ver, size, m, kind = unpack_from("<4sIII4s",raw)
    need((stamp,ver,size,kind)==(b"glTF",2,len(raw),b"JSON") and m%4==0,"GLB")
    doc=json.loads(raw[20:20+m])
    n,kind=unpack_from("<I4s",raw,20+m)
    need(kind==b"BIN\0" and 28+m+n==len(raw),"BIN")
    meshes=doc["meshes"]
    need(len(meshes)==1 and doc["scenes"]==[{"nodes":[0]}] and
         doc["nodes"][0]["mesh"]==0 and set(doc["nodes"][0])=={"name","mesh"},"transform drift")
    prims=meshes[0]["primitives"]
    stream=[]
    def accessor(i,code):
        a=doc["accessors"][i]
        v=doc["bufferViews"][a["bufferView"]]
        size={"<3f":12,"<H":2,"<I":4}[code]
        stride=v.get("byteStride",size)
        offset=v.get("byteOffset",0)+a.get("byteOffset",0)
        need(v["buffer"]==0 and offset+(a["count"]-1)*stride+size <= n,"bounds")
        return [unpack_from(code,raw,28+m+offset+stride*j) for j in range(a["count"])]
    for p in prims:
        need(p["mode"]==4,"indexed triangle expected")
        pos=accessor(p["attributes"]["POSITION"],"<3f")
        code="<H" if doc["accessors"][p["indices"]]["componentType"] == 5123 else "<I"
        ids=[v for (v,) in accessor(p["indices"],code)]
        need(len(ids)%3==0 and max(ids)<len(pos) and all(isfinite(a) for u in pos for a in u),"geometry")
        mat=doc["materials"][p["material"]]["name"]
        stream.extend((mat,t) for t in zip(*(map(pos.__getitem__,ids[k::3]) for k in range(3))))
    return stream,len(prims)


def exact_box(bank,lo,hi,material=None):
    """Extract an actual closed cuboid; each directed edge must have a mate."""
    coords=[(a,b) for a,b in zip(lo,hi)]
    corners=set(product(*coords))
    matches=[]
    raw_points=[]
    for name,face in bank:
        if material is not None and name!=material:
            continue
        tidy=tuple(tuple(round(v,6) for v in p) for p in face)
        if set(tidy)<=corners:
            matches.append(tidy)
            raw_points.extend(face)
    need(len(matches)==12 and {p for f in matches for p in f}==corners,"missing cuboid surface")
    directed=Counter()
    for a,b,c in matches:
        directed.update(((a,b),(b,c),(c,a)))
    need(len(directed)==36 and set(directed.values())=={1} and
         all((b,a) in directed for a,b in directed), "non-manifold directed cuboid")
    faces=[]
    for axis in range(3):
        for side in (lo[axis],hi[axis]):
            rect={p for p in corners if p[axis]==side}
            side_faces=[t for t in matches if set(t)<=rect]
            need(len(side_faces)==2 and {p for t in side_faces for p in t}==rect,"missing face")
            for a,b,c in side_faces:
                normal=cross(minus(b,a),minus(c,a))
                need(normal[axis]*(1 if side==hi[axis] else -1)>1e-8,"inward face")
            faces.extend(frozenset(t) for t in side_faces)
    return Counter(faces),box(raw_points)


def ray_hit(origin,vector,face):
    # Segment version of Möller–Trumbore, treats both windings as visual intersections.
    a,b,c=face
    u,v=minus(b,a),minus(c,a)
    q,c0=cross(vector,v),minus(origin,a)
    det=dot(u,q)
    if abs(det)<1e-10:
        return None
    alpha=dot(c0,q)/det
    p=cross(c0,u)
    beta=dot(vector,p)/det
    t=dot(v,p)/det
    if min(alpha,beta,1-alpha-beta,t,1-t)>-1e-8:
        return t
    return None


def sight(faces):
    hits=[]
    for x,y in product((-.5,0,.5),(.72,1.32,1.92)):
        row=[]
        for mat,t in faces:
            f=ray_hit((x,y,3.24),(0,0,-.45),t)
            if f is not None:
                row.append((f,mat))
        hits.append(row)
    return hits


def support_surfaces(faces,pts):
    for corners in pts:
        expected=set(corners)
        found=[]
        for _,face in faces:
            quantized={tuple(round(v,6) for v in p) for p in face}
            if quantized<=expected and len(quantized)==3:
                found.append(face)
                need(cross(minus(face[1],face[0]),minus(face[2],face[0]))[1]>0,"downward support")
        need(len(found)==2 and len(set().union(*({tuple(round(v,6) for v in p) for p in t} for t in found)))==4,
             "gap in support quad")


def distance_interval(outer,inner):
    return max(outer[0]-inner[1],inner[0]-outer[1],0)


def rail(a,b,obstructions,radius,top):
    segment=((min(a[0],b[0]),max(a[0],b[0])),(min(a[1],b[1]),max(a[1],b[1])))
    minimum=float("inf")
    for low,high in obstructions:
        if low[1] > top+EPS or high[1] <= .24+EPS:
            continue
        dx=distance_interval((low[0],high[0]),segment[0])
        dz=distance_interval((low[2],high[2]),segment[1])
        minimum=min(minimum,hypot(dx,dz)-radius)
    return minimum


def shape_rows(placement):
    return [(b["min"],b["max"]) for b in placement["boxes"]]


def inspect(old,new,faces):
    unchanged={k:v for k,v in old.items() if k not in ("boxes","expected_lod","collision_source")}
    need(all(v==new[k] for k,v in unchanged.items()),"stock anchors/entry/scale/ramp changed")
    need(new["boxes"][:15]==old["boxes"] and len(new["boxes"])==18,"must replace or add precisely three solids")
    config=new["provenance"]
    need(config["stock_commit"]==SOURCE_COMMIT and config["units"]=="metres" and
         config["added_box_outward_guard_m"]==.0001,"provenance drift")
    policy=new["visual_lod_policy"]
    flags=policy["near_if_any_true_or_unknown"]
    need(len(flags)==4 and set(flags)==KNOWN_RULES and
         (policy["near_if_distance_at_most_m"],policy["allow_far_if_distance_at_least_m"])==(22,32) and
         policy["activation"]=="all_views_and_actors_before_render_or_movement" and
         "defer placement" in policy["fallback"] and "never substitute" in policy["fallback"] and
         "cancel any far blend" in policy["override"] and "no LOD toggles" in policy["collision"] and
         "default near" in policy["band"],"unsafe LOD contract")
    mats=("wood","roof","wood_light")
    labels=("porch timber overhead","porch roof overhead","porch front fascia")
    exact={}
    for item,mat,label in zip(new["boxes"][15:],mats,labels):
        need(item["name"]==label,"overhead names or order changed")
        lo=tuple(round(x+.0001,6) for x in item["min"])
        hi=tuple(round(x-.0001,6) for x in item["max"])
        n,na=exact_box(faces["near"],lo,hi,mat)
        f,fa=exact_box(faces["far"],lo,hi,mat)
        need(n==f and na==fa,"changed LOD overhead")
        check_guard=tuple(x-l for x,l in zip(na[0],item["min"])) + tuple(h-x for x,h in zip(na[1],item["max"]))
        need(all(.0000995 < v < .0001005 for v in check_guard),"missing six-face 0.1 mm guard")
        exact[label]=[item["min"],item["max"]]
    return exact


def safe_visual(policy,flags,d,last,near_available=True):
    overridden=any(x is not False for x in flags) or not isinstance(d,(int,float)) or not isfinite(d)
    if overridden or d<=policy["near_if_distance_at_most_m"]:
        return "near" if near_available else "defer"
    if d>=policy["allow_far_if_distance_at_least_m"] or last=="far":
        return "far"
    return "near" if near_available else "defer"


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--stock",type=Path,required=True)
    cli.add_argument("--candidate",type=Path,required=True)
    cli.add_argument("--player",type=Path,required=True)
    a=cli.parse_args()
    src={name:(a.stock/name).read_bytes() for name in GIT if not name.startswith("game/")}
    player=a.player.read_bytes()
    need({**{k:blob_hash(v) for k,v in src.items()},"game/player.gd":blob_hash(player)}==GIT,
         "immutable source Git blobs changed")
    st=json.loads(src["placement.json"])
    new_bytes=(a.candidate/"placement-v2.json").read_bytes()
    cfg=json.loads(new_bytes)
    author=json.loads((a.candidate/"evidence.json").read_bytes())
    need(sha256(new_bytes).hexdigest()==author["placement_sha256"],"mismatched evidence")
    need({k:sha256(v).hexdigest() for k,v in src.items()}==cfg["provenance"]["sha256"],"SHA-256 pins")
    meshes={k:decode(src[f"public-office-{k}.glb"]) for k in ("near","far")}
    need({k:(len(v),n) for k,(v,n) in meshes.items()}=={"near":(2352,17),"far":(580,11)},"LOD budgets")
    faces={k:v for k,(v,_) in meshes.items()}
    boxes=inspect(st,cfg,faces)
    # Independently test the actual aperture, not just the presence or absence
    # of a named material. All nine rays must enter near and hit far.
    rays={name:sight(tris) for name,tris in faces.items()}
    need(not any(rays["near"]) and all(any(material=="blue" for _,material in r) for r in rays["far"]),
         "visual doorway discrepancy")
    exact_box(faces["far"],(-.7,.24,2.898),(.7,2.229,2.90),"blue")
    support=[
        [tuple(p) for p in cfg["ramp_top_vertices_xyz"]],
        list(product((-2.1,2.1),(.24,),(3.12,4.68))),
        list(product((-4.36,4.36),(.24,),(-3.12,3.18))),
    ]
    for mesh in faces.values():
        support_surfaces(mesh,support)
    ptext=player.decode()
    rx=[r"capsule\.radius = ([0-9.]+)",r"_standing_height := ([0-9.]+)",
        r"const JUMP_SPEED := ([0-9.]+)",r"const GRAVITY := ([0-9.]+)"]
    r,h,v,g=(float(re.search(k,ptext)[1]) for k in rx)
    need(r==.29 and h==1.74 and "collision_shape.position.y = _standing_height * 0.5" in ptext,
        "changed body or foot origin")
    base=.24+h
    approach,turn=cfg["anchors"]["approach"],cfg["anchors"]["visitor_turn"]
    route=[((0,approach[2]),(0,4.68),r),((0,4.68),(0,turn[2]),.66),
           ((0,turn[2]),(0,turn[2]),.75),((0,turn[2]),(1.2,turn[2]),r),((1.2,turn[2]),(1.2,1.05),r)]
    geo={k:[box(t) for _,t in v] for k,v in faces.items()}
    proxy=shape_rows(cfg)
    clear={}
    for label,list_of_boxes in (("near_visible",geo["near"]),("fixed_proxies",proxy)):
        there=[rail(c,d,list_of_boxes,n,base) for c,d,n in route]
        back=[rail(d,c,list_of_boxes,n,base) for c,d,n in route[::-1]]
        need(there==back[::-1] and min(there)>.023999,"unverified bidirectional route")
        clear[label]=there
    need(min(rail(c,d,geo["far"],n,base) for c,d,n in route)<0,"far route must remain forbidden")
    sky=base+v*v/(2*g)
    height=boxes["porch timber overhead"][0][1]
    jump_scan=[]
    for x,z in ((-.5,3.92),(0.,3.92),(.5,3.92),(0.,3.60),(0.,4.08)):
        swept_disk=((x,x),(z,z))
        def hit_threshold(table):
            out=[]
            for lo,hi in table:
                if lo[1]<=.24+EPS: continue
                planar=hypot(distance_interval((lo[0],hi[0]),swept_disk[0]),
                             distance_interval((lo[2],hi[2]),swept_disk[1]))
                if planar<r:
                    out.append(lo[1]+r-sqrt(r*r-planar*planar))
            return min(out,default=float("inf"))
        old_head=hit_threshold(proxy[:15])
        new_head=hit_threshold(proxy)
        for k in geo:
            mesh_head=hit_threshold(geo[k])
            need(abs(mesh_head-new_head-.0001)<EPS,"porch visual first-contact disagrees")
        need(old_head>sky and abs(new_head-height)<EPS and new_head-base>.54,"unprotected or obstructed witness")
        jump_scan.append([x,z,new_head])
    ticks={}
    for hz in (30,60,120):
        speed=v
        top=base
        for tick in range(1,hz):
            if top<height<=top+speed/hz:
                ticks[hz]=tick
                break
            top+=speed/hz
            speed-=g/hz
    need(ticks=={30:4,60:7,120:14},"jump contact ticks")
    # Exhaust tri-state inputs at both hysteresis boundaries, non-finite and
    # unavailable-distance cases; absent near assets may not expose far.
    states=0
    policy=cfg["visual_lod_policy"]
    for flags,dist,last,has_near in product(product((False,True,None),repeat=4),
        (-1,22,22.0001,27,31.9999,32,200,float("inf"),float("-inf"),float("nan"),None),
        ("near","far",None,"unknown"),(True,False)):
        can_far=False
        if flags==(False,False,False,False) and dist is not None and isfinite(dist):
            can_far = dist>=32 or (22<dist<32 and last=="far")
        want="far" if can_far else ("near" if has_near else "defer")
        need(safe_visual(policy,flags,dist,last,has_near)==want,"far escaped occlusion guard")
        states+=1
    negatives={}
    def rejects(name,mutator,mfaces=None):
        alt=deepcopy(cfg)
        mutator(alt)
        try:
            inspect(st,alt,mfaces or faces)
        except ValueError:
            negatives[name]="rejected"
        else:
            raise ValueError("unexpected acceptance: "+name)
    for j in range(15,18):
        rejects("deleted_box_"+str(j),lambda x,j=j:x["boxes"].pop(j))
    rejects("expanded_low_collider",lambda x:x["boxes"][15]["min"].__setitem__(1,1.90))
    rejects("raised_min_bound",lambda x:x["boxes"][15]["min"].__setitem__(1,2.58))
    rejects("changed_ramp_toe",lambda x:x["ramp_top_vertices_xyz"][0].__setitem__(2,7.90))
    rejects("early_far_rule",lambda x:x["visual_lod_policy"].__setitem__("allow_far_if_distance_at_least_m",20))
    rejects("missing_visibility_observer",lambda x:x["visual_lod_policy"]["near_if_any_true_or_unknown"].pop(0))
    rejects("unsafe_far_fallback",lambda x:x["visual_lod_policy"].__setitem__("fallback","use far"))
    rejects("toggle_collision_with_visual_lod",lambda x:x["visual_lod_policy"].__setitem__("collision","toggle with LOD"))
    altered=dict(faces)
    limit=lambda t: all(-1.911<p[0]<1.911 and 2.529<p[1]<2.661 and 3.108<p[2]<4.491 for p in t)
    removed=next(i for i,(mat,t) in enumerate(faces["near"]) if mat=="wood" and limit(t))
    altered["near"]=faces["near"][:removed]+faces["near"][removed+1:]
    rejects("missing_timber_face",lambda x:None,altered)
    print(json.dumps({"input_git_blobs":GIT,"scope":"asset space only, no engine or site acceptance",
                      "contract_sha256":sha256(new_bytes).hexdigest(),"near_far_draw_triangles":{k:[n,len(v)] for k,(v,n) in meshes.items()},
                      "both_lod_overhead_names":list(boxes),"walk_margins_m":clear,
                      "all_ray_keys_per_lod":9,"rays_blocked_near_far":[0,9],
                      "old_free_top_analytic_m":sky,"modeled_jump_hit_ticks":ticks,"jump_scan_m":jump_scan,
                      "lateral_policy_cases_including_defer":states,"negative_controls":negatives},
                     sort_keys=True,indent=2))


if __name__=="__main__":
    main()
