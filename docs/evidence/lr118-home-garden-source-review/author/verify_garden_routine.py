#!/usr/bin/env python3
"""Exact detached Bogiston home garden work/leave/cover source replay."""
from collections import Counter
from hashlib import sha1,sha256
from itertools import product
import json
from math import dist
from pathlib import Path
import re
import subprocess
import sys

HERE=Path(__file__).resolve().parent
S=HERE.parent
sys.path.insert(0,str(HERE))
import garden_routine as G

TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER="581417ae9a2ee74cf9ee2a1ce651c755d609f1cd"
OWNER_BLOB="07055a69bb9c6cb1a373de87093db454b3e4b159"
J2_ACK="98699d0f50f181c8180e4357a6b0b254af33b0be"
ROSTER_HEAD="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
ROSTER_SHA="5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"
PROPERTY_BLOB="4ea0a7066200d7a6177a68bae5452ff4f38e3ebe"
PROPERTY_SHA="d3a11f3432cdccb264792b711feea256a6a91410eaf3f84e284a8b335a8d3087"
STOCK_AREA=S/"orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project/game"
GIT=S/"orom-lr102-inventory-peer/work/orom.bare"
ROSTER=S/"orom-lr106-housing-chekal/inputs/roster.v1.json"
HISTORY=S/"orom-sc001-intake.UIJxcjCV/inputs"
JOIN=S/"orom-sc001-j2-livestock-join"
LIV=S/"orom-lr106-livestock-v2.1"
LIV_PEER=S/"orom-lr106-livestock-v2.1-peer"
LIV_MAN="e6593dbb357aca9cd6a8f8cc46b5906c104cafcd7dbca980efb5508b25470bba"
LIV_PEER_SHA="862b0b31911e84e83c3ba21cf2beae001ebbaa5bc1c75d032b92de51bc72bac4"
LIV_HANDOFF="271f799df7d3669dbd908fdf8aca4b78f60c6efa12f834e1ccd2a69c06fbc292"
PINS={
 "rural_layout.gd":("9365c7a890a4db64a0b497e1300f4cdf64c15c48","f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9"),
 "rural_life.gd":("cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5","db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea"),
 "rural_anchors.gd":("a5edddadcb965966cfd486ade0e2e18bea0a62e7","d023c20e887d8d03b3bd4af8313215f4a0ef7c2c0b299d6152921b8ba0541e08"),
 "rural_profiles.gd":("8b47994b494d00da86306b1e89550546bb50d8bc","e70f8d558968cde63727e885c5276b914553271f35dc08fdde4c4b195d47715d"),
 "rural_goat.gd":("fe0f38d68ed35616e1e2f28e7685a5b071ea4573","875c9f1adce764b330532e4a72ab15b4315d6b8b8be387fe672b67b809931dc6"),
 "rural_fauna.gd":("f65cdb235947ca6cf3c3a257a9d02f3243327ac5","8852b4b014bec10daf17fcc78d9d83dba10bcadc8e50d52a30eeb7d6d8596416"),
 "settlement.gd":("003078c16e148d8c7c7b2734e6f79cf93f2d4276","faeb661ac85296ef1e3f7035eb840c26ceb6009da3b09bfffae92ce59e6c5f03"),
 "village_resident.gd":("df9c3d2bebd9e60fc8cb4273642ce2071212b388","7f590b8543f5aba6aa58806689126044f4314bc4193b9790aab827937e65d55b"),
}
SOURCE=[]
DIRECT=[]
STATES=Counter()


def need(ok,label):
    if not ok: raise ValueError(label)


def mark(tab,label,ok):
    need(ok and label not in tab,label)
    tab.append(label)


def blob(b):
    return sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()


def exact(p,h,oid=None):
    need(p.is_file() and p.resolve()==p,"missing direct input "+str(p))
    b=p.read_bytes()
    need(sha256(b).hexdigest()==h and (oid is None or blob(b)==oid),"mismatched input "+str(p))
    return b


def git(*args, status=0):
    env={"PATH":"/usr/bin:/bin","LANG":"C","GIT_CONFIG_GLOBAL":"/dev/null","GIT_CONFIG_NOSYSTEM":"1",
         "GIT_CONFIG_COUNT":"1","GIT_CONFIG_KEY_0":"protocol.allow","GIT_CONFIG_VALUE_0":"never",
         "GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    p=subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir",str(GIT),*args],capture_output=True,env=env,timeout=12)
    need(p.returncode==status,"exact local git read "+str(args))
    return p.stdout


def vec(s,pattern):
    m=re.search(pattern,s)
    if m is None: raise ValueError("missing literal "+pattern)
    return tuple(map(float,m.groups()))


