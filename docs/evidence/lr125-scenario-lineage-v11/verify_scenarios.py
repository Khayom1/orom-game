#!/usr/bin/env python3
"""Independent LR-125 lane-6 detached village replay. No runtime actions."""
from argparse import ArgumentParser
import ast
from collections import Counter
from copy import deepcopy
from dataclasses import dataclass, field, replace
from hashlib import sha1,sha256
from itertools import permutations,product
import json
import re
from pathlib import Path
import subprocess
import sys
import types

HERE=Path(__file__).resolve().parent
PROV="9b59b4fedd96be0c5c4733b50476d71c6bff0fbcf91f8fdd5054c85deb926e76"
PRE_DIR="orom-lr125-village-scenario-verifier"
PRE_MANIFEST="6db48ba570fcfdffc08b58c836dd4c2c4fb2fa55382e311afd6d7db35a0b02b0"
PRE_CODE="410fa882b4e0a73e1479f0d76e9d410cae80b354d722a6c10792599543d591ef"
PRE_REPLAY="cefce533ba220412a302c6652513fee34b6392e6913e6669dab5d7911b2867df"
PRE_TABLE="99b716f8dd7e654f6a08aae31d7e44c9656d683f460f6ce981ed051f90a63be0"
SCHOOL_DIR="orom-lr125-village-scenario-verifier-school-peer"
SCHOOL_MANIFEST="cf3aedb4ad8bde85c0a75dc3fa6f0a4fd5510c3de07bdebfbd37ed4afd753905"
SCHOOL_REPORT="97b52d7bba8c6fa00bc4fd5c51afd9cefb023b0aeb3898a6805b94e6f91bc185"
OWNER="9108b5c0b56a49be9161e50a3b7c43d59baf3a71"
OWNER_BLOB="269a52aa96b71bce4f921a20123344a445683d71"
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
STOCK_TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
PUBLIC={"household":"e6355c9b7af4655e157673998813c2cb4e576f87",
        "presence":"a98288ddf09af33bc90f9863b4724e63cbc0ffea",
        "garden":"b89bf2a62357dcc8f7e9e93e34a87666b0a7b216",
        "eligibility":"dbe31d80d93af7daa03a6aa5aa2fe2b167b060de"}
DIRS={"household":"orom-lr118-household-public-j2","presence":"orom-lr118-household-presence-public-j2",
      "garden":"orom-lr118-home-garden-public-j2","eligibility":"orom-lr117-public-j2"}
COST_V1="50fd8d24248fb793cacc88d8464ea9f9843c583fa513b8393536ad922ff85cfe"
COST_V11="441090d74e4e92894690dbf80e8fb316d96a0603e4ece4c5f99c043f18ade54f"
COST_R="5ced4960ec31ee3346314d8386f5f893d4e7ca7082e7b5a0965e37e30757d901"
COST_PEER="bb4590e9de042678dfa8ce0cf8541febc3de5ca1add3f163f802027b84281b9a"
COST_PR="04ed596714ef2765946716623ca35cdb9fc171ad56f153ba4a249b0ebcad469d"
DAYS=5
MAX_SAVE=32768
ALL_EFFECTS={z:False for z in ("actor_moved","door_opened","world_or_schedule_written","runtime_contact_started",
    "vehicle_access_granted","key_reassigned","vehicle_moved","engine_started","save_written",
    "live_permissions_changed","device_or_FPS_measured","J3_or_J4_written","release_activated")}
FUTURE_LR125_PRODUCERS={"kinship":None,"social":None,"household_routines":None,"car_identity":None,"key_custody":None}
ENV={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
    "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":"","GIT_TERMINAL_PROMPT":"0"}

class Refused(ValueError):
    pass

def must(x,m):
    if not x:raise Refused(m)

def sha(x):
    return sha256(x).hexdigest()

def oid(k,x):
    return sha1((k+" "+str(len(x))+"\0").encode()+x).hexdigest()

def canon(x):
    return json.dumps(x,sort_keys=True,separators=(",",":"),ensure_ascii=False,allow_nan=False).encode()

def hashable(x):
    return sha(canon(x))

def exact(o,names,k):
    must(type(o) is dict and set(o)==set(names.split()),"exact_"+k+"_fields")
    return o

def plainint(x,lo,hi):
    return type(x) is int and lo<=x<=hi

def strict_json(b):
    def pairs(rows):
        d={}
        for k,v in rows:
            must(k not in d,"duplicate_json_field");d[k]=v
        return d
    def constant(_):
        raise Refused("nonfinite_json")
    return json.loads(b,object_pairs_hook=pairs,parse_constant=constant)

def read(path,h=None):
    must(path.is_file() and path.resolve()==path.absolute() and 0<path.stat().st_size<900000,"not_direct_bounded_source")
    b=path.read_bytes()
    must(h is None or sha(b)==h,"sha_drift_"+path.name)
    return b

def git(db,*p):
    return subprocess.run(["/usr/bin/git","--no-replace-objects","--git-dir="+str(db),*p],env=ENV,
                          timeout=10,check=True,capture_output=True).stdout

def audited_module(path,source,name,allowed_imports):
    # Only these exact, previously reviewed pure implementations are loaded;
    # never invoke archived CLIs, paths from source, native, or verifier scripts.
    tree=ast.parse(source,filename=str(path))
    for n in ast.walk(tree):
        if isinstance(n,ast.Import):
            must(all(x.name in allowed_imports for x in n.names),"unexpected pure policy import")
        elif isinstance(n,ast.ImportFrom):
            must(n.level==0 and n.module in allowed_imports,"unexpected pure policy from-import")
        if isinstance(n,ast.Call) and isinstance(n.func,ast.Name):
            must(n.func.id not in {"open","exec","eval","compile","__import__","input"},"unexpected executable source effect")
    m=types.ModuleType(name)
    m.__file__=str(path);sys.modules[name]=m
    exec(compile(tree,str(path),"exec"),m.__dict__)
    return m

def inputs(shared,db,roster_dir):
    proof=strict_json(read(HERE/"public-source-provenance.json",PROV))
    own=proof["owner"]
    must(own["commit"]==OWNER and own["ledger_git_blob"]==OWNER_BLOB and own["owner_section"]=="LR-125" and proof["reads_only"],
         "exact owner lane")
    must({p["label"]:p["commit"] for p in proof["predecessors"]}==PUBLIC,"expected four public predecessors")
    sources={};idx={}
    for package in proof["predecessors"]:
        lane=package["label"]
        must(package["commit_only_docs"] is True and package["evidence_prefix"].startswith("docs/evidence/"),"docs_only_cuts")
        for f in package["files"]:
            p=shared/DIRS[lane]/f["path"]
            b=read(p,f["sha256"])
            must(len(b)==f["bytes"] and oid("blob",b)==f["git_blob"],"public exact file "+f["path"])
            sources[(lane,f["path"])]=(p,b);idx[(lane,f["path"])]=sha(b)
    must(len(sources)==24,"24 exact public file snapshots")
    def ask(lane,f):
        return strict_json(sources[(lane,f)][1])
    def local(lane,f,name,imports):
        return audited_module(*sources[(lane,f)],name,imports)
    h=ask("household","independent-replay.json")
    pm=ask("presence","author/source-replay.json")
    gd=ask("garden","peer/freeze-manifest.json")
    em=ask("eligibility","peer/freeze-manifest.json")
    must(h["total"]==2484 and h["runtime_accepted"] is False and pm["all_effects_false"] is True
         and pm["no_writes_or_runtime_game"] is True,"old social proof stays detached")
    for label,x in (("garden",gd),("eligibility",em)):
        must(type(x.get("schema")) is str and len(x)>4,"exact reviewed predecessor "+label)
    P=local("household","household_scope.py","household_scope",{"dataclasses","math","re","types","typing"})
    H=local("household","pinned_source.py","pinned_source",{"hashlib","json","re","types","household_scope"})
    A=local("presence","author/presence_arbitration.py","presence_arbitration",{"dataclasses","household_scope"})
    G=local("garden","author/garden_routine.py","lr125_prior_garden",{"math","types","typing"})
    E=local("eligibility","author/driving_contract.py","lr125_prior_eligibility",{"collections","dataclasses","argparse","json","math","re","sys"})
    g=git(db,"cat-file","commit",STOCK)
    must(oid("commit",g)==STOCK and g.startswith(("tree "+STOCK_TREE+"\n").encode()) and
         oid("tree",git(db,"cat-file","tree",STOCK_TREE))==STOCK_TREE,"stock exact text provenance")
    raw={}
    for k,(size,s,b) in H.LOCKS.items():
        if k.startswith("canon/"):data=read(roster_dir/Path(k).name,s)
        else:data=git(db,"cat-file","blob",STOCK+":"+k)
        must(size==len(data) and sha(data)==s and oid("blob",data)==b,"stock/fictional roster bytes")
        raw[k]=data
    catalog=H.compile_catalog(raw)
    must(len(catalog.residents)==159 and len(catalog.stock_homes)==18 and len({x.bed for x in catalog.stock_homes.values()})==18 and
         sum(x.age<18 for x in catalog.residents.values())==75 and sum(catalog.residents[x].age<18 for x in catalog.stock_homes)==0 and
         len(catalog.directed_roles)==358 and sum(map(len,catalog.directed_roles.values()))==370 and catalog.directed_roles[("bog_said","bog_zebo")]==("partner",),"exact catalog source bounds")
    return P,A,G,E,catalog,{"public_owner":OWNER,"public_files":len(sources),"source_sections":PUBLIC,
        "stock":STOCK,"stock_tree":STOCK_TREE,"source_text_and_roster_preimages":len(raw),
        "stock_matched_profiles":18,"roster_people_not_actor_count":159,"roster_minors_not_stock_bodies":75,
        "directed_kin_pairs":len(catalog.directed_roles),"directed_raw_relationship_projections":sum(map(len,catalog.directed_roles.values()))}

