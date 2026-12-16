#!/usr/bin/env python3
"""Detached LR-118 v1.1: remove exactly one caller-owned label from serialization."""
import argparse
from dataclasses import replace
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
import sys

HERE=Path(__file__).resolve().parent
AUTHOR="orom-lr118-civic-snapshot-arbitration"
PEER=AUTHOR+"-peer"
V1_MAN="4fca386dcf8893538a3704e98b4111c07c17a5bbb6a6822c9ab430a8e3d7725f"
V1_SOURCE="455d4df0d160222bdf9b7961fb00558df5b30dc4e4d523da117f7616a4c49978"
V1_HARNESS="5dc1749541a18a582d4c3eb2b291751b304f23d45b7018dc670fa41b90954c41"
V1_RESULT="aab61c9052b2588264994bd7b0e26cc0978a70b2b727cc152646c54dd4929fcd"
P_MAN="0eb17cc63fa49834a274ec5d6dbac245ac37f434215a57378f63df3d94015aa2"
P_TEST="7ae2a3b70579f16d54343f7378d834a6e29d7355fc558f701728170796958da5"
P_RESULT="624fe1977d76509688fc65f1b1517a151543442cea0ea8fa4c015700576d6964"
V11_SOURCE="c30b93b0c556cb758441362d39769602494e8869efc96f440282e5ee2cfc9513"
CULL=b'"name":self.scope.fixture,'
STAGES={
 "hold_invalid_or_unbound_batch","hold_cross_capture_scope_or_shape_mismatch",
 "hold_invalid_conflicting_or_changed_source_fixture","hold_site_or_provenance_mismatch","detached_labels_only"}

def need(ok,why):
    if not ok:
        raise ValueError(why)

def sha(b):
    return sha256(b).hexdigest()

def read(p,h=None):
    need(p.is_file() and p.absolute()==p.resolve() and p.stat().st_size<1_000_000,"direct exact file")
    b=p.read_bytes()
    need(h is None or sha(b)==h,"byte-exact "+p.name)
    return b

def module(p,h,name):
    read(p,h)
    spec=importlib.util.spec_from_file_location(name,p)
    mod=importlib.util.module_from_spec(spec)
    sys.modules[name]=mod
    spec.loader.exec_module(mod)
    return mod

def closure(p,h):
    m=json.loads(read(p/"freeze-manifest.json",h))
    need(set(m["files"])|{"freeze-manifest.json","SHA256SUMS"}=={a.name for a in p.iterdir()},
         "pristine prior artifact closure")
    for n,f in m["files"].items():
        need(len(read(p/n,f["sha256"]))==f["bytes"],"frozen prior member length")
    return m

def redact_only(r):
    copied=dict(r)
    if copied["fixture_scope"] is not None:
        chunk=dict(copied["fixture_scope"])
        need(type(chunk.pop("name")) is str,"v1 precise field removal projection")
        copied["fixture_scope"]=chunk
    return copied

def noeffects(r):
    return (len(r["effect_flags"])==16 and all(v is False for v in r["effect_flags"].values()) and
            r["only_detached_reference"] is True)

def labels(r):
    return tuple(v["display_class"] for v in r["rows"])

def trial_matrix(test,frame,mod,suite):
    class Collect(test.Trials):
        def __init__(self):
            super().__init__(frame,mod,suite)
            self.output=[]
        def trial(self,k,q,b,*args,**kwargs):
            r=super().trial(k,q,b,*args,**kwargs)
            self.output.append((k,r))
            return r
    frame.A=mod
    exercise=Collect()
    exercise.stages()
    exercise.status_matrix()
    return exercise.output,dict(exercise.control)

