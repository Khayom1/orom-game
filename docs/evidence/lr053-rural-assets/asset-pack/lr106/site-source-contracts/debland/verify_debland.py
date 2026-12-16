#!/usr/bin/env python3
"""Trace real, source-only Дебланд home-to-street motion against exact owned inputs."""
from __future__ import annotations
import argparse
import copy
import hashlib
import json
import math
from pathlib import Path
import re
import sys

HERE=Path(__file__).resolve().parent
SHARED=HERE.parents[1]
sys.path.insert(0,str(HERE))
from debland_land import (BOX_MARGIN,CX,CZ,LEVEL,NUM,SITE,Survey,bounds,distance,inflate,need,
                          rect,rect4,rect_code,road_lower_bound,verify_ground)

DATA="game/lr106_debland_housing/debland_housing_v1.json"
SHAPES="game/lr106_debland_housing/debland_geometry_v1.json"
HEROES={
    "cha_home_p033":("p033","household_p033","Хонаи Робия","Робия"),
    "cha_home_p034":("p034","household_p034","Хонаи Сафар","Сафар"),
}
TEMPLATE="havlii_bogh"
STOCK=SHARED/"orom-lr102-village-candidate/stock"
HOUSES=SHARED/"orom-lr093-asset-mobile/houses"
THRESHOLD=SHARED/"orom-lr093-house-threshold/houses-threshold-v1"
HELPER=SHARED/"orom-lr106-housing/housing-v2"
TREE_STOCK=SHARED/"orom-lr106-first-composition/dry-project-v1/project"
ALLOWED_ARTIFACTS={"README.md","debland_land.py","verify_debland.py","handoff/PLACEMENT.md",
                  "handoff/evidence.json","handoff/input-lock.json",DATA,SHAPES}


def hash_bytes(raw):return hashlib.sha256(raw).hexdigest()
def git_blob(raw):return hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()
def encoded(o):return (json.dumps(o,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False)+"\n").encode()


def exact(path,pin,git=False):
    raw=path.read_bytes()
    need((git_blob(raw) if git else hash_bytes(raw))==pin,"exact source changed: "+str(path.name))
    return raw


def import_helpers(root,lock):
    for rel,pin in lock["approved_geometry_helpers_sha256"].items():
        exact(root/rel,pin)
    sys.path.insert(0,str(root))
    import placement_geometry
    import placement_pack
    return placement_geometry,placement_pack


