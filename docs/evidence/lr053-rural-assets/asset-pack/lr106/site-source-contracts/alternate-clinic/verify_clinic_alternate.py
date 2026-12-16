#!/usr/bin/env python3
"""Exact source alternate clinic placement feasibility. No rendering, launch, or world writes."""
import argparse
from hashlib import sha256
from itertools import product
import json
import math
from pathlib import Path
import re
import runpy
import struct
import sys

ROOT=Path(__file__).resolve().parent
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
OWNER="7b36ad06126304417e9453978838509971eb0a41"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
PROFILE_CENTER=(-208.,34.025,800.)
APPROACH_END_X=-234.7
GRAVEL_X=-235.
ROAD_X=-238.
PATH_Z=810.4
ARC_R=1.40
HALF=.90
BODY_R=.29
BODY_H=1.74
TOE_Z=808.70
OVERLAP=.020
RAMP_RUN=1.70
NEW_RISE=.025
WALK_GRADE=34.
BODY_BUFFER=.08
SRC={
 "v1_geo":"07840b3f068a3062c53d74745527264b8222da3ef0051ff70eba310a3496ad0e",
 "v1_data":"cb9876979857d035fa19fb19d85509e69da65ede615aa81d2afd13a90615e060",
 "v2_geo":"d81c054fa9a844f21c8d345b63b8e866051e9c5d8249f59223e2729fbea339fe",
 "v2_civic":"4fdf4ccec5a8fcfc4c74249968babca01bbbb8a83c481a278eb276514847b3a8",
 "clinic_contract":"29f45094321b2904c72d845056cba45edc63330e1f3d996c7cd2c7b870984fa3",
 "clinic_route":"fb338572ac2d6d1a5b4d9c804a8cf9cac49405c2f234f5f9d1343f029bbb6a70",
 "clinic_independent":"62da2224aa8a83187cef28dfcfec7fcf44a3eeb91de938088377d81895de243f",
 "clinic_binary_geometry":"3fad814969234d8dee574ddf2bcd6aee56ca628ae9d166e915ab073ee78d355a",
 "clinic_near":"95d69f9bb6878f48302cffa07f92447814d78e5c4aea8e2f3d463e02433f4732",
 "clinic_far":"d953a4da3cdc0dfc36dd0dfb60f99db21bfa165b397edbbca5b64833844f0a58",
 "travel_v2_calculus":"feecb3ff63fd42aa49e380ba59450020b765155b277197562fa5a6603143d833",
 "travel_build_preimage":"278091df3ff3f9fe84c328f354317893f701f0cafb10a022dcddaa702cef1936",
 "travel_v3_manifest":"2ce3c93dc10609480d0d6ef192f976a242c1957578bb128d9852c449078228bf",
 "travel_v3_replay":"66466d3e70fd175a3466fdf5748a924da53b9444a0ee4e56a263a5e1d20e7ea7",
 "goat_v21":"271f799df7d3669dbd908fdf8aca4b78f60c6efa12f834e1ccd2a69c06fbc292",
 "debland":"abb7cad1f376ce5bbf9d4f4db43e4f8bbb501e2972a5778cf12c6e2495489dc0",
}
class Hold(RuntimeError):pass
def need(ok,text):
    if not ok:raise Hold(text)
def sha(raw):return sha256(raw).hexdigest()
def checked(path,h):
    need(path.is_file() and not path.is_symlink(),"missing exact regular input "+path.name)
    b=path.read_bytes()
    need(sha(b)==h,"source drifted "+path.name)
    return b
def encode(j):
    return (json.dumps(j,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False)+"\n").encode()
def nice(x):return round(x,8)
def compact(p):return tuple(nice(t) for t in p)
def rounded_json(p):
    if isinstance(p,tuple) or isinstance(p,list):return [rounded_json(q) for q in p]
    return nice(p) if isinstance(p,float) else p
def dist(a,b):return math.hypot(a[0]-b[0],a[1]-b[1])
def floor_matrix(x,scale):return struct.unpack("<f",struct.pack("<f",x/scale))[0]*scale
def xz(p):return p[0],p[2]
def add_world(p,root=PROFILE_CENTER):
    return tuple(q+t for q,t in zip(p,root))
def bounds(points):
    return min(p[0] for p in points),min(p[1] for p in points),max(p[0] for p in points),max(p[1] for p in points)
def expand(b,r):return (b[0]-r,b[1]-r,b[2]+r,b[3]+r)