def prior_cost(shared):
    b=shared/"orom-lr113-mobile-cost-readiness-v1.1"
    p=shared/"orom-lr113-mobile-cost-readiness-v1.1-peer"
    read(shared/"orom-lr113-mobile-cost-readiness/freeze-manifest.json",COST_V1)
    read(b/"freeze-manifest.json",COST_V11)
    r=strict_json(read(b/"custody-replay.json",COST_R))
    peer=strict_json(read(p/"freeze-manifest.json",COST_PEER))
    read(p/"independent-result.json",COST_PR)
    must(r["device_cpu_GPU_frame_metrics_witnessed"]==0 and peer["real_device_or_capture_clock_evidence"]==0 and
         peer["named_controls"]==138 and peer["current_author_receipt"]==COST_R and
         r["review"]["new_denominator_rejection_count"]==26 and
         r["review"]["unwitnessed_disjoint_CPU_still_no_physical_count"]["enough_matches_per_context"] is False,
         "D gates remain shape-only, not device capture")
    # Import the exact sibling authored custody code solely to pass a
    # wrong-unit synthetic envelope through one preflight domain.
    s=read(b/"custody_gate.py","b28c753705753898873c35fc364ec1b6b10f49b9b812adf6323de624f3faf2e2")
    module=types.ModuleType("pinned_own_lr113_custody");module.__file__=str(b/"custody_gate.py")
    exec(compile(s,module.__file__,"exec"),module.__dict__)
    plain=types.SimpleNamespace(expected_domain=lambda lane,origin:"scoped_thread_cpu_ns")
    trap={k:None for k in module.PACKET_KEYS}
    trap.update(schema=module.SCHEMA,lane="far",origin="physical_capture_claim",domain="lr125_scenario_operation_counts")
    try:module.projections(trap,plain)
    except module.Hold as e:must("timing domain" in str(e),"scenario model units are never scoped CPU")
    else:raise Refused("D estimator accepted model counts as time")
    return {"author":COST_V11,"author_receipt":COST_R,"peer":COST_PEER,"peer_receipt":COST_PR,
       "scenario_operation_units_refused_as_thread_time":True,
       "no_capture_or_physical_evidence":True,"no_real_clock_reuse_acceptance":True}

def future_admission_stamp(kind,witness):
    # No future lane bytes are packaged or assumed. Keep this contract closed
    # even for a plausible-looking commit, hash, stock ID, or advice object.
    expected=FUTURE_LR125_PRODUCERS.get(kind)
    if expected is None:return "pending_exact_LR125_peer_and_authority_binding"
    if type(witness) is not str or witness!=expected:return "unverified_external_snapshot"
    return "format_only_not_activation"

class Ledger:
    def __init__(self):
        self.rows=[];self.ids=set();self.budget=Counter();self.by_day={i:Counter() for i in range(1,DAYS+1)}
    def count(self,day,unit,n=1):
        must(type(unit) is str and plainint(n,0,10000),"declared output count category")
        self.budget[unit]+=n
        if day in self.by_day:self.by_day[day][unit]+=n
    def result(self,day,category,case,expected,source,actual,detail=None):
        key=(day,category,case);must(key not in self.ids,"duplicate scenario identity")
        self.ids.add(key);must(expected==actual,"scenario "+str(key)+": expected "+str(expected)+", saw "+str(actual))
        must(source in ("old_detached_policy","synthetic_scenario_oracle","typed_checkpoint_only","cross_cut_hold"),"explicit scenario evidence level")
        self.rows.append({"day":day,"category":category,"case":case,"expected":expected,"observed":actual,
                          "evidence_class":source,"notes":detail})
        self.count(day,"asserted_cases")
    def social(self,d,P,c,request,frame=None):
        self.count(d,"household_decide_calls")
        ans=P.decide(c,request,frame)
        must(all(v is False for v in ans.as_record()["effects"].values()),"source advice cannot run")
        return ans
    def choose(self,d,P,c,intent,frame):
        self.count(d,"household_choose_calls")
        ans=P.choose(c,intent,frame)
        must(all(v is False for v in ans.as_record()["effects"].values()),"source choose effects")
        return ans
    def presence(self,d,A,c,when,occ,intents,shelter,focus=None,prior=None):
        self.count(d,"presence_policy_calls");self.count(d,"submitted_presence_rows",len(occ));self.count(d,"submitted_intent_rows",len(intents))
        source=A.Snapshot(when,shelter,occ,intents) if prior is None else prior
        answer=A.resolve(c,when,source,focus)
        must(all(v is False for v in answer.as_record()["effects"].values()),"presence arbitration no effects")
        if answer.trace:must(answer.trace.before_presence_class==answer.trace.after_presence_class,"trace does not move actors")
        return answer
    def garden(self,d,G,o,terminal=None,task="household_garden"):
        self.count(d,"garden_policy_calls");self.count(d,"garden_supplied_snapshots",2)
        ans=G.choose(task,o,terminal if terminal is not None else o)
        must(ans.world_status==G.HOLD and ans.actual_effects==(),"garden source references not movement or work")
        return ans

