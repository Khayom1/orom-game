#!/usr/bin/env python3
"""Original LR130 rigid-length biped curves; no engine, stock asset or native action."""
import argparse
from hashlib import sha256
import json
from math import acos, ceil, cos, isfinite, pi, sin, sqrt
from pathlib import Path
from struct import pack, unpack

RIG_SHA="3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99"
T=1.00                 # seconds, authored cadence
V=.92                  # m/s in the analytic external straight path only
DUTY=.62
A=V*T*DUTY/2.0
TRAIL=V*T/2.0-A
WALK_LOWER=.060        # centered vertical visual pelvis movement, not Character/Rig
BOB=.005
LIFT=.085
RATE=90
IDENTITY=(0.,0.,0.,1.)
ZERO=(0.,0.,0.)
SUFFIXES=("L","R")
SHAPE=(("idle",2.40,True),("start_left",2*TRAIL/V,False),("start_right",2*TRAIL/V,False),
       ("walk",T,True),("stop_left",2*A/V,False),("stop_right",2*A/V,False),
       ("look_left_hold",1.05,False),("look_right_hold",1.05,False))


def require(x,m):
    if not x:
        raise ValueError(m)


def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def mul(a,k):return tuple(x*k for x in a)
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def norm(a):return sqrt(dot(a,a))
def unit(a):
    length=norm(a)
    require(isfinite(length) and length>1e-10,"zero or nonfinite vector")
    return mul(a,1/length)
def cross(a,b):
    x,y,z=a;u,v,w=b
    return (y*w-z*v,z*u-x*w,x*v-y*u)
def conjugate(q):
    x,y,z,w=q
    return (-x,-y,-z,w)
def quaternion(a,b):
    u=unit(a);v=unit(b)
    d=dot(u,v)
    require(d>-.999999,"antipodal retarget is not this rig's gait")
    if d>.99999999999999:
        return IDENTITY
    return unit((*cross(u,v),1+d))
def compose(a,b):
    x,y,z,w=a;X,Y,Z,W=b
    return (w*X+x*W+y*Z-z*Y,w*Y-x*Z+y*W+z*X,w*Z+x*Y-y*X+z*W,w*W-x*X-y*Y-z*Z)
def axis(r,theta):
    return (*mul(r,sin(theta/2)),cos(theta/2))
def smooth(u):
    return u**3*(10+u*(-15+6*u))
def lift(u):
    return LIFT*sin(pi*u)**2
def f32(x):return unpack("<f",pack("<f",x))[0]
def to_json(o):return (json.dumps(o,sort_keys=True,separators=(",",":"),allow_nan=False)+"\n").encode("ascii")


def exact_rig(path):
    content=path.read_bytes()
    require(sha256(content).hexdigest()==RIG_SHA,"exact Fleet rest/axis preimage required; no approximate retarget")
    rig=json.loads(content)
    require(rig["units"]=="meter" and rig["coordinate_system"]["up"]=="+Y" and
            rig["coordinate_system"]["character_forward"]=="+Z" and rig["coordinate_system"]["anatomical_left"]=="+X" and
            rig["rest"]["joint_basis_rotation_xyzw"]==[0,0,0,1],"only exact baked coordinate convention")
    return rig


def pose_context(rig):
    rest={"Character":ZERO,"Rig":ZERO}
    parent={"Rig":"Character"}
    for j in rig["joints"]+rig["slots"]:
        require(j["name"] not in rest and j["parent"] in rest,"topologically ordered exact names")
        rest[j["name"]]=tuple(j["rest_m"])
        parent[j["name"]]=j["parent"]
    require(len(rig["joints"])==21 and len(rig["slots"])==8,"exact single source rig")
    local={k:sub(v,rest[parent[k]]) for k,v in rest.items() if k in parent}
    for side in SUFFIXES:
        k="Shin."+side;f="Foot."+side
        d1=local[k];d2=local[f];direct=unit(add(d1,d2))
        require(norm(sub(d1,mul(direct,dot(direct,d1))))>.001,"rest leg bend must be defined")
    return rest,parent,local