def stock_source(args,lock):
    source={n:exact(args.stock/n,b,True).decode() for n,b in lock["stock_git_blobs"].items()}
    for n,b in lock["stock_tree_shader_climate_git_blobs"].items():
        source[n]=exact(args.ancillary_stock/n,b,True).decode()
    requirements={
      "game/rural_layout.gd":("Rect2(-768.0,-24.0,1536.0,2176.0)","Vector3(280,92,1482)","Vector3(280,92,1578)",
                            "Vector3(324,92,1530)","var blend:=1.0-smoothstep(48.0,76.0","clampf(absf(ground-stream.y)*2.4+9.0,15.0,85.0)",
                            "absf(Vector2(x-c.x,maxf(absf(z-c.y)-26.0,0.0)).length()-12.0)","if z<=RIDGE_ENTRY_Z:return value"),
      "game/world_stream.gd":("GRID_STEPS:=[2.0,4.0,8.0,32.0]","CELL_SIZE:=64.0","lod:=0 if physical",
                             "PHYSICS_RADIUS:=80.0","values[index]=heights[index]/step","collision.scale=Vector3.ONE*float(_final.heightmap.step)",
                             "top=PackedInt32Array([a,a+1,a+xs.size(),a+1,a+xs.size()+1,a+xs.size()])"),
      "game/rural_world.gd":("definition.center).abs().x<50","absf(at.z-definition.center.y)<53","return Rural.walk_height(x,z)"),
      "game/settlement.gd":("Vector3(side*8.35,0,-11.7)","else 11.2","_garden(node,body,accent,3)",
                            "Vector3(-7.0,0,tree_z)","Vector3(7.0,0,tree_z)","else 9.5","else .90","else .86",
                            "else PI/2","generator.tree_leaf_width=2.2",'float(state.get("wind",0.2))*1.7'),
      "game/nature.gd":("rng.randf_range(-0.45, 0.45)","rng.randf_range(-0.3, 0.3)","0.34 + branch_index * 0.049",
                       "0.35 + fork * 0.19","rng.randf_range(2.0, 3.0) * (1.15 - t * 0.45)",
                       "rng.randf_range(0.65, 1.15)","else 1.32","rng.randf_range(0.18,0.31)*tree_leaf_length"),
      "shaders/foliage.gdshader":("(gust * 0.065 + ripple * 0.018) * wind_strength","VERTEX.z += wind * 0.43 * flex"),
      "game/climate.gd":("gust * 0.69, 0.06, 1.0)",),
      "game/main.gd":('preload("res://game/rural_fauna.gd")',),
      "game/world_save.gd":("game.player.global_position","game.player.global_position=value.player.position+Vector3.UP*.06",
                            "value.player.position"),
      "game/player.gd":("_standing_height := 1.74","capsule.radius = 0.29"),
      "game/village_residents.gd":("shape.radius = 0.42","shape.height = 1.64"),
    }
    for f, words in requirements.items():
        need(all(word in source[f] for word in words),"stock source seam drift: "+f)
    # Max horizontal reach of a wind-deformed narrow leaf, every RNG value.
    # Twig up/down offsets do not add horizontal metres, planar rotation and
    # final scale preserve the analytic bound. Stock canopy is separately
    # reserved; the fixed trunks are also within the old compound guards.
    t=.34+10*.049
    start=math.hypot(.10+.45*t*t,.08+.30*t*t)
    twig=(.35+3*.19)*3*(1.15-.34*.45)+1.15
    maxleaf=.31*1.32+.008+.075*2.2*1.32  # intentionally even looser than actual orthogonal extents
    wind=(.065+.018)*1.7*math.hypot(1,.43)
    canopy=(start+twig+maxleaf)*.90+wind
    need(canopy<4.80,"guard does not conservatively cover old stock garden trees")
    return source,canopy


def cut_refs(args,lock):
    return {k:exact(args.shared/rel,pin,m=="git").decode()
            for k,(rel,m,pin) in lock["reference_cuts"].items()}


