#!/usr/bin/env python3
"""Exact pre-change policy substitutions replayed against the fenced v1.1 fixture."""
import argparse
from dataclasses import replace
from hashlib import sha256
import json
from pathlib import Path
import runpy
import subprocess
import sys

AUTHOR="69bca729acd39a552a33bbd244d9f1952ce0cd7e3550f25c2de3f6072a7fe3e0"
OLD_RECEIPT="d050cc191eeb69db64fcfaaa60df4d6f43fe227659a9bebb9ad106592dad706b"
PEER="5249a37822d9f77ddd51ff50faf8ba0aeea614c92897ab2b5b8ead4c42512c0e"
PEER_RECEIPT="722ef89c9b0fe561fe0adb8523aef1da7b89d38ff314282a551563ac0a28a1c2"
HERE=Path(__file__).resolve().parent
CHECK=[]

def ck(name,ok):
    if not ok:raise ValueError(name)
    CHECK.append(name)

def h(b):
    return sha256(b).hexdigest()

def frozen(d,expected,result,expected_result):
    b=(d/"freeze-manifest.json").read_bytes()
    if h(b)!=expected:raise ValueError("freeze manifest")
    inventory=json.loads(b)["files"]
    seals={k:v for v,k in (x.split() for x in (d/"SHA256SUMS").read_text().splitlines())}
    if seals!=({k:r["sha256"] for k,r in inventory.items()}|{"freeze-manifest.json":expected}):raise ValueError("sum set")
    if {f.name for f in d.iterdir()}!=set(inventory)|{"freeze-manifest.json","SHA256SUMS"}:raise ValueError("artifact set")
    for k,r in inventory.items():
        f=d/k;raw=f.read_bytes()
        if f.is_symlink() or (len(raw),h(raw))!=(r["bytes"],r["sha256"]):raise ValueError("changed frozen file")
    raw=(d/result).read_bytes()
    if h(raw)!=expected_result:raise ValueError("receipt digest")
    return raw

def request(m,p,s,name,*,operation="settle_due",step=40,actor=None,due_id=None,x=None,y=None,units=40,**rest):
    due_id=due_id or "lr126:due:wages"
    w=next(z for z in p.approved_due_plans if z.due_id==due_id)
    terms={"expected_state":s,"world_id":s.world_id,"generation":s.generation,"expected_revision":s.revision,
           "tx_id":"lr126:tx:"+name,"step":step,"action":operation,"approvers":actor or (m["P"],m["Q"]),
           "due_id":due_id,"payer":x if x is not None else m["PV"],"payee":y if y is not None else m["AL"],"units":units}
    if operation=="recognize_due":
        terms.update(payer=None,payee=None,units=0)
    if hasattr(s,"policy_sha256"):
        terms.update(expected_policy_sha256=s.policy_sha256,due_terms=w)
    terms.update(rest)
    return m["Intent"](**terms)

def successful(m,p,s,q):
    out=m["project"](p,s,(q,))
    ck("fixed-policy candidate "+q.tx_id,out.status=="candidate" and out.state is not None and
       m["inspect"](p,out.state) is not None and sum(v for _,v in out.state.balances)==2990)
    return out.state

def fixtures(m):
    p=m["FIXTURE"];s=m["initial"](p)
    recognized=successful(m,p,s,request(m,p,s,"recognize",operation="recognize_due",step=1))
    wage="lr126:due:wages"
    def change_due(**edits):
        return replace(p,approved_due_plans=tuple(replace(d,**edits) if d.due_id==wage else d for d in p.approved_due_plans))
    def change_wallet(**edits):
        return replace(p,wallets=tuple(replace(w,**edits) if w.wallet_id==m["PV"] else w for w in p.wallets))
    return p,s,recognized,change_due,change_wallet

def old_witness(m,expected):
    p,s,g,due,wallet=fixtures(m)
    quorum=wallet(approvers=(m["C"],),quorum=1)
    q=request(m,p,g,"quorum_swap",actor=(m["C"],))
    original=m["project"](p,g,(q,))
    substitute=m["project"](quorum,g,(q,))
    ck("exact v1.0 replay public quorum substitution allowed a candidate and original refused",
       original.reason=="payer_wallet_approval_missing_or_wrong_kind" and substitute.status=="candidate" and
       expected["public_quorum_replacement"]["replacement_with_same_world_generation_status"]=="candidate")
    rewired=due(payee=m["BL"],units=29,due_step=2)
    q=request(m,p,g,"due_swap",step=2,y=m["BL"],units=29)
    old=m["project"](p,g,(q,));other=m["project"](rewired,g,(q,))
    ck("exact v1.0 replay beneficiary, amount and due-date substitution accepted",
       old.reason=="wrong_exact_due_payment_route" and other.status=="candidate" and
       expected["already_recognized_due_replacement"]["replacement_terms"]==[29,2])
    partial=successful(m,p,g,request(m,p,g,"prior_partial"))
    raised=due(units=340)
    old_owed=m["unsettled"](p,partial)[0][2]
    changed_owed=m["unsettled"](raised,partial)[0][2]
    ck("exact v1.0 replay 40 paid, remaining rises 260 to 300 under rebind",
       {"original_remaining":old_owed,"altered_remaining_on_same_cut":changed_owed}==
       expected["late_amount_change_even_after_compatible_partial_replay"])
    return {"public_quorum":"candidate","wage_route_date_amount":"candidate","after_partial":[old_owed,changed_owed]}