def target_positions(name,time,duration):
    u=max(0.,min(1.,time/duration))
    if name=="walk":
        phase=u%1
        bob=-WALK_LOWER-BOB*(1-cos(4*pi*phase))/2
        result={}
        for i,side in enumerate(SUFFIXES):
            ph=(phase+i*.5)%1
            if ph<=DUTY:
                result[side]=(0.,A-V*T*ph,True)
            else:
                s=(ph-DUTY)/(1-DUTY)
                result[side]=(lift(s),-A-V*T*(1-DUTY)*s+V*T*smooth(s),False)
        return bob,result,V*time
    if name.startswith("start_"):
        moving="L" if name=="start_left" else "R"
        distance=TRAIL*(2*u**3-u**4)
        result={s:(0.,-distance,True) for s in SUFFIXES}
        result[moving]=(lift(u),V*T*.5*smooth(u)-distance,u in (0.,1.))
        return -WALK_LOWER*smooth(u),result,distance
    if name.startswith("stop_"):
        anchor="L" if name=="stop_left" else "R"
        distance=A*(2*u-2*u**3+u**4)
        result={s:(lift(u),-TRAIL+V*T*.5*smooth(u)-distance,u in (0.,1.)) for s in SUFFIXES}
        result[anchor]=(0.,A-distance,True)
        return -WALK_LOWER*(1-smooth(u)),result,distance
    return 0.,{s:(0.,0.,True) for s in SUFFIXES},0.


def leg(side,position,hips,rest,local):
    th="Thigh."+side;sh="Shin."+side;ft="Foot."+side
    p=add(hips,local[th])
    p1,p2=local[sh],local[ft]
    l1,l2=norm(p1),norm(p2)
    d=sub(position,p);length=norm(d)
    require(abs(l1-l2)+1e-9<length<l1+l2-1e-8,"unreachable two-bone target")
    u=unit(d)
    neutral=unit(add(p1,p2))
    preferred=unit(sub(p1,mul(neutral,dot(neutral,p1))))
    bend=unit(sub(preferred,mul(u,dot(preferred,u))))
    k=(l1*l1-l2*l2+length*length)/(2*length)
    reach=l1*l1-k*k
    require(reach>0,"degenerate knee solution")
    d1=add(mul(u,k),mul(bend,sqrt(reach)))
    d2=sub(d,d1)
    q1=quaternion(p1,d1);q2=quaternion(p2,d2)
    return {th:q1,sh:unit(compose(conjugate(q1),q2)),ft:unit(conjugate(q2))}


def sample(name,time,duration,rest,local):
    drop,targets,distance=target_positions(name,time,duration)
    hips=add(rest["Hips"],(0.,drop,0.))
    q={}
    for side,(height,z,_) in targets.items():
        f="Foot."+side
        q.update(leg(side,add(rest[f],(0.,height,z)),hips,rest,local))
    u=max(0.,min(1.,time/duration))
    vx=(1.,0.,0.);vy=(0.,1.,0.);vz=(0.,0.,1.)
    if name=="idle":
        k=sin(2*pi*u)
        q.update({"Spine":axis(vx,.019*k),"Chest":axis(vz,.020*k),"Head":axis(vy,.037*k)})
    elif name=="walk":
        k=sin(2*pi*u)
        q.update({"Spine":axis(vz,.033*k),"Chest":axis(vy,.095*k),"Head":axis(vy,-.026*k)})
        for i,s in enumerate(SUFFIXES):
            sign=1 if i==0 else -1
            q["UpperArm."+s]=axis(vx,.23*sign*k)
            q["Forearm."+s]=axis(vx,.079*sign*k)
    elif name.startswith("look_"):
        sign=1 if name=="look_left_hold" else -1
        aim=sign*sin(pi*u)**2
        q.update({"Spine":axis(vy,.074*aim),"Chest":axis(vy,.132*aim),"Head":axis(vy,.256*aim)})
    else:
        sign=1 if name.endswith("_left") else -1
        amp=sin(pi*u)**2*sign
        if name.startswith("stop_"):
            amp=-amp
        q.update({"Spine":axis(vz,.029*amp),"Chest":axis(vy,.071*amp),"Head":axis(vy,-.018*amp),
                  "UpperArm.L":axis(vx,.14*amp),"UpperArm.R":axis(vx,-.14*amp),
                  "Forearm.L":axis(vx,.054*amp),"Forearm.R":axis(vx,-.054*amp)})
    # No Character, Rig, leg-joint translation, scale or root yaw channels.
    return hips,q,distance


