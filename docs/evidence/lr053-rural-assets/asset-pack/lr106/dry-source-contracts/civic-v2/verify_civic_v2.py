#!/usr/bin/env python3
"""Exact source geometry and dry guard replay. Standard Python and readonly Git; no Godot."""
import argparse
import ast
from itertools import product
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys

HERE=Path(__file__).resolve().parent
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
RICH="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
FLEET="f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8"
OWNER="7b36ad06126304417e9453978838509971eb0a41"
ROAD="e0bef3d166534d3a65f11a1009449655ff955e4ae012b5ba356f061acdfa1fb0"
SCHOOL_BYTES="7302f81a4a78d5331bb8833d84809f9ce57b83bfaa764138af0ee97540d0ba47"
SCHOOL_FIXED="e91b7d8b540c08f94264d83727897c1b3dea1597bfb1543fd4a26b89caa592ac"
DATA="64b366cb4cc87c4dc0e7ced949a3826518ec19e34307f8c792381ef251705766"
V1_CHECKER="07840b3f068a3062c53d74745527264b8222da3ef0051ff70eba310a3496ad0e"
V1_DATA="cb9876979857d035fa19fb19d85509e69da65ede615aa81d2afd13a90615e060"
PINNED={
 "rich_world":(RICH,"game/rural_world.gd","a42d70b3c2eb2835fe869e6146858c00fe07d175"),
 "rich_layout":(RICH,"game/rural_layout.gd","9365c7a890a4db64a0b497e1300f4cdf64c15c48"),
 "roster":(RICH,"assets/population/roster.v1.json","7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"),
 "rich_houses":(RICH,"game/rural_home_plots.gd","870bc3b11228538cc36c0acf0bd657d8b723c0ba"),
 "p023":(RICH,"game/bogiston_p023_home.gd","39d5387244ea1eea582305d71ae207cd79af45bb"),
 "fleet":(FLEET,"game/fleet_parking_catalog.gd","3728f7ad4330c603f0dfefb4497640f259129c40"),
 "fleet_stream":(FLEET,"game/fleet_parking_stream.gd","f6cb64d27a990cd096354ce68dd9e504c1d22154"),
 "property":("dd439782605724289818c4e7c0f1c77fc6721494","assets/population/lr068_property.v1.json","4ea0a7066200d7a6177a68bae5452ff4f38e3ebe"),
 "sheep":("0193be9f3a7395287d64d48fa9cf8b75155dcd79","game/lr060_chashmasor_sheep_yard.gd","f502a16e055885ea2421e2f134872d9484dd6be2"),
}
LANE_PINS={
 "road":ROAD,
 "yoqand":"3bbdf71c18dca355073d890012869c78d47e7d57d8042b61fc314e58e19004ef",
 "chikal":"7a1f408fb61eff02d8c4832092fd479de9e38d365149b6fed44309c74108449f",
 "goats":"6392fc84105ec7969f41f724a9534ca8b92a22b8633c01c11fc709c7d4555988",
}
STOCK_ADDITIONS={
 "game/main.gd":"19cb08a8cc8efce90be8ea46e725f059da5745bc",
 "game/main.tscn":"4676d2643b5b667f8dfc82d6882ecb3563c3f86c",
 "game/product_world.gd":"49a3e0b3a8fb4f23fc14817459cea8d159ff931c",
 "game/lan_session.gd":"dbe83464b08577d99fc98d26fded8a4f2b3e10b2",
 "game/village_layout.gd":"51d23fb132b98c6f70a0fb399bcb321d4ed03a45",
 "game/world_save.gd":"18066e9479863defd7d6a8700a25ba9ec8f45153",
}
NUM=r'[-+]?(?:\d+(?:\.\d*)?|\.\d+)'
V2=NUM+','+NUM

class Hold(RuntimeError): pass

def need(ok,msg):
    if not ok: raise Hold(msg)

def digest(b): return hashlib.sha256(b).hexdigest()
def git_blob(b): return hashlib.sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def raw(path,dig,framed=False):
    path=Path(path)
    need(path.is_file() and not path.is_symlink(),"missing regular exact input: "+path.name)
    b=path.read_bytes()
    need((git_blob(b) if framed else digest(b))==dig,"input drift: "+path.name)
    return b
def canonical(x):
    return (json.dumps(x,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False)+"\n").encode()
def clean(v): return round(v,8)
def cut(s,first,last):
    need(s.count(first)==1 and last in s.split(first,1)[-1],"bounded source section missing: "+first)
    return s.split(first,1)[1].split(last,1)[0]
def fixed_rect(x,z,w,h):
    need(w>0 and h>0,"bad reservation sizes")
    return (x,z,x+w,z+h)
def grown(box,r):
    return (box[0]-r,box[1]-r,box[2]+r,box[3]+r)
def area_rect(pts):
    a,b=pts
    need(a[0]<b[0] and a[1]<b[1],"negative external geometry extent")
    return tuple(a+b)
