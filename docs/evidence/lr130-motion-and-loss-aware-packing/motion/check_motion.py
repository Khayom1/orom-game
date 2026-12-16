#!/usr/bin/env python3
"""Independent GLB decode, subframe rig FK, analytic sole and capsule audit."""
import argparse
from bisect import bisect_right
from collections import Counter
from hashlib import sha256
import json
from math import acos, floor, hypot, isfinite, sin, sqrt
from pathlib import Path
from struct import unpack_from

PIN="3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99"
Q0=(0.,0.,0.,1.)
P0=(0.,0.,0.)

def check(v,why):
    if not v:raise ValueError(why)
def h(x):return sha256(x).hexdigest()
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def mul(a,k):return tuple(x*k for x in a)
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def norm(v):return sqrt(dot(v,v))
def dist(a,b):return norm(sub(a,b))
def unit(q):return mul(q,1/norm(q))
def mix(a,b,k):return add(a,mul(sub(b,a),k))
def qmul(a,b):
    x,y,z,w=a;X,Y,Z,W=b
    return (w*X+x*W+y*Z-z*Y,w*Y-x*Z+y*W+z*X,w*Z+x*Y-y*X+z*W,w*W-x*X-y*Y-z*Z)
def qinv(a):
    x,y,z,w=a
    return (-x,-y,-z,w)
def qrot(q,v):return qmul(qmul(q,(*v,0.)),qinv(q))[:3]
def qerr(a,b):return min(dist(a,b),dist(a,mul(b,-1)))
def slerp(a,b,u):
    a,b=unit(a),unit(b)
    x=dot(a,b)
    if x<0:b=mul(b,-1);x=-x
    if x>.9995:return unit(mix(a,b,u))
    t=acos(max(-1.,min(1.,x)))
    return unit(add(mul(a,sin((1-u)*t)/sin(t)),mul(b,sin(u*t)/sin(t))))