def reserves(src,ref,s):
    # The complete historical fleet is preserved, not only the three local
    # candidates and never treated as already mounted under #90.
    d={kind:(float(x),float(z)) for kind,x,z in re.findall(
       r'"(\w+)":\{"model":"[^"]+".*?"half":Vector2\(('+NUM+'),('+NUM+r')\)',ref["fleet"])}
    original=re.findall(r'\{"id":"([^"]+)","kind":"([^"]+)","site":"([^"]+)","at":Vector2\(('+NUM+'),('+NUM+r')\),"yaw":('+NUM+r')',ref["fleet"])
    need(len(d)==6 and len(original)==len({t[0] for t in original})==17,"wrong full historic #38 fleet")
    parked={}
    for label,kind,_,x,z,yaw in original:
        x,z,yaw=map(float,(x,z,yaw))
        hx,hz=d[kind]
        ca,si=abs(math.cos(yaw)),abs(math.sin(yaw))
        dx,dz=hx*ca+hz*si,hx*si+hz*ca
        parked[label]=inflate(((x-dx,z-dz),(x+dx,z+dz)),1.0)
    allowed=set(parked)
    pots=src["game/product_world.gd"]
    need("vehicle.position = Vector3(12,game._shore_height(12,12.5)+0.65,12.5)" in pots and
         '"id":"bogiston_pickup"' in pots and '"at":Vector2(-235,840)' in pots,"stock ProductWorld parking input")
    stock_cars={"beach":(12.,12.5),"bogiston_pickup":(-235.,840.)}
    for label,x,z in re.findall(r'"id":"(family_0[13]_car)".*?"at":Vector2\(('+NUM+'),('+NUM+r')\)',src["game/village_layout.gd"]):
        stock_cars[label]=(float(x),float(z))
    need(len(stock_cars)==4,"all four #90 owned/work vehicles required")
    for label,a in stock_cars.items():
        parked["stock_"+label]=inflate((a,a),3.30)

    # Use separate guard rectangles instead of a shortcut one-box union.
    school=json.loads(ref["school_receipt"])
    route=json.loads(ref["school_contract"])["school_proposal"]
    need(route["root"]==[251,92.025,1530] and route["area_probe_center_xyz"]==[257.,92.,1530.]
         and route["area_probe_radius_m"]==12.0,"wrong exact current school/approach receipts")
    school_boxes=school["school_geometry"]["author_footprint_pieces_xz"]
    need(set(school_boxes)=={"existing_ground_to_gravel_center","school_near_and_fixed","school_short_footstrip"} and
         school_boxes["existing_ground_to_gravel_center"][-2:]==[268.,1530.9],
         "missing real school/physical link pieces")
    locks={**parked,**{tag:inflate(rect4(b),.12) for tag,b in school_boxes.items()}}
    disks={"separate_school_readiness_probe_voluntary_clearance":((257.,1530.),12.0)}

    for tag,(x,z,site,household) in s.stocks.items():
        cx=s.villages[site][0]
        direction=-1 if x<cx else 1
        x0,x1=sorted([x+direction*(-11.7),x+direction*11.2])
        locks["stock_"+tag]=((x0-.12,z-8.55),(x1+.12,z+8.55))
        # The tree guard holds foliage independent of the quadratic fit.
        for k, dz in enumerate((-7.,7.),1):
            disks["stock_"+tag+"_grown_tree_"+str(k)]=((x+direction*9.5,z+dz),4.80)
    # Original Z walks from the source virtual routing rows also stay usable.
    for a in (CX-6.1,CX+6.1):
        for z in (CZ-39,CZ-10,CZ+10,CZ+40):
            locks[f"stock_waypoint_{a}_{z}"]=inflate(((a,z),(a,z)),.85)
    # First-village stock areas are protected but far away. Read their exact
    # cross-village docs without introducing a new map provider.
    for tag,x,z in re.findall(r'\{"id":"(home_0[1-3])".*?"center":Vector2\(('+NUM+'),('+NUM+r')\)',src["game/village_layout.gd"]):
        at=(float(x),float(z))
        locks["stock_"+tag]=inflate((at,at),13.)
    need(all("stock_home_0"+str(i) in locks for i in (1,2,3)),"stock first-village pin inventory drift")
    v=src["game/village_layout.gd"]
    m=re.search(r'"community":Vector2\(([^)]+)\)',v)
    if m is None:
        m=re.search(r"const COMMUNITY(?:_CENTER)?\s*:?=\s*Vector2\(([^)]+)\)",v)
    need(m is not None,"missing stock first-village teahouse")
    at=tuple(map(float,m[1].split(',')))
    locks["stock_first_village_teahouse"]=inflate((at,at),13.)

    more=ref["travel"]
    for key in ("CHA_BOUNDS","BOG_BOUNDS"):
        found=re.search(key+r"\s*:=\s*Rect2\(([^)]+)\)",more)
        need(found is not None,"missing surveyed reserved travel cut "+key)
        locks["optional_road_"+key]=rect_code(found[1])
    need(locks["optional_road_CHA_BOUNDS"]==((275.,1525.),(329.,1541.)),"current Debland road cut moved")
    herb={}
    for name,rr in re.findall(r"const (PAD|GATE_APPROACH|HOME_FLANK)\s*:=\s*Rect2\(([^)]+)\)",ref["sheep"]):
        herb["historic_debland_sheep_"+name]=inflate(rect_code(rr),1.0)
    for name,rr in re.findall(r"const (PAD|REAR_YARD|YARD_FOOTWAY|YARD_LINK)\s*:=\s*Rect2\(([^)]+)\)",ref["p023"]):
        herb["historic_other_village_p023_"+name]=inflate(rect_code(rr),1.0)
    need(len(herb)==7,'must preserve all three sheep and four more distant old p023 regions')
    f=re.search(r"const REGION\s*:=\s*Rect2\(([^)]+)\)",ref["stock_fauna"])
    need(f is not None and rect_code(f[1])==((338.,1342.),(418.,1432.)),"stock pasture did not match exact #90")
    herb["stock_pasture_movement_region"]=inflate(rect_code(f[1]),2.0)
    locks.update(herb)
    for label,raw in (("chekal",ref["chekal_receipt"]),("yoqand",ref["yoqand_receipt"])):
        obj=json.loads(raw)
        for key,row in obj["plots"].items():
            if label=="chekal":
                # Authored exact Chekal evidence stores complete footprint.
                a,b=row["geometry_and_stock_placement"]["full_scope_envelope_xz"]
            else:
                a,b=row["footprint_with_approach_world_xz_m"]
            locks["separate_"+key]=rect4([*a,*b])
    need(all("separate_"+p in locks for p in ("sar_home_p011","sar_home_p013","bog_home_p028","bog_home_p029")),
         "other isolated house geometry inputs omitted")
    return locks,disks,sorted(allowed),sorted(stock_cars)


