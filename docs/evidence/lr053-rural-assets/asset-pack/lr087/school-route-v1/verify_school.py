#!/usr/bin/env python3
"""LR-093 source-space school route proof and minimal desk-proxy update."""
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

HERE=Path(__file__).resolve().parent
PIN="fa4ccb34e8e3119e671ca9023009a531e2d39a64"
GIT={
    "school.json":"6f5b9929eb5d72430d1167d545be3db59eec8bc0",
    "school_near.glb":"8ea41a9bb540c19d8aacbf9667d4f1a3dee9b7c0",
    "school_far.glb":"060456e5fd5c5073d6f56d264d6403ca58c0c6d0",
    "game/player.gd":"2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
    "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338",
}
FURNITURE={"west_desks_inner":-1.47,"west_desks_outer":-3.44,
           "east_desks_inner":1.47,"east_desks_outer":3.44}
RADIUS=0.29
BODY=1.74
EPS=5e-7
GUARD=0.0001
DATA="school-proxies-v2.json"
RECEIPT="route-evidence.json"


def require(test,message):
    if not test:
        raise ValueError(message)


def encoded(value):
    return (json.dumps(value,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False)+"\n").encode()


def git_blob(data):
    return sha1(f"blob {len(data)}\0".encode()+data).hexdigest()


def source(root, motion):
    files={path:((motion if path in ("game/player.gd","project.godot") else root)/path).read_bytes() for path in GIT}
    require({k:git_blob(d) for k,d in files.items()}==GIT,"source GLB/contract or movement Git blob changed")
    return files


def difference(a,b): return tuple(x-y for x,y in zip(a,b))
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])


def decode(blob):
    stamp,version,n,length,kind=struct.unpack_from("<4sIII4s",blob)
    require((stamp,version,n,kind)==(b"glTF",2,len(blob),b"JSON"),"GLB")
    doc=json.loads(blob[20:20+length])
    binary_len,kind=struct.unpack_from("<I4s",blob,20+length)
    bin=memoryview(blob)[28+length:]
    require(kind==b"BIN\0" and len(bin)==binary_len and
            doc["buffers"]==[{"byteLength":len(bin)}],"GLB binary")
    require(len(doc["materials"])==1 and not ({"skins","images","textures","animations"} & doc.keys()),
            "unexpected resources")
    nodes=doc["nodes"]
    require(doc["scenes"]==[{"nodes":list(range(len(nodes)))}] and
            all(set(n)=={"name","mesh","translation"} for n in nodes),"GLB transforms")

    def array(i,fmt,kind,component):
        p=doc["accessors"][i]
        b=doc["bufferViews"][p["bufferView"]]
        size=struct.calcsize(fmt)
        o=b["byteOffset"]+p.get("byteOffset",0); stride=b.get("byteStride",size)
        require(p["type"]==kind and p["componentType"]==component and b["buffer"]==0 and
                o+(p["count"]-1)*stride+size<=b["byteOffset"]+b["byteLength"]<=len(bin),"accessor")
        return [struct.unpack_from(fmt,bin,o+stride*j) for j in range(p["count"])]

    faces={}; total=0
    for node in nodes:
        (p,)=doc["meshes"][node["mesh"]]["primitives"]
        require(p.get("mode",4)==4 and p["material"]==0,"triangle primitive")
        verts=array(p["attributes"]["POSITION"],"<3f","VEC3",5126)
        normal=array(p["attributes"]["NORMAL"],"<3f","VEC3",5126)
        indices=[k for (k,) in array(p["indices"],"<H","SCALAR",5123)]
        require(len(verts)==len(normal) and max(indices)<len(verts) and len(indices)%3==0,"face indices")
        absolute=[tuple(c+t for c,t in zip(q,node["translation"])) for q in verts]
        require(all(math.isfinite(v) for q in absolute for v in q),"non-finite vertex")
        tris=[]
        for i in range(0,len(indices),3):
            a,b,c=ix=indices[i:i+3]
            x,y,z=absolute[a],absolute[b],absolute[c]
            area=cross(difference(y,x),difference(z,x))
            require(math.hypot(*area)>1e-8 and all(dot(area,normal[j])>0 for j in ix),"winding")
            tris.append([x,y,z])
        faces[node["name"]]=tris
        total+=len(absolute)
    return {"faces":faces,"vertices":total,"nodes":{n["name"]:n["translation"] for n in nodes}}