def social_day(d,L,P,A,c):
    a,b,n="bog_said","bog_zebo","bog_rustam"
    ha=c.residents[a].roster_home
    park="bogiston_tea_yard_0_0"
    def at(m,delta=0):
        return P.Moment("fixture_lr125_bogiston",d,d*86400+m*60+delta,"bogiston")
    def access(m,k,reachable=True,bed=None):
        home=c.residents[k].roster_home;s=c.stock_homes[k]
        return P.OwnAccess(m,k,home,reachable,reachable) if bed is None else P.OwnAccess(m,k,home,reachable,reachable,s.bed,s.room_index,bed,True)
    def seen(m,aa,bb,place=park,invite=False,intro=None,local=False,meter=2.4):
        return P.Contact(m,aa,bb,place,meter,True,True,True,True,invite,intro,local)
    def record(label,want,got,note=None,kind="old_detached_policy"):
        L.result(d,"social",label,want,kind,got,note)
    m=at(600)
    kin=L.social(d,P,c,P.Request("recognize",a,b))
    record("grounded_partners","documented_direct_relationship",kin.reason,list(kin.roles_of_other))
    historical=L.social(d,P,c,P.Request("recognize","p023_n01","p023_n02"))
    record("known_historical_kin_not_activation","documented_direct_relationship",historical.reason,list(historical.roles_of_other))
    answer=L.social(d,P,c,P.Request("return_home","p023_n01",place="bog_infill_03"))
    record("historic_house_does_not_activate","historical_home_not_in_stock",answer.reason)
    consent=P.Frame(m,contact=seen(m,a,b,invite=True))
    welcome=L.social(d,P,c,P.Request("visit",a,b,park),consent)
    record("public_invitation_present","invited_public_meet_fixture",welcome.reason)
    bad=L.social(d,P,c,P.Request("visit",a,b,ha),consent)
    record("public_invitation_does_not_open_private_home","shared_location_or_current_access_unproved",bad.reason)
    other_home=c.residents[n].roster_home
    bad=L.social(d,P,c,P.Request("return_home",a,place=other_home),P.Frame(m,access=access(m,a)))
    record("neighbor_home_exact_denial","not_exact_own_assignment",bad.reason)
    bday=at(620)
    actually_blocked=d%2==0
    contact=None if actually_blocked else seen(bday,a,b,invite=True)
    decision=L.social(d,P,c,P.Request("visit",a,b,park),P.Frame(bday,contact=contact))
    record("meeting_attempt_when_independent_checkpoint_missing" if actually_blocked else "meeting_checkpoint_current",
          "current_local_contact_unproven" if actually_blocked else "invited_public_meet_fixture",decision.reason,
          "Synthetic path blocker withdraws current contact; the old policy does not simulate paths.")
    L.count(d,"synthetic_itinerary_checkpoints",1)
    for label,minute,reachable,want in (
       ("return_blocked_or_unobserved",1020,False,"current_local_access_unproven"),
       ("return_own_home_positive_current",1060,True,"own_familiar_home_fixture")):
        t=at(minute)
        res=L.choose(d,P,c,P.Needs(a,False,True,True),P.Frame(t,access=access(t,a,reachable)))
        record(label,want,res.reason,"Return advice is not actual travel.")
        L.count(d,"synthetic_itinerary_checkpoints")
    i=at(800)
    L.count(d,"household_memory_calls")
    remember=P.remember(c,a,P.Frame(i,contact=seen(i,a,n,intro="neighbor_introduction")))
    must(len(remember.memory.contacts)==1,"current separately observed neighbor stored only fixture memory")
    for dt,want in ((1799,"locally_observed_acquaintance"),(1800,"no_direct_knowledge")):
        later=at(800,dt)
        out=L.social(d,P,c,P.Request("recognize",a,n),P.Frame(later,remember.memory))
        record("neighbor_memory_ttl_"+str(dt),want,out.reason)
    r=at(1220); acc=access(r,a,bed="clear");target=c.stock_homes[a]
    res=L.choose(d,P,c,P.Needs(a,True,False,True),P.Frame(r,access=acc))
    record("own_rest", "own_bed_fixture",res.reason)
    denied=L.social(d,P,c,P.Request("rest",a,place=c.stock_homes[b].bed),P.Frame(r,access=acc))
    record("partner_bed_not_owned","not_exact_own_assignment",denied.reason)
    occupied=L.choose(d,P,c,P.Needs(a,True,False,True),P.Frame(r,access=access(r,a,bed="occupied")))
    record("occupied_own_bed_does_not_override","own_room_or_bed_unavailable",occupied.reason)
    q=at(1150);sa,sb=ha+"_sofa_a",ha+"_sofa_b"
    aa,bb=access(q,a),access(q,b)
    af=P.Frame(q,contact=seen(q,a,b,sa,local=True),access=aa,other_access=bb)
    bf=P.Frame(q,contact=seen(q,b,a,sb,local=True),access=bb,other_access=aa)
    left=A.Intent(q,a,af,True,False,True,b);right=A.Intent(q,b,bf,True,False,True,a)
    idx=(A.Presence(q,a,"common_room",sa),A.Presence(q,b,"common_room",sb))
    for key,shelter,ii,pattern in (
        ("reciprocal_home_common_room",False,(left,right),"already_shared_room_family_observation"),
        ("weather_shelter_before_family",True,(left,right),"shelter_already_in_own_home"),
        ("safety_hold_does_not_fall_through",False,(replace(left,safe_now=False),right),"none"),
        ("tired_in_common_room_not_fake_bed",False,(replace(left,tired=True),right),"none")):
        o=L.presence(d,A,c,q,idx,ii,shelter,a)
        z=next(x for x in o.decisions if x.actor==a)
        record(key,pattern,z.pattern,z.reason)
        opposite=L.presence(d,A,c,q,idx[::-1],ii[::-1],shelter,a)
        must(o.as_record()==opposite.as_record(),"household priority cannot depend on insertion order")
        L.count(d,"input_order_invariant_pairs")
    away=A.Presence(q,b,"work",role_window=A.RoleWindow(q.second-1,q.second+1))
    away_i=A.Intent(q,b,P.Frame(q),True,False,False)
    lone=A.Intent(q,a,P.Frame(q,access=aa),True,False,True,b)
    o=L.presence(d,A,c,q,(idx[0],away),(lone,away_i),False,a)
    record("work_absence_conflicts_with_family","typed_role_absent_from_home_fixture",next(x.reason for x in o.decisions if x.actor==b))
    invalid=replace(away,role_window=A.RoleWindow(q.second-3,q.second))
    hold=L.presence(d,A,c,q,(idx[0],invalid),(lone,away_i),False)
    record("role_window_exclusive_end","stale_or_untyped_role_window",hold.reason)
    old_same_value=replace(q)
    old_snapshot=A.Snapshot(old_same_value,False,idx,(left,right))
    denied=L.presence(d,A,c,q,idx,(left,right),False,prior=old_snapshot)
    record("stale_occupancy_even_equal_readback","stale_or_invalid_snapshot",denied.reason)
    return welcome,kin

def garden_day(d,L,G):
    worker="bog_said";helper="bog_zebo"
    def obs(id,minute,anchor,activity="idle",claim="no_higher_priority_reported",blocked=False,closed=False,
            wet=False,wander=.7,pose=None,path=None,closure="none_reported"):
        actor=G.GROWERS[id];at=G.Stamp(G.STOCK,G.ROSTER_BLOB,G.ANCHORS_BLOB,G.SCOPE,G.SITE,G.HOME,d,d*1440+minute,d)
        if path is None:
            path=(anchor,actor.work_goal) if anchor==G.YARD else ()
        physical=G.Access(anchor,G.POINTS[anchor] if pose is None else pose,True,anchor==actor.cover_goal,True,
            "fixture_supported",path,"blocked" if blocked else "fixture_clear",
            "blocked" if closed else "same_home_witnessed_open","free_or_same_actor")
        return G.Observation(at,G.Actor(id,G.SITE,G.FAMILY,G.HOME,actor.age,actor.role_stock,activity,claim,wander),minute,closure,
            G.Weather(.11 if wet else .0,.10,.10,wet,"wet" if wet else "dry"),physical)
    def check(label,want,o,end=None,task="household_garden"):
        z=L.garden(d,G,o,end,task)
        L.result(d,"garden",label,want,"old_detached_policy",z.state,z.source_anchor_ids)
        return z
    check("minute_before_open","outside_garden_window_or_paused",obs(worker,485,G.YARD))
    check("open_boundary","start_own_garden_reference",obs(worker,486,G.YARD))
    check("blocked_segment","hold_segment_not_bound_or_blocked",obs(worker,487,G.YARD,blocked=True))
    check("different_person_exact_duty_is_preserved","preserve_reported_ordinary_priority",obs(worker,492,G.YARD,activity="yield"))
    check("late_half_open_departure","leave_garden_to_own_yard_reference",obs(worker,708,G.GARDEN_A,activity="garden",path=(G.GARDEN_A,G.YARD)))
    cover=G.YARD_TO_COVER[G.SOFA_A]
    check("wet_confirmed_cover","own_cover_reference_no_chores",obs(worker,540,G.YARD,wet=True,path=cover))
    check("weather_with_same_home_door_blocked","hold_own_entry_not_verified",obs(worker,540,G.YARD,wet=True,closed=True,path=cover))
    check("sheltered_no_chores","stay_at_own_covered_reference",obs(worker,560,G.SOFA_A,activity="shelter",wet=True))
    check("no_resume_until_shelter_release","hold_shelter_not_released_in_fixture",obs(worker,561,G.SOFA_A,activity="shelter"))
    check("fixture_work_pasture_not_earned","pasture_landmark_without_household_access_or_rights",obs(worker,560,G.YARD),task="meadow")
    check("household_interest_equality","household_garden_interest_below_stock_gate",obs(helper,900,G.YARD,wander=.35))
    check("household_interest_candidate","start_own_garden_reference",obs(helper,900,G.YARD,wander=.350001))
    q=obs(worker,900,G.YARD)
    check("terminal_capture_changed","fixture_capture_changed",q,q._replace(stamp=q.stamp._replace()))
    check("real_livestock_work_not_claimed","separate_historical_livestock_caretaker_proposals_held",q,task="livestock")
    return check("afternoon_reference","start_own_garden_reference",q)

def transport_plan(E,d,scenario):
    doc={k:[] for k in E.TABLES};doc.update(schema=E.SCHEMA,audience="synthetic_test_only")
    P=lambda s:"sim117_"+s
    r,c,start,end=P("actor"),P("car"),P("start_bay"),P("end_bay")
    t=P("trip");site=P("site_abstract");base=(d-1)*1440+960
    mv=[base,base+19]
    def add(tab,x,**v):
        name=P(x);doc[tab].append({"id":name,**v});return name
    doc["residents"].append({"id":r,"site":site,"household":P("unmapped_home"),"age":16 if scenario=="minor" else 44,
           "occupation":"fictional_unknown_role","driving_eligibility":None if scenario in ("minor","unknown") else True})
    owner={"kind":"individual","id":r}
    doc["vehicles"].append({"id":c,"site":site,"kind":"sedan","ownership":owner,"available":True,
                           "provenance":"historical_review" if scenario=="historical" else "synthetic_plan","initial_bay":start})
    for bay in (start,end):doc["bays"].append({"id":bay,"site":site,"clear":True,"kinds":["sedan"]})
    route=add("routes","route",purpose="private",from_bay=start,to_bay=end,window=mv,reviewed=True)
    doc["trips"].append({"id":t,"resident":r,"vehicle":c,"purpose":"private","service":None,"route":route,
                         "origin_bay":start,"destination_bay":end,"window":mv})
    add("grants","grant",resident=r,vehicle=c,issuer=owner,mode="owner",origin_bay=start,destination_bay=end,window=mv,active=True)
    add("routine","ordinary_role",resident=r,mode=("family" if scenario in ("role","late") else "private_travel"),window=mv,confirmed=True)
    add("reservations","reservation",resident=r,vehicle=c,trip=t,window=mv,active=True)
    add("parking","departure",trip=t,vehicle=c,bay=start,phase="departure",window=[base-2,base+1],active=True)
    add("parking","arrival",trip=t,vehicle=c,bay=end,phase="arrival",window=[mv[1],mv[1]+2],active=True)
    if scenario=="late":
        after=[base+45,base+62]
        add("routine","explicit_later",resident=r,mode="private_travel",window=after,confirmed=True)
        add("fallback","explicit_walk",trip=t,resident=r,kind="walk",purpose="private",from_bay=start,to_bay=end,window=after,
            movement_window=after,confirmed=True)
    if scenario=="concurrent":
        t2=P("second_trip");doc["trips"].append(dict(doc["trips"][0],id=t2))
        add("reservations","reservation_second",resident=r,vehicle=c,trip=t2,window=mv,active=True)
    if scenario=="denial":
        add("grants","deny_partial",resident=r,vehicle=c,issuer=owner,mode="owner",origin_bay=start,destination_bay=end,
            window=[base+1,base+2],active=False)
    if scenario=="raw_stock":
        doc["residents"][0]["id"]="bog_said"
    return doc,t

