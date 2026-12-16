#!/usr/bin/env python3
"""Replay only the exact detached bakery adapter preflight correction."""
from copy import deepcopy
from difflib import unified_diff
from hashlib import sha256
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys

HERE=Path(__file__).resolve().parent
PARENT=HERE.parent
OLD=PARENT/"orom-lr118-bakery-service-pilot-v1.3"
PEER=PARENT/"orom-lr118-bakery-service-v1.3-peer"
OLD_SOURCE="ef024d890dd4af49d678f95e2deeb627de4f00f6bc482d4f5e0e13c1c3ebbefe"
OLD_MANIFEST="365cd910661d3a9eec10f7fab29dcd39c1566c880a45d8bd49eb05fe663afbbf"
OLD_REPLAY="7adcf39a147d6d093d2eee36ea68cb12eaaee15f2180c5df6205326f75cbb385"
PEER_MANIFEST="d713a620f4aa8338978799309c2400ead8aa61c55bf3278d1f62825f587fdbce"
PEER_REPLAY="b7c9aab5ff8e5995f386c9416d9f781aef367d8775d2b216a0bed3876bae1994"
PEER_VERIFIER="a44b5316d6b915eec6e1c9e5f877ed0831851979441bd66b8153b9278df8ff1e"
NEW_SOURCE="8a88febfac43fc1a1f23bcdb35ba8fc2f0bafb6dfece4b14d98ab19d995eb4e0"
DELTA="bbefa362ac42b040207ce534125ee64d492d3f5cb19480d5dd8e5b372f257b27"
FIXTURE="4fe1d09e402fe5f50767d3be476afb0b375cf39703f54252f3d71112c0dbea7e"
HELD="owner_site_or_epoch_not_bound"
POS="dry_supply_available"
SLOTS=("owner","site","venue","profile","epoch","tick","tag")
AUTH=("producer_authority","actual_freshness_verified","two_fixture_reads_agreed")
DIRECT=[]


def must(ok,label):
    if not ok:
        raise RuntimeError(label)


def check(label,ok):
    must(ok and label not in DIRECT,label)
    DIRECT.append(label)


def raw(p,sha):
    must(p.is_file() and p.resolve()==p,"exact regular file "+str(p))
    b=p.read_bytes()
    must(sha256(b).hexdigest()==sha,"changed file "+str(p))
    return b


def imported(p,sha,name):
    raw(p,sha)
    spec=importlib.util.spec_from_file_location(name,p)
    mod=importlib.util.module_from_spec(spec)
    sys.modules[name]=mod
    spec.loader.exec_module(mod)
    return mod


def locked():
    original=json.loads(raw(OLD/"freeze-manifest.json",OLD_MANIFEST))
    independent=json.loads(raw(PEER/"freeze-manifest.json",PEER_MANIFEST))
    for root,table,label in ((OLD,original["files"],"v1.3 author"),(PEER,independent["files"],"independent v1.3 peer")):
        for n,e in table.items():
            check("Exact preceding "+label+" file "+n,len(raw(root/n,e["sha256"]))==e["bytes"])
    raw(OLD/"source-replay.json",OLD_REPLAY)
    expected=raw(PEER/"independent-result.json",PEER_REPLAY)
    raw(PEER/"review_custody.py",PEER_VERIFIER)
    opt="-IOB" if sys.flags.optimize else "-IB"
    env={**os.environ,"GIT_NO_LAZY_FETCH":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}
    archived=subprocess.check_output([sys.executable,opt,str(PEER/"review_custody.py")],cwd=PEER,env=env,timeout=180)
    g=json.loads(expected)
    check("Archived independent malformed Context proof reproduced byte-for-byte",archived==expected and
          g["exact_author_manifest"]==OLD_MANIFEST and g["exact_author_replay"]==OLD_REPLAY and
          not g["structure_only_context_boundary"]["native_or_actual_authority_leak"] and
          g["structure_only_context_boundary"]["same_issue_uninitialized_exact_type"])
    b=raw(OLD/"bakery_pilot.py",OLD_SOURCE).decode("utf-8")
    c=raw(HERE/"bakery_pilot.py",NEW_SOURCE).decode("utf-8")
    delta=raw(HERE/"context-preflight.patch",DELTA).decode("utf-8")
    check("Exact unified diff derives from unchanged baseline bytes and one target block",
          delta=="".join(unified_diff(b.splitlines(True),c.splitlines(True),"v1.3/bakery_pilot.py","v1.3.1/bakery_pilot.py",n=3))
          and len([x for x in delta.splitlines() if x.startswith("@@")])==1)
    # Explicit slice equality of unrelated activity, clock, actor, queue and provider code.
    i=b.index('        if not valid_context(ctx):\n',b.index('class SnapshotAdapter:'))
    j=c.index('        try:\n',c.index('class SnapshotAdapter:'))
    boundary='        def bound(observation,phase):\n'
    check("Only phase-neutral preflight changed; policy, provider, argument and permission code identical",
          b[:i]==c[:j] and b[b.index(boundary):]==c[c.index(boundary):] and 'hasattr(ctx,error.name)' in c[j:c.index(boundary)])
    return imported(OLD/"bakery_pilot.py",OLD_SOURCE,"frozen_bakery_preflight_v13"), \
           imported(HERE/"bakery_pilot.py",NEW_SOURCE,"detached_bakery_preflight_v131"),g


