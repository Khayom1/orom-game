#!/usr/bin/env python3
"""Independent Du Hujra optional mat source-only review, no runtime imports."""
import argparse
from collections import Counter
from hashlib import sha1,sha256
import json
import math
from pathlib import Path
import re
import struct

PARENT="e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea"
CONTRACT="1ec7f4dd84d4a6fbc2a32d6561243abe09f097a7942a69f0792a18069e5d4ac7"
EVIDENCE="6ebd8b4afc433b6b7de163db8fd0536d567629b73fd19d1fc684ddc19236775a"
FROZEN_GL="91fdc9abda8ee354f766797a414f166b366a8677456b50b0138f5ebc9f44b471"
V2={"du_hujra_entry_near_indexed.glb":"e44e7f27f1e1aa87b310df7702e99df529e9e5cc",
    "entry-index-v2.json":"af12a7850eee703b2240063e62101375283dffb4",
    "entry-overhead-v2.json":"0883d76b928c3d13e58247c3a241ff33c4245c50"}
PRE={"inventory.json":"391b064ad1aa302c01ba456d859207f4ddb447c4",
     "du_hujra_far.glb":"11f10f13c1b4e7f0ebc565649028d88a4449da5b"}
THRESHOLDS={"threshold-contract.json":"db3837c431c4b8c634a82b861f901f17b92d02fd",
            "ramps/du_hujra_threshold.glb":"804959e0e2b01a47dd2c08d468942ea10da4f5c7"}
MOTION={"game/player.gd":"d8b9732c6b012af0120ff8aba281c6d8dac9e9fb",
        "project.godot":"c90ac9d53b1f0496f0be56d97e7eeec7ee993338"}
GROUP=(982,994,1006)


def require(ok,msg):
    if not ok: raise ValueError(msg)


def require_file(root,name,git=None,sha=None):
    p=root/name
    require(not p.is_symlink() and p.resolve().is_relative_to(root.resolve()),"unsafe input path")
    b=p.read_bytes()
    require((git is None or sha1(f"blob {len(b)}\0".encode()+b).hexdigest()==git) and
            (sha is None or sha256(b).hexdigest()==sha),"wrong immutable input: "+name)
    return b


def decode(b):
    require(struct.unpack_from("<4sII",b)==(b"glTF",2,len(b)),"GLB")
    q,k=struct.unpack_from("<I4s",b,12); n,t=struct.unpack_from("<I4s",b,20+q)
    require(k==b"JSON" and t==b"BIN\0" and q%4==0 and n==len(b)-28-q,"embedded binary")
    j=json.loads(b[20:20+q]); offset=28+q
    def extract(i,width,ctype):
        a=j["accessors"][i]
        v=j["bufferViews"][a["bufferView"]]
        start=offset+v.get("byteOffset",0)+a.get("byteOffset",0)
        end=start+width*a["count"]
        require(a["componentType"]==ctype and "sparse" not in a and v.get("byteStride",width)==width
                and v["buffer"]==0 and offset<=start<end<=len(b),"attribute extent")
        return start,[b[x:x+width] for x in range(start,end,width)]
    out={}
    for node in j["nodes"]:
        require(set(node)=={"mesh","name"},"transformed primitive")
        (p,)=j["meshes"][node["mesh"]]["primitives"]
        require(p.get("mode",4)==4,"unexpected primitive")
        attrs=p["attributes"]
        pos,verts=extract(attrs["POSITION"],12,5126)
        _, normal=extract(attrs["NORMAL"],12,5126)
        _, color=extract(attrs["COLOR_0"],4,5121)
        ids=[q[0] for b2 in extract(p["indices"],2,5123)[1] for q in struct.iter_unpack("<H",b2)] if "indices" in p else list(range(len(verts)))
        require(len(verts)==len(normal)==len(color) and len(ids)%3==0 and all(0<=i<len(verts) for i in ids),
                "invalid index or rows")
        expanded=[verts[i]+normal[i]+color[i] for i in ids]
        out[node["name"]]=(pos,ids,expanded)
    return j,out


def points(rows):
    return [struct.unpack_from("<3f",r) for r in rows]


def all_triangles(decoded):
    for name,(_,_,rows) in decoded.items():
        pp=points(rows)
        for i in range(0,len(pp),3):
            yield name,i//3,tuple(pp[i:i+3])


