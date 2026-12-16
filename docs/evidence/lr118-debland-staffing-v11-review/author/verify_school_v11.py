#!/usr/bin/env python3
"""Read-only reproduction of frozen school v1 controls and immutable v1.1 captures."""
from copy import deepcopy
from hashlib import sha256
import importlib.util
from itertools import product
import json
from pathlib import Path
import subprocess
import sys

HERE=Path(__file__).resolve().parent
S=HERE.parent
sys.path.insert(0,str(HERE))
import school_pilot_v11 as A

V1=S/"orom-lr118-school-staffing-v1"
PEER=S/"orom-lr118-school-direct-peer-j2"
ROSTER=S/"orom-lr106-housing-chekal/inputs/roster.v1.json"
ARCHIVE={
 "v1_manifest":"f26f9904d20fbc36b12b08a4a811964baa5a5015256d33b3d5c54ec6c84c1826",
 "v1_code":"32f6e47edd18eec37ba9f06f251fa09f9c239f0e559bdf114b75246ff30d065b",
 "v1_replay":"b998bb1588c78330c814010c838bfdb396565d0f8672babd2ce78c1a3bb1d1aa",
 "peer_code":"f901a119a70bd967620124f84c7897b24854fad30b9cb8d71d9aa85ebf583218",
 "peer_replay":"ddd925c076d89f235b88ce6f5da21ec876974b29392ee7fe9e3896d6e859d193",
 "separate_help_source_manifest":"4bed3be13e8b3fb6bc94f85b11c207f60ebc88b77c419a4bb48cb4ba6e6040a8",
}
OLD_ABSENCE={
 "closure":"fixture_closure_reported","outside_time":"outside_authored_board_window",
 "rain":"hold_unknown_weather_or_shelter","path":"hold_unverified_school_access",
 "identity":"invalid_or_conflicting_fixture",
}
DIRECT=[]
PARITY=[]
REPLAYED=[]
CURRENT="reference_window_but_no_assigned_staff_or_enrollees"
STALE="fixture_payload_changed_at_terminal"


def need(ok,label):
    if not ok:
        raise ValueError(label)


def record(label,ok):
    need(label not in DIRECT and ok,label)
    DIRECT.append(label)


def exact(p,h=None):
    need(p.is_file() and p.resolve()==p,"exact file "+str(p))
    b=p.read_bytes()
    need(h is None or sha256(b).hexdigest()==h,"hash "+str(p))
    return b


def archive():
    m=json.loads(exact(V1/"freeze-manifest.json",ARCHIVE["v1_manifest"]))
    record("Five original v1 files copied nowhere and stay exact bytes",
           len(m["files"])==5 and all(len(exact(V1/n,e["sha256"]))==e["bytes"] for n,e in m["files"].items()) and
           m["files"]["school_pilot.py"]["sha256"]==ARCHIVE["v1_code"] and
           m["files"]["source-replay.json"]["sha256"]==ARCHIVE["v1_replay"])
    previous=exact(V1/"source-replay.json",ARCHIVE["v1_replay"])
    verifier=PEER/"review.py"
    exact(verifier,ARCHIVE["peer_code"])
    peer=exact(PEER/"peer-replay.json",ARCHIVE["peer_replay"])
    exact(S/"orom-lr118-public-help-desk-v1/freeze-manifest.json",ARCHIVE["separate_help_source_manifest"])
    opts="-IOB" if sys.flags.optimize else "-IB"
    archived_run=subprocess.check_output([sys.executable,opts,str(V1/"verify_school_pilot.py"),"--selftest"],
              cwd=V1,timeout=95)
    fresh_peer=subprocess.check_output([sys.executable,opts,str(verifier),str(V1)],cwd=PEER,timeout=15)
    record("Archived v1 author evidence and source-shape checks reproduce unchanged", archived_run==previous)
    record("Independent exact v1 stale-output reproduction is reproducible, not secondhand",
           fresh_peer==peer and json.loads(peer)["author_manifest"]==ARCHIVE["v1_manifest"] and
           not json.loads(peer)["real_staff_or_attendance"])
    result=json.loads(previous)
    record("Old authored hold, role counts and all 1,440 minute receipts preserved",
           result["test_count"]==186 and result["grid"]["every_game_minute"]==1440 and
           result["grid"]["real_attendance"]==result["grid"]["confirmed_teachers"]==0 and
           result["source"]["source_local_roles"]=={"pupil":26,"teacher":0})
    src=importlib.util.spec_from_file_location("frozen_reference_before_1_1",V1/"verify_school_pilot.py")
    old=importlib.util.module_from_spec(src)
    src.loader.exec_module(old)
    return old, json.loads(peer)