def rects_in_code(s,names):
    out={}
    for name,vals in re.findall(r'const (\w+)\s*:?=\s*Rect2\(([^)]+)\)',s):
        if name in names:
            out[name]=fixed_rect(*(float(x.strip()) for x in vals.split(',')))
    need(out.keys()==names,"incomplete authored rectangles")
    return out
def draw_bbox(points):
    return (min(p[0] for p in points), min(p[1] for p in points),
            max(p[0] for p in points), max(p[1] for p in points))
def nearest_gap(a,b):
    return math.hypot(max(a[0]-b[2],b[0]-a[2],0),max(a[1]-b[3],b[1]-a[3],0))
def hull(p,half,yaw):
    ca,si=abs(math.cos(yaw)),abs(math.sin(yaw))
    wx,wz=half[0]*ca+half[1]*si,half[0]*si+half[1]*ca
    return p[0]-wx,p[1]-wz,p[0]+wx,p[1]+wz

def local_stock(args,geo):
    source=geo.stock(args.stock_git)
    env={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_TERMINAL_PROMPT":"0","GIT_OPTIONAL_LOCKS":"0"}
    for p,oid in STOCK_ADDITIONS.items():
        b=subprocess.run(["git","--git-dir",str(args.stock_git),"show",STOCK+":"+p],check=True,
            stdout=subprocess.PIPE,stderr=subprocess.PIPE,env=env).stdout
        need(git_blob(b)==oid,"additional exact stock blob drift: "+p)
        source[p]=b.decode()
    return source

def parking(src,ref):
    catalog=ref["fleet"]
    sp=ref["fleet_stream"]
    need(all(x in sp for x in ('spec.half.x*2.0','spec.half.y*2.0','pose.basis','_next_pose(bay:Dictionary,state:Dictionary)')),
         "historical authored bay hull seam drift")
    dims={kind:tuple(map(float,(x,z))) for kind,x,z in re.findall(
        r'"(\w+)":\{"model":"[^"]+".*?"half":Vector2\(('+NUM+'),('+NUM+r')\)',catalog)}
    rows=re.findall(r'\{"id":"([^"]+)","kind":"([^"]+)","site":"([^"]+)","at":Vector2\(('+NUM+'),('+NUM+r')\),"yaw":('+NUM+r')',catalog)
    need(len(dims)==6 and len(rows)==17 and len({t[0] for t in rows})==17,"full #38 input incomplete")
    bays={k:hull((float(x),float(z)),dims[kind],float(yaw)) for k,kind,_,x,z,yaw in rows}
    stock_bays={}
    village=src["game/village_layout.gd"]
    for name, x,z in re.findall(r'"id":"(family_0[13]_car)".*?"at":Vector2\(('+NUM+'),('+NUM+r')\)',village):
        stock_bays[name]=grown((float(x),float(z),float(x),float(z)),3.30)
    prod=src["game/product_world.gd"]
    for signature in ('vehicle.position = Vector3(12,game._shore_height(12,12.5)+0.65,12.5)',
                      '"id":"bogiston_pickup"','"at":Vector2(-235,840)'):
        need(signature in prod,"stock owner bay changed")
    stock_bays["beach"]=grown((12,12.5,12,12.5),3.3)
    stock_bays["bogiston_pickup"]=grown((-235,840,-235,840),3.3)
    need(len(stock_bays)==4 and bays["pool_chashma_02"]==(258.1,1521.06,261.9,1526.94),
         "missing stock/historical parking central witness")
    return bays,stock_bays

def family_lots(src,refs,lanes):
    layout=src["game/rural_layout.gd"]; rich_layout=refs["rich_layout"]; rich_world=refs["rich_world"]
    rw=cut(rich_world,'\t\t\t\tvar plots:=HomePlots.new()','site.add_child(plots)')
    need('const HomePlots=preload("res://game/rural_home_plots.gd")' in rich_world
         and 'plots.configure(stream)' in rw and rich_layout==layout,
         "supplemental world/shore coordinate preimage drift")
    need('if id=="bogiston":' in rich_world,"verify richer supplemental houses belong to Bogiston only")
    body=cut(layout,"const VILLAGES :=","const BASE_ROADS :=")
    r0=r'\{"id":"(bog_home_0[1-3]|cha_home_0[1-3])".*?"center":Vector2\(('+NUM+'),('+NUM+r')\)'
    homes={n:(float(x),float(y)) for n,x,y in re.findall(r0,body)}
    village=src["game/village_layout.gd"]
    for n,x,y in re.findall(r'\{"id":"(home_0[1-3])".*?"center":Vector2\(('+NUM+'),('+NUM+r')\)',village):
        homes[n]=(float(x),float(y))
    comm=re.findall(r'"community":Vector2\(('+NUM+'),('+NUM+r')\),"service":"(bakery|workshop)"',body)
    need(len(homes)==9 and len(comm)==2,"existing three villages' land inventory incomplete")
    for x,z,k in comm: homes[k]=(float(x),float(z))
    for token in ('side*8.35,0,-11.7','else 11.2','2.05','-10.1','_garden(node,body,accent,3)'):
        need(token in src["game/settlement.gd"],"stock home/service footprint binding")
    old={n:(x-13,z-9,x+13,z+9) for n,(x,z) in homes.items()}
    first=refs["rich_houses"]
    match=re.findall(r'\{"id":"(bog_infill_0[12])".*?"household":"([^"]+)".*?Vector2\(('+NUM+'),('+NUM+r')\)',first)
    need(len(match)==2,"missing two existing historical supplemental homes")
    old_s={}
    caps={r["id"]:r for r in json.loads(refs["roster"])["households"]}
    need(len(caps)==40 and sum(len(r["members"]) for r in caps.values())==159,"rich roster count changed")
    for n,owner,cx,cz in match:
        x,z=float(cx),float(cz); side=-1 if x<-250 else 1
        lo,hi=sorted((x-10.0*side,x+5.1*side))
        old_s[n]=(lo,z-5.15,hi,z+5.15)
        need(caps[owner]["site_id"]=="bogiston" and caps[owner]["home_binding"]==
             {"state":"existing_home","home_id":n},"historical household binding drift")
    p023=rects_in_code(refs["p023"],{"PAD","REAR_YARD","YARD_FOOTWAY","YARD_LINK"})
    need('"id":"bog_infill_03","site":"bogiston","household":"household_p023"' in refs["p023"] and
         caps["household_p023"]["home_binding"]=={"state":"existing_home","home_id":"bog_infill_03"},
         "historical p023 pad ownership drift")
    old_s.update({"p023_"+k:v for k,v in p023.items()})
    records=json.loads(refs["property"])["households"]
    need(len(records)==40,"property cut unexpectedly incomplete")
    p70={r["household_id"]:r["home"].get("id") for r in records if r["home"].get("id")}
    need(len(p70)==11 and set(p70.values())==set(homes)-{"bakery","workshop"}|{"bog_infill_01","bog_infill_02"},
         "historical ownership must resolve to these exact existing, protected sources")
    cuts={**old,**old_s}
    for k,r in json.loads(lanes["yoqand"])["plots"].items():
        cuts["proposed_"+k]=area_rect(r["area_envelope_xz"])
    for k,r in json.loads(lanes["chikal"])["plots"].items():
        cuts["proposed_"+k]=area_rect(r["geometry_and_stock_placement"]["full_scope_envelope_xz"])
    road=rects_in_code(lanes["road"],{"BOG_BOUNDS","CHA_BOUNDS"})
    cuts.update(road)
    cuts["shore_gravel_continuity"]=(-5,194,5,216)
    cuts.update({"historic_sheep_"+k:b for k,b in rects_in_code(refs["sheep"],{"PAD","GATE_APPROACH","HOME_FLANK"}).items()})
    goat=json.loads(lanes["goats"])
    cuts["proposed_goat_pen"]=tuple(goat["transverse_parcel_xz"])
    route=goat["hypothesis_only_service_care_route"]
    for idx,(p,q) in enumerate(zip(route,route[1:])):
        cuts["proposed_goat_path_"+str(idx+1)]=grown(draw_bbox((p,q)),1.0)
    need(set(old_s)>={"bog_infill_01","bog_infill_02","p023_PAD","p023_REAR_YARD","p023_YARD_FOOTWAY","p023_YARD_LINK"},
         "protected wider historical cut not complete")
    return cuts, p70, caps

def intersection_volume(a,b):
    return math.prod(max(0,min(a[1][i],b[1][i])-max(a[0][i],b[0][i])) for i in range(3))

def clinic_refusal(refs,clinic):
    h=refs["rich_houses"]
    need(all(t in h for t in ('"household":"household_p022","center":Vector2(-221,800)',
        'const FLOOR:=.066','const BACK:=4.03','const PAVING_DEPTH:=-7.26',
        'Vector3(9.14,.24,BACK-PAVING_DEPTH+.05)','Vector3(0,FLOOR-.12,(PAVING_DEPTH+BACK)*.5)')),
        "exact historical p022 floor preimage changed")
    home=((-228.285,33.826,795.43),(-216.945,34.066,804.57))
    def world(p): return (-221-p[2],34.025+p[1],800+p[0])
    local_floor=[q for q in clinic["fixed_box_min_max"] if q==[[-5.4,0,-3.2],[5.4,.22,3.2]]]
    need(len(local_floor)==1,"exact prior clinic finished floor")
    pts=[world((x,y,z)) for x,y,z in product(*zip(*local_floor[0]))]
    box=tuple(fn(p[i] for p in pts) for fn in (min,max) for i in range(3))
    exact=(box[:3],box[3:])
    collision=intersection_volume(home,exact)
    need(abs(collision-2.398336)<1e-10,"baseline fails to detect actual retired clinic floor obstruction")
    return {"held_id":"bog_infill_02","existing_owner":"household_p022",
            "stock_historical_slab_aabb_xyz":home,"withdrawn_v1_collar_slab_aabb_xyz":exact,
            "volume_overlap_m3":clean(collision),"replacement_parcel":None,"clinic_mount":False}

def polygons_clip(poly,axis,limit,keep_low):
    ans=[]
    if not poly:return ans
    def f(p):return limit-p[axis] if keep_low else p[axis]-limit
    prev=poly[-1]; b=f(prev)
    for curr in poly:
        c=f(curr)
        if (b>=0)!=(c>=0):
            t=b/(b-c)
            ans.append(tuple(a+t*(k-a) for a,k in zip(prev,curr)))
        if c>=0:ans.append(curr)
        prev,b=curr,c
    return ans

def visual_strip_clearance(tri,start_z,end_z,y_low=.008,y_high=1.74):
    # Compute actual intersections with a prism containing the centered 0.58 m
    # body, not a triangle bounding-box test. Floor skin is below y_low.
    best=math.inf
    for t in tri:
        each=list(t)
        for axis,e,low in ((1,y_low,False),(1,y_high,True),(2,start_z,False),(2,end_z,True)):
            each=polygons_clip(each,axis,e,low)
        if each:
            xs=[p[0] for p in each]
            best=min(best,max(0,min(xs),-max(xs)))
    return best-.29

def school_geometry(geo,data,old,src,refs,lanes,glb,contract,protected,parking_boxes,stock_bays):
    s=data["school_proposal"]; road,water,vill=geo.coords(src)
    for k in ("root","sector","art_sha256","asset_contract_sha256","fixed_box_min_max","arrival","portal","focus",
              "walk_half_width","toe_z","outer_z","target_feet","route","site_center","supported_z"):
        need(s[k]==old[k],"exact accepted school physical preimage drift: "+k)
    near=geo.glb(glb)
    v1=geo.scan_site(geo.SPECS["school"],json.loads(contract),near,road,water,vill)
    need(len(near)==4186 and v1["boxes"]==s["fixed_box_min_max"] and len(v1["boxes"])==23
          and v1["metrics"]["visual_focus_ray_clear"] and v1["metrics"]["extra_headroom_m"]>.65,
          "actual near/desk/collider source data changed")
    world_tri=[geo.trans(s,p) for t in near for p in t]
    art=draw_bbox([(p[0],p[2]) for p in world_tri])
    fixed=draw_bbox([(p[0],p[2]) for box in s["fixed_box_min_max"]
                   for p in [geo.trans(s,row) for row in box]])
    shell=(min(art[0],fixed[0]),min(art[1],fixed[1]),max(art[2],fixed[2]),max(art[3],fixed[3]))
    strip=draw_bbox([(p[0],p[2]) for p in [geo.trans(s,v) for v in s["physical_footstrip_local_xyz"]]])
    unchanged_join=(264.7,1529.1,268.,1530.9)
    pieces={"school_near_and_fixed":shell,"school_short_footstrip":strip,"existing_ground_to_gravel_center":unchanged_join}
    require_all=lambda rects: all(nearest_gap(p,box)>=1.0 for p in rects.values() for box in protected.values())
    require_parking=lambda rects,bays: all(nearest_gap(p,grown(box,1.0))>=.50 for p in rects.values() for box in bays.values())
    need(require_all(pieces) and require_parking(pieces,parking_boxes) and require_parking(pieces,stock_bays),
         "school route intersects an existing or reserved plot, road work, or parked vehicle clear envelope")
    joins=s["unchanged_stock_gravel_link_world_xyz"]
    need(joins[0]==list(geo.trans(s,(0,-.025,13.7))) and joins[-1]==[268,92,1530],
         "new and stock approach do not connect")
    support={}
    for k,p in pieces.items():
        for x,z in geo.points_rect(p,2):need(geo.ground_proof((x,z),s,road,water)==92,"source flat pad not proven")
        support[k]={str(step):len(geo.heightmap_vertices(p,step)) for step in (2,4,8)}
        for step,count in support[k].items():
            checks=geo.heightmap_vertices(p,int(step))
            need(count>0 and all(geo.ground_proof(q,s,road,water)==92 for q in checks),
                 "an actual heightmap lattice vertex is not proved flat")
    for i in range(331):
        x=264.7+i*.01
        for z in (1529.1,1530,1530.9):
            rr=geo.road_at((x,z),road,s["site_center"])
            need(rr[2]=="village_loop" and rr[1]==92 and rr[0]<=3.301,
                 "existing dry shoulder-to-center continuum changed")
    for i,p in enumerate(joins):
        d=geo.road_at((p[0],p[2]),road,s["site_center"])[0]
        need(abs(d-(3.3,3.,0.)[i])<1e-9,"wrong shoulder, gravel edge or road center handoff")
    cells=lambda p:(math.floor((p[0]+768)/64),math.floor((p[1]+24)/64))
    footprint_cells={cells((x,z)) for q in pieces.values() for x,z in product(q[::2],q[1::2])}
    needed_cells={tuple(c) for c in s["required_physical_cells_xz"]}
    probe_cells={cells((p[0],p[2])) for p in s["body_probe_xyz"]}
    cx,gy,cz=s["area_probe_center_xyz"]; r=s["area_probe_radius_m"]
    area=fixed_rect(cx-r,cz-r,2*r,2*r)
    need(footprint_cells==needed_cells==probe_cells=={cells(q) for q in product(area[::2],area[1::2])}
         and all(area[0]<=x<=area[2] and area[1]<=z<=area[3] for q in pieces.values()
                 for x,z in product(q[::2],q[1::2])),
         "range/area needs different streamed physical cells")
    physical=src["game/world_stream.gd"]
    for tok in ("const CELL_SIZE:=64.0","const PHYSICS_RADIUS:=80.0","const UNLOAD_DELAY_MS:=1800",
                'bool(record.physics) and is_instance_valid(record.body) and Engine.get_physics_frames()>int(record.ready_frame)',
                'for x in range(a.x,b.x+1)','for part in MeshBuilder.parts(rect)'):
        need(tok in physical,"exact live-to-dry stream lifetime seam changed")
    want_on_stock=s["region_keep_near_radius_m"]+s["maximum_observer_offset_m"]+max(
        math.hypot(p[0]-s["root"][0],p[2]-s["root"][2]) for p in s["body_probe_xyz"])
    need(want_on_stock<80 and 256-174==82 and 251-174==77,"old fail-open/new bounded generation contrast")
    vis=visual_strip_clearance(near,-2.78,17.0)
    need(vis>.520,"actual near triangle projects too close into centered 0.58m occupant strip")
    need(visual_strip_clearance(near+[[(.16,.9,1),(.16,.9,2),(.16,1.55,1)]],-2.78,17.)<0,
         "inserted real triangle obstruction negative not noticed")
    y=.06-.025; old_pose=(246.85,92.06,1530.)
    local=(0.,y,old_pose[0]-s["root"][0])
    need(geo.ground_proof((old_pose[0],old_pose[2]),s,road,water)==92 and any(
        all(a<=v<=b for a,v,b in zip(q[0],local,q[1])) for q in s["fixed_box_min_max"])
        and 'game.player.global_position=value.player.position+Vector3.UP*.06' in src["game/world_save.gd"],
        "stock-valid prior pose inside new school fixed wall must stay as native/default hold")
    denied={}
    def refuse(name,value):
        need(value is False,"unsafe negative accepted: "+name)
        denied[name]=True
    wrong_full_bounds=draw_bbox([(p[0],p[1]) for p in pieces.values()]+[(p[2],p[3]) for p in pieces.values()])
    refuse("one_aabb_falsely_rejects_exact_school_parked_cut",require_parking({"wrong_merged":wrong_full_bounds},parking_boxes))
    p=pieces["school_short_footstrip"]; drifted=(p[0],p[1]-2.2,p[2],p[3]-2.2)
    refuse("shift_path_into_parked_sedan",require_parking({**pieces,"bad_strip":drifted},parking_boxes))
    refuse("install_earlier_clinic_over_p022",require_all({"withdrawn_clinic":(-229.73,794.08,-217.28,805.92)}))
    refuse("new_school_over_original_debland_home",require_all({"moved_school":(246,1500,256,1511)}))
    refuse("move_connector_into_other_worker_corridor",require_all({"moved_strip":(278,1529.1,287,1530.9)}))
    refuse("lose_required_east_physics_cell",needed_cells=={(15,24)})
    refuse("leave_area_and_reuse_old_freshness",77<=s["region_keep_near_radius_m"])
    def by_reservation(hulls):
        out={k:clean(min(nearest_gap(p,q) for p in pieces.values())) for k,q in hulls.items()}
        return dict(sorted(out.items()))
    return {"hypothesis_anchor_xyz":s["root"],"hypothesis_door_xyz":geo.trans(s,s["portal"]),
            "hypothesis_board_xyz":geo.trans(s,s["focus"]),"sector_degrees":90,"author_footprint_pieces_xz":pieces,
            "near_triangles":len(near),"corrected_fixed_boxes":len(v1["boxes"]),
            "both_ways_stock_link_length_m":3.3,"shell_door_board_and_authored_footstrip_unchanged_from_v1":True,
            "world_floor_heightmap_vertices_checked_by_tier":support,"visual_minimum_extra_clearance_m":clean(vis),
            "corrected_proxy_min_extra_clearance_m":v1["metrics"]["extra_lateral_clearance_m"],
            "corrected_proxy_extra_headroom_m":v1["metrics"]["extra_headroom_m"],
            "near_real_board_ray_clear":True,"stock_road_continuum_sample_count":993,
            "physical_cells_xz":sorted(needed_cells),"new_max_current_primary_to_point_witness_m":want_on_stock,
            "native_observed_physical_cells":0,"old_stale_school_mount_actor_xz":[174,1530],
            "old_site_distance_m":77,"old_required_east_cell_distance_m":82,"old_downgrade_ms":1800,
            "hypothetical_prior_stock_checkpoint_unsafe_with_new_wall_xyz":old_pose,
            "default_or_continue_allowed":False,"nearest_protected_site_distance_m":by_reservation(protected),
            "historical_rotated_full_bays_raw_gap_m":by_reservation(parking_boxes),
            "historical_rotated_full_bays_plus_1m_guard_gap_m":by_reservation({k:grown(q,1) for k,q in parking_boxes.items()}),
            "stock_vehicle_conservative_parking_gap_m":by_reservation(stock_bays),
            "nearest_parked_car_each_piece_raw_gap_m":{
                k:clean(nearest_gap(q,parking_boxes["pool_chashma_02"])) for k,q in pieces.items()},
            "numeric_negative_controls":sorted(denied)}

def primitive_eval(expression,names):
    node=ast.parse(expression,mode="eval")
    allow=(ast.Expression,ast.BoolOp,ast.UnaryOp,ast.Compare,ast.Name,ast.Load,ast.Constant,
           ast.And,ast.Or,ast.Not,ast.Lt,ast.LtE,ast.Gt,ast.GtE,ast.Eq,ast.Is,ast.IsNot,ast.Call)
    for n in ast.walk(node):
        need(isinstance(n,allow),"unexpected primitive source expression")
        if isinstance(n,ast.Name):need(n.id in names or n.id in {"Tbool","Tint"},"unexpected primitive variable: "+n.id)
        if isinstance(n,ast.Call):need(isinstance(n.func,ast.Name) and n.func.id in {"Tbool","Tint"}
             and len(n.args)==1 and not n.keywords,"unsafe translated predicate")
    return eval(compile(node,"<frozen GDScript predicate>","eval"),{"__builtins__":{}},
                dict(names,Tbool=lambda a:type(a) is bool,Tint=lambda a:type(a) is int))

def verify_dry_policy(gd,src,data):
    # Inspect exact implemented program order, not a free-standing policy spec.
    decl=cut(gd,"static func _known","static func _clear_scope")
    known_fragments=["not is_instance_valid(node)","not node.is_inside_tree()","node.is_queued_for_deletion()",
                     "script.resource_path == path","script.get_base_script() == null","FileAccess.get_sha256(path) == RAW_PATHS[path]"]
    need(all(v in decl for v in known_fragments),"exact per-node script/file/attached gate lost")
    digest_rows=re.findall(r'"res://(game/[^"]+)": "([0-9a-f]{64})"',gd)
    need(len(digest_rows)==6 and all(digest(src[k].encode())==v for k,v in digest_rows),"runtime diagnostic raw source lock drift")
    scope=cut(gd,"static func _clear_scope","static func _ready_scalar")
    scope_cases={
      "same_actual_parent":[
        'main.get_parent() != tree.root','world.get_parent() != main','player.get_parent() != main',
        'stream.get_parent() != main','product.get_parent() != main','lan.get_parent() != product','main.scene_file_path != "res://game/main.tscn"'],
      "same_public_world_and_observer_binding":[
        'main.get("rural_world") != world','main.get("world_stream") != stream','main.get("player") != player',
        'world.get("stream") != stream','world.get("player") != player','product.get("game") != main'],
      "hidden_and_cross_world_refusal":[
        'world.global_transform != Transform3D.IDENTITY','stream.global_transform != Transform3D.IDENTITY',
        'not world.is_visible_in_tree()','not player.is_visible_in_tree()','not stream.is_visible_in_tree()',
        'port != tree.root','world.get_world_3d() != space','stream.get_world_3d() != space','player.get_world_3d() != space'],
      "stale_or_non_solo_refusal":[
        'tree.paused','world.get("_replica") != false','product.get("_last_state") != "offline"',
        'product.get("_paused") != false','product.get("_application_paused") != false','product.get("_application_focused") != true',
        'product.get("transition") != false','product.get("seat") != -1','product.get("remote_guests") != {}',
        'lan.get("state") != "offline"','lan.get("_enet") != null','lan.get("peers") != {}',
        'world.multiplayer != api','stream.multiplayer != api','lan.multiplayer != api',
        'not (api.multiplayer_peer is OfflineMultiplayerPeer)'],
      "real_current_player_radius":[
        'not pos.is_finite()','absf(pos.y-92.025) > 2.0','> RETAIN_M*RETAIN_M',
        'observer[0] != stream_observer[0]','not primary.is_finite()','> OBSERVER_M*OBSERVER_M'],
    }
    for name,tokens in scope_cases.items():need(all(t in scope for t in tokens),"dry exact corresponding source control lost: "+name)
    observe=cut(gd,"static func observe","static func _receipt")
    sequence=["FileAccess.get_sha256(STAGE_DATA) != ROUTE_SHA","var before := _clear_scope(world,player,stream)",
              "if before.is_empty()","var frame := Engine.get_physics_frames()",'stream.call("cell_for",PROBE_A)',
              'stream.call("cell_for",PROBE_B)','stream.call("is_ground_ready",PROBE_A)','stream.call("is_ground_ready",PROBE_B)',
              'stream.call("is_area_ready",AREA,AREA_REACH)',"var after := _clear_scope(world,player,stream)",
              "not after.is_empty()","before == after","Engine.get_physics_frames() == frame"]
    need(all(x in observe for x in sequence) and [observe.index(v) for v in sequence]==sorted(observe.index(v) for v in sequence),
         "fresh live scope order or exact paired stream probe drift")
    need(observe.count("stream.call(")==5 and "_receipt(true)" not in observe and observe.count("_clear_scope(")==2,
         "unexpected dry stream delegation or unconditional receipt")
    need(all(re.fullmatch(r'(cell_for|is_ground_ready|is_area_ready)',x) for x in re.findall(r'stream.call\("([^"]+)',observe)),
         "interleaved write-capable stream calls are forbidden")
    receipt=cut(gd,"static func _receipt","static func lesson_sample")
    fixed_negative={"physical_mount","renderable","map_provider","ordinary_interaction","npc_route",
                    "native_admission","save_write"}
    need({k for k in re.findall(r'"(\w+)":false',receipt)}==fixed_negative and
         '"current_stock_ground_observation":ready' in receipt,"authority escaped the instantaneous diagnostic")
    need(not any(data["capabilities"].values()) and data["clinic_art_only"]["placement"] is None and
         data["clinic_art_only"]["service_enabled"] is False,"unsafe manifest capability")
    # Entire source body has no node allocation, SceneTree mutation, hooks, writes, physics writes or network effects.
    masked='\n'.join(line.split('#',1)[0] for line in gd.splitlines())
    forbidden=r'\b(add_child|reparent|queue_free|instantiate|load|preload|set_process|add_to_group|show|hide|emit|connect|set_meta|pin_ground|rpc|rpc_id|set_observers|intersect_ray|register|new)\s*\('
    need(not re.search(forbidden,masked) and "FileAccess.WRITE" not in masked and 'user://' not in masked and
         not re.search(r'^\s*(signal|func|@onready|@export)\b',masked,re.M),
         "dry-source physical, scene, profile, signal or dynamic intake effect found")
    ready=cut(gd,"static func _ready_scalar","static func observe")
    expression=re.search(r'\breturn (.*)',ready)[1]
    args=("scope_before","scope_after","same_context","same_frame","cell_a","cell_b","area_complete")
    n=0
    for f in product((False,True),repeat=len(args)):
        need(primitive_eval(expression,dict(zip(args,f)))==all(f),"fresh source scalar truth-table mismatch"); n+=1
    lesson=gd.split("static func lesson_sample",1)[1]
    found=re.findall(r'^\tif (.*?):\n\t\treturn (""|CLOSED)$',lesson.replace('\\\n',''),re.M)
    need(len(found)==3 and "return LESSONS[day % LESSONS.size()]" in lesson,"Tajik lesson exact derived control changed")
    def trans(expr):
        return re.sub(r'not (\w+) is (int|bool)',lambda m:'not T'+m[2]+'('+m[1]+')',expr)
    count=0; outcome={"refused":0,"closed":0,"sample":0}
    clock=("day","minute","valid_center_reach","eye_clear","chest_clear","look_at_board")
    variants=(False,True,None,1,"true")
    for d,m,*rr in product((-1,0,1,2,99999,100000,1.5,"1",True),
                            (-1,0,479,480,481,929,930,1439,1440,480.0,True),*(variants,)*4):
        e=dict(zip(clock,(d,m,*rr)))
        condition=[]
        for ex,ret in found:
            condition.append(ret if primitive_eval(trans(ex),e) else None)
            if condition[-1] is not None:break
        got=condition[-1]
        got="refused" if got=='""' else "closed" if got=="CLOSED" else "sample"
        valid=type(d) is int and 0<=d<100000 and type(m) is int and 0<=m<1440 and all(r is True for r in rr)
        need(got==("refused" if not valid else ("sample" if 480<=m<930 else "closed")),"portable lesson exhaustive refusal mismatch")
        outcome[got]+=1;count+=1
    lesson_rows=json.loads(re.search(r'const LESSONS := (\[.*?\])',gd,re.S)[1].replace(',\n]', '\n]'))
    need(lesson_rows==data["school_proposal"]["lesson_variants_tg"] and len(set(lesson_rows))==3 and
         "const CLOSED := "+json.dumps(data["school_proposal"]["closed_notice_tg"],ensure_ascii=False) in gd,
         "source Tajik exercise/timetable differs from data")
    return {"strict_source_scope_groups":{k:len(v) for k,v in scope_cases.items()},
      "same_physics_frame_stream_predicate_executions":n,"actual_source_lesson_branch_executions":count,
      "lesson_sample_outcomes":outcome,"scene/profile/physics/map_operations":0,
      "note":"Portable execution of extracted primitive conditions only; no engine, no Node or runtime result."}

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    dirs=("stock-git","v1","asset-dir","school-contract","rich-dir","rich-world-dir","fleet-dir","road",
          "yoqand","chikal","goats","sheep","parser-dir")
    for name in dirs:ap.add_argument("--"+name,type=Path,required=True)
    a=ap.parse_args()
    v1=a.v1/"verify_civic_sites.py"
    raw(v1,V1_CHECKER)
    specs=importlib.util.spec_from_file_location("exact_existing_author_geometry_readonly",v1)
    geo=importlib.util.module_from_spec(specs); specs.loader.exec_module(geo)
    src=local_stock(a,geo)
    inpaths={"rich_world":a.rich_world_dir/"rural_world.gd","rich_layout":a.rich_world_dir/"rural_layout.gd",
       "roster":a.rich_dir/"roster.v1.json","rich_houses":a.rich_dir/"rural_home_plots.gd",
       "p023":a.rich_dir/"bogiston_p023_home.gd","fleet":a.fleet_dir/"38-catalog.gd",
       "fleet_stream":a.fleet_dir/"38-stream.gd","property":a.fleet_dir/"70-property.json","sheep":a.sheep}
    refs={k:raw(inpaths[k],v[2],True).decode() for k,v in PINNED.items()}
    lanes={k:raw(getattr(a,k),v).decode() for k,v in LANE_PINS.items()}
    data=json.loads(raw(HERE/"game/lr106_civic_dry/school_source_route.json",DATA))
    need(data["schema"]=="orom.lr106.civic-dry/2" and data["request_cut"]==OWNER and data["source_head"]==STOCK,
         "civic-v2 authorization/input schema mismatch")
    old=json.loads(raw(a.v1/"game/lr106_civic/sites.json",V1_DATA))
    need(len(old["placements"])==2 and old["placements"][0]["id"]=="lr106_chikal_suman" and old["placements"][1]["id"]=="lr106_debland_school",
         "prior package order drift")
    all_bays,original_bays=parking(src,refs)
    protection,formerly_owned,roster=family_lots(src,refs,lanes)
    clin=clinic_refusal(refs,old["placements"][0])
    geom=school_geometry(geo,data,old["placements"][1],src,refs,lanes,
                         raw(a.asset_dir/"school_near.glb",SCHOOL_BYTES),raw(a.school_contract,SCHOOL_FIXED),
                         protection,all_bays,original_bays)
    gd_file=HERE/"game/lr106_civic_dry/school_dry_gate.gd"; gd=gd_file.read_text()
    need(f'const ROUTE_SHA := "{DATA}"' in gd,"source dry receiver points to nonreviewed placement")
    sys.path.insert(0,str(a.parser_dir))
    from gdtoolkit.parser import parser
    need(str(parser.parse(gd,gather_metadata=True).data)=="start","standalone source parse failed")
    policy=verify_dry_policy(gd,src,data)
    sys.stdout.buffer.write(canonical({
      "status":"DRY_SOURCE_SCHOOL_PROPOSAL_CLINIC_ART_ONLY_NO_LIVE_AUTHORITY","owner_commit":OWNER,
      "owner_inbox_blob":"df95e6f63700ec8456396ad9ee928681b8d1f4e0","base_world_commit":STOCK,
      "base_world_tree":geo.TREE,"base_world_exact_git_paths":{**geo.PINS,**STOCK_ADDITIONS},
      "historical_separate_geography_references":PINNED,"new_proposed_reservations_not_native":LANE_PINS,
      "school_data_sha256":DATA,"dry_gate_sha256":digest(gd.encode()),"school_near_sha256":SCHOOL_BYTES,
      "school_fixed_proxy_sha256":SCHOOL_FIXED,"v1_readonly_data_sha256":V1_DATA,"v1_reused_geometry_replay_sha256":V1_CHECKER,
      "clinic_art_only":clin,"school_geometry":geom,"author_guard_controls":policy,"historical_parked_pool_checked":len(all_bays),
      "stock_original_parking_checked":len(original_bays),"historical_property_home_bindings_checked":len(formerly_owned),
      "historical_roster_rows_reconciled_only_for_placement_seams":len(roster),
      "native_placement":False,"rendering":False,"player_visit":False,"npc_visit":False,"availability_or_map_delivery":False,
      "source_changed_outside_new_allowlist":False,"native_or_device_or_apk_or_ci":False,
      "unknown_private_or_future_proposed_plots_are_not_proven_clear":True}))
    return 0
if __name__=="__main__":
    try:raise SystemExit(main())
    except (Hold,RuntimeError,ValueError,TypeError,KeyError,OSError,IndexError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr); raise SystemExit(2)