def validate_roster(layout,roster,property_data,occ):
    need(type(layout) is dict and set(layout)=={"schema","state","historical_site","display_site_tg","world_height_m",
         "never_mount","no_npc_schedule_or_lan","replace_no_site_or_household","pending_other_households","plots"}
         and layout["schema"]=="orom.lr106.debland-housing-evidence/1" and layout["historical_site"]==SITE and
         layout["display_site_tg"]=="Дебланд" and type(layout["world_height_m"]) is float and layout["world_height_m"]==92.0 and
         layout["pending_other_households"]==8 and layout["never_mount"] is True and layout["no_npc_schedule_or_lan"] is True and
         layout["replace_no_site_or_household"] is True and layout["state"]=="two-dry-source-placement-plans-no-active-gameplay",
         "wrong exact site/authority")
    rows={o["id"]:o for o in roster["households"] if o["site_id"]==SITE}
    prop={o["household_id"]:o for o in property_data["households"] if o["site_id"]==SITE}
    old={i:k for i,(_,_,site,k) in occ.items() if site==SITE and k is not None}
    given={p["home_id"] for p in layout["plots"]}
    need(len(rows)==13 and len(old)==3 and len(layout["plots"])==len(given)==2 and given==set(HEROES),
         "must bind two genuine pending family rows; keep three old links")
    need(len([1 for v in rows.values() if v["home_binding"]["state"]=="awaiting_placement"])==10,
         "historical pending population altered")
    for home,h in old.items():
        need(rows[h]["home_binding"]=={"state":"existing_home","home_id":home},"old home link drift")
    unique_people,unique_beds=set(),set()
    for p in layout["plots"]:
        need(set(p)=={"home_id","plot_key","household_id","name_tg","template","center_m","yaw_degrees","gate_x",
                      "lot_front_z","shoulder_z","sign_local","members","beds","stock_verge_route_xz"},
             "unknown plot geometry or runtime property")
        key,h,label,member0=HEROES[p["home_id"]]
        need(p["plot_key"]==key and p["household_id"]==h and p["name_tg"]==label and p["template"]==TEMPLATE,
             "wrong pending plot owner, sign or template")
        r=rows[h]
        need(r["home_binding"]=={"state":"awaiting_placement","plot_key":key} and
             prop[h]["home"]=={"state":"awaiting_placement","planned_plot_key":key} and
             prop[h]["land"]["parcel_ids"]==[] and len(r["members"])==3,
             "pending land/house status unsupported by historical property cut")
        members=[v["id"] for v in r["members"]]
        need(r["members"][0]["name"]==member0 and members==p["members"]==[b["resident_id"] for b in p["beds"]],
             "wrong actual stable household membership or bed assigned")
        for i,b in enumerate(p["beds"],1):
            need(b["resident_id"] not in unique_people and b["bed_id"] not in unique_beds and
                 b["bed_id"]==f'{p["home_id"]}_bed_{i:02d}',"duplicate/misbound stable bed or person")
            unique_people.add(b["resident_id"]);unique_beds.add(b["bed_id"])
        need(not any(v["life_stage"]=="elder" and p["beds"][i]["top"]<.44 for i,v in enumerate(r["members"])),
             "elder bed falls below endorsed frame")
    return {"current_linked_old_homes":old,"proposal_count":2,"remaining_pending_not_sited":8,
            "exact_six_resident_ids":sorted(unique_people),"no_shifted_owner_claim":True}


