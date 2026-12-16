#!/usr/bin/env python3
"""Offline guard for two exact OROM shop source pairs, not native gameplay."""
import argparse
import hashlib
from itertools import product
import json
import math
from pathlib import Path
import struct
import sys

HERE = Path(__file__).resolve().parent
PINS = {
    "general": {
        "near": {
            "commit": "284c82db8791059681ddfcd6a5e246d19b034108",
            "tree": "f25d27e07e52faa743fcc9bec738dec04af09b8b",
            "file": "shops/general-near.glb",
            "oid": "920e4ff341fcf37ad609daafa427556eb8aabb9b",
            "size": 94376,
            "sha256": "b8c57f23f96b9e3b43fb632637524003dca6c695b3bd781567e685c66cad28a3"
        },
        "far": {
            "commit": "284c82db8791059681ddfcd6a5e246d19b034108",
            "tree": "f25d27e07e52faa743fcc9bec738dec04af09b8b",
            "file": "shops/general-far.glb",
            "oid": "c412e837a7d7a6c41886559fcd34a4ed876c3ba8",
            "size": 45272,
            "sha256": "b74b11cd1e4abfe847dbb5b095bfccc801d9131c923f4da9bf2a1eae4e58f960"
        },
        "leaf": {
            "commit": "b60e3b5684d0e5f6a49a6f97c79c8670a1d67f4c",
            "tree": "9e4a56bde271e5f013055923a25b1e03aebf4dc4",
            "file": "general-hinge-v2/general-door-leaf-v2.glb",
            "oid": "15ed842c3f62f7883e4b028fa9eb32d8387f2c48",
            "size": 5576,
            "sha256": "45189d77f7d244caea7df2c15980defcffbb1287a6872ea0783750d48af4e926"
        },
        "door": {
            "commit": "b60e3b5684d0e5f6a49a6f97c79c8670a1d67f4c",
            "tree": "9e4a56bde271e5f013055923a25b1e03aebf4dc4",
            "file": "general-hinge-v2/general-proxies-v2.json",
            "oid": "d255be405bcd3dd12112c69002b5d981c53f0c0c",
            "size": 8252,
            "sha256": "af4482a98eee64a32e3438c9f334731b85ce9bee4a524200ca8e574957f1cf3b"
        },
        "canopy": {
            "commit": "c0a2f7cdf5b6a4c32f77b7037d0700b348e315a7",
            "tree": "752f5a2da3289b069ce98eaa9e4472cdf2ecfd78",
            "file": "general-canopy-v1/canopy-contract.json",
            "oid": "68dd19c09370ca53e487ac81b0b7a4e2ae26267d",
            "size": 2944,
            "sha256": "0450de446d988e15c4f4143f4fe0f33f009fecb1e1d355eeca573e42f4833874"
        }
    },
    "grocery": {
        "near": {
            "commit": "f21a40f2d8a8445ab4b461e7dab7401870dd663a",
            "tree": "4598b20d606afe88241e82d855e11c92f81c6d15",
            "file": "grocery-door-v2/grocery-near-v2.glb",
            "oid": "1db7f52b465f5b1b642096f93fa0eef6155a8d07",
            "size": 87728,
            "sha256": "18c6554f8dd4d7ea965b5b828247dff00bd77758e10e6f9a7016de4b7cc560d7"
        },
        "far": {
            "commit": "f21a40f2d8a8445ab4b461e7dab7401870dd663a",
            "tree": "4598b20d606afe88241e82d855e11c92f81c6d15",
            "file": "grocery-door-v2/grocery-far-v2.glb",
            "oid": "0654bf422999e5e30f78130934d0817d2159e146",
            "size": 40868,
            "sha256": "09077a691996f99c8a2e94563be5eff96ce14415425e186a1fad307f7ef95487"
        },
        "leaf": {
            "commit": "f21a40f2d8a8445ab4b461e7dab7401870dd663a",
            "tree": "4598b20d606afe88241e82d855e11c92f81c6d15",
            "file": "grocery-door-v2/grocery-door-leaf-v2.glb",
            "oid": "7c5e1f90fe39ff6f3a8a35ec504771ac4a1c0f3f",
            "size": 5564,
            "sha256": "e202b979a750ddb6775c309e1856d7fd90df5e434c1f77d853178eac45db6498"
        },
        "door": {
            "commit": "f21a40f2d8a8445ab4b461e7dab7401870dd663a",
            "tree": "4598b20d606afe88241e82d855e11c92f81c6d15",
            "file": "grocery-door-v2/grocery-proxies-v2.json",
            "oid": "5319bc9a21c6e51fb7f85783938843f1b5a2a0ab",
            "size": 9026,
            "sha256": "3bb16c9c357a265ed6bb079dbbd9b7c93c53c7d05e795731afd1c64b2a17755b"
        },
        "canopy": {
            "commit": "393eb88c3b331f4ab58d6d3ed0d6518a7d6dd584",
            "tree": "4a9f4d39dc30a1be870585daae03dea300bbdd6b",
            "file": "grocery-canopy-v1/grocery-canopy-contract.json",
            "oid": "b87e7e367f21d1083a91ebe39180570c3c4ab3d3",
            "size": 3147,
            "sha256": "ea95969483aeb1d4e4e3529d8dfe142b9407bd95b8bf1dc7948e1853efd0c32e"
        }
    }
}
CUT = "09a557063245b8ff5a7da2e96b9dae0f88660aaa"
RADIUS, HEIGHT = 0.29, 1.74
EPS = 2e-6  # asset IEEE-754 roundoff allowance, not an engine setting
MIN_ROUTE_RESERVE = 0.025  # this static witness only; do not use as a gameplay tuning value
MOTION = {"commit":"1cefb799ad4b6519b02ead0aded31d546c5cdf31",
          "path":"game/player.gd","oid":"d8b9732c6b012af0120ff8aba281c6d8dac9e9fb",
          "sha256":"0427a4d7502dae264862de28f28ff0f56e3a81c47f3635d7aa4509ccc189303d"}


