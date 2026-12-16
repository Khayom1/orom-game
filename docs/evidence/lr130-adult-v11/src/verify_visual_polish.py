#!/usr/bin/env python3
"""Compare exact posed-neutral binary meshes; sample scalp/lapel clearance independently."""
from pathlib import Path
from hashlib import sha256
from functools import lru_cache
from math import hypot
import json, runpy, sys

ROOT=Path(__file__).resolve().parent.parent
OLD=ROOT.with_name("orom-lr130-shared-character-rig")
OLD_MANIFEST="ec8dc51ae069232280cbcca6042a12e925f5fadcedc2c9e90771fe480fb460c2"
OLD_PIN="9fa71560e5b3c37593b2dcf2b9e6443b97cf40f174ce32b683177d4e2e146230"
CURRENT_PIN="5947fb4afee1e1613d9be377a5b0b5bcb7f74aeca3d5e82e5f2d575badc0af0e"
RIG_PIN="3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99"
def sha(a):return sha256(a).hexdigest()
def need(ok,m):
    if not ok:raise ValueError(m)
tool=runpy.run_path(str(ROOT/"src/verify_character.py"),run_name="read_only_portable_decoder")
read=tool["read_accessor"]
unpack_glb=tool["unpack_glb"]

def material_info(d,b):
    out={}
    def buf(accessor):
        x=d["bufferViews"][d["accessors"][accessor]["bufferView"]]
        n=x["byteOffset"]
        return b[n:n+x["byteLength"]]
    for p in d["meshes"][0]["primitives"]:
        name=d["materials"][p["material"]]["name"]
        q=p["attributes"];po=read(d,b,q["POSITION"],"VEC3",5126,34962)
        idx=[q[0] for q in read(d,b,p["indices"],"SCALAR",5123,34963)]
        wire=b"".join(buf(q[a]) for a in sorted(q))+buf(p["indices"])
        out[name]=(po,idx,sha(wire))
    return out
def groups(po,idx):
    parent=list(range(len(po)))
    def root(i):
        while parent[i]!=i:
            parent[i]=parent[parent[i]];i=parent[i]
        return i
    for i,j,k in zip(idx[::3],idx[1::3],idx[2::3]):
        r=root(i);parent[root(j)]=r;parent[root(k)]=r
    answer={}
    for i,j,k in zip(idx[::3],idx[1::3],idx[2::3]):
        answer.setdefault(root(i),[]).append((po[i],po[j],po[k]))
    return list(answer.values())
def tris(material):
    po,idx,_=material
    return [tuple(po[q] for q in idx[k:k+3]) for k in range(0,len(idx),3)]
def samples(triangles):
    points=set()
    bary=((1,0,0),(0,1,0),(0,0,1),(.5,.5,0),(.5,0,.5),(0,.5,.5),
          (1/3,1/3,1/3),(.66,.17,.17),(.17,.66,.17),(.17,.17,.66))
    for q in triangles:
        for a in bary:
            pt=tuple(round(sum(q[j][k]*a[j] for j in range(3)),7) for k in range(3))
            points.add(pt)
    return sorted(points)

def summary(gaps,skip=0):
    return {"sample_count":len(gaps),"outside_vertical_or_horizontal_surface_range":skip,
            "minimum_m":round(min(gaps),7),"maximum_m":round(max(gaps),7),
            "intersections_deeper_than_1mm":sum(v<-.001 for v in gaps)}

def scalp(m):
    po,idx,_=m["Skin_Warm"]
    head=[q for q in groups(po,idx) if max(p[1] for f in q for p in f)>1.77 and
                                        min(p[1] for f in q for p in f)<1.60]
    need(len(head)==1,"one separately connected unmodified warm head shell")
    f=head[0]
    def edges(t):return zip(t,t[1:]+t[:1])
    @lru_cache(maxsize=None)
    def segments(y):
        result=[]
        for t in f:
            z=[]
            for p,q in edges(t):
                if (p[1]<y<q[1]) or (q[1]<y<p[1]):
                    u=(y-p[1])/(q[1]-p[1]);z.append((p[0]+u*(q[0]-p[0]),p[2]+u*(q[2]-p[2])))
            if len(z)==2:result.append(z)
        return result
    gaps=[];skip=0
    for x,y,z in samples(tris(m["Hair_Base"])):
        cz=-.014;h=hypot(x,z-cz)
        if not (1.582<y<1.7775 and h>0):
            skip+=1;continue
        dx,dz=x/h,(z-cz)/h
        hits=[]
        for (a,c),(b,d) in segments(y):
            ex,ez=b-a,d-c
            denom=ex*dz-ez*dx
            if abs(denom)<1e-9:continue
            v=((c-cz)*dx-a*dz)/denom
            if 0<=v<=1:
                r=(a+v*ex)*dx+(c+v*ez-cz)*dz
                if r>0:hits.append(r)
        need(hits,"archival scalp exists in relevant sampled plane")
        gaps.append(h-max(hits))
    return summary(gaps,skip)

