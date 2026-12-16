#!/usr/bin/env python3
"""Independent LR-117 v1.1 synthetic/source-only review; no runtime side effects."""
import argparse
from copy import deepcopy
from hashlib import sha256
from itertools import product
import json
from pathlib import Path
import re
import subprocess
import sys
from types import ModuleType

V11 = "6e02f63a3b4b070bcd1b4c86de174d9e68ad724faeb27a66c34fdde78aecdfbb"
SUMS = "70aa40d172ad2c17881076dffd38cb9efea66b5dc0ad17e9e8f7a949e9b92e1c"
PROGRAM = "842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44"
V1 = "cc2d7440422e5143b93ddfdc3af4ed91b0774ef076c6da7f1ec5c3b44fa0ccbf"
OLD_PEER_SUMS = "2be40cc7e9092e0984fb723f3b8919a7065ad73aba25e4b9c31d3ce8c477abf5"
OLD_PEER_REPORT = "dcaa1e55b648bee4e2f7b701ad2c60d2b34f7419e3efedb2c167a54b6d7b42d4"
REPORT = "57591f7b0a0a7a09530fe216ade29ccb0511683e442f8b41b4c9713fbf158796"
AUTHOR_RESULT = "293b6cb042a666ebea711293e31b4b0c16eaf337e828931bb7797899a91ad667"
CONTRACT_PATH = "tools/j2/lr117/driving_contract.py"
INTAKE_PATH = "tools/j2/lr117/verify_sources.py"
EVIDENCE = "tests/j2/lr117/evidence/"
OLD_TEST_PATH = "tests/j2/lr117/test_driving_eligibility.py"
TEST_PATH = "tests/j2/lr117/test_successor.py"
FLAGS = {"callable_in_production","dispatch_performed","authority_granted","reservation_created","save_touched","native_verified"}
ID_KEYS = {
    "residents":("id","site","household"), "services":("id","origin_site","destination_site"),
    "pools":("id","site"), "vehicles":("id","site","initial_bay","ownership.id"),
    "bays":("id","site"), "routes":("id","from_bay","to_bay"),
    "trips":("id","resident","vehicle","service","route","origin_bay","destination_bay"),
    "grants":("id","resident","vehicle","origin_bay","destination_bay","issuer.id"),
    "routine":("id","resident"), "reservations":("id","resident","vehicle","trip"),
    "parking":("id","trip","vehicle","bay"), "fallback":("id","trip","resident","from_bay","to_bay"),
}
PREFIX = "sim117_"
OWNER = "160f2253918a6453902e91fdc5f64eccfdea4fdd"
SITE_A, SITE_B = PREFIX+"uplands", PREFIX+"plain"
A, B, C = PREFIX+"harvest_worker", PREFIX+"mechanic", PREFIX+"night_guard"
HA, HB = PREFIX+"orchard_home", PREFIX+"riverside_home"
STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
FIXED = {"README.md","handoff.NON_RUNNABLE.json",EVIDENCE+"source-result.json",EVIDENCE+"test-result.json",
         TEST_PATH,CONTRACT_PATH,INTAKE_PATH}


def check(ok, label):
    if not ok:
        raise RuntimeError(label)


def digest(b):
    return sha256(b).hexdigest()


def read(path, pin=None):
    check(path.is_file() and not any(p.is_symlink() for p in (path,*path.parents)),
          "expected exact regular file "+path.name)
    data = path.read_bytes()
    check(0<len(data)<2**20 and (pin is None or digest(data)==pin), "pin mismatch "+path.name)
    return data


def module(name, path, data):
    d=ModuleType(name)
    d.__file__=str(path)
    sys.modules[name]=d
    exec(compile(data,str(path),"exec"),d.__dict__)
    return d


def encoded(d):
    return (json.dumps(d,ensure_ascii=True,sort_keys=True,allow_nan=False,separators=(",",":"))+"\n").encode()


def run_script(p,args=(),data=None,timeout=25):
    return subprocess.run([sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(p),*args],
                          input=data,capture_output=True,check=False,timeout=timeout)


def expect_manifest(folder,path,pin,wanted_extra=()):
    raw=read(folder/path,pin)
    m=json.loads(raw)
    refs=m["files"]
    listed={str(p.relative_to(folder)) for p in folder.rglob("*") if p.is_file()}
    check(listed == set(refs)|{path}|set(wanted_extra),"exact package closure: "+folder.name)
    for name,v in sorted(refs.items()):
        j=read(folder/name,v["sha256"])
        check(len(j)==v["bytes"],"manifest size "+name)
    return m