def serialize(q):
    return json.dumps(q,sort_keys=True,separators=(",",":"),ensure_ascii=True,allow_nan=False).encode("ascii")


def bridge(p):
    return deepcopy(p)|{"schema":A.SCHEMA}


def safe(r):
    return (type(r) is dict and r["schema"]==A.RESULT and r["school_id"]==A.SITE and
            r["fictional_detached_only"] and
            not any(v for k,v in r.items() if k.startswith("may_")) and
            not r["current_school_mounted"] and not r["current_school_open"] and not r["real_identities_processed"] and
            r["teacher_confirmed"]==r["attendance_confirmed"]==r["lessons_or_grades_recorded"]==0)


def blank(r):
    return safe(r) and not ({"reports","time","scope","source_location","substitute"} & set(r))


def make_capture(stamp,b):
    return A.Observation(A.INITIAL_PHASE,stamp,b)


def make_terminal(stamp,b):
    return A.Observation(A.TERMINAL_PHASE,stamp,b)


def pair(p,stamp,end=None):
    return make_capture(stamp,p),make_terminal(stamp,p if end is None else end)


def all_equal(p,q):
    return {k:v for k,v in p.items() if k!="schema"}=={k:v for k,v in q.items() if k!="schema"}


def targeted(old, peer, raw, model, stamp):
    allreports=[old.report(),old.report(old.PM),old.report(old.HELD),old.report(old.GUL)]
    base=old.packet(reports=allreports,substitute_candidate=old.GUL)
    q=bridge(base); b=serialize(q)
    a,z=pair(b,stamp)
    clean=model.read(a,z)
    record("Two separately phase-tagged valid complete captures permit same bounded fixture reference",
           safe(clean) and clean["status"]==CURRENT and a is not z and a.stamp is z.stamp and a.packet==z.packet and
           all_equal(clean,old.A.SchoolPilot(raw).evaluate(old.STAMP,base)))
    minor,adolescent,proposed,worker=clean["reports"]
    record("Local children remain evidence labels, p033 remains unplaced and remote worker cannot substitute",
           minor["life_stage"]=="child" and adolescent["life_stage"]=="adolescent" and
           minor["stock_child_body_or_own_bed"] is None and adolescent["stock_child_body_or_own_bed"] is None and
           proposed["source_home_ref"]=="p033" and proposed["stock_child_body_or_own_bed"] is None and
           not worker["counts_as_present_staff"] and not clean["substitute"]["automatically_assigned"] and
           not clean["staff_assignments"] and not clean["enrolments"] and not clean["actual_substitute_pool"])
    for ix,(phase, mode, effect) in enumerate((
        ("closure", ("closure",), "fixture_local_pause"),
        ("outside_time", ("minute",), 100),
        ("rain", ("weather","rain"), .7),
        ("path", ("access","path_boundary"), "blocked"),
        ("identity", ("reports",0,"family"), "false_family"),
    )):
        mutated=deepcopy(q)
        slot=mutated
        for field in mode[:-1]:
            slot=slot[field]
        slot[mode[-1]]=effect
        t=make_terminal(stamp,serialize(mutated))
        historical=peer["synthetic_terminal_residues"][ix]
        r=model.read(a,t); latest=model.read(*pair(t.packet,stamp))
        record("Exact frozen peer stale-answer fixed for "+phase,
               historical==[phase,CURRENT,OLD_ABSENCE[phase]] and r["status"]==STALE and
               blank(r) and safe(latest) and latest["status"]==historical[-1] and t.stamp is a.stamp)
        record("Reverse ordering cannot reuse an older detached school packet "+phase,
               blank(model.read(make_capture(stamp,t.packet),z)) and
               model.read(make_capture(stamp,t.packet),z)["status"]==STALE)
        REPLAYED.append({"prior_case":phase,"v1":historical[1],"changed_payload_consistent_pair":latest["status"],
                         "v1_1_terminal_hold":r["status"]})
    changes=[
      (("schema",),old.A.SCHEMA),(("stock",),"clone"),(("roster",),"different"),(("shape_probe",),"false"),
      (("minute",),731),(("closure",),"unknown"),(("weather",),None),(("weather","wind"),.74),
      (("weather","fog"),.56),(("weather","rain"),.01),
      (("access","scope"),"actual"),(("access","cover_ready"),None),(("access","cover_radius_m"),13.),
      (("access","cover_center",0),257.1),(("access","actor_distance_m"),38.01),
      (("access","primary_offset_m"),4.001),(("access","path_boundary"),"unknown"),
      (("access","cells"),q["access"]["cells"][1:]),(("access","cells"),list(reversed(q["access"]["cells"]))),
      (("access","cells",0,"key",0),16),(("access","cells",0,"frame"),99),
      (("access","cells",0,"ready_frame"),98),(("access","cells",0,"grid_m"),4.),
      (("access","cells",0,"lod"),1),(("access","cells",0,"physics"),False),(("access","cells",0,"visual"),False),
      (("access","cells",0,"body_rid"),8090),(("access","cells",0,"shape_rid"),8091),
      (("reports",),[]),(("reports",),list(reversed(q["reports"]))),
      (("reports",0,"age"),10),(("reports",0,"role"),"teacher"),(("reports",0,"block"),"school_pm"),
      (("reports",0,"id"),old.PM),(("reports",0,"school_id"),"other_school"),(("reports",0,"presence"),"reported_absence"),
      (("substitute_candidate",),None),(("substitute_candidate",),old.AM),
    ]
    for k,v in (("owner","other"),("site","clinic"),("village","bogiston"),("footprint","different"),
                ("profile","live"),("epoch",8),("frame",99),("day",12)):
        changes.append((("stamp",k),v))
    for i,(fields,value) in enumerate(changes):
        mut=deepcopy(q)
        node=mut
        for field in fields[:-1]:
            node=node[field]
        node[fields[-1]]=value
        inspect=serialize(mut)
        r=model.read(a,make_terminal(stamp,inspect))
        record("Complete same-stamp field or order difference shields terminal case "+str(i)+" "+str(fields),
               inspect!=b and r["status"]==STALE and blank(r))
    fake_same=A.Stamp(*stamp)
    r=model.read(a,make_terminal(fake_same,b))
    record("Equal stamp value without exact object identity fails terminal binding",
           fake_same==stamp and fake_same is not stamp and r["status"]=="school_scope_changed_or_unbound_terminal" and blank(r))
    denies=[
      (None,z,"not_bound_to_detached_school"),(tuple(a),z,"not_bound_to_detached_school"),
      (a,None,"school_scope_changed_or_unbound_terminal"),(a,tuple(z),"school_scope_changed_or_unbound_terminal"),
      (z,z,"not_bound_to_detached_school"),(a,a,"school_scope_changed_or_unbound_terminal"),
      (a,z._replace(phase="terminal"),"school_scope_changed_or_unbound_terminal"),
      (a,z._replace(phase=True),"school_scope_changed_or_unbound_terminal"),
      (a._replace(stamp=None),z,"not_bound_to_detached_school"),
      (a._replace(stamp=stamp._replace(epoch=True)),z,"not_bound_to_detached_school"),
      (a._replace(stamp=stamp._replace(frame=-1)),z,"not_bound_to_detached_school"),
      (a._replace(stamp=stamp._replace(day=100000)),z,"not_bound_to_detached_school"),
      (a._replace(stamp=stamp._replace(village="bogiston")),z,"not_bound_to_detached_school"),
      (a,z._replace(stamp=stamp._replace(day=12)),"school_scope_changed_or_unbound_terminal"),
      (a,z._replace(stamp=stamp._replace(frame=99)),"school_scope_changed_or_unbound_terminal"),
      (a,z._replace(stamp=stamp._replace(footprint="wrong")),"school_scope_changed_or_unbound_terminal"),
    ]
    for i,(left,right,reason) in enumerate(denies):
        r=model.read(left,right)
        record("Unbound or out-of-phase observations refused "+str(i),blank(r) and r["status"]==reason)
    side=[]
    def callback():
        side.append(True)
        raise RuntimeError("A file or engine callback must not run")
    r=model.read(a,callback)
    record("Callback-shaped terminal untouched", not side and blank(r) and r["status"]=="school_scope_changed_or_unbound_terminal")
    try:
        model.read(stamp,callback,callback)
    except TypeError:
        pass
    else:
        raise ValueError("unsafe v1 API re-enabled")
    record("Original split sampler interface explicitly absent; zero calls", not side)
    try:
        object.__setattr__(stamp,"day",123)
    except AttributeError:
        pass
    else:
        raise ValueError("stamp mutated despite structural immutability")
    record("Stamp physical immutable tuple cannot be altered through object setattr",stamp.day==11)
    try:
        object.__setattr__(a,"packet",b"altered")
    except AttributeError:
        pass
    else:
        raise ValueError("capture object mutated")
    record("Phase record structural immutability preserves byte input",a.packet==b)
    class BytesHook(bytes):
        def __eq__(self,other):
            raise RuntimeError("untrusted magic comparison")
        def decode(self,*args):
            raise RuntimeError("untrusted decoding")
    class StampHook(str):
        def __eq__(self,other):
            raise RuntimeError("untyped comparison")
    for wrong in (None,"{}",bytearray(b),memoryview(b),{},b"",b" "*(A.MAX_CAPTURE_BYTES+1),
                  BytesHook(b),callback):
        r=model.read(a,z._replace(packet=wrong))
        s=model.read(a._replace(packet=wrong),z)
        record("Terminal and initial do not accept non-owned or oversized payload type "+str(len(DIRECT)),
               blank(r) and blank(s) and r["status"]==s["status"]=="invalid_or_oversized_fixture_capture")
    s=stamp._replace(owner=StampHook(A.OWNER))
    record("Stamp subclass is refused without invoking hostile equality",blank(model.read(*pair(b,s))) and
           model.read(*pair(b,s))["status"]=="not_bound_to_detached_school")
    swaps=[
      b"{}",b"[]",b"null",b"1",b'"{}"',b"\xff",b+ b"\n",b" "+b,b"\xef\xbb\xbf"+b,
      b.replace(b'"minute":730',b'"minute":0730'),b.replace(b'"minute":730',b'"minute":NaN'),
      b.replace(b'"minute":730',b'"minute":730,"minute":730'),
      b.replace(b'"minute":730',b'"minute":730,"mi\\u006eute":730'),
      b.replace(b'"minute":730',b'"minute":10000000000000000000'),
      b.replace(b'"minute":730',b'"minute":1e309'),
      b.replace(b'"minute":730',b'"minute":1.0000000000000000000000000000000001'),
      b.replace(b'"minute":730',b'"minute":730.0'),
      b.replace(b'"rain":0.0',b'"rain":Infinity'),
      b.replace(b'"rain":0.0',b'"rain":-Infinity'),
      b"["*11+b"0"+b"]"*11,b"{"*11+b"0"+b"}"*11,b"[[[0]]]",b"[]]",b'"x\\"',b"{",
      b'{ "void": [] }',
      serialize(base),
      serialize(q|{"work_credit":True}),
      serialize(q|{"stock":"altered"}),
      serialize(q|{"stamp":q["stamp"]|{"day":12}}),
      serialize(q|{"stamp":q["stamp"]|{"frame":True}}),
      serialize(q|{"reports":[old.report(family='plain{"}[')]}),
    ]
    for i,t in enumerate(swaps):
        r=model.read(*pair(t,stamp))
        record("Malformed, duplicate, wrong-namespace or noncanonical bytes refused "+str(i),
               t!=b and blank(r) and r["status"]=="invalid_or_conflicting_fixture")
    r=model.read(a,z._replace(packet=b+b" "))
    record("Canonical-looking normalized alternate raw bytes cannot bypass full terminal equality",
           blank(r) and r["status"]==STALE)
    b2=memoryview(b).tobytes()
    r=model.read(a,z._replace(packet=b2))
    record("Two separately acquired identical immutable byte sequences are allowed",
           b2 is not b and b2==b and r==clean)
    for x in (b"",bytearray(raw),raw+b"\n",raw.replace(b"school_am",b"school_pm",1)):
        try:
            A.SchoolPilot(x)
        except A.Invalid:
            pass
        else:
            raise ValueError("source roster provenance lost")
    record("Unmodified immutable a627ebdb roster requirement retained", True)
    return clean