def audit():
    def check(label,ok): mark(SOURCE,label,ok)
    check("Exact stock #90 tree",G.STOCK=="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1" and
          git("rev-parse",G.STOCK+"^{tree}").decode().strip()==TREE)
    data={}
    for n,(oid,h) in PINS.items():
        b=exact(STOCK_AREA/n,h,oid)
        check("Exact stock local raw bytes+Git blob "+n,
              b==git("cat-file","blob",G.STOCK+":game/"+n) and
              git("ls-tree",G.STOCK,"--","game/"+n).decode().strip()==f"100644 blob {oid}\tgame/{n}")
        data[n]=b.decode()
    check("Stock crop/farm/pasture role names not runtime task bindings",
          not git("grep","-inE","-e","orchard_work|farm_work|caretaker",G.STOCK,"--","game",status=1))
    layout=data["rural_layout.gd"];anchors=data["rural_anchors.gd"];lp=data["rural_life.gd"];stock_profiles=data["rural_profiles.gd"]
    locations=dict(re.findall(r'\{"id":"(orchard|farm|meadow)","name":"[^"]+","position":Vector3\(([-\d,]+)\),"kind":"(?:orchard|farm|pasture)"\}',layout))
    points={k:tuple(map(float,p.split(","))) for k,p in locations.items()}
    check("Three existing #90 point markers not three owned fields or work assignments",
          points==dict(G.FAR_LANDMARKS) and len(points)==3 and
          'if Vector2(x+380,z-718).length()<100.0: return &"orchard"' in layout and
          'if x>250 and z>1250 and z<1510: return &"pasture"' in layout)
    raw=exact(ROSTER,ROSTER_SHA,G.ROSTER_BLOB)
    sc=exact(HISTORY/"current.json",ROSTER_SHA,G.ROSTER_BLOB)
    lock=json.loads(exact(S/"orom-lr106-resident-routine-v2/handoff/source-lock.json",
        "3415457038a965e16121a379963d6c13b258f45acee0315d50333dca898de19d"))
    d=lock["related_source_inputs"]["roster"]
    check("Immutable authoritative historical role roster also anchored independently by SC001 and frozen prior routine",
          raw==sc and d["public_commit"]==ROSTER_HEAD and d["git_blob"]==G.ROSTER_BLOB and d["sha256"]==ROSTER_SHA)
    roster=json.loads(raw)
    family=roster["households"]
    members=[(h,p) for h in family for p in h["members"]]
    labels=[(h,p) for h,p in members if p["day_role"] in ("orchard_work","gardening")]
    local=[(h,p) for h,p in labels if h["site_id"]=="bogiston"]
    role_c=Counter((h["site_id"],p["day_role"]) for h,p in labels)
    role_by_village={k:{a:role_c[(k,a)] for a in ("gardening","orchard_work")} for k in ("bogiston","chashmasor","sarband")}
    check("Exact roster population and role counts, one elder label not promoted and no child grower",
          len(family)==40 and len(members)==159 and len([h for h in family if h["site_id"]==G.SITE])==13 and
          len([p for h,p in members if h["site_id"]==G.SITE])==51 and len(labels)==20 and len(local)==12 and
          role_by_village=={"bogiston":{"gardening":5,"orchard_work":7},"chashmasor":{"gardening":3,"orchard_work":2},
                           "sarband":{"gardening":2,"orchard_work":1}} and
          Counter(p["life_stage"] for _,p in labels)=={"adult":19,"elder":1} and
          Counter(p["life_stage"] for _,p in local)=={"adult":11,"elder":1})
    profiles={}
    for line in stock_profiles.splitlines():
        if '"job":' in line:
            v=dict(re.findall(r'"([^"]+)":"([^"]*)"',line))
            v["model"]=int(re.search(r'"model":([0-9]+)',line).group(1))
            profiles[v["id"]]=v
    stock_roles=Counter((p["site"],p["job"]) for p in profiles.values())
    legit={p["id"] for h,p in local if p["id"] in profiles}
    old_home={p["id"] for h,p in local if h["home_binding"].get("home_id","").startswith("bog_infill_")}
    no_home={p["id"] for h,p in local if h["home_binding"]["state"]=="awaiting_placement"}
    check("Exact stock 12 rural adults; local garden/household labels in two old #90 homes only",
          len(profiles)==12 and stock_roles[("bogiston","garden")]==2 and stock_roles[("bogiston","household")]==2 and
          stock_roles[("chashmasor","garden")]==2 and stock_roles[("chashmasor","household")]==2 and
          legit=={"bog_said","bog_zebo","bog_aziz","bog_madina"} and len(old_home)==len(no_home)==4 and
          len(legit|old_home|no_home)==len(local)==12)
    for k,g in G.GROWERS.items():
        h,p=next((h,p) for h,p in local if p["id"]==k)
        stock=profiles[k]
        check("Exact selected role, existing home and roster-reference differences for "+k,
              stock["home"]==G.HOME and stock["family"]==G.FAMILY and stock["site"]==G.SITE and
              stock["model"]==g.model and stock["job"]==g.role_stock and p["legacy_profile"]["job"]==stock["job"] and
              p["age_years"]==g.age and p["day_role"]==g.role_roster_label and p["routine"]==g.generic_roster_template and
              h["home_binding"]=={"state":"existing_home","home_id":G.HOME} and h["id"]==G.FAMILY and
              g.work_goal==(G.GARDEN_A if g.model%2==0 else G.GARDEN_B) and
              g.cover_goal==(G.SOFA_A if g.model%2==0 else G.SOFA_B))
    check("Template work 07:30–16:15 and garden 08:10–15:00 historic generic, not the runtime windows",
          roster["routine_templates"]["paid_early"][2:4]==[[450,"work","workplace"],[975,"visit","community"]] and
          roster["routine_templates"]["garden"][2:4]==[[490,"garden","home_yard"],[900,"visit","community"]])
    check("Exact current source garden half-open window, eligibility, safety priority and home-local goals",
          '((hour>=8.1 and hour<11.8) or (hour>=14.0 and hour<16.0))' in lp and
          'if value.job=="garden" or float(value.wander)>.35:return "garden"' in lp and
          'if activity=="garden":return data.goals[str(value.home)+("_garden" if int(profile_by_id[value.id].model)%2==0 else "_garden_b")]' in lp and
          lp.index('if _shelter():return "shelter"')<lp.index('float(value.wander)>.35:return "garden"') and
          'func _shelter() -> bool:return rain>.08 or wind>.73 or fog>.55' in lp and
          G.OPEN_WINDOWS==((486,708),(840,960)))
    check("Existing after-arrival stock pantry logic kept separate; source garden goal does not prove current work",
          'elif value.activity=="garden" and int(family.harvest_today)<6:' in lp and
          'if bool(value.get("trip_active",false)) or not bool(value.arrived):return' in lp and
          'route.is_empty() and close and (seated if has_seat else true)' in data["village_resident.gd"] and
          'global_position.distance_to(destination) < (0.06 if has_seat else 0.48)' in data["village_resident.gd"] and
          'func _garden(' in data["settlement.gd"])
    # Independently read original local transform/polygon labels and resolve only our 8 own-house anchors.
    home=vec(layout,r'"id":"bog_home_02","name":"[^"]+","center":Vector2\(([-\d.]+),([-\d.]+)\)')
    village=vec(layout,r'"id":"bogiston","name":"[^"]+","center":Vector2\(([-\d.]+),[-\d.]+\),"level":([-\d.]+)')
    check("Home anchor east of authored centre selects exact positive-yaw branch",
          home==(-221.,776.) and village==(-250.,34.) and home[0]>village[0] and
          'Basis(Vector3.UP,-PI/2 if center.x<site.center.x else PI/2)' in anchors)
    house=anchors.split("var transform:=frame(site,site.community)",1)[0]
    coords={}
    for tag,prefix in (("yard",r'"yard":transform\*'),("garden",r'var garden:=transform\*'),
                       ("garden_b",r'id\+"_garden_b",transform\*'),("entry",r'\["entry",'),("hall",r'\["hall",'),
                       ("sofa_hall",r'\["sofa_hall",'),("sofa_a",r'\["sofa_a",'),("sofa_b",r'\["sofa_b",')):
        x,y,z=vec(house,prefix+r'Vector3\(([-\d.]+),([-\d.]+),([-\d.]+)\)')
        coords[G.HOME+"_"+tag]=(home[0]+z,village[1]+y,home[1]-x)
    check("Eight exact independently transformed home/garden/door points",
          set(coords)==set(G.POINTS) and all(dist(v,G.POINTS[k])<1e-9 for k,v in coords.items()))
    check("Unchanged source plot edges and covered own-seat preferred path; no new door or route",
          '["yard","entry"],["entry","hall"]' in house and '["hall","sofa_hall"]' in house and
          '["sofa_a",Vector3(.38,.02,-1.03),true,"sofa_hall"]' in house and
          '["sofa_b",Vector3(1.62,.02,-1.03),true,"sofa_hall"]' in house and
          '_link(result,id+"_garden",outdoor)' in house and '_link(result,id+"_garden_b",outdoor)' in house and
          'if activity in ["night_rest","shelter","home_rest","family_time","meal"]:' in lp and
          '["sofa_a","sofa_b"]' in lp and 'return data.goals[str(value.home)+"_yard"].duplicate()' in lp)
    measured={}
    for g in G.GROWERS.values():
        inside=G.YARD_TO_COVER[g.cover_goal]
        measured[g.identity]={"yard_to_garden":round(dist(coords[G.YARD],coords[g.work_goal]),8),
                 "garden_to_own_cover_via_existing_door":round(sum(dist(coords[a],coords[b]) for a,b in
                     zip((g.work_goal,)+inside,inside)),8),"source_segment_only":True}
    props=json.loads(exact(HISTORY/"property.json",PROPERTY_SHA,PROPERTY_BLOB))
    join=exact(JOIN/"tools/standard_chat/check_livestock_caretaker_join.py",
               "50e842351c2f2b955647d96e148f4ed1c21ef015167367626920ab448d5880cd").decode()
    exact(JOIN/"tests/standard_chat/test_livestock_caretaker_join.py",
          "6daf64cbdfd5c335ee58f5b922f90af8f1703390b42190b209da55c4e9b5789f")
    prop=next(x for x in props["households"] if x["household_id"]==G.FAMILY)
    check("SC001 held property 40 unmapped land rows, 48 planned animals in 12 homes, no ownership/rights",
          len(props["households"])==40 and all(h["land"]=={"parcel_ids":[],"state":"unmapped_no_rights_claim"} for h in props["households"]) and
          props["stats"]["planned_livestock_animals"]==48 and props["stats"]["candidate_livestock_households"]==12 and
          props["stats"]["verified_land_parcels"]==props["stats"]["verified_lr060_owned_animals"]==0 and
          not props["promotion"]["ready"] and prop["livestock"]["state"]=="proposed_side_review_only" and
          not prop["livestock"]["verified_ownership_ids"] and
          'PROPERTY_BLOB = "'+PROPERTY_BLOB+'"' in join and 'CANDIDATE_BLOB = "'+G.ROSTER_BLOB+'"' in join and
          '"permit_property_repin": False, "permit_native_placement": False' in join)
    l=json.loads(exact(LIV/"freeze-manifest.json",LIV_MAN))
    k=json.loads(exact(LIV/"site-handoff.NON_RUNNABLE.json",LIV_HANDOFF))
    ib=json.loads(exact(LIV_PEER/"independent-livestock-v21.json",LIV_PEER_SHA))
    check("Separate held LR106 dry goat owner, house and route exact, not applied into own-lot garden",
          l["entries"]["site-handoff.NON_RUNNABLE.json"]["sha256"]==LIV_HANDOFF and
          ib["candidate_manifest_sha256"]==LIV_MAN and ib["native_herd_or_enclosure_count"]==0 and
          k["owner_household"]=="bog_family_03" and k["home"]=="bog_home_03" and k["caretaker"]=="bog_aziz" and
          k["home"]!=G.HOME and not k["may_mount"] and k["actually_live_owned_animals"]==0 and
          not k["actual_any_save_write"] and k["blocked_cross_cut"]["holds_joint_mount"] and
          not any(k["required_native_receipts"].values()) and
          not G.ACTUAL_NEW_FIELD_ASSIGNMENTS and not G.ACTUAL_ANIMAL_CARE_OR_ROUTE_ASSIGNMENTS)
    return {"stock_tree":TREE,"historical_roster_commit":ROSTER_HEAD,"historical_role_counts":role_by_village,
            "global_roles_by_age_label":{"adult":19,"elder":1,"minor":0},"Bogiston_12_role_labels_by_status":
            {"actual_stock_ADULT_body_home_and_garden_eligible_label":len(legit),
             "historical_infill_not_stock":len(old_home),"placement_open":len(no_home)},
            "stock_garden_adults_in_this_scope":tuple(G.GROWERS),"new_farm_or_pasture_assignments":0,
            "world_far_landmark_labels_only":points,"source_own_support_graph":coords,"local_source_lengths_m":measured,
            "separate_property_sc001_sha256":PROPERTY_SHA,"separate_goat_manifest_sha256":LIV_MAN,
            "separate_goat_peer_sha256":LIV_PEER_SHA,"current_real_hold":True}