def glb(rig,rest,parent,local):
    ordered=["Character","Rig","VillagerMesh"]+[j["name"] for j in rig["joints"]+rig["slots"]]
    lookup={s:i for i,s in enumerate(ordered)}
    children={s:[] for s in ordered}
    for j,p in parent.items():children[p].append(lookup[j])
    children["Character"].append(lookup["VillagerMesh"])
    nodes=[]
    for name in ordered:
        node={"name":name}
        if name in local:node["translation"]=list(local[name])
        if children[name]:node["children"]=children[name]
        if name=="VillagerMesh":
            node["mesh"]=0;node["skin"]=0
            node["extras"]={"artifact":"procedural skeleton lines only; not Fleet mesh or collider"}
        nodes.append(node)
    # Internal disposable visual aid: skin the endpoints of one line per bone.
    skin=[j["name"] for j in rig["joints"]]
    lines=[(p,k) for k,p in parent.items() if k in skin and p in skin]
    vertices=[rest[n] for line in lines for n in line]
    joints=[(skin.index(n),0,0,0) for line in lines for n in line]
    views=[];access=[];buf=bytearray()
    def accessor(rows,ctype,kind,bounds=False,target=None):
        width={"SCALAR":1,"VEC3":3,"VEC4":4,"MAT4":16}[kind]
        while len(buf)%4:buf.append(0)
        off=len(buf)
        form={5126:"f",5121:"B"}[ctype]
        for row in rows:
            require(len(row)==width,"accessor component count")
            buf.extend(pack("<"+form*width,*row))
        view={"buffer":0,"byteOffset":off,"byteLength":len(buf)-off}
        if target is not None:view["target"]=target
        views.append(view)
        item={"bufferView":len(views)-1,"byteOffset":0,"componentType":ctype,"count":len(rows),"type":kind}
        if bounds:
            cast=f32 if ctype==5126 else int
            item["min"]=[min(cast(row[k]) for row in rows) for k in range(width)]
            item["max"]=[max(cast(row[k]) for row in rows) for k in range(width)]
        access.append(item)
        return len(access)-1
    pi0=accessor(vertices,5126,"VEC3",True,34962)
    ji0=accessor(joints,5121,"VEC4",False,34962)
    wi0=accessor([(1.,0.,0.,0.)]*len(vertices),5126,"VEC4",False,34962)
    bi0=accessor([(1.,0.,0.,0.,0.,1.,0.,0.,0.,0.,1.,0.,-rest[n][0],-rest[n][1],-rest[n][2],1.)
                  for n in skin],5126,"MAT4")
    clips=[];spec=[]
    for name,duration,loop in SHAPE:
        n=ceil(duration*RATE)
        times=[duration*i/n for i in range(n+1)]
        frames=[sample(name,t,duration,rest,local) for t in times]
        ai=accessor([(t,) for t in times],5126,"SCALAR",True)
        channels=[];samplers=[]
        def track(node,kind,rows):
            k={"translation":"VEC3","rotation":"VEC4"}[kind]
            ci=accessor(rows,5126,k)
            channels.append({"sampler":len(samplers),"target":{"node":lookup[node],"path":kind}})
            samplers.append({"input":ai,"output":ci,"interpolation":"LINEAR"})
        if name.startswith(("start_","stop_")) or name=="walk":
            track("Hips","translation",[p[0] for p in frames])
        animated=sorted(set().union(*(p[1] for p in frames)),key=lookup.get)
        for node in animated:
            rows=[]
            for _, qs,_ in frames:
                q=qs.get(node,IDENTITY)
                if rows and dot(rows[-1],q)<0:q=mul(q,-1)
                rows.append(q)
            if all(dot(q,IDENTITY)>1-1e-14 for q in rows):continue
            track(node,"rotation",rows)
        spec.append({"clip":name,"duration_s":duration,"samples":n+1,"loop":loop,
                     "last_external_progress_m":round(frames[-1][2],12)})
        clips.append({"name":name,"channels":channels,"samplers":samplers,
                      "extras":{"repeat_local_pose":loop,"physically_advances_root":False,"path_is_external_fixture":True}})
    document={"asset":{"version":"2.0","generator":"OROM LR130 original glTF curves"},
        "scene":0,"scenes":[{"nodes":[0],"name":"DetachedCharacterMotionPreview"}],
        "nodes":nodes,"buffers":[{"byteLength":len(buf)}],"bufferViews":views,"accessors":access,
        "animations":clips,"skins":[{"name":"ExactFleetNodeTreePreviewSkin","skeleton":lookup["Hips"],"joints":[lookup[n] for n in skin],
                                    "inverseBindMatrices":bi0}],
        "meshes":[{"name":"detached_linear_skeleton_only","primitives":[{"attributes":{"POSITION":pi0,"JOINTS_0":ji0,"WEIGHTS_0":wi0},
                                                                         "mode":1}]}],
        "extras":{"exact_rig_contract_sha256":RIG_SHA,"render_mesh_is_collider":False,"actual_native_integration":False}}
    raw=to_json(document)
    raw+=b" "*((-len(raw))%4)
    while len(buf)%4:buf.append(0)
    return pack("<4sII",b"glTF",2,28+len(raw)+len(buf))+pack("<I4s",len(raw),b"JSON")+raw+pack("<I4s",len(buf),b"BIN\0")+buf,spec


