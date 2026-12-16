#!/usr/bin/env python3
"""Independent LR-093 static school review. Clip exact triangles, not obstacle AABB substitutes."""
import argparse
from collections import Counter
from copy import deepcopy
import hashlib
import itertools as it
import json
import math
from pathlib import Path
import re
import struct

PIN = "fa4ccb34e8e3119e671ca9023009a531e2d39a64"
GIT = {"school.json":"6f5b9929eb5d72430d1167d545be3db59eec8bc0",
       "school_near.glb":"8ea41a9bb540c19d8aacbf9667d4f1a3dee9b7c0",
       "school_far.glb":"060456e5fd5c5073d6f56d264d6403ca58c0c6d0",
       "game/player.gd":"2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
       "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338"}
CANDIDATE = "e91b7d8b540c08f94264d83727897c1b3dea1597bfb1543fd4a26b89caa592ac"
EPS = 1e-7
MID = [(0.,4.03),(0.,2.55),(0.,.245),(0.,-2.78)]
RING = [(0.,-2.78),(.28,-2.78),(.28,-3.08),(-.28,-3.08),(-.28,-2.48),
        (.28,-2.48),(.28,-2.78),(0.,-2.78)]
PATH = MID+RING[1:]+MID[-2::-1]


def demand(ok, reason):
    if not ok:
        raise ValueError(reason)


def pinned(root, name):
    data = (root/name).read_bytes()
    demand(hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest() == GIT[name],
           "immutable input drift: "+name)
    return data


def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def mesh(data):
    require_title,version,n = struct.unpack_from("<4sII",data)
    demand((require_title,version,n)==(b"glTF",2,len(data)), "GLB")
    chunks, i = {}, 12
    while i < len(data):
        length,type_ = struct.unpack_from("<I4s",data,i)
        demand(type_ not in chunks and length%4==0 and i+8+length<=len(data),"GLB chunk")
        chunks[type_] = data[i+8:i+8+length]
        i +=8+length
    d=json.loads(chunks[b"JSON"])
    b=chunks[b"BIN\0"]
    demand(len(chunks)==2 and len(d["buffers"])==1 and "uri" not in d["buffers"][0] and
           d["scenes"][d.get("scene",0)]["nodes"]==list(range(len(d["nodes"]))),"GLB hierarchy")
    def attr(i,fmt,ctype,kind):
        a=d["accessors"][i]; v=d["bufferViews"][a["bufferView"]]
        stride=v.get("byteStride",struct.calcsize(fmt))
        s=v.get("byteOffset",0)+a.get("byteOffset",0)
        demand(a["type"]==kind and a["componentType"]==ctype and v["buffer"]==0
               and "sparse" not in a and s+(a["count"]-1)*stride+struct.calcsize(fmt)
               <=v.get("byteOffset",0)+v["byteLength"]<=len(b),"GLB accessor")
        return [struct.unpack_from(fmt,b,s+stride*j) for j in range(a["count"])]
    result, transforms = {}, {}
    for node in d["nodes"]:
        demand(not (set(node)&{"scale","rotation","matrix","children"}),"GLB altered transform")
        t=node.get("translation",[0,0,0]); transforms[node["name"]]=t
        tris=[]
        for p in d["meshes"][node["mesh"]]["primitives"]:
            demand(p.get("mode",4)==4,"GLB topology")
            xyz=attr(p["attributes"]["POSITION"],"<3f",5126,"VEC3")
            v=[tuple(a+b for a,b in zip(q,t)) for q in xyz]
            ix=[q[0] for q in attr(p["indices"],"<H",5123,"SCALAR")]
            demand(len(ix)%3==0 and all(0<=j<len(v) for j in ix),"GLB triangle index")
            tris += [tuple(v[j] for j in ix[k:k+3]) for k in range(0,len(ix),3)]
        result[node["name"]]=tris
    return result, transforms


def bounds(points):
    return tuple(map(min,zip(*points))),tuple(map(max,zip(*points)))


def pbox(item):
    return tuple(tuple(a+k*b/2 for a,b in zip(item["center_m"],item["size_m"])) for k in (-1,1))


def box_polygon(lo,hi):
    return [(lo[0],lo[2]),(hi[0],lo[2]),(hi[0],hi[2]),(lo[0],hi[2])]


def clip(polygon,y, direction):
    result=[]
    for a,b in zip(polygon[-1:]+polygon[:-1],polygon):
        in_a,in_b = (a[1]-y)*direction>=0,(b[1]-y)*direction>=0
        if in_a != in_b:
            f=(y-a[1])/(b[1]-a[1])
            result.append(tuple(a[i]+(b[i]-a[i])*f for i in range(3)))
        if in_b:
            result.append(b)
    return result


