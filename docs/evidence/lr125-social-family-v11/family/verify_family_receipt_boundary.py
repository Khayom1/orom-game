#!/usr/bin/env python3
"""Narrow author replay of the two exact v1 peer findings, plus positive custody controls."""
from collections import Counter
from copy import copy,deepcopy
from hashlib import sha256
from pathlib import Path
from types import MappingProxyType,ModuleType
import json
import sys

ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT))
import family_routine as F

OLD=ROOT.parent/"orom-lr125-family-routine"
PEER=ROOT.parent/"orom-lr125-family-routine-continue-peer"
PINS={
    (OLD,"freeze-manifest.json"):"a262af9fc6c8bc7d3318b50985b5a51931c7e8acc017dc91164bf2ebed9f21d6",
    (OLD,"source-replay.json"):"41c095e2f7b213622772d57aee366f763dcb3699e5bee5c02c3418b52eed80e4",
    (OLD,"family_routine.py"):"58c90c330d65db3d5e159168b4b837b8ba44ad17bdec1a70c0040d8bcc4cc7ff",
    (PEER,"freeze-manifest.json"):"12b46b6a5270cefb6e52df0c2198db3f05db33a84845310891da5b23276f2fa9",
    (PEER,"independent-replay.json"):"355eaee7cd76afea5caae118b0a68b70527577fde7fca33ac9f579b4c0ea3266",
    (PEER,"review_family_routine.py"):"128c4c3caa40d0536a8e00791cb4b101a027e9387827f050de512b85b0e11bc4",
    (ROOT,"family_routine.py"):"0261dc4079333e162d3681abef331008f81a8f282227f1617e67b86b21f76d44",
    (ROOT,"exact-family-catalog.json"):"3901ef339f179e914e72f6f81d42609e56a20b1852578959a74a9f9595b91d00",
}
C=Counter()
SCENES={}
NOOP="unbound_or_replaced_synthetic_completion"
OK="hypothetical_ledger_projection_only"
PROOF="explicit_fixture_completion_only"


def ck(k,p):
    if not p:
        raise RuntimeError(k)
    C[k]+=1


def pinned(root,n):
    p=root/n
    ck("exact_files_direct_paths_without_symlinks",p.is_file() and p.resolve()==p)
    b=p.read_bytes()
    ck("exact_source_and_peer_preimages",sha256(b).hexdigest()==PINS[root,n])
    return b


def module(name,b):
    m=ModuleType(name)
    sys.modules[name]=m
    exec(compile(b,"<exact "+name+">","exec"),m.__dict__)
    return m


def raises(k,t,call):
    try:
        call()
    except t:
        ck(k,True)
    else:
        ck(k,False)


def scene(M,h,n=465,weather=True):
    stamp=M.Stamp(M.STOCK,M.ROSTER,M.SCOPE,h.family,h.site,h.home,31,0,n,71)
    assertless=lambda a,i: M.Adult(stamp,a.identity,a.age,a.stock_role,h.home,"common",h.common[i],
        "fixture_verified","clear_or_same","available",81-i if n<=510 else 5,30,600)
    people=tuple(assertless(a,i) for i,a in enumerate(h.adults))
    w=M.Weather(0,200,100,"dry",False) if weather else None
    slots=M.UseSlots("fixture_available","fixture_available","fixture_available")
    return M.Frame(stamp,people,w,slots,(),())


def branch(M,h,k):
    f=scene(M,h,n=465 if k in ("meal","cook") else 578)
    if k=="rest":
        return f._replace(adults=(f.adults[0]._replace(fatigue=87),f.adults[1]))
    if k in ("paper_child_check_in","paper_elder_help"):
        r=next(p for p in h.paper if p.role==("paper_child" if k=="paper_child_check_in" else "paper_elder"))
        demand=M.PaperCare(f.stamp,r.identity,h.home,r.role,"same_home_common_fixture",h.home+"_common_room_fixture",
                           "check_in_requested")
        return f._replace(demands=(demand,))
    return f


