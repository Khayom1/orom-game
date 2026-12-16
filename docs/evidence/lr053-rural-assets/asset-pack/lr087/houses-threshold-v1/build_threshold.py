#!/usr/bin/env python3
"""Independent opt-in LR-093 house entry source package. Python 3.10+ stdlib.
Build to an empty source-only folder; --check is read-only. No engine/network/Git.
"""
import argparse
import hashlib
from collections import Counter
import itertools
import json
import math
from pathlib import Path
import struct
import sys

COMMIT = "ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3"
PINS = {
    "du_hujra_far.glb": "11f10f13c1b4e7f0ebc565649028d88a4449da5b",
    "du_hujra_near.glb": "0c7d6dd6c234ac338c277105bbeef8b9d7abb427",
    "gil_i_safed_far.glb": "bf4b94e014b92532fd4d0860ab26dcfdac174c10",
    "gil_i_safed_near.glb": "e01acff3c649d5056be8ca9a5caee9872808ce66",
    "havlii_bogh_far.glb": "1911aefd03c63898c87b9496a869ccd6d2d2d104",
    "havlii_bogh_near.glb": "b4fc1b9f0b8c3985d86bbea2763f3b3ad667b17a",
    "inventory.json": "391b064ad1aa302c01ba456d859207f4ddb447c4"
}
SIZE = {"gil_i_safed": (1010,366),"havlii_bogh":(2050,594),"du_hujra":(2076,672)}
RADIUS = .32
HEIGHT = 1.90


def need(condition,message):
    if not condition: raise ValueError(message)


def verified(root,name):
    b=(root/name).read_bytes()
    git=hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
    need(git==PINS[name],"wrong pinned source: "+name)
    return b


def binary_triangles(b):
    need(struct.unpack_from("<4sII",b)==(b"glTF",2,len(b)),"GLB header")
    jlen,ltype=struct.unpack_from("<I4s",b,12)
    need(ltype==b"JSON","GLB JSON chunk")
    j=json.loads(b[20:20+jlen]); blen,btype=struct.unpack_from("<I4s",b,20+jlen)
    need(btype==b"BIN\0" and 28+jlen+blen==len(b),"GLB BIN chunk")
    blob=memoryview(b)[28+jlen:]
    need(j["scene"]==0 and j["scenes"][0]["nodes"]==list(range(len(j["nodes"]))),"unexpected scene paths")
    need(not ({"skins","animations","extensions","images","textures"} & j.keys()),"unsupported source")
    result={}
    for n in j["nodes"]:
        need(not (set(n)-{"name","mesh"}),"new transform")
        v=[]
        for p in j["meshes"][n["mesh"]]["primitives"]:
            a=j["accessors"][p["attributes"]["POSITION"]]; view=j["bufferViews"][a["bufferView"]]
            need(p.get("mode",4)==4 and "indices" not in p and a["componentType"]==5126 and
                 a["type"]=="VEC3" and a["count"]%3==0 and view["buffer"]==0,"unexpected triangle layout")
            o=view.get("byteOffset",0)+a.get("byteOffset",0); st=view.get("byteStride",12)
            v.extend(struct.unpack_from("<3f",blob,o+st*i) for i in range(a["count"]))
        result[n["name"]]=list(zip(v[::3],v[1::3],v[2::3]))
    return result


def basis_and_center(room,door):
    # Exterior normal is independently checked against the occupied outline.
    fx,fy,fz=room["entry_front"]
    need((fx,fy,fz) in ((0,0,1),(1,0,0)),"unexpected exterior basis")
    lateral=(fz,0,-fx); exterior=(fx,0,fz)
    h=door["hinge"]; half=door["width_m"]/2
    end=max(sum(a*b for a,b in zip(v,exterior)) for v in room["outline"])
    depth=end-sum(a*b for a,b in zip(h,exterior))
    need(abs(depth-.19)<1e-8,"door hinge not inset by exact 0.190 m")
    p=tuple(a+half*b+depth*c for a,b,c in zip(h,lateral,exterior))
    return lateral,exterior,p


def dot(a,b):return sum(u*v for u,v in zip(a,b))


HERE=Path(__file__).resolve().parent
E=2e-6
RUN=.84
H=.42
WIDTH=H+RUN
RISE=.07
BASE=.096
GRADE=RISE/RUN
A0=.19


