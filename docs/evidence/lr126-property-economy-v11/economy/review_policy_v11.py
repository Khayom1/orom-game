#!/usr/bin/env python3
"""Independent exact v1.1 LR126 fixed-policy custody readback, no real money."""
from collections import Counter
from dataclasses import replace
import hashlib
from itertools import permutations
import json
from pathlib import Path
import runpy
import subprocess
import sys

HERE=Path(__file__).resolve().parent
NEW=HERE.parent/"orom-lr126-fictional-transaction-oracle-v1.1"
OLD=HERE.parent/"orom-lr126-fictional-transaction-oracle"
PEER=HERE.parent/"orom-lr126-fictional-transaction-oracle-school-peer"
M="4584cba681fadb8e207c55003dfd0a2223e78d70bff504ea3bb2cacb58e5781d"
S="16ad32d411215a66f5b93504175fb07676120b9828df89565a0fedd0f936fdd5"
R="077d451f6bea5af0785a8de973eb2281cd37900a83d275271e14b82252f717d6"
M0="69bca729acd39a552a33bbd244d9f1952ce0cd7e3550f25c2de3f6072a7fe3e0"
R0="d050cc191eeb69db64fcfaaa60df4d6f43fe227659a9bebb9ad106592dad706b"
MP="5249a37822d9f77ddd51ff50faf8ba0aeea614c92897ab2b5b8ead4c42512c0e"
RP="722ef89c9b0fe561fe0adb8523aef1da7b89d38ff314282a551563ac0a28a1c2"
COUNT=Counter()

def ck(n,v):
    if not v:
        raise RuntimeError(n)
    COUNT[n]+=1

def sha(b):
    return hashlib.sha256(b).hexdigest()

def read(p,h=None):
    b=p.read_bytes()
    ck("exact_regular_named_peer_inputs",p.resolve()==p and p.is_file() and (h is None or sha(b)==h))
    return b

def installed(root,mh):
    m=json.loads(read(root/"freeze-manifest.json",mh))
    inventory={}
    for n,e in m["files"].items():
        b=read(root/n,e["sha256"])
        ck("exact_source_inventory_bytes",len(b)==e["bytes"])
        inventory[n]=b
    expected={n:sha(b) for n,b in inventory.items()}|{"freeze-manifest.json":mh}
    checks=read(root/"SHA256SUMS").decode().splitlines()
    ck("exact_frozen_sum_closure",{name:digest for digest,name in (l.split("  ",1) for l in checks)}==expected and
       len(checks)==len(expected))
    return m,inventory

def exact():
    new,b=installed(NEW,M)
    old,o=installed(OLD,M0)
    peer,x=installed(PEER,MP)
    ck("new_source_and_receipts_exact",sha(b["economy_oracle.py"])==S and sha(b["source-replay.json"])==R and
       sha(o["source-replay.json"])==R0 and sha(x["independent-result.json"])==RP)
    r=json.loads(b["source-replay.json"])
    prev=json.loads(x["independent-result.json"])
    ck("prior_exact_peer_scope_three_my_own_reproduced_residuals",
       prev["independent_assertions"]==104 and prev["scope_gap"]["same_state_world_generation_original_policy_is_not_bound_to_current_state"] is True and
       r["retained_author_assertions"]==859 and r["custody_assertions"]==66 and not r["native_ci_apk_or_public_change"])
    mode="-IOB" if sys.flags.optimize else "-IB"
    tests=((NEW/"replay_policy_custody.py",["--previous",str(OLD),"--school-peer",str(PEER)],b["source-replay.json"]),
           (NEW/"replay.py",[],o["source-replay.json"]),(PEER/"review_economy.py",[],x["independent-result.json"]))
    for f,args,ref in tests:
        b1=subprocess.run([sys.executable,mode,str(f),*args],cwd=f.parent,check=True,capture_output=True,timeout=60).stdout
        ck("author_successor_fixed_arithmetic_and_earlier_independent_reproduce",b1==ref)
    return runpy.run_path(str(OLD/"economy_oracle.py"),run_name="_economy_original_v11_peer"),\
           runpy.run_path(str(NEW/"economy_oracle.py"),run_name="_economy_successor_v11_peer")

