#!/usr/bin/env python3
"""Independent actual-ray/parked-leaf evidence from frozen LR-087 school GLBs."""
from hashlib import sha1,sha256
from itertools import product
import argparse
import importlib.util
import math
import json
from pathlib import Path
import struct

STOCK={
    "school_near.glb":"8ea41a9bb540c19d8aacbf9667d4f1a3dee9b7c0",
    "school_far.glb":"060456e5fd5c5073d6f56d264d6403ca58c0c6d0",
    "school.json":"6f5b9929eb5d72430d1167d545be3db59eec8bc0",
}
EPS=8e-7


def check(ok,reason):
    if not ok:raise ValueError(reason)


def git_blob(raw):
    return sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()


def subtract(a,b):return tuple(x-y for x,y in zip(a,b))
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])


def triangles(raw):
    magic,v,n,h,t=struct.unpack_from("<4sIII4s",raw)
    check((magic,v,n,t)==(b"glTF",2,len(raw),b"JSON"),"GLB")
    doc=json.loads(raw[20:20+h])
    base=28+h
    size,t=struct.unpack_from("<I4s",raw,20+h)
    check(t==b"BIN\0" and base+size==len(raw),"GLB BIN")
    roots=doc["nodes"]
    def load(i,code):
        a=doc["accessors"][i]
        b=doc["bufferViews"][a["bufferView"]]
        s=struct.calcsize(code)
        o=base+b["byteOffset"]+a.get("byteOffset",0)
        return [struct.unpack_from(code,raw,o+k*b.get("byteStride",s)) for k in range(a["count"])]
    rows=[]
    metadata={}
    for n in roots:
        name=n["name"]
        (p,)=doc["meshes"][n["mesh"]]["primitives"]
        check(set(n)=={"name","mesh","translation"} and p.get("mode",4)==4,"exact node transforms")
        coords=load(p["attributes"]["POSITION"],"<3f")
        inds=[i for i, in load(p["indices"],"<H")]
        check(len(inds)%3==0 and max(inds)<len(coords),"indices")
        absolute=[tuple(x+y for x,y in zip(v,n["translation"])) for v in coords]
        rows.extend((name,tuple(absolute[i] for i in inds[k:k+3])) for k in range(0,len(inds),3))
        box=list(zip(*(absolute[i] for i in inds)))
        metadata[name]={"pivot_m":n["translation"],"triangles":len(inds)//3,
                        "bounds_m":[list(map(min,box)),list(map(max,box))]}
    return rows,metadata


def segment_tri(o,v,t):
    a,b,c=t
    e1,e2=subtract(b,a),subtract(c,a)
    p=cross(v,e2)
    det=dot(e1,p)
    if abs(det)<EPS:return None
    delta=subtract(o,a)
    q=cross(delta,e1)
    x,y=dot(delta,p)/det,dot(v,q)/det
    u=dot(e2,q)/det
    if min(x,y,1-x-y,u,1-u)>-EPS:return u
    return None


def segment_hits(o,p,geometry):
    v=subtract(p,o)
    hits=[]
    for label,t in geometry:
        z=segment_tri(o,v,t)
        if z is not None:hits.append((z,label))
    return sorted(hits)