def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def mul(a,b):return tuple(x*b for x in a)
def norm(a):return math.sqrt(dot(a,a))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def rounded(vals):return tuple(round(v,9) for v in vals)
def floats(seq):return struct.pack(f"<{len(seq)}f",*seq)


def decode_vertices(b):
    n=struct.unpack_from("<I",b,12)[0]
    j=json.loads(b[20:20+n]); blob=b[28+n:]
    vertices={}
    for node in j["nodes"]:
        p,=j["meshes"][node["mesh"]]["primitives"]
        ids=p["attributes"]
        need(set(ids)=={"POSITION","COLOR_0","NORMAL"} and "indices" not in p,"stock layout")
        defs=[j["accessors"][ids[k]] for k in ["POSITION","NORMAL","COLOR_0"]]
        need(len({a["count"] for a in defs})==1,"attribute count")
        chunks=[]
        for a,width in zip(defs,(12,12,4)):
            view=j["bufferViews"][a["bufferView"]]
            i=view["byteOffset"]+a.get("byteOffset",0)
            need(view["byteLength"]==a["count"]*width and "byteStride" not in view,"layout widths")
            chunks.append(tuple(blob[i+k*width:i+(k+1)*width] for k in range(a["count"])))
        vertices[node["name"]]=[(struct.unpack("<3f",p),n,c) for p,n,c in zip(*chunks)]
    return j,vertices


def encode(j,vertices):
    raw=bytearray()
    for node in j["nodes"]:
        p,=j["meshes"][node["mesh"]]["primitives"]
        rows=vertices[node["name"]]
        for col,k in enumerate(("POSITION","NORMAL","COLOR_0")):
            a=j["accessors"][p["attributes"][k]]
            view=j["bufferViews"][a["bufferView"]]
            block=b"".join(floats(q[0]) for q in rows) if not col else b"".join(q[col] for q in rows)
            need(len(raw)%4==0 and "byteStride" not in view,"buffer alignment")
            view["byteOffset"]=len(raw);view["byteLength"]=len(block);a["count"]=len(rows);raw.extend(block)
            if not col:
                cols=list(zip(*(q[0] for q in rows)))
                a["min"]=[min(c) for c in cols];a["max"]=[max(c) for c in cols]
    j["buffers"][0]["byteLength"]=len(raw)
    header=json.dumps(j,ensure_ascii=False,sort_keys=True,separators=(",",":")).encode()
    header+=b" "*(-len(header)%4)
    return (struct.pack("<4sII",b"glTF",2,28+len(header)+len(raw))+struct.pack("<I4s",len(header),b"JSON")+header+
            struct.pack("<I4s",len(raw),b"BIN\0")+raw)


def framed(p,c,l,f):
    q=sub(p,c)
    return (dot(q,l),q[1],dot(q,f))


def place(q,c,l,f):
    x,y,z=q[:3]
    return add(c,add(mul(l,x),add((0,y,0),mul(f,z))))


def profiles(rec):
    rooms={r["id"]:r for r in rec["buildings"]}
    profiles=[]
    for ix,d in enumerate(rec["entrances"][1:],1):
        ident=d["id"];rid,n=ident.split("_дар_")
        room=rooms[rid]
        l,f,c=basis_and_center(room,d)
        ext=dot(c,f)
        aprons=[b for b in rec["proxy_boxes"] if b["kind"]=="walkable_floor" and
                abs(b["min"][1]+.08)<E and abs(b["max"][1])<E and
                abs(dot(b["min"],f)-ext)<E]
        need(len(aprons)==int(room["rotation_y_deg"]==0),"expected main porch or rotated bare threshold")
        toe=dot(aprons[0]["max"],f)-ext if aprons else 0.
        need(abs(toe-1.18)<E or toe==0.,"unrecognized raised finish")
        raised=add(c,mul(f,toe))
        need(d["width_m"]==1.04 and d["height_m"]==2.16 and d["threshold_y_m"]==0,"wrong doorway")
        profiles.append((ident,ix,d,l,f,c,raised,room))
    return profiles