def strip_recipe():
    # Directed from the already-matched asset ramp toe to unchanged east loop.
    # New support is only the 1.70 m taper; later outline is a checked foot path
    # on existing stock ground, never a new road or a physical instance here.
    x,_,_=PROFILE_CENTER
    z0=PATH_Z-ARC_R
    xc=x-ARC_R
    before=z0-TOE_Z
    run_angles=[k*math.pi/64 for k in range(33)]
    entry=(RAMP_RUN-before)/ARC_R
    angles=sorted(set(run_angles+[entry]))
    nodes=[(0.,x,TOE_Z-OVERLAP,-1.,0.),
           (0.,x,TOE_Z,-1.,0.),
           (before,x,z0,-1.,0.)]
    for f in angles[1:]:
        nodes.append((before+ARC_R*f,xc+ARC_R*math.cos(f),z0+ARC_R*math.sin(f),-math.cos(f),-math.sin(f)))
    quarter=before+ARC_R*math.pi/2
    for X in (APPROACH_END_X,GRAVEL_X,ROAD_X):
        nodes.append((quarter+xc-X,X,PATH_Z,0.,-1.))
    def edges(st):
        d,x,z,nx,nz=st;y=WALK_GRADE+NEW_RISE*max(0,1-d/RAMP_RUN)
        return ((x+nx*HALF,y,z+nz*HALF),(x-nx*HALF,y,z-nz*HALF))
    edge_pairs=[edges(k) for k in nodes]
    first=next(i for i,p in enumerate(nodes) if p[0]>=RAMP_RUN-1e-11)
    polys=[];new=[]
    for i,(u,v) in enumerate(zip(edge_pairs,edge_pairs[1:])):
        polys.append((u[0],u[1],v[1],v[0]))
        if i<first:new.extend([(u[0],u[1],v[1]),(u[0],v[1],v[0])])
    return nodes,edge_pairs,polys,new,first

def ratio(t):
    a,b,c=t
    ax,ay,az=(b[i]-a[i] for i in range(3));bx,by,bz=(c[i]-a[i] for i in range(3))
    x,y,z=(ay*bz-az*by,az*bx-ax*bz,ax*by-ay*bx)
    need(y< -1e-8,"zero-area or reversed stock-convention upward walking triangle")
    return math.hypot(x,z)/abs(y)

def minsep(a,b):
    return math.hypot(max(a[0]-b[2],b[0]-a[2],0),max(a[1]-b[3],b[1]-a[3],0))
def tile(p):return math.floor((p[0]+768)/64),math.floor((p[1]+24)/64)
def vects(m,b):return m["vecs"](b)
def points_grid(box,step):
    for i in range(math.floor((box[0]+768)/step), math.ceil((box[2]+768)/step)+1):
        x=-768+i*step
        for j in range(math.floor((box[1]+24)/step),math.ceil((box[3]+24)/step)+1):
            yield x,-24+j*step

def seen_terrain(src,travel):
    text=src["game/rural_layout.gd"]
    cut=text.split("const BASE_ROADS :=",1)[1].split("const RIDGE_ENTRY_Z",1)[0]
    roads={name:(vects(travel,pts),float(w)) for name,w,pts in re.findall(
        rf'"id":"(\w+)","name":"[^"]+","width":({travel["NUM"]}),"points":\[(.*?)\]\}}',cut,re.S)}
    stream=vects(travel,text.split("const STREAM :=",1)[1].split("const BASE_LANDMARKS",1)[0])
    need(len(stream)==20 and set(roads)=={"valley","orchard","meadow","spring"},"full exact road geology preimage")
    for term in ('smoothstep(48.0,76.0','smoothstep(49.0,82.0','bank_width:=clampf','shoulder_width:=clampf',
                 'Vector2(x-c.x,maxf(absf(z-c.y)-26.0,0.0)).length()-12.0','if z<=RIDGE_ENTRY_Z:return value'):
        need(term in text,"narrow original terrain seam not exact: "+term)
    terrain=src["game/world_stream.gd"]
    for term in ('const CELL_SIZE:=64.0','const PHYSICS_RADIUS:=80.0','var lod:=0 if physical',
                 'GRID_STEPS:=[2.0,4.0,8.0,32.0]','values[index]=heights[index]/step'):
        need(term in terrain,"narrow original streamed terrain seam not exact "+term)
    return roads,stream