def rule(p):
    # Independent encoding by explicit dataclass field extraction, not the
    # candidate's _due_wire or _policy_sha_validated implementation.
    wallets=("wallet_id","kind","holder_id","purpose","opening_units","approvers","quorum")
    dues=("due_id","payer","payee","category","units","due_step")
    d={"schema":"orom.lr126.detached-fictional-full-policy/1","world_id":p.world_id,
       "generation":p.generation,"wallets":[[getattr(w,x) for x in wallets] for w in p.wallets],
       "approved_due_plans":[[getattr(v,x) for x in dues] for v in p.approved_due_plans],
       "support_links":p.support_links,"registrar_ids":p.registrar_ids}
    # CPython encoder sorts named outer keys; tuples become arrays in current
    # schema. No clocks or external source are used to calculate this receipt.
    return sha(json.dumps(d,sort_keys=True,ensure_ascii=True,separators=(",",":"),allow_nan=False).encode("ascii"))

def q(m,s,tag,step,action="recognize_due",who=None,terms=None,payer=None,payee=None,units=0,**edits):
    data=dict(expected_state=s,world_id=s.world_id,generation=s.generation,expected_revision=s.revision,
              tx_id="lr126:tx:"+tag,step=step,action=action,approvers=(m["P"],m["Q"]) if who is None else who,
              due_id=terms.due_id if terms is not None else None,payer=payer,payee=payee,units=units)
    if hasattr(s,"policy_sha256"):
        data.update(expected_policy_sha256=s.policy_sha256,due_terms=terms)
    return m["Intent"](**(data|edits))

def initial_case(m):
    p=m["FIXTURE"];s=m["initial"](p);f=m["project"];v=next(d for d in p.approved_due_plans if d.due_id=="lr126:due:wages")
    t=f(p,s,(q(m,s,"visible_rec",1,terms=v),))
    ck("positive_registrar_fixture_cut_no_credit",t.status=="candidate" and t.state.balances==s.balances and len(t.accepted_events)==1)
    return p,s,t.state,v

def replacement_cases(old,m):
    pairs=[]
    for backend,label in ((old,"old"),(m,"new")):
        p,i,s,v=initial_case(backend)
        project=backend["project"];inspect=backend["inspect"];show=backend["unsettled"]
        actor,pv,al,bl=(backend[x] for x in ("C","PV","AL","BL"))
        vp=replace(p,wallets=tuple(replace(w,approvers=(actor,),quorum=1) if w.wallet_id==pv else w for w in p.wallets))
        a=q(backend,s,"quorum_swap",40,"settle_due",(actor,),v,pv,al,40)
        ref=replace(v,payee=bl,due_step=2,units=29)
        rp=replace(p,approved_due_plans=tuple(ref if j.due_id==v.due_id else j for j in p.approved_due_plans))
        b=q(backend,s,"due_rewrite",2,"settle_due",None,ref,pv,bl,29)
        positive=project(p,s,(q(backend,s,"paid_40",40,"settle_due",None,v,pv,al,40),))
        at=positive.state
        up=replace(v,units=340)
        ap=replace(p,approved_due_plans=tuple(up if j.due_id==v.due_id else j for j in p.approved_due_plans))
        c=q(backend,at,"extend_old_remaining",40,"settle_due",None,up,pv,al,300)
        returned=(project(vp,s,(a,)),project(rp,s,(b,)),project(ap,at,(c,)))
        if label=="old":
            ck("original_three_exact_policy_rebindings_reproduced",
               all(o.status=="candidate" for o in returned) and show(ap,at)[0][2]==300 and show(p,at)[0][2]==260)
            ck("old_true_per_wallet_amount_and_route",dict(returned[0].state.balances)[al]-dict(s.balances)[al]==40 and
               dict(returned[1].state.balances)[bl]-dict(s.balances)[bl]==29 and dict(returned[2].state.balances)[al]-dict(at.balances)[al]==300)
        else:
            for changed,held,cut in zip((vp,rp,ap),returned,(s,s,at),strict=True):
                ck("new_original_policy_identity_refuses_all_my_prior_rebindings_without_echoing_foreign_balance",
                   inspect(changed,cut) is None and show(changed,cut)==() and held.status=="hold" and
                   held.reason=="current_policy_custody_mismatch" and held.state is None and held.accepted_events==())
            ck("original_partial_balance_260_and_policy_identity_unchanged",
               show(p,at)[0][2]==260 and at.policy_sha256==s.policy_sha256==rule(p)==backend["policy_sha256"](p))
        pairs.append([label,[x.status for x in returned]])
    return pairs

