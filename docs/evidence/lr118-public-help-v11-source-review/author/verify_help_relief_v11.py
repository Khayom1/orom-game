#!/usr/bin/env python3
"""Reproduce the exact v1 witness and replay v1.1 relief without changing stock."""
from collections import Counter
from hashlib import sha256
from itertools import product
import importlib.util
import json
from pathlib import Path
import subprocess
import sys

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
sys.path.insert(0,str(HERE))
import help_desk_v11 as H

V1=SHARED/"orom-lr118-public-help-desk-v1"
PEER=SHARED/"orom-lr118-public-help-direct-peer-j2"
PINS={
 "old_author_manifest":"4bed3be13e8b3fb6bc94f85b11c207f60ebc88b77c419a4bb48cb4ba6e6040a8",
 "old_source_replay":"38fbfec234ff5817f1cfd56f3f62635569dbc3b1167e0753386d9df96dd34d70",
 "old_independent_code":"0877293532eef3d72384475cb37d2a80ab4b0e0b1b4ff9adc88d8f089f5a8efd",
 "old_independent_receipt":"59602611c053360c53a1d3b9bb8b1040acf051d5eda52de83a80fe0e0537c191",
 "detached_LR106_offline_archive":"dcbf7853e49db61c34f2fbf4defd7f1e2b33ce948dc27830a852f134db034eb7",
 "unchanged_school_v1_1":"91013e529da8fc6b70530231bc0e507076f240490d6cacf27d01a4d808743547",
}
DIRECT=[]
TALLY=Counter()
READY="local_walk_proved_in_fixture"
NEG="fixture_primary_absence_unverified"
CONFLICT="conflicting_fixture_assignment"
STALE="fixture_capture_changed"
DENIED="invalid_fixture_capture"
SITE=H.SITE
VILLAGE=H.VILLAGE
S=H.Stamp(H.STOCK,H.SITE_PLAN,SITE,VILLAGE,H.FIXTURE,H.SAMPLE_SCENE,405,777)
A=H.Access(H.VISITOR,"clear",H.APPROACH,H.COUNTER,"centered","chest_and_eye_clear")
W=H.Weather(0.,.1,.2,False,"dry")
P=H.Duty(H.PRIMARY,SITE,VILLAGE,405,"primary",44,(510,800),(650,670),"at_desk",READY,None)
B=H.Duty(H.RESERVE,SITE,VILLAGE,405,"substitute",58,(610,960),None,"at_desk",READY,H.PRIMARY)
Q=H.Request("wayfinding","loop")
BAG=H.Request("lost_item","bag")


def need(ok,label):
    if not ok:
        raise ValueError(label)


def test(label,ok):
    need(ok and label not in DIRECT,label)
    DIRECT.append(label)


def exact(path,pin):
    need(path.is_file() and path.resolve()==path,"missing "+str(path))
    data=path.read_bytes()
    need(sha256(data).hexdigest()==pin,"changed "+str(path))
    return data