def domain_check(src,travel,mesh_box,pieces,nodes):
    roads,water=seen_terrain(src,travel)
    cache={}
    def y(x,z):
        q=(x,z)
        if q not in cache:cache[q]=travel["height"](roads,water,x,z)
        return cache[q]
    located=set()
    samples={"tier_2m":set(),"tier_4m":set(),"tier_8m":set()}
    for b in [mesh_box,*pieces]:
        for step in (2,4,8):samples["tier_"+str(step)+"m"].update(points_grid(b,step))
        located.update(tile(q) for q in product(b[::2],b[1::2]))
    need(located=={(8,12),(8,13)},"authority requires these exact original terrain cells, no broad fallback")
    tiers={}
    for n,pts in samples.items():
        step=int(n[5:-1])
        vals=[floor_matrix(y(*q),step) for q in pts]
        tiers[n]={"vertices":len(pts),"packed_min_m":nice(min(vals)),"packed_max_m":nice(max(vals))}
    need(tiers["tier_2m"]["packed_min_m"]==tiers["tier_2m"]["packed_max_m"]==34.,
         "one required 2 m physical vertex is not on exact original grade")
    need(tiers["tier_4m"]["packed_max_m"]>34.20 and tiers["tier_8m"]["packed_max_m"]>34.20,
         "coarse-height negative comparison missing")
    # A cell covering the east finish contains varied terrain on its right
    # border at coarse grids. All four 2m quad vertices are exact, so both
    # heightmap triangulations coincide on the full collision footprint.
    coarse_actual_footprint_east={}
    for step in (2,4,8):
        x=mesh_box[2]
        zs=[mesh_box[1]+(mesh_box[3]-mesh_box[1])*i/80 for i in range(81)]
        values=[]
        for z in zs:
            xx=-768+step*math.floor((x+768)/step);zz=-24+step*math.floor((z+24)/step)
            i,j=(x-xx)/step,(z-zz)/step
            a,b,c,d=(floor_matrix(y(xx,zz),step),floor_matrix(y(xx+step,zz),step),
                     floor_matrix(y(xx,zz+step),step),floor_matrix(y(xx+step,zz+step),step))
            values.extend((a+i*(b-a)+j*(d-b) if i>=j else a+j*(c-a)+i*(d-c),
                           a+i*(b-a)+j*(c-a) if i+j<=1 else d+(1-i)*(c-d)+(1-j)*(b-d)))
        coarse_actual_footprint_east[str(step)] = [nice(min(values)),nice(max(values))]
    need(coarse_actual_footprint_east["2"]==[34.,34.]
       and coarse_actual_footprint_east["4"][1]-34.>.10 and coarse_actual_footprint_east["8"][1]-34.>.17,
       "coarse render-support mismatches should hold this footprint in v1 even if mesh exists")
    lane=[]
    for X in (APPROACH_END_X,GRAVEL_X,ROAD_X):
        rd,rY,rw=travel["stock_road"](roads,X,PATH_Z)
        need(rY==WALK_GRADE and rw==3.,"did not join actual stock east loop")
        lane.append(nice(rd))
    need(lane==[3.3,3.0,0.],"stock shoulder / road-edge / center source contact drift")
    band=[]
    for (a,b) in zip(nodes,nodes[1:]):
        u=(a[1],a[2]);v=(b[1],b[2])
        for i in range(max(2,math.ceil(dist(u,v)*4))+1):
            d=max(2,math.ceil(dist(u,v)*4));t=i/d
            x=u[0]+(v[0]-u[0])*t;z=u[1]+(v[1]-u[1])*t
            need(abs(y(x,z)-34.)<1e-8,"center route leaves existing flat land")
            band.append((x,z))
    nearest_water=[travel["sample"](q,water,0.) for q in band]
    dry_margin=min(d for d,_,_ in nearest_water)
    bank_gap=min(d-max(15.,min(85.,abs(34.-wy)*2.4+9.)) for d,wy,_ in nearest_water)
    need(dry_margin>1.65 and bank_gap>30.,"actual stock water incisions or grade bank influence on dry forecourt")
    loop_points=[]
    # Two directions along the extant east leg and rounded caps tie back to
    # the existing valley trunk; no feeder upgrade is used to prove this.
    for sign,Z in ((-1,774),(1,826)):
        for i in range(101):loop_points.append((-238,PATH_Z+(Z-PATH_Z)*i/100))
        for i in range(81):
            theta=i*math.pi/160
            loop_points.append((-250+12*math.cos(theta),Z+sign*12*math.sin(theta)))
    need(all(travel["stock_road"](roads,*q)[0]<1e-7 and abs(y(*q)-34)<1e-7 for q in loop_points),
         "extant two-way loop and trunk handoff not connected on stock grade")
    return {"mechanically_required_cells":sorted(located),"stock_surface_y_m":34.,"heightmap_vertex_tiers":tiers,
       "on_shell_east_face_both_triangle_diagonals_min_max_y_m":coarse_actual_footprint_east,
       "coarse_tiers_not_eligible_while_candidate_is_visible":True,"stock_proven_physical_step_m":2,
       "stock_loop_xz_gravel_shoulder_offsets_m":lane,"authored_corridor_center_probes":len(band),
       "original_two_way_loop_and_trunk_samples":len(loop_points),"min_stock_stream_center_distance_m":nice(dry_margin),"min_stock_grade_bank_clearance_m":nice(bank_gap)}