def load_source(a,mark):
    af=expect_manifest(a.author,"freeze-manifest.json",V11,("SHA256SUMS",))
    mark("successor exact seven/pinned manifest and SHA256SUMS closure",set(af["files"])==FIXED and
         sum(v["bytes"] for v in af["files"].values())==af["source_total_bytes"])
    for row in read(a.author/"SHA256SUMS",SUMS).decode().splitlines():
        h,p=row.split("  ")
        read(a.author/p,h)
    mark("successor checksum-list not double counting",len(af["files"])==7)
    older=expect_manifest(a.original,EVIDENCE+"freeze-manifest.json",V1)
    old_manifest=read(a.old_peer/"SHA256SUMS",OLD_PEER_SUMS)
    for line in old_manifest.decode().splitlines():
        key,f=line.split("  ")
        read(a.old_peer/f,key)
    previous_peer=read(a.old_peer/"independent-evidence.json",OLD_PEER_REPORT)
    old_contract=read(a.original/CONTRACT_PATH,older["files"][CONTRACT_PATH]["sha256"])
    mark("old author hashes and separate independent result remain untouched",
         af["predecessor_manifest_sha256"]==V1 and af["predecessor_independent_peer_manifest_sha256"]==OLD_PEER_SUMS)
    mark("identical pinned intake tool does not bridge synthetic suggestions into authority",
         read(a.author/INTAKE_PATH)==read(a.original/INTAKE_PATH))
    held=read(a.author/(EVIDENCE+"source-result.json"),REPORT)
    mark("exact source report still the older property lock, not new fixture evidence",
         held==read(a.original/(EVIDENCE+"source-result.json"),REPORT))
    report=json.loads(held)
    mark("source facts remain 159 with no current rights, 11 links vs 12 still held",
         report["totals"]["residents"]==159 and report["totals"]["adults_eligibility_unknown"]==84 and
         report["totals"]["under_18_ordinary_driving_ineligible"]==75 and
         report["totals"]["source_stock_vehicle_placements"]==4 and
         report["totals"]["historical_total_across_visits_not_current"]==21
         and not any(report["authority"].values()) and
         report["source_pins"]["public90"]["product"]["commit"]==STOCK and report["stock_tree"]==TREE)
    inherited=report["composition_gate_inherited_verbatim"]
    mark("property is held without repin, two exact SC-001 findings",
         not inherited["composition_compatible"] and not inherited["ownership_granted"] and
         [q["code"] for q in inherited["findings"]]==["PROPERTY_ROSTER_PIN_MISMATCH","HOME_BINDING_DRIFT"] and
         inherited["counts"]["property_linked_homes"]==11 and inherited["counts"]["candidate_linked_homes"]==12 and
         inherited["findings"][1]["household_id"]=="household_p023")
    native=json.loads(read(a.author/"handoff.NON_RUNNABLE.json"))
    mark("no runtime authority in handoff",
         not native["live_runtime_dispatch_reservations_assignment_authority_granted"] and
         not native["preserved_source_counts"]["actual_license_or_live_id_use"] and
         not native["stock_or_SC001_changed"] and native["held_source_audit_exit_code"]==2)
    expected=read(a.author/(EVIDENCE+"test-result.json"),AUTHOR_RESULT)
    replay=run_script(a.author/TEST_PATH)
    mark("frozen v1.1 author suite exact bytes on this interpreter mode",
         (replay.returncode,replay.stdout,replay.stderr)==(0,expected,b""))
    content=read(a.author/CONTRACT_PATH,PROGRAM)
    return module("_lr117_independent_successor",a.author/CONTRACT_PATH,content),module(
        "_lr117_independent_previous",a.original/CONTRACT_PATH,old_contract),af


def i(s):
    return PREFIX+s


def put(d,t,**row):
    d[t].append(row)
    return row


def empty():
    return dict(schema="orom.lr117.inert-transport-plan/1.1",audience="synthetic_test_only",
                **{table:[] for table in ID_KEYS})


def owner(k,who):
    return {"kind":k,"id":who}


def residents(d):
    for row in ((A,SITE_A,HA,36,"orchard_work",True),(B,SITE_A,HB,43,"mechanic",True),
                (C,SITE_A,HA,33,"transport",True)):
        k,site,h,age,job,eligible=row
        put(d,"residents",id=k,site=site,household=h,age=age,occupation=job,driving_eligibility=eligible)
    return d