def paired_case(frame,mod,suite,case,minute,foreign_label=None):
    frame.A=mod
    q=frame.scope(minute)
    if foreign_label is not None:
        q=replace(q,fixture=foreign_label)
    batch=frame.nominal(suite,q)
    if case=="wrong_outer_clone":
        q=replace(q)
    elif case=="wrong_source_commit":
        batch=frame.mutate(batch,1,commit=mod.PINS["school"].commit)
    elif case=="late_valid_closure":
        help_last=batch[2].terminal.source_capture
        batch=frame.mutate(batch,2,terminal=help_last._replace(closure="posted"))
    elif case=="wrong_phase":
        batch=(replace(batch[0],terminal=batch[0].initial),*batch[1:])
    decision=mod.arbitrate(suite,q,batch)
    return decision,decision.as_record(),q

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--shared",type=Path,required=True)
    x=p.parse_args()
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    shared=x.shared.absolute()
    orig=shared/AUTHOR
    peers=shared/PEER
    before=closure(orig,V1_MAN)
    peer_before=closure(peers,P_MAN)
    v1_body=read(orig/"civic_snapshot.py",V1_SOURCE)
    v11_body=read(HERE/"civic_snapshot.py",V11_SOURCE)
    need(v1_body.count(CULL)==1 and v1_body.replace(CULL,b"",1)==v11_body and len(v1_body)-len(v11_body)==26 and
         v11_body.count(b"self.scope.fixture")==0,"exact 26-byte deletion, no relocated serialized fixture label")
    frame=module(orig/"replay_civic.py",V1_HARNESS,"lr118_previous_civic_fixture_author")
    only=module(peers/"review_civic.py",P_TEST,"lr118_previous_civic_fixture_peer")
    prev=frame.A
    cur=module(HERE/"civic_snapshot.py",V11_SOURCE,"lr118_current_civic_source_v11")
    old_reference=json.loads(read(orig/"source-replay.json",V1_RESULT))
    prev_review=json.loads(read(peers/"independent-civic-result.json",P_RESULT))
    old_suite,old_files,roster,verified=frame.verified(shared)
    current_files={k:cur.SourceFiles(v.commit,v.code,v.manifest,v.peer) for k,v in old_files.items()}
    current_suite=cur.bind_exact_sources(current_files,roster)
    need(cur.PINS.keys()==prev.PINS.keys() and cur.STOCK==prev.STOCK and cur.OWNER==prev.OWNER and
         cur.TREE==prev.TREE and cur.AXES==prev.AXES and cur.FALSE_FLAGS==prev.FALSE_FLAGS and cur.SCHEMA==prev.SCHEMA,
         "identical immutable public source policy")
    # Author's archived checksums use exactly its mode, with old fixtures/signatures. Both modes are independent calls.
    frame.A=cur
    frame.check("strict_isolated_portable_interpreter",True)
    good,bad=frame.run(current_suite,current_files,roster)
    author={"validated_detached_reference_labels_only":good,"whole_batch_blank_on_a_terminal_closure_change":bad}
    need(author=={k:redact_only(v) for k,v in old_reference["examples"].items()} and
         dict(frame.COUNTS)==old_reference["counts"] and sum(frame.COUNTS.values())==6610,
         "existing author stage checks and two examples compare exactly except documented field")
    old_trace,old_counts=trial_matrix(only,frame,prev,old_suite)
    new_trace,new_counts=trial_matrix(only,frame,cur,current_suite)
    need(old_counts==new_counts and len(old_trace)==len(new_trace)==1296,"unchanged old peer scope/status probes")
    statuses=set()
    for (name,old),(which,new) in zip(old_trace,new_trace):
        need(name==which and redact_only(old)==new and noeffects(new),
             "serial projection differs outside the exact removed field: "+name)
        if new["fixture_scope"] is not None:
            need(set(new["fixture_scope"])=={"epoch","frame","day","tick","minute","not_upstream_live_proof"},
                 "never move label to another field")
        statuses.add(new["status"])
    need(statuses==STAGES,"same result stage enum")
    controls=[]
    for a in prev_review["audited"]["caller_label_echo"]["controls"]:
        tag=a["synthetic_fixture"]
        p0,old,_=paired_case(frame,prev,old_suite,"gold",604,tag)
        p1,new,scope=paired_case(frame,cur,current_suite,"gold",604,tag)
        need(old["fixture_scope"]["name"]==tag and p0.scope.fixture==tag and p1.scope is scope and scope.fixture==tag and
             new==redact_only(old) and tag not in json.dumps(new,ensure_ascii=True) and noeffects(new),
             "six prior leak vectors remove only public echo and preserve internal correlation")
        controls.append({"previous_synthetic_vector":tag,"prior_echo_count":1,"current_echo_count":0,
                         "unchanged_internal_binding":True,"effect_flags_all_false":True})
    stages={}
    for case,t in (("gold",480),("gold",1080),("late_valid_closure",620),("wrong_source_commit",620),
                   ("wrong_outer_clone",620),("wrong_phase",620)):
        _,old,_=paired_case(frame,prev,old_suite,case,t,"fixture_synthetic_external_marker_8")
        fresh,new,q=paired_case(frame,cur,current_suite,case,t,"fixture_synthetic_external_marker_8")
        need(redact_only(old)==new and "fixture_synthetic_external_marker_8" not in json.dumps(new) and noeffects(new),
             "redaction stable for same-window and each refused stage")
        need(fresh.scope is (q if new["rows"] else None),"internal scope object identity remains required")
        stages[case+"/"+str(t)]={"outcome":new["status"],"display_labels":labels(new)}
    need(closure(orig,V1_MAN)==before and closure(peers,P_MAN)==peer_before,"immutable prior author and peer")
    print(json.dumps({
        "schema":"orom.lr118.civic-snapshot-source-display-v1.1-portable/1",
        "status":"CROSS_CIVIC_SOURCE_ONLY_NO_CALLER_LABEL_EXPORT__LIVE_AND_J4_HELD",
        "pins":{"prior_manifest":V1_MAN,"prior_source":V1_SOURCE,"prior_receipt":V1_RESULT,
                "prior_peer_manifest":P_MAN,"prior_peer_receipt":P_RESULT,"candidate_source":V11_SOURCE,
                "unchanged_dependency_commits":{k:cur.PINS[k].commit for k in cur.PINS},
                "stock":cur.STOCK,"stock_tree":cur.TREE,"owner":cur.OWNER},
        "exact_single_deletion":{"bytes_removed":26,"public_field_removed":"fixture_scope.name","schema_name_unchanged":True,
                                 "internal_scope_comparison_unchanged":True,"copy_or_rename_to_any_other_field":False},
        "archives_readonly":True,"archived_author_checks_replayed":sum(frame.COUNTS.values()),
        "retained_independent_stage_and_status_comparisons":len(new_trace),"retained_comparison_families":new_counts,
        "previous_label_vectors":controls,"additional_exact_stage_vectors":stages,"unchanged_stage_enum":sorted(statuses),
        "valid_reference_output":good,"invalid_late_bookend_output":bad,
        "no_current_authority":{"all_effect_flags_false":True,"upstream_common_axis_names":good["common_upstream_axes"],
                                "owner_authorization_supplied_by_schema_or_correlation":False,"current_observation":False,
                                "live_export_native_service_J4_appointments_routes_rights_spend":False}},
        sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))

if __name__=="__main__":
    try:
        main()
    except (ValueError,TypeError,OSError,RuntimeError,AttributeError,KeyError) as exc:
        print("HOLD:",exc,file=sys.stderr)
        raise SystemExit(2)