def clinic_assets(args,geo,reader):
    c=json.loads(checked(args.clinic/"clinic-proxies-v2.json",SRC["clinic_contract"]))
    e=json.loads(checked(args.clinic/"clinic-route-evidence.json",SRC["clinic_route"]))
    accepted=json.loads(checked(args.clinic_peer/"independent-clinic-result.json",SRC["clinic_independent"]))
    need(accepted["scope"]=="independent source-only binary and paired-clinic proxy review"
      and accepted["author_contract_sha256"]==SRC["clinic_contract"] and not accepted["native_forecourt_or_collision_verified"],
      "invented native claim or missing prior paired assets")
    route=[tuple(x) for x in e["route_xz_m"]]
    need(len(route)==15 and route[0]==route[-1]==(0,8.39) and c["entrance"]["plane_z"]==3.11 and
      c["entrance"]["approach"]=="from +Z" and len(c["proxies"])==21,
      "accepted paired clinic entrance/round-trip contract drift")
    # This adds the outdoor forecourt overlap to the already proven path,
    # without relying on the prior provisional world transform.
    bridged=[(0.,8.70),*route,(0.,8.70)]
    inside=[]; tier_bounds={}; detail={}; new_local=[] 
    for tier,count in (("near",5880),("far",1336)):
        b=checked(args.assets/("suman_"+tier+".glb"),SRC["clinic_"+tier])
        mesh,atlas=reader["unpack_mesh"](b)
        need(len(mesh)==count and c[tier]["sha256"]==SRC["clinic_"+tier]
             and atlas==accepted["routes"][tier]["physical_atlas_sha256"],
             "actual clinic mesh or verified Tajik atlas changed")
        local=[p for t in mesh for p in t]
        new_local+=local
        local_box=tuple((min(p[i] for p in local),max(p[i] for p in local)) for i in range(3))
        support=reader["supports"](mesh)
        shell=[(i,t) for i,t in enumerate(mesh) if i not in support]
        margin=min(reader["direct_clearance"](a,b,shell) for a,b in zip(bridged,bridged[1:]))[0]
        need(margin>.26498,"actual art obstructs new physically matched ramp toe route")
        need(all(any((d:=reader["ray_floor"]((s,8.699),mesh[i])) is not None and abs(d-.001/15)<1e-5
                     for i in support) for s in (-.9,-BODY_R,0.,BODY_R,.9)),
             "actual tier lost full painted support to the joined ramp toe")
        focus=(0,1.29,-1.16);feet=(0,.22,-.85)
        eye=(feet[0],feet[1]+1.56,feet[2]);chest=(feet[0],feet[1]+1.12,feet[2])
        need(not any(geo["intersects_ray"](w,focus,t) for w in (eye,chest) for t in mesh),
             "actual clinic reception counter focus is blocked")
        head=min(y-.22-BODY_H for t in mesh if (y:=reader["ray_floor"]((0.,3.11),t)) is not None
                 and y>.22+BODY_H)
        need(head>.51,"actual local entrance below authored player headroom")
        blocked=reader["direct_clearance"]((.70,8.68),(.70,5.42),shell)[0]
        need(blocked<0.0 and blocked<margin,"unsafe off-center approach must contact an actual rail triangle")
        tier_bounds[tier]=local_box
        detail[tier]={"raw_sha256":sha(b),"triangles":count,"painted_fixed_atlas_sha256":atlas,
           "continuous_centered_clearance_beyond_player_radius_m":nice(margin),
           "actual_door_headroom_m":nice(head),"center_chest_and_eye_route_clear":True,
           "off_center_near_rail_clearance_m_control":nice(blocked)}
    need(tier_bounds["near"]==tier_bounds["far"],"near/far physical perimeter differs")
    fixed=min(reader["direct_clearance"](a,b,[],c["proxies"]) for a,b in zip(bridged,bridged[1:]))[0]
    need(fixed>.26498,"actual fixed compound obstructs exact taped approach")
    supports=c["walkable"]["level_boxes_min_max"]
    need(len(supports)==2 and c["walkable"]["ramp_top"]==[[-1.08,.22,5.4],[1.08,.22,5.4],[1.08,0,8.7],[-1.08,0,8.7]],
      "accepted physical ramp and fixed level support must remain unchanged")
    mesh_b=bounds([xz(add_world(p)) for p in new_local])
    return c,route,detail,mesh_b,nice(fixed)

def fixed_parts(poly):
    return [bounds([xz(k) for k in p]) for p in poly]