def cross(a,b):
    return a[0]*b[1]-a[1]*b[0]


def orient(a,b,p):
    return cross(sub(b,a),sub(p,a))


def hull(projected):
    points=sorted(set(projected))
    if len(points)<3:
        return points
    def chain(seq):
        q=[]
        for p in seq:
            while len(q)>1 and orient(q[-2],q[-1],p)<=EPS:
                q.pop()
            q.append(p)
        return q
    return chain(points)[:-1]+chain(reversed(points))[:-1]


def between(p,a,b):
    return abs(orient(a,b,p))<=EPS and all(min(x,y)-EPS<=z<=max(x,y)+EPS
                                          for x,y,z in zip(a,b,p))


def crosses(a,b,c,d):
    va,vb=orient(a,b,c),orient(a,b,d)
    vc,vd=orient(c,d,a),orient(c,d,b)
    return ((va*vb<-EPS**2 and vc*vd<-EPS**2) or any(
        between(p,x,y) for p,x,y in ((a,c,d),(b,c,d),(c,a,b),(d,a,b))))


def point_dist(p,a,b):
    v=sub(b,a)
    t=min(1,max(0,dot(sub(p,a),v)/dot(v,v))) if a!=b else 0
    return math.dist(p,tuple(a[i]+t*v[i] for i in range(2)))


def distance(a,b,poly):
    e=list(zip(poly,poly[1:]+poly[:1]))
    if (len(poly)>2 and any(all(orient(c,d,p)>=-EPS for c,d in e) for p in (a,b))
        or any(crosses(a,b,c,d) for c,d in e)):
        return 0.
    return min(min(point_dist(a,c,d),point_dist(b,c,d),point_dist(c,a,b),point_dist(d,a,b))
               for c,d in e)


def projected(triangle):
    return hull((p[0],p[2]) for p in triangle)


def geometry_walk(tris,h):
    # 1 mm flush classroom art stays a step support. The conservative walking
    # cylinder is clipped at that step and starts on the underside of body volume.
    out=[]
    for t in tris:
        v=clip(clip(list(t),.00101,+1),h+.00101,-1)
        if v:
            out.append(projected(v))
    return out


def proxy_walk(boxes,h):
    return [box_polygon(lo,hi) for lo,hi in boxes if hi[1]>.00101 and lo[1]<h+.00101]


def route(points, polys, r):
    values=[min(distance(a,b,q) for q in polys)-r for a,b in zip(points,points[1:])]
    demand(min(values)>.04,"continuous route obstruction")
    return round(min(values),7)


def footprint_quad(tris, y, xr, zr):
    expected=set(it.product(xr,zr))
    found=[]
    for t in tris:
        pp=[(round(p[0],6),round(p[2],6)) for p in t]
        if set(pp)<=expected and all(abs(p[1]-y)<EPS for p in t):
            found.append(pp)
    demand(len(found)==2 and set(found[0])|set(found[1])==expected
           and set(found[0])&set(found[1]) in [{(xr[0],zr[0]),(xr[1],zr[1])},
                                             {(xr[0],zr[1]),(xr[1],zr[0])}],
           "missing deck/furniture triangles")
    return found


def support(points,tris,r):
    footprint_quad(tris,0.,(-5.58,5.58),(-4.33,4.33))
    footprint_quad(tris,.001,(-5.15,5.15),(-4.1,2.3))
    margin=min(min(5.58-abs(x),4.33-abs(z))-r for x,z in points)
    demand(margin>.008,"unproved external forecourt")
    return round(margin,7)


def changecheck(old,new,near):
    meta=new["replacement_contract"]
    demand(meta["source_commit"]==PIN and "defer placement" in meta["far_policy"]
           and "Collision unchanged" in meta["far_policy"] and "parked leaves only" in meta["mode"],
           "visual LOD and parked scope")
    demand({k:v for k,v in new.items() if k not in ("replacement_contract","proxies")}
           =={k:v for k,v in old.items() if k!="proxies"},"changed metadata")
    fixed=0; desks={}
    for a,b in zip(old["proxies"],new["proxies"],strict=True):
        if a==b:
            fixed+=1
            continue
        name=a["name"]; cx=a["center_m"][0]
        demand(re.fullmatch("(east|west)_desks_(inner|outer)",name)
               and {k:v for k,v in a.items() if k not in ("center_m","size_m")}==
                   {k:v for k,v in b.items() if k not in ("center_m","size_m")}
               and a["center_m"][:2]==b["center_m"][:2] and a["size_m"][:2]==b["size_m"][:2],
               "non-Z desk change")
        x0,x1=(cx-.655,cx+.655)
        tris=[t for t in near if all(x0-EPS<=p[0]<=x1+EPS and 0-EPS<=p[1]<=.808+EPS and
                                     -1.79<=p[2]<=2.28 for p in t)]
        lo,hi=bounds([p for t in tris for p in t])
        demand(len(tris)==276 and abs(pbox(a)[0][2]-lo[2]-.0025)<EPS
               and .000099<pbox(b)[1][2]-hi[2]<.000101 and .000099<lo[2]-pbox(b)[0][2]<.000101,
               "wrong actual desk enclosure")
        for z in (-1.54,0,1.54):
            footprint_quad(tris,.748,(round(x0,6),round(x1,6)),(round(z-.2475,6),round(z+.2475,6)))
            footprint_quad(tris,.447,(round(cx-.605,6),round(cx+.605,6)),
                           (round(z+.435,6),round(z+.735,6)))
        desks[name]={"source_triangles":len(tris),"old_deficit_mm":round((pbox(a)[0][2]-lo[2])*1000,4)}
    demand(fixed==19 and len(desks)==4,"must keep 19 and minimally fix all four")
    return desks