def bounds(points):
    xyz=tuple(zip(*points))
    return tuple(map(min,xyz)),tuple(map(max,xyz))


def proxy(x):
    lo=tuple(c-s/2 for c,s in zip(x["center_m"],x["size_m"]))
    hi=tuple(c+s/2 for c,s in zip(x["center_m"],x["size_m"]))
    return x["name"],lo,hi


def xyz_range(b):
    lo,hi=b
    return tuple(zip(lo,hi))


def separation(a,b):
    return max(a[0]-b[1],b[0]-a[1],0)


def route_segment(start,end,obstacles,radius,h=BODY):
    require(start[0]==end[0] or start[1]==end[1],"Expected axis-aligned sweep segment")
    x,z=(tuple(sorted(t)) for t in zip(start,end))
    distances=[]
    for name,lo,hi in obstacles:
        if lo[1]>=h+.002 or hi[1]<=.002:
            continue
        margin=math.hypot(separation(x,(lo[0],hi[0])),separation(z,(lo[2],hi[2])))-radius
        distances.append((margin,name))
    return min(distances,default=(100.,"none"))


def require_route(points,obstacles,radius,guard):
    checks=[route_segment(a,b,obstacles,radius) for a,b in zip(points,points[1:])]
    require(min(x[0] for x in checks)>guard, "route clearance refused")
    return {"segments":len(checks),"minimum_margin_m":round(min(x[0] for x in checks),7),
            "limiting_geometry":min(checks)[1]}


def collared_faces(geometry, x,z,y,w,d):
    xl,xh=x-w/2,x+w/2
    zl,zh=z-d/2,z+d/2
    corners={(round(a,6),round(y,6),round(b,6)) for a,b in product((xl,xh),(zl,zh))}
    pairs=[]
    for face in geometry:
        pts={tuple(round(v,6) for v in p) for p in face}
        if pts<=corners:
            pairs.append((pts,face))
    require(len(pairs)==2 and pairs[0][0]|pairs[1][0]==corners and len(pairs[0][0]&pairs[1][0])==2,
            "missing support/furniture quad")
    require(all(cross(difference(t[1],t[0]),difference(t[2],t[0]))[1]>1e-7 for _,t in pairs),
            "lower-facing geometry used as support")
    return (xl,xh),(zl,zh)


def witness_support(path,geometry,floor,radius):
    deck=collared_faces(geometry,0,0,0,11.16,8.66)
    classroom=collared_faces(geometry,0,-.9,.001,10.3,6.4)
    support=[]
    for a,b in zip(path,path[1:]):
        xr,zr=(tuple(sorted(t)) for t in zip(a,b))
        for (l,h), interval in zip(deck,(xr,zr)):
            support.append(min(interval[0]-radius-l,h-interval[1]-radius))
    require(min(support)>.008,"route disk leaves actual deck")
    require(floor[0]=="floor" and abs(floor[2][1])<EPS and
            floor[1][0]<=deck[0][0] and floor[1][2]<=deck[1][0] and
            floor[2][0]>=deck[0][1] and floor[2][2]>=deck[1][1],"flat walkable foundation")
    return {"deck_lateral_edge_reserve_m":round(min(support),7),
            "classroom_finish_rise_m":.001,
            "base_phys_top_m":0.0,
            "approach_connection_z_m":4.35,
            "unproven_external_approach":"site/terrain y=0 at +4.35; 20 mm past visible deck edge"}