def test_paving(g, pack, plot, geo, tiers):
    n,f=tiers["near"],tiers["far"]
    front=plot["lot_front_z"]; x=plot["gate_x"]
    rails=pack.paving_rows(plot)
    need(plot["shoulder_z"]>front+.90 and len(geo["yard_paving_convex_slices"])==4,
         "shortened authored apron unproven")
    for i,strip in enumerate(geo["yard_paving_convex_slices"]):
        verts=strip["vertices"]
        z,h=rails[i]; z2,h2=rails[i+1]
        need(z2>z and abs(h2-h)/(z2-z)<.085 and len(verts)==8 and
             all(abs(a[1]-b[1]-.052)<1e-8 and (a[0],a[2])==(b[0],b[2]) for a,b in zip(verts[:4],verts[4:])),
             "crossing slope, thickness, or closed paving seam")
        if i:
            need(geo["yard_paving_convex_slices"][i-1]["vertices"][3]==verts[0],
                 "hidden gap between directed paving slices")
    observed={}
    for which,mesh in (("near",n),("far",f)):
        stones={(round(lo[2],6),round(hi[2],6)) for lo,hi in mesh.boxes if
                abs(lo[1]+.028)<1e-5 and abs(hi[1]+.028)<1e-5 and x-.60<lo[0]<x<hi[0]<x+.60 and
                front-3.40<lo[2]<=hi[2]<front+.12}
        need(len(stones)==(6 if which=="near" else 0),"not all exact near original gate stones handled")
        need(all(abs(g.gate_profile(plot,x,(a+b)*.5)+.024)<1e-7 for a,b in stones),"almost-flat source pavers leave stone lip")
        observed[which]=len(stones)
    return {"native_mount":False,"supported_by_same_four_strip_faces":True,"near_far_existing_stones":observed,
            "margin_above_raised_near_blocks_m":.004,"final_local_paving_y":rails[-1][1]}


def resume_witness(g,s,p,row,places,disks):
    eligible=[a for a in row["proxy_boxes"] if a["kind"]=="wall" and a["min"][1]==0 and a["max"][1]>=2.30]
    for wall in eligible:
        x,z=[(wall["min"][i]+wall["max"][i])*.5 for i in (0,2)]
        X,_,Z=g.xform(p,(x,.20,z))
        foot=s.interpolation(X,Z,2)
        cover=inflate(((X,Z),(X,Z)),.29)
        if (abs(foot-LEVEL)<.0001 and s.dry(X,Z) and s.no_decor(X,Z) and s.lane_margin(X,Z)>.48
                and all(distance(cover,b)>.03 for b in places.values())
                and all(distance(cover,(at,at))>radius+.03 for at,radius in disks.values())):
            old=foot+.06-p["center_m"][1]
            need(old<wall["max"][1] and old+1.74>wall["min"][1],
                 "stock valid restored pose does not actually intersect proposed solid")
            return {"read_user_save":False,"candidate_stock_ground_pose_xyz_m":[round(X,6),LEVEL,round(Z,6)],
                    "stock_restored_y_m":round(foot+.06,6),"would_intersect_new_fixed_wall":True,
                    "wall_surface_local_xyz_min_max":[wall["min"],wall["max"]],
                    "gate":"new physical layer and all old saves/Continue remain HOLD"}
    raise ValueError("no actual stable stock ground pose witness from pinned original clearance")