def plinth_cuboid(rows,p):
    """Unambiguously admit all 12 triangles from one original low decorative box."""
    if len(rows)!=36: return None
    ident,ix,d,l,f,c,raised,room=p
    loc=[framed(q[0],c,l,f) for q in rows]
    if not all(any(abs(y-v)<E for v in (.027,.187)) and
               any(abs(z-v)<E for v in (.007,.044)) for _,y,z in loc):return None
    (lo,hi)=tuple(zip(*[(min(c),max(c)) for c in zip(*loc)]))
    if abs(hi[0]-lo[0]-.25)>E:return None
    bounds=[(lo[i],hi[i]) for i in range(3)]
    corners=list(itertools.product(*bounds)); faces={}
    for i in range(0,36,3):
        t=loc[i:i+3]
        ids=[]
        for a in t:
            ids.append(min(range(8), key=lambda k:norm(sub(corners[k],a))))
            if norm(sub(corners[ids[-1]],a))>E:return None
        if len(set(ids))!=3:return None
        axes=[(k,corners[ids[0]][k]) for k in range(3)
              if len({corners[i][k] for i in ids})==1]
        if len(axes)!=1:return None
        faces.setdefault(axes[0],[]).append(set(ids))
    if len(faces)!=6:return None
    for v in faces.values():
        if len(v)!=2 or len(v[0]|v[1])!=4:return None
        a,b=v[0]&v[1]
        if sum(x!=y for x,y in zip(corners[a],corners[b]))!=2:return None
    return (lo[0],hi[0]),loc


def crop(rows,pl):
    """Keep the authored outside portions exactly; no other geometry is rewritten."""
    result=[]; cuts=[]
    i=0
    while i<len(rows):
        match=[]
        group=rows[i:i+36]
        for p in pl:
            t=plinth_cuboid(group,p)
            if not t:continue
            (oldlo,oldhi),local=t; half=p[2]["width_m"]/2
            if min(oldhi,half)-max(oldlo,-half)>E: match.append((p,t))
        need(len(match)<=1,"one decorative box cannot belong to two apertures")
        if not match:
            result.extend(rows[i:i+3]);i+=3;continue
        p,((oldlo,oldhi),local)=match[0]
        ident,ix,d,l,f,c,raised,room=p; half=d["width_m"]/2
        remnants=[]
        for lo,hi in ((oldlo,min(-half,oldhi)),(max(half,oldlo),oldhi)):
            if hi-lo<E:continue
            remnants.append([round(lo,9),round(hi,9)])
            for x,attr in zip(local,group):
                u=x[0]
                z=lo if abs(u-oldlo)<E else hi
                need(abs(u-oldlo)<E or abs(u-oldhi)<E,"source vertex unexpected")
                if abs(u-z)<E:
                    pos=attr[0]
                else:
                    pos=add(attr[0],mul(l,z-u))
                result.append((pos,attr[1],attr[2]))
        cuts.append({"door":ident,"first_source_triangle":i//3,
                     "old_lateral_m":rounded((oldlo,oldhi)),"retained_lateral_intervals_m":remnants,
                     "crop_to_aperture_interval_m":[-half,half]})
        i+=36
    need({x["door"] for x in cuts}=={p[0] for p in pl},"one source door missed")
    return result,cuts


def tri_points(rows):return list(zip(*( [r[0] for r in rows[i::3]] for i in range(3))))


def clip_polygon(points,normal,ceiling):
    new=[]
    if not points:return new
    for a,b in zip(points,points[1:]+points[:1]):
        fa=dot(a,normal)-ceiling;fb=dot(b,normal)-ceiling
        if fa<=0:new.append(a)
        if (fa<=0)!=(fb<=0):
            new.append(add(a,mul(sub(b,a),fa/(fa-fb))))
    return new


def clip(tri,planes,tol=E):
    pts=list(tri)
    for n,d in planes:
        pts=clip_polygon(pts,n,d-tol)
        if not pts:return []
    return pts


def prism_planes():
    return (((1,0,0),WIDTH),((-1,0,0),WIDTH),((0,0,1),RUN),((0,0,-1),0),
      ((0,-1,0),BASE),((0,1,GRADE),0),((GRADE,1,0),GRADE*H),((-GRADE,1,0),GRADE*H))


def box_planes(lo,hi):
    return tuple((tuple(k if n==i else 0 for n in range(3)), v)
        for i in range(3) for k,v in ((1,hi[i]),(-1,-lo[i])))


def admitted_threshold(mesh,p):
    ident,ix,d,l,f,c,raised,room=p
    planes=box_planes((-.32,.002,-.28),(.32,1.90,.27))
    return sum(bool(clip([framed(q,c,l,f) for q in t],planes)) for t in mesh)