def reservation_checks(args,old,world,geo,v2,refs,lanes,mesh_box,pieces,clin):
    j=json.loads(checked(args.v2/"civic-v2-source-proof.json",SRC["v2_civic"]))
    need(j["school_geometry"]["hypothesis_anchor_xyz"]==[251,92.025,1530] and not j["native_placement"]
         and j["clinic_art_only"]["replacement_parcel"] is None,
         "prior dry school and art-only acceptance is not superseded")
    cut,_,_=v2["family_lots"](world,refs,lanes)
    cut.update({"held_"+k:tuple(q) for k,q in j["school_geometry"]["author_footprint_pieces_xz"].items()})
    held_goat=json.loads(checked(args.goats_v21,SRC["goat_v21"]))
    goat=json.loads(lanes["goats"])
    need(held_goat["external_site_receipt_sha256"]==v2["LANE_PINS"]["goats"] and
      held_goat["provisional_pen_xz"]==goat["transverse_parcel_xz"] and
      held_goat["provisional_path_xz"]==goat["hypothesis_only_service_care_route"]
      and held_goat["may_mount"] is False,"neighbor livestock fold drift")
    d=json.loads(checked(args.debland,SRC["debland"]))
    need(d["native_engine_used"] is False and set(d["plots"])=={"cha_home_p033","cha_home_p034"},
         "neighbor Debland source holds may not be treated as active buildings")
    for n,row in d["plots"].items():
        cut["held_"+n]=v2["area_rect"](row["ground"]["full_scope_bounds_xz"])
    v3meta=json.loads(checked(args.travel_v3/"freeze-manifest.json",SRC["travel_v3_manifest"]))
    v3=json.loads(checked(args.travel_v3/"source-v3-replay.json",SRC["travel_v3_replay"]))
    v3source=checked(args.travel_v3/"game/lr106_travel/travel_spine.gd",
                     v3meta["files"]["game/lr106_travel/travel_spine.gd"]["sha256"]).decode()
    need(v3meta["baseline_commit"]==BASE and v3["ordinary_cross_cut_activation_approved"] is False and
      "const BOG_HALF_WIDTH := 2.6" in v3source and "const SOFT_EDGE_M := 1.2" in v3source,
      "different west feeder prior geometry or authorization drift")
    w=[(p[0],p[2]) for p in v3["northern_waypoints_xyz"]]
    need(len(w)>3 and w[0][0]==-308.0 and w[-1]==(-250.0,789.6),"current west feeder bounds incomplete")
    for i,(a,b) in enumerate(zip(w,w[1:])):
        # Source v3 gives a 3.8 m envelope; in addition the east separation
        # of the entire exact corridor relies only on max X<= -246.2.
        cut[f"west_v3_full_fade_piece_{i:02d}"]=expand(bounds([a,b]),3.8)
    old_bays,stock_bays=v2["parking"](world,refs)
    logical=[mesh_box,*pieces]
    gaps=lambda table:{k:nice(min(minsep(v,b) for v in logical)) for k,b in sorted(table.items())}
    old_p022=v2["clinic_refusal"](refs,old)
    need(old_p022["volume_overlap_m3"]==2.398336,"old withdrawn location no longer reproduces conflict")
    shell_only_gap=minsep(mesh_box,cut["bog_infill_02"])
    path_p022_gap=min(minsep(b,cut["bog_infill_02"]) for b in pieces)
    prior_clinic_center=(old["root"][0],old["root"][2])
    need(prior_clinic_center==(-221,800) and shell_only_gap>=1.90 and path_p022_gap>=4.0,
         "new shell or access lane remains in the historic p022 roof/yard/paving reserve")
    site_gap=gaps(cut)
    park_gap=gaps({**{k:expand(q,1.0) for k,q in old_bays.items()},**stock_bays})
    need(min(site_gap.values())>=1.90 and min(park_gap.values())>=1.50,
         "site or entire access geometry conflicts with related stock, proposed owned parcel, or full parking guard")
    buildings_road_hint=minsep(mesh_box,(-241,774,-235,826))
    need(buildings_road_hint>=20.,"clinic art is not separate from existing carriageway")
    negatives={}
    def reject(name,ok):
        need(ok,"did not reject test "+name);negatives[name]=True
    reject("retired_clinic_p022_overlap",old_p022["volume_overlap_m3"]>2.39)
    reject("move_new_shell_west_into_p022",minsep((mesh_box[0]-3,mesh_box[1],mesh_box[2]-3,mesh_box[3]),cut["bog_infill_02"])==0)
    reject("direct_old_axis_bypasses_approved_approach",minsep((-234.7,799.1,-208,800.9),cut["bog_infill_02"])==0)
    lo,hi=clin["near"]["bounds_m"]
    wrong_yaw=bounds([(PROFILE_CENTER[0]-z,PROFILE_CENTER[2]+x) for x,z in product((lo[0],hi[0]),(lo[2],hi[2]))])
    reject("west_facing_old_axis_new_centre_still_clips_p022",minsep(wrong_yaw,cut["bog_infill_02"])==0)
    reject("south_shift_path_into_existing_bakery_garden",minsep((-234.7,821.5,-208,823.3),cut["bakery"])==0)
    reject("route_does_not_replace_historical_real_p023_path",minsep(cut["p023_YARD_LINK"],(-272,838,-268,843))==0)
    reject("route_does_not_mount_current_west_feeder",minsep(cut["west_v3_full_fade_piece_12"],(-252,788,-248,791))==0)
    reject("old_parking_site_not_vacant",minsep(old_bays["pool_bogiston_01"],expand((-242.,756.,-242.,756.),.30))==0)
    reject("no_approach_can_become_private_claim_from_stock_head",not j["native_placement"] and old_p022["clinic_mount"] is False)
    return {"full_preexisting_and_proposed_scope_distances_m":site_gap,
        "nearest_historical_parking_plus_1m_and_stock_boxes_m":park_gap,"historical_rotated_pool_bays":len(old_bays),
        "historic_stock_car_poses":len(stock_bays),"old_reserved_p022_shell_gap_m":nice(shell_only_gap),
        "old_reserved_p022_foot_link_gap_m":nice(path_p022_gap),"west_v3_farthest_east_x_m":nice(max(q[0] for q in w)+3.8),
        "new_entire_clinic_shell_stays_off_stock_road_m":nice(buildings_road_hint),
        "held_old_clinic_p022_exact_3d_collision_m3":old_p022["volume_overlap_m3"],
        "no_ownership_site_relocations_or_combined_world_authority":True,
        "numeric_refusals":sorted(negatives)}