def check_action(M,result,state=OK,action=None):
    ck("all_returned_world_effects_stay_false",result.world_status==M.HOLD and result.effect_flags==())
    ck("exact_terminal_state",result.state==state)
    if state!=OK:
        ck("all_refused_captures_blank_ledger_and_completions",result.ledger is None and result.virtual_completions==())
    else:
        ck("only_requested_fixture_completion_in_result",result.ledger is not None and result.virtual_completions==action)
    return result


def exact_review():
    for key in PINS:
        pinned(*key)
    p=json.loads((PEER/"independent-replay.json").read_bytes())
    m=json.loads((OLD/"freeze-manifest.json").read_bytes())
    ck("exact_original_capture_and_catalog_finding_receipt",p["total"]==25026 and p["author"]==PINS[OLD,"freeze-manifest.json"]
       and p["source"]==PINS[OLD,"family_routine.py"] and p["catalog"]==F.CATALOG_SHA and
       len(p["evidence"]["actual_completion_binding_hold"])==5 and len(p["evidence"]["actual_catalog_custody_hold"])==3)
    old=module("family_routine_pinned_v1",(OLD/"family_routine.py").read_bytes())
    w=(ROOT/"exact-family-catalog.json").read_bytes()
    ck("exact_source_catalog_and_original_scope_unmodified",m["files"]["exact-family-catalog.json"]["sha256"]==F.CATALOG_SHA and
        (OLD/"exact-family-catalog.json").read_bytes()==w and
        (OLD/"derive_source_catalog.py").read_bytes()==(ROOT/"derive_source_catalog.py").read_bytes() and
        (F.STOCK,F.ROSTER,F.SCOPE,F.FAMILY_TIME,F.MEAL_WINDOWS,F.CLEAN_WINDOWS,F.GARDEN_WINDOWS,F.WORK_WINDOWS)==
        (old.STOCK,old.ROSTER,old.SCOPE,old.FAMILY_TIME,old.MEAL_WINDOWS,old.CLEAN_WINDOWS,old.GARDEN_WINDOWS,old.WORK_WINDOWS))
    return old,w