def old_transport(d,L,E):
    result=None
    for label,outcome,cause in (("plain","drive_candidate",None),("role","hold","ROUTINE_WINDOW_CONFLICT"),
          ("late","walk","ROUTINE_WINDOW_CONFLICT"),("minor","hold","MINOR_NOT_ELIGIBLE"),
          ("unknown","hold","DRIVING_ELIGIBILITY_UNKNOWN"),("historical","hold","HISTORICAL_VEHICLE_NOT_AUTHORITY"),
          ("concurrent","hold","VEHICLE_RESERVATION_OVERLAP"),("denial","hold","AUTHORIZATION_DENIAL_OVERLAP"),
          ("raw_stock","refused",None)):
        graph,trip=transport_plan(E,d,label)
        L.count(d,"eligibility_policy_calls")
        L.count(d,"submitted_transport_rows",sum(map(len,(graph[k] for k in E.TABLES))))
        try:r=E.Candidate(graph).report()
        except E.Refusal:
            must(label=="raw_stock","unintended transport schema error "+label)
            found="refused";why=["synthetic_namespace_required"]
        else:
            must(all(r[k] is False for k in ("callable_in_production","dispatch_performed","authority_granted","reservation_created","save_touched","native_verified")),
                 "dry transport suggestions are never authorizing crossing")
            row=r["dispositions"][trip];found=row["suggestion"];why=row["holds"]
            if cause:must(cause in why,"missing exact transport reason "+label)
            if label=="late":
                must(row["fallback_movement_window"][0]>graph["trips"][0]["window"][1],"explicit later movement never teleports the rejected drive")
            if label=="plain":result=r
        L.result(d,"eligibility",label,outcome,"old_detached_policy",found,why)
    must(result is not None,"valid synthetic eligibility suggestion")
    return result

@dataclass(frozen=True,slots=True)
class Car:
    id:str
    plate:str
    shell:str
    paint:str
    owner:str
    bay:str
    latch_fixture:str="closed"
@dataclass(frozen=True,slots=True)
class Key:
    id:str
    bound:str
    holder:str
    slot:str
class _FixtureLineage:
    """Locally issued object identity, never a wire ID or device authority."""
    __slots__=()

@dataclass(frozen=True,slots=True)
class State:
    day:int
    revision:int
    cars:tuple
    keys:tuple
    lineage:_FixtureLineage=field(default_factory=_FixtureLineage,compare=False,repr=False)
@dataclass(frozen=True,slots=True)
class Sight:
    day:int
    revision:int
    clock_sample:int
    car_hint:str
    observed_plate:str|None
    shell:str
    paint:str
    bay:str
    legible:bool
    local:bool
    lineage:_FixtureLineage|None=None
@dataclass(frozen=True,slots=True)
class Perception:
    verdict:str
    candidate:str|None
    observation:Sight|None
@dataclass(frozen=True,slots=True)
class Custody:
    day:int
    revision:int
    clock_sample:int
    actor:str
    key:str
    observed_slot:str
    present:bool
    lineage:_FixtureLineage|None=None
@dataclass(frozen=True,slots=True)
class LatchWitness:
    lineage:_FixtureLineage
    day:int
    revision:int
    clock_sample:int
    actor:str
    vehicle:str
    observed_ready:bool
@dataclass(frozen=True,slots=True)
class Intent:
    actor:str
    operation:str
    resource:str
    visual:Perception
    custody:Custody
    choice_id:str
    latch:LatchWitness|None=None
@dataclass(frozen=True,slots=True)
class Preview:
    code:str
    effect:bool=False

VEHICLES=("sim125_car_a","sim125_car_b")
OWNERS=("sim125_owner_a","sim125_owner_b")
KEYS=("sim125_key_a","sim125_key_b")
PLATES=("sim125plateaa","sim125platebb")
BAYS=("sim125_bay_left","sim125_bay_right")
SHELL="fictional_everyday_wagon"
PAINT="fictional_blue"
PLATE_INPUT=re.compile(r"sim125[ \\-]?plate[ \\-]?(?:aa|bb)\Z",re.ASCII)
CHOICE=re.compile(r"preview_[a-z0-9_]{1,25}\Z",re.ASCII)

def fleet(d):
    return State(d,1,tuple(Car(v,p,SHELL,PAINT,n,b) for v,p,n,b in zip(VEHICLES,PLATES,OWNERS,BAYS)),
        tuple(Key(k,v,n,"pocket") for k,v,n in zip(KEYS,VEHICLES,OWNERS)))

def plate(p):
    if type(p) is not str or not p.isascii() or len(p)>24:return None
    p=p.strip().lower()
    if not PLATE_INPUT.fullmatch(p):return None
    return p.replace("-","").replace(" ","")

def table(s):
    must(type(s) is State and type(s.lineage) is _FixtureLineage and plainint(s.day,1,5) and plainint(s.revision,1,9999) and type(s.cars) is tuple and
        type(s.keys) is tuple and len(s.cars)==len(s.keys)==2,"state_shape")
    cars={};keys={};car_plates=set();bays=set();bindings=set()
    for x in s.cars:
        must(type(x) is Car and x.id in VEHICLES and x.id not in cars,"unique_fixture_vehicle")
        i=VEHICLES.index(x.id)
        must(x.owner==OWNERS[i] and x.shell==SHELL and x.paint==PAINT and x.plate==PLATES[i] and plate(x.plate)==x.plate and
             x.plate not in car_plates and x.bay in BAYS and x.bay not in bays and x.latch_fixture in ("closed","review_ready"),
             "exact_fictional_registry_and_slot")
        cars[x.id]=x;car_plates.add(x.plate);bays.add(x.bay)
    for x in s.keys:
        must(type(x) is Key and x.id in KEYS and x.id not in keys,"unique_fixture_key")
        i=KEYS.index(x.id)
        must(x.bound==VEHICLES[i] and x.holder==OWNERS[i] and x.bound not in bindings and
             x.slot in ("pocket","held"),"one_owner_exact_key_and_slot")
        keys[x.id]=x;bindings.add(x.bound)
    return cars,keys

def examine(state,tick,looks,L,d):
    # A scenarios *oracle*, not a producer implementation. The exact LR-125
    # ownership and visual producer are not pinned to this authority.
    if type(looks) is not tuple or not 1<=len(looks)<=2:return Perception("untyped_or_ambiguous_frame",None,None)
    cars,_=table(state);by=set();passed=[]
    for x in looks:
        L.count(d,"synthetic_perception_records")
        if (type(x) is not Sight or not plainint(x.day,1,DAYS) or not plainint(x.revision,1,9999) or
            not plainint(x.clock_sample,0,2**30) or type(x.car_hint) is not str or
            type(x.shell) is not str or type(x.paint) is not str or type(x.bay) is not str or
            type(x.legible) is not bool or type(x.local) is not bool or
            x.lineage is not state.lineage or x.day!=state.day or x.revision!=state.revision or x.clock_sample!=tick or x.local is not True):
            return Perception("inspect_stale_or_nonlocal",None,None)
        if x.car_hint in by:return Perception("inspect_duplicate_evidence",None,None)
        by.add(x.car_hint)
        v=cars.get(x.car_hint)
        if v is None:return Perception("inspect_unregistered_hint",None,None)
        if (x.shell,x.paint)!=(v.shell,v.paint):return Perception("inspect_appearance_inconsistent",None,None)
        if x.legible is not True or plate(x.observed_plate) is None:return Perception("inspect_plate_missing_dirty_or_ambiguous",None,None)
        if plate(x.observed_plate)!=v.plate:return Perception("inspect_plate_registry_mismatch",None,None)
        if x.bay!=v.bay:return Perception("inspect_current_bay_unwitnessed",None,None)
        passed.append((v.id,x))
    if len(passed)!=1:return Perception("inspect_multiple_matching_appearances",None,None)
    return Perception("locally_identified_for_further_check",passed[0][0],passed[0][1])

