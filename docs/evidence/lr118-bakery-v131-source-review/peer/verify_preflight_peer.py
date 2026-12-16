#!/usr/bin/env python3
"""Independent review of one preflight hunk. No engine, network or save access."""
import ast
from collections import Counter
from copy import deepcopy
from difflib import unified_diff
from hashlib import sha256
import importlib.util
import json
import math
from pathlib import Path
import subprocess
import sys

HERE=Path(__file__).resolve().parent
NEW=HERE.parent/"orom-lr118-bakery-service-pilot-v1.3.1"
OLD=HERE.parent/"orom-lr118-bakery-service-pilot-v1.3"
MAN="cfdcd784d8af8c664d42de00645ace9f98d83e34332eba8fd85527a38b534a68"
RECEIPT="f294fa190b962d99f54b396f3610e051da24eaf95dc237756b02dabe729ee0ef"
BASE="365cd910661d3a9eec10f7fab29dcd39c1566c880a45d8bd49eb05fe663afbbf"
CODE="8a88febfac43fc1a1f23bcdb35ba8fc2f0bafb6dfece4b14d98ab19d995eb4e0"
SOURCE="ef024d890dd4af49d678f95e2deeb627de4f00f6bc482d4f5e0e13c1c3ebbefe"
FIXTURE="4fe1d09e402fe5f50767d3be476afb0b375cf39703f54252f3d71112c0dbea7e"
PATCH="bbefa362ac42b040207ce534125ee64d492d3f5cb19480d5dd8e5b372f257b27"
STATS=Counter()


def ck(key,ok):
    if not ok:
        raise RuntimeError(key)
    STATS[key]+=1


def sha(b):
    return sha256(b).hexdigest()


def read(p,pin):
    b=p.read_bytes()
    ck("named_regular_exact_preimages",p.is_file() and p.resolve()==p and sha(b)==pin)
    return b


def loaded(path,name):
    spec=importlib.util.spec_from_file_location(name,path)
    m=importlib.util.module_from_spec(spec)
    sys.modules[name]=m
    spec.loader.exec_module(m)
    return m


def closure(root,manifest_lock):
    a=json.loads(read(root/"freeze-manifest.json",manifest_lock))
    for k,v in a["files"].items():
        ck("full_manifest_byte_count",len(read(root/k,v["sha256"]))==v["bytes"])
    return a


def structural(a,b):
    delta="".join(unified_diff(a.splitlines(keepends=True),b.splitlines(keepends=True),
                              "v1.3/bakery_pilot.py","v1.3.1/bakery_pilot.py",n=3))
    ck("exactly_one_unified_hunk",delta.encode()==read(NEW/"context-preflight.patch",PATCH) and delta.count("\n@@ ")==1)
    left=ast.parse(a);right=ast.parse(b)
    def method(t):
        c=next(x for x in t.body if isinstance(x,ast.ClassDef) and x.name=="SnapshotAdapter")
        return next(x for x in c.body if isinstance(x,ast.FunctionDef) and x.name=="read")
    old=method(left);new=method(right)
    dump=lambda l:[ast.dump(x,include_attributes=False) for x in l]
    b_at=next(i for i,x in enumerate(old.body) if isinstance(x,ast.FunctionDef) and x.name=="bound")
    n_at=next(i for i,x in enumerate(new.body) if isinstance(x,ast.FunctionDef) and x.name=="bound")
    ck("bound_both_suppliers_consumer_and_finally_unchanged",dump(old.body[b_at:])==dump(new.body[n_at:]))
    ck("topic_nested_and_split_guards_unchanged",dump(old.body[:3])==dump(new.body[:3]))
    handler=new.body[3]
    ck("exact_preflight_attribute_handler_before_busy",isinstance(handler,ast.Try) and len(handler.handlers)==1 and isinstance(handler.handlers[0].type,ast.Name) and
       handler.handlers[0].type.id=="AttributeError" and any(isinstance(x,ast.Raise) for x in ast.walk(handler.handlers[0])))
    new.body=old.body
    ck("no_other_policy_or_direct_assess_AST_changed",ast.dump(left,include_attributes=False)==ast.dump(right,include_attributes=False))