def inspect(stock):
    files={name:(stock/name).read_bytes() for name in STOCK}
    check({k:git_blob(b) for k,b in files.items()}==STOCK,"Stock Git blob provenance")
    meta=json.loads(files["school.json"])
    models={k:triangles(files[f"school_{k}.glb"]) for k in ("near","far")}
    shape={}
    for k,(mesh,groups) in models.items():
        need=meta["tiers"][k]
        check(len(mesh)==need["triangles"] and sha256(files[f"school_{k}.glb"]).hexdigest()==need["sha256"],
              "budget or digest")
        shape[k]=groups
    near,far=(models[k][0] for k in ("near","far"))
    for label,pivot in zip(("School_Door_L","School_Door_R"),meta["static_open_leaf_hinges_m"]):
        check(shape["near"][label]["pivot_m"]==pivot and label not in shape["far"],"parked node evidence")
    ray={}
    # Reach the room across the real facade from three oblique viewpoints
    # on each flank, also retaining the centered baseline.
    for side,eye_x in product((-1,1),(1.0,1.15,1.30)):
        o=(side*eye_x,1.38,4.66)
        p=(-side*.15,1.38,.48)
        each={k:segment_hits(o,p,geom) for k,geom in (("near",near),("far",far))}
        check(not any(each.values()),"projected oblique room line interrupted")
        ray[f"room_axis_{side}_{eye_x}"]={"outside_xyz_m":o,"room_xyz_m":p,
                                          "hits_by_lod":{k:len(v) for k,v in each.items()}}
    # Without looking straight down the doorway, exterior observers can see
    # the two real parked panels. Ray ends before the blank underlying wall.
    for side in (-1,1):
        o=(side*1.77,1.40,3.72)
        p=(side*1.395,1.40,2.76)
        v0=segment_hits(o,p,near)
        v1=segment_hits(o,p,far)
        name="School_Door_L" if side<0 else "School_Door_R"
        check(v0 and v0[0][1]==name and not v1,"parked leaf optical hold")
        ray["leaf_"+str(side)]={"outside_xyz_m":o,"front_of_wall_target_xyz_m":p,
                               "first_visible_node":v0[0][1],
                               "first_hit_distance_fraction":round(v0[0][0],7),
                               "far_hits":len(v1)}
    # One actual visible desk-block sample, beyond aperture geometry: from
    # inside eye to near desktop. This is near-only visual content; it does
    # not allow a synthetic interior or source-only body traversal.
    hit={}
    for side in (-1,1):
        eye=(0,1.28,1.86); end=(side*1.48,.72,1.54)
        aa=segment_hits(eye,end,near); bb=segment_hits(eye,end,far)
        check(bool(aa) and not bb,"actual near-only desk visible")
        hit[str(side)]={"eye_xyz_m":eye,"desktop_target_xyz_m":end,
                        "near_first_hit_fraction":round(aa[0][0],7),"far_hits":len(bb)}
    return {"stock_git_blobs":STOCK,"mesh_actual_nodes":shape,
            "stock_off_axis_and_parked_leaf_rays":ray,"near_only_desk_rays":hit}


ROUTE_BLOB="abb30bb9d0f10a91a8e31fd4865da5155d73503a"
ROUTE_SHA="e91b7d8b540c08f94264d83727897c1b3dea1597bfb1543fd4a26b89caa592ac"
FLAGS=("actor_presence","camera_inside_or_exit_active","any_camera_view_may_see_room_or_leaves",
       "swept_view_or_shoulder_may_touch_guard","arrival_or_interaction_pending","parked_leaf_state_exact",
       "occlusion_visibility_and_materials_proven")
TRIAL="reviewed_native_trial"
STOCK_MODE="source_only_default"
RETAIN="DEFER_NEW_OR_RETAIN_LAST_PROVEN_NEAR"
DEFER="DEFER_UNMATCHED_ASSET_OR_PROXY"


def independent_mode(signals,width,history,near,quiet,matched,reviewed):
    if not matched:return DEFER
    closed=[signals[k] for k in FLAGS]
    allow=(reviewed and quiet and closed==[False,False,False,False,False,True,True] and
           width is not None and width<130 and (width<100 or history=="far"))
    return "FAR" if allow else ("NEAR" if near else RETAIN)


