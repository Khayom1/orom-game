"""Portable exact readback, positive physics-independent cases and fail-closed controls."""
import argparse
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import tempfile
sys.path.insert(0,str(Path(__file__).absolute().parent))
from source_layers import derive,rx,scalar,nums,vectors,xz
from spatial_guard import (PIN_SHA,POSITION_EPS,PROBE_SCHEMA,canonical,identity,load_sources,
    parse_probe,read_child,report,measure,require,sha)
from spatial_math import bounds,obb,pitched_frame,pt_seg,rect,separation

def main():
    ap=argparse.ArgumentParser(allow_abbrev=False)
    ap.add_argument("--stock-git",type=Path,required=True)
    ap.add_argument("--shared",type=Path,required=True)
    args=ap.parse_args()
    p,raw=load_sources(args.stock_git,args.shared)
    layers=derive(raw)
    ids=identity(p,layers); org={x["id"]:x for x in layers}
    results={x["id"]:report(x,layers) for x in layers}
    verified=[]
    def check(label, value):
        require(bool(value) and label not in verified,label)
        verified.append(label)
    def rejects(label,call,token=None):
        try: call()
        except (ValueError,OSError,RecursionError) as err:
            check(label,token is None or token in str(err))
        else: raise ValueError("unexpectedly accepted: "+label)
    def entry(rec,part):
        found=[v for v in org[rec]["parts"] if v["id"]==part]
        require(len(found)==1,"expected exact record/part")
        return found[0]
    def hit(rec,target):
        found=[x for x in results[rec]["listed_contacts"] if x["protected_id"]==target]
        require(len(found)==1,f"lost exact contact: {rec} → {target}")
        return found[0]
    def scene_ok(rec): return all(results[rec][k] is False for k in ("may_place","may_activate","may_reserve","may_write","ownership_inferred"))

    check("stock #90 exact tree",p["stock_tree"]=="c22088d6472efbd1a9651ac522fd330dc6aa524b")
    check("split stock, history, proposals, retired row counts",{
        k:sum(x["class"]==k for x in layers) for k in ("stock_geometry","historical_reservation","source_proposal","withdrawn_regression")
        }=={"stock_geometry":35,"historical_reservation":20,"source_proposal":9,"withdrawn_regression":4})
    check("all 17 historical bays not integrated",len([k for k in org if k.startswith("pool_") and org[k]["class"]=="historical_reservation"])==17)
    check("four stock vehicles not historical nor new",all(org[k]["class"]=="stock_geometry" for k in ("beach","family_01_car","family_03_car","bogiston_pickup")))
    check("p021 through p023 historical, no roster scan",all(org[f"bog_infill_0{i}"]["class"]=="historical_reservation" for i in range(1,4))
       and all("roster" not in v["path"] for v in p["records"].values()))
    check("all three exact pitched bridges seven constituent parts each",all(len(org["bridge_"+k]["parts"])==7 for k in ("valley","lower","shore")))
    for k in ("valley","lower","shore"):
        a=entry("bridge_"+k,"deck")
        check(k+" actual deck pitched, not flat",a["y"][1]-a["y"][0]>.44 and
            a["fidelity"]=="exact_projected_pitched_box_y_outer_envelope" and len(a["xz"])>=4)
        # A synthetic high/low reclamation rectangle above deck still overlaps land protection.
        x,z,xx,zz=bounds(a["xz"]);mid=((x+xx)*.5,(z+zz)*.5)
        s={"id":"synthetic_translation","shape":"polygon","xz":rect((mid[0]-.1,mid[1]-.1),(mid[0]+.1,mid[1]+.1)),
           "fidelity":"exact_upright_prism","y":(180,181)}
        w=measure(s,a)
        check(k+" altitude cannot bypass projected land",w["y_overlap_or_negative_gap_m"]<0 and w["exact_upright_prism_overlap_m3"] is None)
    clinic=hit("lr106_chikal_suman","bog_infill_02")
    old_goat=hit("retired_p023_overlap_goat_site","bog_infill_03")
    check("specific withdrawn clinic exact lobby/floor overlap 2.398336 m3",any(
       w["candidate_part"]=="clinic_box_21" and w["protected_part"]=="actual_floor" and w["exact_upright_prism_overlap_m3"]==2.398336 for w in clinic["witnesses"]))
    check("specific withdrawn goat pen intersects p023 pad 17.425 and footway 13.5 m2",{
       ("pad",17.425),("yard_footway",13.5)}<={(w["protected_part"],w["planar_area_m2"]) for w in old_goat["witnesses"] if w["candidate_part"]=="old_pen"})
    check("old service approach independently crosses 1.2 m p023 yard link",any(w["protected_part"]=="yard_link" for w in old_goat["witnesses"]) and
       abs(bounds(entry("bog_infill_03","yard_link")["xz"])[2]-bounds(entry("bog_infill_03","yard_link")["xz"])[0]-1.2)<1e-8)
    check("withdrawn proposals never added to current reservation pool",all(a["class"]!="withdrawn_regression" for q in results.values() for a in q["listed_contacts"]))
    for side,old,bay,new in [("east","old_east_north_shortcut","pool_bogiston_01","bog_home_p028"),
                             ("west","old_west_north_shortcut","pool_bogiston_04","bog_home_p029")]:
        check(side+" older shortcut intersects real rotated bay and separate +1 guard",{
          "rotated_bay","turn_guard_plus_1m"}<={w["protected_part"] for w in hit(old,bay)["witnesses"]})
        check(side+" accepted geometry remains clear of historical bays",all(r["class"]!="historical_reservation" for r in results[new]["listed_contacts"]))
        check(side+" only documented stock walking tie-in, not collision",len(results[new]["listed_contacts"])==1 and
           hit(new,"bogiston_loop")["contact_reading"]=="documented_source_tie_in_not_new_obstruction_still_held")
    for k in ("sar_home_p011","sar_home_p013","lr060_bog_family_03_goat_shelter"):
        check(k+" geometric no-listed-contact is not clearance",results[k]["state"]=="HOLD_NO_LISTED_CONTACT_NOT_OWNER_CLEARANCE" and scene_ok(k))
    s=hit("lr106_debland_school","chashmasor_loop")
    check("school source only retains exact tie-in, no parked bay contact",s["contact_reading"]=="documented_source_tie_in_not_new_obstruction_still_held" and
          len(results["lr106_debland_school"]["listed_contacts"])==1)
    school_parts=[entry("lr106_debland_school",i) for i in ("school_art_and_fixed_outer_bound","school_new_sloped_footstrip","school_existing_gravel_tie_in_00")]
    school_full={"id":"bad_unioned_school","shape":"polygon","xz":rect((min(bounds(v["xz"])[0] for v in school_parts),min(bounds(v["xz"])[1] for v in school_parts)),
      (max(bounds(v["xz"])[2] for v in school_parts),max(bounds(v["xz"])[3] for v in school_parts))),"fidelity":"synthetic_bad_union","y":None}
    bay=entry("pool_chashma_02","turn_guard_plus_1m")
    check("one merged school AABB false parking contact, genuine disjoint geometry clear",measure(school_full,bay) is not None and all(measure(v,bay) is None for v in school_parts))

    # Separate source-level reproduction of p021 rejection by the armed feeder.
    plot=raw["supplement"].decode(); travel=raw["travel"].decode(); rural=raw["rural_layout"].decode()
    c=nums(rx(plot,r'"id":"bog_infill_01".*?"center":Vector2\(([^()]*)\)')[1],2)
    check("actual p021 guard samples center and exact road setback predicate",
          "for x:float in [-4.65,0.0,4.65]" in plot and "for z:float in [PAVING_DEPTH,FRONT,0.0,BACK]" in plot
          and "road.x<road.z+1.2" in plot and c==(-279.,800.))
    require("static var _armed := false" in travel and "static func corridor_surface" in travel and
        "previous.x - previous.z <= added.x - added.z" in travel and "maxf(absf(z-c.y)-26.0,0.0)).length()-12.0" in rural,
        "exact optional road comparison or stock loop changed")
    c0=nums(rx(rural,r'"id":"bogiston".*?"center":Vector2\(([^()]*)\)')[1],2)
    loop=abs(math.hypot(c[0]-c0[0],max(abs(c[1]-c0[1])-26,0))-12)
    stock_best=(loop,3.)
    for _,w,pts in re.findall(r'\{"id":"([^"]+)".*?"width":([-+.\d]+),"points":\[(.*?)\]\}',rx(rural,r"^const BASE_ROADS := \[(.*?)\n\]")[1],re.S):
        xy=list(map(xz,vectors(pts)))
        best=min(pt_seg(c,a,b) for a,b in zip(xy,xy[1:]))
        if best<stock_best[0]: stock_best=(best,float(w))
    nodes=list(map(xz,vectors(rx(travel,r"^const BOG_SPUR := \[(.*?)\]")[1])))
    added=(pt_seg(c,*nodes),scalar(travel,"BOG_HALF_WIDTH"))
    fade=scalar(travel,"SOFT_EDGE_M")
    foot=entry("bog_infill_01","actual_floor")
    check("actual p021 floor bounds and geometry parcel part",bounds(foot["xz"])==(-283.055,795.43,-271.715,804.57))
    check("known p021 stock setback passes; armed source feeder independently refuses",stock_best==(15.,2.6) and added[0]<1e-9 and added[1]==2.6 and
       stock_best[0]>=stock_best[1]+fade and added[0]<added[1]+fade and
       stock_best[0]-stock_best[1]>added[0]-added[1] and hit("lr106_chikal_west","bog_infill_01")["contact_reading"]=="cross_cut_spatial_conflict_review_required")
    check("p022 stays separately reserved and lies outside optional west feeder",all(x["protected_id"]!="bog_infill_02" for x in results["lr106_chikal_west"]["listed_contacts"]))

    # Close-but-clear capsule inputs, exact tangency, crossing, transforms and syntax.
    part=entry("pool_bogiston_03","rotated_bay")
    x0,z0,x1,z1=bounds(part["xz"])
    bad={"id":"outside_rotated_body","shape":"polygon","xz":rect((x0+.01,z0+.01),(x0+.09,z0+.09)),"y":None,"fidelity":"synthetic"}
    check("non-cardinal #38 OBB not substituted by bounding box",measure(bad,part) is None and
          measure(bad,entry("pool_bogiston_03","turn_guard_plus_1m")) is not None)
    box={"id":"w","shape":"polygon","xz":rect((0.,0.),(1.,1.)),"y":None,"fidelity":"test"}
    def capsule(x0,y0,x1,y1,r=.25): return {"id":"cap","shape":"capsule","xz":((x0,y0),(x1,y1)),"radius":r,"y":None,"fidelity":"test"}
    check("horizontal capsule endpoints clear yet segment intersects",measure(box,capsule(-3,.5,4,.5)) is not None)
    check("diagonal capsule AABB broadphase alone never implies contact",measure(box,capsule(-2,.5,.5,3,.12)) is None)
    check("capsule exact tangency included",measure(box,capsule(-1,1.25,2,1.25))["relation"]=="closed_xz_contact_or_overlap")
    check("rounding halo holds sub-mm near miss",measure(box,capsule(-1,1.25+POSITION_EPS*.5,2,1.25+POSITION_EPS*.5))["relation"]=="within_source_rounding_guard")
    check("proved separation larger than rounding halo",measure(box,capsule(-1,1.25+POSITION_EPS*2,2,1.25+POSITION_EPS*2)) is None)
    check("two crossing swept segments contact",measure(capsule(-2,0,2,0),capsule(0,-2,0,2)) is not None)
    check("two disjoint parallel swept segments separate",measure(capsule(-2,0,2,0),capsule(-2,.6,2,.6)) is None)
    check("rectangle face-contact holds even at zero overlap volume",measure(box,{**box,"xz":rect((1.,0.),(2.,1.))})["planar_area_m2"]==0)
    check("actual yaw projection matches right-handed Godot XZ convention",bounds(obb((-1,-2),(1,2),(-279,800),-math.pi/2))==(-281,799,-277,801))

    base={"schema":PROBE_SCHEMA,"owner_cut":ids["owner_cut"],"stock_commit":ids["stock_commit"],"inventory_sha256":ids["inventory_sha256"],
      "probe_id":"probe_geometry","parts":[{"id":"bulk","shape":"local_aabb","origin_xyz":[-279,75,800],"yaw_degrees":23.0,
      "minimum_local_xyz":[-.6,-1,-.65],"maximum_local_xyz":[.6,1,.65]}]}
    def parse(row): return parse_probe(canonical(row),p["owner_cut"],p["stock_commit"],ids["inventory_sha256"],layers)
    ext=report(parse(base),layers)
    check("user-looking equivalent high box is held, no claim",not ext["may_place"] and any(
      q["protected_id"]=="bog_infill_01" and q["witnesses"][0]["y_overlap_or_negative_gap_m"]<0 for q in ext["listed_contacts"]))
    pr=base["parts"][0]
    for index,(key,val) in enumerate((("owner_cut","0"*40),("stock_commit","0"*40),("inventory_sha256","0"*64),
       ("schema","old"),("probe_id","bog_infill_01"),("probe_id","Probe_geometry"),("probe_id","probe_../undo"),
       ("scope","may_override"),("parts",[]),("parts",[pr,pr]),("parts",[pr]*33),("may_place",True))):
        rejects("fail-closed packet "+str(index)+" "+key+" "+str(val)[:23],lambda key=key,val=val: parse({**base,key:val}))
    for key,val in (("yaw_degrees",True),("yaw_degrees",181),("origin_xyz",[True,75,800]),("origin_xyz",[1e200,75,800]),
       ("origin_xyz",[0,500,0]),("minimum_local_xyz",[0,1,0]),("maximum_local_xyz",[0,-1,0]),
       ("origin_xyz",[-900,75,800]),("shape","unbounded"),("replace_existing",True),("id","../../main")):
        rejects("fail-closed positional "+key+" "+str(val),lambda key=key,val=val:parse({**base,"parts":[{**pr,key:val}]}))
    for label,points in (("selfcross",[[0,110],[2,112],[0,112],[2,110]]),
       ("duplicate",[[0,110],[2,110],[2,112],[0,110]]),("concave",[[0,110],[2,110],[1,111],[2,112],[0,112]]),
       ("degenerate",[[0,110],[1,111],[2,112]])):
        r={"id":"parcel","shape":"convex_xz","points_xz":points,"y_min_max":[5.,7.]}
        rejects("strict convex polygon: "+label,lambda r=r:parse({**base,"parts":[r]}))
    q={"id":"parcel","shape":"convex_xz","points_xz":[[43,110],[45,110],[45,112],[43,112]],"y_min_max":[5.,7.]}
    check("ordinary symmetric round-trip CW polygon is accepted for analysis only",report(parse({**base,"parts":[q]}),layers)==
          report(parse({**base,"parts":[{**q,"points_xz":list(reversed(q["points_xz"]))}]}),layers))
    r={"id":"walk","shape":"capsule_xz","segment_xz":[[-40,400],[-41,400]],"radius":.25,"y_min_max":[5.,7.]}
    check("well-formed outside review windows stays held",report(parse({**base,"parts":[r]}),layers)["state"]=="HOLD_OUTSIDE_REVIEWED_ALLOCATION_DOMAIN")
    for label,delta in (("zero radius",{"radius":0.}),("unbounded radius",{"radius":1000.}),
                        ("coincident points",{"segment_xz":[[-40,400],[-40,400]]})):
        rejects("capsule "+label,lambda delta=delta:parse({**base,"parts":[{**r,**delta}]}))
    for label,b in (("duplicate raw JSON keys",b'{"schema":"x","schema":"y"}'),
       ("nonfinite nan",b'{"a":NaN}'),("positive infinity",b'{"a":Infinity}'),("unsupported UTF8",b"\xff"),("overlong recursive JSON",b"["*1900+b"]"*1900)):
        rejects(label,lambda b=b:parse_probe(b,p["owner_cut"],p["stock_commit"],ids["inventory_sha256"],layers))

    # Actual CLI refusals, with only explicitly disposable data. All source inputs read without changes.
    cmd=[sys.executable,"-IB",str(Path(__file__).absolute().with_name("spatial_guard.py")),
         "--stock-git",str(args.stock_git),"--shared",str(args.shared)]
    def cli(*tail):
        return subprocess.run(cmd+list(map(str,tail)),capture_output=True,timeout=15,check=False)
    with tempfile.TemporaryDirectory(prefix="orom-lr106-spatial-controls-") as work:
        wd=Path(work)
        f=wd/"probe.json"; f.write_bytes(canonical(base)); link=wd/"linked.json"; link.symlink_to(f)
        ancestor=wd/"external"; ancestor.symlink_to(wd,target_is_directory=True)
        fresh=cli("probe",f)
        check("real CLI well-formed holding code, never success admission",fresh.returncode==3 and not json.loads(fresh.stdout)["may_place"])
        for label,path in (("symlink probe",link),("symlink probe ancestor",ancestor/"probe.json"),("missing probe",wd/"missing.json")):
            r=cli("probe",path)
            check(label+" fails closed without success JSON",r.returncode==2 and not r.stdout and b"SPATIAL_HOLD_INVALID" in r.stderr)
        f.write_bytes(canonical({**base,"inventory_sha256":"0"*64}))
        r=cli("probe",f)
        check("stale physical probe refused without success JSON",r.returncode==2 and not r.stdout and b"stale" in r.stderr)
        for rec in ("bog_infill_01","pool_bogiston_04","bridge_lower","all","Bog_infill_01"):
            a=cli("known",rec)
            check("no self-exemption for existing/unknown "+rec,a.returncode==2 and not a.stdout)
        a=cli("known","lr106_chikal_suman")
        check("same withdrawn exact clinic available only for regression replay",a.returncode==3 and not json.loads(a.stdout)["report"]["may_reserve"])
        bad=wd/"not-pins.json";bad.write_bytes(b"{\n}")
        rejects("altered immutable pin file",lambda:load_sources(args.stock_git,args.shared,bad),"pin file drift")
        wrong=wd/"fake-shared"; first=p["records"]["chekal_geo"]["path"]
        leaf=wrong/first;leaf.parent.mkdir(parents=True)
        same_size=b"x"+raw["chekal_geo"][1:]
        check("source tamper control preserves byte count",len(same_size)==len(raw["chekal_geo"]))
        leaf.write_bytes(same_size)
        rejects("same-length forged exact source preimage rejected",lambda:load_sources(args.stock_git,wrong),"pin mismatch: chekal_geo")
        leaf.unlink(); leaf.symlink_to(args.shared/first)
        rejects("physical source leaf symlink rejected even to exact content",lambda:load_sources(args.stock_git,wrong))
        fake_git=wd/"fake-bare"; (fake_git/"objects"/"info").mkdir(parents=True)
        (fake_git/"objects"/"info"/"alternates").write_bytes(b"unused\n")
        rejects("different local object database cannot introduce alternates",lambda:load_sources(fake_git,args.shared),"alternates not allowed")
        rejects("unsafe basename strips no path components",lambda:read_child(wd,"../"+f.name,65536),"unsafe input path")
        rejects("bounded plain file requirement",lambda:read_child(wd,f.name,3),"bounded")
        a=cli("--help")
        check("CLI exposes no arm/pass grant capability",a.returncode==0 and b"--activate" not in a.stdout and b"--place" not in a.stdout)
    check("source packet provenance unchanged after actual CLI controls",load_sources(args.stock_git,args.shared)[0]==p)

    data={"schema":"orom.lr106.spatial-guard-replay/1",**ids,"results":"VERIFIED_SOURCE_ONLY_HOLDS",
      "exact_input_sources":len(p["records"]),"layer_counts":{k:sum(r["class"]==k for r in layers) for k in sorted({r["class"] for r in layers})},
      "total_geometry_parts":sum(len(r["parts"]) for r in layers),"controls":len(verified),"checks":verified,
      "p021_original_floor_bounds_xz":[-283.055,795.43,-271.715,804.57],
      "p021_guard_actual_source_center_xz":c,"p021_stock_road_distance_width_m":stock_best,"p021_armed_optional_road_distance_width_m":[round(added[0],9),added[1]],
      "withdrawn_p022_clinic_slab_overlap_m3":2.398336,"withdrawn_p023_old_goat_pad_footway_overlap_m2":[17.425,13.5],
      "candidate_comparisons":{k:{"state":r["state"],"held_against":[(a["protected_id"],a["contact_reading"]) for a in r["listed_contacts"]]}
         for k,r in results.items() if r["classification"] in ("source_proposal","withdrawn_regression")},
      "world_or_engine_started":False,"current_placement_granted":False,"repository_written":False,"private_profile_read":False}
    sys.stdout.buffer.write(canonical(data))

if __name__=="__main__":main()