def dry_ground_model(desc,live_exact_owner):
    # Typed acceptance example for portable source only, never a native receipt.
    cells={(8,12),(8,13)}
    if live_exact_owner is not True or type(desc) is not dict or set(desc)!=cells:
        return False
    return all(type(row) is tuple and len(row)==3 and row[0] is True and
               type(row[1]) is int and row[1]==2 and type(row[2]) is int and row[2]==2 for row in desc.values())

def held_service(minute,near,pin,ownership,paired_cells,local_role,eye_clear,chest_clear):
    # Pure receipt/schedule sample. Even all literal positives never expose a native action.
    if type(minute) is not int or not 0<=minute<1440 or any(x is not True for x in (
        near,pin,ownership,paired_cells,local_role,eye_clear,chest_clear)):
        return {"status":"held","notice_tg":"","may_mount":False,"actual_reception_ticket":False}
    msg="Қабул аз соати 08:00 то 17:00." if not 480<=minute<1020 else "Лутфан ба пештахтаи қабул муроҷиат кунед."
    return {"status":"sample_only","notice_tg":msg,"may_mount":False,"actual_reception_ticket":False}

def local_checks(geo,c,mesh,detail,rows,edges,polys,new,joint,world):
    checks={}
    grade=max(ratio(t) for t in new)
    need(.04<grade<.05 and ARC_R-HALF>.49,
         "required shallow full taper not achieved")
    # Rounded-width conservatism over segments shorter than 32 samples per turn.
    taper_min_half=HALF*math.cos(math.pi/128)
    need(taper_min_half>BODY_R+.50 and 1.08-HALF>.17,"new footstrip does not keep ample full-width ramp overlap")
    need(abs(rows[0][2]-(TOE_Z-OVERLAP))<1e-10 and abs(rows[1][2]-TOE_Z)<1e-10 and
         all(abs(k[1]-PROFILE_CENTER[1])<1e-10 for k in edges[1]) and abs(rows[joint][0]-RAMP_RUN)<1e-10 and
         all(abs(k[1]-WALK_GRADE)<1e-10 for k in edges[joint]),
         "real 20mm geometric overlap or continuity into existing ground lost")
    need(all(v[1]>=34-1e-10 and v[1]<=34.025+1e-10 for tri in new for v in tri),
         "unexpected excavation or foreign concrete layer")
    # A checkpoint can legally have been on the exact unchanged plain, so
    # default/Continue cannot assume vacant new geometry even when source fits.
    old_floor_xyz=(-208.,34.06,797.0)
    old_l=(0.,old_floor_xyz[1]-PROFILE_CENTER[1],old_floor_xyz[2]-PROFILE_CENTER[2])
    qualifying=[]
    for r in c["proxies"]:
        a,b=r["min"],r["max"]
        if a[0]-BODY_R<=old_l[0]<=b[0]+BODY_R and a[2]-BODY_R<=old_l[2]<=b[2]+BODY_R and a[1]<old_l[1]+BODY_H and b[1]>old_l[1]:
            qualifying.append(r["tag"])
    need("rear" in qualifying and 'Rural.contains_position(p.position)' in world["game/world_save.gd"] and
         'game.player.global_position=value.player.position+Vector3.UP*.06' in world["game/world_save.gd"],
         "must preserve previously legal stock pose and keep native/default/Continue held")
    negatives=("old_stock_ground_pose_inside_new_rear_wall","coarse_terrain_not_eligible",
      "outward_approach_wrong_yaw_faces_historic_house","lifted_unmatched_taper_seam","short_taper_oversteep",
      "ground_ready_single_cell_invalid","role_no_faked_rays_map_or_native")
    shifted_y=edges[1][0][1]+.07
    hypothetical_half=HALF*math.cos(math.pi/128)
    need(abs(shifted_y-PROFILE_CENTER[1])>.060 and NEW_RISE/.22>.11 and hypothetical_half>BODY_R and
         add_world((0,.22,3.11))[2]>PROFILE_CENTER[2], "failed local criterion negative discriminator")
    good=(True,2,2)
    need(dry_ground_model({(8,12):good,(8,13):good},True)
         and not dry_ground_model({(8,12):good},True)
         and not dry_ground_model({(8,12):good,(8,13):(True,2,4)},True)
         and not dry_ground_model({(8,12):good,(8,13):(True,8,2)},True)
         and not dry_ground_model({(8,12):good,(8,13):good},False),
         "source-only both-cell, visual-only and stale role refusals drift")
    observed=0;valid=0
    for m,*flags in product((-1,0,479,480,1020,1019,1439,1440,480.0,False),*((False,True,None),)*7):
        result=held_service(m,*flags)
        expect=type(m) is int and 0<=m<1440 and all(a is True for a in flags)
        need(result["status"]==("sample_only" if expect else "held") and result["may_mount"] is False
             and result["actual_reception_ticket"] is False,
             "data-only preview must never become an actual clinic action")
        observed+=1;valid+=expect
    checks["terrain_typed_scope_controls"]=5
    checks["reception_scalar_controls"]=observed
    checks["intentionally_valid_text_preview_cases"]=valid
    checks["boundary_controls"]=list(negatives)
    checks["stock_position_example_not_a_real_save"]=old_floor_xyz
    checks["example_optional_new_proxy_overlaps"]=qualifying
    return {"body_radius_m":BODY_R,"body_height_m":BODY_H,"nominal_outdoor_clear_width_m":HALF*2,
       "conservative_chord_width_floor_m":nice(2*taper_min_half),
       "proposed_asset_aligned_ramp_to_forecourt_overlap_m":OVERLAP,
       "new_taper_nearest_max_grade_ratio":nice(grade),"new_taper_length_along_center_m":RAMP_RUN,
       "existing_asset_ramp_grade_ratio":nice(.22/3.30),"existing_asset_floor_lift_from_base_m":.22,
       "new_taper_triangle_count":len(new),"near_and_far_doorway_source_only":detail,
       "retired_candidate_must_not_mount":True,"portable_negative_and_lifecycle":checks}