def previous():
    m=json.loads(exact(V1/"freeze-manifest.json",PINS["old_author_manifest"]))
    test("Original public help v1 payloads unchanged inclusion and byte counts",
         len(m["source_files"])==5 and all(len(exact(V1/n,e["sha256"]))==e["bytes"] for n,e in m["source_files"].items()))
    expected=exact(V1/"source-replay.json",PINS["old_source_replay"])
    v=PEER/"review_relief.py"
    exact(v,PINS["old_independent_code"])
    peer=exact(PEER/"peer-replay.json",PINS["old_independent_receipt"])
    exact(SHARED/"orom-lr106-civic-safety-station/freeze-manifest.json",PINS["detached_LR106_offline_archive"])
    exact(SHARED/"orom-lr118-school-staffing-v1.1/freeze-manifest.json",PINS["unchanged_school_v1_1"])
    opts="-IOB" if sys.flags.optimize else "-IB"
    past=subprocess.check_output([sys.executable,opts,str(V1/"verify_help_desk.py")],cwd=V1,timeout=65)
    observed=subprocess.check_output([sys.executable,opts,str(v),str(V1)],cwd=PEER,timeout=8)
    result=json.loads(peer)
    test("Exact old author evidence and independent capacity-conflict report reproduced",past==expected and observed==peer and
         result["author_manifest"]==PINS["old_author_manifest"] and result["scoped_duty_cases"]==36 and
         result["same_stamp_late_change_holds"]==36 and result["substitute_with_no_explicit_primary_absence"]==12 and
         len(result["residual"])==12 and not result["actual_authority"])
    old=importlib.util.spec_from_file_location("exact_old_public_help", V1/"help_desk.py")
    M=importlib.util.module_from_spec(old)
    old.loader.exec_module(M)
    test("Exact public geometry, roster constants, sample site, hours and original neutral requests preserved",
         all(getattr(M,k)==getattr(H,k) for k in (
             "STOCK","SITE_PLAN","SITE","VILLAGE","NAME_TG","ROOT","ENTRANCE","COUNTER","LOOP","SHOULDER","TOE",
             "APPROACH","OPEN","VISITOR","PRIMARY","RESERVE","WORLD_HOLD","ACTUAL_STAFF_ASSIGNMENTS",
             "ACTUAL_SUBSTITUTE_ASSIGNMENTS","ACTUAL_PUBLIC_SERVICE_ADMISSION")) and
         M.SAMPLE_SCENE!=H.SAMPLE_SCENE and H.OPEN==(480,1080))
    return result,M


def absence(t,claim="away",s=S):
    return H.Absence(s,t,H.PRIMARY,H.RESERVE,claim,"independent_presence_fixture","not_at_public_counter_in_fixture")


def capture(t,p=P,b=B,proof=None):
    return H.Observation(S,t,"none",W,A,(p,b),proof)


def safe(r):
    return type(r) is H.Result and r.world_status==H.WORLD_HOLD and r.actual_effects==()


def blank(r):
    return safe(r) and not r.notice_tg and not r.route_sample and not r.duty_sample


def directive(label,q,v,w,expected,role=""):
    r=H.preview(q,v,w)
    path=tuple(reversed(H.APPROACH)) if expected=="local_segment_sample" else ()
    test(label,safe(r) and r.status==expected and r.duty_sample==role and r.route_sample==path and
         (bool(r.notice_tg) if expected in ("local_segment_sample","neutral_text_sample") else blank(r)))
    return r


def fixed_receipt(peer):
    positions=("at_desk","away","en_route","unknown")
    traffic=(READY,"blocked","unknown")
    relayed=[]
    absence_required=0
    for t,p,loc in product((640,660,815),positions,traffic):
        x=capture(t,P._replace(presence=p,travel=loc))
        state=CONFLICT if p=="at_desk" else NEG
        first=directive("Prior exact no independent absence case "+str((t,p,loc)),Q,x,x,state)
        directive("Original late same-stamp closure veto "+str((t,p,loc)),Q,x,x._replace(closure="posted"),STALE)
        k=(t,p,loc)
        if any((v["clock"],v["primary_presence"],v["travel"])==k for v in peer["residual"]):
            relayed.append({"clock":t,"primary":p,"travel":loc,"prior":"local_segment_sample",
                            "fixed":first.status,"route_issued_now":False})
        if p in ("away","en_route"):
            y=x._replace(primary_absence=absence(t,p))
            expected="local_segment_sample" if loc==READY else NEG
            directive("Independently witnessed explicit absence with local travel "+str(k),Q,y,y,expected,
                      "substitute" if loc==READY else "")
            directive("Same minute absence added too late "+str(k),Q,x,y,STALE)
            directive("Same minute absence removed too late "+str(k),Q,y,x,STALE)
            absence_required+=1
        if p in ("at_desk","unknown"):
            y=x._replace(primary_absence=absence(t))
            directive("Contradictory stamped witness cannot override presence "+str(k),Q,y,y,CONFLICT)
    test("All 12 previously unsafe synthetic reply residues now blank, and 36 same-stamp closures still denied",
         len(relayed)==12 and all(not x["route_issued_now"] for x in relayed) and absence_required==18)
    return relayed


