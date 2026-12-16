#!/usr/bin/env python3
"""Independent peer: exact 26-byte public caller-label omission and no changes elsewhere."""
import argparse
from dataclasses import replace
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
import sys

CURRENT="69053ce6a20d36d84ac94e81b1f92d98cdbbc41739b2c6e6d32b6970c9e72b9a"
CURRENT_REC="f006e49e2ba174a952b065a3dbbf67a65044e96e907a07f8211ef2e93f70167d"
CURRENT_SRC="c30b93b0c556cb758441362d39769602494e8869efc96f440282e5ee2cfc9513"
PRIOR="4fca386dcf8893538a3704e98b4111c07c17a5bbb6a6822c9ab430a8e3d7725f"
PRIOR_REC="aab61c9052b2588264994bd7b0e26cc0978a70b2b727cc152646c54dd4929fcd"
PEER="0eb17cc63fa49834a274ec5d6dbac245ac37f434215a57378f63df3d94015aa2"
PEER_REC="624fe1977d76509688fc65f1b1517a151543442cea0ea8fa4c015700576d6964"
REMOVED=b'"name":self.scope.fixture,'
STATES=("detached_labels_only","hold_invalid_or_unbound_batch","hold_cross_capture_scope_or_shape_mismatch",
        "hold_site_or_provenance_mismatch","hold_invalid_conflicting_or_changed_source_fixture")
READY="source_ready_reference_only"
OUTSIDE="outside_reference_window"
ROOT_KEYS={"schema","status","only_detached_reference","evidence_label_display_eligible","common_upstream_axes",
           "fixture_scope","rows","effect_flags"}
SCOPE_KEYS={"epoch","frame","day","tick","minute","not_upstream_live_proof"}
ROW_KEYS={"kind","site","village","pinned_public_source","display_class","closure_state",
          "matching_upstream_axes","axes_only_from_detached_envelope"}
FLAGS={"actual_clinic_action","child_enrollment_or_attendance_verified","dispatch_or_payment","j4_ui_changed",
       "live_freshness","may_assign","may_dispatch","may_issue_route","may_move","may_save","may_serve",
       "native_current_observation","personnel_or_presence_verified","service_open_verified","simultaneous_native_capture",
       "staffing_verified"}
CHECKS=[]

def mark(label,ok):
    if not ok:raise ValueError(label)
    CHECKS.append(label)

def h(b):
    return sha256(b).hexdigest()

def read(path):
    if path.is_symlink() or not path.is_file():raise ValueError("expected immutable regular file")
    return path.read_bytes()

def freeze(root,expected,receipt,result):
    raw=read(root/"freeze-manifest.json")
    if h(raw)!=expected:raise ValueError("wrong freeze manifest")
    files=json.loads(raw)["files"]
    sums={k.lstrip("*"):v for v,k in (line.split() for line in read(root/"SHA256SUMS").decode().splitlines())}
    if sums!={k:v["sha256"] for k,v in files.items()}|{"freeze-manifest.json":expected}:raise ValueError("checksum ledger")
    if {p.name for p in root.iterdir()}!=set(files)|{"freeze-manifest.json","SHA256SUMS"}:raise ValueError("sealed inventory")
    for k,v in files.items():
        b=read(root/k)
        if (len(b),h(b))!=(v["bytes"],v["sha256"]):raise ValueError("changed artifact: "+k)
    if files[result]["sha256"]!=receipt:raise ValueError("receipt mismatch")
    return json.loads(read(root/result))

def mod(path,name):
    spec=importlib.util.spec_from_file_location(name,path)
    m=importlib.util.module_from_spec(spec)
    sys.modules[name]=m
    spec.loader.exec_module(m)
    return m

def wire(x):
    return json.dumps(x,ensure_ascii=True,sort_keys=True,separators=(",",":"),allow_nan=False)

def labels(time):
    return [READY if 480<=time<end else OUTSIDE for end in (930,1020,1080)]