def sightlines(tris):
    # Projection along Z; independent barycentric intersection in the XY plane.
    hits=[]
    for x,y in it.product((-.65,0.,.65),(.4,1.4,2.14)):
        for a,b,c in tris:
            u=(b[0]-a[0],b[1]-a[1]); v=(c[0]-a[0],c[1]-a[1])
            w=(x-a[0],y-a[1]); d=cross(u,v)
            if abs(d)<EPS:
                continue
            s,t=cross(w,v)/d,cross(u,w)/d
            if min(s,t,1-s-t)>=-EPS:
                z=a[2]+s*(b[2]-a[2])+t*(c[2]-a[2])
                if 2.2-EPS<=z<=3.2+EPS:
                    hits.append((x,y,z))
    demand(not hits,"actual portal occlusion")
    return 9


def lintel(tris, lo,hi):
    pts=set(it.product(*zip(lo,hi)))
    shell=[]
    for t in tris:
        q=tuple(tuple(round(v,6) for v in p) for p in t)
        if set(q)<=pts: shell.append(q)
    demand(len(shell)==12,"missing overhead face")
    edges=Counter((a,b) for t in shell for a,b in zip(t,t[1:]+t[:1]))
    demand(len(edges)==36 and all(n==edges[b,a]==1 for (a,b),n in edges.items()),"open lintel shell")


def head(point,r,h,shapes,triangle=False):
    estimates=[]
    for value in shapes:
        if triangle:
            lo,hi=bounds(value)
            if lo[1] <= h+.00101:
                continue
            poly=projected(value)
        else:
            lo,hi=value
            if lo[1] <= h+.00101:
                continue
            poly=box_polygon(lo,hi)
        span=distance(point,point,poly)
        if span<r:
            estimates.append((lo[1]+r-math.sqrt(r*r-span*span),lo[1]==hi[1]))
    best=min(estimates,default=(math.inf,False))[0]
    if triangle and best<2.70:
        demand(any(flat and abs(y-best)<EPS for y,flat in estimates),"no real horizontal contact")
    return best