def check_policy(implementation):
    okay={name:i>4 for i,name in enumerate(FLAGS)}
    n=0
    for values in product((True,False,None),repeat=7):
        f=dict(zip(FLAGS,values))
        for w,h,r,q in product((None,0,99.99,100,116,129.99,130,140),("near","far","new"),(False,True),(False,True)):
            received=implementation(f,w,h,r,q,True,TRIAL)
            expect=independent_mode(f,w,h,r,q,True,True)
            check(received==expect,"guard/state mismatch: "+repr((f,w,h,r,q,received,expect)))
            n+=1
    modes=0
    for matched,ready,quiet,mode,width,history in product((True,False),(True,False),(True,False),
                                                          (TRIAL,STOCK_MODE),(85,130),("far","near")):
        wanted=independent_mode(okay,width,history,ready,quiet,matched,mode==TRIAL)
        check(implementation(okay,width,history,ready,quiet,matched,mode)==wanted,"evidence-only or package mismatch")
        modes+=1
    bad=[]
    def refuse(name,*args):
        try: got=implementation(*args)
        except ValueError: bad.append(name)
        else:
            check(got in (RETAIN,"NEAR",DEFER),"malformed data incorrectly permitted Far: "+name)
            bad.append(name)
    for name,value in (("positive_infinity",float("inf")),("negative_infinity",float("-inf")),("nan",float("nan")),
                       ("bool_pixel_width",False),("string_width","75"),("negative_width",-0.01)):
        refuse(name,okay,value,"far",True,True,True,TRIAL)
    refuse("missing_other_view_signal",{k:v for k,v in okay.items() if k!="any_camera_view_may_see_room_or_leaves"},
           88,"far",True,True,True,TRIAL)
    refuse("bad_visibility_tri_value",dict(okay,any_camera_view_may_see_room_or_leaves=0),88,"far",True,True,True,TRIAL)
    refuse("bad_quiet_value",okay,88,"far",True,None,True,TRIAL)
    refuse("bad_last_visual_state",okay,88,"old_far",True,True,True,TRIAL)
    # Regression especially important for already-FAR hysteresis.
    check(implementation(okay,116,"far",True,False,True,TRIAL)=="NEAR","lost-quiet far retention")
    check(implementation(okay,116,"far",False,False,True,TRIAL)==RETAIN,"lost-quiet absent near")
    check(implementation(okay,116,"far",True,True,True,TRIAL)=="FAR","legitimate hysteresis lost")
    return {"independent_tri_state_cases":n,"mode_and_match_cases":modes,
            "malformed_values_refused":bad,
            "far_history_quiet_loss_resident":"NEAR",
            "far_history_quiet_loss_unavailable":RETAIN,
            "source_only_never_far":True}


def extra_geometry(stock,proof,asset,author):
    loaded={k:triangles((stock/f"school_{k}.glb").read_bytes())[0] for k in ("near","far")}
    standing_ray=(0,1.67,110); final=(0,1.62,-3.859)
    a,b=(segment_hits(standing_ray,final,m) for m in loaded.values())
    width=1280*.5*(2*5.960000038146973)/(110.-4.828920364379883)
    check(a and not b and width<73,"far-alone false negative for small visible interior")
    visible=asset["guard_volumes"]
    v=visible["portal_conservative_view_aabb_m"]
    for case,raw in proof["stock_off_axis_and_parked_leaf_rays"].items():
        if not case.startswith("room_axis"):
            continue
        c1,c2=raw["outside_xyz_m"],raw["room_xyz_m"]
        t=(2.55-c1[2])/(c2[2]-c1[2])
        intersection=tuple(c1[i]+(c2[i]-c1[i])*t for i in range(3))
        check(all(p-EPS<=x<=q+EPS for p,x,q in zip(v[0],intersection,v[1])),"off-axis guard hole")
    for k,m in proof["mesh_actual_nodes"]["near"].items():
        if k.startswith("School_Door"):
            bounds=visible["exact_parked_visual_leaf_bounds_m"][k]
            pad=visible["padded_parked_view_or_swept_bounds_m"][k]
            check(all(abs(z-q)<EPS for u,t in zip(bounds,m["bounds_m"]) for z,q in zip(u,t)) and
                  all(pa+.01999<a for pa,a in zip(pad[0],m["bounds_m"][0])) and
                  all(pa-.01999>a for pa,a in zip(pad[1],m["bounds_m"][1])),"leaf guard smaller than exact mesh")
    want=["School_Door_L","School_Door_R"]
    leaves={p["name"]:p for p in author["proxies"] if p["name"].endswith("_leaf_parked")}
    check(set(leaves)=={"west_leaf_parked","east_leaf_parked"},"settled leaf shapes")
    review={}
    for sign,name,proxy in zip((-1,1),want,(leaves["west_leaf_parked"],leaves["east_leaf_parked"])):
        a=(sign*1.15,1.58,2.735)
        b=(sign*1.15,1.58,3.63)
        zlo=proxy["center_m"][2]-proxy["size_m"][2]*.5
        zhi=proxy["center_m"][2]+proxy["size_m"][2]*.5
        check(abs(a[0]-proxy["center_m"][0])<proxy["size_m"][0]/2 and
              abs(a[1]-proxy["center_m"][1])<proxy["size_m"][1]/2 and
              a[2]<zlo<zhi<b[2],"local parked box across exit ray")
        q={}
        for label,o,p in (("exit",a,b),("reverse",b,a)):
            n,f=(segment_hits(o,p,m) for m in loaded.values())
            check(n and n[0][1]==name and not f,"parked leaf hidden by far, kept collider")
            q[label]={"near_visual":n[0],"far_visual":[],"same_proxy_range_z_m":[zlo,zhi]}
        review[name]=q
    return {"distant_board_ray_px":round(width,7),"near_hit_before_far_wall":True,
            "off_axis_exit_and_return":review}