def refusal_tests(g,s,plot_data,geo,tiers,places,disks,roster,properties,inventory,ref_raw):
    out={}
    def must(name,criterion,f):
        try:f()
        except ValueError as ex:
            need(criterion in str(ex),name+" unexpected refusal: "+str(ex))
            out[name]=str(ex)
        else:raise ValueError(name+" unexpected acceptance")
    mid,south=(by for tag in ("cha_home_p034","cha_home_p033") for by in plot_data["plots"] if by["home_id"]==tag)
    rows={p["home_id"]:geo["plots"][p["home_id"]] for p in plot_data["plots"]}
    def walk(p):
        return verify_ground(g,s,p,tiers,rows[p["home_id"]],places,disks)
    def route(p,points):
        return dict(p,stock_verge_route_xz=points)
    def relocate(p,X,Z):
        a,b=p["center_m"][0],p["center_m"][2]
        return dict(p,center_m=[X,92.074,Z],
                    stock_verge_route_xz=[[x+X-a,z+Z-b] for x,z in p["stock_verge_route_xz"]])
    first=mid["stock_verge_route_xz"][0]
    must("false_shortcut_crosses_exact_school_near_solid","school_near_and_fixed",lambda:walk(route(mid,[first,[263.75,first[1]],[263.75,1542.9]])))
    must("false_first_waypoint_jumps_over_proven_apron","exact paving toe",lambda:walk(route(mid,[[245.50,1535.50],[245.5,1542.9],[263.75,1542.9]])))
    must("false_diagonal_crosses_unreviewed_school_vertex","noncardinal",lambda:walk(route(mid,[first,[254.88,1542.9],[263.75,1542.9]])))
    must("false_shorter_turn_collides_with_preserved_school_scope","reserved round guard",
         lambda:walk(route(mid,[first,[245.42,1538.70],[263.75,1538.70]])))
    must("filtered_north_site_over_verified_old_home","stock_cha_home_01",lambda:walk(relocate(mid,244.,1506.)))
    must("filtered_northern_stock_loop_slip","outside reviewed",lambda:walk(relocate(south,255.,1487.)))
    must("moved_current_floor_tamper","exact stock datum",lambda:walk(dict(south,center_m=[255.,92.12,1570.])))
    must("wrong_heading_axis","unexpected off-axis",lambda:walk(dict(south,yaw_degrees=35)))
    # Genuine checked short alternative hits each real parking footprint;
    # this is independent of the middle/southern selection.
    for key,path in {
          "pool_chashma_01":((291.,1480.),(291.,1492.)),
          "pool_chashma_02":((250.,1524.),(264.,1524.)),
          "pool_chashma_03":((299.,1569.7),(287.,1569.7)),
       }.items():
        must("direct_old_fleet_"+key,"parked hull",lambda k=key,p=path:need(distance(inflate(rect(*p),.5),places[k])>.06,"actual "+k+" parked hull"))
    must("no_crossing_from_enlarged_access_into_stock_gravel_lane","modelled lane overlap",
         lambda:need(road_lower_bound(s,((266.6,1542.),(269.4,1543.)))[0]>.36,"modelled lane overlap"))
    near_fault=max(map(abs,s.grid_stats(((299.25,1564.25),(311.4,1575.8)),2)["m_from_92_range"]))
    far_fault=max(map(abs,s.grid_stats(((308.1,1564.5),(321.94,1576.87)),8)["m_from_92_range"]))
    must("east_bank_false_level_at_real_sample","millimetre-mismatched terrain",
         lambda:need(near_fault<.00003,f"actual millimetre-mismatched terrain: {near_fault*1000:.4f} mm under southeastern alternative"))
    must("east_bank_false_visual_far_render","coarse foothill crown",
         lambda:need(far_fault<.12,f"actual coarse foothill crown: {far_fault*1000:.4f} mm at the farther east option"))
    must("old_sheep_qa_approach_not_vacant","real prior sheep reservation",
         lambda:need(distance(((299.,1528.),(302.,1532.)),places["historic_debland_sheep_GATE_APPROACH"])>.06,"real prior sheep reservation overlaps"))
    must("shortcut_enters_held_debland_travel","exact optional travel corridor",
         lambda:need(distance(((292.,1535.),(305.,1537.)),places["optional_road_CHA_BOUNDS"])>.06,"exact optional travel corridor"))
    must("district_cross_bind_currently_linked_home_not_pending","three old links",
         lambda:validate_roster(dict(plot_data,plots=[dict(mid,home_id="cha_home_02"),south]),roster,properties,s.stocks))
    fraud=copy.deepcopy(plot_data)
    fraud["plots"][0]["beds"][0]["resident_id"]="cha_somon"
    must("bedding_reassigned_to_other_family","stable household membership",lambda:validate_roster(fraud,roster,properties,s.stocks))
    for q in (mid,south):
        boxes=g.boxes_from_inventory(inventory)
        ramp=tiers["ramp"]
        barrier=("closed gate actual refusal",(.05-.68,-.07,q["lot_front_z"]-.07),
                 (.05+.68,1.88,q["lot_front_z"]+.07))
        must(q["home_id"]+"_exact_prior_mesh_threshold_blocks_same_route","triangle",
             lambda q=q:g.route(q,q["beds"][0],boxes,{"original":ref_raw,"far":tiers["far"]},ramp,[]))
        must(q["home_id"]+"_fixed_closed_gate_stops_same_route","path obstructed",
             lambda q=q:g.route(q,q["beds"][0],boxes+[barrier],{"near":tiers["near"],"far":tiers["far"]},ramp,[]))
    must("unapproved_live_mount_ledger_field","wrong exact site/authority",
         lambda:validate_roster(dict(plot_data,room_mount=True),roster,properties,s.stocks))
    must("unapproved_live_house_geometry_hook","unknown plot geometry or runtime property",
         lambda:validate_roster(dict(plot_data,plots=[dict(mid,node_class="StaticBody3D"),south]),roster,properties,s.stocks))
    need(len(out)==24,"not all outcomes replayed")
    return out


