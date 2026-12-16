#!/usr/bin/env python3
"""Independent LR106 Chekal two-house static placement and geometry. No scene or engine."""
import argparse
from itertools import product
import hashlib
import json
import math
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import types

import numpy as np
from scipy.spatial import ConvexHull

BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
HISTORIC="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
FLEET="f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8"
D="game/lr106_chekal_housing/"
DATA=D+"chekal_housing_v1.json"
GEOM=D+"chekal_geometry_v1.json"
AUTHOR={
  "README.md":"dcfb8f884980e91bf71310c5b987f70f0efa262983a0975e7018fe820ccb4222",
  "chekal_land.py":"f2280467872f1d275638778533463356474b09c23b5fed3f12e8db471957f716",
  "verify_chekal.py":"0ecc1aac9e83e28e7c9a6c1acda09a10a51fc0e5799283680cfe74991890ec61",
  "handoff/PLACEMENT.md":"935ff27f71f5bfec85d4b8bf5235e76e528199186da3c8d19b8e4acce1231d2f",
  "handoff/evidence.json":"7a1f408fb61eff02d8c4832092fd479de9e38d365149b6fed44309c74108449f",
  "handoff/input-lock.json":"46367f8785128947e4c5c632e0ce5233d4e375e2a386a6f2ba29de6d259ab529",
  DATA:"5515122c065dae610c5e2f8a658842e7ddccce9071f9a92c386590b05f832d5b",
  GEOM:"64aaf96ee3d19c24763d5413909e2a30ff7cd18f4c0da7f4ff61ac47c474afe1"}
PEERS={
  "house":("orom-lr106-housing-peer/independent_housing.py","ba11c2d4b8b1160273e77851a8f5c6b11051b57f1b06a89d6afb72791d38da6e"),
  "travel":("orom-lr106-travel-spine-peer/independent_travel.py","1b46b37982921d347b5306eb3c37e574636ba52dc5cf129580b919ee82eb18eb")}
OLD={
  "roster.v1.json":"7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0",
  "rural_home_plots.gd":"870bc3b11228538cc36c0acf0bd657d8b723c0ba",
  "bogiston_p023_home.gd":"39d5387244ea1eea582305d71ae207cd79af45bb",
  "fleet_parking_catalog.gd":"3728f7ad4330c603f0dfefb4497640f259129c40"}
SIBLINGS={
  "travel":("orom-lr106-travel-spine/game/lr106_travel/travel_spine.gd","483cc6ddbf1f1e174db4124856f74da68c860734c025ede4f5e5959f4c00ab58"),
  "civic_data":("orom-lr106-civic-services/civic-sites-v1/game/lr106_civic/sites.json","cb9876979857d035fa19fb19d85509e69da65ede615aa81d2afd13a90615e060"),
  "civic_evidence":("orom-lr106-civic-peer/independent-civic-v1-result.json","30d36b60fceb66c1f77733655f8d31049a831fc855b2f9e1f0120ee7a918ad71"),
  "goat":("orom-lr106-livestock/site-review.NON_RUNNABLE.json","6822cd4cb9dd56053a579ec0726e5c6aae23e6b422c5753eb3447e0f9c7c6905")}
NUM=r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)"
SITE=(-250.,800.)
EPS=1e-7

def need(ok,m):
    if not ok: raise ValueError(m)

def sha(b): return hashlib.sha256(b).hexdigest()
def oid(b): return hashlib.sha1(("blob "+str(len(b))+"\0").encode()+b).hexdigest()
def dim(v,n=8):return round(float(v),n)

def get(p,s=None,git=False):
    p=p.absolute()
    need(p.is_file() and p==p.resolve() and p.stat().st_size<32*1024*1024,"nonregular/unpinned local input "+str(p))
    b=p.read_bytes()
    need(s is None or (oid(b) if git else sha(b))==s,"wrong immutable input "+str(p))
    return b

def import_peer(p, key):
    f,s=PEERS[key]
    path=p/f
    m=types.ModuleType("chekal_new_independent_"+key)
    m.__file__=str(path);sys.modules[m.__name__]=m
    exec(compile(get(path,s),str(path),"exec"),m.__dict__)
    return m