def main():
    p=argparse.ArgumentParser(description="School LOD independent verification on exact publication candidate")
    p.add_argument("--stock",type=Path,required=True)
    p.add_argument("--route",type=Path,required=True)
    p.add_argument("--candidate",type=Path,required=True)
    p.add_argument("--contract-sha",required=True)
    p.add_argument("--evidence-sha",required=True)
    p.add_argument("--code-sha",required=True)
    p.add_argument("--readme-sha",required=True)
    o=p.parse_args()
    expected={"school-lod-contract.json":o.contract_sha,"school-lod-evidence.json":o.evidence_sha,
              "verify_school_lod.py":o.code_sha,"README.md":o.readme_sha}
    read={f:(o.candidate/f).read_bytes() for f in expected}
    actual={k:sha256(v).hexdigest() for k,v in read.items()}
    check(actual==expected,"candidate content differs from independently approved freeze")
    contract=json.loads(read["school-lod-contract.json"])
    evidence=json.loads(read["school-lod-evidence.json"])
    check(evidence["contract_sha256"]==actual["school-lod-contract.json"] and
          evidence["approved_to_build_apk"] is evidence["native_lod_placement_verified"] is False,
          "evidence vs local candidate mismatch")
    raw=(o.route/"school-proxies-v2.json").read_bytes()
    assert_route=contract["required_fixed_route_contract"]
    check(sha256(raw).hexdigest()==ROUTE_SHA==assert_route["sha256"] and
          git_blob(raw)==ROUTE_BLOB==assert_route["git_blob"] and
          assert_route["proxy_count"]==23 and assert_route["exactly_one_fixed_proxy_set"] is True,
          "stale published school route")
    check(tuple(contract["policy"]["tri_state_signals"])==FLAGS and
          contract["policy"]["candidate_trial_requires_native_approval"] is True and
          contract["native_holds"]["native_lod_camera_occupancy_or_site_verified"] is False and
          contract["measured_source_budgets"]["added_colliders"]==0 and
          contract["measured_source_budgets"]["added_visual_triangles"]==0,
          "unsafe policy, scope or collider claim")
    g=inspect(o.stock)
    p=extra_geometry(o.stock,g,contract,json.loads(raw))
    module=importlib.util.module_from_spec(importlib.util.spec_from_loader("frozen_school_lod",loader=None))
    module.__file__=str(o.candidate/"verify_school_lod.py")
    exec(compile(read["verify_school_lod.py"],module.__file__,"exec"),module.__dict__)
    states=check_policy(module.decision)
    built=module.build(o.stock,o.route)
    check(all(v==read[k] for k,v in built.items()) and len(built)==2,"author mechanical replay mismatch")
    print(json.dumps({"candidate_sha256":actual,"independent_binary_witness":g,
                      "independent_policy":states,"additional_geometric_witness":p,
                      "fixed_proxy_git_blob":ROUTE_BLOB,
                      "scope":"source geometry and pure state only. Native, mode approval, device and APK untested"},
                     sort_keys=True,indent=2,ensure_ascii=False))


if __name__=="__main__":
    main()