def world():
    d=residents(empty())
    for v,site in (("east_gate",SITE_A),("farm_store",SITE_B),("north_yard",SITE_A),
                   ("west_canteen",SITE_B),("crossing",SITE_A),("south_stop",SITE_B)):
        put(d,"bays",id=i(v),site=site,clear=True,kinds=["sedan","minibus"])
    put(d,"services",id=i("study_cooperative"),type="minibus",origin_site=SITE_A,destination_site=SITE_B,
        window=[200,9800],active=True)
    put(d,"pools",id=i("community_collection"),site=SITE_A,enabled=True)
    return d


def vehicle(d, key, kind="individual", holder=A, initial="east_gate", available=True, model="sedan"):
    put(d,"vehicles",id=i(key),site=SITE_A,kind=model,ownership=owner(kind,holder),
        available=available,provenance="synthetic_plan",initial_bay=i(initial))


def add_leg(d,key="leg",car="field_vehicle",who=A,start=2230,end=2254,o="east_gate",z="farm_store",
            mode="owner",kind="individual",holder=A,purpose="private",service=None,routine=True):
    t=i(key)
    put(d,"routes",id=i(key+"_route"),purpose=purpose,from_bay=i(o),to_bay=i(z),window=[start-12,end+12],reviewed=True)
    put(d,"trips",id=t,resident=who,vehicle=i(car),purpose=purpose,service=service,route=i(key+"_route"),
        origin_bay=i(o),destination_bay=i(z),window=[start,end])
    put(d,"grants",id=i(key+"_grant"),resident=who,vehicle=i(car),origin_bay=i(o),destination_bay=i(z),
        window=[start-12,end+12],issuer=owner(kind,holder),mode=mode,active=True)
    put(d,"reservations",id=i(key+"_res"),resident=who,vehicle=i(car),trip=t,window=[start,end],active=True)
    put(d,"parking",id=i(key+"_depart"),trip=t,vehicle=i(car),bay=i(o),phase="departure",window=[start-1,start+1],active=True)
    put(d,"parking",id=i(key+"_arrive"),trip=t,vehicle=i(car),bay=i(z),phase="arrival",window=[end,end+2],active=True)
    if routine:
        add_routine(d,key+"_routine", who, (start-12,end+12), purpose)


def add_routine(d,key,who,window,purpose,confirmed=True,mode=None):
    put(d,"routine",id=i(key),resident=who,mode=mode or ("service_duty" if purpose=="service" else "private_travel"),
        confirmed=confirmed,window=list(window))


def alt(d, key="leg", identifier="altern", kind="walk", move=(2230,2254), evidence=None, purpose=None, confirmed=True):
    t=next(x for x in d["trips"] if x["id"]==i(key))
    put(d,"fallback",id=i(identifier),trip=t["id"],resident=t["resident"],kind=kind,purpose=purpose or t["purpose"],
        from_bay=t["origin_bay"],to_bay=t["destination_bay"],window=list(evidence or move),
        movement_window=list(move),confirmed=confirmed)


def sample(kind="individual", borrower=False):
    d=world()
    if kind=="individual":
        holder=B if borrower else A
        mode="borrow" if borrower else "owner"
    elif kind=="household":
        holder=HB if borrower else HA
        mode="borrow" if borrower else "household"
    elif kind=="service":
        holder=i("study_cooperative");mode="service"
    else:
        holder=i("community_collection");mode="pool"
    vehicle(d,"field_vehicle",kind,holder,model="minibus" if kind=="service" else "sedan")
    add_leg(d,mode=mode,kind=kind,holder=holder,purpose="service" if kind=="service" else "private",
            service=holder if kind=="service" else None)
    return d


def mutate_id(row,key,value):
    root,sep,leaf=key.partition(".")
    if sep:
        row[root][leaf]=value
    else:
        row[root]=value