def g(repo,*params):
    env=dict(os.environ,GIT_NO_LAZY_FETCH="1",GIT_NO_REPLACE_OBJECTS="1",GIT_OPTIONAL_LOCKS="0",
             GIT_CONFIG_NOSYSTEM="1",GIT_CONFIG_GLOBAL="/dev/null",GIT_TERMINAL_PROMPT="0")
    return subprocess.check_output(["git","--git-dir="+str(repo),*params],env=env)

def quotes(s,*terms):
    for t in terms:need(t in s,"missing exact source statement "+t)

def rect(points):
    points=np.asarray(points)
    return np.vstack([points.min(axis=0),points.max(axis=0)])

def corners(box):
    return list(product(*zip(*box)))

def xz(box3):
    return np.asarray(box3)[:,[0,2]]

def gap_rect(a,b):
    return float(np.linalg.norm(np.maximum(0,np.maximum(a[0]-b[1],b[0]-a[1]))))

def route_rect(a,b,w=.5):
    return rect((a,b))+np.array([[-w,-w],[w,w]])

def ordered_rect(a):
    q=np.asarray(a)
    return np.array([q[0],(q[1,0],q[0,1]),q[1],(q[0,0],q[1,1])])

def p_seg(p,a,b):
    d=b-a
    t=max(0.,min(1.,float(np.dot(p-a,d)/np.dot(d,d))))
    return math.dist(p,a+t*d)

def polygon_dist(a,b):
    # SAT for convex overlap, Euclidean vertex-edge distance when strictly separate.
    for poly in (a,b):
        for u,v in zip(poly,np.roll(poly,1,axis=0)):
            d=v-u; axis=np.array([-d[1],d[0]])
            p=a@axis;q=b@axis
            if max(p.min()-q.max(),q.min()-p.max())>EPS:
                ds=[p_seg(p0,u0,v0) for s,t in ((a,b),(b,a)) for p0 in s for u0,v0 in zip(t,np.roll(t,1,axis=0))]
                return min(ds)
    return 0.

def refuse(fn,at):
    try: fn()
    except ValueError:return True
    raise ValueError("needed exact negative did not block: "+at)

def world_transform(row,points):
    s=math.sin(math.radians(row["yaw_degrees"]));c=math.cos(math.radians(row["yaw_degrees"]))
    m=np.array([[c,0,s],[0,1,0],[-s,0,c]])
    need(row["yaw_degrees"] in (-90,90) and np.linalg.det(m)>.9999,"not authored cardinal compound basis")
    return np.asarray(points)@m.T+np.asarray(row["center_m"])

def endpoint(row,gx,y,z):
    return world_transform(row,[(gx,y,z)])[0]

def paired_phys(h,row,kit,ramp):
    faces=ramp.t
    volumes=[]
    covered=[]
    for e in kit["room_ramp_convex_shapes"]:
        points=np.array(e["vertices"])
        hull=ConvexHull(points)
        lower,upper=points.min(axis=0),points.max(axis=0)
        ids=np.flatnonzero(np.all((faces>=lower[None,None,:]-EPS)&(faces<=upper[None,None,:]+EPS),axis=(1,2)))
        tris=faces[ids]
        need(len(ids)==16 and len(points)==10,"room ramp constituent or primitive count drift")
        eq=hull.equations; n=eq[:,:3].T;d=eq[:,3]
        eps=np.max(np.einsum("tvs,sp->tvp",tris,n)+d)
        faceslip=max(np.min(np.max(np.abs(t@n+d),axis=0)) for t in tris)
        need(eps<1e-6 and faceslip<1e-6,"raw triangle not on convex collision envelope")
        v=np.sum(np.cross(tris[:,0],tris[:,1])*tris[:,2])/6.0
        need(abs(v-hull.volume)<1e-7 and v>.11,"hull bridges art void or source triangles reverse")
        k=np.round(tris.reshape(-1,3),5)
        need({tuple(q) for q in k}=={tuple(q) for q in np.round(points,5)},"ramp points differ from real surface")
        covered.extend(ids)
        volumes.append({"entry":e["entry_id"],"volume_mesh_and_hull_m3":dim(v),"support_plane_deviation_m":dim(faceslip,10)})
    need(len(covered)==len(faces)==32 and len(set(covered))==32,"double-support triangle or uncovered ramp")
    return volumes

