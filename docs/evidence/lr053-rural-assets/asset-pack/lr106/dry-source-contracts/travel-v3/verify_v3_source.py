#!/usr/bin/env python3
"""Read-only source and continuous collision-envelope checks for the LR-106 north bypass."""
import argparse
from functools import lru_cache
from hashlib import sha1,sha256
import json
import math
from pathlib import Path
import re
import runpy
import struct

HERE=Path(__file__).resolve().parent
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
V2="403ad4256ef91be3d1242eceb72b1dcc1b7224aa76d9ccf77dcad3fa66175bf6"
OLD_STOCK="d027290722677d0efe1c9a8b5cc80e4aac0ebbd08c174e782714dc12e147c60f"
HIST="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
FLEET="f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8"
PATCH="928b16a6f1b47051873ca66f08ee7b05084c256c399d6368e90083cfbf67cfb4"
LABELS="5d1cdbf420ce391a00c9938aeb8d82651b9aaa75aee1632295993bde0647bcd5"
CROSS={
 "p021_p022":("de3b66f6ee03e31ed0dbae43576f894198b3f53af80ff0ff7f6d4d1039157fb9","870bc3b11228538cc36c0acf0bd657d8b723c0ba"),
 "p023":("a4964ea75fb87bfa83bd2854e020bb1b856421b3e106d6bc53a2baeb21b96a41","39d5387244ea1eea582305d71ae207cd79af45bb"),
 "fleet38":("c0db6b7e5d07ee6b827f4ff9921d0ee4a44b221a6cd6905874f8819ba72a1b65","3728f7ad4330c603f0dfefb4497640f259129c40"),
 "roster":("5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298","7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"),
 "north_housing":("7a1f408fb61eff02d8c4832092fd479de9e38d365149b6fed44309c74108449f",None),
 "north_housing_peer":("09782916c4899a0f2b205f8bca8e6dc93dd7e765aa5ade8f89daff009cdf1bf7",None),
 "civic_v1":("c576181ed1e1e6e345f98903aec8a98a5675ec3e5d7de680a2c1731e79879062",None),
 "civic_v2":("4fdf4ccec5a8fcfc4c74249968babca01bbbb8a83c481a278eb276514847b3a8",None),
 "goat_v2":("6392fc84105ec7969f41f724a9534ca8b92a22b8633c01c11fc709c7d4555988",None)
}
def need(p,m):
    if not p:raise ValueError(m)
def sha(b):return sha256(b).hexdigest()
def git(b):return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()
def exact(p,h,g=None):
    b=p.read_bytes()
    need(p.resolve()==p.absolute() and sha(b)==h and (g is None or git(b)==g),"exact source drift "+p.name)
    return b
def rnd(x):return round(x,8)
def norm(v):return math.hypot(*v)
def sub(a,b):return a[0]-b[0],a[1]-b[1]
def cross(a,b):return a[0]*b[1]-a[1]*b[0]
def lerp(a,b,t):return tuple(x+(y-x)*t for x,y in zip(a,b))
def ptseg(p,a,b):
    q=sub(b,a);d=sub(p,a);rr=q[0]*q[0]+q[1]*q[1]
    t=max(0,min(1,(q[0]*d[0]+q[1]*d[1])/rr)) if rr else 0
    return math.dist(p,lerp(a,b,t))
def segseg(a,b,c,d):
    x=sub(b,a);y=sub(d,c)
    q=cross(x,y)
    if abs(q)>1e-14:
        t=cross(sub(c,a),y)/q; u=cross(sub(c,a),x)/q
        if 0<=t<=1 and 0<=u<=1:return 0.0
    return min(ptseg(a,c,d),ptseg(b,c,d),ptseg(c,a,b),ptseg(d,a,b))
def segrect(a,b,rect):
    x,z,X,Z=rect
    if any(x<=p[0]<=X and z<=p[1]<=Z for p in (a,b)):return 0.0
    box=[(x,z),(X,z),(X,Z),(x,Z)]
    return min(segseg(a,b,c,d) for c,d in zip(box,box[1:]+box[:1]))
