#!/usr/bin/env python3
"""Portable GLB rest/skin/anchor/pose and mutation rejection checks. Standard-library only."""
from collections import Counter
from copy import deepcopy
from hashlib import sha256
import json,math
from pathlib import Path
import struct,sys

ROOT=Path(__file__).resolve().parent.parent
PIN_RIG="6e6517e70d5e2cb5b72d16c062c223b4c19efdd80fdeb08088f07250954c10a5"
PIN_MESH="6ced5f960fef2dce388e78a65a75187dc4a821d0a310785451471df900aab190"
ADULT_REF="3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99"
PIN_PROFILE="5f79f5b46eca27202fc06e7a3bac3874d3c4cf1321336a67a746f34ee342e354"
PROFILE_RAW=(ROOT/"src/age-profile.json").read_bytes()
PROFILE=json.loads(PROFILE_RAW)
ART_ID=PROFILE["id"]
KIND=PROFILE["art_category"]
TOL=2.4e-7
def need(ok,label):
    if not ok:raise ValueError(label)
def sha(raw):return sha256(raw).hexdigest()
def dist(a,b):return math.sqrt(sum((x-y)**2 for x,y in zip(a,b)))
def eye():return (1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1)
def translation(t):
    return (*eye()[:12],*t,1)
def product(a,b):
    return tuple(sum(a[k*4+r]*b[4*c+k] for k in range(4)) for c in range(4) for r in range(4))
def apply(m,p):
    return tuple(sum(m[k*4+r]*p[k] for k in range(3))+m[12+r] for r in range(3))
def turn(axis,angle):
    c,s=math.cos(angle),math.sin(angle)
    if axis=="x":return (1,0,0,0,0,c,s,0,0,-s,c,0,0,0,0,1)
    if axis=="y":return (c,0,-s,0,0,1,0,0,s,0,c,0,0,0,0,1)
    if axis=="z":return (c,s,0,0,-s,c,0,0,0,0,1,0,0,0,0,1)
    raise ValueError("axis")
def finite(values):
    return all(math.isfinite(a) for a in values)
def near(x,y,tol=TOL):return len(x)==len(y) and all(abs(a-b)<tol for a,b in zip(x,y))

def unpack_glb(buf):
    need(27<=len(buf)<1_000_000,"bounded exact single GLB")
    magic,version,total=struct.unpack_from("<III",buf)
    need((magic,version,total)==(0x46546c67,2,len(buf)),"GLB header")
    n,t=struct.unpack_from("<II",buf,12)
    need(t==0x4e4f534a and n%4==0 and 20+n+8<len(buf),"GLB JSON chunk")
    n2,t2=struct.unpack_from("<II",buf,20+n)
    need(t2==0x004e4942 and n2%4==0 and 28+n+n2==len(buf),"GLB Binary chunk")
    return json.loads(buf[20:20+n]),buf[28+n:]

KINDS={5121:("B",1),5123:("H",2),5126:("f",4)}
COMPONENTS={"SCALAR":1,"VEC3":3,"VEC4":4,"MAT4":16}

def read_accessor(d,b,i,typ,component,target=None):
    ac=d["accessors"][i]
    v=d["bufferViews"][ac["bufferView"]]
    f,n=KINDS[component];p=COMPONENTS[typ];at=v.get("byteOffset",0)
    need(ac["type"]==typ and ac["componentType"]==component and v.get("target")==target and
         v.get("buffer")==0 and "byteStride" not in v and not ac.get("normalized",False) and
         not ac.get("sparse") and "byteOffset" not in ac,"accessor layout")
    count=ac["count"];need(type(count) is int and count>0 and at>=0 and at%4==0 and
         v["byteLength"]==count*n*p and at+v["byteLength"]<=len(b),"bounded aligned accessor")
    return list(struct.iter_unpack("<"+p*f,b[at:at+v["byteLength"]]))