def clothes(m):
    allj=tris(m["Jacket_Teal"])
    chest=[q for q in allj if min(p[1] for p in q)<1.491 and max(p[1] for p in q)>.1 and
                                  max(abs(p[0]) for p in q)<.165 and max(p[2] for p in q)>.067]
    def lookup(x,y):
        results=[]
        for a,b,c in chest:
            if not min(a[0],b[0],c[0])<=x<=max(a[0],b[0],c[0]):continue
            if not min(a[1],b[1],c[1])<=y<=max(a[1],b[1],c[1]):continue
            det=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
            if abs(det)<1e-9:continue
            u=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/det
            v=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/det
            if min(u,v,1-u-v)>=-1e-6:results.append(u*a[2]+v*b[2]+(1-u-v)*c[2])
        return results
    proof={}
    for name in ("Shirt_Canvas","Jacket_Inset"):
        gaps=[];skip=0
        for x,y,z in samples(tris(m[name])):
            if y<1.315:continue
            hit=lookup(x,y)
            if hit:gaps.append(z-max(hit))
            else:skip+=1
        proof[name]=summary(gaps,skip)
    po,idx,_=m["Jacket_Teal"]
    proof["sleeve_apex_y_m"]=[round(max(p[1] for f in g for p in f),7)
      for g in groups(po,idx)
      if max(p[0] for f in g for p in f)-min(p[0] for f in g for p in f)>.27 and
         any(abs(p[0])>.5 for f in g for p in f)]
    return proof

def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    old_freeze=(OLD/"freeze-manifest.json").read_bytes();need(sha(old_freeze)==OLD_MANIFEST,"exact predecessor author freeze")
    for n,q in json.loads(old_freeze)["files"].items():
        p=OLD/n;need(p.stat().st_size==q["bytes"] and sha(p.read_bytes())==q["sha256"],"v1 original files untouched")
    r=(ROOT/"src/rig-contract.json").read_bytes()
    need(sha(r)==RIG_PIN and r==(OLD/"src/rig-contract.json").read_bytes(),"rig and proxy exactly unchanged")
    g="asset/original_adult_neutral_a.glb"
    x,y=(OLD/g).read_bytes(),(ROOT/g).read_bytes()
    need(sha(x)==OLD_PIN and sha(y)==CURRENT_PIN,"exact neutral base and visual-only successor")
    d0,b0=unpack_glb(x);d1,b1=unpack_glb(y)
    n0=d0["skins"][0];n1=d1["skins"][0]
    need(d0["nodes"]==d1["nodes"] and
         {k:n0[k] for k in ("skeleton","joints","name")}=={k:n1[k] for k in ("skeleton","joints","name")} and
         read(d0,b0,n0["inverseBindMatrices"],"MAT4",5126)==read(d1,b1,n1["inverseBindMatrices"],"MAT4",5126),
         "exact root 32 nodes, art slots, inverse bind and joint order preserved")
    m0,m1=material_info(d0,b0),material_info(d1,b1)
    changed=sorted(n for n in m0 if m0[n][2]!=m1[n][2]);unchanged=sorted(set(m0)-set(changed))
    need(set(m0)==set(m1) and d0["materials"]==d1["materials"] and
         changed==["Hair_Base","Jacket_Inset","Jacket_Seam","Jacket_Teal","Shirt_Canvas"],
         "only named groom and jacket overlays/sleeve mesh bytes changed; all skin and rest art intact")
    s0,s1=scalp(m0),scalp(m1)
    need(s0["sample_count"]>=1400 and s1["sample_count"]>=1400 and
         s0["intersections_deeper_than_1mm"]>100 and s1["intersections_deeper_than_1mm"]==0 and
         s1["minimum_m"]>.002,"scalp still clipped within sampled rest shell")
    c0,c1=clothes(m0),clothes(m1)
    need(len(c0["sleeve_apex_y_m"])==len(c1["sleeve_apex_y_m"])==2 and
         min(c0["sleeve_apex_y_m"])-max(c1["sleeve_apex_y_m"])>.017,
         "both separated shoulder peaks actually reduced")
    for name in ("Shirt_Canvas","Jacket_Inset"):
        need(c0[name]["intersections_deeper_than_1mm"]>0 and c1[name]["intersections_deeper_than_1mm"]==0 and
             c1[name]["minimum_m"]>.0005,"collar insert and lapel must remain outside the exact jacket shell")
    print(json.dumps({"schema":"orom.lr130.original-adult-neutral-visual-polish-compare/1",
       "predecessor":OLD_PIN,"candidate":CURRENT_PIN,"rig_contract_sha256":RIG_PIN,
       "changed_primitive_buffers":changed,"unchanged_primitive_buffers":unchanged,
       "all_material_parameters_and_exact_21_joint_identity_8_slots_32_nodes_unchanged":True,
       "surface_sampling_scope":"finite independent neutral-rest samples, not collision, dynamically fitted clothes or mesh topology guarantees",
       "scalp":{"v1":s0,"v1_1":s1},"jacket":{"v1":c0,"v1_1":c1}},indent=2,sort_keys=True,allow_nan=False))
if __name__=="__main__":main()