def trial(harness,m,suite,tag,minute,kind):
    harness.A=m
    s=replace(harness.scope(minute),fixture=tag)
    # Typed upstream inputs are only the existing pinned synthetic fixtures, never rendered.
    b=harness.nominal(suite,s)
    q=s
    if kind=="scope_clone":
        q=replace(s)
    elif kind=="capture_clone":
        b=(replace(b[0],initial=replace(b[0].initial,scope=replace(s))),*b[1:])
    elif kind=="duplicate_kind":
        b=(b[0],b[0],b[2])
    elif kind=="site_type":
        b=(replace(b[0],site=17),*b[1:])
    elif kind=="wrong_provenance":
        b=(*b[:2],replace(b[2],commit=m.PINS["clinic"].commit))
    elif kind=="swapped_phases":
        b=(*b[:2],replace(b[2],initial=b[2].terminal,terminal=b[2].initial))
    elif kind=="late_source_change":
        b=harness.mutate(b,2,terminal=b[2].terminal.source_capture._replace(closure="posted"))
    elif kind=="same_status_separate_bookends":
        s0,x=harness.school_data(suite._school,q,reports=[])
        s1,s2=suite._school.INITIAL_PHASE,suite._school.TERMINAL_PHASE
        wrap=suite._school.Observation
        b=(harness.sub(q,"school",wrap(s1,s0,harness.wire(x)),wrap(s2,s0,harness.wire(x))),*b[1:])
    outcome=m.arbitrate(suite,q,b); record=outcome.as_record()
    return s,outcome,record

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--author",type=Path,required=True)
    p.add_argument("--shared",type=Path,required=True)
    o=p.parse_args()
    if not sys.flags.isolated or not sys.dont_write_bytecode:raise ValueError("expected -IB or -IOB")
    parent=o.shared/"orom-lr118-civic-snapshot-arbitration"
    peer=o.shared/"orom-lr118-civic-snapshot-arbitration-peer"
    oldrep=freeze(parent,PRIOR,PRIOR_REC,"source-replay.json")
    oldpeer=freeze(peer,PEER,PEER_REC,"independent-civic-result.json")
    currep=freeze(o.author,CURRENT,CURRENT_REC,"source-replay.json")
    oldraw=read(parent/"civic_snapshot.py")
    curraw=read(o.author/"civic_snapshot.py")
    mark("one exact 26-byte deletion, no source effect outside Decision.as_record",
         h(curraw)==CURRENT_SRC and len(REMOVED)==26 and oldraw.count(REMOVED)==1 and
         oldraw.replace(REMOVED,b"",1)==curraw and b"self.scope.fixture" not in curraw)
    f=mod(parent/"replay_civic.py","civic_predecessor_fixture_support")
    old=f.A
    now=mod(o.author/"civic_snapshot.py","reviewed_civic_redaction")
    prev_suite,files,roster,_=f.verified(o.shared)
    suite=now.bind_exact_sources({k:now.SourceFiles(v.commit,v.code,v.manifest,v.peer) for k,v in files.items()},roster)
    mark("all pinned source values, descriptor metadata, axis and decisions schema remain unchanged",
         tuple((k,v.commit,v.code,v.manifest,v.peer,v.site,v.village,v.axes) for k,v in old.PINS.items())==
         tuple((k,v.commit,v.code,v.manifest,v.peer,v.site,v.village,v.axes) for k,v in now.PINS.items()) and
         (now.SCHEMA,now.OWNER,now.STOCK,now.TREE,now.AXES,now.FALSE_FLAGS)==
         (old.SCHEMA,old.OWNER,old.STOCK,old.TREE,old.AXES,old.FALSE_FLAGS))
    known=[x["synthetic_fixture"] for x in oldpeer["audited"]["caller_label_echo"]["controls"]]
    mark("exact six prior synthetic vectors pinned and counted",
         len(known)==len(set(known))==6 and len(currep["previous_label_vectors"])==6
         and sum(oldrep["counts"].values())==6610 and currep["retained_independent_stage_and_status_comparisons"]==1296)
    cases=[("prior_"+str(i),tag,604,"nominal",0) for i,tag in enumerate(known,1)]
    cases += [
     ("short_neutral","fixture_q",480,"nominal",0),
     ("leading_zero_neutral","fixture_000a",929,"nominal",0),
     ("school_closes","fixture_z0",930,"nominal",0),
     ("clinic_closes","fixture_b2",1020,"nominal",0),
     ("all_windows_closed","fixture_taskset_032_a",1080,"nominal",0),
     ("max_length_neutral","fixture_"+"a"*32,1439,"nominal",0),
     ("rotated_fixture_token","fixture_trial_17",799,"nominal",0),
     ("unchanged_status_no_synthetic_roster_rows","fixture_trial_17",799,"same_status_separate_bookends",0),
     ("outer_clone","fixture_batch_c",620,"scope_clone",1),
     ("inner_clone","fixture_batch_d",620,"capture_clone",2),
     ("duplicate_kind","fixture_batch_e",620,"duplicate_kind",1),
     ("wrong_pin","fixture_batch_f",620,"wrong_provenance",3),
     ("wrong_typed_site","fixture_batch_g",620,"site_type",3),
     ("phase_swap","fixture_batch_i",620,"swapped_phases",2),
     ("late_source_state","fixture_batch_j",620,"late_source_change",4),
    ]
    for i,k in enumerate(("fixture_","fixture_"+"a"*33,"fixture_q-1","fixture_É","fixture_ABC","fixture_q ",True)):
        cases.append(("invalid_token_"+str(i+1),k,620,"nominal",1))
    out={}
    for name,tag,t,test,stage in cases:
        old_scope,old_result,r0=trial(f,old,prev_suite,tag,t,test)
        scope,result,r=trial(f,now,suite,tag,t,test)
        expected=STATES[stage]
        x=dict(r0)
        if r0["fixture_scope"] is not None:
            x["fixture_scope"]=dict(r0["fixture_scope"])
            mark("old output caller label exactly once "+name,
                 x["fixture_scope"].pop("name")==tag and wire(r0).count(tag)==1 and old_result.scope is old_scope)
        mark("other serialization is byte-for-byte identical "+name,wire(x)==wire(r))
        mark("complete narrow output whitelist and all 16 operation flags false "+name,
             set(r)==ROOT_KEYS and set(r["effect_flags"])==FLAGS and all(k is False for k in r["effect_flags"].values())
             and r["schema"]=="orom.lr118.civic-snapshot-source-display/1"
             and r["only_detached_reference"] is True and all(set(z)==ROW_KEYS for z in r["rows"]))
        mark("same typed stage and classification "+name,
             r["status"]==expected and [v["display_class"] for v in r["rows"]]==(labels(t) if stage==0 else []))
        if stage==0:
            mark("retains caller object internally, not label or authority in record "+name,
                 result.scope is scope and scope.fixture==tag and r["common_upstream_axes"]==["frame","minute"] and
                 set(r["fixture_scope"])==SCOPE_KEYS and r["fixture_scope"]["not_upstream_live_proof"] is True
                 and r["evidence_label_display_eligible"] is True and tag not in wire(r))
            mark("only fixed public authored sites, not caller location, and clinic closure not invented "+name,
                 len(r["rows"])==3 and all((z["site"],z["village"],z["pinned_public_source"])==
                 (now.PINS[z["kind"]].site,now.PINS[z["kind"]].village,now.PINS[z["kind"]].commit) for z in r["rows"])
                 and r["rows"][1]["closure_state"]=="not_supplied_by_source")
        else:
            mark("blank withheld record with no scope, route, authority or labels "+name,
                 r["fixture_scope"] is None and r["common_upstream_axes"]==[] and
                 r["evidence_label_display_eligible"] is False and result.scope is None and
                 (type(tag) is not str or tag=="fixture_" or tag not in wire(r)))
        out[name]={"stage":r["status"],"class":[x["display_class"] for x in r["rows"]],
                   "reduced_old_equals_new":True,"has_active_rights":False}
    freeze(parent,PRIOR,PRIOR_REC,"source-replay.json")
    freeze(peer,PEER,PEER_REC,"independent-civic-result.json")
    freeze(o.author,CURRENT,CURRENT_REC,"source-replay.json")
    mark("all three closures exact after review",True)
    print(json.dumps(dict(schema="orom.lr118.civic-caller-label-v1.1-independent/1",
        result="DETACHED_DISPLAY_FIELD_REDACTION_CONFIRMED__NO_RUNTIME_OR_TRANSFER_AUTHORITY",
        current=CURRENT,current_source=CURRENT_SRC,current_replay=CURRENT_REC,prior=PRIOR,prior_peer=PEER,
        author_modes_and_controls=[6610,1296],old_label_fixture_vectors=len(known),total_independent_vectors=len(cases),
        independently_named_checks=len(CHECKS),named_checks=CHECKS,exact_omitted_public_field="fixture_scope.name",
        expected_axes=["frame","minute"],stages=out,j4_ui_route_or_game_used=False,
        private_or_real_data_seen_or_emitted=False,grant_or_freshness_proved=False),indent=2,sort_keys=True))
if __name__=="__main__":main()