STAMP=G.Stamp(G.STOCK,G.ROSTER_BLOB,G.ANCHORS_BLOB,G.SCOPE,G.SITE,G.HOME,31,262,6)
DRY=G.Weather(0.,.24,.10,False,"dry")
CLEAN="no_higher_priority_reported"
A="bog_said"
B="bog_zebo"


def actor(k=A,state="idle",priority=CLEAN,wander=.7):
    g=G.GROWERS[k]
    return G.Actor(k,G.SITE,G.FAMILY,G.HOME,g.age,g.role_stock,state,priority,wander)


def position(k=A,loc="yard",arrived=True,seated=None,previous=True):
    g=G.GROWERS[k]
    n={"yard":G.YARD,"garden":g.work_goal,"cover":g.cover_goal}[loc]
    return G.Access(n,G.POINTS[n],arrived,loc=="cover" if seated is None else seated,previous,"fixture_supported",
                    (), "fixture_clear","same_home_witnessed_open","free_or_same_actor")


def expected_path(k,loc,mode):
    g=G.GROWERS[k]
    cover=(G.YARD,G.ENTRY,G.HALL,G.SOFA_HALL,g.cover_goal)
    if mode=="cover":
        return (g.work_goal,)+cover if loc=="garden" else cover
    if mode=="return":
        return (g.work_goal,G.YARD)
    if mode=="resume":
        return (g.cover_goal,G.SOFA_HALL,G.HALL,G.ENTRY,G.YARD,g.work_goal)
    if mode=="start":
        return (G.YARD,g.work_goal)
    return ()


