#!/usr/bin/env python3
"""Pure procedural proportion contract; same semantics, materially different shape."""
from hashlib import sha256
import json
from pathlib import Path

ROOT=Path(__file__).resolve().parent.parent
ADULT_PIN="3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99"
def ck(x,m):
    if not x:raise ValueError(m)
def line(y,table):
    for (a,b),(c,d) in zip(table,table[1:]):
        if y<=c:return b+(d-b)*(y-a)/(c-a)
    a,b=table[-2];c,d=table[-1]
    return d+(d-b)*(y-c)/(c-a)
def ease(v,l,h):
    q=max(0.,min(1.,(v-l)/(h-l)));return q*q*(3-2*q)
def remap(p,s):
    x,y,z=p
    w=line(y,s["width_scale_by_y"]);d=line(y,s["depth_scale_by_y"])
    arm=ease(abs(x),.24,.42)*ease(y,.98,1.16)*(1-ease(y,1.49,1.55))
    xw=w+(s["outer_arm_width_scale"]-w)*arm
    lift=s["outer_arm_additional_drop_m"]*arm*ease(abs(x),.32,.64)
    return (x*xw,line(y,s["span_y_map"])-lift,z*d+line(y,s["rest_forward_shift_by_y"]))
def profile():
    s=json.loads((ROOT/"src/age-profile.json").read_text())
    ck(s["art_category"] in ("older_adult","adolescent","grade_school_child") and s["id"].startswith("original_"),"valid original art profile")
    for k in ("span_y_map","width_scale_by_y","depth_scale_by_y","rest_forward_shift_by_y"):
        t=s[k];ck(len(t)>=6 and all(b[0]>a[0] for a,b in zip(t,t[1:])),"authored ordered shape knots")
    ck(all(b[1]>a[1] for a,b in zip(s["span_y_map"],s["span_y_map"][1:])),"monotone nonuniform height")
    qs=[(d-b)/(c-a) for (a,b),(c,d) in zip(s["span_y_map"],s["span_y_map"][1:])]
    ck(max(qs)-min(qs)>.13,"not a uniform rescale")
    return s
def contract():
    old=(ROOT/"src/adult-rig-reference.json").read_bytes()
    ck(sha256(old).hexdigest()==ADULT_PIN,"exact preserved adult semantic reference")
    original=json.loads(old);s=profile()
    original.update(schema="orom.lr130.original-variable-proportion-villager-rig/1",profile=s["id"],
                    scope="fictional single detached shape only; age appearance not identification, no transfer claim",
                    mature_semantic_joint_source_sha256=ADULT_PIN,art_category=s["art_category"],
                    authored_different_rest_profiles=True)
    original["rest"]["headroom_m"]=s["span_y_map"][-1][1]
    original["rest"]["rest_pose"]="neutral arm-spread A; fixed semantic root, different rest lengths and front offsets"
    original["rest"]["animation_bounds"]="no other profile's clip transferred; any animated pose needs separate validation"
    original["fit"]=s["fit"]
    original["collision_proxy"]=s["capsule"]
    for r in original["joints"]+original["slots"]:
        r["rest_m"]=[round(q,8) for q in remap(tuple(r["rest_m"]),s)]
    return original
if __name__=="__main__":
    path=ROOT/"src/rig-contract.json"
    path.write_text(json.dumps(contract(),indent=2,sort_keys=True,allow_nan=False)+"\n")
    print(sha256(path.read_bytes()).hexdigest())
