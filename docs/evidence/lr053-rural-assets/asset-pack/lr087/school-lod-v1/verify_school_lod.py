#!/usr/bin/env python3
"""Read-only school LOD source visibility and fail-closed handoff verifier. Stdlib."""
import argparse
from collections import Counter
from hashlib import sha1,sha256
import itertools
import json
import math
from pathlib import Path
import struct
import sys

STOCK="fa4ccb34e8e3119e671ca9023009a531e2d39a64"
ROUTE="8c710e18bc76e46c8f5ec870778329f44d858be9"
SHA={
 "school_near.glb":"7302f81a4a78d5331bb8833d84809f9ce57b83bfaa764138af0ee97540d0ba47",
 "school_far.glb":"35eb83306d57475e753772ee5b30896ee0d540bff9f9fbd142dc1e0886a7d212",
 "school-proxies-v2.json":"e91b7d8b540c08f94264d83727897c1b3dea1597bfb1543fd4a26b89caa592ac"}
GIT={
    "school_far.glb": "060456e5fd5c5073d6f56d264d6403ca58c0c6d0",
    "school_near.glb": "8ea41a9bb540c19d8aacbf9667d4f1a3dee9b7c0",
    "school-proxies-v2.json": "abb30bb9d0f10a91a8e31fd4865da5155d73503a"
}
EPS=2e-6
HERE=Path(__file__).resolve().parent


def need(ok,message):
    if not ok:raise ValueError(message)


def sha(b):return sha256(b).hexdigest()
def js(x):return (json.dumps(x,sort_keys=True,indent=2,ensure_ascii=False)+"\n").encode()
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def mu(a,k):return tuple(x*k for x in a)
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def length(v):return math.sqrt(dot(v,v))
def rnd(v):return tuple(round(x,8) for x in v)
def box(verts):
    return tuple(zip(*((min(a),max(a)) for a in zip(*verts))))


def exact(path):
    b=path.read_bytes();n=path.name
    need(sha(b)==SHA[n] and sha1(f"blob {len(b)}\0".encode()+b).hexdigest()==GIT[n],
        "unexpected immutable asset bytes: "+n)
    return b