def need(ok, note):
    if not ok:
        raise ValueError(note)


def decimal(v):
    return round(v, 6)


def data_output(o):
    return (json.dumps(o, ensure_ascii=False, indent=2, sort_keys=True, allow_nan=False)+"\n").encode()


def checksum(b):
    return hashlib.sha256(b).hexdigest()


def gitblob(b):
    return hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()


def uniq(items):
    d = {}
    for key, val in items:
        need(key not in d, "duplicate member: "+key)
        d[key] = val
    return d


def parse(b):
    return json.loads(b.decode("utf8"), object_pairs_hook=uniq, parse_constant=lambda _: need(False, "nonfinite"))


def raw(path):
    need(path.is_file() and not path.is_symlink() and path.stat().st_size < 1_000_000, "unsafe input: "+path.name)
    return path.read_bytes()


def read_inputs(directory):
    need(directory.is_dir() and not directory.is_symlink(), "unsafe asset root")
    return {k:{c:raw(directory/r["file"]) for c,r in files.items()} for k,files in PINS.items()}


def exact(inputs):
    need(set(inputs)==set(PINS),"missing shop")
    for shop, part in PINS.items():
        need(set(inputs[shop])==set(part),"missing paired component: "+shop)
        for key, pin in part.items():
            b = inputs[shop][key]
            need(len(b)==pin["size"] and checksum(b)==pin["sha256"] and gitblob(b)==pin["oid"],
                 "wrong source bytes: "+shop+"/"+key)