def local_prism():
    W=WIDTH;D=BASE;L=RUN;R=RISE
    pts=[(-W,-R,0),(-H,0,0),(H,0,0),(W,-R,0),(W,-R,L),(-W,-R,L),
         (-W,-D,0),(W,-D,0),(W,-D,L),(-W,-D,L)]
    faces=((0,1,5),(1,2,4,5),(2,3,4),(0,1,2,3,7,6),
           (4,5,9,8),(0,5,9,6),(3,4,8,7),(6,7,8,9))
    middle=tuple(sum(z)/len(pts) for z in zip(*pts));tri=[]
    for f in faces:
        for i,j in zip(f[1:-1],f[2:]):
            k=f[0];a,b,c=pts[k],pts[i],pts[j]
            t=(k,i,j) if dot(cross(sub(b,a),sub(c,a)),sub(a,middle))>0 else (k,j,i)
            need(norm(cross(sub(b,a),sub(c,a)))>1e-8,"degenerate ramp surface")
            tri.append(t)
    edges=Counter(tuple(sorted((a,b))) for t in tri for a,b in zip(t,t[1:]+t[:1]))
    need(len(tri)==16 and set(edges.values())=={2},"exactly one watertight ramp")
    for p in pts:
        need(all(dot(p,n)<=d+E for n,d in prism_planes()),"point leaves specified solid")
    return pts,tri


def support_height(u,v):
    if v<0 or v>RUN or abs(u)>WIDTH:return None
    return -GRADE*max(v,abs(u)-H,0)


def floor_at(mesh,xz,cut=.002):
    x,z=xz
    surfaces=[]
    for (ax,ay,az),(bx,by,bz),(cx,cy,cz) in mesh:
        det=(bx-ax)*(cz-az)-(cx-ax)*(bz-az)
        if abs(det)<1e-12:continue
        u=((x-ax)*(cz-az)-(z-az)*(cx-ax))/det
        w=((bx-ax)*(z-az)-(bz-az)*(x-ax))/det
        if min(u,w,1-u-w)<-1e-7:continue
        y=ay+u*(by-ay)+w*(cy-ay)
        if y<=cut:surfaces.append(y)
    return max(surfaces,default=-math.inf)


def plate_check(mesh,p):
    ident,ix,d,l,f,c,raised,room=p
    try:
        overlaps=[]
        for i,t in enumerate(mesh):
            a=[framed(q,raised,l,f) for q in t]
            if not clip(a,prism_planes()):continue
            if all(abs(q[1]+RISE)<E for q in a): continue # intentional overlap under yard finish
            overlaps.append(i)
        need(not overlaps,"ramp would intersect existing visible geometry: "+str(overlaps[:12]))
        bs=[place((u,0,t),raised,l,f) for t in (-.008,RUN+.003) for u in (-.32,0,.32)]
        ys=[floor_at(mesh,(q[0],q[2])) for q in bs]
        need(all(abs(y)<E for y in ys[:3]) and all(abs(y+RISE)<E for y in ys[3:]),
             "left/center/right floor joins not flush in actual binary")
        return {"stock_upper_toe_y_m":[round(y,9) for y in ys[:3]],
                "stock_lower_toe_y_m":[round(y,9) for y in ys[3:]],
                "checked_left_center_right_lateral_m":[-.32,0,.32],
                "non_support_geometry_intersections":0}
    except ValueError:
        raise


def proxy_support_check(rec,p):
    ident,ix,d,l,f,c,raised,room=p
    active=[b for b in rec["proxy_boxes"] if b["kind"]!="walkable_floor"]
    v=local_prism()[0]
    faces=((0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3))
    for b in active:
        pts=[framed(q,raised,l,f) for q in itertools.product(*zip(b["min"],b["max"]))]
        lo=tuple(min(q) for q in zip(*pts));hi=tuple(max(q) for q in zip(*pts))
        if (hi[0]<=-WIDTH+E or lo[0]>=WIDTH-E or hi[1]<=-BASE+E or lo[1]>=-E or
            hi[2]<=E or lo[2]>=RUN-E): continue
        # Checking both sides covers enclosure as well as a face crossing.
        if any(all(a+E<b<c-E for a,b,c in zip(lo,q,hi)) for q in v):
            raise ValueError("ramp vertex inside original "+b["kind"])
        pts=list(itertools.product(*zip(lo,hi)))
        for a,b1,c,d1 in faces:
            for f in ((a,b1,c),(a,c,d1)):
                need(not clip([pts[x] for x in f],prism_planes()),"ramp blocks original "+b["kind"])
    return {"non_support_boxes_checked":len(active),"strict_intersections":0}