def run(asset,rig,spec,proxy):
    signature,version,total=unpack_from("<4sII",asset)
    n,j=unpack_from("<I4s",asset,12)
    m,z=unpack_from("<I4s",asset,20+n)
    check((signature,version,total,j,z)==(b"glTF",2,len(asset),b"JSON",b"BIN\0") and
          total==28+n+m and n%4==m%4==0,"GLB v2 chunks")
    g=json.loads(asset[20:20+n]);buf=asset[28+n:]
    rows=[];counts=Counter()
    def ok(scope,name,p):
        check(p,scope+"/"+name)
        rows.append([scope,name]);counts[scope]+=1
    ok("format","single local bounded BIN",len(g["buffers"])==1 and "uri" not in g["buffers"][0] and
       0<=len(buf)-g["buffers"][0]["byteLength"]<=3)
    def accessor(i):
        a=g["accessors"][i];v=g["bufferViews"][a["bufferView"]]
        rel=a.get("byteOffset",0);offset=v.get("byteOffset",0)+rel
        fmt,sz={5126:("f",4),5121:("B",1)}[a["componentType"]]
        width={"SCALAR":1,"VEC3":3,"VEC4":4,"MAT4":16}[a["type"]]
        stride=v.get("byteStride",sz*width)
        check(v["buffer"]==0 and offset%sz==0 and rel+(a["count"]-1)*stride+sz*width<=v["byteLength"] and
              v.get("byteOffset",0)+v["byteLength"]<=len(buf),"bounded accessor")
        out=[unpack_from("<"+fmt*width,buf,offset+k*stride) for k in range(a["count"])]
        check(all(isfinite(x) for r in out for x in r),"finite accessor")
        if "min" in a or "max" in a:
            check(a["min"]==[min(r[k] for r in out) for k in range(width)] and
                  a["max"]==[max(r[k] for r in out) for k in range(width)],"float32 accessor min/max")
        return out
    nodes=g["nodes"];ids={n["name"]:i for i,n in enumerate(nodes)}
    family=rig["joints"]+rig["slots"]
    ok("rig","exact 21 named joints plus eight slots",len(rig["joints"])==21 and len(rig["slots"])==8 and
       list(ids)==["Character","Rig","VillagerMesh"]+[j["name"] for j in family])
    parents={nodes[i]["name"]:n["name"] for n in nodes for i in n.get("children",[])}
    rest={"Character":P0,"Rig":P0}
    for j in family:
        nm=j["name"];rest[nm]=tuple(j["rest_m"]);p=j["parent"];node=nodes[ids[nm]]
        ok("rig","unchanged parent/rest "+nm,parents[nm]==p and dist(node["translation"],sub(rest[nm],rest[p]))<1e-12 and
           node.get("rotation",Q0)==Q0 and node.get("scale",(1,1,1))==(1,1,1))
    sk=g["skins"][0]
    ok("rig","exact skin order, declared Hips skeleton hint and assembly",len(g["skins"])==1 and sk["skeleton"]==ids["Hips"] and
       sk["joints"]==[ids[j["name"]] for j in rig["joints"]] and parents["Rig"]==parents["VillagerMesh"]=="Character" and
       g["scenes"][0]["nodes"]==[ids["Character"]])
    for r,matrix in zip(rig["joints"],accessor(sk["inverseBindMatrices"])):
        ok("rig","matching inverse bind "+r["name"],matrix[:12]==(1,0,0,0,0,1,0,0,0,0,1,0) and matrix[15]==1 and
           dist(matrix[12:15],mul(rest[r["name"]],-1))<1e-7)
    pmesh=g["meshes"][0]["primitives"][0]
    a=pmesh["attributes"]
    vertices=accessor(a["POSITION"]);jj=accessor(a["JOINTS_0"]);ww=accessor(a["WEIGHTS_0"])
    ok("format","original non-collider skinned preview lines",pmesh["mode"]==1 and
       g["extras"]["render_mesh_is_collider"] is False and len(vertices)==len(jj)==len(ww)==40 and all(
       w==(1,0,0,0) and max(j)<21 and dist(v,rest[nodes[sk["joints"][j[0]]]["name"]])<1e-7
       for v,j,w in zip(vertices,jj,ww)))
    definitions={r["clip"]:r for r in spec["clips"]}
    decoded={};key_count=channel_count=0
    for a in g["animations"]:
        name=a["name"];duration=definitions[name]["duration_s"];tracks={}
        for ch in a["channels"]:
            x=ch["target"];nm=nodes[x["node"]]["name"];kind=x["path"]
            check(nm not in ("Rig","Character","VillagerMesh") and not nm.startswith("Anchor_"),"no root or apparel tracks")
            check(kind=="rotation" or (kind=="translation" and nm=="Hips" and name.startswith(("start_","stop_","walk"))),
                  "only bounded centered pelvis position")
            sa=a["samplers"][ch["sampler"]];ts=[r[0] for r in accessor(sa["input"])];vals=accessor(sa["output"])
            check((nm,kind) not in tracks and len(ts)==len(vals)==definitions[name]["samples"] and
                  sa["interpolation"]=="LINEAR" and ts[0]==0 and abs(ts[-1]-duration)<2e-7 and
                  all(a<b for a,b in zip(ts,ts[1:])),"valid time/channel")
            if kind=="rotation":
                check(all(abs(norm(x)-1)<6e-8 for x in vals) and all(dot(a,b)>0 for a,b in zip(vals,vals[1:])),"unit continuous quaternion")
            else:
                check(all(abs(x)<1e-8 and abs(z)<1e-8 and .914-5e-8<=y<=.979+5e-8 for x,y,z in vals),"centered 65 mm visual pelvis envelope")
            tracks[nm,kind]=(ts,vals)
            channel_count+=1;key_count+=len(vals)
        decoded[name]=tracks
        ok("format",name+" full track decode",len(tracks)==len(a["channels"])>0)
    ok("format","eight correct original clip names",list(decoded)==["idle","start_left","start_right","walk","stop_left","stop_right",
       "look_left_hold","look_right_hold"])
    def interpolate(record,t,kind):
        ts,values=record
        if t<=ts[0]:return unit(values[0]) if kind=="rotation" else values[0]
        if t>=ts[-1]:return unit(values[-1]) if kind=="rotation" else values[-1]
        i=bisect_right(ts,t);u=(t-ts[i-1])/(ts[i]-ts[i-1])
        return slerp(values[i-1],values[i],u) if kind=="rotation" else mix(values[i-1],values[i],u)
    def pose(clip,t):
        tracks=decoded[clip];out={}
        for j in nodes:
            nm=j["name"];position=j.get("translation",P0);orientation=j.get("rotation",Q0)
            if (nm,"translation") in tracks:position=interpolate(tracks[nm,"translation"],t,"translation")
            if (nm,"rotation") in tracks:orientation=interpolate(tracks[nm,"rotation"],t,"rotation")
            if nm in parents:
                p,q=out[parents[nm]]
                position=add(p,qrot(q,position));orientation=unit(qmul(q,orientation))
            out[nm]=position,orientation
        return out
    def duration(k):return definitions[k]["duration_s"]
    p=pose("idle",0)
    ok("gait","first idle pose is exact visually authored rest",all(dist(p[n][0],v)<1e-7 and qerr(p[n][1],Q0)<1e-7 for n,v in rest.items()))
    v=spec["trajectory"];speed=v["straight_walk_m_per_s"];T=v["loop_s"];D=v["stance_fraction"]
    reach=speed*T*D*.5;trail=(speed*T*.5-reach)
    seams=[("idle",0.,"idle",duration("idle")),("walk",0.,"walk",T)]
    for side,phase in (("left",0.),("right",T/2)):
        a,b,c="start_"+side,"stop_"+side,"look_"+side+"_hold"
        seams.extend([("idle",0.,a,0.),(a,duration(a),"walk",phase),("walk",phase,b,0.),(b,duration(b),"idle",0.),
                      ("idle",0.,c,0.),(c,duration(c),"idle",0.)])
    for a,l,b,m in seams:
        r,q=pose(a,l),pose(b,m)
        ok("gait",a+str(l)+" to "+b+str(m)+" C0",all(dist(r[k][0],q[k][0])<1e-6 and qerr(r[k][1],q[k][1])<1e-6 for k in r))
    sole=rig["fit"]["shoe_span_y_nominal"][0]
    tally=Counter()
    minimum=1.;maximum=max_drift=max_q=max_len=0.
    look_moved=False
    for clip,meta in definitions.items():
        secs=meta["duration_s"];quad=(meta["samples"]-1)*4
        for cycle in range(2 if clip=="walk" else 1):
            for j in range(quad+1):
                u=j/quad;t=u*secs
                p=pose(clip,t)
                if clip=="walk":progress=speed*(t+cycle*T)
                elif clip.startswith("start"):progress=trail*(2*u**3-u**4)
                elif clip.startswith("stop"):progress=reach*(2*u-2*u**3+u**4)
                else:progress=0.
                check(p["Rig"]==p["Character"]==(P0,Q0),"no heading or translational root keyframe")
                tally["subframe_FK_poses"]+=1
                for side,offset in (("L",0.),("R",.5)):
                    foot="Foot."+side;shin="Shin."+side;thigh="Thigh."+side
                    for a,b in ((thigh,shin),(shin,foot)):
                        max_len=max(max_len,abs(dist(p[a][0],p[b][0])-dist(rest[a],rest[b])))
                        tally["leg_segment_length_samples"]+=1
                    pp,qq=p[foot]
                    pp=add(pp,qrot(qq,(0.,sole-rest[foot][1],0.)))
                    max_q=max(max_q,qerr(qq,Q0))
                    minimum=min(minimum,pp[1]);maximum=max(maximum,pp[1])
                    expected_z=rest[foot][2]
                    if clip=="walk":
                        along=t/T+cycle+offset;part=floor(along)
                        planted=along-part<=D
                        expected_z+=reach+speed*T*(part-offset)
                    elif clip.startswith("start"):
                        planted=side!=("L" if clip.endswith("left") else "R")
                    elif clip.startswith("stop"):
                        planted=side==("L" if clip.endswith("left") else "R")
                        expected_z+=reach
                    else:planted=True
                    if planted:
                        max_drift=max(max_drift,dist((pp[0],pp[1],pp[2]+progress),(rest[foot][0],sole,expected_z)))
                        tally["matching_path_planted_sole_samples"]+=1
                    else:tally["swing_sole_samples"]+=1
                if clip.startswith("look"):
                    check(qerr(p["Thigh.L"][1],Q0)<1e-7 and qerr(p["Thigh.R"][1],Q0)<1e-7,"look hold must preserve lower-body stance")
                    look_moved|=qerr(p["Head"][1],Q0)>.08
    ok("gait","finite nominal floor under expected analytic support",minimum>sole-.0007 and sole+.084<=maximum<=sole+.086)
    ok("gait","expected external progress submillimeter planted drift",max_drift<.001)
    ok("gait","rigid lengths and horizontal sole represented by FK",max_len<2e-7 and max_q<.001)
    ok("gait","look holds meaningful without any committed new heading",look_moved and spec["phase_gate"]["pivot_and_native_heading"]=="HOLD")
    first=pose("walk",0.)["Foot.L"][0][2];last=pose("walk",D*T)["Foot.L"][0][2]
    wrong_stationary=abs(last-first);wrong_slow=abs(last-first+speed*.90*D*T)
    ok("gait","mismatched speed or stationary origin demonstrably does not prevent sliding",wrong_stationary>.55 and wrong_slow>.055)
    ok("gait","no stock scheduler, root track or automove in data",spec["character_root_motion_tracks"]==0 and
       spec["trajectory"]["root_or_heading_written"] is False and spec["separate_external_preview_path"] is True)
    c=proxy["capsule"]
    ok("capsule","exact isolate analytical same Fleet capsule",c==rig["collision_proxy"]==spec["unchanged_collision_proxy_contract"] and
       proxy["installed"] is False and proxy["mesh_collision_geometry_created"] is False and c["data_only"] is True and c["axis"]=="+Y")
    x,y,z=c["center_m"];radius=c["radius_m"];height=c["total_height_including_caps_m"]
    half=height*.5-radius;bot=y-height*.5;top=y+height*.5
    ok("capsule","computed center-segment and total height",radius==.22 and height==1.66 and half>0 and abs(bot-.03)<1e-10 and abs(top-1.69)<1e-10)
    def contains(p):
        yy=max(y-half,min(y+half,p[1]))
        return hypot(hypot(p[0]-x,p[2]-z),p[1]-yy)<=radius+1e-10
    for p,want in (((x,y,z),True),((.22,y,z),True),((.2201,y,z),False),((x,bot,z),True),((x,bot-.0001,z),False),
                   ((x,top,z),True),((x,top+.0001,z),False),(rest["Chest"],True),(rest["Hand.L"],False),
                   (rest["Hand.R"],False),((0,sole,0),False)):
        ok("capsule","analytic point probe "+str(p),contains(p)==want)
    ok("capsule","21 mm sole-to-proxy floor calibration remains held",abs(bot-sole-.021)<1e-10 and not proxy["installed"])
    return {"schema":"orom.lr130.original-shared-locomotion-analytic-check/1",
      "status":"ORIGINAL_GLTF_CURVES_AT_EXACT_FLEET_REST_TREE__NATIVE_MOUNT_AND_FLOOR_CALIBRATION_HELD",
      "rig_contract_sha256":PIN,"GLB_sha256":h(asset),"checks_count":len(rows),"checks_by_group":dict(counts),"check_vector":rows,
      "decoded_clips":len(decoded),"channels_count":channel_count,"value_keyframes":key_count,"analytic_subframe_counts":dict(tally),
      "min_flat_sole_height_m":round(minimum,9),"max_flat_sole_height_m":round(maximum,9),
      "max_matching_external_progress_planted_drift_m":round(max_drift,9),
      "incorrect_stationary_external_root_counterexample_drift_m":round(wrong_stationary,9),
      "incorrect_10pct_slow_external_root_counterexample_drift_m":round(wrong_slow,9),
      "max_bone_segment_length_error_m":round(max_len,10),"max_sole_global_quaternion_difference":round(max_q,9),
      "capsule_bottom_m":round(bot,9),"capsule_top_m":round(top,9),"nominal_mesh_sole_m":sole,"capsule_bottom_above_sole_m":round(bot-sole,9),
      "actual_integration_or_native_or_stock_or_device_or_public_write":False,"actual_FPS_or_asset_appearance_validation":False,
      "only_matches_flat_test_path":True,"actual_mesh_or_clothes_animated_test":False}

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument("--bundle",type=Path,required=True)
    p=ap.parse_args().bundle
    raw=(p/"rig-contract.exact.json").read_bytes()
    check(h(raw)==PIN,"exact Fleet source fixture")
    d=json.loads((p/"curve-contract.json").read_bytes());c=json.loads((p/"collision-proxy.json").read_bytes())
    check(d["exact_rig_contract_sha256"]==c["exact_rig_contract_sha256"]==PIN,"exact shared contract pin")
    print(json.dumps(run((p/"lr130_detached_motion.glb").read_bytes(),json.loads(raw),d,c),indent=2,sort_keys=True,allow_nan=False))
if __name__=="__main__":main()