def fresh(m,q):
    z=q["context"]
    return m.fixture_context(z["epoch"],z["tick"],z["tag"])


def held(x):
    return (all(v is False for k,v in x.items() if k.startswith(("may_","native_"))) and x["stock_changes"]==0
            and x["producer_authority"]=="HOLD_NO_NATIVE_PRODUCER" and x["actual_freshness_verified"] is False)


def pair(m,q,left,right,terminal_scope=False):
    context=fresh(m,q);calls=[]
    def observe():
        stage=len(calls)
        calls.append(stage)
        if stage==0:
            return context,m.BEFORE_PHASE,left
        if stage==1:
            return (fresh(m,q) if terminal_scope else context),m.AFTER_PHASE,right
        raise RuntimeError("unplanned third observation")
    return m.SnapshotAdapter().read(context,observe),calls


def reorder(x):
    if type(x) is dict:
        return {k:reorder(x[k]) for k in reversed(tuple(x))}
    if type(x) is list:
        return [reorder(y) for y in x]
    return x


def review(old,new,q):
    why="owner_site_or_epoch_not_bound"
    blank=new.dry_base(why)|{"producer_authority":"HOLD_NO_NATIVE_PRODUCER","actual_freshness_verified":False,
                           "two_fixture_reads_agreed":False}
    cases=[]
    for missing in [("owner",),("site",),("venue",),("profile",),("epoch",),("tick",),("tag",),
                    ("owner","venue","tag"),("tick","tag"),("profile","epoch"),tuple(new.Context.__slots__)]:
        results=[]
        for m in (old,new):
            x=fresh(m,q)
            for name in missing:
                object.__delattr__(x,name)
            a=m.SnapshotAdapter();calls=[]
            try:
                o=a.read(x,lambda:calls.append("unwanted"))
            except AttributeError as e:
                ck("exact_predecessor_failed_slot_identity",m is old and e.obj is x and e.name==missing[0])
                results.append("prior_exact_AttributeError")
            else:
                ck("new_is_exact_blank_before_any_observer",m is new and o==blank and held(o) and a._busy is False)
                results.append(o["reason"])
                ph=[]
                def observer():
                    ph.append(len(ph))
                    return (context,m.BEFORE_PHASE if len(ph)==1 else m.AFTER_PHASE,deepcopy(q))
                context=fresh(m,q)
                replay=a.read(context,observer)
                ck("same_adapter_reusable_after_missing_slot",replay["reason"]=="dry_supply_available" and
                   replay["two_fixture_reads_agreed"] is True and ph==[0,1] and held(replay))
            ck("no_callback_for_either_malformed_adapter",calls==[])
            try:
                m.assess(x,q)
            except AttributeError as e:
                ck("direct_assess_remains_exact_original_error_path",e.name==missing[0] and e.obj is x)
            else:
                raise RuntimeError("direct assess unexpectedly changed")
        cases.append([list(missing),*results])
    x=object.__new__(new.Context)
    ck("entirely_uninitialized_exact_context_also_holds",new.SnapshotAdapter().read(x,lambda:1/0)==blank)
    # Earlier structurally invalid fields make later absent fields irrelevant.
    for m in (old,new):
        x=fresh(m,q)
        object.__setattr__(x,"owner","wrong")
        object.__delattr__(x,"tag")
        ck("old_and_new_prevalidate_wrong_owner_before_remaining_slots",m.SnapshotAdapter().read(x,lambda:1/0)==blank)
    # Test the newly enclosed seal path, not just predicate failures.
    original=new.seal
    x=fresh(new,q)
    class SubAttr(AttributeError):
        pass
    for e in (AttributeError("without metadata"), AttributeError("present",name="tick",obj=x),
              AttributeError("foreign missing",name="epoch",obj=object()),
              AttributeError("field unknown",name="undefined",obj=x),SubAttr("not exact",name="tick",obj=x),RuntimeError("unrelated")):
        def artificial(_):
            raise e
        new.seal=artificial
        try:
            calls=[]
            ad=new.SnapshotAdapter()
            try:
                ad.read(x,lambda:calls.append(1))
            except Exception as got:
                ck("preflight_seal_unrelated_error_not_swallowed_before_provider",got is e and calls==[] and not ad._busy)
            else:
                raise RuntimeError("unexpected preflight suppression")
        finally:
            new.seal=original
    weather=lambda p,r:p|{"weather":p["weather"]|{"rain":r}}
    badcases=[
        ("same_data_dict_reorder",q,reorder(q),False,"dry_supply_available",[0,1],True),
        ("late_inventory_edit",q,q|{"stock_ready":6},False,"payload_changed_before_advice",[0,1],False),
        ("exact_value_context_clone_at_end",q,q,True,"terminal_phase_or_context_changed",[0,1],False),
        ("canonical_signed_zero_not_fuzzy_equal",weather(q,0.),weather(q,-0.),False,"payload_changed_before_advice",[0,1],False),
        ("nan_initial_only",weather(q,math.nan),q,False,"invalid_sample",[0],False),
        ("nan_terminal",q,weather(q,math.nan),False,"payload_changed_before_advice",[0,1],False),
        ("infinity_terminal",q,weather(q,math.inf),False,"payload_changed_before_advice",[0,1],False)]
    normal=[]
    for name,a,b,clone,why,events,agreement in badcases:
        left,lc=pair(old,q,deepcopy(a),deepcopy(b),clone)
        right,rc=pair(new,q,deepcopy(a),deepcopy(b),clone)
        ck("bookend_action_and_data_parity",left==right and held(right) and
           right["reason"]==why and lc==rc==events and right["two_fixture_reads_agreed"] is agreement)
        normal.append([name,why,events,agreement])
    return cases,normal