class Oracle:
    def __init__(self,m, cli):
        self.m = m
        self.cli = cli
        self.trace = sha256()
        self.calls = 0
        self.structural = 0

    def run(self,d):
        raw=encoded(d)
        plan=self.m.Candidate(self.m.strict_json(raw))
        out=plan.report()
        check(out==plan.report() and encoded(d)==raw,"candidate changed inputs or report ordering")
        check(out.keys()==FLAGS|{"schema","dispositions"} and not any(out[k] is not False for k in FLAGS),
              "synthetic evaluation must never grant current authority")
        check(out["schema"]=="orom.lr117.inert-transport-plan-result/1.1","wrong result schema")
        for key,row in out["dispositions"].items():
            check(row.keys()=={"resident","vehicle","suggestion","fallback_witness_id",
                               "fallback_movement_window","fallback_purpose","holds"},"new authority field")
            for sid in [key,row["resident"],row["vehicle"],row["fallback_witness_id"]]:
                check(sid is None or re.fullmatch(r"sim117_[a-z][a-z0-9_]{0,56}",sid) is not None,
                      "nonfixture identity appeared outside refusal")
        self.calls+=1
        self.trace.update(encoded([digest(raw),out]))
        return out

    def actual(self,d,key="leg",expect="drive_candidate",codes=(),move=None):
        v=self.run(d)["dispositions"][i(key)]
        check(v["suggestion"]==expect and set(codes)<=set(v["holds"]) and v["fallback_movement_window"]==move,
              f"unexpected {key} for {expect} {codes}: {v}")
        check((v["fallback_witness_id"] is not None)==(move is not None),"held alternative leaked movement/witness")
        if expect=="drive_candidate":
            check(not v["holds"] and v["fallback_purpose"] is None,"positive role with a hold")
        return v

    def refuse(self,d,message=None,through_cli=False):
        raw=encoded(d)
        try:
            self.m.Candidate(self.m.strict_json(raw)).report()
        except self.m.Refusal as exc:
            reason=str(exc)
            check(message is None or message in reason,"wrong error "+reason)
        else:
            raise RuntimeError("bad namespace or scope accepted")
        self.structural+=1
        self.trace.update(encoded([digest(raw),"structural_refusal",reason]))
        if through_cli:
            tried=run_script(self.cli,("--synthetic",),raw)
            check(tried.returncode==1 and not tried.stdout and b"REFUSED" in tried.stderr,"CLI leaked accepted packet")
        return reason