def parity(old,old_model,model,stamp):
    all_minutes={"open":0,"am":0,"pm":0,"overlap":0}
    for tick in range(1440):
        b=old.packet(minute=tick,reports=[old.report(),old.report(old.PM),old.report(old.HELD),old.report(old.GUL)])
        got=model.read(*pair(serialize(bridge(b)),stamp))
        known=old_model.evaluate(old.STAMP,b)
        need(safe(got) and all_equal(got,known),"one minute fixture policy regression "+str(tick))
        all_minutes["open"]+=got["time"]["within_authored_board_window"]
        all_minutes["overlap"]+=got["time"]["overlap_without_room_or_staff_resolution"]
        all_minutes["am"]+=got["reports"][0]["state"]=="reported_arrival_not_attendance_or_enrollment"
        all_minutes["pm"]+=got["reports"][1]["state"]=="reported_arrival_not_attendance_or_enrollment"
    record("Exact reference mode: original board and age-derived windows all 1,440 minutes",
           all_minutes=={"open":450,"am":300,"pm":210,"overlap":60})
    times=(0,479,480,719,720,779,780,929,930,1439)
    closures=("unknown","fixture_local_pause","no_fixture_closure_reported")
    envs=(None,{"rain":.08,"wind":.73,"fog":.55},{"rain":.0800001,"wind":.73,"fog":.55},
           {"rain":.08,"wind":.7300001,"fog":.55},{"rain":.08,"wind":.73,"fog":.5500001})
    routes=(old.access(),old.access(path_boundary="blocked"),old.access(path_boundary="unknown"),
            old.access(cells=[old.cell(A.PHYSICAL_CELLS[0])]),old.access(actor_distance_m=39.),
            old.access(cells=[old.cell(k,ready_frame=98) for k in A.PHYSICAL_CELLS]))
    people=([],[old.report()],
       [old.report(old.PM),old.report(old.HELD)],[old.report(old.GUL,role="teacher")],
       [old.report(),old.report(presence="reported_absence")],
       [old.report(role="teacher")])
    observations=0
    for t,c,w,n,p in product(times,closures,envs,routes,people):
        b=old.packet(minute=t,closure=c,weather=w,access=n,reports=p)
        got=model.read(*pair(serialize(bridge(b)),stamp))
        known=old_model.evaluate(old.STAMP,b)
        need(safe(got) and all_equal(got,known),"legacy semantic regression "+str((t,c,w,n,p)))
        observations+=1
        PARITY.append(got["status"])
    return {"old_v1_semantics_parity_cross_product":observations,"all_1440_clocks_checked":all_minutes,
            "old_result_status_counts":{x:PARITY.count(x) for x in sorted(set(PARITY))}}


def main():
    old,peer=archive()
    raw=exact(ROSTER,A.ROSTER_SHA)
    model=A.SchoolPilot(raw)
    stamp=A.fixture_stamp(7,98,11)
    sample=targeted(old,peer,raw,model,stamp)
    grid=parity(old,old.A.SchoolPilot(raw),model,stamp)
    data={"schema":"orom.lr118.debland-school-immutable-capture-source-replay/1.1",
          "exact_replayed_priors":ARCHIVE,"directed_cases":len(DIRECT),"directed_labels":DIRECT,
          "five_exact_prior_stale_cases":REPLAYED,"grid":grid,"one_hypothetical_delimited_reference":sample,
          "owner_cut":A.OWNER,"site_id":A.SITE,"source_detached_commit":A.DETACHED_SITE_COMMIT,
          "native_geometry_proof_is_not_admission":True,"no_real_attendance_teacher_or_game_write":True,
          "native_ran":False,"accepted_source_role_slots":0,"independent_peer_review_this_cut":None}
    print(json.dumps(data,ensure_ascii=False,indent=2,sort_keys=True,allow_nan=False))


if __name__=="__main__":
    main()