def margin(path,box,r):
    return min(segrect(a,b,box) for a,b in zip(path,path[1:]))-r
def dpath(q,path):return min(ptseg(q,a,b) for a,b in zip(path,path[1:]))
def f32(x):return struct.unpack("<f",struct.pack("<f",x))[0]
def protected_rects(src,raw):
    zones={}
    layout=src["game/rural_layout.gd"].split('{"id":"chashmasor"',1)[0]
    homes=re.findall(r'"id":"(bog_home_0[123])","name":"[^"]+","center":Vector2\(([^)]+)\)',layout)
    need(len(homes)==3 and '"community":Vector2(-221,824)' in layout,"old solid site identities")
    for name,coord in homes+[("bog_bakery","-221,824")]:
        x,z=map(float,coord.split(","))
        a,b=(x-11.26,x+11.76) if x<-250 else (x-11.76,x+11.26)
        zones[name]=(a,z-8.41,b,z+8.41)
    zones["owned_pickup"]=(-238.1,836.9,-231.9,843.1)
    house=raw["p021_p022"].decode()
    cols=re.findall(r'"id":"(bog_infill_0[12])","site":"bogiston","household":"([^"]+)","center":Vector2\(([^)]+)\)',house)
    need(len(cols)==2,"both exact earlier houses")
    prop={}
    roster=json.loads(raw["roster"])
    by={r["id"]:r for r in roster["households"]}
    for name,key,center in cols:
        x,z=map(float,center.split(","))
        need(by[key]["home_binding"]=={"state":"existing_home","home_id":name},"not approved roster home "+name)
        direction=-1 if x<-250 else 1
        prop[name]=(x,z,direction)
        xx=sorted((x-direction*10.0,x+direction*5.1))
        zones[name]=(xx[0],z-5.15,xx[1],z+5.15)
    need(by["household_p023"]["home_binding"]=={"state":"existing_home","home_id":"bog_infill_03"},"not exact p023")
    for key,xy in re.findall(r"const (PAD|REAR_YARD|YARD_FOOTWAY|YARD_LINK):=Rect2\(([^)]+)\)",raw["p023"].decode()):
        x,z,w,d=map(float,xy.split(","))
        zones["bog_infill_03_"+key]=(x,z,x+w,z+d)
    fleet=raw["fleet38"].decode()
    dimensions={n:(float(w),float(h)) for n,w,h in re.findall(r'"(\w+)":\{"model":"[^"]+".*?"half":Vector2\(([.\d]+),([.\d]+)\)',fleet)}
    for name,kind,at,angle in re.findall(r'"id":"(pool_\w+)","kind":"(\w+)","site":"[^"]+","at":Vector2\(([^)]+)\),"yaw":([-.\d]+)',fleet):
        x,z=map(float,at.split(",")); a=float(angle); w,d=dimensions[kind]
        wx=abs(math.cos(a))*w+abs(math.sin(a))*d+1.0
        wz=abs(math.sin(a))*w+abs(math.cos(a))*d+1.0
        zones[name]=(x-wx,z-wz,x+wx,z+wz)
    need(sum(k.startswith("pool_") for k in zones)==17,"historical parking reservation inventory incomplete")
    north=json.loads(raw["north_housing"])
    peer=json.loads(raw["north_housing_peer"])
    need(peer["geometry_only_accepted"] and peer["candidate_sha256_evidence"]==CROSS["north_housing"][0] and
         set(north["plots"])=={"bog_home_p028","bog_home_p029"},"selected north houses cut")
    for key,row in north["plots"].items():
        ((x,z),(X,Z))=row["geometry_and_stock_placement"]["full_scope_envelope_xz"]
        zones[key+"_lot_and_walk"]=(x,z,X,Z)
    civic=json.loads(raw["civic_v1"])["geometry"]
    current=json.loads(raw["civic_v2"])
    need(current["clinic_art_only"]["clinic_mount"] is False,"conflicted old clinic cannot be called accepted")
    for k,row in civic.items():
        for kind in ("bounds","approach"):
            zones[f"{k}_{kind}_reservation"]=tuple(row[kind+"_world_xz"])
    goat=json.loads(raw["goat_v2"])
    zones["goat_v2_parcel_reservation"]=tuple(goat["transverse_parcel_xz"])
    path=goat["hypothesis_only_service_care_route"]
    guard=goat["body_sweep_radius_m"]+goat["extra_clearance_budget_m"]
    need(path and goat["native_or_ordinary_world_placement"]=="HOLD" and guard>0,"goat proposal source identity")
    for k,(a,b) in enumerate(zip(path,path[1:])):
        zones[f"goat_v2_route_{k}"]=(min(a[0],b[0])-guard,min(a[1],b[1])-guard,max(a[0],b[0])+guard,max(a[1],b[1])+guard)
    return zones,prop,house

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    for label in ("stock","public-tree","v2","housing","housing-peer","civic-v1","civic-v2","goat-v2"):
        ap.add_argument("--"+label,type=Path,required=True)
    a=ap.parse_args()
    selected={
      "p021_p022":a.housing/"inputs/rural_home_plots.gd", "p023":a.housing/"inputs/bogiston_p023_home.gd",
      "fleet38":a.housing/"inputs/fleet_parking_catalog.gd","roster":a.housing/"inputs/roster.v1.json",
      "north_housing":a.housing/"chekal-v1/handoff/evidence.json","north_housing_peer":a.housing_peer,
      "civic_v1":a.civic_v1,"civic_v2":a.civic_v2,"goat_v2":a.goat_v2}
    raw={k:exact(path,*CROSS[k]) for k,path in selected.items()}
    v2=json.loads(exact(a.v2/"freeze-manifest.json",V2))
    old_receipt=json.loads(exact(a.v2/"source-replay.json",v2["files"]["source-replay.json"]["sha256"]))
    pre=a.v2/"verify_source.py"
    exact(pre,v2["files"]["verify_source.py"]["sha256"])
    exact(a.v2/"build_patch.py",v2["files"]["build_patch.py"]["sha256"])
    old_port=runpy.run_path(str(pre))
    need(json.loads(json.dumps(old_port["run"](a.stock,a.public_tree)))==old_receipt,"stock/v2 analytical antecedent did not reproduce")
    meta=json.loads(exact(a.public_tree,OLD_STOCK))["before"]
    table={v["p"]:v for v in meta["files"]}
    src={}
    for name,pin in old_receipt["source_pins"].items():
        b=exact(a.stock/name,pin["sha256"],pin["git_blob"])
        need((len(b),git(b))==(table[name]["n"],table[name]["o"]),name);src[name]=b.decode()
    need("game/rural_home_plots.gd" not in table and "game/bogiston_p023_home.gd" not in table,"supplemental sites miscalled active stock")
    layout=src["game/rural_layout.gd"]
    base=layout.split("const BASE_ROADS := [",1)[1].split("const RIDGE_ENTRY_Z",1)[0]
    roads={n:(old_port["vecs"](b),float(w)) for n,w,b in re.findall(
       rf'"id":"(\w+)","name":"[^"]+","width":({old_port["NUM"]}),"points":\[(.*?)\]\}}',base,re.S)}
    stream=old_port["vecs"](layout.split("const STREAM :=",1)[1].split("const BASE_LANDMARKS",1)[0])
    @lru_cache(maxsize=None)
    def h(x,z):return old_port["height"](roads,stream,x,z)
    @lru_cache(maxsize=None)
    def hw(x,z):return f32(h(x,z)/2)*2
    g=(HERE/"game/lr106_travel/travel_spine.gd").read_text()
    f=(HERE/"qa/lr106_travel_native_fixture.gd").read_text()
    old_g=exact(a.v2/"game/lr106_travel/travel_spine.gd",v2["files"]["game/lr106_travel/travel_spine.gd"]["sha256"]).decode()
    old_f=exact(a.v2/"qa/lr106_travel_native_fixture.gd",v2["files"]["qa/lr106_travel_native_fixture.gd"]["sha256"]).decode()
    def part(s,pre,post):return s.split(pre,1)[1].split(post,1)[0]
    for lo,hi in [("const NORTH_START","const BOG_JOIN"),("const CHA_SPUR","const BOG_BOUNDS"),
        ("const CHA_BOUNDS","static func corridor_surface"),("static func north_contains","static func corridor_surface")]:
        need(part(g,lo,hi)==part(old_g,lo,hi),"outside authorized alignment change "+lo)
    for lo,hi in [("func _first_controlled_actor","func _observe_gate"),("func _deck_contact","func _same_deck_floor"),
                  ("func _same_deck_floor","func _same_deck_tyres")]:
        a0=part(old_f,lo,hi); b0=part(f,lo,hi)
        if lo=="func _first_controlled_actor":
            b0=b0.split("func _in_chikal_tube",1)[0]
        need(a0==b0,"immutable v2 passive driver/deck path changed "+lo)
    patch=exact(HERE/"patch/lr106-travel-spine.patch",PATCH)
    exact(HERE/"label-compatibility.json",LABELS)
    need(old_port["build"].patch(a.stock).encode()==patch,"stock patch changed")
    need('if z>216 and z<280 and absf(x)<12:' in layout,"stock height might read active corridor")
    pick=old_port["vecs"](part(g,"const BOG_SPUR := [","const CHA_SPUR"))
    join=old_port["vecs"](part(g,"const BOG_JOIN :=","const CHA_JOIN"))[0]
    centers=pick+[join]
    path=[(x,z) for x,y,z in centers]
    controls=[tuple(map(float,m)) for m in re.findall(r"Vector2\(([-.\d]+),([-.\d]+)\)",part(g,"const BOG_BEZIER_XZ :=","const BOG_SPUR"))]
    old_join=lerp(*roads["orchard"][0][-2:],72/86)
    need(len(pick)==13 and len(controls)==4 and math.dist(old_join,centers[0])<2e-9 and join==(-250.,34.,789.6),"wrong source spine connection")
    need(controls[0]==(path[0][0],path[0][1]) and controls[-1]==path[-2],"author curve/source geometry discrepancy")
    need("points.insert(points.size()-1,BOG_SPUR[0])" in g and "points.insert(b+1, BOG_JOIN)" in g
        and "points[-1]!=Vector3(-294.0,34.0,800.0)" in g and '"lr106_chikal_west_north_v3"' in g,
        "old neighborhood route supplanted")
    radii=[]
    max_y_vertex_err=0.
    for i,n in enumerate(path[:-1]):
        t=i/12;s=1-t
        w=(s**3,3*s*s*t,3*s*t*t,t**3)
        q=tuple(sum(n[j]*b for n,b in zip(controls,w)) for j in range(2))
        need(math.dist(q,n)<2e-9,"changed curve subdivision")
        max_y_vertex_err=max(max_y_vertex_err,abs(centers[i][1]-h(*n)))
    for i in range(481):
        t=i/480;s=1-t;a0,b,c,d=controls
        v=tuple(3*s*s*(b[j]-a0[j])+6*s*t*(c[j]-b[j])+3*t*t*(d[j]-c[j]) for j in range(2))
        dv=tuple(6*s*(c[j]-2*b[j]+a0[j])+6*t*(d[j]-2*c[j]+b[j]) for j in range(2))
        radii.append(norm(v)**3/abs(cross(v,dv)) if abs(cross(v,dv))>1e-10 else math.inf)
    need(min(radii)>15.0 and max_y_vertex_err<.015,"subdivided bend slope/height missed")
    zones,properties,old_house=protected_rects(src,raw)
    R=3.8
    margins={key:rnd(margin(path,box,R)) for key,box in zones.items()}
    need(min(margins.values())>1.0, "full swept shoulder touches named reservation: "+str(min(margins,key=margins.get)))
    need("FLOOR:=.066" in old_house and "PAVING_DEPTH:=-7.26" in old_house and "BACK:=4.03" in old_house
        and "Vector3(9.14,.24,BACK-PAVING_DEPTH+.05)" in old_house and "road.x<road.z+1.2" in old_house,
        "wrong authored historic floor or house fit predicate")
    slab=(-283.055,795.43,-271.715,804.57)
    old_path=[(-294.,800.),(-250.,800.)]
    need(margin(old_path,slab,2.6)==-2.6 and abs(slab[2]-slab[0]-11.34)<1e-9 and
        dpath((-279.,800.),old_path)==0,"prior known p021 floor conflict not reproduced")
    def optional(x,z,p,width=2.6):
        before=old_port["stock_road"](roads,x,z)
        nxt=(dpath((x,z),p),34.0,width)
        return before if before[0]<before[2] or nxt[0]>=width+1.2 or before[0]-before[2]<=nxt[0]-nxt[2] else nxt
    need("if previous.x<previous.z:" in g and "added.x >= added.z + SOFT_EDGE_M" in g,"new source tag doesn't guard original path")
    samples={}
    for key,(x,z,rot) in properties.items():
        points=[(x+rot*local_z,z-rot*local_x) for local_x in [-4.65,0.,4.65] for local_z in [-7.26,-4.02,0.,4.03]]
        kept=sum(optional(a,b,path)==old_port["stock_road"](roads,a,b) for a,b in points)
        old_conflicts=sum(optional(a,b,old_path)[0]<optional(a,b,old_path)[2]+1.2 for a,b in points)
        need(kept==12,"changed p021/22 stock dry_terrace sample")
        samples[key]={"mandatory_samples":12,"v3_all_stock_unchanged":True,"v2_would_refuse_at_samples":old_conflicts}
    need(samples["bog_infill_01"]["v2_would_refuse_at_samples"]>=4,"v2 source p021 constraint not reproduced")
    stock_origin=old_port["stock_road"](roads,-279,800)
    need(stock_origin[0]==15 and stock_origin[2]==2.6 and optional(-279,800,path)==stock_origin,"wrong original p021 stock road")
    # Unchanged procedural solid trunk exclusion. Every continuous capsule center is
    # within step/2 of a center sample. Inflate the disk by that and the actual
    # .30m trunk box half-diagonal before testing the nearest old segment.
    rw=src["game/rural_world.gd"]
    need("Rural.prior_road_sample(at.x,at.z)" in rw and "road.x<road.z+3.5" in rw
         and ".abs().x<50 and absf(at.z-definition.center.y)<53" in rw
         and "Vector3(.30,3.0,.30)" in rw and "column*8" in rw,"wrong stock decor collision/exclusion")
    room=R+math.sqrt(.15**2+.15**2)+.0125
    mm=5/86;qnorm=math.hypot(1,mm)
    bound=0.;covered=0
    for A,B in zip(path,path[1:]):
        num=max(1,math.ceil(math.dist(A,B)/.025))
        for k in range(num+1):
            x,z=lerp(A,B,k/num)
            need(x+room<-200 and z-room>747 and z+room<853,"swept decor disk exceeds checked village halfplanes")
            if x-room>-300:
                continue
            need(x-room>=-380 and z-room>747 and z+room<853,"decor guard outside stock lines/village")
            line=(z-800)-mm*(x+294)
            for sign in [-1,1]:
                u=-sign*mm*room/qnorm
                if x+u<=-300:
                    extreme=(sign*line+room*qnorm)/qnorm
                else:
                    xc=-300-x; zz=math.sqrt(max(0,room**2-xc**2))
                    extreme=(sign*(line-mm*xc)+zz)/qnorm
                bound=max(bound,extreme)
            covered+=1
    need(bound<6.1,"procedural trunk could touch continuous left shoulder")
    # Exact unmodified lod0 stock heightmap vertices/triangles in ordinary 2m orientation.
    ws=src["game/world_stream.gd"]
    need(all(x in ws for x in ("GRID_STEPS:=[2.0,4.0,8.0,32.0]", "values[index]=heights[index]/step",
          "[a,a+1,a+xs.size(),a+1,a+xs.size()+1,a+xs.size()]",'shape:=HeightMapShape3D.new()')),"wrong exact heightmap basis")
    map_cells=sorted({(math.floor((x+768)/64),math.floor((z+24)/64)) for x,z in path}|
                     {(math.floor((x+768+i*R)/64),math.floor((z+24+j*R)/64)) for x,z in path for i in [-1,1] for j in [-1,1]})
    quads={};physical_grade=0.;physical_gravel_grade=0.
    for x in range(-314,-244,2):
        for z in range(784,808,2):
            if margin(path,(x,z,x+2,z+2),R)>0:continue
            a00,b10,c01,d11=hw(x,z),hw(x+2,z),hw(x,z+2),hw(x+2,z+2)
            quads[x,z]=(a00,b10,c01,d11)
            qgrade=max(math.hypot(b10-a00,c01-a00)/2,math.hypot(d11-c01,d11-b10)/2)
            physical_grade=max(physical_grade,qgrade)
            if margin(path,(x,z,x+2,z+2),2.6)<=0:physical_gravel_grade=max(physical_gravel_grade,qgrade)
    need(len(quads)>95 and physical_grade<.16 and physical_gravel_grade<.12,f"stock collision grade exceeds narrow assurance: {len(quads)} quads, shoulder={physical_grade}, gravel={physical_gravel_grade}")
    def solid_y(x,z):
        a0=math.floor(x/2)*2;b0=math.floor(z/2)*2
        u=(x-a0)/2;v=(z-b0)/2
        aa,bb,cc,dd=quads[a0,b0]
        return aa+u*(bb-aa)+v*(cc-aa) if u+v<=1 else dd+(1-u)*(cc-dd)+(1-v)*(bb-dd)
    floor_points=0;max_gap=0.;raw_floor=[100.,-100.];physical_floor=[100.,-100.];lane_count=0;old_gravel=0
    min_water=float("inf")
    for A,B in zip(path,path[1:]):
        x0,z0=A;dx,dz=sub(B,A);dt=math.hypot(dx,dz)
        num=max(1,math.ceil(dt/.17))
        for k in range(num+1):
            for off in (-3.8,-3.2,-2.55,-1.25,0.,1.25,2.55,3.2,3.8):
                x=x0+dx*k/num-dz/dt*off; z=z0+dz*k/num+dx/dt*off
                # Numeric boundary roundoff at tangency must not omit a sampled physical quad.
                xx,zz=math.floor(x/2)*2,math.floor(z/2)*2
                if (xx,zz) not in quads:
                    need(margin(path,(xx,zz,xx+2,zz+2),R)<1e-8,"missing physical quad")
                    quads[xx,zz]=(hw(xx,zz),hw(xx+2,zz),hw(xx,zz+2),hw(xx+2,zz+2))
                y=h(x,z);physical=solid_y(x,z)
                raw_floor=[min(y,raw_floor[0]),max(y,raw_floor[1])]
                physical_floor=[min(physical,physical_floor[0]),max(physical,physical_floor[1])]
                max_gap=max(max_gap,abs(y-physical))
                floor_points+=1
                min_water=min(min_water,old_port["sample"]((x,z),stream,0)[0]-1.65)
                if abs(off)<=2.55:
                    val=optional(x,z,path)
                    need(val[0]<val[2],"interior material hole")
                    prior=old_port["stock_road"](roads,x,z)
                    if prior[0]<prior[2]:
                        need(val==prior,"prior gravel row overwritten")
                        old_gravel+=1
                    lane_count+=1
    need(max_gap<.06 and floor_points>3200 and min_water>95 and lane_count>1650 and old_gravel>0,
         f"insufficient source terrain/material coverage gap={max_gap} points={floor_points} water={min_water} core={lane_count} old={old_gravel}")
    want=['chikal_north_enter','chikal_north_plot_pass_out','chikal_bend_out','chikal_orchard_split',
          'chikal_bend_back','chikal_north_plot_pass_back','chikal_north_exit']
    for subset in (part(f,"const FORWARD := [","const RETURN := ["),part(f,"const RETURN := [","var _game")):
        got=re.findall(r'\["(chikal_\w+)"',subset)
        need(got==want,"passive Chikal route can be skipped or reordered")
    need('const PROFILE := "lr106-travel-spine-source-v3"' in g and "profile != PROFILE" in g
         and '["foot-round-trip-v3","suv-round-trip-v3"]' in f,"stale predecessor selections must require new review")
    need(not re.search(r"\b(position|global_position|velocity|global_transform|linear_velocity|yaw)\s*=",f) and
         not any(x in f for x in ("parse_input_event","InputEvent","change_scene_to","set_drive_input(","_run_smoke_test")),
         "new fixture changes existing physical decisions")
    need("if _inside_chikal_observation:" in f and "_actual_chikal_support(at,world)" in f
         and "_chikal_strict_motion_frames>=80" in f
         and 'row.get("body")!=body' in f and "shape_owner_get_owner" in f,"no source native contact proof")
    print(json.dumps({"schema":"orom.lr106.travel-v3-cross-cut-source/1","baseline":BASE,"v2_manifest":V2,
      "historic_p021_p023_commit":HIST,"historic_fleet38":FLEET,"reservation_pins":CROSS,
      "reservation_continuous_shoulder_margins_xz_m":margins,
      "v2_old_p021_slab_xz":slab,"v2_crosses_stock_historic_slab_length_m":11.34,
      "p021_stock_nearest_distance_and_half_width_m":[15,2.6],"v2_p021_new_distance_m":0,
      "p021_p022_required_fit_samples":samples,"northern_waypoints_xyz":centers,
      "cubic_axis_min_sampled_radius_m":rnd(min(radii)),"source_polyline_length_m":rnd(sum(math.dist(a0,b) for a0,b in zip(centers,centers[1:]))),
      "preexisting_grade_physical_2m_shoulder_triangles_upper_slope_ratio":rnd(physical_grade),
      "preexisting_grade_physical_2m_gravel_triangles_upper_slope_ratio":rnd(physical_gravel_grade),"existing_dry_height_samples":floor_points,
      "max_existing_analytic_to_heightmap_floor_error_m":rnd(max_gap),"physical_checked_stock_cells":map_cells,
      "existing_heightmap_quads_intersecting_full_shoulder":len(quads),"dry_world_floor_range_m":list(map(rnd,physical_floor)),
      "analytic_original_ground_min_max_m":list(map(rnd,raw_floor)),
      "stock_decor_continuous_inflated_candidate_radius_m":rnd(room),"bound_to_existing_orchard_at_left_village_border_m":rnd(bound),
      "stock_decor_gated_old_orchard_distance_m":6.1,"exact_decor_inflated_disks_checked":covered,
      "stock_stream_clearance_m":rnd(min_water),"gravel_band_probes":lane_count,"untouched_prev_gravel_samples":old_gravel,
      "native_operator_fixture_executed":False,"map_or_retained_world_changed":False,"actual_foot_or_suv_or_device":False,
      "ordinary_cross_cut_activation_approved":False,"v2_p021_simultaneous_activation_permitted":False,
      "stock_source_patch_sha256_unchanged":PATCH,"combined_labels_memo_sha256_unchanged":LABELS},sort_keys=True,indent=2))
if __name__=="__main__":main()