def tri_mesh(b):
    magic, version, size, n, tag = struct.unpack_from("<4sIII4s", b)
    need((magic,version,size,tag)==(b"glTF",2,len(b),b"JSON") and n%4==0,"GLB header")
    j = parse(b[20:20+n])
    count, tag = struct.unpack_from("<I4s", b,20+n)
    bin = b[28+n:]
    need(tag==b"BIN\0" and count==len(bin) and j["buffers"]==[{"byteLength":count}], "GLB BIN")
    need(j["scene"]==0 and j["scenes"]==[{"nodes":[0]}] and len(j["nodes"])==len(j["meshes"])==1
         and j["nodes"][0]["mesh"]==0 and set(j["nodes"][0])=={"mesh","name"}, "non-local geometry")
    p, = j["meshes"][0]["primitives"]
    need(p["mode"]==4 and not ({"animations","skins","images","textures"}&set(j)), "not static asset")
    def unpack(accessor, comp, typ, fmt):
        a = j["accessors"][accessor]
        v = j["bufferViews"][a["bufferView"]]
        need(a["type"]==typ and a["componentType"]==comp and v["buffer"]==0 and "sparse" not in a,
             "unsupported accessor")
        width = struct.calcsize(fmt)
        stride = v.get("byteStride",width)
        start = v["byteOffset"]+a.get("byteOffset",0)
        end = start+stride*(a["count"]-1)+width
        need(0<a["count"]<=65536 and stride>=width
             and 0 <= start < end <=v["byteOffset"]+v["byteLength"]<=len(bin),"accessor extent")
        return [struct.unpack_from(fmt,bin,start+i*stride) for i in range(a["count"])]
    xyz = unpack(p["attributes"]["POSITION"],5126,"VEC3","<3f")
    ids = [i for i, in unpack(p["indices"],5123,"SCALAR","<H")]
    need(len(ids)%3==0 and set(ids)==set(range(len(xyz)))
         and all(math.isfinite(v) for p in xyz for v in p),"triangle accessor")
    return [tuple(xyz[i] for i in ids[k:k+3]) for k in range(0,len(ids),3)]


def extents(pts):
    return tuple(map(min,zip(*pts))), tuple(map(max,zip(*pts)))


def corners(faces):
    return {tuple(decimal(v) for v in p) for f in faces for p in f}


def rect_box(faces):
    out = corners(faces)
    lo,hi = extents(out)
    need(len(faces)==12 and len(out)==8 and out==set(product(*zip(lo,hi))), "non-box support or leaf")
    for axis,edges in enumerate(zip(lo,hi)):
        for val in edges:
            side = [f for f in faces if all(decimal(p[axis])==val for p in f)]
            need(len(side)==2 and len(corners(side))==4,"box walls or duplicated face")
    return lo,hi


def anchor(record, name):
    out = [b for b in record["collision_boxes"] if b["name"]==name]
    need(len(out)==1,"unexpected support proxy identity")
    return [tuple(decimal(v) for v in out[0][key]) for key in ("min_m","max_m")]


def surfaces(record, faces):
    # Exact authored 4 closed support components; rederive corners/planes, not accessor bounds.
    foundation, floor, landing = [rect_box(faces[i:i+12]) for i in (0,12,24)]
    wedge_tri = faces[36:48]
    wedge = corners(wedge_tri)
    q = [tuple(decimal(v) for v in pt) for pt in record["ramp"]["walkable_quad_m"]]
    lower = [(x, decimal(y-.025),z) for x,y,z in q]
    need(wedge==set(q+lower) and len(wedge)==8,"missing or mismatched wedge surface")
    check_faces = [set(q), set(lower)]
    for i in range(4):
        j=(i+1)%4
        check_faces.append({q[i],q[j],lower[i],lower[j]})
    for f in check_faces:
        pair=[t for t in wedge_tri if corners([t])<=f]
        need(len(pair)==2 and corners(pair)==f,"ramp surface triangulation")
    need(list(foundation)==anchor(record,"foundation") and list(landing)==anchor(record,"approach_landing"),
         "ground proxy drift")
    x0,high,z0=q[0]
    x1,_,toe=q[2]
    need(high==landing[1][1]==floor[1][1]==.12 and z0==landing[1][2]
         and floor[1][2]==landing[0][2]==foundation[1][2] and floor[0][1]<foundation[1][1]<high
         and x0>=landing[0][0] and x1<=landing[1][0] and floor[0][0]<x0<x1<floor[1][0]
         and decimal(toe-z0)==1.6 and decimal(x1-x0)==1.42 and q[2][1]==q[3][1]==0,
         "source surface seam")
    legacy_x,legacy_z=record["approach"]["straight_path_xz_m"][0]
    need(x0<legacy_x<x1 and decimal(legacy_z-toe)==.09, "legacy endpoint or toe changed")
    return dict(foundation=foundation, floor=floor, landing=landing, ramp_points=sorted(wedge),
                ramp_top=q, cap=((floor[0][0],foundation[1][1],floor[0][2]),floor[1]),
                toe=toe, crest=z0, interior_seam=floor[1][2],
                deficit_m=decimal(high-foundation[1][1]), outside_legacy_endpoint_m=decimal(legacy_z-toe))