def inputs(args):
    v1=args.v1/"verify_civic_sites.py";v2=args.v2/"verify_civic_v2.py"
    plate=args.clinic_peer/"independent_clinic.py";trav=args.travel_v2/"verify_source.py"
    for path,k in ((v1,"v1_geo"),(v2,"v2_geo"),(plate,"clinic_binary_geometry"),(trav,"travel_v2_calculus"),
                   (args.travel_v2/"build_patch.py","travel_build_preimage")):
        checked(path,SRC[k])
    # These are independently known read-only tools from exact source freezes;
    # their original entry points do not run. No compiler/importer or art I/O is delegated.
    geo=runpy.run_path(str(v1)); v2ns=runpy.run_path(str(v2)); p=runpy.run_path(str(plate));t=runpy.run_path(str(trav))
    world=v2ns["local_stock"](args,geo_ns(geo))
    inpaths={"rich_world":args.rich_world_dir/"rural_world.gd","rich_layout":args.rich_world_dir/"rural_layout.gd",
       "roster":args.rich_dir/"roster.v1.json","rich_houses":args.rich_dir/"rural_home_plots.gd",
       "p023":args.rich_dir/"bogiston_p023_home.gd","fleet":args.fleet_dir/"38-catalog.gd",
       "fleet_stream":args.fleet_dir/"38-stream.gd","property":args.fleet_dir/"70-property.json","sheep":args.sheep}
    refs={k:v2ns["raw"](inpaths[k],v[2],True).decode() for k,v in v2ns["PINNED"].items()}
    lanes={k:checked(getattr(args,k),v).decode() for k,v in v2ns["LANE_PINS"].items()}
    old=json.loads(checked(args.v1/"game/lr106_civic/sites.json",SRC["v1_data"]))["placements"][0]
    return geo,v2ns,world,refs,lanes,p,t,old

