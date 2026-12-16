#!/usr/bin/env python3
"""Exact detached school staffing/attendance source replay; no native engine."""
import argparse
from collections import Counter
from copy import deepcopy
from dataclasses import asdict,replace
from hashlib import sha1,sha256
from itertools import product
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT))
import school_pilot as A

S=ROOT.parent
LOCAL=S/'orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project'
GIT=S/'orom-lr102-inventory-peer/work/orom.bare'
ROSTER=S/'orom-lr106-housing-chekal/inputs/roster.v1.json'
CIVIC=S/'orom-lr106-civic-services/civic-sites-v2'
CIVIC_PEER=S/'orom-lr106-civic-v2-peer/independent-civic-v2.json'
SHAPE=S/'orom-lr116-school-v1.3'
SHAPE_PEER=S/'orom-lr116-school-v1.3-continue-peer'
HOUSING=S/'orom-lr106-housing-debland/debland-v1'
BAKE=S/'orom-lr118-bakery-service-pilot'
CLINIC=S/'orom-lr118-clinic-staffing-source'
CIVIC_PEER_SHA='caf0bbda7491b954f480fc937479e3e76a09499905a148bbb10b42188462e890'
SHAPE_MAN='30980fa08475d5065875dead0832bc5e77afefa4950c504177f910c2d7e0e470'
SHAPE_PEER_SHA='2f160b2c69abcda6c9ba2591f58f83e68ea6e85cd7b86850da96ef4ddb731663'
SHAPE_PEER_SUM='7304050bf68341d26090a392878a621a43aa37a3674eed1a4865b7efee91d505'
SIBLINGS={
 BAKE:'565bf395046a45f50968191a0f6d7181d2717a564e6932f8ad39186c2af54002',
 CLINIC:'b576d007ba0c7e630d173649e3bf7e75f5aacf7d0e32b3e4f2dbb4b2ff500a15'}
RAW_PINS={
 'game/village_layout.gd':('51d23fb132b98c6f70a0fb399bcb321d4ed03a45','6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce'),
 'game/village_residents.gd':('ea66f577fcf5b2c1a9b21f68c43986a7bd81bbe6','101834a48c531c18b87f187f695059cbb1d9a1e758e7a0acb7298fed1f84a9f8'),
 'game/rural_profiles.gd':('8b47994b494d00da86306b1e89550546bb50d8bc','e70f8d558968cde63727e885c5276b914553271f35dc08fdde4c4b195d47715d'),
 'game/rural_layout.gd':('9365c7a890a4db64a0b497e1300f4cdf64c15c48','f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9'),
 'game/rural_life.gd':('cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5','db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea'),
 'game/world_stream.gd':('0ec8e897c6fb3c7a369306ac3473b4e7e3e6530c','2a56e325dcd5108c51394f37bce8a72851a43f61dcdec29d5cfdc6d98c9b1351')}
CHECKS=[]
def need(ok,label):
    if not ok:raise ValueError(label)
def check(label,ok):
    need(ok,label);CHECKS.append(label)
def sha(b):return sha256(b).hexdigest()
def oid(b):return sha1(("blob %s\0"%len(b)).encode()+b).hexdigest()
def exact(p,h=None,g=None):
    need(p.is_file() and p.resolve()==p.absolute(),"exact direct source")
    b=p.read_bytes()
    need((h is None or sha(b)==h) and (g is None or oid(b)==g),"changed "+p.name)
    return b