def exact_change(before,after):
    j,a=decode(before); k,b=decode(after)
    require(j==k and len(before)==len(after) and set(a)==set(b),"structure/metadata changed")
    pos,idx,rows=a["compound"]; p2,i2,r2=b["compound"]
    require(pos==p2 and idx==i2 and all(a[n]==b[n] for n in a if n!="compound"),"changed triangle indices, leaf or gate")
    a0=3*GROUP[0]; a1=3*(GROUP[-1]+12)
    want=set(idx[a0:a1]); elsewhere=set(idx[:a0]+idx[a1:])
    require(len(want)==84 and not want&elsewhere,"unexpected shared vertex outside decorative group")
    # Construct independently expected raw GLB. Nothing outside these exact
    # binary32 Z records may change, including metadata and padding.
    expected=bytearray(before)
    for i in want:
        zz=pos+12*i+8
        z,=struct.unpack_from("<f",before,zz)
        struct.pack_into("<f",expected,zz,z-.26)
    require(after==expected,"changes other than the 84 precise Z translations")
    require([i for i,(v,w) in enumerate(zip(rows,r2,strict=True)) if v!=w]==list(range(a0,a1)),
            "expanded corner mutation escaped selected three boxes")
    return a,b,sum(x!=y for x,y in zip(before,after))


def clip(poly,axis,bound,sign):
    out=[]
    for a,b in zip(poly[-1:]+poly[:-1],poly):
        s=sign*(a[axis]-bound); t=sign*(b[axis]-bound)
        if (s>=0)!=(t>=0):
            x=s/(s-t)
            out.append(tuple(u+x*(v-u) for u,v in zip(a,b)))
        if t>=0:
            out.append(b)
    return out


def intersect(tri,box):
    lo,hi=box
    for i in range(3):
        x=[v[i] for v in tri]
        if max(x)<lo[i] or min(x)>hi[i]: return False
    p=list(tri)
    for i in range(3):p=clip(clip(p,i,lo[i],1),i,hi[i],-1)
    return bool(p)


def extents(pts):
    axes=list(zip(*pts))
    return ([min(q) for q in axes],[max(q) for q in axes])


def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])


def dims(t):
    p=set(v for tri in t for v in tri)
    lo,hi=extents(p)
    require(p=={(x,y,z) for x in (lo[0],hi[0]) for y in (lo[1],hi[1]) for z in (lo[2],hi[2])}
            and len(p)==8 and len(t)==12,"not a closed box")
    directed=Counter((a,b) for tri in t for a,b in zip(tri,tri[1:]+tri[:1]))
    require(len(directed)==36 and all(n==directed[b,a]==1 for (a,b),n in directed.items()),"open box seam")
    for a,b,c in t:
        ab=tuple(y-x for x,y in zip(a,b)); ac=tuple(y-x for x,y in zip(a,c))
        normal=cross(ab,ac); outside=sum(n*(x-(l+h)/2) for n,x,l,h in zip(normal,a,lo,hi))
        require(outside>1e-10,"reversed winding")
    return lo,hi


def path_hits(d,path,proxy):
    tri=list(all_triangles(d)) if d is not None else []
    out=[]
    for i,(a,b) in enumerate(zip(path,path[1:])):
        require(a[1]==b[1]==0 and (a[0]==b[0] or a[2]==b[2]),"non-axial route")
        outer=([min(a[0],b[0])-.32,.002,min(a[2],b[2])-.32],
               [max(a[0],b[0])+.32,1.9,max(a[2],b[2])+.32])
        if d is None:
            for n,w in enumerate(proxy):
                if all(max(l,x)<=min(h,y) for l,h,x,y in zip(*outer,w["min"],w["max"])):
                    out.append([i,"proxy",n])
        else:
            out.extend([i,node,k] for node,k,t in tri if intersect(t,outer))
    return out


def rect_distance(a,b):
    return math.hypot(*(max(l-y,x-h,0.) for l,h,x,y in zip(*a,*b)))


def complete_floor(d,lo,hi):
    expected={(round(x,6),0.,round(z,6)) for x in (lo[0],hi[0]) for z in (lo[2],hi[2])}
    faces=[{tuple(round(w,6) for w in v) for v in t}
           for n,i,t in all_triangles(d) if n=="compound" and
           {tuple(round(w,6) for w in v) for v in t}<=expected]
    require(len(faces)==2 and faces[0]|faces[1]==expected and len(faces[0]&faces[1])==2,"actual room floor not proved")