def loads_swept_furniture(geometry,rows,change):
    # Every one of the 12 desktops and 12 benches is found in actual GLB
    # triangles, then check the whole corresponding furniture group.
    records={}
    for name,x in FURNITURE.items():
        for z in (-1.54,0,1.54):
            collared_faces(geometry,x,z,.748,1.31,.495)
            collared_faces(geometry,x,z+.585,.447,1.21,.30)
        at=next(i for i,t in enumerate(rows) if t["name"]==name)
        old=rows[at]
        _n,lo,hi=proxy(old)
        need_z=(-1.7875,2.275)
        chosen=[]
        for triangle in geometry:
            a,b=bounds(triangle)
            if (a[0]>=x-.655-EPS and b[0]<=x+.655+EPS and a[1]>=-EPS and b[1]<=.808+EPS and
                a[2]>=need_z[0]-EPS and b[2]<=need_z[1]+EPS):
                chosen.extend(triangle)
        require(len(chosen)//3==276,"desk group face count")
        actual=bounds(chosen)
        require(abs(actual[0][2]-need_z[0])<EPS and abs(actual[1][2]-need_z[1])<EPS,
                "Unexpected desk extent")
        require(all(actual[0][d]>=lo[d]-EPS and actual[1][d]<=hi[d]+EPS for d in (0,1)),
                "Unexpected X/Y proxy deficit")
        require(.00249<lo[2]-actual[0][2]<.00251,"Stock negative-Z deficit not present")
        target=(round(need_z[0]-GUARD,6),round(need_z[1]+GUARD,6))
        changed=deepcopy(old)
        changed["center_m"][2]=round(sum(target)/2,6)
        changed["size_m"][2]=round(target[1]-target[0],6)
        change[at]=changed
        _n,ol,oh=proxy(changed)
        require(ol[2]+EPS<actual[0][2]<actual[1][2]<oh[2]-EPS,"Corrected Z guard")
        records[name]={"triangles":len(chosen)//3,"stock_min_z_m":round(lo[2],6),
                       "mesh_z_interval_m":[round(actual[i][2],6) for i in (0,1)],
                       "replacement_z_interval_m":target}
    return records


def ray(origin,d,tri):
    a,b,c=tri
    e1,e2=difference(b,a),difference(c,a)
    s=cross(d,e2)
    det=dot(e1,s)
    if abs(det)<1e-11:
        return False
    q=difference(origin,a); t=cross(q,e1)
    u,v=dot(q,s)/det,dot(d,t)/det
    f=dot(e2,t)/det
    return min(u,v,1-u-v,f,1-f)>-EPS


def aperture(geometry):
    for x,y in product((-.65,0,.65),(.40,1.40,2.14)):
        require(not any(ray((x,y,3.20),(0,0,-1.0),face) for face in geometry),"visible opening blocked")
    return 9


def closed_overhead(geometry,lo,hi):
    vertices=set(product(*zip(lo,hi)))
    boundary=[tuple(tuple(round(x,6) for x in p) for p in triangle) for triangle in geometry]
    boundary=[t for t in boundary if set(t)<=vertices]
    require(len(boundary)==12,"missing twelve-triangle overhead box")
    oriented=Counter((a,b) for t in boundary for a,b in zip(t,t[1:]+t[:1]))
    require(len(oriented)==36 and set(oriented.values())=={1} and
            all((b,a) in oriented for a,b in oriented),"overhead has an open edge")
    for axis in range(3):
        for end,expected in zip((lo[axis],hi[axis]),(-1,1)):
            surface=[(a,b,c) for a,b,c in boundary if a[axis]==b[axis]==c[axis]==end]
            require(len(surface)==2 and all(cross(difference(b,a),difference(c,a))[axis]*expected>EPS
                                          for a,b,c in surface),"hollow or inverted overhead surface")


def jump_endpoint(p,obstacles,radius=RADIUS):
    hit=[]
    for name,lo,hi in obstacles:
        if lo[1]<=BODY+.002:
            continue
        d=math.hypot(separation((p[0],p[0]),(lo[0],hi[0])),
                     separation((p[1],p[1]),(lo[2],hi[2])))
        if d<radius:
            hit.append((lo[1]+radius-math.sqrt(radius*radius-d*d),name))
    return min(hit,default=(math.inf,"none"))


def motion(source_text,config):
    txt=source_text.decode()
    p=re.search(r"capsule\.radius = ([0-9.]+)",txt); q=re.search(r"_standing_height := ([0-9.]+)",txt)
    v=re.search(r"const JUMP_SPEED := ([0-9.]+)",txt); g=re.search(r"const GRAVITY := ([0-9.]+)",txt)
    hz=re.search(r"common/physics_ticks_per_second=([0-9]+)",config.decode())
    require(p and q and v and g and hz and float(p[1])==RADIUS and float(q[1])==BODY
            and "collision_shape.position.y = _standing_height * 0.5" in txt,
            "player shape/foot origin changed")
    return float(v[1]),float(g[1]),int(hz[1])


def flight(v,g,hz):
    curve=[BODY]
    for instant in range(hz):
        curve.append(curve[-1]+(v-g*instant/hz)/hz)
    return curve


def match_contract(candidate,corrected):
    require(candidate == corrected,"key/placement/desk/LOD policy drift")


def prove(stockdir,motionroot):
    raw=source(stockdir,motionroot)
    old=json.loads(raw["school.json"])
    files={name:raw[f"school_{name}.glb"] for name in ("near","far")}
    lod={name:decode(data) for name,data in files.items()}
    flats={k:[t for group in v["faces"].values() for t in group] for k,v in lod.items()}
    parts={k:{name:len(ts) for name,ts in v["faces"].items()} for k,v in lod.items()}
    require(parts=={"near":{"School_Pavilion":4090,"School_Door_L":48,"School_Door_R":48},
                    "far":{"School_Pavilion":588}},"door/tree structure")
    for name,pairs in lod.items():
        m=old["tiers"][name]
        require(sha256(files[name]).hexdigest()==m["sha256"] and
                sum(parts[name].values())==m["triangles"] and pairs["vertices"]==m["vertices"] and
                len(parts[name])==m["primitives"],"signed budget")
    require(lod["near"]["nodes"]["School_Door_L"]==old["static_open_leaf_hinges_m"][0] and
            lod["near"]["nodes"]["School_Door_R"]==old["static_open_leaf_hinges_m"][1],
            "unexpected parked leaf transforms")
    expected=deepcopy(old)
    corrections=loads_swept_furniture(lod["near"]["faces"]["School_Pavilion"],
                                      old["proxies"],expected["proxies"])
    require([a["name"] for a,b in zip(old["proxies"],expected["proxies"]) if a!=b]==list(FURNITURE),
            "modified non-desk proxy")
    expected["replacement_contract"]={
        "schema":"orom.lr093.school-swept-route/1","operation":"replace school.json once; no duplicate shapes",
        "source_commit":PIN,"preserve":"exact near/far GLBs and 19 other fixed/parked/support proxies",
        "mode":"parked leaves only; no animator or moving-leaf proof",
        "far_policy":"Only exterior, unoccupied, confidently occluded classroom and parked leaves in every view, with no approach. Any uncertainty or upcoming exposure forces near. If required near is absent, defer placement. Collision unchanged by visual LOD.",
        "trial_lod_thresholds":"far below 100 px, restore near above 130 px; no device-performance claim",
        "entry_preflight":"Static swept proof from +4.03 m, stable local pad and broad phase only; native terrain connection at +4.35 m, controller/jump/cameras/NPC/LOD remain J1 gates.",
    }
    # The upright capsule is included inside this larger flat-deck cylinder.
    # x ±0.48 shifted paths plus radius .29 lie inside a .77 m swept disk.
    along=[(0.,4.03),(0.,2.55),(0.,.245),(0.,-2.78)]
    turn=[(0.,-2.78),(.28,-2.78),(.28,-3.08),(-.28,-3.08),(-.28,-2.48),
          (.28,-2.48),(.28,-2.78),(0.,-2.78)]
    path=along+turn[1:]+along[-2::-1]
    obstacles={k:[(name+"_triangle_"+str(i),*bounds(t)) for name,ts in v["faces"].items()
                  for i,t in enumerate(ts)] for k,v in lod.items()}
    boxes=[proxy(q) for q in expected["proxies"]]
    orig=[proxy(q) for q in old["proxies"]]
    records={}
    for name in lod:
        report={}
        report["actual_full_path"]=require_route(path,obstacles[name],RADIUS,.04)
        report["actual_axis_with_shift_allowance"]=require_route(along,obstacles[name],.77,.035)
        report["center_support"]=witness_support(path,flats[name],boxes[0],RADIUS)
        report["aperture_ray_passes"]=aperture(flats[name])
        records[name]=report
    records["fixed_proxy"]={"full_path":require_route(path,boxes,RADIUS,.04),
                            "axis_with_shift_allowance":require_route(along,boxes,.77,.035)}
    require(records["fixed_proxy"]["full_path"]==require_route(path,orig,RADIUS,.04),
            "Desk adjustment harmed the established route")
    for shift in (-.48,.48):
        side=[(x+shift,z) for x,z in along]
        for name in lod:
            require_route(side+side[-2::-1],obstacles[name],RADIUS,.035)
            witness_support(side,flats[name],boxes[0],RADIUS)
    v,g,hz=motion(raw["game/player.gd"],raw["project.godot"])
    rise=flight(v,g,hz)
    for name in lod:
        closed_overhead(flats[name],(-1,2.4,2.4),(1,3.28,2.7))
    closed_overhead(flats["near"],(-1.07,2.3955,2.6575),(1.07,2.5125,2.7825))
    jumps=[]
    for label,z,want_hit in (("supported_gallery",4.03,False),("threshold",2.55,True),
                             ("under_parked_trim",2.73,True),("classroom_aisle",-.5,False)):
        p=(0,z)
        continuous=BODY+v*v/(2*g)
        hd,where=jump_endpoint(p,boxes)
        heads={k:jump_endpoint(p,t) for k,t in obstacles.items()}
        require((hd<continuous)==want_hit and all((b[0]<continuous)==want_hit for b in heads.values()),
                "Overhead behavior differs between proxies and GLBs")
        if want_hit:
            require(where=="lintel" and all(abs(y-hd)<.012 for y,n in heads.values()),"Lintel source/proxy alignment")
        for sc,ob in list(obstacles.items())+[("proxy",boxes)]:
            require_route([p,p],ob,RADIUS,.035)
        first=next((i for i,y in enumerate(rise) if y>=hd),None)
        jumps.append({"station":label,"z_m":z,"proxy_first":where,
            "modeled_hit_tick":first,"proxy_top_contact_m":round(hd,7) if math.isfinite(hd) else None,
            "mesh_top_contact_m":{k:(round(y,7) if math.isfinite(y) else None) for k,(y,_) in heads.items()}})
    neg={}
    def refuses(case,call):
        try:
            call()
        except ValueError:
            neg[case]="rejected"
        else:
            raise ValueError("unexpected acceptance: "+case)
    refuses("negative_stock_desk_contract",lambda:match_contract(old,expected))
    t=deepcopy(expected)
    t["proxies"][next(i for i,p in enumerate(t["proxies"]) if p["name"]=="west_desks_inner")]=old["proxies"][11]
    refuses("old_desk_reintroduced",lambda:match_contract(t,expected))
    b=[("blocked aisle",(-.10,.10,-.7),(.10,.6,.7))]
    refuses("obstructed_aisle",lambda:require_route(path,boxes+b,RADIUS,.04))
    refuses("off_axis_crossing",lambda:require_route([(x+.58,z) for x,z in along],boxes,RADIUS,.04))
    refuses("missing_support_deck",lambda:witness_support(path,[],boxes[0],RADIUS))
    refuses("edge_off_art_support",lambda:witness_support([(0,4.35),(0,4.03)],flats["near"],boxes[0],RADIUS))
    closed=[((-.95,0,2.75),(.95,2.37,2.75),(.95,0,2.75))]
    refuses("closed_visual_portal",lambda:aperture(flats["near"]+closed))
    l=[t for t in boxes if t[0]!="lintel"]
    refuses("missing_threshold_overhead",lambda:require(jump_endpoint((0,2.55),l)[0]<BODY+v*v/(2*g),"missing lintel"))
    return expected,{
        "source_commit":PIN,"source_git_blobs":GIT,"replacement_sha256":sha256(encoded(expected)).hexdigest(),
        "near_far_nodes":parts,"route_and_support":records,
        "swept_center_route_xz_m":path,"shifted_axis_limits_m":[-.48,.48],
        "source_desk_coverage":corrections,
        "modeled_jump":{"continuous_free_top_m":round(BODY+v*v/(2*g),7),
                       "closed_binary_lintel_both_lods":True,"closed_binary_trim_near":True,
                       "discrete_free_top_m":round(max(rise),7),"reference_tick_hz":hz,"witnesses":jumps},
        "negative_controls":neg,"scope":"static source only; no controller, moving door, site, runtime or APK.",
    }


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stock",type=Path,default=HERE.parent/"school")
    p.add_argument("--motion",type=Path,required=True)
    p.add_argument("--emit",type=Path,help="new directory only")
    a=p.parse_args()
    rec,proof=prove(a.stock,a.motion)
    output={DATA:encoded(rec),RECEIPT:encoded(proof)}
    if a.emit:
        require(not a.emit.resolve().is_relative_to(a.stock.resolve()),"Never write to stock")
        a.emit.mkdir(parents=True,exist_ok=False)
        for name,blob in output.items():
            with (a.emit/name).open("xb") as f:
                f.write(blob)
    else:
        for name,blob in output.items():
            require((HERE/name).read_bytes()==blob,"Replay mismatch: "+name)
    print(output[RECEIPT].decode(),end="")


if __name__=="__main__":
    main()