def gates_and_beds(row,kit,meshes,h,inventory,old_near,resource):
    must=need; beds=[]; stored=kit["bed_collision_boxes"]
    must(len(stored)==len(row["beds"])==3,"three distinct assigned beds required")
    all_boxes=[(b["kind"],h.arr(b["minimum"]),h.arr(b["maximum"])) for b in kit["fixed_boxes"]]
    must([(b["kind"],b["minimum"],b["maximum"]) for b in kit["fixed_boxes"]]==
         [(b["kind"],b["min"],b["max"]) for b in inventory["proxy_boxes"]],"collision boxes changed outside acceptance")
    all_boxes.append(("plaque",*map(h.arr,kit["plaque_box"])))
    for entry,(layout,body) in enumerate(zip(row["beds"],stored)):
        matrix=np.array([layout["width"],layout["length"]])*0.5
        if layout.get("axis_yaw_degrees",0)==90: matrix=matrix[::-1]
        a,b=np.array(layout["center_xz"])-matrix,np.array(layout["center_xz"])+matrix
        lo=np.array([a[0],0.,a[1]]);hi=np.array([b[0],layout["top"],b[1]])
        must(body["bed_id"]==layout["bed_id"] and np.allclose(body["bounds"],(lo,hi)),
             "assigned resident mattress dimensions/rotation disagree")
        for prior in beds:
            must(not h.box_contact(lo,hi,prior[1],prior[2]),"assigned beds overlap")
        beds.append((layout["bed_id"],lo,hi))
        for tier in ("near","far"):
            art=meshes[tier]
            must(not art.contact(lo+[-.01,.016,-.01],hi+[.01,0,.01]),"assigned mattress intersects stock shell/fixed art")
            must(all(abs(art.support(x,z))<.006 for x in np.linspace(a[0],b[0],5)
                     for z in np.linspace(a[1],b[1],5)),"actual stock floor under mattress not level")
        approach=layout["approach"]
        ax=np.array((approach[0],approach[2]))
        must(.47<=gap_rect(rect([ax]),xz((lo,hi)))<=.65,"bed approach not alongside matching mattress")
    all_boxes.extend(beds)
    paving,tilt=h.strip_review(kit,row)
    steps=h.half_openings(paving,row,meshes["near"],meshes["far"])
    y=endpoint(row,row["gate_x"],-.024,row["lot_front_z"]+.10)
    s=endpoint(row,row["gate_x"],-.074,row["shoulder_z"])
    must(np.allclose(s[[0,2]],row["stock_verge_route_xz"][0]) and abs(s[1]-34)<EPS,
         "stock route begins detached from exact sloping apron toe")
    must((y[0]-row["center_m"][0])*(row["center_m"][0]-SITE[0])<0,"door faces away from existing lane")
    walks={}
    for b in row["beds"]:
        walks[b["bed_id"]]=h.route_cert(b,all_boxes,meshes,paving)
    z=row["lot_front_z"]; x=row["gate_x"]
    gate_block=("closed door control",h.arr((x-.65,-.07,z-.07)),h.arr((x+.65,2.04,z+.07)))
    must(refuse(lambda:h.route_cert(row["beds"][0],all_boxes+[gate_block],meshes,paving),"closed gate"),"gate obstruction control")
    contrary,_=h.parse_triangles(old_near)
    alt=dict(meshes);alt["near"]=contrary
    must(refuse(lambda:h.route_cert(row["beds"][0],all_boxes,alt,paving),"old uncorrected exact mesh"),"absent accepted trim control")
    source_points=np.concatenate([meshes["near"].t.reshape(-1,3),meshes["far"].t.reshape(-1,3)])
    # Actual geometry parts and every named fixed collider, not just an owner-provided ground polygon.
    physical_points=np.array([x for b in all_boxes if b[0]!="plaque" and not re.match(r"bog_home_",b[0]) for x in corners(b[1:])])
    pure=rect(world_transform(row,source_points)[:,[0,2]])
    full=rect(world_transform(row,np.r_[source_points,physical_points])[:,[0,2]])
    # Keep external lot comparison identical to author only if adding real fixed extents does not enlarge it.
    must(np.allclose(pure,full,atol=3e-6,rtol=0),"physical proxy extents outgrow authored simple near/far lot")
    plaza = rect(world_transform(row,corners(kit["plaque_box"]))[:,[0,2]])
    # The independent occupied envelope includes the complete compound, accepted apron sweep and each cardinal route piece.
    inner=rect(world_transform(row,[[row["gate_x"]+dx,0,z]
            for dx in (-.67,.67) for z in (row["lot_front_z"],row["shoulder_z"])])[:,[0,2]])
    parts={"lot":full,"apron":inner,"plaque":plaza}
    knots=np.array(row["stock_verge_route_xz"])
    for i,(p,q) in enumerate(zip(knots,knots[1:]),1):
        must(sum(abs(np.asarray(p)-np.asarray(q))>EPS)==1,"unproved off-axis dogleg")
        parts[f"leg{i}"]=route_rect(p,q)
    out={"measured_gate_world_xyz_m":list(map(dim,y)),"stock_apron_toe_xyz_m":list(map(dim,s)),
         "actual_raw_triangles":{k:len(v.t) for k,v in meshes.items()},"room_slope_convex_analysis":paired_phys(h,row,kit,meshes["ramp"]),
         "actual_near_far_gate_step_support":steps,"yard_collision_plane_support":tilt,"actual_assigned_sweep":walks,
         "wrong_original_mesh_refused":True,"closed_gate_refused":True,"bed_records":len(beds)}
    return out,parts