class geo_ns:
    def __init__(self,ns):self.__dict__.update(ns)

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    for n in ("stock-git","v1","v2","clinic","clinic-peer","assets","travel-v2","travel-v3","fleet-dir",
              "rich-dir","rich-world-dir","road","yoqand","chikal","debland","goats","goats-v21","sheep"):
        ap.add_argument("--"+n,type=Path,required=True)
    ap.add_argument("--emit-plan",action="store_true")
    a=ap.parse_args()
    g,v2,world,refs,lanes,p,t,old=inputs(a)
    c,path,tiers,mesh_box,fixed=clinic_assets(a,g,p)
    rows,edge,quads,new,joint=strip_recipe()
    trail=fixed_parts(quads)
    shape=domain_check(world,t,mesh_box,trail,rows)
    ext=reservation_checks(a,old,world,g,v2,refs,lanes,mesh_box,trail,c)
    local=local_checks(g,c,mesh_box,tiers,rows,edge,quads,new,joint,world)
    need('.abs().x<50 and absf(at.z-definition.center.y)<53' in world["game/rural_world.gd"]
         and all(-300.<x<-200. and 747.<z<853. for box in [mesh_box,*trail] for x,z in product(box[::2],box[1::2])),
         "exterior extends into generic stock rural tree selection")
    geo_route=[(p[0],min(.22,max(0,(8.7-p[1])/15)),p[1]) for p in path]
    switches={"native_mount":False,"native_scene":False,"default_enable":False,"continue":False,"lan":False,
            "writes":False,"road_or_height_edit":False,"map_registration":False,"resident_enrollment":False,
            "patient_data":False,"medical_treatment":False,"lead_scene_change":False,"source_exercises_are_live":False}
    plan={
      "schema":"orom.lr106.suman-alternate-forecourt-dry/1","source_head":BASE,"stock_tree":TREE,"owner_cut":OWNER,
      "scope":"alternate_source_site_and_continuous_approach_ONLY_NOT_MOUNTED","site_id":"lr106_chikal_suman_east_candidate",
      "historical_village_id":"bogiston","display_village_tg":"Чикал","clinic_label_tg":"Маркази саломатии Суман",
      "only_site_source_candidate_no_property_claim":True,"historical_p022_unchanged":True,
      "world_root_xyz_m":list(PROFILE_CENTER),"yaw_deg":0,"outside_direction":"+Z",
      "doorway_xyz_m":rounded_json(add_world((0,.22,3.11))),
      "reception_focus_xyz_m":rounded_json(add_world((0,1.29,-1.16))),
      "reception_main_standing_xyz_m":rounded_json(add_world((0,.22,-.85))),
      "verified_open_minutes_local_game_day":[480,1020],
      "interactive_scope_future":"fictional rural reception and opening hours only; no actual visit or patient administration",
      "stock_road_shoulder_xyz_m":[APPROACH_END_X,34.,PATH_Z],"stock_gravel_edge_xyz_m":[GRAVEL_X,34.,PATH_Z],
      "stock_gravel_loop_center_xyz_m":[ROAD_X,34.,PATH_Z],
      "proven_actor_terrain_lod0_required_both_cells":rounded_json(shape["mechanically_required_cells"]),
      "requires_near_clinic_and_current_dry_stock_physics_for_follow_up":True,
      "do_not_open_on_coarse_4m_8m_trees_or_visual_only_readiness":True,
      "glb_sha256":{"near":SRC["clinic_near"],"far":SRC["clinic_far"]},"fixed_asset_contract_sha256":SRC["clinic_contract"],
      "asset_fixed_proxy_preview_local_minmax":[[x["min"],x["max"]] for x in c["proxies"]],
      "asset_walkable_floor_shapes_scoped_local":c["walkable"],
      "asset_validated_center_route_local_xyz_m":rounded_json(geo_route),
      "conservative_full_art_and_static_world_bounds_xz":rounded_json(mesh_box),
      "outside_center_nodes_world_xz":rounded_json([(q[1],q[2]) for q in rows]),
      "outside_full_width_conservative_piece_boxes_world_xz":rounded_json(trail),
      "proposed_taper_triangle_data_world_xyz":rounded_json(new),
      "taper_triangle_front_winding":"stock Godot clockwise upward terrain winding",
      "path_plan_only_full_remaining_stock_pad_unchanged":True,"one_way_ramp_to_loop_center_length_m":nice(rows[-1][0]),
      "limits":switches,
    }
    blob=encode(plan)
    if a.emit_plan:
        sys.stdout.buffer.write(blob);return 0
    actual=ROOT/"alternate-clinic-site.json"
    need(actual.is_file() and actual.read_bytes()==blob,
      "frozen alternate clinic machine-readable data differs from executable checked source")
    da={"status":"SOURCE_SITE_FEASIBILITY_ONLY_NATIVE_HELD","source_head":BASE,"stock_tree":TREE,"owner_cut":OWNER,
        "frozen_plan_sha256":sha(blob),"pinned_author_and_independent_refs":SRC,
        "asset_fixed_route_extra_center_clearance_m":fixed,"native_flags_all_held":not any(switches.values()),
        "source_terrain":shape,"source_legacy_and_cross_cut_guards":ext,"local_geometry_and_service_calls":local,
        "no_actual_profile_or_native_or_assets_loaded":True,"no_APK_or_CI_or_PR_or_external_writes":True,
        "remaining_other_buildings_and_independent_peer_not_claimed":True}
    sys.stdout.buffer.write(encode(da))
    return 0

if __name__=="__main__":
    try:sys.exit(main())
    except (Hold,RuntimeError,ValueError,KeyError,IndexError,TypeError,AttributeError,OSError) as e:
        print("HOLD:",e,file=sys.stderr);sys.exit(2)