def main():
    ck("isolated_no_bytecode",sys.flags.isolated and sys.dont_write_bytecode)
    a=closure(NEW,MAN)
    b=closure(OLD,BASE)
    ck("no_native_side_effect_or_authority",a["native_scope_held"] and not a["actual_producer_or_services_authorized"] and
       not a["stock_or_author_or_independent_prior_mutation"] and a["line_delta_hunks"]==1 and a["author_exact_v13_manifest"]==BASE)
    authors=read(NEW/"source-replay.json",RECEIPT)
    run=subprocess.run([sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(NEW/"verify_preflight_v131.py")],
                      cwd=NEW,capture_output=True,check=True,timeout=120).stdout
    ck("exact_author_replay_from_current_mode",run==authors)
    r=json.loads(authors)
    ck("upstream_checks_and_clock_coverage",r["directed_checks"]==60 and
       r["normal_scope_parity"]=={"closed_hours_minutes":840,"two_observations_each":True,"valid_paired_game_minutes":1440})
    old=read(OLD/"bakery_pilot.py",SOURCE)
    new=read(NEW/"bakery_pilot.py",CODE)
    structural(old.decode(),new.decode())
    before=loaded(OLD/"bakery_pilot.py","lr118_peer_bakery_v13")
    after=loaded(NEW/"bakery_pilot.py","lr118_peer_bakery_v131")
    q=json.loads(read(OLD/"example-fixture.json",FIXTURE))
    d,n=review(before,after,q)
    print(json.dumps({"schema":"orom.lr118.bakery-v131-independent-preflight-peer/1",
        "status":"ACCEPT_EXACT_ONE_HUNK_DETACHED_MISSING_SLOT_HOLD__NATIVE_STILL_HELD",
        "author_manifest":MAN,"author_replay":RECEIPT,"candidate_source":CODE,"prior_manifest":BASE,
        "directed_assertions":dict(sorted(STATS.items())),"missing_context_controls":d,"data_and_finiteness_controls":n,
        "untouched_direct_assess_is_not_an_untrusted_boundary":True,"native_or_device_or_service_or_save_access":False,
        "actual_effect_or_authority":False,
        "worker":{"model":"GPT-6.3 Astra","effort":"Persistent","attestation":"coordinator-selected configuration only"}},
        sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