def observation(k=A,loc="yard",minute=599,wx=DRY,closure="none_reported",state="idle",pri=CLEAN,
                wander=.7,proof="start",**changes):
    here=position(k,loc)._replace(segment_ids=expected_path(k,loc,proof))
    return G.Observation(STAMP,actor(k,state,pri,wander),minute,closure,wx,here)._replace(**changes)


def assert_out(label,x,y,kind,goal=None,path=(),q="household_garden",record=True):
    r=G.choose(q,x,y)
    ok=type(r) is G.Result and r.world_status==G.HOLD and r.actual_effects==() and \
       r.state==kind and r.source_goal==goal and r.source_anchor_ids==path
    if record:mark(DIRECT,label,ok)
    else:need(ok,label+" got "+str(r))
    STATES[r.state]+=1


def positives():
    for k in (A,B):
        g=G.GROWERS[k]
        cases=(
            ("ready_yard",observation(k),"start_own_garden_reference",g.work_goal,expected_path(k,"yard","start")),
            ("existing_garden_target_only",observation(k,"garden"),"start_at_current_own_garden_reference",g.work_goal,()),
            ("reported_existing_task",observation(k,"garden",state="garden"),"retain_reported_own_garden_reference",g.work_goal,()),
            ("closing_from_plot",observation(k,"garden",minute=708,proof="return",state="garden"),
             "leave_garden_to_own_yard_reference",G.YARD,expected_path(k,"garden","return")),
            ("voluntary_pause_from_plot",observation(k,"garden",closure="pause_reported",proof="return"),
             "leave_garden_to_own_yard_reference",G.YARD,expected_path(k,"garden","return")),
            ("already_yard_afterhours",observation(k,"yard",minute=708),"outside_garden_window_or_paused",None,()),
            ("rain_with_private_door_fixture",observation(k,"garden",wx=DRY._replace(rain=.081),proof="cover",state="garden"),
             "own_cover_reference_no_chores",g.cover_goal,expected_path(k,"garden","cover")),
            ("rain_witnessed_from_yard",observation(k,"yard",wx=DRY._replace(wind=.731),proof="cover"),
             "own_cover_reference_no_chores",g.cover_goal,expected_path(k,"yard","cover")),
            ("already_under_own_cover",observation(k,"cover",wx=DRY._replace(approaching=True),state="shelter"),
             "stay_at_own_covered_reference",g.cover_goal,()),
            ("after_weather_no_automatic_release",observation(k,"cover",proof="resume",state="shelter"),
             "hold_shelter_not_released_in_fixture",None,()),
            ("explicit_ready_return_from_own_cover",observation(k,"cover",proof="resume"),
             "resume_own_garden_reference",g.work_goal,expected_path(k,"cover","resume")),
        )
        for label,o,want,goal,path in cases:
            assert_out(k+" "+label,o,o,want,goal,path)
    for m,on in ((485,False),(486,True),(707,True),(708,False),(839,False),(840,True),(959,True),(960,False)):
        o=observation(minute=m)
        assert_out("Exact original window boundary "+str(m),o,o,
                   "start_own_garden_reference" if on else "outside_garden_window_or_paused",G.GARDEN_A if on else None,
                   expected_path(A,"yard","start") if on else ())
    for queue,qgoal in (("orchard","landmark_without_mapped_worker_plot_or_route"),
                        ("farm","landmark_without_mapped_worker_plot_or_route"),
                        ("meadow","pasture_landmark_without_household_access_or_rights"),
                        ("livestock","separate_historical_livestock_caretaker_proposals_held")):
        assert_out("Same garden actor and marked site cannot confer extra field role "+queue,case:=observation(),case,qgoal,q=queue)
    for k in ("crop_growth","animal_grazing","market","school","town","J3","",None,True):
        assert_out("Unrecognized scope "+str(k),case,case,"unknown_or_outside_task",q=k)