def pair(shop, data):
    door = parse(data["door"])
    canopy = parse(data["canopy"])
    need(door["installation"]["dynamic_door"] is False and
         door["installation"]["use_collision_for_near_and_far"]=="same split proxy set" and
         door["door"]["yaw_range_degrees_y"]==[-90.0,0.0] and door["door"]["open_pose_degrees_y"]==-90.0,
         "door or LOD contract")
    need(door["door"]["leaf"]["sha256"]==checksum(data["leaf"]), "leaf pair")
    fixes = {"general":20, "grocery":19}
    boxes = door["collision_boxes"]
    need(len(boxes)==len({b["name"] for b in boxes})==fixes[shop] and
         len(door["door"]["leaf"]["local_boxes_m"])==6, "base collider inventory")
    if shop=="general":
        req = canopy["required_door_pair"]
        need(req["commit"]==PINS[shop]["door"]["commit"] and canopy["base_shop"]["commit"]==PINS[shop]["near"]["commit"],
             "general canopy lineage")
        for lod in ("near","far"):
            name = Path(PINS[shop][lod]["file"]).name
            need(door["stock_inputs"]["sha256"][name]==canopy["base_shop"]["sha256"][name]==checksum(data[lod]),
                 "general shell pair")
    else:
        req = canopy["required_grocery_door_package"]
        need(PINS[shop]["door"]["commit"]==req["commit"],"grocery canopy lineage")
        for lod in ("near","far"):
            name = Path(PINS[shop][lod]["file"]).name
            need(door["shells"][lod]["sha256"]==req["sha256"][name]==checksum(data[lod]),"grocery shell pair")
    for key in ("leaf","door"):
        name = Path(PINS[shop][key]["file"]).name
        need(req["sha256"][name]==checksum(data[key]),"canopy/member pair")
    cfg=canopy["integration"]
    shape=canopy["shape"]
    need(cfg["keep_two_lods_shared"] is cfg["no_lod_switch_instantiation"] is True
         and shape["local_transform"]=={"origin_m":[0,0,0],"scale":[1,1,1],"yaw_degrees":0}
         and shape["shape_count"]==1 and len(set(map(tuple,shape["points_m"])))==8,
         "shared canopy collider")
    shell = {k:tri_mesh(data[k]) for k in ("near","far")}
    geom = {k:surfaces(door,v) for k,v in shell.items()}
    need(geom["near"]==geom["far"],"LOD support geometry mismatch")
    leaf = tri_mesh(data["leaf"])
    need(len(leaf)==72,"moving leaf budget")
    local=[]
    for i,b in enumerate(door["door"]["leaf"]["local_boxes_m"]):
        a=rect_box(leaf[12*i:12*i+12])
        ref=tuple(tuple(decimal(v) for v in b[t]) for t in ("min_m","max_m"))
        need(a==ref,"leaf visual and six proxies disagree")
        local.append(a)
    return door, canopy, shell, geom["near"], local


def subtract(a,b):
    return tuple(x-y for x,y in zip(a,b))


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def interp(a,b,t):
    return tuple(x+(y-x)*t for x,y in zip(a,b))


def xz(p):
    return p[0],p[2]


def clip_y(poly, plane, high):
    out = []
    for a,b in zip(poly,poly[1:]+poly[:1]):
        ok=(a[1]>=plane) if high else (a[1]<=plane)
        end=(b[1]>=plane) if high else (b[1]<=plane)
        if ok:
            out.append(a)
        if ok!=end:
            out.append(interp(a,b,(plane-a[1])/(b[1]-a[1])))
    return out


def cross2(a,b,c):
    u,v=subtract(b,a),subtract(c,a)
    return u[0]*v[1]-u[1]*v[0]


def point_seg(p,a,b):
    e=subtract(b,a)
    n=dot(e,e)
    t=max(0,min(1,dot(subtract(p,a),e)/n)) if n else 0
    return math.dist(p,interp(a,b,t))


