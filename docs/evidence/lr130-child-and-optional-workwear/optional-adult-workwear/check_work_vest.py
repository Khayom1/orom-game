#!/usr/bin/env python3
"""Fixed original adult proof: exact replacement, fresh geometry, bounded CPU fit."""
from hashlib import sha256
from math import cos,hypot,isfinite,pi,radians,sin
from pathlib import Path
from struct import unpack_from
from types import ModuleType
import json,sys

ROOT=Path(__file__).resolve().parent
BUILDER_PIN="5d3e544f5f98eda2d2b030d83706317ae1d626cf2c5115fa300e67e259f63a7b"
BASE_DRAWS=23
TAU=2*pi
UNIT=(0.,0.,0.,1.)
ZERO=(0.,0.,0.)


def strict(ok,msg):
    if not ok:raise SystemExit(msg)


def package(b):
    a=ModuleType("exact_work_vest_builder")
    strict(sha256(b).hexdigest()==BUILDER_PIN,"exact new layer author source")
    exec(compile(b,"build_work_vest.py","exec"),a.__dict__)
    return a


def rs(mod,d,b,i):
    a=d["accessors"][i]
    ct={5121:"B",5123:"H",5126:"f"}[a["componentType"]]
    ac={"SCALAR":1,"VEC3":3,"VEC4":4,"MAT4":16}[a["type"]]
    y=mod.raw_accessor(d,b,i)
    step={"B":1,"H":2,"f":4}[ct]*ac
    strict(len(y)==a["count"]*step,"exact tight accessor width")
    return tuple(unpack_from("<"+ct*ac,y,z) for z in range(0,len(y),step))


def rmesh(m,d,b,p):
    return ({label:rs(m,d,b,i) for label,i in p["attributes"].items()},
        tuple(i[0] for i in rs(m,d,b,p["indices"])))


def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def scl(a,q):return tuple(x*q for x in a)
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def mag(a):return hypot(*a)
def qr(a,v):
    q=a[:3];c=cross(q,v)
    return add(v,scl(add(scl(c,a[3]),cross(q,c)),2.))
def qc(a,b):
    x=a[:3];y=b[:3]
    return (*add(add(scl(y,a[3]),scl(x,b[3])),cross(x,y)),a[3]*b[3]-dot(x,y))
def angle(a,deg):
    r=radians(deg)*.5;n=[0.,0.,0.]
    n[a]=sin(r)
    return (*n,cos(r))


def table_tri(points,ids):
    return [tuple(points[k] for k in ids[i:i+3]) for i in range(0,len(ids),3)]


def segment(p,axis,cut):
    result=[]
    for a,b in zip(p,(p[1],p[2],p[0])):
        if (a[axis]<cut<b[axis]) or (b[axis]<cut<a[axis]):
            t=(cut-a[axis])/(b[axis]-a[axis])
            result.append(add(a,scl(sub(b,a),t)))
    return result if len(result)==2 else None


def radius_at(tris,axis,cut,x,y,t):
    center=(x,y);u=(cos(t),sin(t));inside=[]
    axes=tuple(z for z in range(3) if z!=axis)
    for tri in tris:
        v=segment(tri,axis,cut)
        if v is None:continue
        a,b=([q[z]-center[i] for i,z in enumerate(axes)] for q in v)
        v0=a[0]*u[1]-a[1]*u[0];v1=b[0]*u[1]-b[1]*u[0]
        if v0*v1>=0:continue
        f=v0/(v0-v1)
        r=dot(add(a,scl(sub(b,a),f)),u)
        if r>=0:inside.append(r)
    return max(inside) if inside else None