def edge_cases():
    base=observation()
    cases=[]
    def push(label,x,status):
        cases.append((label,x,status,None,()))
    for n,v in (("identity","bog_aziz"),("identity","p021_n01"),("identity","bog_rustam"),
                ("identity","bog_family_02_n01"),("home","bog_home_03"),("household","bog_family_03"),
                ("site","chashmasor"),("age",17),("age",45),("age",True),("role","orchard_work"),
                ("role","household"),("role","field_worker"),("wander",None),("wander",1.001)):
        push("unqualified actor "+n+" "+str(v),base._replace(actor=base.actor._replace(**{n:v})),"invalid_detached_fixture")
    for field,v in (("build","other"),("roster_blob","other"),("anchors_blob","old"),
                    ("scope","live"),("site","chashmasor"),("home","bog_home_03"),("epoch",0),("frame",False),("day",100000)):
        push("unbound scope "+field,base._replace(stamp=STAMP._replace(**{field:v})),"invalid_detached_fixture")
    for m in (-1,1440,True,485.):
        push("bad game time "+str(m),base._replace(minute=m),"invalid_detached_fixture")
    for f,v in (("rain",-1),("wind",True),("fog",float("nan")),("approaching",1),("surface","Mud")):
        push("invalid weather "+f,base._replace(weather=DRY._replace(**{f:v})),"invalid_detached_fixture")
    for f,v in (
       ("anchor","bog_home_03_yard"),("anchor","orchard"),("anchor","meadow"),("anchor","bog_infill_01"),
       ("foot",(-230.,34.02,float("inf"))),("foot",[-230.,34.02,779.6]),("arrived",1),
       ("prior_route_empty",None),("ground_claim","real_firm"),("segment_ids",[G.YARD,G.GARDEN_A]),
       ("segment_ids",(G.YARD,G.GARDEN_A)*4),("segment_ids",("farm",)),("segment_claim","native"),
       ("door_claim","borrowed_neighbour"),("cover_claim",True)):
        push("bad fixture access "+f+" "+str(v),base._replace(access=base.access._replace(**{f:v})),"invalid_detached_fixture")
    for tag,ed in (
        ("no_arrival",dict(arrived=False)),("still_has_old_route",dict(prior_route_empty=False)),
        ("footing_unknown",dict(ground_claim="unknown")),("footing_blocked",dict(ground_claim="blocked")),
        ("seated_wrong_kind",dict(seated=True)),("separate_garden_role",dict(anchor=G.GARDEN_B,foot=G.POINTS[G.GARDEN_B])),
        ("wrong_household_sofa",dict(anchor=G.SOFA_B,foot=G.POINTS[G.SOFA_B],seated=True)),
        ("wrong_own_route_node_only",dict(anchor=G.ENTRY,foot=G.POINTS[G.ENTRY])),
        ("too_far",dict(foot=(-230.,34.02,780.081))),("vertical_distance",dict(foot=(-230.,34.51,779.6)))):
        push("unsupported current pose "+tag,base._replace(access=base.access._replace(**ed)),
             "hold_current_actor_pose_or_local_owner")
    for tag,ed in (("reverse",dict(segment_ids=(G.GARDEN_A,G.YARD))),("wrong_resident_goal",dict(segment_ids=(G.YARD,G.GARDEN_B))),
          ("origin_only",dict(segment_ids=(G.YARD,))),("blocked",dict(segment_claim="blocked")),
          ("unknown",dict(segment_claim="unknown"))):
        push("garden route unavailable "+tag,base._replace(access=base.access._replace(**ed)),"hold_segment_not_bound_or_blocked")
    for pr in ("conversation","flee","yield","night_rest","meal","home_rest","family_time","shop","work","delivery"):
        push("ordinary priority preserved "+pr,base._replace(actor=base.actor._replace(sampled_activity=pr)),
             "preserve_reported_ordinary_priority")
    push("busy signal",base._replace(actor=base.actor._replace(prior_claim="busy")),"preserve_reported_ordinary_priority")
    push("unknown priority",base._replace(actor=base.actor._replace(prior_claim="unknown")),"hold_unknown_resident_priority")
    push("unknown activity",base._replace(actor=base.actor._replace(sampled_activity="unknown")),"hold_unknown_resident_priority")
    push("garden activity not proven by different target",base._replace(actor=base.actor._replace(sampled_activity="garden")),
         "hold_garden_report_conflicts_with_arrival")
    push("shelter activity on garden post inconsistent",observation(loc="garden",state="shelter"),"hold_shelter_report_conflicts_with_arrival")
    push("unknown weather",base._replace(weather=None),"hold_unknown_weather_or_surface")
    push("unknown surface",base._replace(weather=DRY._replace(surface="unknown")),"hold_unknown_weather_or_surface")
    push("unknown work pause",base._replace(closure="unknown"),"hold_unknown_work_pause")
    push("strict household interest equality",observation(B,wander=.35),"household_garden_interest_below_stock_gate")
    push("strict household interest just below",observation(B,wander=.349999),"household_garden_interest_below_stock_gate")
    for k in (A,B):
        g=G.GROWERS[k]
        x=observation(k,"garden",wx=DRY._replace(surface="wet"),proof="cover")
        for n in ("unknown","occupied"):
            push(k+" unsuitable own shelter "+n,x._replace(access=x.access._replace(cover_claim=n)),
                 "hold_no_confirmed_own_cover")
        for n in ("blocked","unknown","not_needed"):
            push(k+" own door must be explicitly witnessed on rainy withdrawal "+n,
                 x._replace(access=x.access._replace(door_claim=n)),"hold_own_entry_not_verified")
        for n in ("unknown","blocked"):
            push(k+" prior glass/door path asserted but segment unverified "+n,
                 x._replace(access=x.access._replace(segment_claim=n)),"hold_segment_not_bound_or_blocked")
        y=observation(k,"cover",proof="resume")
        push(k+" return cover pose needs actual sampled sitting claim",
             y._replace(access=y.access._replace(seated=False)),"hold_current_actor_pose_or_local_owner")
        push(k+" return cover pose cannot use occupied own spot",
             y._replace(access=y.access._replace(cover_claim="occupied")),"hold_current_actor_pose_or_local_owner")
        push(k+" return cover pose cannot skip own door",
             y._replace(access=y.access._replace(door_claim="unknown")),"hold_own_entry_not_verified")
        x=observation(k,"garden",minute=960,proof="return")
        push(k+" closing without safe route must use no displacement",x._replace(access=x.access._replace(segment_claim="blocked")),
             "hold_segment_not_bound_or_blocked")
        o=observation(k,wx=G.Weather(.08,.73,.55,False,"dry"),wander=.350001)
        assert_out(k+" exact stock weather still clear at boundary and household interest above",o,o,
                   "start_own_garden_reference",g.work_goal,expected_path(k,"yard","start"))
    for label,o,reason,goal,path in cases:
        assert_out(label,o,o,reason,goal,path)
    different=(base._replace(minute=600),base._replace(closure="pause_reported"),base._replace(closure="unknown"),
         base._replace(weather=DRY._replace(rain=.09)),base._replace(weather=None),
         base._replace(actor=base.actor._replace(prior_claim="busy")),base._replace(actor=base.actor._replace(wander=.71)),
         base._replace(access=base.access._replace(segment_claim="blocked")),
         base._replace(access=base.access._replace(foot=(-230.,34.03,779.6))),
         base._replace(access=base.access._replace(door_claim="unknown")),
         base._replace(access=base.access._replace(cover_claim="occupied")),
         base._replace(access=base.access._replace(segment_ids=(G.GARDEN_A,G.YARD))),
         base._replace(stamp=G.Stamp(*STAMP)),base._replace(stamp=STAMP._replace(frame=263)))
    for i,m in enumerate(different):
        assert_out("stale full projection before output "+str(i),base,m,"fixture_capture_changed")
        assert_out("stale full projection reversed "+str(i),m,base,"fixture_capture_changed")
    called=[]
    def cb():
        called.append(1)
        return base
    assert_out("no callback-shaped fixture invoked",base,cb,"invalid_detached_fixture")
    mark(DIRECT,"callback remained unused with no effect",called==[])