def motion_contract(rig,spec):
    return {"schema":"orom.lr130.detached-analytic-character-locomotion/1",
            "exact_rig_contract_sha256":RIG_SHA,"names_and_rest_bind_from_independent_Fleet_contract":True,
            "rendered_debug_geometry_is_character_model":False,"weather_or_surface_physics_is_simulated":False,
            "modeled_flat_floor_sole_y_m":rig["fit"]["shoe_span_y_nominal"][0],
            "reference_export_basis":{"units":"m","up":"+Y","forward":"+Z","left":"+X"},
            "glTF_tracks":"detached linear animation on exact Fleet named tree; the embedded left/right preview lines are not the authored Fleet mesh",
            "character_root_motion_tracks":0,"separate_external_preview_path":True,
            "pelvis_pose_only_drop_m_bounds":[-(WALK_LOWER+BOB),0.0],"trajectory":{"loop_s":T,"straight_walk_m_per_s":V,
                 "stance_fraction":DUTY,"stance_forward_extent_m":A,"trail_extent_m":TRAIL,"swing_apex_m":LIFT,
                 "walk_path_displacement":"v*t","start_path_displacement":"trail*(2*u^3-u^4)",
                 "stop_path_displacement":"stance_extent*(2*u-2*u^3+u^4)",
                 "root_or_heading_written":False},
            "phase_gate":{"start_left_joins_walk_at":0,"start_right_joins_walk_at":.5,
                          "stop_left_from_walk_at":0,"stop_right_from_walk_at":.5,
                          "if_stop_between_these_phases":"defer_to_next_stated_phase; no arbitrary timed blend claimed",
                          "look_holds_do_not_turn_body":True,"pivot_and_native_heading":"HOLD",
                          "idle_join":"idle normalized phase 0; other phases would need separately verified upper-body blend"},
            "clips":spec,"unchanged_collision_proxy_contract":rig["collision_proxy"],
            "renderer_mesh_armature_skin_in_native_or_stock":False,"person_identity_or_kinship_inferred":False}


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--rig",required=True,type=Path)
    ap.add_argument("--out",required=True,type=Path)
    arg=ap.parse_args()
    rig=exact_rig(arg.rig)
    rest,parent,local=pose_context(rig)
    raw,spec=glb(rig,rest,parent,local)
    arg.out.mkdir(exist_ok=True)
    (arg.out/"lr130_detached_motion.glb").write_bytes(raw)
    (arg.out/"curve-contract.json").write_bytes(to_json(motion_contract(rig,spec)))
    proxy={"schema":"orom.lr130.detached-character-collision-proxy/1","exact_rig_contract_sha256":RIG_SHA,
           "capsule":rig["collision_proxy"],"mesh_collision_geometry_created":False,"installed":False,
           "support_floor_contact_in_native":"unverified; requested standalone proxy is not sole contact or fitted cloth"}
    (arg.out/"collision-proxy.json").write_bytes(to_json(proxy))

if __name__=="__main__":main()