def fresh_latch(state,now,actor,vehicle,w):
    return (type(w) is LatchWitness and w.lineage is state.lineage and
            plainint(w.day,1,DAYS) and plainint(w.revision,1,9999) and plainint(w.clock_sample,0,2**30) and
            type(w.actor) is str and type(w.vehicle) is str and
            (w.day,w.revision,w.clock_sample,w.actor,w.vehicle)==(state.day,state.revision,now,actor,vehicle) and
            w.observed_ready is True)

def preview(state,now,claims,L,d):
    # All positive words are test oracle *expectations* and private
    # traces; no method returns lock/unlock, key authority, or engine control.
    if type(claims) is not tuple or not 1<=len(claims)<=4:return (Preview("batch_shape_hold"),)
    cars,keys=table(state);seen=set();hits=Counter()
    for q in claims:
        L.count(d,"synthetic_custody_intents")
        if (type(q) is not Intent or type(q.choice_id) is not str or not CHOICE.fullmatch(q.choice_id) or
                q.choice_id in seen or type(q.actor) is not str or type(q.resource) is not str or
                type(q.operation) is not str or q.actor not in OWNERS or q.resource not in cars or
                q.operation not in ("entry_review","start_review")):
            return tuple(Preview("batch_untyped_duplicate_or_foreign") for _ in claims)
        seen.add(q.choice_id);hits[("car",q.resource)]+=1;hits[("actor",q.actor)]+=1
        if type(q.custody) is Custody:
            a=q.custody
            if (not all(type(v) is str for v in (a.actor,a.key,a.observed_slot)) or type(a.present) is not bool or
                not plainint(a.day,1,DAYS) or not plainint(a.revision,1,9999) or not plainint(a.clock_sample,0,2**30)):
                return tuple(Preview("batch_untyped_duplicate_or_foreign") for _ in claims)
            hits[("key",a.key)]+=1
    answer=[]
    for q in claims:
        a=q.custody;v=cars[q.resource];x=q.visual
        if hits[("car",q.resource)]!=1 or hits[("actor",q.actor)]!=1 or (type(a) is Custody and hits[("key",a.key)]!=1):
            why="concurrent_claims_no_first_winner"
        elif v.owner!=q.actor:
            why="fictional_owner_only"
        elif type(x) is not Perception or x.verdict!="locally_identified_for_further_check" or x.candidate!=v.id or type(x.observation) is not Sight:
            why="appearance_or_social_fact_is_not_authority"
        elif examine(state,now,(x.observation,),L,d).candidate!=v.id:
            why="identity_snapshot_no_longer_current"
        elif (type(a) is not Custody or a.present is not True or a.lineage is not state.lineage or
              (a.day,a.revision,a.clock_sample,a.actor)!=(state.day,state.revision,now,q.actor)):
            why="owner_absent_or_custody_not_current"
        elif a.key not in keys or (keys[a.key].bound,keys[a.key].holder)!=(v.id,q.actor):
            why="wrong_key_or_bound_holder"
        elif a.observed_slot!="held" or keys[a.key].slot!=a.observed_slot:
            why="pocket_or_unproved_custody_not_held"
        elif q.operation=="start_review" and (v.latch_fixture!="review_ready" or not fresh_latch(state,now,q.actor,v.id,q.latch)):
            why="separate_start_precondition_missing"
        else:
            why="owner_key_identity_preview_only"
        answer.append(Preview(why))
    return tuple(answer)

FIXTURE_SCHEMA="orom.lr125.synthetic-checkpoint-only/1"

def snapshot(s):
    table(s)
    # No authentic assets, stock IDs, actions, routing, position, or queued
    # controls; typed stable fictional props only, held in memory.
    return canon({"schema":FIXTURE_SCHEMA,"fixture_only":True,"day":s.day,"revision":s.revision,
                  "cars":[dict(id=x.id,plate=x.plate,shell=x.shell,paint=x.paint,owner=x.owner,bay=x.bay,latch_fixture=x.latch_fixture) for x in s.cars],
                  "keys":[dict(id=x.id,bound=x.bound,holder=x.holder,slot=x.slot) for x in s.keys]})

def restore(w):
    must(type(w) is bytes and 0<len(w)<=MAX_SAVE,"bounded_fixture_checkpoint")
    # Deterministic legacy wire bytes, interpreted only as this fixture format.
    # UTF-8 is explicit: JSON byte autodetection for UTF-16 must not be used.
    try:
        must(not w.startswith(bytes((239,187,191))),"noncanonical_fixture_wire")
        parsed=strict_json(w.decode("utf-8",errors="strict"))
        must(canon(parsed)==w,"noncanonical_fixture_wire")
    except Refused:
        raise
    except (ValueError,UnicodeError,RecursionError,TypeError):
        raise Refused("noncanonical_fixture_wire") from None
    o=exact(parsed,"schema fixture_only day revision cars keys","fixture_checkpoint")
    must(o["schema"]==FIXTURE_SCHEMA and o["fixture_only"] is True and plainint(o["day"],1,5) and plainint(o["revision"],1,9998) and
         type(o["cars"]) is list and len(o["cars"])==2 and type(o["keys"]) is list and len(o["keys"])==2,"fixture_version_and_scope")
    cars=[];keys=[]
    for row in o["cars"]:
        x=exact(row,"id plate shell paint owner bay latch_fixture","fixture_vehicle")
        must(all(type(v) is str for v in x.values()),"vehicle_field_types")
        cars.append(Car(**x))
    for row in o["keys"]:
        x=exact(row,"id bound holder slot","fixture_key")
        must(all(type(v) is str for v in x.values()),"key_field_types")
        keys.append(Key(**x))
    # Always mint a new identity here, even for equal bytes/revision/epoch.
    restored=State(o["day"],o["revision"]+1,tuple(cars),tuple(keys))
    table(restored)
    return restored

def sight(s,k,now):
    car=s.cars[k]
    return Sight(s.day,s.revision,now,car.id,car.plate,car.shell,car.paint,car.bay,True,True,s.lineage)