def between(a,b,c,d):
    # AABB test handles disjoint collinear segments and degenerate projected edges.
    if any(max(min(a[k],b[k]),min(c[k],d[k]))>min(max(a[k],b[k]),max(c[k],d[k]))+1e-10 for k in (0,1)):
        return False
    u,v=cross2(a,b,c),cross2(a,b,d)
    w,x=cross2(c,d,a),cross2(c,d,b)
    return min(u,v)<=1e-10 and max(u,v)>=-1e-10 and min(w,x)<=1e-10 and max(w,x)>=-1e-10


def segment_poly(a,b,poly):
    edges=list(zip(poly,poly[1:]+poly[:1]))
    area=sum(x[0]*y[1]-x[1]*y[0] for x,y in edges)
    if abs(area)>1e-10:
        for c in (a,b):
            if all(cross2(p,q,c)*math.copysign(1,area)>=-1e-10 for p,q in edges):
                return 0.
    if any(between(a,b,p,q) for p,q in edges):
        return 0.
    return min(min(point_seg(p,a,b),point_seg(q,a,b),point_seg(a,p,q),point_seg(b,p,q)) for p,q in edges)


def waypoints(record,support):
    x,_,z=record["door"]["opening_center_m"]
    toe,crest=support["toe"],support["crest"]
    return [(decimal(x+dx),decimal(dz)) for dx,dz in [
        (-.33,toe-.33),(-.34,toe-.70),(-.22,crest+.15),(-.16,crest-.15),
        (-.16,z+.42),(-.16,z-.42),(-.29,.68),(-.17,.24),
        (+.28,.19),(+.30,.62),(+.16,z-.40),(+.16,z+.40),
        (+.16,crest-.13),(+.22,crest+.15),(+.34,toe-.70),(+.33,toe-.33)]]


def spans(path,support):
    toe,crest=support["toe"],support["crest"]
    seam=support["interior_seam"]
    ramp=support["ramp_top"]
    floor=support["floor"]
    need(all(ramp[0][0]+RADIUS+EPS <= x <= ramp[1][0]-RADIUS-EPS
             and floor[0][2]+RADIUS+EPS <= z <= toe-RADIUS-EPS for x,z in path),
         "unsupported swept footprint at toe/edge")
    def height(z):
        return .12 if z<=crest else .12*(toe-z)/(toe-crest)
    cells=[]
    for a,b in zip(path,path[1:]):
        cuts=[0,1]
        if a[1]!=b[1]:
            cuts.extend((z-a[1])/(b[1]-a[1]) for z in (crest,seam) if min(a[1],b[1])<z<max(a[1],b[1]))
        pts=[interp(a,b,t) for t in sorted(cuts)]
        for p,q in zip(pts,pts[1:]):
            hp,hq=height(p[1]),height(q[1])
            cells.append((p,q,min(hp,hq),max(hp,hq)+HEIGHT))
    return cells


def world_box(b):
    lo,hi=b
    return ([(lo[0],lo[2]),(hi[0],lo[2]),(hi[0],hi[2]),(lo[0],hi[2])],lo[1],hi[1])


def turn_boxes(local,hinge,yaw):
    a=math.radians(-yaw)
    co,si=math.cos(a),math.sin(a)
    out=[]
    for b in local:
        path,y,z=world_box(b)
        out.append(([(hinge[0]+u*co-v*si,hinge[2]+u*si+v*co) for u,v in path],y+hinge[1],z+hinge[1]))
    return out


def shapes(record, canopy, leaf, yaw):
    out=[(b["name"],world_box((b["min_m"],b["max_m"]))) for b in record["collision_boxes"]
         if b["name"] not in {"foundation","approach_landing"}]
    out.append(("paired_canopy",world_box(extents(canopy["shape"]["points_m"]))))
    out.extend(("leaf_"+b["name"],q)
               for b,q in zip(record["door"]["leaf"]["local_boxes_m"],
                              turn_boxes(leaf,record["door"]["hinge_when_closed_m"],yaw)))
    return out