def check(candidate,stock,motion):
    raw_old=pinned(stock,"school.json")
    old=json.loads(raw_old); data=candidate.read_bytes(); new=json.loads(data)
    near, ntrans=mesh(pinned(stock,"school_near.glb"))
    far, _=mesh(pinned(stock,"school_far.glb"))
    config=pinned(motion,"project.godot").decode()
    player=pinned(motion,"game/player.gd").decode()
    vals=[float(re.search(p,player).group(1)) for p in (
        r"capsule.radius = ([\d.]+)", r"_standing_height := ([\d.]+)",r"JUMP_SPEED := ([\d.]+)",r"GRAVITY := ([\d.]+)")]
    r,h,j,g=vals; hz=float(re.search(r"common/physics_ticks_per_second=(\d+)",config).group(1))
    demand((r,h,j,g,hz)==(.29,1.74,5.7,18.,60.) and
           "collision_shape.position.y = _standing_height * 0.5" in player,"stock player physics changed")
    counts={k:{name:len(ts) for name,ts in a.items()} for k,a in (("near",near),("far",far))}
    demand(counts=={"near":{"School_Pavilion":4090,"School_Door_L":48,"School_Door_R":48},
                    "far":{"School_Pavilion":588}} and
           new["static_open_leaf_hinges_m"]==[ntrans["School_Door_L"],ntrans["School_Door_R"]],
           "wrong LODs or parked geometry")
    desks=changecheck(old,new,near["School_Pavilion"])
    demand(hashlib.sha256(data).hexdigest()==CANDIDATE,"wrong candidate pin")
    cases={k:[t for ts in a.values() for t in ts] for k,a in (("near",near),("far",far))}
    prove={}
    boxes=[pbox(v) for v in new["proxies"]]
    groups={k:geometry_walk(v,h) for k,v in cases.items()}
    groups["proxy"]=proxy_walk(boxes,h)
    for k,polys in groups.items():
        a=route(PATH,polys,r)
        b=route(MID,polys,r+.48)
        prove[k]={"walk_turn_return_margin_m":a,"shifted_axis_reserve_m":b}
        if k in cases:
            prove[k]["actual_deck_reserve_m"]=support(PATH,cases[k],r)
            prove[k]["actual_portal_rays_clear"]=sightlines(cases[k])
    floor=boxes[0]
    demand(floor[1][1]==0 and abs(floor[1][2]-4.35)<EPS and
           abs(floor[1][2]-4.33-.02)<EPS,"unmatched deck to proxy extent")
    for k,tris in cases.items():
        lintel(tris,(-1,2.4,2.4),(1,3.28,2.7))
    lintel(cases["near"],(-1.07,2.3955,2.6575),(1.07,2.5125,2.7825))
    apexcurve=[h+i*j/hz-g*i*(i-1)/(2*hz*hz) for i in range(int(hz))]
    stations={}
    for z in (4.03,2.55,2.73,-.5):
        p=(0,z); want=z in (2.55,2.73)
        lim={k:head(p,r,h,v,True) for k,v in cases.items()}
        lim["proxy"]=head(p,r,h,boxes)
        demand(all((x < max(apexcurve))==want for x in lim.values()),"jump behavior drift")
        k=next((i for i,y in enumerate(apexcurve) if y>=lim["proxy"]),None)
        if want:
            demand(k==9 and 0<=lim["near"]-lim["proxy"]<.012
                   and 0<=lim["far"]-lim["proxy"]<.012,"actual lintel vs proxy diverges")
        stations[str(z)]={"head_contacts_m":{k:round(x,7) for k,x in lim.items()},
                          "first_proxy_tick":k}
    failures=[]
    def refuse(label,func):
        try: func()
        except ValueError: failures.append(label)
        else: raise ValueError("accepted invalid control: "+label)
    fake_old=deepcopy(new)
    fake_old["proxies"][11]=old["proxies"][11]
    refuse("4-bank stock desk regression",lambda:changecheck(old,fake_old,near["School_Pavilion"]))
    fake_y=deepcopy(new)
    fake_y["proxies"][11]["center_m"][1]+=.001
    refuse("unapproved Y change",lambda:changecheck(old,fake_y,near["School_Pavilion"]))
    refuse("near arbitrary off-axis disk",lambda:route([(x+.58,z) for x,z in MID],groups["near"],r))
    refuse("desk blocks aisle",lambda:route(PATH,groups["near"]+[[(-.15,-1),(.15,-1),(.15,.5),(-.15,.5)]],r))
    refuse("use outside slab as supported route",lambda:support([(0,4.35),(0,4.03)],cases["near"],r))
    refuse("remove actual support triangles",lambda:support(PATH,[],r))
    refuse("remove true threshold surface",lambda:lintel([],(-1,2.4,2.4),(1,3.28,2.7)))
    fake_closed=[((-.9,0,2.75),(.9,0,2.75),(.9,2.3,2.75)),
                 ((-.9,0,2.75),(.9,2.3,2.75),(-.9,2.3,2.75))]
    refuse("near opaque entrance substitute",lambda:sightlines(cases["near"]+fake_closed))
    fake_lod=deepcopy(new)
    fake_lod["replacement_contract"]["far_policy"]="switch collision and show the far classroom"
    refuse("unsafe near/occupied fallback",lambda:changecheck(old,fake_lod,near["School_Pavilion"]))
    return {"scope":"Static source and asset contract only; no forecourt, site, moving leaves, engine, camera, NPC or APK claim",
            "contract_sha256":CANDIDATE,"source_commit":PIN,"asset_triangle_counts":counts,
            "desk_correction":desks,"route_segments":len(PATH)-1,"continuous_projected_triangle_and_proxy_routes":prove,
            "projected_analyzed_strip_m":2*(r+.48),"stock_discrete_free_top_m":round(max(apexcurve),7),
            "vertical_jump_witnesses":stations,"negative_controls":failures,
            "forecourt_verified":False,"proxy_beyond_visual_deck_m":round(floor[1][2]-4.33,7)}


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("candidate",type=Path,help="school-proxies-v2.json")
    ap.add_argument("stock",type=Path)
    ap.add_argument("motion",type=Path)
    args=ap.parse_args()
    print(json.dumps(check(args.candidate,args.stock,args.motion),sort_keys=True,indent=2))