def vehicle_day(d,L,family_fact,planner,garden_ref,previous):
    tick=d*1440+975
    if previous is None:
        ordinary=fleet(d)
    else:
        must(previous.day+1==d and all(k.slot=="pocket" for k in previous.keys),"next day retains pocket ownership")
        ordinary=replace(previous,day=d,revision=previous.revision+1)
        must(ordinary.keys==previous.keys and ordinary.cars==previous.cars,"overnight does not mint or replace keys/cars")
        L.result(d,"custody_continuity","overnight_key_holder_and_slot","same_keys_and_holders_in_pockets",
                 "typed_checkpoint_only","same_keys_and_holders_in_pockets")
    held=replace(ordinary,revision=ordinary.revision+1,keys=(replace(ordinary.keys[0],slot="held"),ordinary.keys[1]))
    left,right=sight(held,0,tick),sight(held,1,tick)
    p=examine(held,tick,(left,),L,d)
    def result(label,want,got,note=None,where="synthetic_scenario_oracle"):
        L.result(d,"vehicle",label,want,where,got,note)
    must(p.candidate==VEHICLES[0],"exact visible reference only")
    for label,obs,want in (
      ("same_color_model_both_present",(left,right),"inspect_multiple_matching_appearances"),
      ("appearance_without_legible_plate",(replace(left,legible=False),),"inspect_plate_missing_dirty_or_ambiguous"),
      ("same_appearance_with_swapped_plates",(replace(left,observed_plate=right.observed_plate),replace(right,observed_plate=left.observed_plate)),
       "inspect_plate_registry_mismatch"),
      ("stale_look_even_same_car",(replace(left,revision=0),),"inspect_stale_or_nonlocal"),
      ("different_parking_without_new_registry",(replace(left,bay=BAYS[1]),),"inspect_current_bay_unwitnessed"),
      ("typed_normalized_fictional_plate",(replace(left,observed_plate=" SIM125-PLATE AA "),),"locally_identified_for_further_check"),
      ("unknown_similar_looking_id",(replace(left,car_hint="bog_said"),),"inspect_unregistered_hint"),
      ("malformed_identification_container",(replace(left,car_hint=["sim125_car_a"]),),"inspect_stale_or_nonlocal")):
        result(label,want,examine(held,tick,obs,L,d).verdict)
    witness=Custody(d,held.revision,tick,OWNERS[0],KEYS[0],"held",True,held.lineage)
    q=Intent(OWNERS[0],"entry_review",VEHICLES[0],p,witness,"preview_left")
    def verify(label,v,want,world=held,level="synthetic_scenario_oracle"):
        before=snapshot(world)
        found=preview(world,tick,v,L,d)
        must(not any(x.effect for x in found) and before==snapshot(world),"all previews pure and no actuator permission")
        result(label,want,[x.code for x in found],where=level)
    verify("correct_current_owner_key_preview_only",(q,),["owner_key_identity_preview_only"])
    verify("wrong_key_same_model_cannot_enter",(replace(q,custody=replace(witness,key=KEYS[1])),),["wrong_key_or_bound_holder"])
    verify("owner_absent_refusal",(replace(q,custody=replace(witness,present=False)),),["owner_absent_or_custody_not_current"])
    verify("late_custody_is_old_even_same_key",(replace(q,custody=replace(witness,clock_sample=tick-1)),),["owner_absent_or_custody_not_current"])
    verify("stock_family_fact_does_not_grant_car_authority",(replace(q,visual=family_fact),),
           ["appearance_or_social_fact_is_not_authority"],level="cross_cut_hold")
    verify("detached_driving_suggestion_not_custody",(replace(q,custody=planner),),["owner_absent_or_custody_not_current"],level="cross_cut_hold")
    verify("garden_reference_not_ignition",(replace(q,visual=garden_ref,operation="start_review"),),["appearance_or_social_fact_is_not_authority"],level="cross_cut_hold")
    p0=examine(ordinary,tick,(sight(ordinary,0,tick),),L,d)
    verify("pocket_not_current_held_proof",(replace(q,visual=p0,custody=replace(witness,revision=ordinary.revision)),),
           ["pocket_or_unproved_custody_not_held"],world=ordinary)
    verify("malformed_custody_key_is_never_an_index",(replace(q,custody=replace(witness,key=["sim125_key_a"])),),
           ["batch_untyped_duplicate_or_foreign"])
    verify("start_precheck_requires_own_separate_phase_evidence",(replace(q,operation="start_review"),),["separate_start_precondition_missing"])
    v=replace(held,cars=(replace(held.cars[0],latch_fixture="review_ready"),held.cars[1]))
    observed=LatchWitness(v.lineage,d,v.revision,tick,OWNERS[0],VEHICLES[0],True)
    verify("typed_start_preview_still_no_ignition",(replace(q,operation="start_review",latch=observed),),
           ["owner_key_identity_preview_only"],world=v)
    verify("same_owner_two_concurrent_attempts_both_hold",(q,replace(q,choice_id="preview_second")),
           ["concurrent_claims_no_first_winner"]*2)
    verify("duplicate_event_id_not_consumed",(q,q),["batch_untyped_duplicate_or_foreign"]*2)
    competitor=replace(q,actor=OWNERS[1],choice_id="preview_other")
    verify("same_target_concurrent_owners_order_a",(q,competitor),["concurrent_claims_no_first_winner"]*2)
    verify("same_target_concurrent_owners_order_b",(competitor,q),["concurrent_claims_no_first_winner"]*2)
    verify("visitor_cannot_borrow_other_owners_key",(competitor,),["fictional_owner_only"])
    two=replace(held,keys=(held.keys[0],replace(held.keys[1],slot="held")))
    rp=examine(two,tick,(sight(two,1,tick),),L,d)
    w2=Custody(d,two.revision,tick,OWNERS[1],KEYS[1],"held",True,two.lineage)
    q2=Intent(OWNERS[1],"entry_review",VEHICLES[1],rp,w2,"preview_right")
    verify("distinct_owners_vehicles_and_keys_have_independent_preview",(q,q2),["owner_key_identity_preview_only"]*2,two)
    epoch=restore(snapshot(held));L.count(d,"checkpoint_serialization_round_trips")
    must(epoch.revision==held.revision+1 and epoch.keys==held.keys and epoch.cars==held.cars,"typed fixture checkpoint no duplication or lost key")
    verify("post_reload_old_identity_not_reused",(q,),["identity_snapshot_no_longer_current"],epoch)
    new_p=examine(epoch,tick,(sight(epoch,0,tick),),L,d);fresh=replace(q,visual=new_p)
    verify("post_reload_old_custody_not_reused",(fresh,),["owner_absent_or_custody_not_current"],epoch)
    verify("post_reload_new_current_oracle_only",(replace(fresh,custody=replace(witness,revision=epoch.revision,lineage=epoch.lineage)),),
           ["owner_key_identity_preview_only"],epoch)
    pocket=replace(epoch,revision=epoch.revision+1,keys=tuple(replace(k,slot="pocket") for k in epoch.keys))
    overnight=restore(snapshot(pocket))
    must(all(a.id==b.id and a.holder==b.holder and a.bound==b.bound for a,b in zip(overnight.keys,held.keys)),
         "historical key fixture movement never transfers ownership")
    L.count(d,"checkpoint_serialization_round_trips")
    L.result(d,"custody_continuity","rest_after_hand_rehearsal","captured_same_owner_key_in_pocket",
             "typed_checkpoint_only","captured_same_owner_key_in_pocket")
    return ordinary,held,overnight

def save_day(d,L,ordinary,held):
    for label,state in (("pocket_round_trip",ordinary),("held_round_trip",held)):
        encoded=snapshot(state);new=restore(encoded)
        must(encoded==snapshot(state) and new.keys==state.keys and new.cars==state.cars and new.revision==state.revision+1,
             "synthetic stable identities, same holder/slot, fresh epoch")
        L.count(d,"checkpoint_serialization_round_trips")
        L.result(d,"save_fixture",label,"identities_and_slot_stable_prior_witness_invalid","typed_checkpoint_only",
                 "identities_and_slot_stable_prior_witness_invalid")
    good=strict_json(snapshot(ordinary))
    def case(label,change,expect):
        q=deepcopy(good);change(q)
        try:restore(canon(q))
        except Refused as err:
            must(str(err)==expect,"save malformed reason "+label+": "+str(err))
            got=str(err)
        else:raise Refused("corrupt fixture checkpoint accepted "+label)
        must(good==strict_json(snapshot(ordinary)),"failed checkpoint altered input")
        L.count(d,"checkpoint_negative_parses")
        L.result(d,"save_fixture",label,expect,"typed_checkpoint_only",got)
    case("duplicated_key",lambda q:q["keys"].__setitem__(1,dict(q["keys"][0])),"unique_fixture_key")
    case("silent_owner_swap",lambda q:q["keys"][0].update(holder=OWNERS[1]),"one_owner_exact_key_and_slot")
    case("one_key_rebound_to_second_vehicle",lambda q:q["keys"][0].update(bound=VEHICLES[1]),"one_owner_exact_key_and_slot")
    case("disappearing_key",lambda q:q["keys"].pop(),"fixture_version_and_scope")
    case("universal_key_slot",lambda q:q["keys"][1].update(slot="universal"),"one_owner_exact_key_and_slot")
    case("duplicate_vehicle",lambda q:q["cars"].__setitem__(1,dict(q["cars"][0])),"unique_fixture_vehicle")
    case("swap_plates",lambda q:q["cars"][0].update(plate=PLATES[1]),"exact_fictional_registry_and_slot")
    case("two_cars_same_bay",lambda q:q["cars"][0].update(bay=BAYS[1]),"exact_fictional_registry_and_slot")
    case("key_ref_injected_into_owner_inventory",lambda q:q["keys"][1].update(authorize=True),"exact_fixture_key_fields")
    case("actual_save_schema_not_induced",lambda q:q.update(schema="orom.stock.save"),"fixture_version_and_scope")
    case("bool_is_not_revision_int",lambda q:q.update(revision=True),"fixture_version_and_scope")
    case("untyped_live_object",lambda q:q["cars"][0].update(id={"scope":"game"}),"vehicle_field_types")
    case("stale_invalid_generation",lambda q:q.update(revision=0),"fixture_version_and_scope")
    try:restore(snapshot(ordinary).replace(b'"fixture_only":true',b'"fixture_only":true,"fixture_only":true'))
    except Refused as e:must(str(e)=="duplicate_json_field","strict duplicate key")
    else:raise Refused("duplicate JSON field accepted")
    L.count(d,"checkpoint_negative_parses")
    L.result(d,"save_fixture","duplicate_json_field", "duplicate_json_field","typed_checkpoint_only","duplicate_json_field")

@dataclass(frozen=True,slots=True)
class Itinerary:
    day:int
    actor:str
    slot:str
    last_minute:int

@dataclass(frozen=True,slots=True)
class WaypointWitness:
    day:int
    actor:str
    minute:int
    origin:str
    target:str
    route_claim:str
    observed_here:bool

def checkpoint(i,w):
    # This folds explicitly supplied fictional observations into a tiny
    # transcript. A positive advice object cannot create an arrival.
    if (type(w) is not WaypointWitness or not plainint(w.day,1,DAYS) or not plainint(w.minute,0,1439) or
        w.day!=i.day or w.actor!=i.actor or w.minute<=i.last_minute or w.origin!=i.slot):
        return i,"stale_or_wrong_checkpoint_scope"
    hops={"home_observed":"public_outdoor_observed","public_outdoor_observed":"home_observed"}
    if hops.get(i.slot)!=w.target:return i,"no_private_transfer_or_unknown_target"
    if w.route_claim!="fixture_clear" or w.observed_here is not True:return i,"held_moving_or_blocked_without_arrival"
    return Itinerary(i.day,i.actor,w.target,w.minute),"record_only_arrival_fixture"

