#!/usr/bin/env python3
"""Deterministic synthetic LR-125 key custody replay. No world or profile reads."""
from collections import Counter,deque
from dataclasses import replace
from hashlib import sha256
from itertools import product
import json
from pathlib import Path
import runpy
import sys

ACTIONS=[]
COUNTS=Counter()
TRACE=[]
OWNER="9108b5c0b56a49be9161e50a3b7c43d59baf3a71"
OWNER_BLOB="269a52aa96b71bce4f921a20123344a445683d71"

def ok(v,tag,cat="direct"):
    if not v:raise ValueError(tag)
    COUNTS[cat]+=1
    ACTIONS.append([cat,tag])

def main():
    if not sys.flags.isolated or not sys.dont_write_bytecode:raise SystemExit("requires -IB or -IOB")
    m=runpy.run_path(str(Path(__file__).resolve().parent/"key_custody.py"),run_name="toy_keys")
    def this(name):return m[name]
    p=this("FIXTURE_POLICY"); s0=this("initial")(p)
    aa,ab,ac,guest=p.actor_ids
    va,vb,vc=[r.vehicle_id for r in p.registrations]
    ka,kb,kc=[r.key_id for r in p.registrations]
    def request(s,actor=aa,vehicle=va,key=ka,action="take_out",**override):
        fields=dict(expected_state=s,expected_world_id=s.world_id,expected_epoch=s.epoch,expected_revision=s.revision,
                    actor_id=actor,vehicle_id=vehicle,key_id=key,action=action)
        return this("Intent")(**(fields|override))
    def statecheck(s,policy=p,cat="invariants"):
        tables=this("inspect")(policy,s)
        ok(tables is not None,"valid immutable candidate",cat)
        r,a,k,v=tables
        ok(len(k)==len(r)==len(v) and len(set(x.vehicle_id for x in k.values()))==len(k)
           and all((x.custodian_id,x.key_id)==(r[x.vehicle_id].owner_id,r[x.vehicle_id].key_id) for x in k.values()),
           "exact one key per vehicle and unchanged owner custody",cat)
        ok(all(sum(x.slot=="hand" and x.custodian_id==y.actor_id for x in k.values())<=1 for y in a.values()),
           "no permanent or duplicate held possession",cat)
        ok(all(z.occupant_id is None or a[z.occupant_id].seated_vehicle==z.vehicle_id for z in v.values()),
           "two-sided seated state",cat)
        return tables
    def deny(s,req,reason,policy=p,cat="refusal"):
        o=this("project")(policy,s,req)
        ok(o.status=="hold" and o.reason==reason and o.state is s and o.cues==()
           and this("display_cues")(policy,o)==() and o.detached_only is True,reason,cat)
        return o
    def run(s,verbs,policy=p,cat="transitions"):
        r=tuple(request(s,*v) for v in verbs)
        o=this("project")(policy,s,r)
        ok(o.status=="candidate" and o.reason=="fictional_state_projection_only" and o.state.revision==s.revision+1 and o.detached_only,
           "one new inert candidate: "+",".join(v[3] for v in verbs),cat)
        statecheck(o.state,policy)
        for c in o.cues:
            ok(c.presentation_only is True and c.revision==o.state.revision and c.epoch==s.epoch,
               "current revision in only a typed presentation cue",cat)
        ok(this("display_cues")(policy,o)==o.cues,"separate typed presentation view",cat)
        return o
    def step(s,cmd,actor=aa,vehicle=va,key=ka):
        return run(s,[(actor,vehicle,key,cmd)]).state
    def read(s,version=2,active=None,policy=p, cat="save"):
        snap=this("checkpoint")(policy,s,version)
        ok(snap is not None and type(snap.content) is bytes,"canonical snapshot bytes",cat)
        o=this("readback")(policy,snap.content,snap.expectation,active)
        ok(o.status=="read_only" and o.source_version==version and o.candidate==s and
           o.installation_authorized is False,"synthetic checkpoint round-trip equality; never installed",cat)
        check=this("checkpoint")(policy,o.candidate,version)
        ok(check.content==snap.content and check.expectation==snap.expectation,"byte-identical canonical round trip",cat)
        return snap,o
    def wire_fence(s,raw,revision=None,minimum=None):
        return this("CheckpointExpectation")(s.world_id,s.epoch,s.revision if revision is None else revision,
            s.revision if minimum is None else minimum,sha256(raw).hexdigest())
    def changed_wire(p0,change):
        x=json.loads(p0.content)
        change(x)
        return json.dumps(x,ensure_ascii=True,sort_keys=True,separators=(",",":"),allow_nan=False).encode("ascii")
    def saved_hold(raw,fence,reason,active=None,policy=p):
        o=this("readback")(policy,raw,fence,active)
        ok(o.status=="hold" and o.reason==reason and o.candidate is None and not o.installation_authorized,
           "sealed snapshot held "+reason,"save_negative")
    def view(s):
        _,a,k,v=statecheck(s)
        return a[aa],k[ka],v[va]

    statecheck(s0)
    ok(all(k.slot=="pocket" for k in s0.keys) and all(v.locked for v in s0.vehicles),"stable fictional initial holding","fixture")
    ok(all(val is False for val in this("_effects")().values()),"all forbidden external effects remain false","fixture")
    ok(p.actor_ids==(aa,ab,ac,guest) and (va,vb,vc)==("lr125:vehicle:bogiston_01","lr125:vehicle:bogiston_02","lr125:vehicle:chashmasor_01"),
       "opaque agreed Fleet vehicle fixtures only","fixture")
    for policy in (replace(p,registrations=(p.registrations[0],)*3),
                   replace(p,registrations=(p.registrations[0],replace(p.registrations[1],key_id=ka),p.registrations[2])),
                   replace(p,registrations=(p.registrations[0],replace(p.registrations[1],owner_id="lr125:actor:unregistered"),p.registrations[2])),
                   replace(p,actor_ids=p.actor_ids+(aa,)),replace(p,epoch=True),replace(p,registrations=list(p.registrations))):
        ok(this("initial")(policy) is None,"duplicate/malformed registry produces no inventory","invalid_world")
    for s in (
       replace(s0,keys=(s0.keys[0],s0.keys[0],s0.keys[2])),replace(s0,keys=s0.keys[1:]),
       replace(s0,keys=(replace(s0.keys[0],custodian_id=ab),*s0.keys[1:])),
       replace(s0,keys=(replace(s0.keys[0],vehicle_id=vb),*s0.keys[1:])),
       replace(s0,keys=(replace(s0.keys[0],slot="lost"),*s0.keys[1:])),
       replace(s0,vehicles=(replace(s0.vehicles[0],locked=0),*s0.vehicles[1:])),
       replace(s0,vehicles=(replace(s0.vehicles[0],locked=False,occupant_id=aa),*s0.vehicles[1:])),
       replace(s0,vehicles=(replace(s0.vehicles[0],locked=False,session_started=True),*s0.vehicles[1:])),
       replace(s0,actors=(replace(s0.actors[0],asleep=True,seated_vehicle=va),*s0.actors[1:])),
       replace(s0,actors=(replace(s0.actors[0],seated_vehicle=va),*s0.actors[1:])),
       replace(s0,revision=True),replace(s0,epoch=p.epoch+1)):
        result=this("project")(p,s,(request(s),))
        ok(result.status=="hold" and result.state is None and result.cues==() and this("checkpoint")(p,s) is None,
           "ambiguous/corrupt state fails before custody projection","invalid_world")

    for verb in sorted(this("TRANSFER_ACTIONS")):
        deny(s0,(request(s0,guest,va,ka,verb),),"transfer_or_duplication_not_authorized")
        deny(s0,(request(s0,aa,va,ka,verb),),"transfer_or_duplication_not_authorized")
    for invalid in (None,[],(),(replace(request(s0),expected_revision=True),),(replace(request(s0),expected_epoch=1.0),),
                    (replace(request(s0),actor_id=0),),(replace(request(s0),key_id="lr125:key:*"),),
                    (replace(request(s0),vehicle_id="lr125:vehicle:Bogiston_01"),),(replace(request(s0),action="remote_open"),),
                    tuple(request(s0) for _ in range(17))):
        deny(s0,invalid,"invalid_typed_intent_batch")
    for r in (request(s0,expected_revision=1),request(s0,expected_world_id="lr125:world:another_toy"),
              request(s0,expected_epoch=2),request(s0,expected_state=replace(s0))):
        deny(s0,(r,),"stale_or_foreign_current_cut")
    for a,v,k in product(p.actor_ids,(va,vb,vc),(ka,kb,kc)):
        q=request(s0,a,v,k)
        official=next(r for r in p.registrations if r.vehicle_id==v)
        if official.key_id!=k:
            deny(s0,(q,),"wrong_or_unregistered_key_for_vehicle",cat="matching_matrix")
        elif official.owner_id!=a:
            deny(s0,(q,),"actor_not_registered_owner_and_custodian",cat="matching_matrix")
        else:
            rr=this("project")(p,s0,(q,))
            ok(rr.status=="candidate" and rr.cues[0].key_id==k,"only exact key and owner authorize own toy possession","matching_matrix")
    for actor,vehicle,key in ((aa,vb,ka),(guest,va,ka),(ab,va,kb),(aa,va,"lr125:key:pretend_master")):
        for verb in ("lock","unlock","start"):
            reason="actor_not_registered_owner_and_custodian" if actor==guest else "wrong_or_unregistered_key_for_vehicle"
            deny(s0,(request(s0,actor,vehicle,key,verb),),reason,cat="matching_matrix")
    one=request(s0);two=request(s0,ab,vb,kb)
    for pair in ((one,one),(one,request(s0,guest,va,ka)),(request(s0,guest,va,ka),one),(one,request(s0,aa,vb,kb))):
        deny(s0,pair,"competing_or_duplicate_intents",cat="race")
    together=this("project")(p,s0,(one,two))
    reversed_=this("project")(p,s0,(two,one))
    ok(together==reversed_ and together.status=="candidate" and together.state.revision==1 and len(together.cues)==2,
       "permutation-independent two disjoint owners; one atomic revision","race")
    deny(together.state,(one,),"stale_or_foreign_current_cut",cat="race")
    deny(s0,(one,request(s0,ab,vb,kb,"enter")),"entry_requires_unlocked_empty_matching_fixture",cat="race")
    ok(all(x.slot=="pocket" for x in s0.keys),"later failure rolls back earlier projected hand and cue","race")
    solo_hand=this("project")(p,s0,(one,))
    stale_sleep=request(s0,action="sleep")
    solo_sleep=this("project")(p,s0,(stale_sleep,))
    ok(solo_hand.status==solo_sleep.status=="candidate" and solo_hand.state!=solo_sleep.state and
       solo_hand.state.revision==solo_sleep.state.revision,
       "competing proposals on separate hypothetical current cuts do not implement a host commit","race")
    deny(solo_hand.state,(stale_sleep,),"stale_or_foreign_current_cut",cat="race")
    deny(solo_sleep.state,(one,),"stale_or_foreign_current_cut",cat="race")
    upper=replace(s0,revision=this("MAX_REVISION"))
    deny(upper,(request(upper),),"fixture_revision_capacity",cat="race")
    class ForeignStatus:
        def __eq__(self,other):raise RuntimeError("nonfixture status callback")
    ok(this("display_cues")(p,replace(together,status=ForeignStatus()))==(),
       "nonfixture status cannot run a callback or yield a cue","cue")
    for bad_cue in (replace(together.cues[0],presentation_only=False),replace(together.cues[0],vehicle_id=vc),
                    replace(together.cues[0],revision=2),replace(together.cues[0],hand_state="start"),
                    {"action":"start"}):
        ok(this("display_cues")(p,replace(together,cues=(bad_cue,)))==(),"no malformed or command-shaped hand cue","cue")
    ok(this("display_cues")(p,replace(together,cues=together.cues+together.cues))==(),"no duplicate actor presentation cue","cue")

    deny(s0,(request(s0,action="unlock"),),"outside_matching_key_in_hand_required")
    deny(s0,(request(s0,action="start"),),"not_current_matching_fixture_occupant")
    deny(s0,(request(s0,action="enter"),),"entry_requires_unlocked_empty_matching_fixture")
    pocket,dec=read(s0,1); ok(dec.candidate is not s0,"legacy readback is new cut, not object authentication","save")
    hand=step(s0,"take_out"); sh,dh=read(hand)
    ok(view(dh.candidate)[1].slot=="hand" and this("checkpoint")(p,hand,1) is None,
       "v2 preserves transient hand, legacy writer never silently drops it","save")
    sleep=step(hand,"sleep")
    ok(view(sleep)[0].asleep and view(sleep)[1].slot=="pocket","sleep atomically pockets retained key","transition")
    sl,ro=read(sleep,1)
    deny(ro.candidate,(request(ro.candidate,action="take_out"),),"owner_asleep")
    awake=step(ro.candidate,"wake")
    ok(not view(awake)[0].asleep and view(awake)[1].slot=="pocket","wake after legacy reload keeps custody","transition")
    uh=step(awake,"take_out")
    unlocked=step(uh,"unlock")
    entered=step(unlocked,"enter")
    ok(view(entered)[0].seated_vehicle==va and view(entered)[1].slot=="pocket" and view(entered)[2].occupant_id==aa,
       "entry binds both records and pockets presentation","transition")
    deny(entered,(request(entered,action="sleep"),),"sleep_requires_awake_unseated_owner")
    deny(entered,(request(entered,action="start"),),"matching_hand_key_and_unstarted_fixture_required")
    vhand=step(entered,"take_out")
    deny(vhand,(request(vhand,action="lock"),),"outside_matching_key_in_hand_required")
    started_input=read(vhand)[1].candidate
    start_req=request(vhand,action="start")
    deny(started_input,(start_req,),"stale_or_foreign_current_cut",cat="race")
    ok(view(started_input)[0].seated_vehicle==va and view(started_input)[1].slot=="hand",
       "v2 readback keeps seated custody and visible hand together","save")
    started=step(started_input,"start")
    ok(view(started)[2].session_started and view(started)[1].slot=="pocket","start is only an inert session marker","transition")
    deny(started,(start_req,),"stale_or_foreign_current_cut",cat="race")
    ss,loaded=read(started)
    deny(loaded.candidate,(request(started,action="exit"),),"stale_or_foreign_current_cut",cat="race")
    equality=this("readback")(p,ss.content,ss.expectation,started)
    ok(equality.reason=="equal_to_active_fixture_no_replacement" and equality.candidate is started,
       "equal same-revision checkpoint cannot reinstall or re-emit anything","save")
    ended=step(loaded.candidate,"end_session")
    ok(not view(ended)[2].session_started and view(ended)[2].occupant_id==aa,"inert active marker ends without seat change","transition")
    other=step(started,"exit")
    ok(not view(other)[2].session_started and view(other)[2].occupant_id is None and view(other)[0].seated_vehicle is None,
       "exit ends fixture marker without removing key","transition")
    locked=step(step(other,"take_out"),"lock")
    final=step(locked,"pocket")
    ok(view(final)[2].locked and view(final)[1].slot=="pocket","cycle returns key to its original actor","transition")
    saved_hold(pocket.content,pocket.expectation,"stale_checkpoint_revision",active=final)
    saved_hold(pocket.content,replace(pocket.expectation,minimum_revision=1),"stale_checkpoint_revision")
    saved_hold(ss.content,replace(ss.expectation,expected_revision=ss.expectation.expected_revision+1),"checkpoint_revision_mismatch")
    saved_hold(sh.content,ss.expectation,"checkpoint_content_mismatch")
    saved_hold(ss.content,replace(ss.expectation,epoch=5),"unproved_fixture_checkpoint_fence")
    saved_hold(ss.content,replace(ss.expectation,expected_content_sha256="X"*64),"unproved_fixture_checkpoint_fence")
    saved_hold(b"X"*98305,ss.expectation,"invalid_snapshot_bytes")
    changed=changed_wire(sh,lambda x:x["keys"][0].update(slot="pocket"))
    saved_hold(changed,wire_fence(hand,changed),"same_revision_conflicting_checkpoint",active=hand)
    ahead=this("readback")(p,ss.content,ss.expectation,hand)
    ok(ahead.status=="read_only" and ahead.candidate==started and ahead.installation_authorized is False,
       "newer pinned synthetic snapshot is not applied to the supplied active state","save")
    for change in (
        lambda x:x.update(version=True),lambda x:x.update(version=3),lambda x:x.update(epoch=True),
        lambda x:x.update(world_id="lr125:world:different_toy"),lambda x:x.update(registry_fixture_sha256="0"*64),
        lambda x:x.update(profile="not_a_toy_field"),lambda x:x["keys"].append(x["keys"][0]),
        lambda x:x["keys"][0].update(custodian_id=ab),lambda x:x["keys"][0].update(key_id=kb),
        lambda x:x["keys"][0].update(vehicle_id=vb),lambda x:x["keys"][0].update(slot="hidden_elsewhere"),
        lambda x:x["vehicles"][0].update(locked=True),lambda x:x["vehicles"][0].update(occupant_id=ab),
        lambda x:x["actors"][0].update(seated_vehicle=None),lambda x:x["vehicles"][0].update(plate="fixture_not_an_auth_factor"),
        lambda x:x["actors"][0].update(asleep="true"),lambda x:x["vehicles"].reverse()):
        raw=changed_wire(ss,change)
        saved_hold(raw,wire_fence(started,raw),"invalid_snapshot_structure_or_provenance")
    for raw in (ss.content+b"\n",ss.content.replace(b'"revision":', b'"revision":0,"revision":',1),
                b'{"revision":NaN}',b"\xff",b"["*1500+b"]"*1500,ss.content.replace(b'"locked":false',b'"locked":0',1)):
        saved_hold(raw,wire_fence(started,raw),"invalid_snapshot_structure_or_provenance")
    wrong_p=replace(p,world_id="lr125:world:second_toy")
    wrong_fence=replace(ss.expectation,world_id=wrong_p.world_id)
    saved_hold(ss.content,wrong_fence,"invalid_snapshot_structure_or_provenance",policy=wrong_p)

    # An additional purely invented fixture gives the same owner two cars;
    # ownership is still key-specific and the one visible-hand rule holds.
    second_owner_policy=replace(p,registrations=(p.registrations[0],replace(p.registrations[1],owner_id=aa),p.registrations[2]))
    both=this("initial")(second_owner_policy)
    b1=run(both,[(aa,va,ka,"take_out")],second_owner_policy).state
    deny(b1,(request(b1,aa,vb,kb,"take_out"),),"hand_busy_or_other_vehicle_context",second_owner_policy)
    deny(b1,(request(b1,aa,vb,ka,"unlock"),),"wrong_or_unregistered_key_for_vehicle",second_owner_policy)
    b2=run(b1,[(aa,vb,kb,"sleep")],second_owner_policy).state
    ok(all(k.slot=="pocket" for k in b2.keys) and b2.actors[0].asleep,"sleep pockets the actual other owned hand key too","multi_key")
    read(b2,policy=second_owner_policy)

    # Bounded reachable semantic closure of the fixed first owner/vehicle.
    # Revision is deliberately omitted from deduplication, not from validation.
    visited=set(); todo=deque([s0]); total_edges=0; successful=0
    while todo:
        s=todo.popleft()
        shape=(s.actors[0].asleep,s.actors[0].seated_vehicle is not None,s.keys[0].slot,
               s.vehicles[0].locked,s.vehicles[0].session_started)
        if shape in visited:continue
        visited.add(shape)
        ok(len(visited)<=48,"bounded model semantic graph","graph")
        for action in sorted(this("ACTIONS")):
            q=request(s,action=action); out=this("project")(p,s,(q,))
            total_edges+=1
            if out.status=="candidate":
                successful+=1
                statecheck(out.state,p,"graph")
                ok(out.state.revision==s.revision+1 and
                   tuple((k.key_id,k.vehicle_id,k.custodian_id) for k in out.state.keys)==
                   tuple((k.key_id,k.vehicle_id,k.custodian_id) for k in s.keys),
                   "all reachable transitions conserve key and increment one revision","graph")
                read(out.state,cat="graph")
                todo.append(out.state)
            else:
                ok(out.state is s and not out.cues,"reachable blocked action unchanged","graph")
    ok(len(visited)>8 and total_edges==len(visited)*len(this("ACTIONS")),"reachable model state coverage","graph")
    # Distinct synthetic day boundaries are test bookkeeping, not an in-game
    # clock or claim about the village simulation.
    simulated=s0
    for cycle in range(1,8):
        for command in ("take_out","unlock","enter","take_out","start","exit","take_out","lock","sleep"):
            simulated=step(simulated,command)
        _,g0=read(simulated,version=1 if cycle%2 else 2)
        simulated=step(g0.candidate,"wake")
        ax,kx,vx=view(simulated)
        ok(not ax.asleep and kx.slot=="pocket" and vx.locked and kx.custodian_id==aa,
           "cycle ends with same owner's sole pocket key","routine_cycles")
        TRACE.append([cycle,simulated.revision])
    receipt={"schema":"orom.lr125.fictional-key-custody-offline-replay/1",
       "classification":"DETACHED_FICTIONAL_KEY_CUSTODY__INDEPENDENT_NATIVE_AND_INTEGRATION_HOLD",
       "owner_commit":OWNER,"owner_ledger_blob":OWNER_BLOB,"fixture_vehicle_id_grammar":"lr125:vehicle:<opaque lower-case slug>",
       "named_checks":sum(COUNTS.values()),"checks_by_family":dict(sorted(COUNTS.items())),
       "graph_semantic_states":len(visited),"graph_edges":total_edges,"graph_candidate_edges":successful,
       "routine_cycle_revision_trace":TRACE,"traces_sha256":sha256(json.dumps(ACTIONS,separators=(",",":")).encode()).hexdigest(),
       "effects":this("_effects")(),"entry_or_start_real_world":False,
       "pure_snapshot_only":True,"compatibility_versions":[1,2],"independent_review_pending":True}
    print(json.dumps(receipt,sort_keys=True,indent=2))
if __name__=="__main__":
    main()