def review(pkg,v2,stock,threshold,motion):
    c=require_file(pkg,"mat-contract-v3.json",sha=CONTRACT)
    e=require_file(pkg,"mat-evidence-v3.json",sha=EVIDENCE)
    d=json.loads(c); ev=json.loads(e)
    require(d["v2_commit"]==PARENT and d["evidence_sha256"]==EVIDENCE and d["near"]["sha256"]==FROZEN_GL and
            d["mat_translation_in_compound_m"]==[0,0,-.26] and list(GROUP)==d["first_triangles"]
            and d["compound"]=="du_hujra" and "No gameplay obstruction claim" in d["native"] and
            "Never patch v2 in place" in d["selection"],"wrong immutable material or scope")
    old=require_file(v2,"du_hujra_entry_near_indexed.glb",git=V2["du_hujra_entry_near_indexed.glb"])
    new=require_file(pkg,d["near"]["file"],sha=FROZEN_GL)
    index=json.loads(require_file(v2,"entry-index-v2.json",git=V2["entry-index-v2.json"]))["compounds"]["du_hujra"]
    over=json.loads(require_file(v2,"entry-overhead-v2.json",git=V2["entry-overhead-v2.json"]))["compounds"]["du_hujra"]
    require(d["overhead"]=={**over,"indexed_source_sha256":FROZEN_GL} and
            d["original_far"]==index["original_far"] and d["threshold_ramps"]==index["threshold_ramps"]
            and d["use_entries_from"]==index["use_entries_from"],"selector/far/ramp/entry metadata changed")
    k=json.loads(require_file(threshold,"threshold-contract.json",git=THRESHOLDS["threshold-contract.json"]))
    kp=k["compound_assets"]["du_hujra"]
    ramp_file=kp["optional_static_ramps"]["file"]
    ramp=require_file(threshold,ramp_file,git=THRESHOLDS[ramp_file],sha=d["threshold_ramps"]["sha256"])
    require(len(kp["entries"])==2 and d["threshold_ramps"]["instantiate_once_across_lods"] and len(ramp)==3616,
            "atomic pair changes ramps")
    fb=require_file(stock,"du_hujra_far.glb",git=PRE["du_hujra_far.glb"],
                    sha=d["original_far"]["sha256"])
    _,far=decode(fb)
    lot=json.loads(require_file(stock,"inventory.json",git=PRE["inventory.json"]))["compounds"]["du_hujra"]
    mov=require_file(motion,"game/player.gd",git=MOTION["game/player.gd"]).decode()
    cfg=require_file(motion,"project.godot",git=MOTION["project.godot"]).decode()
    r=float(re.search(r"capsule.radius = ([\d.]+)",mov)[1]); h=float(re.search(r"_standing_height := ([\d.]+)",mov)[1])
    require((r,h)==(.29,1.74) and "common/physics_ticks_per_second=60" in cfg,"stock capsule mismatch")
    a,b,n=exact_change(old,new)
    require(n==294,"changed more raw bytes")
    _,_,ra=a["compound"];_,_,rb=b["compound"]
    shapes=d["overhead"]["additive_local_aabbs"]
    require(len(shapes)==32 and all(ra[3*i:3*i+36]==rb[3*i:3*i+36] for i in
            (q["first_triangle"] for q in shapes)) and d["overhead"]["old_boxes_unchanged"]==len(lot["proxy_boxes"])==46,
            "changed old proxy or rebound shape corner")
    p=lot["route_segments"][2]; boxes=lot["proxy_boxes"]+shapes
    hits=path_hits(a,p,boxes)
    require(len(p)==10 and len(hits)==16 and hits==[[8,"compound",i] for i in ev["v2_prism_hits"]]
            and not path_hits(b,p,boxes) and not path_hits(far,p,boxes) and not path_hits(None,p,boxes),"bad visual corridor")
    floor=next(q for q in lot["proxy_boxes"] if q["kind"]=="walkable_floor"
               and q["max"][0]<-2 and q["max"][1]==0.)
    for tier in (a,b,far):
        complete_floor(tier,floor["min"],floor["max"])
    x0,x1=sorted(t[0] for t in p[-2:]); z=p[-1][2]
    core=((x0,r,z),(x1,h-r,z))
    new_parts=[]; mat=[]
    src_tris=list(all_triangles(a)); dst_tris=list(all_triangles(b))
    def pick(tris,s):
        return [t for name,i,t in tris if name=="compound" and s<=i<s+12]
    for i in GROUP:
        before=dims(pick(src_tris,i)); after=dims(pick(dst_tris,i))
        f=lambda x:struct.unpack("<f",struct.pack("<f",x-.26))[0]
        require(all(a0[:2]==a1[:2] and f(a0[2])==a1[2] for a0,a1 in zip(before,after)),
                "translated furniture shape")
        gap_after=rect_distance(core,after)-r
        gap_before=rect_distance(core,before)-r
        min_dist=min(rect_distance(after,(q["min"],q["max"])) for q in boxes if q["kind"]!="walkable_floor")
        require(gap_after>.144 and min_dist>.239 and after[0][1]>.0149 and
                all(floor["min"][i]<after[0][i]<after[1][i]<floor["max"][i] for i in (0,2)),
                "new mat blocks route, extends beyond floor, or intersects stock proxies")
        # The nearest modeled capsule pose is reached sufficiently inside the
        # actual flat deck even if the beginning of the larger segment straddles its lip.
        xx=max(x0,min(x1,(after[0][0]+after[1][0])/2))
        require(min(xx-floor["min"][0],floor["max"][0]-xx,z-floor["min"][2],floor["max"][2]-z)>r,
                "gap witness is not on the proven inner floor")
        mat.append({"triangle_start":i,"old_gap_m":round(gap_before,9),"new_gap_m":round(gap_after,9),
                    "nonfloor_proxy_clearance_m":round(min_dist,9),"closest_supported_pose_x":xx})
        new_parts.extend(after)
    lo,hi=extents(new_parts)
    room=[([u-.005 for u in lo],[v+.005 for v in hi])]
    other=[t for name,i,t in dst_tris if not (name=="compound" and GROUP[0]<=i<GROUP[-1]+12)]
    require(not any(intersect(t,room[0]) for t in other),"new mat decorative envelope intersects other visible geometry")
    hinge=lot["entrances"][2]["hinge"]
    edge=max(math.hypot(v[0]-hinge[0],v[2]-hinge[2]) for v in points(b["door_канорӣ0"][2]))
    leaf=math.hypot(*(max(lo[i]-hinge[i],0.,hinge[i]-hi[i]) for i in (0,2)))-edge
    require(leaf>.51,"existing closed-to-open disk not proven separate")
    neg=[]
    def rejects(name,fn):
        try:fn()
        except ValueError:neg.append(name)
        else:raise ValueError("accepted unexpected control: "+name)
    rejects("unchanged obstructing parent as deliverable",lambda:exact_change(old,old))
    corrupt=bytearray(new); pos,ix,_=a["compound"]; off=pos+12*ix[GROUP[0]*3]
    corrupt[off]^=1
    rejects("one unrelated X bit changed",lambda:exact_change(old,bytes(corrupt)))
    wrong=bytearray(new); w=pos+12*ix[(GROUP[-1]+12)*3]+8; wrong[w]^=1
    rejects("one unrelated Z bit changed",lambda:exact_change(old,bytes(wrong)))
    return {"v2_commit":PARENT,"frozen_variant_sha256":FROZEN_GL,"bytes_changed":n,"only_changed_f32_z_records":84,
            "only_changed_ordered_corners":108,"unchanged_overhead_slots":32,"stock_proxies_kept":46,
            "shared_threshold_hulls":2,"original_far_unchanged":True,"source_route_segments":len(p)-1,
            "old_final_leg_visual_hits":len(hits),"new_and_far_visual_hits":0,
            "unchanged_y0_floor_under_room_bounds_m":[floor["min"],floor["max"]],
            "decorative_group_original_air_gap_preserved_m":round(lo[1],6),
            "mat_component_stand_clearances":mat,"full_leaf_proxy_disk_gap_m":round(leaf,9),
            "negative_controls":neg,
            "scope":"Visual passage witness above 2 mm and modeled capsule gaps on final indoor leg. No native blockage, support below excluded band or approach validation, movement, timing, solver margin, APK or device claim."}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("package","v2","stock","threshold","motion"):p.add_argument(n,type=Path)
    q=p.parse_args()
    print(json.dumps(review(q.package,q.v2,q.stock,q.threshold,q.motion),sort_keys=True,indent=2))