def safe(r):
    return (not any(v for k,v in r.items() if k.startswith(("may_","native_"))) and
            r["stock_changes"]==0 and not r["roles_beds_or_roster_changed"] and
            r["producer_authority"]=="HOLD_NO_NATIVE_PRODUCER" and r["actual_freshness_verified"] is False and
            ("service" not in r or
             (not any(q["served"] for q in r["customer_queue"]["items"]) and
              not r["supply"]["granted_or_stock_added"] and
              not r["route"]["physical_clearance_known"])))


def valid(m,q):
    v=q["context"]
    return m.fixture_context(v["epoch"],v["tick"],v["tag"])


def blank_for(m):
    return m.dry_base(HELD)|dict(zip(AUTH,("HOLD_NO_NATIVE_PRODUCER",False,False)))


def run(m,a,q,late=None,style="paired"):
    s=valid(m,q)
    calls=[]
    def observe():
        calls.append(len(calls))
        if style=="expect_only_one" and len(calls)>1:
            raise RuntimeError("unexpected terminal call")
        if len(calls)==1:
            return s,m.BEFORE_PHASE,q
        if len(calls)>2:
            raise RuntimeError("unexpected call beyond terminal")
        if style=="error_at_terminal":
            raise RuntimeError("synthetic supplier error")
        if style=="replace_terminal_scope":
            return valid(m,q),m.AFTER_PHASE,late
        if style=="mutate_alias":
            q["stock_ready"]=0
            return s,m.AFTER_PHASE,q
        return s,m.AFTER_PHASE,late if late is not None else q
    return a.read(s,observe),calls


def eight(previous,current,p,peer):
    baseline=peer["structure_only_context_boundary"]
    changed=[]
    for key in (*SLOTS,"uninitialized_exact_type"):
        is_uninitialized=key=="uninitialized_exact_type"
        previous_adapter=previous.SnapshotAdapter()
        current_adapter=current.SnapshotAdapter()
        seen=[]
        cb=lambda:seen.append("never")
        if not is_uninitialized:
            c0=valid(previous,p);c1=valid(current,p)
            object.__delattr__(c0,key);object.__delattr__(c1,key)
        else:
            c0=object.__new__(previous.Context);c1=object.__new__(current.Context)
        try:
            previous_adapter.read(c0,cb)
        except AttributeError as e:
            check("Prior exact malformed preflight reproduced "+key,
                  e.name==("owner" if is_uninitialized else key) and not seen and
                  (baseline["same_issue_uninitialized_exact_type"] if is_uninitialized else
                   any(x["missing_slot"]==key and x["preflight_exception"]=="AttributeError" for x in baseline["missing_slot_cases"])))
        else:
            raise RuntimeError("obsolete exception not reproduced "+key)
        result=current_adapter.read(c1,cb)
        check("Current malformed preflight is blank exact refusal before any provider "+key,
              result==blank_for(current) and safe(result) and not seen and not current_adapter._busy)
        r,calls=run(current,current_adapter,p,deepcopy(p))
        check("Same adapter normal unblocked after malformed preflight "+key,
              r["two_fixture_reads_agreed"] and r["reason"]==POS and safe(r) and calls==[0,1])
        changed.append({"malformed_case":key,"before":"AttributeError","after":result["reason"],
                        "malformed_provider_calls":0,"advice_is_blank":True})
    return changed


def preserve_errors(M,q):
    class AttributeSubclass(AttributeError):
        pass
    class NameSubclass(str):
        pass
    s=valid(M,q)
    original=M.valid_context
    for label,error in (
        ("unrelated_attribute",AttributeError("local diagnostic symbol",name="debug_symbol",obj=s)),
        ("known_attribute_actually_exists",AttributeError("deliberate processing diagnostic",name="owner",obj=s)),
        ("different_object",AttributeError("foreign owner check",name="owner",obj=object())),
        ("unrelated_subclass",AttributeSubclass("only exact missing slot",name="owner",obj=s)),
        ("unrelated_nonprimitive_name",AttributeError("special name type",name=NameSubclass("owner"),obj=s)),
        ("other_preflight_exception",RuntimeError("not a slot error")),
    ):
        events=[]
        try:
            def external(_):
                raise error
            M.valid_context=external
            try:
                M.SnapshotAdapter().read(s,lambda:events.append(1))
            except Exception as e:
                check("Existing unrelated error propagates "+label,e is error and not events)
            else:
                raise RuntimeError("unrelated exception swallowed")
        finally:
            M.valid_context=original