def itinerary_day(d,L,P,c,previous):
    a,b="bog_said","bog_zebo"; minute0=370;site="bogiston"; public="bogiston_tea_yard_0_0";home=c.residents[a].roster_home
    must(previous is None if d==1 else previous.day==d-1 and previous.actor==a and previous.slot=="home_observed",
         "no invented next-day home after failed return")
    i=Itinerary(d,a,"home_observed",minute0)
    table=[]
    def rec(case,want,got,notes=None):
        L.result(d,"itinerary",case,want,"synthetic_scenario_oracle",got,notes)
    def event(w,case,expected):
        nonlocal i
        prior=i; i,code=checkpoint(i,w)
        if code!="record_only_arrival_fixture":must(i is prior,"no pretend transition")
        table.append([w.minute,prior.slot,i.slot,code])
        L.count(d,"ordered_itinerary_witness_evaluations")
        rec(case,expected,code)
    rec("home_from_previous_fictional_day","same_documented_home_checkpoint","same_documented_home_checkpoint")
    other_state=WaypointWitness(d,a,801,"home_observed","private_guest_bed","fixture_clear",True)
    event(other_state,"invitation_cannot_add_private_guest_checkpoint","no_private_transfer_or_unknown_target")
    event(WaypointWitness(d,a,820,"home_observed","public_outdoor_observed","fixture_blocked",False),
          "no_arrival_when_contact_route_blocked","held_moving_or_blocked_without_arrival")
    event(WaypointWitness(d,a,855,"home_observed","public_outdoor_observed","fixture_clear",False),
          "clear_route_claim_alone_is_not_arrival","held_moving_or_blocked_without_arrival")
    event(WaypointWitness(d,a,865,"home_observed","public_outdoor_observed","fixture_clear",True),
          "separate_public_checkpoint_current","record_only_arrival_fixture")
    def atm(minute):
        return P.Moment("fixture_lr125_itinerary",d,d*86400+minute*60,site)
    now=atm(i.last_minute)
    con=P.Contact(now,a,b,public,2.4,True,True,True,True,True)
    greet=L.social(d,P,c,P.Request("visit",a,b,public),P.Frame(now,contact=con))
    must(i.slot=="public_outdoor_observed" and greet.status=="advice","kin visit from independent checkpoint")
    rec("family_visit_reference_not_a_route","invited_public_meet_fixture",greet.reason,"old detached household-policy result on a separately supplied abstract observation")
    event(WaypointWitness(d-1,a,1010,"public_outdoor_observed","home_observed","fixture_clear",True),
          "stale_previous_day_return_cannot_move_observation","stale_or_wrong_checkpoint_scope")
    later=atm(1012)
    premature=L.choose(d,P,c,P.Needs(a,False,True,True),P.Frame(later,access=P.OwnAccess(later,a,home,False,False)))
    rec("unobserved_home_under_weather_cannot_create_arrival","current_local_access_unproven",premature.reason)
    event(WaypointWitness(d,a,1012,"public_outdoor_observed","home_observed","fixture_blocked",False),
          "home_checkpoint_remains_unproved_when_blocked","held_moving_or_blocked_without_arrival")
    event(WaypointWitness(d,a,1055,"public_outdoor_observed","home_observed","fixture_clear",True),
          "confirmed_independent_return_not_teleport","record_only_arrival_fixture")
    settled=atm(i.last_minute)
    approved=L.choose(d,P,c,P.Needs(a,False,True,True),P.Frame(settled,access=P.OwnAccess(settled,a,home,True,True)))
    rec("advice_after_return_proof","own_familiar_home_fixture",approved.reason,table)
    return i

def stress(L,P,A,c):
    profile={}
    for site in P.SITES:
        actors=tuple(sorted(k for k,v in c.stock_homes.items() if v.site==site))
        must(len(actors)==6,"capped local group")
        m=P.Moment("fixture_lr125_stress",7,1234,site)
        occ=tuple(A.Presence(m,k,"own_home",c.residents[k].roster_home) for k in actors)
        intents=tuple(A.Intent(m,k,P.Frame(m),True,False,False) for k in actors)
        for n in (1,2,6,7):
            batch=occ[:n] if n<=6 else occ+(occ[0],)
            plans=intents[:n] if n<=6 else intents+(intents[0],)
            answer=L.presence(0,A,c,m,batch,plans,False)
            wanted="reviewed_fixture" if n<=6 else "hold_snapshot"
            label=site+"_submitted_"+str(n)
            profile[label]={"submitted":n,"decisions":len(answer.decisions),"result":answer.status}
            L.result(0,"budget",label,wanted,"old_detached_policy",answer.status,"No engine or elapsed timing metric.")
    return profile

def permutation_checks(L):
    s=fleet(1);m=1
    looks=(sight(s,0,m),sight(s,1,m))
    for flags in product((True,False),repeat=4):
        a,b,c,d=flags
        templates=(replace(looks[0],legible=a,local=b),replace(looks[1],legible=c,local=d))
        outs=[]
        for order in permutations(templates):
            p=examine(s,m,order,L,0)
            outs.append(p)
        must(all(p.candidate is None for p in outs),"mixed visual ambiguity never upgrades to one right")
        L.count(0,"ambiguous_or_missing_evidence_orderings",len(outs))
    L.result(0,"vehicle","ambiguous_visual_subset_permutations",32,"synthetic_scenario_oracle",L.budget["ambiguous_or_missing_evidence_orderings"])
    for mode in FUTURE_LR125_PRODUCERS:
        got=future_admission_stamp(mode,sha(mode.encode()))
        L.result(0,"integration",mode,"pending_exact_LR125_peer_and_authority_binding","cross_cut_hold",got)

def predecessor(a):
    p=a.shared/PRE_DIR; q=a.shared/SCHOOL_DIR
    m=strict_json(read(p/"freeze-manifest.json",PRE_MANIFEST))
    school=strict_json(read(q/"freeze-manifest.json",SCHOOL_MANIFEST))
    sr=strict_json(read(q/"independent-result.json",SCHOOL_REPORT))
    must(school["independent_assertions"]==744 and school["harness_non_admission_residuals"]==4 and
         school["author_manifest"]==PRE_MANIFEST and school["author_receipt"]==PRE_REPLAY and
         school["author_table"]==PRE_TABLE and school["new_producer_or_native_integration_authority"] is None,
         "match exact independent School review and no integration")
    residual=sr["boundary"]["non_admission_residuals"]
    must(len(residual)==4 and all(tag in string for tag,string in zip(
         ("Unhashable","UTF-16","equal revision","review_ready"),residual)),
         "all four exact reviewed fixture gaps, no unrelated policy change")
    for k,v in school["files"].items():
        must(type(k) is str and Path(k).name==k and len(read(q/k,v["sha256"]))==v["bytes"],
             "immutable peer file readback, never execute")
    for k,v in m["files"].items():
        must(type(k) is str and Path(k).name==k and len(read(p/k,v["sha256"]))==v["bytes"],
             "immutable predecessor file readback")
    before=read(p/"scenario-replay.json",PRE_REPLAY);prior_tsv=read(p/"scenarios.tsv",PRE_TABLE)
    data=read(p/"verify_scenarios.py",PRE_CODE)
    # Run just the exact own old engine-free harness logic, not School's
    # verifier or any new producer code. It reuses pinned #90 text only.
    x=module_from_exact(data,p/"verify_scenarios.py","lr125_scenario_v1_predecessor")
    replay=x.make(a)
    emitted=(json.dumps(replay,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False)+"\n").encode()
    cols=("day","category","case","expected","observed","evidence_class")
    table=("\t".join(cols)+"\n"+"".join("\t".join(str(r[k]) if type(r[k]) is str else canon(r[k]).decode() for k in cols)+"\n"
            for r in replay["scenarios"])).encode()
    must(emitted==before and table==prior_tsv and replay["named_case_count"]==527,"old exact same-mode JSON and TSV")
    return replay,{"v1_manifest":PRE_MANIFEST,"v1_replay":PRE_REPLAY,"v1_table":PRE_TABLE,
                   "school_exact_peer":SCHOOL_MANIFEST,"school_receipt":SCHOOL_REPORT,
                   "school_old_assertions":744,"school_four_fixture_residuals":residual}

def module_from_exact(data,p,n):
    m=types.ModuleType(n);m.__file__=str(p);sys.modules[n]=m
    exec(compile(data,str(p),"exec"),m.__dict__)
    return m