def protected(stock,raw,sib,tr):
    source=stock["game/rural_layout.gd"]
    qb=re.search(r'(?s)\{"id":"bogiston".*?"homes":\[(.*?)\],\s*"community":Vector2\(([^)]+)\)',source)
    homes=re.findall(r'"id":"([^"]+)".*?"center":Vector2\(([^)]+)\).*?"household":"([^"]+)"',qb[1])
    hh={k:(tuple(map(float,x.split(","))),hid) for k,x,hid in homes}
    hh["bog_bakery_service"]=(tuple(map(float,qb[2].split(","))),None)
    need(len(hh)==4,"three existing homes + old service")
    quotes(stock["game/settlement.gd"],"side*8.35","0,-11.7","else 11.2","node.rotation.y = -PI/2 if center.x<site_center.x else PI/2")
    exact={}
    for name,((x,z),who) in hh.items():
        x0,x1=(x-11.26,x+11.76) if x<-250 else (x-11.76,x+11.26)
        exact[name]=np.array([[x0,z-8.41],[x1,z+8.41]])
    quotes(stock["game/product_world.gd"],'"id":"bogiston_pickup"',"Vector2(-235,840)")
    exact["stock_bog_owned_utility_parking"]=np.array([[-238.1,836.9],[-231.9,843.1]])
    hist={}
    house=raw["rural_home_plots.gd"]
    for k,who,x,z in re.findall(r'"id":"(bog_infill_0[12])","site":"bogiston","household":"([^"]+)","center":Vector2\(([^,]+),([^)]+)\)',house):
        x,z=float(x),float(z); s=-1 if x<-250 else 1
        a,b=sorted((x+s*-10.0,x+s*5.1))
        hist[k]=np.array([[a,z-5.15],[b,z+5.15]])
        need(who=="household_p02"+k[-1],"wrong historical occupant")
    need(len(hist)==2,"richer p021/p022 absent")
    third=raw["bogiston_p023_home.gd"]
    quotes(third,'"household":"household_p023"')
    for k,d in re.findall(r"const (PAD|REAR_YARD|YARD_FOOTWAY|YARD_LINK):=Rect2\(([^)]+)\)",third):
        x,z,w,l=map(float,d.split(","))
        hist["bog_infill_03_"+k]=np.array([[x,z],[x+w,z+l]])
    need(len(hist)==6,"richer p023 reservations absent")
    art=json.loads(sib["civic_data"])["placements"][0]
    quotes(sib["travel"],"BOG_BOUNDS := Rect2(-299.0,795.0,54.0,10.0)")
    hist["lr106_chikal_west"]=np.array([[-299,795],[-245,805]])
    evidence=json.loads(sib["civic_evidence"])
    hist["clinic_AND_approach_frozen_source_only"]=np.array([[-234.7,794.08],[-217.28,805.92]])
    goat=json.loads(sib["goat"])["provisional_only"]
    gp=np.array(goat["pen_xz_lo_hi"]).reshape(2,2)
    for i,(a,b) in enumerate(zip(goat["caretaker_approach_source_hypothesis_xz"],goat["caretaker_approach_source_hypothesis_xz"][1:])):
        hist["provisional_goat_caretaker_"+str(i)]=route_rect(a,b,1.)
    hist["historic_goat_pen_provisional_guard"]=gp+np.array([[-2,-2],[2,2]])
    need(art["root"]==[-221,34.025,800] and evidence["historical_cross_cut_conflict"]["exact_source_overlap_volume_m3"]==2.398336,
         "separate p022/clinic conclusion not observed")
    overlap=np.minimum(hist["bog_infill_03_PAD"][1],gp[1])-np.maximum(hist["bog_infill_03_PAD"][0],gp[0])
    need(np.all(overlap>0),"p023/pinned goat reservation no longer independently conflicts")
    fleet=raw["fleet_parking_catalog.gd"]
    sizes={k:tuple(map(float,(w,l))) for k,w,l in re.findall(
          r'"(\w+)":\{"model":"[^"]+".*?"half":Vector2\(('+NUM+r'),('+NUM+r')\)',fleet)}
    covered={}
    for k,role,x,z,yaw in re.findall(r'"id":"(pool_bogiston_0[1-4])","kind":"([^"]+)","site":"bogiston","at":Vector2\(('+NUM+r'),('+NUM+r')\),"yaw":('+NUM+r')',fleet):
        center=np.array([float(x),float(z)]); angle=float(yaw)
        side=np.array([math.cos(angle),-math.sin(angle)]); fore=np.array([math.sin(angle),math.cos(angle)])
        w,l=sizes[role]
        pts=np.array([center+s*side*w+t*fore*l for s,t in ((-1,-1),(1,-1),(1,1),(-1,1))])
        covered[k]=(pts,rect(pts)+np.array([[-1,-1],[1,1]]))
    need(len(covered)==4,"missing #38 historically reserved rotated physical bays")
    return exact,hh,hist,covered,{"original_p022_vs_clinic_source_m3":2.398336,"original_p023_vs_goat_source_m2":dim(np.prod(overlap))}