def build_proof(mod,wardrobe,dressed,receipt):
    expected_w,expected_d,expected_receipt=mod.build()
    strict((wardrobe,dressed,receipt)==(expected_w,expected_d,expected_receipt),"deterministic geometry/GLB build")
    result={}
    track={}
    def p(column,msg,x):
        strict(x,column+"/"+msg)
        track[column]=track.get(column,0)+1
    orig,r=mod.snapshot()
    a,b=mod.decode(orig);w,wb=mod.decode(wardrobe);d,db=mod.decode(dressed)
    skinidx=a["skins"][0]["inverseBindMatrices"]
    p("rig","exact node signatures preserve 8 fixed attachments",w["nodes"]==d["nodes"]==a["nodes"] and
      len(a["nodes"])==32 and len([x for x in a["nodes"] if x["name"].startswith("Anchor_")])==8)
    for g,y in ((w,wb),(d,db)):
        sk=g["skins"][0]
        p("rig","exact joint order + inverse bind bytes",
           sk["joints"]==a["skins"][0]["joints"] and sk["skeleton"]==a["skins"][0]["skeleton"] and
           len(sk["joints"])==21 and len(mod.raw_accessor(a,b,skinidx))==1344 and
           mod.raw_accessor(a,b,skinidx)==mod.raw_accessor(g,y,sk["inverseBindMatrices"]))
        used={x for t in g["meshes"][0]["primitives"] for x in t["attributes"].values()}|{t["indices"] for t in g["meshes"][0]["primitives"]}|{sk["inverseBindMatrices"]}
        p("dense_buffer","no dead original cloth accessors",used==set(range(len(g["accessors"]))) and len(g["accessors"])==len(g["bufferViews"]))
        p("source_only","no remote geometry, pose clips, external resources, actor or physics effect",
          not g.get("animations") and not g.get("extensions") and "uri" not in g["buffers"][0] and
          all(g["extras"][k] is False for k in ("mounts_over_stock","collision_registered","actual_cloth_simulation","fictional_actor_assigned")))
    living={a["materials"][z["material"]]["name"]:z for z in a["meshes"][0]["primitives"]
            if a["materials"][z["material"]]["name"] not in mod.DROP}
    kept={d["materials"][z["material"]]["name"]:z for z in d["meshes"][0]["primitives"][:-1]}
    p("replacement","no overlay of original cloth, all other materials unchanged and one new draw",
       living.keys()==kept.keys() and len(kept)==15 and len(w["materials"])==1 and len(d["materials"])==16 and
       len(d["meshes"][0]["primitives"])==16 and len(w["meshes"][0]["primitives"])==1)
    for name,ov in living.items():
        nv=kept[name]
        def content(g,data,p):
            return ({k:(g["accessors"][i]["componentType"],mod.raw_accessor(g,data,i)) for k,i in p["attributes"].items()},
                    mod.raw_accessor(g,data,p["indices"]),g["materials"][p["material"]])
        p("retained_mesh_bytes",name,content(a,b,ov)==content(d,db,nv))
    ga,gi=rmesh(mod,w,wb,w["meshes"][0]["primitives"][0])
    da,di=rmesh(mod,d,db,d["meshes"][0]["primitives"][-1])
    p("garment","standalone byte-equivalent geometry to dressed",
       ga==da and gi==di and set(ga)=={"POSITION","NORMAL","COLOR_0","JOINTS_0","WEIGHTS_0"})
    positions=ga["POSITION"];colors=ga["COLOR_0"];weights=ga["WEIGHTS_0"];belongs=ga["JOINTS_0"]
    norms=ga["NORMAL"]
    for v,n,col,j,ww in zip(positions,norms,colors,belongs,weights):
        p("weights_normals","finite four-index primitive",len(j)==len(ww)==4 and max(j)<21 and
          min(ww)>=0 and abs(sum(ww)-1)<8e-8 and all(isfinite(t) for t in (*v,*n)) and abs(mag(n)-1)<8e-8 and col[3]==255)
    p("garment","visible palette, upper garment only, uint16 triangles",
       len(set(colors))>=25 and min(x[1] for x in positions)>.96 and max(x[1] for x in positions)<1.51 and
       max(gi)<len(positions)<65536 and len(gi)//3==receipt["new_garment_triangles"]==2010)
    t=table_tri(positions,gi)
    def ar(p):
        return mag(cross(sub(p[1],p[0]),sub(p[2],p[0])))*.5
    ds=[ar(x) for x in t]
    p("garment","no zero-area apparel triangles",min(ds)>1e-7)
    skin=rmesh(mod,a,b,living["Skin_Warm"])
    bare=table_tri(skin[0]["POSITION"],skin[1])
    collar_count=receipt["parts"]["linen_shirt_and_collar"]["triangles"]
    rest_neck=[]
    excluded=0
    # Contour check against actual retained neckline mesh, not authored scalar bounds alone.
    for h in (1.471,1.4795,1.4845,1.4905,1.4965):
        for k in range(36):
            theta=TAU*(k+.37)/36
            x0=radius_at(bare,1,h,0.,.002,theta)
            x1=radius_at(t[:collar_count],1,h,0.,.002,theta)
            if x0 is None or x1 is None:
                excluded+=1;continue
            rest_neck.append(x1-x0)
    p("neutral_neck_fit","dense neck slices with visible positive clearance",len(rest_neck)>=165 and min(rest_neck)>.001)
    sleeves={}
    for k,side in ((1,"L"),(-1,"R")):
        row=receipt["parts"]["woven_shirt_sleeve_"+side]
        tslice=t[row["triangle_offset"]:row["triangle_offset"]+row["triangles"]]
        vals=[];absent=0
        for x in (.548,.555,.561):
            for h in range(36):
                theta=TAU*(h+.37)/36
                y=1.200-.65*(x-.555)
                skinrad=radius_at(bare,0,k*x,y,.007,theta)
                sleeve=radius_at(tslice,0,k*x,y,.007,theta)
                if skinrad is None or sleeve is None:
                    absent+=1;continue
                vals.append(sleeve-skinrad)
        p("neutral_wrist_boundary","paired rays, no pass extrapolated",len(vals)>=40 and min(vals)>.001)
        sleeves[side]={"paired_rays":len(vals),"unmatched_rays":absent,
                       "min_clearance_m":round(min(vals),7),"max_clearance_m":round(max(vals),7),
                       "interpenetration_over_1mm_rays":sum(x<-.001 for x in vals)}
    pose_choices={"rest":{},"left_reach":{"Shoulder.L":[(2,-4)],"UpperArm.L":[(0,-9)],"Forearm.L":[(0,-14)]},
                 "right_reach":{"Shoulder.R":[(2,4)],"UpperArm.R":[(0,9)],"Forearm.R":[(0,14)]},
                 "small_torso_turn":{"Chest":[(1,6)],"Spine":[(2,3)],"Head":[(1,-7)]}}
    node_ids={x["name"]:i for i,x in enumerate(w["nodes"])}
    parent={j:i for i,v in enumerate(w["nodes"]) for j in v.get("children",[])}
    bind=rs(mod,w,wb,w["skins"][0]["inverseBindMatrices"])
    bp={k:tuple(x[12:15]) for k,x in enumerate(bind)}
    skinj=w["skins"][0]["joints"]
    poses={}
    for key,choice in pose_choices.items():
        absolutes={}
        for i,n0 in enumerate(w["nodes"]):
            xyz=tuple(n0.get("translation",ZERO));q=UNIT
            for axis,degrees in choice.get(n0["name"],[]):
                q=qc(q,angle(axis,degrees))
            if i in parent:
                px,pq=absolutes[parent[i]];xyz=add(px,qr(pq,xyz));q=qc(pq,q)
            absolutes[i]=xyz,q
        points=[]
        for point,js,ws in zip(positions,belongs,weights):
            pos=ZERO
            for j,wgt in zip(js,ws):
                if wgt>0:
                    xyz,q=absolutes[skinj[j]]
                    pos=add(pos,scl(add(xyz,qr(q,add(point,bp[j]))),wgt))
            points.append(pos)
        seam=[ar(x) for x in table_tri(points,gi)]
        ratios=[a/b for a,b in zip(seam,ds)]
        max_shift=max(mag(sub(x,y)) for x,y in zip(points,positions))
        if key=="rest":p("cpu_static_pose","rest LBS reproduce glTF coordinates",max_shift<1e-7)
        else:p("cpu_small_pose","actual deform, finite triangle areas without gross loss",max_shift>.01 and
               .3<min(ratios)<=max(ratios)<2.2 and all(isfinite(x) for x in ratios))
        p("cpu_scope","pose did not move scene/rig root",all(absolutes[node_ids[k]]==(ZERO,UNIT) for k in ("Character","Rig")))
        poses[key]={"max_vertex_shift_m":round(max_shift,7),"smallest_area_ratio":round(min(ratios),7),
                    "largest_area_ratio":round(max(ratios),7),"samples_vertices":len(points),
                    "samples_triangles":len(ratios),"exact_local_gltf_joint_angles_degrees":choice}
    p("budgets","review model shrinks without dropping retained triangles",len(dressed)<len(orig) and
       len(wardrobe)<80000 and receipt["new_garment_vertices"]<receipt["removed_garment_vertices"] and
       receipt["new_garment_triangles"]<receipt["removed_garment_triangles"] and
       len(d["meshes"][0]["primitives"])<BASE_DRAWS)
    result={"schema":"orom.lr130.adult-vest-modular-portable-proof/1","checks":track,"checks_total":sum(track.values()),
        "exact_builder_sha256":BUILDER_PIN,"base_glb_sha256":mod.SOURCE_PIN,"rig_contract_sha256":mod.RIG_PIN,
        "parts":receipt["parts"],"garment_standalone_sha256":mod.sha(wardrobe),"dressed_review_sha256":mod.sha(dressed),
        "retained_primitives_byte_exact":15,"original_and_candidate_total_glb_bytes":[len(orig),len(dressed)],
        "garment_bytes":len(wardrobe),"original_and_candidate_total_draw_primitives":[23,16],
        "neck_rest":{"paired_radial_samples":len(rest_neck),"unmatched_excluded":excluded,
                     "minimum_clearance_m":round(min(rest_neck),7),"maximum_clearance_m":round(max(rest_neck),7)},
        "wrist_rest":sleeves,"controlled_cpu_pose_skinning":poses,"status":"PASS_DRESSED_VISUAL_REVIEW_FIXTURE_ONLY",
        "limits":["replaces upper outfit; new garment shell and existing retained skin were compared only in sampled rest sections",
                  "wrist measurements are diagnostic; unmatched rays excluded; any signed negative distances are reported",
                  "controlled modest LBS pose stretching only, no all-pose cloth/body self-collision result",
                  "same exact adult reference only; no hair stacking, elder/youth, actor assignment, runtime or FPS claims"],
        "effect_flags":{"actual_actor_assigned":False,"actual_cloth_or_physics_simulated":False,
                        "stock_or_device_used":False,"public_or_runtime_patch":False}}
    return result


def main():
    builder=package((ROOT/"build_work_vest.py").read_bytes())
    a=ROOT/"asset"
    r=build_proof(builder,(a/"work_vest_shirt_modular.glb").read_bytes(),
        (a/"work_vest_on_exact_adult_review.glb").read_bytes(),json.loads((a/"build-receipt.json").read_bytes()))
    print(json.dumps(r,sort_keys=True,indent=2))


if __name__=="__main__":main()