def parity(previous,current,q):
    simple_examples=(
       ("identical_source",{},{},"paired",POS,[0,1]),
       ("inventory_change",{},{"stock_ready":0},"paired","payload_changed_before_advice",[0,1]),
       ("stock_unavailable_now",{"stock_ready":0},{"stock_ready":0},"paired","out_of_stock",[0,1]),
       ("withdrawn_row",{},{"queue":[]},"paired","payload_changed_before_advice",[0,1]),
       ("late_closing_clock",{},{"minute":990},"paired","payload_changed_before_advice",[0,1]),
       ("same_mutable_alias_late",{},{},"mutate_alias","payload_changed_before_advice",[0,1]),
       ("terminal_provider_failure",{},{},"error_at_terminal","fixture_provider_failed",[0,1]),
       ("equal_lookalike_terminal_scope",{},{},"replace_terminal_scope","terminal_phase_or_context_changed",[0,1]),
       ("malformed_first",{"minute":True},{},"expect_only_one","invalid_sample",[0]),
    )
    for k,left,right,mode,why,want_visits in simple_examples:
        p0=deepcopy(q)|left;p1=deepcopy(q)|right
        old,seen_before=run(previous,previous.SnapshotAdapter(),deepcopy(p0),deepcopy(p1),mode)
        new,seen_after=run(current,current.SnapshotAdapter(),deepcopy(p0),deepcopy(p1),mode)
        check("Exact old-valid adapter shape and evaluation preserved "+k,
              old==new and safe(old) and safe(new) and new["reason"]==why and seen_before==seen_after==want_visits)
    s=valid(current,q)
    a=current.SnapshotAdapter()
    seen=[]
    f=lambda:seen.append(1)
    r=a.read(s,f,f)
    check("Legacy split remains unread",safe(r) and r["reason"]=="split_provider_not_supported" and not seen)
    check("Policy constants and exact stock anchors remain byte-slice and value-identical",
          all(getattr(previous,k)==getattr(current,k) for k in
              ("VENUE_CENTER","HOURS","DELIVERY_START","CAPACITY","STAFF_RADIUS_M","COUNTER_RADIUS_M","FIXED_GOAL_ARRIVAL_MAX_M",
               "NEAR_NONSEAT_ARRIVAL_LT_M","ENTRY_TO_COUNTER","NODES","MAX_QUEUE","TIMEOUT_S","STOCK","TREE","ADVICE_TG")))
    clocks=0;hold=0
    for minute in range(1440):
        one=deepcopy(q)|{"minute":minute}
        old,events0=run(previous,previous.SnapshotAdapter(),one,deepcopy(one))
        new,events1=run(current,current.SnapshotAdapter(),one,deepcopy(one))
        must(old==new and safe(new) and new["two_fixture_reads_agreed"] and events0==events1==[0,1],
             "valid-mode bookends changed at "+str(minute))
        clocks+=1;hold+=new["reason"]=="closed_hours"
    check("Every game minute exact bookend response plus no-authority markers unchanged",clocks==1440 and hold==840)
    return {"valid_paired_game_minutes":clocks,"closed_hours_minutes":hold,"two_observations_each":True}


def main():
    previous,current,peer=locked()
    q=json.loads(raw(OLD/"example-fixture.json",FIXTURE))
    d=eight(previous,current,q,peer)
    preserve_errors(current,q)
    normal=parity(previous,current,q)
    result={"schema":"orom.lr118.bakery-v1.3.1-preflight-author-replay/1",
            "decision":"NARROW_DETACHED_PREFLIGHT_BLANK_HOLD__NATIVE_AND_SERVICE_AUTHORITY_HELD",
            "exact_v13_source_sha256":OLD_SOURCE,"exact_v13_manifest_sha256":OLD_MANIFEST,
            "exact_v13_peer_sha256":PEER_REPLAY,"preflight_only_source_sha256":NEW_SOURCE,"delta_sha256":DELTA,
            "directed_checks":len(DIRECT),"check_names":DIRECT,"eight_exact_malformed_preflight_inputs":d,
            "normal_scope_parity":normal,"actual_stock_change":False,"native_execution":False,
            "actual_service_roles_or_authority":False,"actual_producer_freshness_verified":False}
    print(json.dumps(result,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