def road_data(src,t):
    roads=t.road_rows(src)
    stream=t.triples(re.search(r"(?ms)^const STREAM := \[(.*?)\]",src)[1])
    bridges=t.bridge_rows(src)
    return roads,stream,bridges

def roads_at(xz,rd,t):
    roads,stream,bridges=rd
    candidates=[(*t.lane(xz,points,w),name) for name,(w,points) in roads.items()]
    for x,z,lev,name in ((-250.,800.,34.,"bogiston"),(280.,1530.,92.,"chashmasor")):
        candidates.append((abs(math.hypot(xz[0]-x,max(abs(xz[1]-z)-26.0,0.0))-12.),lev,3.,name))
    return candidates

def grade_proof(pts,rd,t):
    out=[];water=[]
    for x,z in pts:
        # Exact #90 source branch: stock village flattened first, outside orchard, bank and canyon removal.
        need(max(abs(x+250),abs(z-800))<=48 and math.dist((x,z),(-380.,718.))>82 and z<1792,"stock flat village proof scope")
        d,y,_=t.lane((x,z),rd[1],0.)
        bank=max(15.,min(85.,abs(34-y)*2.4+9.))
        need(d>bank+EPS and d>4.5,"water cuts into stock slope")
        water.append(d-bank)
        road=min(roads_at((x,z),rd,t),key=lambda p:p[0])
        need(road[1]==34,"local road pulls floor off stock plane")
        for tag,(c,axis,length) in rd[2].items():
            lateral=((x-c[0])*axis[2]-(z-c[2])*axis[0])/math.hypot(axis[0],axis[2])
            axial=((x-c[0])*axis[0]+(z-c[2])*axis[2])/math.hypot(axis[0],axis[2])
            need(abs(axial)>max(length*.5,19.) or abs(lateral)>8.,"unexpected real bridge footprint/cut")
        # Exact world_stream HeightMapShape3D stores y / spacing as f32.
        y_f32=struct.unpack("<f",struct.pack("<f",34./2))[0]*2
        need(y_f32==34.0,"f32 stock floor drift")
        out.append(y_f32)
    return out,min(water)