def run_actions(old,w):
    oc=old.sealed_catalog(w)
    nc=F.sealed_catalog(w)
    for k in F.DOMESTIC:
        hc=(next(h.family for h in nc.houses.values() if any(d.role=="paper_elder" for d in h.paper))
            if k=="paper_elder_help" else next(h.family for h in nc.houses.values() if any(d.role=="paper_child" for d in h.paper))
            if k=="paper_child_check_in" else "bog_family_02")
        oh=oc.houses[hc]
        h=nc.houses[hc]
        f0=branch(old,oh,k)
        b0=old.new_ledger(oc,hc,31,0,3,1,4)
        o=next(v for v in old.choose(oc,b0,f0,f0).slots if v.decision==k)
        ack0=old.Completion(f0.stamp,*o,PROOF)
        replace_o=f0._replace(weather=None)
        check_action(old,old.settle(oc,b0,f0,replace_o,(ack0,)),"capture_changed_or_unpaired")
        b_old=check_action(old,old.settle(oc,b0,f0,f0,(ack0,)),action=((o.actor,k),)).ledger
        ck("literal_prior_both_capture_replacement_reproduced",check_action(old,old.settle(oc,b0,replace_o,replace_o,(ack0,)),
           action=((o.actor,k),)).ledger==b_old)
        ck("literal_prior_replaced_base_reproduced",check_action(old,old.settle(oc,b0._replace(raw=b0.raw+1),f0,f0,(ack0,)),
           action=((o.actor,k),)).ledger.raw==b_old.raw+1)
        f=branch(F,h,k)
        b=F.new_ledger(nc,hc,31,0,3,1,4)
        v=next(v for v in F.choose(nc,b,f,f).slots if v.decision==k)
        ack=F.fixture_completion(nc,b,f,f,v)
        ck("valid_typed_action_bound_only_to_explicit_report",type(ack) is F.Completion and ack.stamp is f.stamp and ack.binding is not None)
        r0=check_action(F,F.settle(nc,b,f,f,(ack,)),action=((v.actor,k),))
        ck("positive_arithmetic_identical_to_prior_release",tuple(r0.ledger)==tuple(b_old) and b.raw==3 and b.prepared==1 and b.dirty==4)
        read2=F.Frame(*f)
        ck("same_value_different_capture_object",read2==f and read2 is not f and read2.stamp is f.stamp)
        changed=f._replace(weather=None)
        check_action(F,F.settle(nc,b,f,changed,(ack,)),"capture_changed_or_unpaired")
        for i,e in ((changed,changed),(f,read2),(read2,f),(read2,read2)):
            ck("paired_replacement_still_same_domestic_policy",F.choose(nc,b,i,e).reasons=="two_adult_proposal_only")
            check_action(F,F.settle(nc,b,i,e,(ack,)),NOOP)
        for alt in (b._replace(raw=b.raw+1),F.Ledger(*b)):
            ck("alternative_ledger_is_valid_but_not_same_instance",
               alt is not b and F.choose(nc,alt,f,f).reasons=="two_adult_proposal_only")
            check_action(F,F.settle(nc,alt,f,f,(ack,)),NOOP)
        check_action(F,F.settle(F.sealed_catalog(w),b,f,f,(ack,)),NOOP)
        check_action(F,F.settle(nc,b,f,f,(F.Completion(f.stamp,*v,PROOF),)),NOOP)
        check_action(F,F.settle(nc,b,f,f,(ack._replace(binding=None),)),NOOP)
        check_action(F,F.settle(nc,b,f,f,(ack._replace(binding=object()),)),NOOP)
        check_action(F,F.settle(nc,r0.ledger,f,f,(ack,)),"stale_epoch_spent_slice_or_unobserved_day_gap")
        check_action(F,F.settle(nc,b,f,f,(ack,ack)),"invalid_synthetic_confirmation")
        ck("no_binding_from_non_domestic_or_alternate_capture",F.fixture_completion(nc,b,f,changed,v) is None and
           F.fixture_completion(nc,b,f,f,v._replace(decision="order_staff")) is None)
        for i,e,base in ((f,read2,b),(changed,changed,b),(f,f,b._replace(raw=b.raw+1))):
            fresh=F.fixture_completion(nc,base,i,e,v)
            ck("fitting_new_capture_can_issue_distinct_fixture_observation",fresh is not None and fresh.binding is not ack.binding)
            got=check_action(F,F.settle(nc,base,i,e,(fresh,)),action=((v.actor,k),))
            ck("new_positive_paired_effect_is_only_known_toy_arithmetic",got.ledger.raw==r0.ledger.raw+(base.raw-b.raw) and
               (got.ledger.prepared,got.ledger.dirty,got.ledger.loads)==(r0.ledger.prepared,r0.ledger.dirty,r0.ledger.loads))
        ck("deterministic_same_pure_input_not_global_replay_security",F.settle(nc,b,f,f,(ack,))==r0)
        SCENES[k]={"old_capture_and_base_transplant":"projected","new_capture_and_base_transplant":"blank hold",
                   "same_source_scope_and_arithmetic":True,"active_world":False}
    h=nc.houses["bog_family_02"]; f=branch(F,h,"meal"); b=F.new_ledger(nc,h.family,31,0,3,1,4)
    vv=F.choose(nc,b,f,f).slots
    a,bb=tuple(F.fixture_completion(nc,b,f,f,z) for z in vv)
    check_action(F,F.settle(nc,b,f,f,(a,bb)),action=tuple((r.actor,r.decision) for r in vv))
    check_action(F,F.settle(nc,b,f,f,(a,bb._replace(binding=a.binding))),NOOP)
    raises("ordinary_completion_rebinding_refused",AttributeError,lambda: setattr(a.binding,"base",b._replace(raw=4)))
    raises("ordinary_completion_binding_reinitialization_refused",TypeError,
           lambda:a.binding.__init__(object(),nc,b,f,f,vv[0]))