def decode(b):
    need(struct.unpack_from("<4sII",b)==(b"glTF",2,len(b)),"GLB header")
    n,tag=struct.unpack_from("<I4s",b,12)
    need(tag==b"JSON","GLB JSON")
    j=json.loads(b[20:20+n]); s,tag=struct.unpack_from("<I4s",b,20+n)
    need(tag==b"BIN\0" and 28+n+s==len(b) and j["buffers"]==[{"byteLength":s}],"GLB embedded binary")
    need(not ({"extensions","images","textures","skins","animations"} & j.keys()),"asset not static")
    m=memoryview(b)[28+n:]
    need(j["scene"]==0 and j["scenes"]==[{"nodes":list(range(len(j["nodes"])))}] and len(j["materials"])==1
         and j["materials"][0].get("alphaMode","OPAQUE")=="OPAQUE","opaque stock scene")
    def read(i,fmt,typ,ct):
        a=j["accessors"][i]; v=j["bufferViews"][a["bufferView"]]
        need(a["type"]==typ and a["componentType"]==ct and "sparse" not in a and v["buffer"]==0,"accessor")
        size=struct.calcsize(fmt);i=a.get("byteOffset",0);st=v.get("byteStride",size)
        need(i+(a["count"]-1)*st+size<=v["byteLength"],"accessor extent")
        i+=v.get("byteOffset",0)
        return [struct.unpack_from(fmt,m,i+k*st) for k in range(a["count"])]
    result=[]
    for node in j["nodes"]:
        need(set(node)=={"name","mesh","translation"} and len(node["translation"])==3,"non-local rigid source node")
        p,=j["meshes"][node["mesh"]]["primitives"]
        need(p.get("mode",4)==4,"triangles")
        verts=read(p["attributes"]["POSITION"],"<3f","VEC3",5126); verts=[add(v,node["translation"]) for v in verts]
        ii=[v for v, in read(p["indices"],"<H","SCALAR",5123)]
        need(len(ii)%3==0 and max(ii)<len(verts),"index")
        for tri in range(len(ii)//3):
            q=tuple(verts[ii[3*tri+k]] for k in range(3))
            result.append((node["name"],tri,q))
    return result


def intersection(start,end,t):
    # Möller–Trumbore segment/real triangle; exact stock material is opaque.
    a,b,c=t; d=sub(end,start); ab=sub(b,a); ac=sub(c,a)
    v=cross(d,ac); de=dot(ab,v)
    if abs(de)<1e-11:return None
    q=sub(start,a); u=dot(q,v)/de
    if u<-EPS or u>1+EPS:return None
    w=cross(q,ab); z=dot(d,w)/de
    if z<-EPS or u+z>1+EPS:return None
    k=dot(ac,w)/de
    return k if EPS<k<=1+EPS else None


def first(mesh,start,end):
    best=None
    for name,i,t in mesh:
        h=intersection(start,end,t)
        if h is not None and (best is None or h<best[0]):best=(h,name,i,t)
    return best


def hit_info(hit,start,end):
    if not hit:return None
    return dict(node=hit[1],triangle_zero_based=hit[2],xyz_m=rnd(add(start,mu(sub(end,start),hit[0]))),
                hit_distance_m=round(hit[0]*length(sub(end,start)),8))


def group_top(mesh,height,centers,xhalf,zhalf):
    result={}
    for x,z in centers:
        hit=[(k,i,t) for k,i,t in mesh if all(abs(p[1]-height)<EPS and
                abs(p[0]-x)<=xhalf+EPS and abs(p[2]-z)<=zhalf+EPS for p in t)]
        result[(x,z)]=hit
    return result


def camera_axes(yaw):
    alpha=math.radians(yaw)
    return (math.cos(alpha),0,math.sin(alpha)),(math.sin(alpha),0,-math.cos(alpha))


def screen(origin,point,yaw,w=1280,h=720):
    # Deliberately simple pinhole probe, not the game's camera or screen usage.
    right,forward=camera_axes(yaw); v=sub(point,origin)
    depth=dot(v,forward)
    if depth<=0:return None
    return (dot(v,right)/depth,(v[1]/depth)*(w/h))


def centroid(t):return tuple(sum(v)/3 for v in zip(*t))


def frustum_bbox_width(camera,yaw,points,viewport=1280):
    pos=[screen(camera,p,yaw,w=viewport) for p in points]
    need(all(p is not None for p in pos),"AABB cross/behind near clip")
    xs=[a for a,b in pos];return (max(xs)-min(xs))*viewport/2


def collider_segment(proxy,a,b):
    low,high=[0.,1.]
    d=sub(b,a)
    for k in range(3):
        c=proxy["center_m"][k];hw=proxy["size_m"][k]/2
        if abs(d[k])<1e-12:
            if abs(a[k]-c)>hw:return None
            continue
        q,r=sorted(((c-hw-a[k])/d[k],(c+hw-a[k])/d[k]))
        low=max(low,q);high=min(high,r)
        if low>high:return None
    return low

def contains(q,p,eps=EPS):
    return all(a-eps<=s<=b+eps for a,s,b in zip(q[0],p,q[1]))


def grow(q,pad):
    return [tuple(a-pad for a in q[0]),tuple(b+pad for b in q[1])]


def corners(q):
    return list(itertools.product(*zip(*q)))


def clip_visibility(camera,yaw,region):
    # Fail-safe short proof in one local pinhole model. If each plane cannot
    # exclude all eight corners, the box is potentially visible. This treats
    # partial, near-clip-edge and oblique views conservatively, handles camera
    # inside a box, and never treats a missing center ray as occlusion.
    right,forward=camera_axes(yaw)
    uvr=[(dot(sub(q,camera),right),q[1]-camera[1],dot(sub(q,camera),forward)) for q in corners(region)]
    planes=(lambda u,v,z:z,lambda u,v,z:z-u,lambda u,v,z:z+u,
            lambda u,v,z:z*(720/1280)-v,lambda u,v,z:z*(720/1280)+v)
    return not any(all(p(*v)<-EPS for v in uvr) for p in planes)


def open_sector(camera,target):
    # Intersections with both sides of the actual front slab lets peer
    # reviewers distinguish a real portal sightline from a wall shortcut.
    d=sub(target,camera)
    pts=[]
    for z in (2.40,2.70):
        t=(z-camera[2])/d[2]
        p=add(camera,mu(d,t))
        need(0<t<1 and abs(p[0])<.95 and .001<p[1]<2.395,"not through nominal aperture")
        pts.append(rnd(p))
    return pts


def semantic_witness(mesh,proxies):
    ctr=list(itertools.product((-3.44,-1.47,1.47,3.44),(-1.54,0.,1.54)))
    desks={k:group_top(v,.748,ctr,.655,.2475) for k,v in mesh.items()}
    benches={k:group_top(v,.447,[(x,z+.585) for x,z in ctr],.605,.15) for k,v in mesh.items()}
    need(all(len(v)==2 for a in (desks,benches) for v in a["near"].values()),
         "twelve visibly authored furniture pieces of each kind")
    need(not any(v for a in (desks,benches) for v in a["far"].values()),"far furniture not deliberately omitted")
    objects=Counter(n for n,i,t in mesh["near"])
    need(objects=={"School_Pavilion":4090,"School_Door_L":48,"School_Door_R":48} and len(mesh["far"])==588,
         "expected parked leaf vs far scope")
    leaf_boxes={name:box(x for n,_,t in mesh["near"] if n==name for x in t)
                for name in ("School_Door_L","School_Door_R")}
    portal=[[-1.09,0.,2.27],[1.09,2.42,2.97]]
    useful=[portal,*[grow(b,.02) for b in leaf_boxes.values()]]
    records=[]
    for side,desk_cell in ((-1,(3.44,-1.54)),(1,(-3.44,-1.54))):
        # Eye is on the gallery. Body placement and lens profile are not claimed.
        a=(side*2.2,1.62,4.22); yaw=-side*8
        center_end=add(a,mu(camera_axes(yaw)[1],30))
        h=first(mesh["near"],a,center_end)
        q=hit_info(h,a,center_end)
        need(q["node"]=="School_Pavilion" and abs(q["xyz_m"][0])>1.97 and
             2.77<q["xyz_m"][2]<2.80,"center-ray control should see opaque facade/window, not the desk")
        name,i,t=desks["near"][desk_cell][0]; end=centroid(t); proj=screen(a,end,yaw)
        n=first(mesh["near"],a,end); f=first(mesh["far"],a,end)
        need(n and n[1:3]==(name,i) and f is None and max(abs(c) for c in proj)<.82,
             "expected same eye still sees the desk off-center in near only")
        need(clip_visibility(a,yaw,portal),"conservative portal broad-phase missed actual off-axis ray")
        records.append(dict(eye_m=a,yaw_probe_deg=yaw,center_opaque_hit=q,
             desk_bank_row_xz_m=desk_cell,desk_near_hit=hit_info(n,a,end),desk_far_hit=None,
             desk_screen_ndc=rnd(proj),ray_crosses_actual_open_front_planes_m=open_sector(a,end)))
    # This exact optical witness is well below the nominal trial demotion threshold.
    # No terrain, device, timing, player viewpoint setting or game camera is inferred.
    eye=(0,1.60,95); end=(0,1.80,-3.8575)
    shell_box=box(v for _,_,t in mesh["near"] for v in t)
    width=frustum_bbox_width(eye,0,corners(shell_box))
    a=first(mesh["near"],eye,end); b=first(mesh["far"],eye,end)
    hit=hit_info(a,eye,end); no_desk_long=hit_info(b,eye,end)
    need(84<width<85 and a and b is None and abs(hit["xyz_m"][2]+3.85)<.008,
         "width-only counterexample lost")
    need(clip_visibility(eye,0,portal),"sub-100 px entry should remain visible")
    dist=dict(eye_m=eye,look_target_m=end,viewport_px=[1280,720],projected_near_aabb_width_px=round(width,7),
              visible_chalk_or_board_near=hit,far_to_target=no_desk_long,
              ray_crosses_actual_open_front_planes_m=open_sector(eye,end))
    egress=[]
    for sign,t,leaf in ((-1,"west","School_Door_L"),(1,"east","School_Door_R")):
        a=(sign*1.15,1.58,2.735); b=(sign*1.15,1.58,3.63)
        n=first(mesh["near"],a,b); f=first(mesh["far"],a,b)
        c=first(mesh["near"],b,a); q=first(mesh["far"],b,a)
        need(n and c and n[1]==c[1]==leaf and f is None and q is None,"expected off-axis swept leaf disparity")
        pk=proxies[t+"_leaf_parked"]
        ta=collider_segment(pk,a,b); tb=collider_segment(pk,b,a)
        need(ta is not None and tb is not None and 0<=ta<.10 and 0<=tb<=1,
             "there must still be a fixed proxy in both LODs")
        egress.append(dict(side=t,offset_sample_x_m=sign*1.15,ray_inside_to_gallery_m=[a,b],
               exit_near=hit_info(n,a,b),gallery_to_exit_near=hit_info(c,b,a),
               exit_far=None,gallery_to_exit_far=None,fixed_box=pk["name"],
               fixed_entry_fraction=round(ta,8),fixed_reverse_entry_fraction=round(tb,8),
               note="point sweep outside accepted body center strip; VISUAL mismatch, not camera physics"))
    opaque=[]
    for side in (-1,1):
        for x in (side*2.665,side*4.36):
            a=(x,1.64,4.31); b=(x,1.64,1.45); hits={k:first(m,a,b) for k,m in mesh.items()}
            need(all(v and v[1]=="School_Pavilion" and 2.78<hit_info(v,a,b)["xyz_m"][2]<2.83 for v in hits.values()),
                 "one stock facade window probe changed translucency")
            opaque.append({"row":"front","eye_m":a,"target_m":b,"both_opaque":True})
        for z in (-2.82,-.81,1.18):
            a=(side*6.3,1.85,z); b=(side*3.2,1.85,z); hits={k:first(m,a,b) for k,m in mesh.items()}
            need(all(v and v[1]=="School_Pavilion" and 5.48<abs(hit_info(v,a,b)["xyz_m"][0])<5.56
                     for v in hits.values()),"one source side window changed occlusion")
            opaque.append({"row":"side","eye_m":a,"target_m":b,"both_opaque":True})
    # A negative frustum placement: open front is completely behind this camera.
    need(not any(clip_visibility((0,1.6,6),180,q) for q in useful),"turn-away geometry should not force near")
    return portal,leaf_boxes,dict(near_tabletops=12,far_tabletops=0,near_benches=12,far_benches=0,
      near_parked_leaves=2,far_parked_leaves=0,opaque_stock_window_point_probes=opaque,
      oblique_gallery_cameras=records,distant_center_under_100_px=dist,off_axis_exit_and_reverse=egress)


GUARDS=("actor_presence","camera_inside_or_exit_active","any_camera_view_may_see_room_or_leaves",
        "swept_view_or_shoulder_may_touch_guard","arrival_or_interaction_pending",
        "parked_leaf_state_exact","occlusion_visibility_and_materials_proven")


def decision(guards,width,history,near_resident,quiet_window,matched,mode):
    """Pure stateless offline reference. Values under GUARDS: True, False, None.
    For the first five guards True means risk; final two must be explicitly True.
    Unknown never authorizes a far transition. No time threshold is a native claim.
    """
    need(set(guards)==set(GUARDS) and all(x is None or type(x) is bool for x in guards.values()),"guard schema")
    need(history in ("near","far","new") and type(near_resident) is bool and type(matched) is bool and
         type(quiet_window) is bool and mode in ("source_only_default","reviewed_native_trial"),"state schema")
    need(width is None or (type(width) in (int,float) and math.isfinite(width) and width>=0),"width schema")
    if not matched:return "DEFER_UNMATCHED_ASSET_OR_PROXY"
    risk=any(guards[g] is not False for g in GUARDS[:5]) or any(guards[g] is not True for g in GUARDS[5:])
    if risk or width is None or width>=130 or mode=="source_only_default":
        return "NEAR" if near_resident else "DEFER_NEW_OR_RETAIN_LAST_PROVEN_NEAR"
    if history=="far" and quiet_window:return "FAR"
    if quiet_window and width<100:return "FAR"
    return "NEAR" if near_resident else "DEFER_NEW_OR_RETAIN_LAST_PROVEN_NEAR"


def policy_proofs(geo):
    safe={g:i>=5 for i,g in enumerate(GUARDS)}
    variants=0
    for v in itertools.product((False,True,None),repeat=len(GUARDS)):
        g=dict(zip(GUARDS,v))
        risk=g!=safe
        for hx in ("near","far","new"):
            for available,quiet in itertools.product((True,False),repeat=2):
                for w in (None,99,100,116,130):
                    r=decision(g,w,hx,available,quiet,True,"reviewed_native_trial")
                    allow=not risk and quiet and w is not None and w<130 and (hx=="far" or w<100)
                    if r=="FAR":
                        need(allow,"unsafe FAR decision")
                    elif allow:
                        raise ValueError("unsupported refusal after clear proof")
                    elif not available:
                        need(r=="DEFER_NEW_OR_RETAIN_LAST_PROVEN_NEAR","near unavailable became unsafe far")
                    variants+=1
    for history in ("near","far","new"):
        need(decision(safe,99,history,True,False,True,"reviewed_native_trial")=="NEAR","quiet window ignored")
    need(decision(safe,50,"far",True,True,False,"reviewed_native_trial")=="DEFER_UNMATCHED_ASSET_OR_PROXY","wrong proxy allowed")
    need(decision(safe,50,"far",True,True,True,"source_only_default")=="NEAR","source test unlocked native far")
    immutable={}
    # Feed the actual geometry cases to the policy. Actor counts and camera
    # profiles themselves are not instrumented in this source-only tool.
    for name,g in (
        ("small_visible_board",dict(safe,any_camera_view_may_see_room_or_leaves=True)),
        ("oblique_second_eye",dict(safe,any_camera_view_may_see_room_or_leaves=True)),
        ("one_swept_exit_frame",dict(safe,swept_view_or_shoulder_may_touch_guard=True)),
        ("occupied_while_looking_out",dict(safe,actor_presence=True,camera_inside_or_exit_active=True)),
        ("camera_or_occlusion_unknown",dict(safe,occlusion_visibility_and_materials_proven=None)),
        ("unparked_or_animated_leaf",dict(safe,parked_leaf_state_exact=False)),
        ("pending_enter_soon",dict(safe,arrival_or_interaction_pending=True))):
        w=geo["distant_center_under_100_px"]["projected_near_aabb_width_px"] if name=="small_visible_board" else 85.
        r=decision(g,w,"far",True,True,True,"reviewed_native_trial")
        k=decision(g,w,"far",False,True,True,"reviewed_native_trial")
        need(r=="NEAR" and k=="DEFER_NEW_OR_RETAIN_LAST_PROVEN_NEAR","bad override witness "+name)
        immutable[name]=[r,k]
    # Temporal policy replay with one fixed proxy signature and a continuous
    # path; no geometry piece or occupancy follows the visual LOD state.
    transitions=[
      ("far_outside_all_views",safe,91,True,True,"FAR"),
      ("arriving_actor",dict(safe,arrival_or_interaction_pending=True),91,True,True,"NEAR"),
      ("gallery_exit_lookback",dict(safe,swept_view_or_shoulder_may_touch_guard=True),80,True,True,"NEAR"),
      ("current_frustum_uncertain",dict(safe,occlusion_visibility_and_materials_proven=None),75,True,True,"NEAR"),
      ("safe_quiet_window_not_complete",safe,74,True,False,"NEAR"),
      ("safe_exit_proven_after_quiet",safe,74,True,True,"FAR"),
      ("preexisting_far_loses_quiet_or_preload_horizon",safe,116,True,False,"NEAR"),
      ("quiet_and_preload_horizon_restored",safe,74,True,True,"FAR"),
      ("headset_secondary_view_now_active",dict(safe,any_camera_view_may_see_room_or_leaves=True),74,False,True,
       "DEFER_NEW_OR_RETAIN_LAST_PROVEN_NEAR"),
    ]
    state="near"; out=[]
    for name,g,w,available,quiet,r in transitions:
        actual=decision(g,w,state,available,quiet,True,"reviewed_native_trial")
        need(actual==r,"bad temporal transition "+name)
        if actual in ("NEAR","FAR"):state=actual.lower()
        out.append({"case":name,"result":actual,"fixed_proxy_hash_always":SHA["school-proxies-v2.json"]})
    # Deliberately malformed width/state cases must not become permissive.
    refused=[]
    for name,value in (("nan",float("nan")),("minus",-1),("infinite",float("inf")),("boolean",True)):
        try:decision(safe,value,"far",True,True,True,"reviewed_native_trial")
        except ValueError:refused.append(name)
        else:raise ValueError("malformed width accepted")
    return dict(typed_tri_state_combinations=variants,concrete_near_overrides=immutable,
               explicit_transition_sequence=out,bad_width_values_refused=refused,
               centered_frame_ray_not_visibility_certificate=True,
               clock_free_quiet_input_must_come_from_reviewed_native_controller=True)

def build(school_dir,route_dir):
    read_lods={k:decode(exact(school_dir/f"school_{k}.glb")) for k in ("near","far")}
    authored=json.loads(exact(route_dir/"school-proxies-v2.json"))
    proxies={p["name"]:p for p in authored["proxies"]}
    need(len(proxies)==len(authored["proxies"])==23,"approved 23 fixed shapes")
    portal,leaves,geo=semantic_witness(read_lods,proxies)
    proof=policy_proofs(geo)
    capsule_height=[-0.25,3.38]
    policies={
      "schema":"orom.lr097.school-lod-compatibility/1",
      "scope":"data-only compatibility overlay; no engine state, placement, runtime or device acceptance",
      "stock_visuals":{"commit":STOCK,"path":"../school","sha256":{x:SHA[x] for x in ("school_near.glb","school_far.glb")},
                       "git_blobs":{x:GIT[x] for x in ("school_near.glb","school_far.glb")}},
      "required_fixed_route_contract":{"commit":ROUTE,"path":"../school-route-v1/school-proxies-v2.json",
                                       "sha256":SHA["school-proxies-v2.json"],"git_blob":GIT["school-proxies-v2.json"],
                                       "exactly_one_fixed_proxy_set":True,"proxy_count":23},
      "state_ownership":{"scene_state_independent_of_visual_lod":True,"fixed_proxy_and_parked_leaf_state_does_not_swap":True,
          "do_not_move_or_despawn_residents_furniture_interaction_state":"J1 may only swap visual shells, not actors, names, collision, interaction or authored prop state.",
          "doors":"Static shown-open leaves at original pair only. Do not animate them or rely on parked boxes out of that pose."},
      "guard_volumes":{"coordinates":"unmirrored shell meters +Y up +Z front; apply same rigid inverse as exact shader/draw asset; not collision",
          "portal_conservative_view_aabb_m":portal,
          "exact_parked_visual_leaf_bounds_m":{k:[rnd(x) for x in v] for k,v in leaves.items()},
          "padded_parked_view_or_swept_bounds_m":{k:[rnd(x) for x in grow(v,.02)] for k,v in leaves.items()},
          "near_only_classroom_aabb_m":[[-5.17,-.02,-4.31],[5.17,3.38,2.97]],
          "room_gallery_presence_aabb_m":[[-5.60,capsule_height[0],-4.35],[5.60,capsule_height[1],4.35]],
          "classification":"Conservative trigger regions, not new colliders or certified support. The signed route still ends at the supported gallery and does not certify the external forecourt.",
          "material_scope":"Stock glazing is opaque at static test points. Do not use those rays as a general frustum/occlusion certificate, and do not generate runtime occluders or assume transparent override parity.",
          "visibility_inputs":"Use every rendering eye/feed that can expose the school and its full frustum, including off-axis portions. A negative center ray is never proof. All negative results must honor exact pose/materials, clip planes and reviewed occlusion; otherwise unknown.",
          "swept_visibility":"Keep near when an actor or its eye/shoulder/lookback can expose the room/parked leaves during ingress/egress. Invalidate negative visibility across camera cuts, interpolation, teleport/reload, fixture changes, view expansion, pending occupants, LOD switching and stale/partial camera data."},
      "policy":{"tri_state_signals":list(GUARDS),
                "true_means_near_first_five":True,"last_two_must_be_true_for_far":True,
                "null_or_missing_blocks_far":True,
                "source_default":"near only; if unavailable, defer new activation or retain the last proven valid near without actor despawn",
                "candidate_trial_requires_native_approval":True,"quiet_exclusion_required_even_when_already_far":True,
                "far_trial":"Only with every safety gate positively reconciled, a stable complete quiet/exclusion window and lead-time to re-admit near. Downgrade below 100 px, restore at 130 px or immediately on any trigger. A preexisting far can remain only within the quiet-safe hysteresis zone.",
                "width_px_downgrade_strictly_below":100,"width_px_upgrade_at_or_above":130,
                "thresholds_not_device_performance":True,
                "multi_camera_and_future_pose":"Status false needs proof across all relevant views; the complete quiet/exclusion window must also guarantee sufficient future near re-admission lead time at the validated loading/prediction horizon. Horizon and readiness remain native gates, not a fixed sleep.",
                "malformed_or_stale":"Retain/defer near. Never treat unknown, missing inputs, or arbitrary transform as safe negative.",
                "near_unavailable":"Do not substitute far for occupied, visible or uncertain near. Pre-stage near before interaction and defer a new activation until ready. Do not remove an existing active school or its actors to hide a failed LOD swap."},
      "measured_source_budgets":{"near_triangles":4186,"far_triangles":588,"added_visual_triangles":0,"added_colliders":0},
      "native_holds":{"runtime_owner":"J1","native_lod_camera_occupancy_or_site_verified":False,"a35_or_fps_verified":False,
          "revalidate":"J1 must measure all-view oblique and reverse exit, camera-cut/swept/pitch behavior, occupant arrival/seat persistence, visual-to-proxy fit and shade, dropout-safe near preload/recovery, identical collision on swaps, ordinary controls, forecourt terrain support separately and Galaxy A35 memory/thermal/frame timing. Keep near or defer until exact-source runtime gate is accepted."}}
    raw=js(policies);evidence=dict(school_source=STOCK,route_collider_source=ROUTE,
         contract_sha256=sha(raw),source_inputs_sha256=SHA,source_view_witnesses=geo,
         offline_policy_model=proof, scope="actual glTF mesh rays and offline state only",
         native_lod_placement_verified=False,approved_to_build_apk=False)
    return {"school-lod-contract.json":raw,"school-lod-evidence.json":js(evidence)}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stock",type=Path,default=HERE.parent/"school")
    p.add_argument("--route",type=Path,default=HERE.parent/"school-route-v1")
    p.add_argument("--emit",type=Path)
    a=p.parse_args()
    outputs=build(a.stock,a.route)
    if a.emit:
        path=a.emit.resolve()
        need(not path.is_relative_to(a.stock.resolve()) and not path.is_relative_to(a.route.resolve()),"never overwrite source")
        path.mkdir(parents=True,exist_ok=True)
        for name,b in outputs.items():
            with (path/name).open("xb") as f:f.write(b)
    else:
        for name,b in outputs.items():need((HERE/name).read_bytes()==b,"witness/contract did not replay: "+name)
    print(json.dumps({k:sha(v) for k,v in outputs.items()},sort_keys=True))


if __name__=="__main__":
    main()