def staged_fixes(L):
    # One fresh simulated ready indication is supplied externally to the
    # test oracle, never synthesized from the persisted latch hint.
    d=1;now=600
    v=fleet(1)
    v=replace(v,cars=(replace(v.cars[0],latch_fixture="review_ready"),v.cars[1]),
              keys=(replace(v.keys[0],slot="held"),v.keys[1]))
    raw=snapshot(v)
    left,right,third=(restore(raw) for _ in range(3))
    must(left.revision==right.revision==third.revision==v.revision+1 and snapshot(left)==snapshot(right)==snapshot(third) and
         len({id(x.lineage) for x in (v,left,right,third)})==4,
         "same wire and revision, local unique opaque restore branches")
    must("lineage" not in strict_json(raw) and "lineage" not in strict_json(snapshot(left)),
         "opaque branch identities never leave deterministic wire")
    L.count(0,"staged_same_wire_restore_branches",3)
    def note(case,want,seen,reason=None):
        L.result(0,"fixture_v11",case,want,"typed_checkpoint_only",seen,reason)
    note("serializable_state_equal_branch_tokens_distinct",True,snapshot(left)==snapshot(right) and left.lineage is not right.lineage,
         "Same-process fixture lineage not a native session or mutable graph authority.")
    def get_q(state,want_ready=False):
        ob=sight(state,0,now);view=examine(state,now,(ob,),L,0)
        key=Custody(d,state.revision,now,OWNERS[0],KEYS[0],"held",True,state.lineage)
        lead=LatchWitness(state.lineage,d,state.revision,now,OWNERS[0],VEHICLES[0],True) if want_ready else None
        return Intent(OWNERS[0],"start_review",VEHICLES[0],view,key,"preview_stage_a",lead)
    q=get_q(left,True)
    def check(case,state,req,want):
        old=snapshot(state);out=preview(state,now,(req,),L,0)
        must(old==snapshot(state) and len(out)==1 and out[0].effect is False,"typed access rehearsal never executes")
        note(case,want,out[0].code)
    for t in ([VEHICLES[0]],{"vehicle":VEHICLES[0]},None,1,False):
        check("malformed_resource_"+type(t).__name__,left,replace(q,resource=t),"batch_untyped_duplicate_or_foreign")
    check("start_left_separate_fresh_latch_fixture",left,q,"owner_key_identity_preview_only")
    check("same_byte_restore_sibling_entire_prepared_preview_held",right,q,"identity_snapshot_no_longer_current")
    check("third_equal_restore_also_holds",third,q,"identity_snapshot_no_longer_current")
    check("sight_reissued_on_right_custody_from_left_held",right,replace(q,visual=get_q(right).visual),"owner_absent_or_custody_not_current")
    check("both_right_identity_and_custody_left_latch_held",right,replace(get_q(right),latch=q.latch),"separate_start_precondition_missing")
    check("no_new_latch_despite_serialized_ready_hint_held",right,get_q(right),"separate_start_precondition_missing")
    check("right_new_independent_latch_fixture_preview_only",right,get_q(right,True),"owner_key_identity_preview_only")
    check("wrong_vehicle_latch_held",left,replace(q,latch=replace(q.latch,vehicle=VEHICLES[1])),"separate_start_precondition_missing")
    check("wrong_owner_latch_held",left,replace(q,latch=replace(q.latch,actor=OWNERS[1])),"separate_start_precondition_missing")
    check("stale_latch_tick_held",left,replace(q,latch=replace(q.latch,clock_sample=now-1)),"separate_start_precondition_missing")
    check("stale_latch_revision_held",left,replace(q,latch=replace(q.latch,revision=left.revision-1)),"separate_start_precondition_missing")
    check("latch_boolean_is_exact_not_numeric_one",left,replace(q,latch=replace(q.latch,observed_ready=1)),"separate_start_precondition_missing")
    check("entry_does_not_inherit_start_latch",right,replace(get_q(right),operation="entry_review"),"owner_key_identity_preview_only")
    check("custody_with_missing_branch_is_held",left,replace(q,custody=replace(q.custody,lineage=None)),
          "owner_absent_or_custody_not_current")
    seen=q.visual.observation
    stale_view=Perception(q.visual.verdict,q.visual.candidate,replace(seen,lineage=None))
    check("sight_without_branch_cannot_be_used",left,replace(q,visual=stale_view),"identity_snapshot_no_longer_current")
    another=restore(snapshot(left))
    check("repeated_rev_advance_requires_fresh_independent_latch",another,get_q(another),"separate_start_precondition_missing")
    check("old_scope_held_also_after_revision_advance",another,q,"identity_snapshot_no_longer_current")
    parsed=strict_json(raw); txt=raw.decode("utf-8")
    cold=tuple((case,wire) for case,wire in (
       ("white_space_does_not_create_new_wire",b" "+raw+b"\n"),
       ("pretty_equivalent_UTF8_is_noncanonical",json.dumps(parsed,indent=2,ensure_ascii=False).encode("utf-8")),
       ("UTF16_BOM_denied",txt.encode("utf-16")),
       ("UTF16_LE_without_BOM_denied",txt.encode("utf-16-le")),
       ("UTF8_BOM_denied",bytes((239,187,191))+raw),
       ("same_fields_reverse_key_order",json.dumps(dict(reversed(list(parsed.items()))),separators=(",",":")).encode("utf-8")),
       ("overflow_numeric_spelling_not_a_typed_wire",b'{"day":1e400}'),
       ("nested_non_fixture_surface_held",b"["*128+b"]"*128),
       ("semantic_escape_alternative_noncanonical",raw.replace(b'sim125_car_a',b'sim125_car_\\u0061',1))))
    for case,data in cold:
        try:restore(data)
        except Refused as e:
            expected="exact_fixture_checkpoint_fields" if case=="nested_non_fixture_surface_held" else "noncanonical_fixture_wire"
            note(case,expected,str(e))
        else:raise Refused("alternate encoding or typed surface accepted")
    try:restore(canon(parsed|{"lineage":"sim125_forged_serialized_lineage"}))
    except Refused as e:
        note("reject_wire_injected_lineage","exact_fixture_checkpoint_fields",str(e))
    else:raise Refused("opaque in-process lineage cannot persist")
    note("newly_observed_identity_and_custody_only_still_not_an_actuator",True,all(x is False for x in ALL_EFFECTS.values()))

def make(a,prior):
    P,A,G,E,c,provenance=inputs(a.shared,a.stock_git,a.roster)
    D=prior_cost(a.shared)
    L=Ledger()
    car_state=None; itinerary_state=None
    for day in range(1,DAYS+1):
        itinerary_state=itinerary_day(day,L,P,c,itinerary_state)
        visit,kin=social_day(day,L,P,A,c)
        garden=garden_day(day,L,G)
        transport=old_transport(day,L,E)
        ordinary,held,car_state=vehicle_day(day,L,kin,transport,garden,car_state)
        must(visit.status=="advice" and visit.as_record()["effects"]["may_transfer_property"] is False,"social positive cannot cross property authority")
        save_day(day,L,ordinary,held)
    matrix=stress(L,P,A,c);permutation_checks(L)
    must(L.rows==prior["scenarios"],"every original LR125 scenario row unchanged")
    staged_fixes(L)
    by_level=Counter(x["evidence_class"] for x in L.rows)
    must(len(L.rows)==len(L.ids) and len(L.by_day)==5 and all(x["asserted_cases"]>40 for x in L.by_day.values()),
         "meaningful multi-day scenario volume")
    explicit_authority={"future_exact_producers":FUTURE_LR125_PRODUCERS,"decision":"HOLD_SOURCE_AND_SYNTHETIC_ONLY",
                       "vehicle_expected_oracle_is_not_external_owner_policy":True,"no_cross_public_integration":True}
    return {"schema":"orom.lr125.lane6-multiday-scenario-verifier/1.1",
        "entry":"narrow School-residual correction, exact original 527 rows; four older source cuts unchanged and latest lane producers not mounted",
        "current_branch_binding":"opaque in-process only, compare identity, never serialized or declared globally unique",
        "restored_readiness_hint_requires_independent_current_latch_witness":True,
        "canonical_fixture_wire_only_utf8_exact":True,
        "inert_preview_no_runtime_authority":True,
        "owner_source_pins":provenance,"D_cost_boundary":D,"time_domain":"five invented logical 24-hour days/categories, not engine traffic",
        "scenarios":L.rows,"named_case_count":len(L.rows),"cases_by_evidence_class":dict(by_level),
        "operation_counts_by_category_never_CPU_or_FPS":dict(L.budget),
        "operation_counts_per_day":{k:dict(v) for k,v in L.by_day.items()},"site_budget_probes":matrix,
        "end_of_five_day_abstract_observation_tape":{"day":itinerary_state.day,"slot":itinerary_state.slot,
              "both_fictional_keys_same_owners_in_ordinary_pockets":all(x.slot=="pocket" for x in car_state.keys)},
        "entry_hold":explicit_authority,"all_effects":ALL_EFFECTS}

def main():
    p=ArgumentParser(description=__doc__)
    p.add_argument("--shared",type=Path,required=True);p.add_argument("--stock-git",type=Path,required=True)
    p.add_argument("--roster",type=Path,required=True);p.add_argument("--table",action="store_true")
    a=p.parse_args()
    must(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    for k in ("shared","stock_git","roster"):setattr(a,k,getattr(a,k).absolute())
    prior,pins=predecessor(a)
    result=make(a,prior)
    result["exact_predecessor_and_independent_peer"]=pins
    if a.table:
        print("day\tcategory\tcase\texpected\tobserved\tevidence_class")
        for x in result["scenarios"]:
            print("\t".join(str(x[k]) if type(x[k]) is str else canon(x[k]).decode() for k in
                ("day","category","case","expected","observed","evidence_class")))
    else:print(json.dumps(result,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))

if __name__=="__main__":
    try:main()
    except (ValueError,TypeError,IndexError,KeyError,AttributeError,OSError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr);raise SystemExit(2)