def directed():
    x=capture(660,P._replace(presence="away"),proof=absence(660))
    directive("Explicit lawful relief carries no name, route only in exact local projection",Q,x,x,"local_segment_sample","substitute")
    directive("Same fixture reserve does not turn lost-property response into a record",BAG,x,x,"neutral_text_sample","substitute")
    for d in (
       x.primary_absence._replace(stamp=H.Stamp(*S)),
       x.primary_absence._replace(stamp=S._replace(frame=778)),
       x.primary_absence._replace(stamp=S._replace(day=406)),
       x.primary_absence._replace(stamp=S._replace(site="teahouse")),
       x.primary_absence._replace(stamp=None),
       x.primary_absence._replace(minute=659),
       x.primary_absence._replace(minute=660.),
       x.primary_absence._replace(minute=True),
       x.primary_absence._replace(worker=H.VISITOR),
       x.primary_absence._replace(relief=H.PRIMARY),
       x.primary_absence._replace(source="self_asserted"),
       x.primary_absence._replace(source="real_presence"),
       x.primary_absence._replace(position_scope="at_public_counter"),
       x.primary_absence._replace(position_scope="other_world"),
       x.primary_absence._replace(claim="unknown"),
       x.primary_absence._replace(claim="at_desk"),
       tuple(x.primary_absence), {}, "away", True, lambda: x.primary_absence):
        y=x._replace(primary_absence=d)
        directive("Wrong stamp/minute/site/proof/format cannot grant relief #"+str(len(DIRECT)),Q,y,y,DENIED)
        directive("Invalid new witness cannot return previous sample #"+str(len(DIRECT)),Q,x,y,DENIED)
    y=x._replace(primary_absence=absence(660,"en_route"))
    directive("Valid but contradictory away/en-route proof at same counter",Q,y,y,CONFLICT)
    directive("Valid terminal claim field changes at same station stamp",Q,x,y,STALE)
    p=P._replace(presence="en_route")
    y=x._replace(duties=(p,B),primary_absence=absence(660,"en_route"))
    directive("New current explicit en-route proof independently paired",Q,y,y,"local_segment_sample","substitute")
    directive("Coherent late proof and worker-state update fails earlier output",Q,x,y,STALE)
    for t in (480,509,510,649,650,669,670,799,800,959,960,1079):
        y=capture(t,P,B)
        directive("No duplicate current occupancy even off shifts or at boundaries "+str(t),Q,y,y,CONFLICT)
    for t in (480,509,650,669,800,1079):
        y=H.Observation(S,t,"none",W,A,(P,))
        directive("Primary at desk is not scheduled in these explicit cases "+str(t),Q,y,y,"fixture_staff_unconfirmed")
    for t in (510,649,670,799):
        y=H.Observation(S,t,"none",W,A,(P,))
        directive("Single proven primary service preserves half-open schedule "+str(t),Q,y,y,"local_segment_sample","primary")
    for t in (479,1080):
        y=H.Observation(S,t,"none",W,A,(P,))
        r=H.preview(Q,y,y)
        test("Ordinary old authored hours hold outside exact window "+str(t),
             r.status=="outside_posted_window" and safe(r) and not r.route_sample and not r.duty_sample)
    y=x._replace(duties=(B,))
    directive("Receipt without incumbent assignment never triggers coverage",Q,y,y,"primary_assignment_missing")
    y=x._replace(duties=())
    directive("Receipt alone creates neither staffing nor assignment",Q,y,y,"no_fixture_assignment")
    y=x._replace(duties=(x.duties[0],B._replace(pause=(650,670))))
    directive("Substitute on their own break is not a ready duty",Q,y,y,"fixture_staff_unconfirmed")
    for q in (H.Request("wayfinding","tea"),H.Request("wayfinding","shore")):
        r=H.preview(q,x,x)
        test("No outside routing in a valid bounded relief fixture "+q.option,
             safe(r) and r.status=="beyond_verified_segment" and not r.route_sample and r.duty_sample=="substitute")