def gates(m):
    p,i,s,v=initial_case(m)
    pub,pay,home,spouse=(m[x] for x in ("PV","AL","HL","BL"))
    project,inspect=m["project"],m["inspect"]
    d=m["policy_sha256"](p)
    ck("canonical_fingerprint_independent_digest_exact",d==rule(p)=="de6edf3e18ac29f416cec3006ee0acc84869a752195dda215e8d28942ab69bf8")
    dup=replace(p,wallets=tuple(replace(x) for x in p.wallets),approved_due_plans=tuple(replace(x) for x in p.approved_due_plans),
                support_links=tuple(list(p.support_links)))
    ck("same_complete_policy_value_different_object_is_not_rebase",dup is not p and m["policy_sha256"](dup)==d and inspect(dup,s) is not None)
    fair=q(m,s,"proper_payment",40,"settle_due",terms=replace(v),payer=pub,payee=pay,units=55)
    paid=project(dup,s,(fair,))
    ck("legitimate_same_terms_payment_no_rights_and_exact_remaining",
       paid.status=="candidate" and paid.detached_only is True and m["unsettled"](p,paid.state)[0][2]==245 and
       paid.accepted_events[0].policy_sha256==d and paid.accepted_events[0].due_terms==v and
       sum(x for _,x in paid.state.balances)==2990)
    for terms in (None,replace(v,units=v.units+1),replace(v,due_step=41),replace(v,payer=home),
                  replace(v,payee=spouse),replace(v,category="food"),replace(v,due_id="lr126:due:not_the_recorded_due")):
        bad=project(p,s,(replace(fair,due_terms=terms),))
        ck("full_immutable_intent_due_tuple_fences_every_field",
           bad.reason=="intent_due_tuple_custody_mismatch" and bad.state is s and bad.accepted_events==())
    stale=project(p,s,(replace(fair,expected_policy_sha256="f"*64),))
    ck("foreign_intent_digest_cannot_reuse_equal_world_revision_approval",stale.reason=="intent_policy_custody_mismatch" and stale.state is s)
    for ex in (replace(s,journal=(replace(s.journal[0],policy_sha256="f"*64),)),
               replace(s,journal=(replace(s.journal[0],due_terms=replace(v,units=299)),)),
               replace(s,journal=(replace(s.journal[0],due_terms=None),)),
               replace(paid.state,journal=paid.state.journal[:-1]+(replace(paid.state.journal[-1],due_terms=replace(v,due_step=39)),))):
        ck("invalid_journal_digest_or_original_terms_stays_unreadable",inspect(p,ex) is None)
    swap=replace(p,approved_due_plans=tuple(replace(v,units=340) if x.due_id==v.due_id else x for x in p.approved_due_plans))
    newhash=m["policy_sha256"](swap)
    ck("state_digest_alone_refuses_other_policy_and_old_events",
       inspect(swap,replace(s,policy_sha256=newhash)) is None)
    ck("wrapper_plus_event_digest_cannot_smuggle_unchanged_original_due_terms",
       inspect(swap,replace(s,policy_sha256=newhash,journal=(replace(s.journal[0],policy_sha256=newhash),))) is None)
    recreated=replace(s,policy_sha256=newhash,journal=tuple(replace(e,policy_sha256=newhash,due_terms=replace(v,units=340))
                                                           for e in s.journal))
    ck("entirely_recreated_consistent_fictional_history_is_not_authenticated",
       recreated is not s and inspect(swap,recreated) is not None and m["unsettled"](swap,recreated)[0][2]==340 and inspect(p,recreated) is None)
    return d

def main():
    ck("isolated_interpreter_no_bytecode",sys.flags.isolated and sys.dont_write_bytecode)
    old,m=exact()
    witness=replacement_cases(old,m)
    dig=gates(m)
    out={"schema":"orom.lr126.economy-policy-custody-independent-peer-v1.1/1",
      "status":"ACCEPT_FIXED_DETACHED_POLICY_CUSTODY__HOST_TRUST_NATIVE_AND_REBASE_HELD",
      "author_manifest":M,"source":S,"author_receipt":R,"baseline_author_manifest":M0,"baseline_school_receipt":RP,
      "validated_policy_sha256":dig,"exact_three_prior_vectors":witness,
      "old_assertions_retained":859,"new_author_replayed":66,"independent_assertions":sum(COUNT.values()),
      "controls":dict(sorted(COUNT.items())),"policy_hash_not_signature_or_trusted_genesis":True,
      "fully_reauthored_consistent_fictional_history_requires_separate_host_issuance_and_CAS":True,
      "native_real_money_saves_profiles_stock_or_public_changes":False,
      "worker":{"model":"GPT-6.3 Astra","effort":"Persistent","configuration_only":True}}
    print(json.dumps(out,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))

if __name__=="__main__":
    main()