def vertices(b):
    lo,hi=b
    return [(2*i-768,2*j-24) for i in range(math.floor((lo[0]+768)/2),math.ceil((hi[0]+768)/2)+1)
            for j in range(math.floor((lo[1]+24)/2),math.ceil((hi[1]+24)/2)+1)]

def plot_ground(row,parts,rd,t,exterior,others,bays,r):
    scope=rect(np.concatenate(list(parts.values())))
    support=vertices(scope); out,band=grade_proof(support,rd,t)
    need(len(out)==r["actual_lod0_support_count"],"actual stock collision vertex coverage differs")
    in_cut={k:min(gap_rect(v,x) for v in parts.values()) for k,x in exterior.items()}
    hist={k:min(gap_rect(v,x) for v in parts.values()) for k,x in others.items()}
    fleet={}
    for k,(poly,guard) in bays.items():
        d=min(gap_rect(v,guard) for v in parts.values())
        m=min(polygon_dist(ordered_rect(v),poly) for v in parts.values())
        need(d>.01 and m>1+.01,"actual rotated #38 bay footprint or inflated guard intersects new route/yard")
        fleet[k]={"rotated_actual_boundary_gap_m":dim(m),"beyond_overbounding_plus_1m_guard_m":dim(d)}
        need(abs(d-r["reservation_margins_m"][k+"_historical_fleet_1m_turn_guard"])<1e-6,"exact #38 bay margin not reproduced")
    need(min(in_cut.values())>2.08 and min(hist.values())>28.,"owned old ground, p02x, civic or goat reserve displaced")
    foot=row["stock_verge_route_xz"]
    must_end=foot[-1]
    # Reach the north round endcap at the exact stock gravel boundary, not on an invented terrain / lane.
    center=np.array([-250.,774.]); origin=np.array(must_end)-center
    road=center+origin*(14.97/np.linalg.norm(origin))
    join=route_rect(must_end,road,.425)
    need(np.allclose(road,r["short_existing_gravel_handoff_m"][::2],atol=1e-6,rtol=0)
         and 1.<=math.dist(must_end,road)<=1.2,"proposed verge doesn't meet road in old collision geometry")
    need(all(gap_rect(join,b)>.01 for b in [*exterior.values(),*others.values(),*(v[1] for v in bays.values())]),
         "verge-to-actual-stock connection runs into reserved footprint")
    hand=vertices(join);grade_proof(hand,rd,t)
    need(len(hand)==9,"whole connected terrain handoff sample coverage drift")
    # Lower bound from 1-Lipschitz distance to each stock centre; not native traffic clearance.
    margins={}
    for k,window in parts.items():
        lo,hi=window
        steps=np.maximum(np.ceil((hi-lo)/.13).astype(int),1)
        deficit=.5*math.hypot(*((hi-lo)/steps))
        est=min(min(d-w for d,_,w,_ in roads_at((x,z),rd,t))
                for x in np.linspace(lo[0],hi[0],int(steps[0])+1) for z in np.linspace(lo[1],hi[1],int(steps[1])+1))-deficit
        need(est>.23,"art/route swept part crosses stock carriageway before verge handoff")
        margins[k]=dim(est)
    return {"actual_stock_2m_vertices":len(out),"additional_gravel_handoff_vertices":len(hand),"stock_floor_m":34.,
         "minimum_beyond_channel_grade_influence_m":dim(band),"independent_stock_road_lower_clearance_by_piece_m":margins,
         "old_90_lots_and_pickup_gap_m":dim(min(in_cut.values())),"known_other_scope_gap_m":dim(min(hist.values())),
         "all_four_rotated_public_38_bays":fleet,"terrain_gravel_extension_m":dim(math.dist(must_end,road))}