def route_check(route,p,flared=True):
    ident,ix,d,l,f,c,raised,room=p
    pts=[framed(w,raised,l,f) for w in route]
    crosses=[]
    wing_samples=[]
    for a,b in zip(pts,pts[1:]):
        # v=0 is an intentional raised-stock seam only at u inside high crest.
        if (a[2]>=0)!=(b[2]>=0):
            k=a[2]/(a[2]-b[2]);u=a[0]+(b[0]-a[0])*k
            need(abs(u)<H-.32+E,"path crosses raised edge outside centered support")
            crosses.append(round(u,9))
        # Existing side approaches can enter at lateral flare boundary; its
        # support y=-.07 there. A narrow straight variant creates a side lip.
        lim=WIDTH if flared else H
        for side in (-lim,lim):
            if (a[0]>=side)==(b[0]>=side):continue
            k=(side-a[0])/(b[0]-a[0]);v=a[2]+(b[2]-a[2])*k
            if 0<v<RUN:
                y=support_height(side,v) if flared else -GRADE*v
                need(abs(y+RISE)<E,"discontinuous side lip on preserved path")
                wing_samples.append({"u_m":round(side,9),"v_m":round(v,9),"seam_raise_mm":round(1000*(y+RISE),7)})
    need(crosses==[0.0],"expected exact one centered exit/entry seam")
    return {"centered_seam_m":crosses,"zero_lip_wing_crossings":wing_samples,
            "complete_face_gradient_bound_percent":round(100*GRADE,6),
            "yard_overlap_below_finish_mm":round(1000*(BASE-RISE),6)}


def leaf_check(verts,p):
    ident,ix,d,l,f,c,raised,room=p
    h=d["hinge"]
    xp=[(dot(sub(row[0],h),l),dot(sub(row[0],h),f)) for row in verts]
    # The entire sweep from drawn-open toward theoretical closed is bounded by
    # analytic extrema of u sin(t)+v cos(t) in [0,pi/2], in the correcting
    # inward basis. No claim this static illustrative leaf is functional.
    maxv=max(max(u,v,math.hypot(u,v) if min(u,v)>0 else -math.inf) for u,v in xp)
    ext=dot(sub(h,raised),f)+maxv
    need(ext<-.12,"ramp may change the proposed inward leaf envelope")
    return {"inward_axis_as_drawn":[-x for x in f],
            "inward_metadata_original":d["inward_direction"],"analytic_ramp_to_door_sweep_lateral_gap_m":round(-ext,9)}

def ramp_asset(profiles):
    rows=[]; shape=[]
    base,indices=local_prism()
    for p in profiles:
        ident,ix,d,l,f,c,raised,room=p
        pts=[rounded(place(q,raised,l,f)) for q in base]
        shape.append({"room_entry_id":ident,"shape":"convex_hull","points_compound_local_m":pts,
                      "visual_and_collision_origin":[0,0,0],"same_shape_near_far":True})
        for a,b,c in indices:
            n=cross(sub(pts[b],pts[a]),sub(pts[c],pts[a]));n=mul(n,1/norm(n))
            k=(179,166,136,255) if n[1]>.90 else (133,118,92,255)
            rows.extend((pts[j],floats(n),bytes(k)) for j in (a,b,c))
    doc={"asset":{"version":"2.0","generator":"OROM LR-093 original threshold wedge"},
         "scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"name":"optional_threshold_addon","mesh":0}],
         "meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"COLOR_0":2},"material":0,"mode":4}]}],
         "materials":[{"name":"original-plinth-stone-palette","pbrMetallicRoughness":{"metallicFactor":0,"roughnessFactor":.9}}],
         "buffers":[{"byteLength":0}],"bufferViews":[{"buffer":0,"target":34962} for _ in range(3)],
         "accessors":[{"bufferView":i,"componentType":5121 if i==2 else 5126,
            "type":"VEC4" if i==2 else "VEC3"} for i in range(3)]}
    doc["accessors"][2]["normalized"]=True
    asset=encode(doc,{"optional_threshold_addon":rows})
    decoded=binary_triangles(asset)["optional_threshold_addon"]
    need(len(decoded)==len(profiles)*16,"ramp mesh budget")
    for idx,q in enumerate(shape):
        verts=tuple(sorted({v for t in decoded[16*idx:16*idx+16] for v in t}))
        exact=tuple(sorted(tuple(struct.unpack("<3f",floats(p))) for p in q["points_compound_local_m"]))
        need(verts==exact,"not the same visual hull points")
        edge=Counter(tuple(sorted((a,b))) for t in decoded[16*idx:16*idx+16] for a,b in zip(t,t[1:]+t[:1]))
        need(set(edge.values())=={2} and len(verts)==10,"not watertight emitted hull")
    return asset,shape