def prism_gaps(cells, faces, boxes):
    results={}
    for mode in ("rendered_shell_only","fixed_without_leaf","rendered_geometry","shared_collision"):
        if mode=="rendered_shell_only" and not faces:
            continue
        best=(float("inf"),None,None)
        proxy = {
            "rendered_shell_only":[],
            "fixed_without_leaf":[(n,b) for n,b in boxes if not n.startswith("leaf_")],
            "rendered_geometry":[(n,b) for n,b in boxes if n.startswith("leaf_")],
            "shared_collision":boxes,
        }[mode]
        for i,(a,b,low,high) in enumerate(cells):
            for name,(g,y0,y1) in proxy:
                if y1<=low+EPS or y0>high+EPS:
                    continue
                dist=segment_poly(a,b,g)
                if dist<best[0]:
                    best=dist,i,name
            if mode in ("shared_collision","fixed_without_leaf"):
                continue
            for j,t in enumerate(faces):
                # Bounded prefilter; can only eliminate faces farther than our current smallest distance.
                lo,hi=extents(t)
                sx,sz=min(a[0],b[0]),min(a[1],b[1])
                tx,tz=max(a[0],b[0]),max(a[1],b[1])
                lower=max(0,lo[0]-tx,sx-hi[0],lo[2]-tz,sz-hi[2])
                if lower>=best[0] or hi[1]<=low+EPS or lo[1]>high+EPS:
                    continue
                clipped=clip_y(clip_y(list(t),low+EPS,True),high+EPS,False)
                if clipped:
                    dist=segment_poly(a,b,list(map(xz,clipped)))
                    if dist<best[0]:
                        best=dist,i,"shell_triangle_"+str(j+48)
        need(math.isfinite(best[0]),"unusable collision model")
        results[mode]={"reserve_m":decimal(best[0]-RADIUS), "subspan":best[1],"limiter":best[2]}
    return results


def x_cut(tri,x):
    pts=[]
    for p,q in zip(tri,tri[1:]+tri[:1]):
        if abs(p[0]-x)<=EPS:
            pts.append(p[2])
        if (p[0]-x)*(q[0]-x)<0:
            pts.append(interp(p,q,(x-p[0])/(q[0]-p[0]))[2])
    return [min(pts),max(pts)] if len(pts)>1 else None


def coverage(mesh,x,z0,z1):
    out=[]
    for t in mesh:
        if min(p[0] for p in t)-EPS>x or max(p[0] for p in t)+EPS<x or max(p[1] for p in t)<2.12:
            continue
        line = x_cut(clip_y(list(t),2.12,True),x)
        if line:
            a,b=max(z0,line[0]),min(z1,line[1])
            if b>a+EPS:
                out.append([a,b])
    merged=[]
    for a,b in sorted(out):
        if merged and a<=merged[-1][1]+EPS:
            merged[-1][1]=max(merged[-1][1],b)
        else:
            merged.append([a,b])
    return [[decimal(a),decimal(b)] for a,b in merged]


def rain_check(record,support,shell,canopy):
    x,_,z=record["door"]["opening_center_m"]
    # Foot-print lanes, not a general rain/physics or weather test. Both shells actual.
    shape = extents(canopy["shape"]["points_m"])
    edge=decimal(shape[1][2])
    out={}
    for k,mesh in shell.items():
        out[k]=[coverage(mesh,decimal(x+dx),z,support["toe"]) for dx in (-.63,-.33,0,.33,.63)]
        need(all(m==[[decimal(z),edge]] for m in out[k]),"unproven ray coverage seam")
    need(out["far"]==out["near"] and edge+RADIUS<support["crest"],"unexpected rain edge span")
    return dict(
        fixed_sky_ray_min_y_m=2.12,
        ray_offsets_x_m=[-.63,-.33,0,.33,.63],
        continuous_vertical_occlusion_through_z_m=[decimal(z),edge],
        open_sky_center_after_z_m=edge,
        partial_disk_band_z_m=[decimal(edge-RADIUS),decimal(edge+RADIUS)],
        canopy_starts_before_landing_ends_m=decimal(support["crest"]-edge),
        toe_open_sky=True,wind_or_wet_slip_verified=False,
        scope="fixture rays; actual native rain audio, particle portal and friction remain unverified")