def git(*args):
    return subprocess.check_output(["git","--no-replace-objects","--git-dir",str(GIT),*args],
         env={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"})
def exact_files(root,manifest_hash,key):
    m=json.loads(exact(root/'freeze-manifest.json',manifest_hash))
    for n,e in m[key].items():need(len(exact(root/n,e['sha256']))==e['bytes'],"length lock "+n)
    return m

def evidence(run_archives=True):
    check("Exact LR118 owner acknowledgment, detached school/public shape pointers and stock tree",
          A.OWNER=="581417ae9a2ee74cf9ee2a1ce651c755d609f1cd" and A.OWNER_BLOB=="07055a69bb9c6cb1a373de87093db454b3e4b159"
          and A.BUNDLE_ACK=="98699d0f50f181c8180e4357a6b0b254af33b0be" and
          A.DETACHED_SITE_COMMIT=="6d1e63b2bcab3c3ec841af2a341c4b5839821be7" and A.PROBE_COMMIT=="24e8d79a49f5cec8d5fde2e818096d54e4fc641b"
          and A.BASE=="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1" and A.TREE=="c22088d6472efbd1a9651ac522fd330dc6aa524b"
          and git("rev-parse",A.BASE+"^{tree}").decode().strip()==A.TREE)
    stock={}
    for f,(blob,h) in RAW_PINS.items():
        b=git("cat-file","blob",A.BASE+":"+f)
        check("Exact local read and immutable git object "+f,b==exact(LOCAL/f,h,blob) and git("ls-tree",A.BASE,"--",f)==f"100644 blob {blob}\t{f}\n".encode())
        stock[f]=b.decode()
    src=exact(ROSTER,'5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298','7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0')
    roster=json.loads(src)
    independent_roster=json.loads(exact(S/'orom-lr106-resident-routine-v2/handoff/source-lock.json',
      '3415457038a965e16121a379963d6c13b258f45acee0315d50333dca898de19d'))["related_source_inputs"]["roster"]
    check("Exact a627ebdb historical roster anchored by SHA-256 and Git blob ID",
          independent_roster["public_commit"]==A.ROSTER_COMMIT=="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e" and
          sha(src)==A.ROSTER_SHA and oid(src)==independent_roster["git_blob"]==A.ROSTER_BLOB)
    local=[(h,m) for h in roster["households"] if h["site_id"]=="chashmasor" for m in h["members"]]
    students=[(h,m)for h,m in local if m["day_role"]=="study"]
    teachers=[(h,m)for h in roster["households"]for m in h["members"]if m["day_role"]=="teaching"]
    bins=Counter(p["life_stage"] for _,p in students)
    home_bins=Counter(h["home_binding"]["state"] for h,_ in students)
    actual_homes={h["home_binding"]["home_id"] for h,_ in students if h["home_binding"]["state"]=="existing_home"}
    ids={m["id"]for h,m in students}
    all_current=set(re.findall(r'"id":"(\w+)"',stock['game/rural_profiles.gd']+stock['game/village_residents.gd']))
    check("No local teaching labels; exactly five remote labels split 3 Sarband / 2 Bogiston",
          not any(x["day_role"]=="teaching"for _,x in local) and
          Counter(h["site_id"] for h,_ in teachers)=={"sarband":3,"bogiston":2}
          and all(m["life_stage"]=="adult" and m["age_years"]>=18 for _,m in teachers))
    check("Gulnora original Sarband home_03 is not an assigned teacher; other teachers unplaced",
          {p["id"]for h,p in teachers if h["home_binding"]["state"]=="existing_home"}=={"gulnora"} and
          '"id":"gulnora","name":"Гулнора","home":"home_03"' in stock["game/village_residents.gd"]
          and A.SITE not in ''.join(stock.values()) and not A.STAFF_ASSIGNMENTS and not A.ACTUAL_SUBSTITUTE_POOL)
    check("Local study labels have exact ages, stage, home-reference and template counts",
          len(local)==54 and len(students)==26 and (min(x["age_years"]for _,x in students),max(x["age_years"]for _,x in students))==(6,17)
          and bins=={"child":15,"adolescent":11} and home_bins=={"existing_home":6,"awaiting_placement":20}
          and Counter(x["routine"]for _,x in students)=={"school_am":19,"school_pm":7} and actual_homes==A.STOCK_HOUSES)
    check("Children in existing homes still have no stock body or attendance role",
          not ids&all_current and not A.STUDENT_ENROLMENTS and
          all('"id":"%s"'%k in stock['game/rural_layout.gd'] for k in actual_homes))
    check("Historical AM/PM start and end from exact routine transitions; no actual class calendar",
          roster["routine_templates"]["school_am"][2:4]==[[465,"learn","school"],[780,"play","home_yard"]] and
          roster["routine_templates"]["school_pm"][3:5]==[[720,"learn","school"],[1080,"family","home"]] and
          A.BLOCKS=={"school_am":(465,780),"school_pm":(720,1080)})
    hdata=exact(HOUSING/'game/lr106_debland_housing/debland_housing_v1.json',
                '808c839978822bfc5567c0215b97268aa44d94231162d93c6316a96903193254')
    hp=json.loads(hdata)
    he=json.loads(exact(HOUSING/'handoff/evidence.json','abb7cad1f376ce5bbf9d4f4db43e4f8bbb501e2972a5778cf12c6e2495489dc0'))
    draft_beds={d['resident_id'] for h in hp['plots'] for d in h['beds'] if d['resident_id']in ids}
    check("Four pupil p033/p034 proposals have source beds but no adoption or active movement",
          {h["plot_key"]for h in hp["plots"]}=={"p033","p034"} and hp["never_mount"] and not he["native_engine_used"] and
          not he["runtime_home_map_or_save_registration"] and len(draft_beds)==4 and
          all(h["home_binding"]["state"]=="awaiting_placement"for h,p in students if p["id"]in draft_beds))
    peer=json.loads(exact(CIVIC_PEER,CIVIC_PEER_SHA))
    for n,h in peer["candidate_allowlist_sha256"].items():exact(CIVIC/n,h)
    plan=json.loads(exact(CIVIC/'game/lr106_civic_dry/school_source_route.json',A.SITE_PLAN_SHA))
    p=plan["school_proposal"];s=peer["school"]
    check("Independent Débland school geometry/board source accepted, not mounted or staffed",
          peer["verdict"]=="EXACT_DRY_SCHOOL_RESERVATION_AND_INERT_TAJIK_BOARD_SOURCE_ACCEPTED__CLINIC_FEEDER_AND_NATIVE_SHAPE_AUTHORITY_HOLD"
          and not any(plan["capabilities"].values()) and peer["no_real_terrain_support_scene_mount_or_native_placement"] and
          p["id"]==A.SITE and p["village"]==A.VILLAGE and p["label"]==A.NAME_TG and tuple(p["root"])==A.ROOT_XYZ==tuple(s["root_xyz"])
          and tuple(s["door_xyz"])==A.DOOR_XYZ and tuple(s["board_xyz"])==A.BOARD_XYZ and s["incoming_restore_wall_hold"])
    check("Both school cells, cover, near gates, final stock gravel and 08:00–15:30 author window unchanged",
          tuple(p["open"])==A.BOARD_HOURS and p["required_physical_cells_xz"]==s["physical_cells"]==[list(v)for v in A.PHYSICAL_CELLS]
          and tuple(p["area_probe_center_xyz"])==A.COVER_CENTER and p["area_probe_radius_m"]==A.COVER_RADIUS_M
          and p["region_keep_near_radius_m"]==A.OBSERVER_NEAR_M and p["maximum_observer_offset_m"]==A.OBSERVER_DRIFT_M
          and tuple(p["unchanged_stock_gravel_link_world_xyz"][-1])==A.STOCK_GRAVEL_LOOP)
    gate=exact(CIVIC/'game/lr106_civic_dry/school_dry_gate.gd','f4141c706a6f1d484b89911d3095678b9ac9cf077fa2fa72ee70295550f6e4a6').decode()
    check("Typed sample day is bounded, half-open timetable output is not attendance",
          'day >= 100000' in gate and 'minute < 480 or minute >= 930' in gate
          and 'func _shelter() -> bool:return rain>.08 or wind>.73 or fog>.55' in stock['game/rural_life.gd'])
    m=exact_files(SHAPE,SHAPE_MAN,'source_files')
    h=json.loads(exact(SHAPE/'handoff.NON_RUNNABLE.json'))
    p13=json.loads(exact(SHAPE_PEER/'independent-school-v1.3.json',SHAPE_PEER_SHA))
    for line in exact(SHAPE_PEER/'SHA256SUMS',SHAPE_PEER_SUM).decode().splitlines():
        digest,name=line.split()
        exact(SHAPE_PEER/name,digest)
    check("Exact shape v1.3 manifest and independent narrow hold prove no adoption/service/all-layer route",
          m['source_files']['fixture/school_physical_shape_probe.gd']['sha256']==A.PROBE_SHA==p13['frozen_sources']['author_fixture']
          and h['owned_world_probes']==33 and 'mask 1' in h['physical_observation_scope'] and
          not m['native_engine_started'] and not any(h['actual_capabilities'].values()) and
          not p13['native_authority'] and p13['decision']=='ACCEPT_NARROW_JOINT_NAME_SNAPSHOT_ONLY__NATIVE_AND_ATOMIC_SCOPE_HELD')
    for path,hv in SIBLINGS.items():
        ms=json.loads(exact(path/'freeze-manifest.json',hv))
        for n,f in ms["files"].items():need(len(exact(path/n,f["sha256"]))==f["bytes"],"siblings unchanged")
        check("Exact other LR118 increment left untouched "+path.name,True)
    if run_archives:
        opts='-IOB' if sys.flags.optimize else '-IB'
        for path,test,result in ((SHAPE,'test_school_probe_v13.py','source-replay.json'),
                                 (SHAPE_PEER,'review_school_v13.py','independent-school-v1.3.json')):
            bytes_out=subprocess.check_output([sys.executable,opts,str(path/test)],cwd=path,timeout=80)
            check("Archived source-only v1.3 result replayed "+test,bytes_out==exact(path/result))
    return src,{"stock_git_sha_locks":RAW_PINS,"dry_detached_public_pointer":A.DETACHED_SITE_COMMIT,
          "shape_public_pointer":A.PROBE_COMMIT,"public_detached_pointers_parent_supplied_not_fetched":True,
          "v1_3_manifest":SHAPE_MAN,"v1_3_independent_source_result":SHAPE_PEER_SHA,"old_dry_geometry_peer":CIVIC_PEER_SHA,
          "approved_native_role_or_seat":None,"source_local_roles":{"pupil":26,"teacher":0},
          "global_teaching_labels_only":len(teachers),"held_housing_proposed_bed_rows_not_used_to_enroll":len(draft_beds)}

STAMP=A.fixture_stamp(7,98,11)
AM="cha_family_01_n03"
PM="cha_family_01_n01"
HELD="p033_n02"
GUL="gulnora"

def cell(k,**edits):
    base_n=100*k[0]+k[1]
    return dict(key=list(k),frame=98,ready_frame=97,grid_m=2.,lod=0,physics=True,visual=True,body_rid=base_n,shape_rid=base_n+40)|edits

def access(**edits):
    return dict(actor_distance_m=12.,primary_offset_m=1.,cover_ready=True,cover_center=list(A.COVER_CENTER),
                cover_radius_m=12.,cells=[cell(k)for k in A.PHYSICAL_CELLS],path_boundary="fixture_clear",scope="fixture_only")|edits

def report(p=AM,**edits):
    refs={AM:("cha_family_01",9,"student","school_am"),PM:("cha_family_01",17,"student","school_pm"),
          HELD:("household_p033",15,"student","school_pm"),GUL:("family_03",39,"teacher","paid_day"),
          "p027_n01":("household_p027",39,"teacher","paid_day")}
    f,n,q,b=refs[p]
    return dict(id=p,school_id=A.SITE,family=f,age=n,role=q,block=b,presence="reported_arrival")|edits

def packet(s=STAMP,**edits):
    return dict(schema=A.SCHEMA,stock=A.BASE,roster=A.ROSTER_SHA,shape_probe=A.PROBE_SHA,stamp=asdict(s),minute=730,
                closure="no_fixture_closure_reported",weather=dict(rain=0.,wind=.28,fog=0.),
                access=access(),reports=[],substitute_candidate=None)|edits

def safe(r):
    return (not r["current_school_mounted"] and not r["current_school_open"] and
            r["teacher_confirmed"]==r["attendance_confirmed"]==r["lessons_or_grades_recorded"]==0 and
            not any(v for k,v in r.items() if k.startswith("may_")) and not r["real_identities_processed"])

def exercises(raw):
    P=A.SchoolPilot(raw)
    def assess(**edits):return P.evaluate(STAMP,packet(**edits))
    sample=packet(reports=[report(),report(PM),report(HELD),report(GUL)],substitute_candidate=GUL)
    saved=deepcopy(sample);reads=[]
    positive=P.read(STAMP,lambda:STAMP,lambda:reads.append(1) or sample)
    check("Recognized child/adolescent source windows and nonlocal teacher label produce safe exact reference only",
          positive==P.evaluate(STAMP,sample) and reads==[1] and sample==saved and safe(positive) and
          positive["status"]=="reference_window_but_no_assigned_staff_or_enrollees" and
          positive["time"]["overlap_without_room_or_staff_resolution"] and not positive["staff_assignments"]
          and not positive["enrolments"] and all(r.get("counts_as_attendance",False) is False for r in positive["reports"]))
    child,teen,proposed,worker=positive["reports"]
    check("Age-aware source child and adolescent roles, no stock beds or travel from an existing family",
          child["age"]==9 and child["life_stage"]=="child" and teen["age"]==17 and teen["life_stage"]=="adolescent"
          and child["source_home_evidence"]==teen["source_home_evidence"]=="original_stock_household_not_child_body_or_bed"
          and child["stock_child_body_or_own_bed"] is None and teen["stock_child_body_or_own_bed"] is None
          and positive["scope"]["no_child_transport"])
    check("Held p033 proposed bed remains unadopted even under perfect-shaped fixture arrival",
          proposed["source_home_ref"]=="p033" and proposed["source_home_evidence"]=="placement_unresolved_no_household_route"
          and proposed["stock_child_body_or_own_bed"] is None and proposed["reconciled_current_school_assignment"] is None)
    check("Stock Gulnora and remote candidate are neither present staff nor automatic substitutes",
          worker["roster_village"]=="sarband" and worker["source_home_ref"]=="home_03" and
          not worker["counts_as_present_staff"] and positive["substitute"]["candidate"]==GUL and
          not positive["substitute"]["automatically_assigned"] and not positive["actual_substitute_pool"])
    for tick in (0,464,465,479,480,539,540,719,720,779,780,929,930,1049,1050,1079,1080,1439):
        r=assess(minute=tick,reports=[report(),report(PM),report(GUL)])
        check("Exact original timetable at "+str(tick),r["time"]["within_authored_board_window"] is (480<=tick<930)
              and r["time"]["overlap_without_room_or_staff_resolution"] is (720<=tick<780) and safe(r))
        check("Original minor generic/wider windows clipped to board independently "+str(tick),
              (r["reports"][0]["state"]=="reported_arrival_not_attendance_or_enrollment") is (480<=tick<780)
              and (r["reports"][1]["state"]=="reported_arrival_not_attendance_or_enrollment") is (720<=tick<930)
              and r["reports"][2]["inside_generic_work_template_window"] is (540<=tick<1050))
    for closure,want in (("unknown","closure_state_unknown"),("fixture_local_pause","fixture_closure_reported"),
                         ("no_fixture_closure_reported","reference_window_but_no_assigned_staff_or_enrollees")):
        r=assess(closure=closure,reports=[report()])
        check("Unknown versus explicit fixture closure are distinct "+closure,r["status"]==want and safe(r))
    for wx,threshold in (("rain",.08),("wind",.73),("fog",.55)):
        for delta in (-.000001,0,.000001):
            raw_w=dict(rain=0.,wind=0.,fog=0.);raw_w[wx]=threshold+delta
            r=assess(weather=raw_w)
            check("Exact stock shelter threshold "+str((wx,delta)),
                  (r["status"]=="hold_unknown_weather_or_shelter") is (delta>0) and safe(r))
    check("Absent weather never imagines safe attendance",assess(weather=None)["status"]=="hold_unknown_weather_or_shelter")
    for a,want in ((access(actor_distance_m=38.,primary_offset_m=4.),"dry_access_fields_consistent_but_not_native"),
                   (access(actor_distance_m=38.001),"hold_outside_observer_or_required_cells_missing"),
                   (access(primary_offset_m=4.001),"hold_outside_observer_or_required_cells_missing"),
                   (access(actor_distance_m=77),"hold_outside_observer_or_required_cells_missing"),
                   (access(actor_distance_m=None),"hold_unknown_actor_observer_or_cover"),
                   (access(primary_offset_m=None),"hold_unknown_actor_observer_or_cover"),
                   (access(cover_ready=False),"hold_unknown_actor_observer_or_cover"),
                   (access(cover_ready=None),"hold_unknown_actor_observer_or_cover"),
                   (access(cells=[cell(A.PHYSICAL_CELLS[0])]),"hold_outside_observer_or_required_cells_missing"),
                   (access(cells=[cell(A.PHYSICAL_CELLS[0],frame=97),cell(A.PHYSICAL_CELLS[1])]),"hold_stale_or_not_ready"),
                   (access(cells=[cell(A.PHYSICAL_CELLS[0],ready_frame=98),cell(A.PHYSICAL_CELLS[1])]),"hold_stale_or_not_ready"),
                   (access(cells=[cell(A.PHYSICAL_CELLS[0],physics=False),cell(A.PHYSICAL_CELLS[1])]),"hold_not_exact_lod0_visible_physical_fixture"),
                   (access(cells=[cell(A.PHYSICAL_CELLS[0],visual=False),cell(A.PHYSICAL_CELLS[1])]),"hold_not_exact_lod0_visible_physical_fixture"),
                   (access(cells=[cell(A.PHYSICAL_CELLS[0],grid_m=4.,lod=1),cell(A.PHYSICAL_CELLS[1])]),"hold_not_exact_lod0_visible_physical_fixture"),
                   (access(cells=[cell(A.PHYSICAL_CELLS[0],grid_m=8.,lod=2),cell(A.PHYSICAL_CELLS[1])]),"hold_not_exact_lod0_visible_physical_fixture"),
                   (access(path_boundary="unknown"),"hold_unknown_or_blocked_path"),
                   (access(path_boundary="blocked"),"hold_unknown_or_blocked_path")):
        r=assess(access=a)
        check("School access staged gate, no real path "+str(a),r["scope"]["access"]==want and safe(r)
              and not r["source_location"]["travel_path_authorized"])
    for person,role in ((GUL,"teacher"),(GUL,"substitute"),("p027_n01","teacher"),("p027_n01","substitute")):
        for state in A.CLAIMS:
            z=assess(reports=[report(person,role=role,presence=state)],substitute_candidate=person)
            check("Remote teaching evidence never assigns staff or substitute "+str((person,role,state)),
                  z["reports"][0]["state"]=="nonlocal_occupation_not_a_staff_or_substitute_link" and safe(z))
    for i,data in enumerate((
        dict(reports=[report(),report()]),dict(reports=[report(),report(presence="reported_absence")]),
        dict(reports=[report(),report(role="teacher")]),dict(reports=[report(role="teacher")]),dict(reports=[report(role="substitute")]),
        dict(reports=[report(GUL,role="student")]),dict(reports=[report(age=18)]),dict(reports=[report(age=True)]),
        dict(reports=[report(age=9.)]),dict(reports=[report(block="school_pm")]),dict(reports=[report(family="other")]),
        dict(reports=[report(school_id="bogiston_service")]),dict(reports=[report(id="unknown_actor")]),
        dict(reports=[report(grade=20)]),dict(reports=[report(real_name="not processed")]),dict(reports=[report(position=[251,92,1530])]),
        dict(reports=[report()]*9),dict(substitute_candidate=AM),dict(substitute_candidate=PM),
        dict(substitute_candidate="local_outsider"),dict(substitute_candidate={"source":"rank","staff":True}),
        dict(minute=True),dict(minute=-1),dict(minute=1440),dict(closure="weekend"),dict(closure="storm_forecast"),
        dict(access=access(scope="native")),dict(access=access(cover_ready=1)),dict(access=access(cover_center=[257.1,92,1530])),
        dict(access=access(cover_radius_m=11.99)),dict(access=access(cells=[cell((14,24))])),
        dict(access=access(cells=[cell((15,24)),cell((15,24))])),
        dict(access=access(cells=[cell((15,24),shape_rid=655),cell((16,24),body_rid=655)])),
        dict(access=access(cells=[cell((15,24),shape_rid=False)])),
        dict(access=access(cells=[cell((15,24),grid_m=True)])),
        dict(weather=dict(rain=float('nan'),wind=0,fog=0)),dict(weather=dict(rain=0,wind=float('inf'),fog=0)),
        dict(weather=dict(rain=0,wind=0,fog=True)),dict(shape_probe="positive fake shape receipt"),
        dict(roster="current opaque person reading"),dict(extra_runtime_approval=True))):
        r=assess(**data)
        check("Malformed, contradictory, private or age/role-fabricated request rejected "+str(i),
              r["status"]=="invalid_or_conflicting_fixture" and "reports" not in r and safe(r))
    for field, val in (("owner","bad"),("site","clinic"),("village","bogiston"),("footprint","mist"),("profile","live"),
                       ("epoch",True),("frame",99),("day",12)):
        p=packet();p["stamp"][field]=val
        check("Stale or altered packet stamp "+field,P.evaluate(STAMP,p)["status"]=="invalid_or_conflicting_fixture")
    for field,val in (("owner","bad"),("site","clinic"),("profile","live"),("epoch",0),("frame",-1),("day",True),("day",100000)):
        outside=replace(STAMP,**{field:val});calls=[]
        r=P.read(outside,lambda:calls.append("ctx"),lambda:calls.append("payload"))
        check("Wrong initial scope not allowed to call provider "+str((field,val)),not calls and r["status"]=="not_bound_to_detached_school" and safe(r))
    for field,val in (("owner","bad"),("site","clinic"),("village","bogiston"),("footprint","other"),("profile","live"),
                      ("epoch",8),("frame",99),("day",12)):
        expect=[STAMP]
        def substit():
            expect[0]=replace(STAMP,**{field:val})
            return sample
        r=P.read(STAMP,lambda:expect[0],substit)
        check("Scope object swapped on callback "+field,r["status"]=="school_scope_changed_after_read" and not r.get("reports") and safe(r))
        mutable=replace(STAMP)
        def mutate():
            object.__setattr__(mutable,field,val);return sample
        q=P.read(mutable,lambda:mutable,mutate)
        check("Same scope object field changed on callback "+field,q["status"]=="school_scope_changed_after_read" and not q.get("reports") and safe(q))
    latest=[STAMP]
    r=P.read(STAMP,lambda:latest[0],lambda:latest.__setitem__(0,replace(STAMP)) or sample)
    check("Lookalike copied stamp after callback does not confer identity",r["status"]=="school_scope_changed_after_read")
    count=[]
    r=P.read(STAMP,lambda:count.append(1) or (STAMP if len(count)<3 else replace(STAMP)),lambda:sample)
    check("Last scope check vetoes buffered school response",r["status"]=="school_scope_changed_before_return" and count==[1,1,1] and "reports" not in r)
    inside=[]
    def reenter():
        inside.append(P.read(STAMP,lambda:STAMP,lambda:sample));return sample
    r=P.read(STAMP,lambda:STAMP,reenter)
    check("Nested sample refuses and aborts outer even when provider returns identical data",
          inside[0]["status"]=="nested_observation_refused" and r["status"]=="school_scope_changed_after_read")
    def bad():raise RuntimeError("should not expose callback exception")
    r=P.read(STAMP,lambda:STAMP,bad)
    check("Supplier failure not leaked and observer can read next clean fixture",
          r["status"]=="inert_supplier_failed" and "field" not in r and P.read(STAMP,lambda:STAMP,lambda:sample)==positive)
    for altered in (b"",raw.replace(b'"study"',b'"frame"',1),raw+b"\n",bytearray(raw)):
        try:A.SchoolPilot(altered)
        except A.Invalid:pass
        else:raise ValueError("wrong roster accepted")
    check("Changed, leading/trailing or mutable raw roster bytes are not accepted",True)
    opens=am=pm=overlap=0
    for tick in range(1440):
        r=assess(minute=tick,reports=[report(),report(PM)])
        need(safe(r),"must always hold runtime and real presence")
        opens+=r["time"]["within_authored_board_window"]
        am+=r["reports"][0]["state"]=="reported_arrival_not_attendance_or_enrollment"
        pm+=r["reports"][1]["state"]=="reported_arrival_not_attendance_or_enrollment"
        overlap+=r["time"]["overlap_without_room_or_staff_resolution"]
    check("All 1440 minute inputs: 450 board, 300 clipped AM, 210 clipped PM, 60 overlap; zero real attendance",
          (opens,am,pm,overlap)==(450,300,210,60))
    return positive,dict(every_game_minute=1440,board_open_window_minutes=opens,clipped_AM_minutes=am,clipped_PM_minutes=pm,
                         overlap_minutes_unresolved=overlap,real_attendance=0,confirmed_teachers=0)

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--selftest",action="store_true",required=True)
    ap.parse_args()
    raw,source=evidence()
    result,grid=exercises(raw)
    need(len(CHECKS)==len(set(CHECKS)),"distinct directed labels")
    print(json.dumps(dict(schema="orom.lr118.debland-school-attendance-source-replay/1",owner=A.OWNER,ack=A.BUNDLE_ACK,
           source=source,policy_sha256=sha(exact(ROOT/'school_pilot.py')),independent_review_this_cut=None,
           test_count=len(CHECKS),checks=CHECKS,grid=grid,hypothetical_positive_source_reference=result,
           actual_engine_or_native=False,school_mounted_or_released=False,J3_J4_or_other_services_modified=False),
           sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))

if __name__=="__main__":main()