def verify(d,b,c,compare_pose=True):
    need(set(d)=={"asset","accessors","bufferViews","buffers","materials","meshes","nodes","scene","scenes","skins"},
         "fixed no-external asset schema and no clip")
    need(d["asset"]["version"]=="2.0" and d["asset"]["extras"]=={"rig_contract_sha256":PIN_RIG,"no_external_assets":True,
             "age_profile":ART_ID,"art_category":KIND,
             "scope":"original separate age-proportion art; no stock or gameplay"},"exact art domain")
    need(d["scene"]==0 and len(d["scenes"])==1 and d["scenes"][0]["nodes"]==[0],"one root scene")
    need(len(d["buffers"])==1 and set(d["buffers"][0])=={"byteLength"},"no external buffer")
    declared=d["buffers"][0]["byteLength"];need(0<=len(b)-declared<=3 and not any(b[declared:]),"zero BIN padding")
    vs=d["bufferViews"]
    ranges=sorted((v["byteOffset"],v["byteOffset"]+v["byteLength"]) for v in vs)
    need(all(x%4==0 and x<y<=declared for x,y in ranges) and
         all(a[1]<=v[0] for a,v in zip(ranges,ranges[1:])),"disjoint aligned data ranges")
    need(len(d["skins"])==len(d["meshes"])==1,"one skin and mesh")
    sk=d["skins"][0];ns=d["nodes"];nmap={n["name"]:i for i,n in enumerate(ns)}
    joints=c["joints"];slots=c["slots"];original={x["name"]:x["rest_m"] for x in joints+slots}
    need(len(ns)==len(nmap)==32 and set(nmap)=={"Character","Rig","VillagerMesh",*original},
         "21 exact joints, 8 exact slots, 3 fixed assembly nodes")
    need(ns[0]["name"]=="Character" and ns[0]["children"]==[1,2] and ns[1]["name"]=="Rig" and
         ns[2]=={"name":"VillagerMesh","mesh":0,"skin":0},"fixed assembly and actual skinned mesh")
    need(sk["joints"]==[nmap[j["name"]] for j in joints] and sk["skeleton"]==nmap["Hips"],"exact skin joint order")
    parents={}
    for i,n in enumerate(ns):
        for k in n.get("children",[]):
            need(k not in parents and 0<=i<k<len(ns),"acyclic unique parent")
            parents[k]=i
    need(len(parents)==len(ns)-1,"one reachable tree")
    for j in joints+slots:
        i=nmap[j["name"]];n=ns[i];p=ns[parents[i]]["name"]
        need(p==j["parent"] and set(n)<= {"name","children","translation","extras"},"exact parent or rest shape")
        apr=original.get(p,(0,0,0))
        need(near(n["translation"],tuple(x-y for x,y in zip(j["rest_m"],apr))),"exact metre local rest translation")
        if j in slots:
            need(n["extras"]=={"role":"art_attachment_datum"} and i not in sk["joints"],"read-only art attachment")
    ib=read_accessor(d,b,sk["inverseBindMatrices"],"MAT4",5126)
    pose={"Forearm.L":turn("z",.61),"Shin.R":turn("x",.43),"Head":turn("y",-.28)}
    def world(rot):
        ms=[]
        for i,n in enumerate(ns):
            m=translation(n.get("translation",(0,0,0)))
            if n["name"] in rot:m=product(m,rot[n["name"]])
            ms.append(m if i==0 else product(ms[parents[i]],m))
        return ms
    neutral=world({});moved=world(pose)
    need(len(ib)==len(sk["joints"]),"one inverse bind per joint")
    bind=[product(neutral[k],inv) for k,inv in zip(sk["joints"],ib)]
    need(all(near(bv,eye()) for bv in bind),"rest joint by inverse bind is identity")
    trans=[product(moved[k],inv) for k,inv in zip(sk["joints"],ib)]
    gap={}
    for n in ("Anchor_Hair","Anchor_Hand.L","Anchor_Hand.R","Anchor_Chest"):
        i=nmap[n];gap[n]=dist(neutral[i][12:15],moved[i][12:15])
    need(.065<gap["Anchor_Hand.L"]<.20 and .0006<gap["Anchor_Hair"]<.060 and
        gap["Anchor_Hand.R"]==gap["Anchor_Chest"]==0,"correct moved and unmoved attachment anchors")
    coverage=Counter();mat_keys=set();weighted=0;max_delta=0.;max_rest=0.;stats=Counter();mins=[1,1,1];maxs=[-1,-1,-1]
    def skin(mp,ps,js,ws):
        own=[(apply(mp[j],ps),w) for j,w in zip(js,ws) if w]
        return tuple(sum(v[k]*w for v,w in own) for k in range(3))
    pri=d["meshes"][0]["primitives"];mat=d["materials"]
    expected={"older_adult":25,"adolescent":22,"grade_school_child":23}[KIND]
    need(len(pri)==len(mat)==expected,"original authored material primitives")
    for prim in pri:
        need(prim["mode"]==4 and prim["material"] not in mat_keys,"one triangle primitive per material")
        mat_keys.add(prim["material"])
        material=mat[prim["material"]]
        z=material["pbrMetallicRoughness"]
        need(all(0<=u<=1 for u in z["baseColorFactor"]) and z["baseColorFactor"][3]==1 and
             z["metallicFactor"]==0 and .5<=z["roughnessFactor"]<=1,"opaque original PBR material")
        at=prim["attributes"]
        need(set(at)=={"POSITION","NORMAL","JOINTS_0","WEIGHTS_0"},"complete skin primitive attributes")
        po=read_accessor(d,b,at["POSITION"],"VEC3",5126,34962)
        no=read_accessor(d,b,at["NORMAL"],"VEC3",5126,34962)
        jo=read_accessor(d,b,at["JOINTS_0"],"VEC4",5121,34962)
        we=read_accessor(d,b,at["WEIGHTS_0"],"VEC4",5126,34962)
        idx=[q[0] for q in read_accessor(d,b,prim["indices"],"SCALAR",5123,34963)]
        need(len(po)==len(no)==len(jo)==len(we) and len(idx)%3==0 and all(0<=i<len(po) for i in idx),
             "triangle references within primitive")
        need(all(len({*idx[k:k+3]})==3 for k in range(0,len(idx),3)),"nondegenerate vertex indices per triangle")
        for k in range(0,len(idx),3):
            a,x,y=(po[i] for i in idx[k:k+3])
            u,v=(tuple(i-j for i,j in zip(q,a)) for q in (x,y))
            g=(u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0])
            need(sum(q*q for q in g)>1e-15,"nondegenerate physical triangle")
        for channel in range(3):
            small=min(q[channel] for q in po);large=max(q[channel] for q in po)
            bound=d["accessors"][at["POSITION"]]
            need(abs(small-bound["min"][channel])<TOL and abs(large-bound["max"][channel])<TOL,"real accessor bounds")
            mins[channel]=min(mins[channel],small);maxs[channel]=max(maxs[channel],large)
        for pos,normal,js,ws in zip(po,no,jo,we):
            need(finite(pos) and finite(normal) and abs(sum(v*v for v in normal)-1)<1e-6,"finite unit surface normal")
            need(finite(ws) and all(0<=w<=1 for w in ws) and abs(sum(ws)-1)<1e-6,"normalized non-negative skin weights")
            need(all(0<=j<21 for j in js) and all(j==0 for j,w in zip(js,ws) if w==0),"bounded ordered skin joint references")
            nonzero=[j for j,w in zip(js,ws) if w]
            need(len(set(nonzero))==len(nonzero),"unique nonzero influences")
            weighted+=int(len(nonzero)>=2);coverage.update(nonzero)
            if compare_pose:
                max_rest=max(max_rest,dist(pos,skin(bind,pos,js,ws)))
                act=dist(pos,skin(trans,pos,js,ws));max_delta=max(max_delta,act)
                if act>0.001:stats["changed"]+=1
                hand=c["joints"][8]["rest_m"];cut_x=hand[0]*.83;cut_y=hand[1]*.77
                if act>0.02 and pos[0]>cut_x and pos[1]>cut_y:stats["left_forearm"]+=1
                if act>0.02 and pos[0]<-.04 and pos[1]<.39:stats["right_shin"]+=1
                if act>0.005 and pos[1]>c["joints"][4]["rest_m"][1]+.021:stats["head"]+=1
                if act<1e-6 and pos[0]<-cut_x and pos[1]>cut_y:stats["right_arm_unchanged"]+=1
        stats["triangles"]+=len(idx)//3;stats["vertices"]+=len(po)
    capsule=c["collision_proxy"]
    need(capsule["data_only"] is True and capsule["axis"]=="+Y" and capsule==PROFILE["capsule"],
         "separate exact age-profile central data-only capsule")
    need(.008<mins[1]<.010 and abs(maxs[1]-PROFILE["span_y_map"][-1][1])<.003 and
         maxs[0]-mins[0]<1.40 and maxs[2]>.16,"actual separate measured metre bounds")
    need(weighted*5>stats["vertices"] and len(coverage)==21 and sum(v>200 for v in coverage.values())>8,"actual distributed deformation weights")
    if compare_pose:
        need(max_rest<4e-7 and .13<max_delta<.28 and stats["left_forearm"]>250 and
             stats["right_shin"]>250 and stats["head"]>250 and stats["right_arm_unchanged"]>250,
             "real linear blend pose, neutral identity, opposite limb remains fixed")
    return {"actual_bounds_min_m":mins,"actual_bounds_max_m":maxs,"joints":len(coverage),"anchors":len(slots),
            "influence_counts":{joints[k]["name"]:v for k,v in sorted(coverage.items())},
            "vertices_with_multiple_influences":weighted,**stats,
            "highest_neutral_error_m":max_rest,"max_pose_displacement_m":max_delta,
            "attachment_displacements_m":{k:round(q,8) for k,q in gap.items()},
            "skin_pose":"simultaneous local Forearm.L +0.61 rad Z, Shin.R +0.43 rad X, Head -0.28 rad Y; root and right arm stationary"}