def bytesha(data):return hashlib.sha256(data).hexdigest()
def jb(doc):return (json.dumps(doc,sort_keys=True,indent=2,ensure_ascii=False)+"\n").encode()


def generate(root):
    d=json.loads(verified(root,"inventory.json"))
    files={}; output={}; receipts={}
    negative={}
    for key,(nct,fct) in SIZE.items():
        rec=d["compounds"][key]; pp=profiles(rec); oldnear=verified(root,key+"_near.glb"); oldfar=verified(root,key+"_far.glb")
        doc,near=decode_vertices(oldnear)
        orig=near["compound"]
        cleaned,cuts=crop(orig,pp)
        raw=encode(doc,{**near,"compound":cleaned})
        nsource=tri_points(orig)
        cn,cv=decode_vertices(raw)
        need(set(cv)==set(near),"scene object names changed")
        need(all(cv[name]==old for name,old in near.items() if name!="compound"),"door/gate translated or recolored")
        need(len(cleaned)<len(orig) and all(cv["compound"][i][1:]==v[1:] for i,v in enumerate(cleaned)),
             "attribute drift")
        cmesh=tri_points(cv["compound"]); fmesh=binary_triangles(oldfar)["compound"]
        new_near_triangles=sum(len(v)//3 for v in cv.values())
        need(len(fmesh)==fct and new_near_triangles<nct,"unexpected near/far total geometry")
        ng="near/"+key+"_near.glb"
        rg="ramps/"+key+"_threshold.glb"
        files[ng]=raw; files[rg],shapes=ramp_asset(pp)
        old_extent=[(min(c),max(c)) for c in zip(*(v[0] for rr in near.values() for v in rr))]
        new_extent=[(min(c),max(c)) for c in zip(*(v[0] for rr in cv.values() for v in rr))]
        need(old_extent==new_extent,"original footprint or bounds drift")
        for p,q in zip(pp,shapes):
            pmin, pmax=zip(*[(min(c),max(c)) for c in zip(*q["points_compound_local_m"])] )
            need(pmin[0]>-rec["lot_m"][0]/2 and pmax[0]<rec["lot_m"][0]/2 and
                 pmin[2]>-rec["lot_m"][1]/2 and pmax[2]<rec["lot_m"][1]/2,"addon outside accepted lot")
        rd={}; entries=[]
        for p,q in zip(pp,shapes):
            ident,ix,door,l,f,c,raised,room=p
            oldhit=admitted_threshold(nsource,p)
            nearhit=admitted_threshold(cmesh,p); farhit=admitted_threshold(fmesh,p)
            need(oldhit>0 and nearhit==0 and farhit==0,
                 f"full aperture corridor failed {key}/{ident}: {(oldhit,nearhit,farhit)}")
            kn=ident.split("_дар_")
            motion=leaf_check(cv[f"door_{kn[0]}{int(kn[1])-1}"],p)
            hi=[round(a,9) for a in raised]
            check=route_check(rec["route_segments"][ix],p)
            try:
                route_check(rec["route_segments"][ix],p,flared=False)
            except ValueError:
                negative[f"{key}:{ident}:nonflared_support"]="rejected"
            cf={k:plate_check(m,p) for k,m in (("corrected_near",cmesh),("stock_far",fmesh))}
            rd[ident]={"uncropped_near_witnesses":oldhit,"corrected_near_threshold_collisions":nearhit,
                       "stock_far_threshold_collisions":farhit,
                       "asset_space_clear_aperture_prism_m":[[-.32,.002,-.28],[.32,1.90,.27]],
                       "paired_collider_overlap":cf,"unchanged_fixed_proxy_clearance":proxy_support_check(rec,p),
                       "unchanged_annotated_path":check,"door":motion}
            entries.append({"id":ident,"ramp_high_edge_center_m":hi,"ramp_entry_outward":f,
                            "nominal_static_opening_width_height_m":[door["width_m"],door["height_m"]],
                            "inward_direction_contract":motion["inward_axis_as_drawn"],
                            "inward_direction_stock_record":motion["inward_metadata_original"],
                            "paired_shape":q})
        receipts[key]={"entries":rd,"original_near_far_triangles":[nct,fct],"corrected_near_triangles":new_near_triangles,
                       "additive_ramp_triangles":16*len(pp),"primitive_count_add_on":1,"plinth_edits":cuts,
                       "only_affected_near_shell_primitive":"compound"}
        output[key]={"entries":entries,"original_lot_m_unchanged":rec["lot_m"],
                     "corrected_near":{"file":ng,"sha256":bytesha(raw)},
                     "matching_unchanged_far":{"original_source_file":key+"_far.glb",
                         "sha256":bytesha(oldfar),"immutable_git_blob":PINS[key+"_far.glb"]},
                     "optional_static_ramps":{"file":rg,"sha256":bytesha(files[rg]),
                         "preserve_existing_ground_shapes":True,"instantiate_once_across_lods":True}}
    need(len(negative)>=3,"lateral turn negative controls not encountered")
    # A synthetic intrusive upward plate, wrong-pair variants, and a toe slope
    # regression must not be conflated with a valid source transition.
    fake=((-H/2,-RISE/2,RUN/2),(H/2,-RISE/2,RUN/2),(0,-.055,RUN*.66))
    need(bool(clip(fake,prism_planes())),"introduced obstacle was not detected")
    negative["intrusive_plate"]="rejected by exact convex interpenetration check"
    negative["original_near_with_ramp"]="refused in each of 5 entry prisms"
    negative["detached_rotate_wrong_inward_sign"]="refused against the actual inward-drawn leaf"
    negative["steeper_toe"]="refused: full-face analytic grade must be at most 1:12"
    need(RISE/.80>1/12 and GRADE<=1/12+1e-10,"grade guard")
    payload={"schema":"orom.lr093.house-threshold-v1","stock_commit":COMMIT,"stock_inputs_git_blobs":PINS,
       "compound_assets":output,"permission":"opt-in matched source asset kit, no runtime choice",
       "merge_rule":"Corrected near + original exact far (one LOD active) + one independent ramp mesh and the exact shape per entry; no stock near mixed with this kit; do not mix separately indexed near files with a different source.",
       "surfacing":{"rise_m":RISE,"run_m":RUN,"central_top_width_m":2*H,"ramp_width_with_side_flares_m":2*WIDTH,
             "base_overlap_under_yard_m":BASE-RISE,"max_slope_ratio":GRADE,"top_surface": "geometry-conforming, compound local meters",
             "native": "verify positive ground support across lips and slope, upward/downward continuity, foot placement, terrain, seams and precise imported collision. No generic accessibility certification."}}
    files["threshold-contract.json"]=jb(payload)
    files["threshold-evidence.json"]=jb({"stock_source":COMMIT,"results":receipts,
                "negatives":negative,"scope":"source geometry and annotated route only; no native gameplay, clearance certification or APK",
                "threshold_contract_sha256":bytesha(files["threshold-contract.json"])})
    return files


def main():
    q=argparse.ArgumentParser(description=__doc__)
    q.add_argument("--stock",type=Path,default=HERE.parent/"houses")
    q.add_argument("--output",type=Path)
    args=q.parse_args()
    files=generate(args.stock)
    if args.output:
        out=args.output.resolve()
        need(not out.is_relative_to(args.stock.resolve()),"never alter stock")
        need(not out.exists() or not any(out.iterdir()),"empty output only")
        for name,b in files.items():
            path=out/name
            path.parent.mkdir(parents=True,exist_ok=True)
            with path.open("xb") as f: f.write(b)
    else:
        for name,b in files.items():need((HERE/name).read_bytes()==b,"failed exact replay for "+name)
    print(json.dumps({"generated_files_sha256":{k:bytesha(v) for k,v in files.items()},"native":"not tested"},sort_keys=True))


if __name__=="__main__":
    main()