def grant_tests(o,mark):
    specs=(("individual",False),("individual",True),("household",False),("household",True),
           ("pool",False),("service",False))
    grid=[(2221,2229),(2221,2230),(2221,2231),(2230,2231),(2239,2240),(2253,2254),(2253,2258),
          (2254,2258),(2255,2258),(2221,2254),(2230,2254),(2230,2260)]
    expected_moves=set(range(2230,2254))
    counts={"allow":0,"held":0,"statuses":0}
    for (kind,borrow),interval,status in product(specs,grid,(True,False,None)):
        d=sample(kind,borrow)
        add=dict(d["grants"][0],id=i("test_interval"),window=list(interval),active=status)
        d["grants"].append(add)
        offered=set(range(*interval))
        overlap=bool(expected_moves & offered)
        covers=expected_moves <= offered
        reason=[]
        if covers:
            reason.append("AUTHORIZATION_AMBIGUOUS")
        if overlap and status is not True:
            reason.append("AUTHORIZATION_UNKNOWN_OVERLAP" if status is None else "AUTHORIZATION_DENIAL_OVERLAP")
        if reason:
            counts["held"]+=1
            ans=o.actual(d,expect="hold",codes=reason)
            check(not ans["fallback_movement_window"],"deny without independent fallback invented movement")
        else:
            counts["allow"]+=1
            o.actual(d)
        counts["statuses"]+=1
    mark("independent discrete interval oracle applies short deny/unknown to all six typed use modes",
         counts["statuses"]==216 and counts["allow"]>0 and counts["held"]>0)
    for holder,mode in (("individual","owner"),("individual","borrow"),("household","household"),
                        ("household","borrow"),("pool","pool"),("service","service")):
        d=sample(holder,mode=="borrow")
        d["grants"].append(dict(d["grants"][0],id=i("short_gap_denied"),window=[2243,2244],active=False))
        d["grants"].append(dict(d["grants"][0],id=i("short_gap_unknown"),window=[2230,2231],active=None))
        ctrl=o.actual(d,expect="hold",codes=("AUTHORIZATION_DENIAL_OVERLAP","AUTHORIZATION_UNKNOWN_OVERLAP"))
        check(ctrl["suggestion"]=="hold","both relevant ambiguities suppressed")
        d["grants"].reverse()
        check(o.actual(d,expect="hold")==ctrl,"record creation/order preference changed status")
    mark("coexisting short deny and unknown are never silently replaced by longer positive",True)

    cross=0
    for (kind,borrow),(field,replacement),state in product(
        specs,(("resident",C),("origin_bay",i("north_yard")),("destination_bay",i("west_canteen")),
               ("mode","decoy"),("vehicle",i("backup_vehicle"))),(False,None)):
        d=sample(kind,borrow)
        add=dict(d["grants"][0],id=i("other_scope"),window=[2230,2240],active=state)
        if field=="mode":
            replacement="pool" if add["mode"]!="pool" else "household"
        elif field=="vehicle":
            vehicle(d,"backup_vehicle")
        add[field]=replacement
        d["grants"].append(add)
        o.actual(d)
        cross+=1
    mark("60 validly formed other route, vehicle, actor or use-mode records do not veto target",cross==60)

    issuer_checks=0
    for tag,wrong in (
        ("individual",owner("individual",B)),
        ("household",owner("household",HB)),
        ("pool",owner("pool",i("other_pool"))),
        ("service",owner("service",i("other_service"))),
        ("individual",owner("pool",A)),
        ("individual",owner("service",A)),
    ):
        d=sample(tag)
        # All conflicting issuers in this positive cross-scope control do resolve
        # to a coherent synthetic registry entry of their specified type.
        leg=d["trips"][0]
        put(d,"pools",id=i("other_pool"),site=SITE_A,enabled=True)
        put(d,"pools",id=A,site=SITE_A,enabled=True)
        put(d,"services",id=A,type="taxi",origin_site=SITE_A,destination_site=SITE_B,window=[200,9800],active=True)
        put(d,"services",id=i("other_service"),type="minibus",origin_site=SITE_A,destination_site=SITE_B,
            window=[200,9800],active=True)
        grant=dict(d["grants"][0],id=i("other_issuer_short"),window=[2230,2253],active=False,issuer=wrong)
        d["grants"].append(grant)
        o.actual(d)
        grant.update(window=[2200,2280],active=True)
        d["grants"]=[grant]
        o.actual(d,expect="hold",codes=("AUTHORIZATION_MISSING_OR_OUT_OF_SCOPE",))
        issuer_checks+=2
    mark("valid different issuers and identical IDs in other typed tables neither authorize nor veto target",issuer_checks==12)

    unknown=[]
    for tag, mode in (("individual","owner"),("household","household"),("pool","pool"),("service","service")):
        d=sample(tag)
        foreign=owner(tag,i("not_in_any_registry"))
        g=dict(d["grants"][0],id=i("dangling_issuer_grant"),issuer=foreign,window=[2230,2254],active=False)
        d["grants"].append(g)
        with_valid=o.actual(d)
        g.update(active=True)
        d["grants"]=[g]
        without_valid=o.actual(d,expect="hold",codes=("AUTHORIZATION_MISSING_OR_OUT_OF_SCOPE",))
        unknown.append({"issuer_kind":tag,"namespaced_unknown_issuer_structurally_accepted":True,
                        "wrong_issuer_deny_not_a_veto":with_valid["suggestion"],
                        "wrong_issuer_positive_without_current_holder":without_valid["suggestion"],
                        "no_live_authority_or_scope_cross_from_this_input":True})
    mark("optional schema hardening: unresolved issuer is ignored, never grants or vetoes current typed owner",len(unknown)==4)
    return {"all_owner_modes_interval":counts,"cross_scope_actor_vehicle_route_mode":cross,
            "recognized_other_or_cross_typed_issuer":issuer_checks,"unresolved_issuer_input_limit":unknown}