def grid():
    closes=("none_reported","pause_reported","unknown")
    wx=(DRY,DRY._replace(rain=.081),DRY._replace(surface="wet"),None)
    reach=("clear","segment_blocked","door_blocked","position_unproved")
    modes=("clear","busy","unproved")
    timetable={"eligible_minutes":0,"actual_effects":0}
    for m in range(1440):
        x=observation(minute=m)
        yes=(486<=m<708 or 840<=m<960)
        assert_out("complete game day "+str(m),x,x,"start_own_garden_reference" if yes else "outside_garden_window_or_paused",
                   G.GARDEN_A if yes else None,expected_path(A,"yard","start") if yes else (),record=False)
        timetable["eligible_minutes"]+=yes
    mark(DIRECT,"Exact daily gardening times 222 morning and 120 afternoon minutes",timetable["eligible_minutes"]==342)
    evaluated=0
    for m,k,loc,wi,cl,ra,pr,interest in product((485,486,707,708,839,840,959,960), (A,B),
          ("yard","garden","cover"),range(len(wx)),closes,reach,modes,(.35,.6)):
        g=G.GROWERS[k];wet=wi in (1,2);time=(486<=m<708 or 840<=m<960)
        kind=("cover" if wet else "return" if loc=="garden" and (cl=="pause_reported" or not time) else
              "resume" if loc=="cover" else "start")
        prior={"clear":CLEAN,"busy":"busy","unproved":"unknown"}[pr]
        v=observation(k,loc,m,wx[wi],cl,pri=prior,wander=interest,proof=kind)
        if ra=="segment_blocked":
            v=v._replace(access=v.access._replace(segment_claim="blocked"))
        if ra=="door_blocked":
            v=v._replace(access=v.access._replace(door_claim="blocked"))
        if ra=="position_unproved":
            v=v._replace(access=v.access._replace(ground_claim="unknown"))
        path=();goal=None
        def route(expected,aim,path0,may_hit_door,mode):
            if mode=="segment_blocked":
                return "hold_segment_not_bound_or_blocked",None,()
            if mode=="door_blocked" and may_hit_door:
                return "hold_own_entry_not_verified",None,()
            return expected,aim,path0
        if ra=="position_unproved":
            out="hold_current_actor_pose_or_local_owner"
        elif pr!="clear":
            out={"busy":"preserve_reported_ordinary_priority","unproved":"hold_unknown_resident_priority"}[pr]
        elif wi==3:
            out="hold_unknown_weather_or_surface"
        elif wet and loc=="cover":
            out="stay_at_own_covered_reference";goal=g.cover_goal
        elif wet:
            out,goal,path=route("own_cover_reference_no_chores",g.cover_goal,
                                expected_path(k,loc,"cover"),True,ra)
        elif cl=="unknown":
            out="hold_unknown_work_pause"
        elif not time or cl=="pause_reported":
            if loc!="garden":
                out="outside_garden_window_or_paused"
            else:
                out,goal,path=route("leave_garden_to_own_yard_reference",G.YARD,expected_path(k,loc,"return"),False,ra)
        elif k==B and interest==.35:
            out="household_garden_interest_below_stock_gate"
        elif loc=="garden":
            out="start_at_current_own_garden_reference";goal=g.work_goal
        else:
            out,goal,path=route("resume_own_garden_reference" if loc=="cover" else "start_own_garden_reference",
                                 g.work_goal,expected_path(k,loc,"resume" if loc=="cover" else "start"),loc=="cover",ra)
        assert_out("independent routine grid "+str((m,k,loc,wi,cl,ra,pr,interest)),v,v,out,goal,path,record=False)
        evaluated+=1
    mark(DIRECT,"Independent travel/choice grid has all dry/unknown/under-cover states",
         evaluated==8*2*3*4*3*4*3*2 and STATES["own_cover_reference_no_chores"]>0 and
         STATES["hold_own_entry_not_verified"]>0 and STATES["leave_garden_to_own_yard_reference"]>0)
    return {"clock_cases":1440,"clock":timetable,"independent_matrix":evaluated,"all_state_counts":dict(STATES)}


def main():
    info=audit()
    positives()
    edge_cases()
    g=grid()
    info={"schema":"orom.lr118.bogiston-household-farm-routine-dry-replay/1","stock":G.STOCK,
          "owner":OWNER,"owner_blob":OWNER_BLOB,"J2_ack":J2_ACK,"source_audit":info,
          "source_audit_check_count":len(SOURCE),"source_audit_checks":SOURCE,
          "new_directed_count":len(DIRECT),"new_directed":DIRECT,"execution":g,
          "stable_proposal":"existing home_02 only, no farm title, paid orchard shift, live crops or animals",
          "no_native_engine_actual_stock_livestock_or_roles":True,"J3_lr123_not_consumed_or_changed":True,
          "custody_scope":"two complete pure typed hypothetical frames, no current native authority"}
    print(json.dumps(info,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