def catalog_paths(old,w):
    oc=old.sealed_catalog(w); c=F.sealed_catalog(w)
    ck("alternate_exact_byte_construction_only_claims_same_catalog",F.Catalog(w).houses==c.houses and len(c.houses)==9 and
       len({a.identity for h in c.houses.values() for a in h.adults})==18 and copy(c) is c and deepcopy(c) is c)
    for bad in (b"{}",w+b" ",bytearray(w),c.houses,("old seal",c.houses)):
        raises("invalid_catalog_constructor_input_refused",ValueError,lambda:F.Catalog(bad))
    raises("ordinary_houses_assignment_refused",AttributeError,lambda:setattr(c,"houses",dict(c.houses)))
    raises("ordinary_houses_deletion_refused",AttributeError,lambda:delattr(c,"houses"))
    raises("ordinary_catalog_reinitialization_refused",TypeError,lambda:c.__init__(w))
    for kind in ("paper_child","paper_elder","foreign_existing_adult"):
        if kind.startswith("paper"):
            h=next(h for h in oc.houses.values() if any(x.role==kind for x in h.paper))
            p=next(x for x in h.paper if x.role==kind)
            repl=old.AdultRow(p.identity,p.age,"invented_fixture_label","none","none",h.adults[0].bed,h.adults[0].slot)
        else:
            h,foreign=tuple(oc.houses.values())[:2]
            repl=foreign.adults[0]._replace(bed=h.adults[0].bed,slot=h.adults[0].slot)
        fh=h._replace(adults=(repl,h.adults[1]))
        alt=oc._replace(houses=MappingProxyType(dict(oc.houses,**{h.family:fh})))
        o=scene(old,fh); m=old.new_ledger(alt,h.family,31,0,3,1,4)
        slot=old.choose(alt,m,o,o).slots[0]
        ck("original_replace_catalog_custody_gap_reproduced",old._catalog(alt) and slot.actor==repl.identity and slot.decision=="meal")
        check_action(old,old.settle(alt,m,o,o,(old.Completion(o.stamp,*slot,PROOF),)),action=((slot.actor,"meal"),))
        raises("public_namedtuple_catalog_replace_api_no_longer_available",AttributeError,
               lambda:c._replace(houses=alt.houses))
        made=F.House(*fh)
        z=scene(F,made)
        b=F.new_ledger(c,h.family,31,0,3,1,4)
        ck("canonical_catalog_refuses_replaced_actor_when_frame_is_rebuilt",
           F.choose(c,b,z,z).reasons=="malformed_ownership_or_detached_snapshot")
        check_action(F,F.settle(c,b,z,z,()),"malformed_ownership_or_detached_snapshot")
        ck("proof_cannot_be_minted_from_wrong_family_actor",F.fixture_completion(c,b,z,z,F.Ref(*slot)) is None)
        for invalid in (alt,alt.houses,object.__new__(F.Catalog),object()):
            ck("catalog_validation_fails_closed_before_house_lookup",F.choose(invalid,b,z,z).reasons=="unbound_fictional_household")
            check_action(F,F.settle(invalid,b,z,z,()),"unbound_fictional_household")
            raises("cannot_create_base_ledger_from_unissued_or_copied_v1_view",ValueError,
                   lambda:F.new_ledger(invalid,h.family,31,0,3,1,4))
        SCENES[kind+"_catalog"]={"alternate_v1_adult_admission":"toy meal","exact_v1_1_admission":"blank hold","actual_world":False}


def main():
    old,w=exact_review()
    run_actions(old,w)
    catalog_paths(old,w)
    print(json.dumps({"schema":"orom.lr125.family-routine-receipt-boundary-author-replay/1",
      "status":"DETACHED_FIXTURE_CUSTODY_CORRECTED__INDEPENDENT_NATIVE_AND_RELEASE_HELD","counts":dict(C),
      "total":sum(C.values()),"cases":SCENES,"source_sha256":PINS[ROOT,"family_routine.py"],
      "exact_v1_peer_receipt_sha256":PINS[PEER,"independent-replay.json"],"actual_live_effects":False},
      indent=2,sort_keys=True))


if __name__=="__main__":
    main()