def fallback_tests(o,mark):
    modes=("walk","passenger")
    matrix=0
    routine_specs=[
        ("private_travel",True,[2230,2254],True,None),
        ("private_travel",False,[2230,2254],False,"FALLBACK_ROUTINE_STATUS_DENIED"),
        ("private_travel",None,[2230,2254],False,"FALLBACK_ROUTINE_STATUS_UNKNOWN"),
        ("service_duty",True,[2230,2254],False,"FALLBACK_ROUTINE_WINDOW_CONFLICT"),
        ("work",True,[2230,2254],False,"FALLBACK_ROUTINE_WINDOW_CONFLICT"),
        ("family",True,[2230,2254],False,"FALLBACK_ROUTINE_WINDOW_CONFLICT"),
        ("rest",True,[2230,2254],False,"FALLBACK_ROUTINE_WINDOW_CONFLICT"),
        ("unassigned",True,[2230,2254],False,"FALLBACK_ROUTINE_WINDOW_CONFLICT"),
        ("private_travel",True,[2231,2254],False,"FALLBACK_ROUTINE_WINDOW_CONFLICT"),
        ("private_travel",True,[2220,2230],False,"FALLBACK_ROUTINE_WINDOW_UNRESOLVED"),
        ("private_travel",True,[2254,2260],False,"FALLBACK_ROUTINE_WINDOW_UNRESOLVED"),
    ]
    for (mode, (rstate,conf,win,accept,why)) in product(modes,routine_specs):
        d=sample()
        d["vehicles"][0]["available"]=False
        d["routine"][0].update(mode=rstate,confirmed=conf,window=win)
        alt(d,kind=mode)
        actual=o.actual(d,expect=mode if accept else "hold",codes=(() if accept else (why,)),
                        move=[2230,2254] if accept else None)
        check(actual["fallback_purpose"]==("private" if accept else None),"bad alternative purpose")
        matrix+=1
    mark("independent fake work/rest/unknown/typed routine and uncovered schedule controls",matrix==22)

    for kind in modes:
        for window in ([2220,2230],[2254,2264],[2253,2264],[2220,2231]):
            d=sample("service")
            d["vehicles"][0]["available"]=False
            d["routine"][0]["window"]=[2230,2254]
            add_routine(d,"forbidden_edge",A,window,"private",None,"rest")
            alt(d,kind=kind)
            intersects=bool(set(range(2230,2254))&set(range(*window)))
            state="hold" if intersects else kind
            o.actual(d,expect=state,codes=("FALLBACK_ROUTINE_WINDOW_CONFLICT",) if intersects else (),
                     move=None if intersects else [2230,2254])
            alt_wrong=deepcopy(d)
            alt_wrong["fallback"][0]["purpose"]="private"
            o.actual(alt_wrong,expect="hold",codes=("FALLBACK_WITNESS_SCOPE_OR_TIME_UNVERIFIED",))
    mark("same absolute minute touching routine and cross-purpose checks independent of evidence label",True)

    # Model actual movement in a wholly different interval from both rejected
    # original drive requests, then verify either one or two valid alternatives.
    foil=[(2990,3000),(3000,3010),(3009,3020),(3010,3015),(3034,3035),(3035,3040),(3040,3050)]
    control=0
    for first,second in product(foil,repeat=2):
        d=sample()
        d["vehicles"][0]["available"]=False
        vehicle(d,"second_auto",initial="north_yard",available=False)
        add_leg(d,"second_leg","second_auto",A,4010,4023,"north_yard","west_canteen",routine=False)
        add_routine(d,"authorized_solo_time",A,(2982,3060),"private")
        alt(d,identifier="walk_claim",move=first)
        alt(d,key="second_leg",identifier="passenger_claim",kind="passenger",move=second)
        collide=bool(set(range(*first))&set(range(*second)))
        need=("FALLBACK_RESIDENT_SCHEDULE_OVERLAP",) if collide else ()
        a=o.actual(d,expect="hold" if collide else "walk",codes=need,move=None if collide else list(first))
        c=o.actual(d,key="second_leg",expect="hold" if collide else "passenger",codes=need,move=None if collide else list(second))
        if collide:
            check(a["fallback_purpose"] is None and c["fallback_purpose"] is None,"collision leaks actionable movement")
        control+=1
    mark("actual fallback movement pairing independent from original drive timestamps, including one-minute overlap/adjacency",
         control==49)
    for first in foil+[(3014,3015),(3020,3030)]:
        d=sample()
        d["vehicles"][0]["available"]=False
        vehicle(d,"another_vehicle",initial="north_yard")
        add_leg(d,"runnable_leg","another_vehicle",A,3014,3035,"north_yard","west_canteen",routine=False)
        add_routine(d,"usable_minutes",A,(2980,3070),"private")
        alt(d,identifier="walk_different_time",move=first)
        intersects=bool(set(range(*first))&set(range(3014,3035)))
        o.actual(d,key="runnable_leg")
        o.actual(d,expect="hold" if intersects else "walk",
                 codes=("FALLBACK_RESIDENT_SCHEDULE_OVERLAP",) if intersects else (),move=None if intersects else list(first))
    mark("valid drive never removed; its actual interval blocks conflicting fallback only",True)

    witnessed=[]
    for status in (False,None):
        d=sample()
        d["grants"].append(dict(d["grants"][0],id=i("road_authority_short_veto"),
                                active=status,window=[2231,2232]))
        name="AUTHORIZATION_UNKNOWN_OVERLAP" if status is None else "AUTHORIZATION_DENIAL_OVERLAP"
        hold_only=o.actual(d,expect="hold",codes=(name,))
        alt(d,kind="passenger",move=(2230,2254))
        passenger=o.actual(d,expect="passenger",codes=(name,),move=[2230,2254])
        witnessed.append([status,hold_only["suggestion"],passenger["suggestion"],passenger["holds"]])
    mark("explicit deny/unknown never becomes a drive, independent passenger witness does not change the denial",True)

    # Exact purpose and minute checks apply to second model day, including
    # one real-minute boundary in the integer simulation without date guesses.
    for kind in modes:
        d=sample()
        d["vehicles"][0]["available"]=None
        d["routine"][0]["window"]=[1438,1442]
        alt(d,kind=kind,move=(1439,1441),evidence=(1438,1442))
        o.actual(d,expect=kind,move=[1439,1441])
    mark("explicit earlier or cross-midnight alternative can be planned, no current clock or retrospective dispatch assumed",True)
    return {"routine_controls":matrix,"fallback_pair_grid":control,"supported_same_minute_overlap":True,
            "same_resident_valid_drive_vs_fallback_controls":9,"deny_independent_passenger":witnessed,
            "no_implicit_reschedule_or_passenger_assignment":True}