def compare_minutes(M):
    board=primary=0
    s=M.Stamp(M.STOCK,M.SITE_PLAN,M.SITE,M.VILLAGE,M.FIXTURE,M.SAMPLE_SCENE,405,777)
    a=M.Access(*A);w=M.Weather(*W);d=M.Duty(*P)
    for t in range(1440):
        a1=H.Observation(S,t,"none",W,A,(P,))
        a0=M.Observation(s,t,"none",w,a,(d,))
        result=H.preview(BAG,a1,a1); before=M.preview(M.Request(*BAG),a0,a0)
        need(safe(result) and tuple(result)==tuple(before),"single-primary historic timetable "+str(t))
        board+=result.status!="outside_posted_window"
        primary+=result.duty_sample=="primary"
    test("Non-relief source output exactly matches v1 for all 1,440 minutes",
         board==600 and primary==270)
    return {"board_minutes":board,"primary_fixture_schedule_minutes":primary,"evaluated_minutes":1440}


def oracle():
    clocks=(479,509,640,650,669,670,815,959,1080)
    positions=("at_desk","away","en_route","unknown")
    travel=(READY,"blocked","unknown")
    closures=("none","posted","unknown")
    queries=(Q,BAG)
    total=0
    for t,p,pt,r,rt,proof,c,q in product(clocks,positions,travel,positions,travel,range(4),closures,queries):
        proof_kind=(None,"away","en_route","stale")[proof]
        witness=None if not proof else absence(t-1 if proof==3 else t,"away" if proof==3 else proof_kind)
        sample=capture(t,P._replace(presence=p,travel=pt),B._replace(presence=r,travel=rt),witness)._replace(closure=c)
        role=""
        outside=t<480 or t>=1080
        if proof==3:
            status=DENIED
        elif c!="none":
            status="posted_closure_sample" if c=="posted" else "closure_unverified"
        elif outside:
            status="outside_posted_window"
        elif (p==r=="at_desk") or (proof_kind is not None and p!=proof_kind):
            status=CONFLICT
        elif p=="at_desk" and pt==READY and t in (640,670):
            status="sample"
            role="primary"
        elif r=="at_desk" and rt==READY and 610<=t<960:
            if proof_kind is not None and p in ("away","en_route") and pt==READY:
                status="sample"; role="substitute"
            else:
                status=NEG
        else:
            status="fixture_staff_unconfirmed"
        if status=="sample":
            status="local_segment_sample" if q==Q else "neutral_text_sample"
        got=H.preview(q,sample,sample)
        label=str((t,p,pt,r,rt,proof,c,q))
        need(safe(got) and got.status==status and got.duty_sample==role and
             got.route_sample==(tuple(reversed(H.APPROACH)) if status=="local_segment_sample" else ()),
             "independent relief oracle "+label+" "+str(got))
        if status not in ("local_segment_sample","neutral_text_sample","outside_posted_window","posted_closure_sample"):
            need(blank(got),"held fixture leaked reply "+label)
        if role=="substitute":
            need(p in ("away","en_route") and proof_kind==p and pt==rt==READY and r=="at_desk",
                 "didn't prove explicit absence")
        TALLY[(status,role)]+=1
        total+=1
    test("Exhaustive duty/time/negative-independence matrix contains positive and closed paths",
         total==9*4*3*4*3*4*3*2 and all(TALLY[k]>0 for k in ((DENIED,""),(NEG,""),(CONFLICT,""),
         ("posted_closure_sample",""),("local_segment_sample","primary"),("local_segment_sample","substitute"))))
    return {"cases":total,"statuses_and_duty": {status+"|"+role:n for (status,role),n in sorted(TALLY.items())},
            "actual_effects":0}


def main():
    peer,old=previous()
    fixed=fixed_receipt(peer)
    directed()
    minutes=compare_minutes(old)
    grid=oracle()
    output={"schema":"orom.lr118.yoqand-public-help-relief-offline-replay/1.1",
            "exact_archive_pins":PINS,"original_offline_station_site":H.SITE,"original_site_plan":H.SITE_PLAN,
            "actual_effects":0,"no_native_authority":True,"no_records_occupations_or_world_change":True,
            "old_peer_cases_fixed":fixed,
            "same_stamp_original_v11_late_closure_case_count":36,
            "new_directed_controls":len(DIRECT),"new_directed_labels":DIRECT,
            "oracle":grid,"primary_non_relief_reset_parity":minutes}
    print(json.dumps(output,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