def support_diagnosis(record,support):
    x,_,front=record["door"]["opening_center_m"]
    crest,seam,toe=(support[k] for k in ("crest","interior_seam","toe"))
    hull=support["ramp_top"]
    probes= [
        ("inside_matched_floor",x,front-.25),
        ("just_inside_floor_landing_seam",x,seam-.01),
        ("just_outside_floor_landing_seam",x,seam+.01),
        ("just_inside_ramp_crest",x,crest-.01),
        ("just_outside_ramp_crest",x,crest+.01),
        ("ramp_center_off_axis",x+.33,(crest+toe)/2),
        ("just_before_ramp_toe",x-.33,toe-.01),
        ("old_unsupported_endpoint",x,toe+.09),
    ]
    def flat(box,p,z):
        lo,hi=box
        return hi[1] if lo[0]-EPS<=p<=hi[0]+EPS and lo[2]-EPS<=z<=hi[2]+EPS else None
    out={}
    for name,p,z in probes:
        original=[y for y in map(lambda b:flat(b,p,z), (support["foundation"],support["landing"])) if y is not None]
        add=flat(support["cap"],p,z)
        if hull[0][0]<=p<=hull[1][0] and crest<=z<=toe:
            add = .12*(toe-z)/(toe-crest)
        new=original+([add] if add is not None else [])
        out[name]={"xz_m":[decimal(p),decimal(z)],"fixed_proxy_top_before_m":decimal(max(original)) if original else None,
                   "proposed_source_support_top_m":decimal(max(new)) if new else None}
    a,b,c,d,e,f,g,h=out.values()
    need(a["fixed_proxy_top_before_m"]==b["fixed_proxy_top_before_m"]==.116
         and all(r["proposed_source_support_top_m"]==.12 for r in (a,b,c,d))
         and all(r["fixed_proxy_top_before_m"] is None for r in (e,f,g,h))
         and [r["proposed_source_support_top_m"] for r in (e,f,g,h)]==[.11925,.06,.00075,None],
         "stock mismatch or proposed support regression")
    return out


def recipe(shop,record,canopy,support):
    r=PINS[shop]
    g=record["collision_boxes"]
    return {
        "shop":shop, "models":{key:r[key]["oid"] for key in ("near","far","leaf")},
        "door_config":r["door"]["oid"],"canopy_config":r["canopy"]["oid"],
        "unchanged_base_proxy_count":len(g), "shared_canopy":canopy["shape"]["name"],
        "unchanged_yaw_stop_degrees":-90.0, "leaf_hinge_m":record["door"]["hinge_when_closed_m"],
        "moving_shape_count":6,
        "static_shape_count_after_including_canopy_and_support":len(g)+3,
        "one_static_set_across_visual_lods":True,
        "all_colliders_use_same_rigid_shell_transform":True,
        "mirroring_allowed":False, "scaling_allowed":False,
        "support_additions":[
            {"name":"indoor-floor-cap-v1","shape":"box", "minimum_m":support["cap"][0],"maximum_m":support["cap"][1]},
            {"name":"exact-approach-wedge-v1","shape":"convex_hull","points_m":support["ramp_points"]},
        ],
        "native_gate":"No deployment or terrain support result. Validate seams and actual capsule at one exact J1 runtime SHA.",
        "original_approach_endpoint":"outside modeled support; require actual terrain fit or defer",
        "preserve/keep_once":"Do not retain a second autogenerated ramp/floor equivalent or add a shell collider."
    }