def namespace_tests(o,mark):
    p=sample("service")
    alt(p,kind="passenger")
    invalid=("navruz","bogiston_pickup","family_01_car","household_p023","sim118_school",
             "Sim117_actor","sim117__entity","sim117_","sim117_7wrong","sim117_встреча","sim117_"+"q"*58)
    rejects=0
    for table,keys in ID_KEYS.items():
        for key,value in product(keys,invalid):
            d=deepcopy(p)
            mutate_id(d[table][0],key,value)
            o.refuse(d, "sim117_",
                     through_cli=(value=="navruz" and key in ("id","issuer.id","ownership.id")))
            rejects+=1
    mark("all synthetic entity/typed-ref positions reject old stock and malformed namespace variants independently",
         rejects==sum(map(len,ID_KEYS.values()))*len(invalid))
    d=sample()
    prefix_ok="sim117_"+"q"*57
    before=d["trips"][0]["id"]
    d["trips"][0]["id"]=prefix_ok
    for table in ("reservations","parking"):
        for row in d[table]:
            if row["trip"]==before:
                row["trip"]=prefix_ok
    out=o.run(d)["dispositions"]
    mark("boundary length full prefixed 64 character trip ID remains synthetic",prefix_ok in out and len(prefix_ok)==64)
    for field,other in (("audience","live_game"),("schema","orom.lr117.inert-transport-plan/1")):
        d=sample(); d[field]=other
        o.refuse(d,"not a synthetic",through_cli=True)
    # This prefix isolation is syntax, not a proof that arbitrary writers can
    # use occupation or narrative labels as runtime references.
    d=sample()
    d["residents"][0]["occupation"]="navruz"
    out=o.actual(d)
    mark("occupation is inert taxonomy label and never echoed as actor identity",out["resident"]==A)
    for key in ("movement_window","purpose"):
        d=sample();d["vehicles"][0]["available"]=False;alt(d)
        del d["fallback"][0][key]
        o.refuse(d,"fallback witness",through_cli=True)
    p=o.run(sample("household"))
    c=run_script(o.cli,("--synthetic",),encoded(sample("household")))
    mark("real successor CLI matches pure result and cannot grant physical authority",
         c.returncode==0 and json.loads(c.stdout)==p and not c.stderr and not any(p[k] for k in FLAGS))
    return {"invalid_identifier_controls":rejects,"model_foreign_labels_not_actor_identity":True,
            "value_type_and_known_table_refs_still_distinct":True}


def strip_old(d):
    x=deepcopy(d)
    x["schema"]="orom.lr117.inert-transport-plan/1"
    for table,keys in ID_KEYS.items():
        for row in x[table]:
            for name in keys:
                k,split,key=name.partition(".")
                field=row[k] if not split else (row[k] or {}).get(key)
                if type(field) is str:
                    mutate_id(row,name,field.removeprefix(PREFIX))
            if table=="routine":
                row.pop("confirmed")
            elif table=="fallback":
                row.pop("purpose")
                row.pop("movement_window")
    return x