def main():
    p=argparse.ArgumentParser(description="Debland dry source only; never stages models or a scene")
    p.add_argument("--shared",type=Path,default=SHARED)
    p.add_argument("--stock",type=Path,default=STOCK)
    p.add_argument("--ancillary-stock",type=Path,default=TREE_STOCK)
    p.add_argument("--geometry-helpers",type=Path,default=HELPER)
    p.add_argument("--houses",type=Path,default=HOUSES)
    p.add_argument("--threshold",type=Path,default=THRESHOLD)
    p.add_argument("--print-geometry",action="store_true",help="print exact calculated metadata, never write")
    args=p.parse_args()
    lock=json.loads((HERE/"handoff/input-lock.json").read_bytes())
    g,pack=import_helpers(args.geometry_helpers,lock)
    stock,cover=stock_source(args,lock)
    refs=cut_refs(args,lock)
    s=Survey(stock["game/rural_layout.gd"])
    locks,disks,parked,cars=reserves(stock,refs,s)
    roster=json.loads(refs["roster"]); prop=json.loads(refs["property"])
    plan=json.loads((HERE/DATA).read_bytes())
    member_proof=validate_roster(plan,roster,prop,s.stocks)
    inventory=json.loads(exact(args.houses/"inventory.json",lock["template_inventory_git_blob"],True))
    need(inventory["license"]=="CC0-1.0","wrong authorized local original template provenance")
    thresholds=json.loads(exact(args.threshold/"threshold-contract.json",lock["matched_threshold_contract_sha256"]))
    geo=pack.compile_geometry(plan,inventory,thresholds)
    geo.update(schema="orom.lr106.debland-dry-geometry/1",must_not_mount=True,physics_objects_allocated=0,historical_site=SITE)
    if args.print_geometry:
        sys.stdout.buffer.write(encoded(geo))
        return
    need((HERE/SHAPES).read_bytes()==encoded(geo),"exact geometry cannot be reproduced")
    need(set(p.relative_to(HERE).as_posix() for p in HERE.rglob("*") if p.is_file())==ALLOWED_ARTIFACTS and
         not any(p.is_symlink() for p in HERE.rglob("*")),"extra output or unsafe input in frozen package")
    assets=pack.local_assets(geo,args.houses,args.threshold)
    tiers={}
    for lod,o in geo["resources"][TEMPLATE].items():
        root=args.houses if o["source"]=="houses" else args.threshold
        tiers[lod]=g.glb(root/o["leaf"])
    need({a:len(b.faces) for a,b in tiers.items()}=={"near":2014,"far":594,"ramp":32},
         "the reviewed exact static crop/near/far pair changed")
    old_art=exact(args.houses/(TEMPLATE+"_near.glb"),lock["known_wrong_original_near_sha256"])
    inv=inventory["compounds"][TEMPLATE]
    rooms={k:v for k,v in tiers.items() if k!="ramp"}
    inside_swept=outdoor=0
    evidence={}
    for row in plan["plots"]:
        key=row["home_id"]
        geometry=geo["plots"][key]
        trial=verify_ground(g,s,row,tiers,geometry,locks,disks)
        pave=test_paving(g,pack,row,geometry,tiers)
        box=g.boxes_from_inventory(inv)
        beds=[(b["bed_id"],g.bed_shape(b)) for b in row["beds"]]
        clearance=g.bed_clearance(row,inv,rooms,box,beds)
        ways={b["bed_id"]:g.route(row,b,box,rooms,tiers["ramp"],beds) for b in row["beds"]}
        run=sum(proof["swept_intervals_in_out"] for proof in ways.values())
        inside_swept+=run
        outdoor+=trial["outdoor_swept_intervals_both_directions"]
        evidence[key]={"household_id":row["household_id"],"visible_name_tg":row["name_tg"],"center_xyz_m":row["center_m"],
                       "ground":trial,"paving":pave,"exact_bed_fixtures":clearance,"swept_inside":ways,
                       "modeled_stock_existing_save_pose_counterexample":resume_witness(g,s,row,inv,locks,disks)}
    e=list(evidence.values())
    near_gap=distance(e[0]["ground"]["full_scope_bounds_xz"],e[1]["ground"]["full_scope_bounds_xz"])
    need(near_gap>12.0,"candidate scope overlap")
    negatives=refusal_tests(g,s,plan,geo,tiers,locks,disks,roster,prop,inv,g.glb(args.houses/(TEMPLATE+"_near.glb")))
    result={
        "format":"orom.lr106.debland-housing-source-evidence/1",
        "basis":{"owner_ledger":lock["owner_ledger"],"stock_head":lock["stock_commit"],"stock_tree":lock["stock_tree"],
                 "roster_head":lock["roster_commit"],"locks_sha256":hash_bytes((HERE/"handoff/input-lock.json").read_bytes())},
        "disposition":"PROVED_DRY_SOURCE_PLACEMENTS_ONLY__NATIVE_COLLISION_AND_MAP_AND_EXISTING_SAVE_ACTIVATION_HOLD",
        "stock_original_homes_not_replaced":member_proof,"historical_site":SITE,"display_site":"Дебланд",
        "plots":evidence,"new_plan_to_plan_full_scope_gap_m":round(near_gap,6),
        "outdoor_existing_stock_ground_both_way_intervals":outdoor,
        "inside_house_gate_ramp_and_bed_both_way_intervals":inside_swept,
        "retained_existing_source_geometry_negative_sha256":hash_bytes(old_art),
        "identities_of_three_exact_paired_existing_binaries":{name:hash_bytes(raw) for name,raw in assets.items()},
        "parked_ids_protected_exact_historic_17":parked,"stock_main_4_vehicles_protected":cars,
        "conservative_stock_wind_tree_bound_m_proven":round(cover,7),"stock_tree_clearance_reserved_m":4.80,
        "negative_control_count":len(negatives),"negatives":negatives,
        "new_game_allowlisted_exact_data_paths":[DATA,SHAPES],
        "unmodified":{"stock_land_stream_main_project":True, "ordinary_world":True,"all_previous_houses":True,
                     "other_dry_source_candidates":True,"real_user_save":True,"vehicle_coordinates_or_grants":True},
        "native_engine_used":False,"dynamic_colliders_or_actual_saves_probed":False,
        "runtime_home_map_or_save_registration":False,"published_glbs":0,"shipping_homes_added":0}
    sys.stdout.buffer.write(encoded(result))

if __name__=="__main__":
    main()