def new_witness(m,v1):
    p,s,g,due,wallet=fixtures(m)
    original=next(d for d in p.approved_due_plans if d.due_id=="lr126:due:wages")
    locked=m["policy_sha256"](p)
    own_proof={
       "approved_due_plans":[[v.due_id,v.payer,v.payee,v.category,v.units,v.due_step] for v in p.approved_due_plans],
       "generation":p.generation,"registrar_ids":list(p.registrar_ids),"schema":"orom.lr126.detached-fictional-full-policy/1",
       "support_links":[list(q) for q in p.support_links],
       "wallets":[[v.wallet_id,v.kind,v.holder_id,v.purpose,v.opening_units,list(v.approvers),v.quorum] for v in p.wallets],
       "world_id":p.world_id}
    ck("independent canonical encoding covers policy dependencies and each full due tuple",
       locked==h(json.dumps(own_proof,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode("ascii")) and
       locked==g.policy_sha256==g.journal[0].policy_sha256 and g.journal[0].due_terms==original)
    def held(pol,state,intent,reason,absent=False):
        out=m["project"](pol,state,(intent,))
        ck("precise custody hold "+intent.tx_id+": "+reason,
           out.status=="hold" and out.reason==reason and not out.accepted_events and
           (out.state is None if absent else out.state is state))
        return out
    q=request(m,p,g,"quorum_swap",actor=(m["C"],))
    held(p,g,q,"payer_wallet_approval_missing_or_wrong_kind")
    held(wallet(approvers=(m["C"],),quorum=1),g,q,"current_policy_custody_mismatch",True)
    rewired=due(payee=m["BL"],units=29,due_step=2)
    q2=request(m,p,g,"due_swap",step=2,y=m["BL"],units=29)
    held(p,g,q2,"wrong_exact_due_payment_route")
    held(rewired,g,q2,"current_policy_custody_mismatch",True)
    ck("replaced terms can no longer be viewed by read evaluator",
       m["inspect"](rewired,g) is None and m["unsettled"](rewired,g)==())
    partial=successful(m,p,g,request(m,p,g,"prior_partial"))
    changed=due(units=340)
    held(changed,partial,request(m,p,partial,"expand_after_partial"),"current_policy_custody_mismatch",True)
    ck("recognized 300 less 40 preserves 260 under original policy only",
       m["unsettled"](p,partial)==((original.due_id,"wages",260,"owed_now",40),) and m["unsettled"](changed,partial)==()
       and partial.journal[0].due_terms==partial.journal[1].due_terms==original)
    all_alternatives={
        "due_amount":due(units=301),"due_step":due(due_step=41),"due_payee":due(payee=m["BL"]),
        "due_payer":due(payer=m["HL"]),
        "due_category_and_route":due(category="transport",payer=m["AL"],payee=m["PV"]),
        "wallet_quorum":wallet(quorum=1),"wallet_approver":wallet(approvers=tuple(sorted((m["C"],m["P"])))),
        "wallet_opening_units":wallet(opening_units=1849),"wallet_holder":wallet(holder_id="lr126:public:other"),
        "wallet_kind":wallet(kind="personal",holder_id=m["C"],approvers=(m["C"],),quorum=1),
        "support_links":replace(p,support_links=p.support_links[1:]),"registrar_list":replace(p,registrar_ids=tuple(sorted((m["C"],m["P"])))),
        "wallet_purpose":replace(p,wallets=tuple(replace(w,purpose="operating",holder_id=m["C"],approvers=(m["C"],))
                               if w.wallet_id==m["AS"] else w for w in p.wallets)),
        "generation":replace(p,generation=2),"world":replace(p,world_id="lr126:world:other")}
    for name,alt in all_alternatives.items():
        c=m["policy_sha256"](alt)
        ck("full canonical policy identity differs: "+name,type(c) is str and c!=locked and
           m["inspect"](alt,g) is None and m["unsettled"](alt,g)==())
        held(alt,g,request(m,p,g,"different_"+name),"current_policy_custody_mismatch",True)
    for label,alt in (
        ("wallets",replace(p,wallets=tuple(reversed(p.wallets)))),
        ("due plans",replace(p,approved_due_plans=tuple(reversed(p.approved_due_plans)))),
        ("support pairs",replace(p,support_links=tuple(reversed(p.support_links)))),
        ("registrars",replace(p,registrar_ids=tuple(reversed(p.registrar_ids)))),
        ("wallet approvers",wallet(approvers=tuple(reversed((m["P"],m["Q"])))))):
        ck("noncanonical policy order is explicitly refused "+label,m["policy_sha256"](alt) is None and
           m["initial"](alt) is None and m["inspect"](alt,g) is None)
    clone=replace(p,wallets=tuple(replace(w) for w in p.wallets),
                  approved_due_plans=tuple(replace(z) for z in p.approved_due_plans))
    fixed=successful(m,clone,partial,request(m,clone,partial,"same_policy_clone",units=260))
    ck("same canonical complete content, different objects, retains fixed arithmetic without rebase",
       clone is not p and m["policy_sha256"](clone)==locked and
       m["unsettled"](p,fixed)==((original.due_id,"wages",0,"settled",40),) and
       fixed.policy_sha256==locked and all(v.due_terms==original for v in fixed.journal))
    held(p,g,request(m,p,g,"explicit_wrong_intent_fence",expected_policy_sha256=m["policy_sha256"](changed)),
         "intent_policy_custody_mismatch")
    for tag,z in (("none",None),("different_amount",replace(original,units=301)),
                  ("different_date",replace(original,due_step=41)),("different_payee",replace(original,payee=m["BL"]))):
        held(p,g,request(m,p,g,"different_tuple_"+tag,due_terms=z),"intent_due_tuple_custody_mismatch")
    held(p,s,request(m,p,s,"recognition_wrong_tuple",operation="recognize_due",step=1,
                    due_terms=replace(original,due_step=41)),"intent_due_tuple_custody_mismatch")
    edited=replace(g,policy_sha256=m["policy_sha256"](rewired))
    ck("changing only outer state digest cannot smuggle previously recognized history",
       m["inspect"](rewired,edited) is None and not m["unsettled"](rewired,edited))
    restamped=replace(edited,journal=(replace(g.journal[0],policy_sha256=edited.policy_sha256),))
    ck("editing wrapper plus event digests still fails exact recognized due terms",
       m["inspect"](rewired,restamped) is None and not m["unsettled"](rewired,restamped))
    displaced=replace(partial,journal=(partial.journal[0],replace(partial.journal[1],due_terms=None)))
    ck("settlement journal missing original due tuple is not restorable by inspector",
       m["inspect"](p,displaced) is None and not m["unsettled"](p,displaced))
    forged=replace(partial,journal=(partial.journal[0],replace(partial.journal[1],policy_sha256="0"*64)))
    ck("journal event policy equality fenced even when state digest current",m["inspect"](p,forged) is None)
    ck("unchanged exact v1.0 data is not an implicitly rebased cut",
       m["inspect"](p,v1) is None and m["unsettled"](p,v1)==())
    ck("v1.1 has no state restore, migration or rebase API",
       not any(k in m for k in ("restore","rebase","migrate","save","commit")))
    return {"pinned_policy_sha256":locked,"changed_policy_cases":sorted(all_alternatives),
            "remaining_on_original_policy":260,"changed_policy_receipt":None,"rebase_or_live_commit_allowed":False}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--previous",type=Path,required=True)
    p.add_argument("--school-peer",type=Path,required=True)
    o=p.parse_args()
    if not sys.flags.isolated or not sys.dont_write_bytecode:raise SystemExit("use -IB/-IOB")
    old=frozen(o.previous,AUTHOR,"source-replay.json",OLD_RECEIPT)
    peer=frozen(o.school_peer,PEER,"independent-result.json",PEER_RECEIPT)
    flags="-IOB" if sys.flags.optimize else "-IB"
    routines=subprocess.run([sys.executable,flags,str(HERE/"replay.py")],check=True,capture_output=True,timeout=20)
    ck("retained 859 fixed-policy checks and unchanged exact receipt bytes",routines.stdout==old and not routines.stderr)
    m=runpy.run_path(str(o.previous/"economy_oracle.py"))
    n=runpy.run_path(str(HERE/"economy_oracle.py"))
    old_case=old_witness(m,json.loads(peer)["scope_gap"])
    current=new_witness(n,m["initial"](m["FIXTURE"]))
    ck("old author and School peer freeze closures exact after v1.1 replay",
       frozen(o.previous,AUTHOR,"source-replay.json",OLD_RECEIPT)==old and
       frozen(o.school_peer,PEER,"independent-result.json",PEER_RECEIPT)==peer)
    print(json.dumps(dict(schema="orom.lr126.detached-economy-policy-custody-v1.1/1",
       disposition="DETACHED_FIXED_POLICY_CUSTODY_CORRECTED__INDEPENDENT_NATIVE_AND_INTEGRATION_HOLD",
       old_author_manifest=AUTHOR,old_author_receipt=OLD_RECEIPT,old_school_manifest=PEER,old_school_receipt=PEER_RECEIPT,
       source_sha256=h((HERE/"economy_oracle.py").read_bytes()),old_witness=old_case,new_witness=current,
       retained_author_assertions=859,custody_assertions=len(CHECK),checks=CHECK,new_runtime_mechanic=False,
       stock_or_saves_or_actual_account_or_payment=False,native_ci_apk_or_public_change=False),indent=2,sort_keys=True))
if __name__=="__main__":main()