def compare_old(o,old,mark):
    old_out=lambda spec:old.Candidate(old.strict_json(encoded(spec))).report()["dispositions"]["leg"]
    confirmation={}
    for status in (False,None):
        x=sample()
        x["grants"].append(dict(x["grants"][0],id=i("old_short"),window=[2232,2233],active=status))
        ancien=old_out(strip_old(x))
        fresh=o.actual(x,expect="hold",codes=(("AUTHORIZATION_DENIAL_OVERLAP" if status is False else
                                               "AUTHORIZATION_UNKNOWN_OVERLAP"),))
        check(ancien["suggestion"]=="drive_candidate" and fresh["suggestion"]=="hold","prior shorter cut not reconstructed")
        confirmation[("short_explicit_no" if status is False else "short_explicit_unknown")]=[ancien["suggestion"],fresh["suggestion"]]
    for choice in ("walk","passenger"):
        x=sample()
        x["vehicles"][0]["available"]=False
        x["routine"][0]["mode"]="work"
        alt(x,kind=choice)
        previous=old_out(strip_old(x))
        fresh=o.actual(x,expect="hold",codes=("FALLBACK_ROUTINE_WINDOW_CONFLICT",))
        check(previous["suggestion"]==choice and fresh["suggestion"]=="hold","old fallback conflict not independently reproduced")
        confirmation["old_work_time_"+choice]=[previous["suggestion"],fresh["suggestion"]]
    def change_ids(tree,key,replacement):
        if type(tree) is dict:
            return {k:change_ids(v,key,replacement) for k,v in tree.items()}
        if type(tree) is list:
            return [change_ids(v,key,replacement) for v in tree]
        return replacement if tree==key else tree
    x=sample()
    raw=change_ids(change_ids(strip_old(x),A.removeprefix(PREFIX),"navruz"),i("field_vehicle").removeprefix(PREFIX),"family_01_car")
    old_result=old_out(raw)
    check(old_result["resident"]=="navruz" and old_result["vehicle"]=="family_01_car" and
          old_result["suggestion"]=="drive_candidate","earlier synthetic alias not independently reproduced")
    newer=change_ids(change_ids(x,A,"navruz"),i("field_vehicle"),"family_01_car")
    o.refuse(newer,"sim117_",through_cli=True)
    confirmation["old_world_id_echo"]=[old_result["suggestion"],"refused"]
    mark("all three predecessor review problem classes independently reproduced and new candidate refuses",len(confirmation)==5)
    return confirmation


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--author",type=Path,required=True)
    p.add_argument("--original",type=Path,required=True)
    p.add_argument("--old-peer",type=Path,required=True)
    a=p.parse_args()
    marks=[]
    def mark(label,val):
        check(val,label)
        marks.append(label)
    successor,old,manifest=load_source(a,mark)
    oracle=Oracle(successor,a.author/CONTRACT_PATH)
    prev=compare_old(oracle,old,mark)
    g=grant_tests(oracle,mark)
    f=fallback_tests(oracle,mark)
    n=namespace_tests(oracle,mark)
    considered=expect_manifest(a.author,"freeze-manifest.json",V11,("SHA256SUMS",))
    mark("candidate author earlier author and earlier independent hashes unchanged",
         considered==manifest and digest(read(a.original/(EVIDENCE+"freeze-manifest.json")))==V1 and
         digest(read(a.old_peer/"SHA256SUMS"))==OLD_PEER_SUMS)
    result={
        "schema":"orom.lr117.independent-transport-source-review/1.1",
        "classification":"ACCEPT_SYNTHETIC_CORRECTIONS_HOLD_PROPERTY_AND_NATIVE_WITH_TYPED_ISSUER_INPUT_LIMIT_NOT_AUTHORITY",
        "owner_request":OWNER,"exact_successor_sha256":V11,"exact_successor_policy_sha256":PROGRAM,
        "exact_successor_support_files":manifest["files"],"source_hold_sha256":REPORT,
        "v1_frozen_unchanged_sha256":V1,"v1_independent_unchanged_sha256":OLD_PEER_SUMS,
        "v1_independent_result_unchanged_sha256":OLD_PEER_REPORT,"stock":STOCK,"stock_tree":TREE,
        "successor_author_result_replayed_byte_for_byte_sha256":AUTHOR_RESULT,"named_checks":len(marks),"checks":marks,
        "v1_cases_reproduced_then_corrected":prev,"grants":g,"fallback":f,"namespace":n,
        "fresh_model_evaluations":oracle.calls,"fresh_invalid_input_refusals":oracle.structural,
        "independent_fixture_trace_sha256":oracle.trace.hexdigest(),
        "runtime_or_integration_or_native_or_save_or_CI":False,
        "ownership_or_eligibility_or_services_ever_granted_by_review":False,
        "stock_profiles_or_saves_read":False,"actual_reservations_or_passenger_seats_created":False,
    }
    print(json.dumps(result,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    try:
        main()
    except (RuntimeError,ValueError,KeyError,TypeError,AttributeError,OSError,subprocess.SubprocessError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        raise SystemExit(2)
