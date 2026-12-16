#!/usr/bin/env python3
"""Read-only evidence from exact LR-065 paired GLBs on #64. Stdlib."""
import argparse
from collections import Counter,defaultdict
from hashlib import sha1,sha256
from itertools import product
import json
import math
from pathlib import Path
import struct
import sys

STOCK="bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c"
PINS={
    "hurdle_near.glb": "b0ee61d29640b57f3d69133f5261bef292fc4436",
    "hurdle_far.glb": "0a1fcb9a417dc2b1938d0e463e6950299bbb3ab1",
    "gate_near.glb": "73da3048bbb8dd18e6fa6cbb5483b35b527ae09e",
    "gate_far.glb": "0658d48f6b2917be0d8ef4265f8e63a660542a3a",
    "inventory.json": "7b544652602e5da8b89a36546b82d82aaee5f287"
}
ROOT_PATH="assets/rural/reference_pack_lr053/lr061/timber"
R=.29
H=1.74
HERE=Path(__file__).resolve().parent
EPS=3e-7
GUARD=.001


def need(ok,msg):
    if not ok:raise ValueError(msg)


def gj(b):return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def sha(b):return sha256(b).hexdigest()
def js(v):return (json.dumps(v,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
def add(a,b):return tuple(u+v for u,v in zip(a,b))
def sub(a,b):return tuple(u-v for u,v in zip(a,b))
def mul(a,k):return tuple(u*k for u in a)
def dot(a,b):return sum(u*v for u,v in zip(a,b))
def norm(a):return math.sqrt(dot(a,a))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def box(p):return tuple(zip(*((min(v),max(v)) for v in zip(*p))))
def rounded(d):return tuple(round(v,9) for v in d)
def eq(a,b,tol=2e-6):return all(abs(x-y)<=tol for x,y in zip(a,b))


def read(root,f):
    b=(root/f).read_bytes()
    need(gj(b)==PINS[f],"wrong frozen timber input "+f)
    return b


def mesh(b):
    need(struct.unpack_from("<4sII",b)==(b"glTF",2,len(b)),"GLB header")
    n,tag=struct.unpack_from("<I4s",b,12)
    need(tag==b"JSON","JSON chunk")
    j=json.loads(b[20:20+n])
    sz,tag=struct.unpack_from("<I4s",b,20+n)
    need(tag==b"BIN\0" and n+28+sz==len(b) and j["buffers"]==[{"byteLength":sz}],"binary")
    need(j["scene"]==0 and j["scenes"]==[{"nodes":[0]}] and len(j["nodes"])==1 and
         set(j["nodes"][0])=={"mesh","name"} and j["nodes"][0]["mesh"]==0 and len(j["meshes"])==1,
         "affine transformation outside asset scope")
    body=memoryview(b)[28+n:]
    p,=j["meshes"][0]["primitives"]
    need(len(j["materials"])==1 and not ({"images","textures","animations","extensions","skins"}&j.keys())
         and p.get("mode",4)==4,"stock opaque visual-only format")
    def attr(i,fmt,ct,size):
        a=j["accessors"][i];v=j["bufferViews"][a["bufferView"]]
        need(a["componentType"]==ct and a["type"]==size and v["buffer"]==0 and "sparse" not in a,
             "not exact source accessor")
        step=v.get("byteStride",struct.calcsize(fmt));o=v.get("byteOffset",0)+a.get("byteOffset",0)
        return [struct.unpack_from(fmt,body,o+j*step) for j in range(a["count"])]
    pts=attr(p["attributes"]["POSITION"],"<3f",5126,"VEC3")
    idx=[k for k, in attr(p["indices"],"<H",5123,"SCALAR")]
    need(set(idx)==set(range(len(pts))) and len(idx)%3==0 and all(math.isfinite(x) for p in pts for x in p),"source vertices")
    return [tuple(pts[j] for j in idx[i:i+3]) for i in range(0,len(idx),3)]


def components(triangles):
    # The authored clumps are body pieces connected at vertices, separate even
    # where they intentionally overlap in space. Do not weld a coarse hull.
    parent=list(range(len(triangles)))
    def find(k):
        while parent[k]!=k:
            parent[k]=parent[parent[k]]
            k=parent[k]
        return k
    arena={}
    for i,t in enumerate(triangles):
        for p in t:
            p=tuple(round(x,7) for x in p)
            if p in arena:
                a,b=find(i),find(arena[p])
                if a!=b:parent[max(a,b)]=min(a,b)
            else:arena[p]=i
    roots=defaultdict(list)
    for i,t in enumerate(triangles):roots[find(i)].append((i,t))
    return [roots[k] for k in sorted(roots)]

AXES=((1.,0.,0.),(0.,1.,0.),(0.,0.,1.))


def pitch_axes(u,v):
    w=sub(v,u);w=(w[0],w[1],0)
    m=norm(w)
    need(m>EPS,"coincident structural axis")
    x=mul(w,1/m);y=(-x[1],x[0],0.);z=(0.,0.,1.)
    need(abs(dot(cross(x,y),z)-1)<EPS,"left-handed frame")
    return (x,y,z)


def group_record(entry):
    return tuple((i,t) for i,t in entry)


def bounding(entry):
    return box(q for _,t in entry for q in t)


def section(t,x,side):
    # Exact closed half-space x<=0 or x>=0. A crossing rail triangle
    # belongs to both convex piece colliders only via its clipped fragment.
    s=[]
    def v(q):return side*(q[0]-x)
    for a,b in zip(t,t[1:]+t[:1]):
        fa,fb=v(a),v(b)
        if fa<=0:s.append(a)
        if (fa<=0)!=(fb<=0):s.append(add(a,mul(sub(b,a),fa/(fa-fb))))
    return s


def partition_hurdle(groups):
    out=defaultdict(list);ids={}
    B=[(g,*bounding(g)) for g in groups]
    rails=sorted((r for r in B if r[2][0]-r[1][0]>2),key=lambda r:r[1][1])
    posts=sorted((r for r in B if r[2][1]-r[1][1]>.90),key=lambda r:r[1][0])
    need(len(rails)==2 and len(posts)==8,"hurdle structural pieces changed")
    anchor=[.5*(r[1][0]+r[2][0]) for r in posts]
    base={r[0][0][0]:i for i,r in enumerate(posts)}
    railid={r[0][0][0]:i for i,r in enumerate(rails)}
    for g,lo,hi in B:
        k=g[0][0]
        if k in railid:
            for side in (-1,1):
                label="rail_%d_%s"%(railid[k]+1,"left" if side==1 else "right")
                out[label].extend(n for i,t in g for n in section(t,0,side))
                ids.setdefault(k,{0,1})
        else:
            i=base.get(k,min(range(len(anchor)),key=lambda x:abs((lo[0]+hi[0])/2-anchor[x])))
            need(abs((lo[0]+hi[0])/2-anchor[i])<.095,"loose binding not part of verified post")
            out[f"post_{i+1:02d}"].extend(n for j,t in g for n in t)
            ids[k]=i
    need(len(out)==12 and len(ids)==len(groups),"hurdle component coverage")
    return out


def partition_gate(groups):
    out=defaultdict(list);ids=set()
    B=[(g,*bounding(g)) for g in groups]
    planks=sorted((r for r in B if r[2][1]-r[1][1]>1.1 and r[2][0]-r[1][0]<.14),key=lambda r:r[1][0])
    need(len(planks)==9,"the nine slats must match")
    plank={r[0][0][0]:i for i,r in enumerate(planks)}
    for g,lo,hi in B:
        k=g[0][0];xm=hi[0]-lo[0];ym=hi[1]-lo[1]
        if k in plank:
            label=f"slat_{plank[k]+1:02d}"
        elif xm>1.1 and ym>.74:
            label="diagonal_brace"
        elif hi[1]<.28:
            label="lower_crossbar_and_joinery"
        elif lo[1]>.95:
            label="upper_crossbar_and_joinery"
        elif lo[0]>.40 and .65<lo[1]<hi[1]<.73:
            label="latch_and_knob"
        else:
            raise ValueError("unassigned unverified gate component "+str((lo,hi)))
        out[label].extend(n for i,t in g for n in t)
        ids.add(k)
    need(len(out)==13 and len(ids)==len(groups),"gate component coverage")
    return out


def install_shape(name,pts,axes):
    local=[tuple(dot(p,v) for v in axes) for p in pts]
    bo=box(local)
    lo,hi=bo
    # Floor/ground bury is deliberate. Never chop off original buried ends.
    a=[math.floor((q-GUARD)*1e6)/1e6 for q in lo]
    b=[math.ceil((q+GUARD)*1e6)/1e6 for q in hi]
    center=tuple((q+r)/2 for q,r in zip(a,b))
    c=tuple(sum(v[k]*o for v,o in zip(axes,center)) for k in range(3))
    record={"name":name,"kind":"box","center_m":rounded(c),
            "half_extents_m":tuple(round((h-l)/2,9) for h,l in zip(b,a)),
            "local_axis_columns":[rounded(v) for v in axes]}
    need(all(in_shape(p,record) for p in pts),"tight colliders must enclose associated full mesh")
    return record


def in_shape(pt,q,tol=EPS):
    v=sub(pt,q["center_m"])
    return all(abs(dot(v,a))<=r+tol for a,r in zip(q["local_axis_columns"],q["half_extents_m"]))


def endpoint_gap(p,which,fx):
    a=max(0,abs(p[0]-fx))
    b=max(0,R-p[1],p[1]-(H-R))
    c=max(0,abs(p[2])-.25)
    return math.sqrt(a*a+b*b+c*c)-R


def near_path(parts,shape,legacy,x):
    # Swept stationary-height upright capsule over the local test plane.
    # Its spine sweeps x=fixed, y=R..H-R, z=-.25..+.25.  Distance from
    # real source triangle vertices/centroids to this rectangle is exact.
    old_span=(legacy["center_m"][0]-legacy["size_m"][0]/2,legacy["center_m"][0]+legacy["size_m"][0]/2)
    ox=max(0.,old_span[0]-x,x-old_span[1])-R
    need(ox>.015,"old nominal hint is not absent at the witness")
    out={}
    for lod,triangles in parts.items():
        candidates=[]
        for i,t in enumerate(triangles):
            for p in (*t,tuple(sum(v)/3 for v in zip(*t))):
                g=endpoint_gap(p,lod,x)
                if g<0:candidates.append((g,i,p))
        need(candidates,"actual body-contact witness not found")
        g,i,p=min(candidates)
        owners=[q["name"] for q in shape if in_shape(p,q)]
        need(g<-.009 and owners,"replacement misses the actual contacted portion")
        out[lod]={"actual_triangle_zero_based":i,"point_on_rendered_triangle_m":rounded(p),
                  "capsule_penetration_at_witness_mm":round(-g*1000,6),
                  "matching_fixed_proxy_parts":owners}
    return {"fictional_center_sweep_m":[[x,0,-.25],[x,0,.25]],"model_radius_m":R,"standing_height_m":H,
            "legacy_nominal_hint_clear_gap_mm":round(1000*ox,6),"lod":out}


def line_tri(a,b,s):
    v=sub(b,a);p,q,r=s;d=sub(q,p);f=sub(r,p);h=cross(v,f);det=dot(d,h)
    if abs(det)<1e-10:return False
    st=sub(a,p);u=dot(st,h)/det;sv=cross(st,d);w=dot(v,sv)/det
    if min(u,w,1-u-w)<-EPS:return False
    t=dot(f,sv)/det
    return 0<=t<=1


def line_box(a,b,p):
    q=tuple(dot(sub(a,p["center_m"]),v) for v in p["local_axis_columns"])
    v=tuple(dot(sub(b,a),h) for h in p["local_axis_columns"])
    st,fin=0.,1.
    for x,d,s in zip(q,v,p["half_extents_m"]):
        if abs(d)<1e-12:
            if abs(x)>s+EPS:return False
        else:
            c,e=sorted(((-s-x)/d,(s-x)/d))
            st=max(st,c);fin=min(fin,e)
            if st>fin:return False
    return True


def positive_and_negative(prop,w,shapes,hint):
    legacy={"center_m":hint["center_m"],"half_extents_m":[v/2 for v in hint["size_m"]],
            "local_axis_columns":AXES}
    open_probes={"hurdle":{"air_between_lower_upper_rails_at_center":(0.,.52),
                            "air_above_short_inner_post":(-.175,1.08)},
                 "gate":{"slat_gap":(.0735,.39),"air_above_outer_arch":(.587,1.40)}}[prop]
    r={}
    for name,(x,y) in open_probes.items():
        a=(x,y,-.30);b=(x,y,.30)
        need(not any(line_tri(a,b,t) for m in w.values() for t in m),"unexpected actual mesh in diagnostic open gap")
        need(not any(line_box(a,b,s) for s in shapes),"new collider fills verified open gap")
        if prop=="hurdle" and "between" in name:
            need(line_box(a,b,legacy),"old broad hint control")
        r[name]={"ray_x_y_m":[x,y],"near_and_far_visual_clear":True,"new_fixed_clear":True,
                 "old_hint_hit":line_box(a,b,legacy)}
    # A single broad union box would remove actual high exterior air in both pairs.
    q=shapes[:]
    corners=[rect(q0,v) for q0 in q for v in product((-1,1),repeat=3)]
    broad=install_shape("deliberately_bad_full_aabb",corners,AXES)
    x,y=next(reversed(open_probes.values()))
    need(line_box((x,y,-.3),(x,y,.3),broad),"broad merged false obstacle not shown")
    return r


def rect(q,c):
    a=q["center_m"]
    return tuple(a[k]+sum(q["local_axis_columns"][j][k]*q["half_extents_m"][j]*c[j] for j in range(3)) for k in range(3))


def compare_budget(lods,entries):
    b={}
    for k,t in lods.items():
        need(len(t)==entries[k]["triangles"],"source budgets changed")
        b[k]={"triangles":len(t),"bytes":entries[k]["bytes"],"visual_glb_unchanged":True,"sha256":entries[k]["sha256"]}
    return b

def rays_only_near(prop,meshes,shapes):
    routes=((( -1.16,.29,.089),(-.91,.29,.089)),) if prop=="hurdle" else (
        ((-.689,1.075,-.25),(-.689,1.075,.25)),((-.689,.177,-.25),(-.689,.177,.25)))
    res=[]
    for a,b in routes:
        near=[i for i,t in enumerate(meshes["near"]) if line_tri(a,b,t)]
        far=[i for i,t in enumerate(meshes["far"]) if line_tri(a,b,t)]
        proxies=[q["name"] for q in shapes if line_box(a,b,q)]
        need(near and not far and proxies,"visual/physics discrepancy not supported by both binary streams")
        res.append({"segment_m":[a,b],"actual_near_triangle_ids":near,
          "actual_far_triangle_ids":far,"retained_fixed_proxies":proxies,
          "implication":"near required while this detail/approach is perceivable; do not alter blockers with LOD"})
    return res


RISKS=("occupancy_or_touch_possible","approach_or_camera_sweep_possible","near_detail_may_be_visible",
       "state_or_occlusion_uncertain","quiet_with_validated_near_readmission_lead")


def selection(g,resident,matched,native):
    need(set(g)==set(RISKS) and all(x is None or type(x) is bool for x in g.values()),"unsafe guard input")
    need(type(resident) is bool and type(matched) is bool and type(native) is bool,"unsafe state input")
    if not matched:return "DEFER_WRONG_PAIR"
    if native and all(g[k] is False for k in RISKS[:-1]) and g[RISKS[-1]] is True:
        return "FAR_TRIAL_CANDIDATE_ONLY"
    return "NEAR" if resident else "DEFER_NEW_OR_RETAIN_LAST_PROVEN_NEAR"


def prove_selection():
    states=0
    for v in product((True,False,None),repeat=5):
        g=dict(zip(RISKS,v))
        for resident,matched,native in product((True,False),repeat=3):
            y=selection(g,resident,matched,native)
            good=(v==(False,False,False,False,True) and native and matched)
            need((y=="FAR_TRIAL_CANDIDATE_ONLY")==good,"oracle failure")
            need(matched or y=="DEFER_WRONG_PAIR","bad pair escaped")
            states+=1
    return states


def transformed_box(q,th,pos):
    p=q["center_m"]
    def spin(r):return (r[0]*math.cos(th)+r[2]*math.sin(th),r[1],-r[0]*math.sin(th)+r[2]*math.cos(th))
    return dict(q,center_m=add(spin(p),pos),local_axis_columns=[spin(v) for v in q["local_axis_columns"]]),spin


def negatives(prop,shapes,meshes,proxy,near_only):
    wrong=next(iter(near_only))
    a,b=map(tuple,wrong["segment_m"])
    good=[q for q in shapes if line_box(a,b,q)]
    need(good,"near-only tested body guard lacks matching part")
    c=wrong["retained_fixed_proxies"][0]
    cut=[q for q in shapes if q["name"]!=c]
    need(not any(line_box(a,b,q) for q in cut),"deleted proximal shape was not detected")
    hazard=(1.34,0,.0) if prop=="hurdle" else (-.961,0.,0.)
    maybe=[q for q in shapes if q["name"] in
           ("rail_1_right","upper_crossbar_and_joinery")][0]
    # Rigid pose invariance for boundary contacts; local bounds must follow
    # one transform, not a world axis hint. Checked independently of visuals.
    for yaw in (-37,0,90,180):
        at=(2.,-.2,-5.)
        q,spin=transformed_box(maybe,math.radians(yaw),at)
        for p in [rect(maybe,v) for v in product((-1,1),repeat=3)]+[hazard]:
            need(in_shape(p,maybe)==in_shape(add(spin(p),at),q),"rigid pose lost collider identity")
    good={k:(i==4) for i,k in enumerate(RISKS)}
    out={}
    for k in ("approach_or_camera_sweep_possible","near_detail_may_be_visible",RISKS[-1]):
        bad={**good,k:None}
        need(selection(bad,True,True,True)=="NEAR","unknown guard downgraded")
        need(selection(bad,False,True,True)=="DEFER_NEW_OR_RETAIN_LAST_PROVEN_NEAR","silent far fallback")
        out[k]="unknown_near_or_defer"
    need(selection(good,True,False,True)=="DEFER_WRONG_PAIR","wrong input accepted")
    need(selection(good,True,True,False)=="NEAR","native mode opened from source proof")
    out.update({"omitted_lod_sensitive_proxy":c,"rigid_pose_witness_yaw_deg":[-37,0,90,180],
                "explicit_gate_or_hurdle_dynamic_animation":"unsupported"})
    return out


def clear_boundary_side(prop,q):
    x=1.44 if prop=="hurdle" else -1.03
    gap=max(0,q[0][0]-x,x-q[1][0])-R
    need(gap>.035,"new boundary boxes crowd the clear-side witness")
    return {"center_x_m":x,"min_clearance_to_all_fixed_parts_mm":round(gap*1000,6)}
    

def build(stock):
    original=read(stock,"inventory.json"); data=json.loads(original)
    need(data["units"]=="metres" and data["up"]=="+Y","frozen scene axes")
    assets={};proof={}
    for prop,func,x in (("hurdle",partition_hurdle,1.34),("gate",partition_gate,-.961)):
        legacy=data["assets"][prop];lod={}
        for k in ("near","far"):
            name=f"{prop}_{k}.glb"
            b=read(stock,name);need(sha(b)==legacy["lod"][k]["sha256"] and len(b)==legacy["lod"][k]["bytes"],
                                   "accepted asset physical identity")
            lod[k]=mesh(b)
        parts={k:func(components(v)) for k,v in lod.items()}
        need(set(parts["near"])==set(parts["far"]),"unequal logical structural pieces")
        shapes=[install_shape(name,parts["near"][name]+parts["far"][name],
                      pitch_axes((-.565,.26,.009),(.562,.992,.009)) if name=="diagonal_brace" else AXES)
                      for name in sorted(parts["near"])]
        # Connected source pieces and both half-polygons are each wholly inside
        # their paired fixed shapes. Convexity then covers more than vertices.
        coverage={k:len(v) for k,v in lod.items()}
        scene_bounds=box(rect(q,v) for q in shapes for v in product((-1,1),repeat=3))
        small=sum(8*math.prod(q["half_extents_m"]) for q in shapes)
        full=math.prod(h-l for l,h in zip(*scene_bounds))
        need(small<.68*full,"rough whole-object volume regression")
        screen=rays_only_near(prop,lod,shapes)
        proof[prop]={"legacy_hint_scope":"original optional art hint, not deployed collision",
          "approx_shape_union_volume_upper_bound_m3":round(small,9),
          "same_encasing_single_aabb_volume_m3":round(full,9),
          "immutable_lod_triangles_verified":coverage,
          "continuous_source_point_coverage_method":"convex shape enclosure of all assigned source triangle corners and cut edges; split rails partition entire triangles before convex coverage. One identical fixed compound for both LODs.",
          "continuous_body_side_approach_counterexample":near_path(lod,shapes,legacy["proxy_hint"],x),
          "measured_open_side_control":clear_boundary_side(prop,scene_bounds),
          "nonfilled_openings":positive_and_negative(prop,lod,shapes,legacy["proxy_hint"]),
          "near_only_appearance_counterexamples":screen,
          "guards":negatives(prop,shapes,lod,legacy["proxy_hint"],screen)}
        lo,hi=scene_bounds
        keep=(rounded((lo[0]-.34,lo[1]-.05,lo[2]-.34)),rounded((hi[0]+.34,hi[1]+.05,hi[2]+.34)))
        assets[prop]={"label":legacy["label"],
                     "source_lods":compare_budget(lod,legacy["lod"]),
                     "fixed_shapes_count":len(shapes),"fixed_boxes":shapes,
                     "admission_guard_aabb_local_m":keep,
                     "admission_guard_scope":"early diagnostic volume, not a collider or adequate loading lead-time in native",
                     "historic_hint_retained_for_offline_evidence":legacy["proxy_hint"],
                     "replaces_optional_old_single_shape":True,"operate_or_climb":False}
    c={"schema":"orom.lr101.lr065-rural-boundaries/1","immutable_visual_source":{"commit":STOCK,
        "repository_path":ROOT_PATH,"all_git_blob_ids":PINS,"inventory_sha256":sha(original)},
       "coordinate_frame":"Original unmirrored asset-local metres, up +Y, origin unchanged; shape axes are unit column vectors (diagonal brace is rotated); apply same one rigid transform as the selected mesh.",
       "selection":{"modeled_only":True,"source_default":"NEAR unless valid near missing, then defer new or retain last proven near",
          "trial_gates":list(RISKS),"require_fixed_stock_pair_hashes":True,"one_compound_through_lod":True,
          "native_far_requires_fresh_positive_exclusion_and_validated_readmission_lead":True,
          "no_hiding_collision_on_visual_swap":True,
          "no_visual_swap_when_near_only_hardware_perceivable":"Check all relevant eyes, camera sweeps and future approach during loading. If false cannot be proved, stay near. Do not infer slat/rail gaps from a center ray or visual pixel size alone."},
       "installation":{"use_scope":"opt-in stationary decorative boundary with selected actor/camera collision; J1 must explicitly place away from walking/turning space",
          "erase_old_hint_if_adding_variant":True,"no_simultaneous_shape_sets":True,
          "omit_new_compound_in_genuinely_decoration_only_noncontact_instance":"Keep away from all expected actor/camera trajectories; do not silently remove an active barrier.",
          "rollback":"Defer this asset slice or restore last separately approved world scene; do not install the short nominal hint as interim active collision.",
          "art":"Same GLBs, origin, material and shadow casting settings. This package makes no shadow mesh change.",
          "native_hold":"No accepted site, walkability, foliage/terrain fit, vehicle physics, native visibility or mobile performance. Check rotated site approach, observer/characters, collision margin, motion/LOD retention, near preload and actual cost in J1. Loose gate is not an operated door; no climbing, hinge dynamics, canal or terrain use. Do not merge proxies to one broad box."},
       "props":assets}
    cb=js(c)
    receipt={"source":STOCK,"contract_sha256":sha(cb),"scopes":proof,"tri_state_cases":prove_selection(),
       "native_integration_verified":False,"apk_authorized":False,"paid_service_used":False,
       "model_scope":"Static source geometry plus hypothetical upright capsule; no deployed game collision defect or handset test claimed",
       "body_dimensions_source_reference":{"commit":"1cefb799ad4b6519b02ead0aded31d546c5cdf31",
          "path":"game/player.gd","git_blob":"d8b9732c6b012af0120ff8aba281c6d8dac9e9fb",
          "used_only_as_test_model":{"radius_m":R,"standing_height_m":H}}}
    return {"rural-boundary-contract.json":cb,"rural-boundary-evidence.json":js(receipt)}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--timber",type=Path,required=True)
    p.add_argument("--emit",type=Path)
    a=p.parse_args()
    out=build(a.timber)
    if a.emit:
        d=a.emit.resolve()
        need(not d.is_relative_to(a.timber.resolve()),"do not alter original stock")
        d.mkdir(parents=True,exist_ok=True)
        for k,b in out.items():
            with (d/k).open("xb") as f:f.write(b)
    else:
        for k,b in out.items():need((HERE/k).read_bytes()==b,"nonreproducible result "+k)
    print(json.dumps({k:sha(b) for k,b in out.items()},sort_keys=True))


if __name__=="__main__":
    main()