def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    r=(ROOT/"src/rig-contract.json").read_bytes();m=(ROOT/"asset"/(ART_ID+".glb")).read_bytes()
    og=(ROOT/"src/adult-rig-reference.json").read_bytes()
    need(sha(r)==PIN_RIG and sha(m)==PIN_MESH and sha(og)==ADULT_REF and sha(PROFILE_RAW)==PIN_PROFILE,
         "exact released new art rig, exact shape definition and older reference bytes")
    orig=json.loads(og);rig=json.loads(r);d,b=unpack_glb(m)
    base=verify(d,b,rig)
    oa=orig["joints"]+orig["slots"];yg=rig["joints"]+rig["slots"]
    need(all((a["name"],a["parent"])==(y["name"],y["parent"]) for a,y in zip(oa,yg)) and len(oa)==len(yg)==29,
         "same semantics, no bound old clips")
    rest_diff=sum(a["rest_m"]!=y["rest_m"] for a,y in zip(oa,yg))
    old_rest={i["name"]:i["rest_m"] for i in orig["joints"]};young_rest={i["name"]:i["rest_m"] for i in rig["joints"]}
    scales={}
    for a,y in zip(orig["joints"][1:],rig["joints"][1:]):
        prior=dist(a["rest_m"],old_rest[a["parent"]]);current=dist(y["rest_m"],young_rest[y["parent"]])
        need(prior>.03 and current>.03,"meaningful local joint segment")
        scales[a["name"]]=round(current/prior,8)
    need(rest_diff==29 and max(scales.values())-min(scales.values())>.13 and
         orig["collision_proxy"]!=rig["collision_proxy"],"not one-dimensional adult scale or reused body proxy")
    proportional={"rest_nodes_different":rest_diff,"joint_segment_length_ratios_relative_to_adult":scales,
                  "ratio_range":[min(scales.values()),max(scales.values())],"new_profile_specific_capsule":rig["collision_proxy"],
                  "valid_clip_transfer_from_adult":False}
    a=d["meshes"][0]["primitives"][0]
    corruptions=[]
    def doc(label,fn):
        v=deepcopy(d);fn(v);corruptions.append((label,v,b,rig))
    def data(label,acc,fmt,val):
        bb=bytearray(b);start=d["bufferViews"][d["accessors"][acc]["bufferView"]]["byteOffset"]
        struct.pack_into(fmt,bb,start,val);corruptions.append((label,d,bytes(bb),rig))
    doc("wrong skin joint order",lambda q:q["skins"][0]["joints"].__setitem__(1,999))
    doc("detached dust animation",lambda q:q.update({"animations":[]}))
    doc("lost real mesh skin",lambda q:q["nodes"][2].pop("skin"))
    doc("drifted root",lambda q:q["nodes"][2].update(translation=[0,.10,0]))
    doc("incorrect anchor transform",lambda q:next(x for x in q["nodes"] if x["name"]=="Anchor_Chest")["translation"].__setitem__(1,-1))
    doc("unauthorized external asset",lambda q:q["buffers"][0].update({"uri":"not-used.bin"}))
    data("evidence of wrong inverse bind",d["skins"][0]["inverseBindMatrices"],"<f",111)
    data("negative influence",a["attributes"]["WEIGHTS_0"],"<f",-.1)
    data("incorrect skin joint",a["attributes"]["JOINTS_0"],"<B",255)
    data("nonfinite surface direction",a["attributes"]["NORMAL"],"<f",float("nan"))
    data("incorrect triangle vertex index",a["indices"],"<H",65535)
    drift=deepcopy(rig);drift["collision_proxy"]["data_only"]=False
    corruptions.append(("proxy promoted to action",d,b,drift))
    checks={}
    for k,x,y,z in corruptions:
        try:verify(x,y,z,False)
        except ValueError as caught:checks[k]=str(caught)
        else:raise ValueError("bad mutation accepted "+k)
    print(json.dumps({"schema":"orom.lr130.original-age-proportion-skinned-glb-proof/1",
       "bytes":len(m),"glb_sha256":PIN_MESH,"rig_sha256":PIN_RIG,"shape_source_sha256":PIN_PROFILE,
       "art_category":KIND,"profile":ART_ID,"portable":base,"new_nonuniform_deformation_contract":proportional,
       "invalid_mutations_rejected":checks,
       "bounds":{"no_native_or_current_game_import":True,"no_stored_clips_no_adult_clip_transfer":True,
                 "collision_proxy_is_data_only":True,"all_materials_are_distinct_original_color_recipes":True}},
       indent=2,sort_keys=True,allow_nan=False))
if __name__=="__main__":main()