def run(inputs,player):
    exact(inputs)
    need(gitblob(player)==MOTION["oid"] and checksum(player)==MOTION["sha256"],"wrong historical capsule reference")
    lines = {s.strip() for s in player.decode("utf8").splitlines()}
    need({f"var _standing_height := {HEIGHT}",f"capsule.radius = {RADIUS}",
          "capsule.height = _standing_height"} <= lines,"historical capsule definition changed")
    out={}
    for shop in PINS:
        rec,can,shell,support,leaf=pair(shop,inputs[shop])
        path=waypoints(rec,support)
        cells=spans(path,support)
        open_boxes=shapes(rec,can,leaf,-90)
        offsets={}
        for lod,mesh in shell.items():
            f=prism_gaps(cells,mesh[48:],open_boxes)
            back=prism_gaps(spans(list(reversed(path)),support),mesh[48:],open_boxes)
            need(min(v["reserve_m"] for v in f.values())>=MIN_ROUTE_RESERVE and
                 all(f[k]["reserve_m"]==back[k]["reserve_m"] for k in f),
                 "walking route refused: "+shop+"/"+lod)
            offsets[lod]=f
        need(offsets["near"]["shared_collision"]==offsets["far"]["shared_collision"],"LOD proxies diverge")
        closed=prism_gaps(cells,[],shapes(rec,can,leaf,0))["shared_collision"]
        need(closed["reserve_m"] < 0 and closed["limiter"].startswith("leaf_"), "closed traversal not refused")
        x,_,z=rec["door"]["opening_center_m"]
        position=(decimal(x-.16),decimal(z+.28))
        traveler=[(position,position,.12,.12+HEIGHT)]
        peek=prism_gaps(traveler,[],shapes(rec,can,leaf,-45))["shared_collision"]
        safe=prism_gaps(traveler,[],open_boxes)["shared_collision"]
        need(peek["reserve_m"]<0 and peek["limiter"].startswith("leaf_") and safe["reserve_m"]>0,
             "no demonstrated moving leaf hazard")
        lower_leaf=min(b[0][1] for b in leaf)+rec["door"]["hinge_when_closed_m"][1]
        hx,_,hz=rec["door"]["hinge_when_closed_m"]
        max_z=hz+max(math.hypot(p[0],p[2]) for b in leaf for p in product(*zip(*b)))
        need(lower_leaf-support["cap"][1][1]>.00799 and support["crest"]-max_z>.69,
             "new source support could reach the moving leaf")
        support["cap_to_leaf_min_vertical_m"]=decimal(lower_leaf-support["cap"][1][1])
        support["wedge_to_sweep_min_separating_z_m"]=decimal(support["crest"]-max_z)
        out[shop]={"support":support,"sampled_proxy_vs_rendered_support":support_diagnosis(rec,support),"off_axis_path_xz_m":path,
                   "route_subspans":len(cells),"near_far_pass_margins":offsets,
                   "smallest_required_margin_m":MIN_ROUTE_RESERVE,"modeled_capsule_radius_m":RADIUS,
                   "modeled_capsule_height_m":HEIGHT,
                   "movement_control":{"x_z_m":position,"clear_when_fully_open":safe,
                                       "obstructed_at_minus_45_degrees":peek,"closed":closed},
                   "rain_overlay":rain_check(rec,support,shell,can),
                   "paired_proposal":recipe(shop,rec,can,support)}
    return {"schema":"orom.lr097.shop-edge-source/1","owner_cut":CUT,
            "scope":"two existing unscaled shop pairs, static edit proposal only",
            "native_ready":False,"siting_authorized":False,"apk_authorized":False,"physical_A35":"unverified",
            "paired_gate":"source-only; defer if support/leaf/LOD pair unknown; no closed-door or mid-swing passage",
            "historical_capsule_input":MOTION,"inputs":PINS, "shops":out}


def compare(a,b):
    need(data_output(a)==data_output(b),"incomplete or incompatible support/door/LOD handoff")


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--assets",type=Path,required=True,help="immutable LR-087 kit directory")
    p.add_argument("--player-file",type=Path,required=True,help="exact historical motion source (read-only)")
    p.add_argument("--compare",type=Path,help="require exact source contract")
    p.add_argument("--emit-contract",action="store_true",help="print independently derived full contract")
    p.add_argument("--native",action="store_true",help="fail closed: this package is asset-only")
    a=p.parse_args()
    try:
        out=run(read_inputs(a.assets),raw(a.player_file))
        compare(out,parse(raw(HERE/"shop-edge-contract.json")))
        if a.compare:
            compare(out,parse(raw(a.compare)))
        sys.stdout.buffer.write(data_output(out if a.emit_contract else {
            "scope":"static source", "paired_source_verified":True,
            "shops": {k:v["paired_proposal"]["static_shape_count_after_including_canopy_and_support"]
                      for k,v in out["shops"].items()},
            "native_ready":False,"physical_A35":"unverified","apk_authorized":False
        }))
        return 2 if a.native else 0
    except (ValueError, OSError, TypeError, KeyError, IndexError, struct.error) as e:
        print("SHOP_SOURCE_REFUSED:",e,file=sys.stderr)
        return 1


if __name__=="__main__":
    raise SystemExit(main())