def save_check(row,kit,stock,r,rd,t,old,other,bays):
    src=stock["game/world_save.gd"]; data=r["future_ordinary_continue_hold"]
    quotes(src,"game.player.global_position","game.player.global_position=value.player.position+Vector3.UP*.06")
    pos=np.asarray(data["stock_legal_ground_m"])
    proof=vertices(rect([pos[[0,2]]]))
    grade_proof(proof,rd,t)
    need(pos[1]==34 and all(gap_rect(rect([pos[[0,2]]]),x)>0 for x in [
        *old.values(),*other.values(),*(v[1] for v in bays.values())]),
        "not lawful stock protected old position")
    v=pos-np.asarray(row["center_m"]); s=1 if row["yaw_degrees"]==90 else -1
    # Inverse of exact cardinal transform. Original restore moves +.06m, still intersects fixed new wall.
    local=np.array([-s*v[2],v[1]+.06,s*v[0]])
    in_wall=[k for k in kit["fixed_boxes"] if k["kind"]=="wall" and
             np.all(local[[0,2]]>=np.asarray(k["minimum"])[[0,2]]-EPS) and
             np.all(local[[0,2]]<=np.asarray(k["maximum"])[[0,2]]+EPS) and
             k["minimum"][1]<local[1]+1.74 and k["maximum"][1]>local[1]+.29]
    need(in_wall,"old valid-position/new collision incompatibility missing")
    return {"original_old_ground_fixture":pos.tolist(),"restore_lift_m":.06,"collision_with_new_fixed_wall":True,
            "native_or_owner_save_read":False}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for a in ("candidate","shared","stock-git","inputs"):p.add_argument("--"+a,required=True,type=Path)
    a=p.parse_args()
    package=a.candidate
    need({q.relative_to(package).as_posix() for q in package.rglob("*") if not q.is_dir() or q.is_symlink()}==set(AUTHOR),
         "frozen eight-file geometry-only allowlist differs")
    src={k:get(package/k,v) for k,v in AUTHOR.items()}
    l=json.loads(src["handoff/input-lock.json"]); e=json.loads(src["handoff/evidence.json"])
    data=json.loads(src[DATA]);geo=json.loads(src[GEOM])
    need(geo["must_not_mount"] is True and geo["active_collision_provider_absent"] is True and e["native_or_current_scene_mounted"] is False and
         l["source_changes_only"]==[DATA,GEOM] and len(data["plots"])==2,"unexpected mounted/default/roster changes")
    need(g(a.stock_git,"cat-file","commit",BASE).startswith(("tree "+TREE+"\n").encode()),"wrong exact public cutoff")
    stock={}
    for k,git in l["exact_base_git_blobs"].items():
        doc=g(a.stock_git,"show",BASE+":"+k)
        need(oid(doc)==git,"public #90 source drift "+k);stock[k]=doc.decode()
    quotes(stock["game/world_stream.gd"],"CELL_SIZE:=64.0","GRID_STEPS:=[2.0,4.0,8.0,32.0]","values[index]=heights[index]/step","HeightMapShape3D.new()")
    quotes(stock["game/rural_layout.gd"],"smoothstep(48.0,76.0,maxf(absf(d.x),absf(d.y)))","clampf(absf(ground-stream.y)*2.4+9.0,15.0,85.0)")
    quotes(stock["game/village_residents.gd"],"shape.radius = 0.42")
    quotes(stock["game/player.gd"],"capsule.radius = 0.29","_standing_height := 1.74")
    old={f:get(a.inputs/f,git,True).decode() for f,git in OLD.items()}
    roster={h["id"]:h for h in json.loads(old["roster.v1.json"])["households"]}
    sib={k:get(a.shared/f,v).decode() for k,(f,v) in SIBLINGS.items()}
    H=a.shared/"orom-lr093-asset-mobile/houses";T=a.shared/"orom-lr093-house-threshold/houses-threshold-v1"
    ref=json.loads(get(H/"inventory.json",l["inventory_git_blob"],True))
    threshold=json.loads(get(T/"threshold-contract.json",l["threshold_contract_sha256"]))
    get(a.shared/"orom-lr093-house-threshold-peer/independent-threshold-result.json",l["threshold_peer_sha256"])
    house=import_peer(a.shared,"house"); travel=import_peer(a.shared,"travel")
    existing,hh,hist,bays,old_cross=protected(stock,old,sib,travel)
    expected=set(hh)|{"stock_bog_owned_utility_parking","bog_infill_01","bog_infill_02","bog_infill_03",
            "lr106_chikal_suman","lr106_chikal_west","lr060_bog_family_03_goat",*bays}
    need(set(data["protected_existing"])==expected,"protected public ID list drift")
    for f,(_,user) in hh.items():
        if user is not None: need(roster[user]["home_binding"]=={"state":"existing_home","home_id":f},"stock home bound to changed family")
    for suffix in (1,2,3):
        need(roster[f"household_p02{suffix}"]["home_binding"]=={"state":"existing_home","home_id":f"bog_infill_0{suffix}"},"old p021–023 home overwritten")
    rd=road_data(stock["game/rural_layout.gd"],travel)
    result={};used=set();footprints={}
    for row in data["plots"]:
        hx=row["home_id"]; t=row["template"]; need(hx in {"bog_home_p029","bog_home_p028"} and hx not in result,"candidate swaps existing plot")
        owner=roster[row["household_id"]]
        members=[x["id"] for x in owner["members"]]
        need(owner["site_id"]=="bogiston" and owner["home_binding"]=={"state":"awaiting_placement","plot_key":row["plot_key"]}
             and members==row["members"]==[b["resident_id"] for b in row["beds"]] and len(members)==3 and not used.intersection(members),
             "not actual exclusive beds for three exact pending family member IDs")
        used.update(members);meshes={}
        kit=geo["plots"][hx]; comp=threshold["compound_assets"][t]
        refs=geo["resources"][t]
        for k,v in refs.items():
            expected={"near":"corrected_near","far":"matching_unchanged_far","ramp":"optional_static_ramps"}[k]
            approved=comp[expected]
            need(v["sha256"]==approved["sha256"],"geometry asset hash is not issue-approved exact derivative")
            path=(H if v["source"]=="houses" else T)/v["leaf"]
            meshes[k],node=house.parse_triangles(get(path,v["sha256"]))
        old_mesh=get(H/(t+"_near.glb"),threshold["stock_inputs_git_blobs"][t+"_near.glb"],True)
        body,parts=gates_and_beds(row,kit,meshes,house,ref["compounds"][t],old_mesh,refs)
        terrain=plot_ground(row,parts,rd,travel,existing,hist,bays,e["plots"][hx]["geometry_and_stock_placement"])
        saves=save_check(row,kit,stock,e["plots"][hx],rd,travel,existing,hist,bays)
        result[hx]={**body,**terrain,"future_reconciled_continue_only":saves,"member_ids":members}
        footprints[hx]=parts
    p1,p2=footprints.values()
    need(min(gap_rect(x,y) for x in p1.values() for y in p2.values())>22.20,"plots/outer route rectangles intersect")
    # Exact unapproved shortcuts reproduce a collision with real rotated polygon, not only its rectangular enclosure.
    for k,hx,nodes,car in [("west","bog_home_p029",[[-272.05,758.85],[-263.,758.85],[-263.,764.3]],"pool_bogiston_04"),
                           ("east","bog_home_p028",[[-222.55,759.27],[-240.9,759.27],[-240.9,761.63]],"pool_bogiston_01")]:
        need(any(polygon_dist(ordered_rect(route_rect(u,v)),bays[car][0])<=EPS for u,v in zip(nodes,nodes[1:])),
              "historical parked-body shortcut negative didn't intersect")
    r={"scope":"independent exact recipe geometry only, not native mount or true family occupancy",
       "candidate_sha256_evidence":AUTHOR["handoff/evidence.json"],"candidate_sha256_housing":AUTHOR[DATA],
       "candidate_sha256_geometry":AUTHOR[GEOM],"exact_frozen_files_count":len(AUTHOR),"public_stock_git_blobs":len(stock),
       "actual_verified_2m_baseline_vertices":sum(v["actual_stock_2m_vertices"] for v in result.values()),
       "historical_source_blobs":OLD,"historic_roster_commit":HISTORIC,"historic_fleet_commit":FLEET,
       "old_p022_clinic_p023_goat_still_separately_held":old_cross,"distinct_immutable_protected_labels":len(expected),
       "continuous_two_way_intervals":sum(d["forward_plus_reverse_intervals"] for row in result.values() for d in row["actual_assigned_sweep"].values()),
       "plots":result,"physical_static_shortcut_controls_blocked":2,"actual_old_creative_or_user_saves_opened":False,
       "native_active_scene":False,"geometry_only_accepted":True}
    print(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True))

if __name__=="__main__":main()
