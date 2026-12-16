#!/usr/bin/env python3
"""Portable successor regression for a fixed fictional historical pair, not transactions or current time."""
import ast
from collections import Counter
from dataclasses import replace
from hashlib import sha256
from itertools import product
import json
from pathlib import Path
import sys
from types import ModuleType

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
OLD=SHARED/"orom-lr126-property-economy-boundary"
PEER=SHARED/"orom-lr126-property-economy-boundary-routine-peer"
OLD_SUMS="1e5f28b358cc139471aef33fb433922808cd4b26203515d0e9a1d8f62b0954c1"
OLD_MAN="4b4e6d485bdb4cc3bcb76088dd91009547b118ae7558b37fd69a74203fc012d0"
OLD_RES="ea4c027850fbb8d9f03539f3480f4b07e65bbfa86f0a7291b30ac17afb43269d"
PEER_SUMS="99d682edb5d08d64be4c1358d8abbb5a7ee79b19d0bb8456720c408194fab9a4"
PEER_MAN="2981dfbb39703b209013b0d18930ddceb581df7973b84b4341caa7a5e7fe98ca"
PEER_RES="051ca868a5c7594cad4e9c3a7ebda22e5dbfe6f2b6365f4fe975053361cdfd2d"
SRC="66f10960987a8604d2ab75b0a768c0e30736a76e7c6e8e909b4ada375076a4c9"
HIST="historical_fixture_reference"
LABEL="historical_fixture_reference_only"
ESTATE="economy_historical_fixture_reference_only"
COUNTS=Counter()
CASES=Counter()

def ck(k,condition):
    if not condition:
        raise RuntimeError(k)
    COUNTS[k.split(":",1)[0]]+=1

def h(raw):
    return sha256(raw).hexdigest()

def exact(p,s):
    ck("pinned archives: direct",p.is_file() and p.resolve()==p and 0<p.stat().st_size<800000)
    b=p.read_bytes()
    ck("pinned archives: "+p.name,h(b)==s)
    return b

def seal(root,sum_pin,manifest_pin,receipt_name,receipt_pin):
    pack={}
    for line in exact(root/"SHA256SUMS",sum_pin).decode("ascii").splitlines():
        digest,x=line.split("  ",1)
        rootrel=Path(x)
        ck("pinned archives: nonalias",not rootrel.is_absolute() and ".." not in rootrel.parts and x not in pack)
        pack[x]=exact(root/rootrel,digest)
    ck("pinned archives: exact manifest and receipt",h(pack["freeze-manifest.json"])==manifest_pin and h(pack[receipt_name])==receipt_pin)
    labels=json.loads(pack["freeze-manifest.json"])["files"]
    ck("pinned archives: closure",set(pack)==set(labels)|{"freeze-manifest.json"} and
       all(labels[k]=={"bytes":len(pack[k]),"sha256":h(pack[k])} for k in labels))
    return pack

def load(name,path,data):
    mod=ModuleType(name)
    sys.modules[name]=mod
    mod.__file__=str(path)
    exec(compile(data,str(path),"exec"),mod.__dict__)
    return mod

def raises(fn):
    try:
        fn()
    except ValueError:
        return True
    return False

def mapping(state):
    return dict(state.balances)

def main():
    ck("isolated modes",sys.flags.isolated and sys.dont_write_bytecode)
    oh=seal(OLD,OLD_SUMS,OLD_MAN,"source-replay.json",OLD_RES)
    ph=seal(PEER,PEER_SUMS,PEER_MAN,"independent-result.json",PEER_RES)
    ck("exact peer evidence",json.loads(ph["independent-result.json"])["independent_named_assertions"]==690)
    r=load("_lr126_exact_old_replay",OLD/"replay.py",oh["replay.py"])
    P,E,previous=r.load(SHARED)
    raw=exact(HERE/"boundary_v11.py",SRC)
    B=load("lr126_boundary_historical_v11",HERE/"boundary_v11.py",raw)
    s1,s2=map(ast.parse,(oh["boundary.py"],raw))
    prop=lambda x: next(f for f in x.body if isinstance(f,ast.FunctionDef) and f.name=="property_view")
    ck("property code unchanged",ast.dump(prop(s1),include_attributes=False)==ast.dump(prop(s2),include_attributes=False))
    calls={f.func.attr for f in ast.walk(s2) if isinstance(f,ast.Call) and isinstance(f.func,ast.Attribute)
           and isinstance(f.func.value,ast.Name) and f.func.value.id in ("E","P")}
    ck("library reader never calls actions",calls=={"inspect","policy_sha256","classify_draft"} and not any(
        (isinstance(n.func,ast.Name) and n.func.id in ("open","exec","eval","run")) or
        (isinstance(n.func,ast.Attribute) and n.func.attr in ("project","checkpoint","save","write","start"))
        for n in ast.walk(s2) if isinstance(n,ast.Call)))
    base,early,late=r.candidates(E)
    policy=E.FIXTURE
    initial_funds=mapping(base)
    due="lr126:due:utilities"
    plans={v.due_id:v for v in policy.approved_due_plans}
    def note(s,tx,owed,step):
        q=E.Intent(s,s.world_id,s.generation,s.revision,"lr126:tx:"+tx,step,"recognize_due",policy.registrar_ids,
                   owed,None,None,0,s.policy_sha256,plans[owed])
        x=E.project(policy,s,(q,)) # separate already-approved zero-entry toy replay only
        ck("pure test construction: no money",x.status=="candidate" and len(x.accepted_events)==1
           and x.accepted_events[0].entries==() and mapping(x.state)==initial_funds)
        return x.state
    alt=note(base,"peer_alternative_prefix",due,45)
    alt_later=note(alt,"peer_alternative_later","lr126:due:food_bill",55)
    same_early_wrong_late=note(early,"peer_alternative_later","lr126:due:transport",55)
    same_early_late_wrong_due=note(early,"bond_future_cut","lr126:due:food_bill",55)
    before=note(base,"peer_before_maturity",due,44)
    middle=note(early,"peer_unregistered_mid_cut","lr126:due:transport",54)
    late_extra=note(late,"peer_added_position","lr126:due:wages",56)
    wrong_due=note(base,"peer_other_due_only","lr126:due:wages",45)
    ck("exact recipe comparative lineage",early.journal==late.journal[:1] and alt.journal==alt_later.journal[:1]
       and alt.journal!=late.journal[:1] and all(
        (ic.world_id,ic.generation,ic.revision,ic.step)==(a.world_id,a.generation,a.revision,a.step)
        for ic,a in ((early,alt),(late,alt_later),(late,same_early_wrong_late),(late,same_early_late_wrong_due))))
    ck("separately pinned digests are exactly the prior cut",tuple(map(previous._state_digest,(early,late)))==(B._EARLY_PIN,B._LATER_PIN)
       and B._EARLY_PIN!=B._LATER_PIN and E.policy_sha256(policy)==B._POLICY_PIN)
    old_book,old_cards=previous._prepare_reference_test_fixture(policy,alt,alt_later)
    old_mixed,mixed_cards=previous._prepare_reference_test_fixture(policy,alt,late)
    ck("old alternate and mixed reproduced",all(previous.due_reference(policy,row.state,row.question,book=b,ticket=row.ticket)
        ["display_label"]=="previously_recognized_fictional_due_reference_only"
        for b,row in ((old_book,old_cards["before_expiry"]),(old_mixed,mixed_cards["before_expiry"]))))
    states=(base,early,late,alt,alt_later,same_early_wrong_late,same_early_late_wrong_due,before,middle,late_extra,wrong_due)
    snapshots=tuple(B._state_digest(state) for state in states)
    book,cards=B._prepare_reference_test_fixture(policy,early,late)
    same,same_cards=B._prepare_reference_test_fixture(policy,early,late)
    copied_book,cc=B._prepare_reference_test_fixture(policy,replace(early),replace(late))
    historical,closed=cards["historical_step_45"],cards["closed_step_55"]
    wrongs=(
       ("alternate complete",policy,alt,alt_later),("mixed earlier",policy,alt,late),
       ("mixed later",policy,early,alt_later),("change only later transaction label",policy,early,same_early_wrong_late),
       ("change only later approved due",policy,early,same_early_late_wrong_due),("reversed",policy,late,early),
       ("twice early",policy,early,early),("twice late",policy,late,late),("missing later",policy,early,None),
       ("missing early",policy,None,late),("previous base",policy,base,late),("past missing event",policy,before,late),
       ("middle not exclusive later",policy,early,middle),("longer timeline",policy,early,late_extra),
       ("wrong recognized due",policy,wrong_due,late),("policy clone",replace(policy),early,late),
       ("policy wrong terms",replace(policy,approved_due_plans=tuple(replace(d,units=116) if d.due_id==due else d for d in policy.approved_due_plans)),early,late),
       ("policy wrong quorum",replace(policy,wallets=tuple(replace(w,quorum=1) if w.wallet_id==E.PV else w for w in policy.wallets)),early,late),
    )
    budgets=Counter()
    real_inspect,real_project,real_classify=E.inspect,E.project,P.classify_draft
    def inspect(*a,**k):
        budgets["inspections"]+=1
        return real_inspect(*a,**k)
    def project(*a,**k):
        budgets["projections"]+=1
        raise RuntimeError("read boundary called projection")
    def classify(*a,**k):
        budgets["property"]+=1
        return real_classify(*a,**k)
    E.inspect,E.project,P.classify_draft=inspect,project,classify
    blank={"schema":B.SCHEMA,"channel":"none","display_label":"not_disclosed",
           "detached_only":True,"effects":dict.fromkeys(B.FALSE_FIELDS,False)}
    yes=blank|{"channel":ESTATE,"display_label":LABEL}
    no_values=(due,E.HL,E.PV,"115","lr126:actor:","fixture_lr126","bond_prior_note",B._EARLY_PIN,B._LATER_PIN)
    def run(group,*,q=historical.question,s=historical.state,b=book,t=historical.ticket,p=policy,
            mode=HIST,out=None,inspections=0):
        sample=budgets.copy()
        raw=B.due_reference(p,s,q,mode=mode,book=b,ticket=t)
        ck("closed or historical shape: "+group,raw==(blank if out is None else out) and
           raw["effects"]["is_current_state"] is False and all(x is False for x in raw["effects"].values()))
        ck("no private label or source fields: "+group,all(lit not in json.dumps(raw) for lit in no_values))
        ck("bounded inspections only: "+group,budgets-sample==(Counter(inspections=inspections) if inspections else Counter()))
        CASES[group]+=1
        return raw
    try:
        for tag,p,e,z in wrongs:
            ck("exact paired history preparation refusals: "+tag,raises(lambda:B._prepare_reference_test_fixture(p,e,z)))
            CASES["rejected preparation"]+=1
        history=run("initial explicit history",out=yes,inspections=2)
        run("exact historical expiry cut stays blank",q=closed.question,s=closed.state,t=closed.ticket)
        for mode,card in product((None,"current","now","live","actual",True,HIST+"/2",HIST+"\0",b"historical_fixture_reference"),
                                 (historical,closed,same_cards["historical_step_45"])):
            run("default/current/nonhistorical modes",q=card.question,s=card.state,t=card.ticket,mode=mode)
        for b,rec in ((same,same_cards["historical_step_45"]),(copied_book,cc["historical_step_45"])):
            run("separate same exact preimage history",q=rec.question,s=rec.state,b=b,t=rec.ticket,out=yes,inspections=2)
            run("same immutable history never lends ticket",q=rec.question,s=rec.state,b=book,t=rec.ticket)
            run("same historical cut copy not live credential",q=rec.question,s=rec.state,b=b,t=rec.ticket,mode=None)
        for key,val in (("payer",E.AL),("payee",E.BL),("nominal_units",114),("nominal_units",True),
                         ("exclusive_expiry",56),("due_id","lr126:due:wages"),("policy_sha256","0"*64)):
            run("copied mutated due question",q=replace(historical.question,**{key:val}))
            was=getattr(historical.question,key)
            try:
                object.__setattr__(historical.question,key,val)
                run("same due question mutated")
            finally:
                object.__setattr__(historical.question,key,was)
        sc=historical.question.scope
        for key,val in (("profile","fixture_other_profile"),("historical_fixture_step",55),("revision",2),
                        ("generation",2),("world_id","lr126:world:foreign"),("fixture","substitute_from_property")):
            run("copied mutated historical scope",q=replace(historical.question,scope=replace(sc,**{key:val})))
            was=getattr(sc,key)
            try:
                object.__setattr__(sc,key,val)
                run("same historical scope mutated")
            finally:
                object.__setattr__(sc,key,was)
        run("new token no book binding",t=B.DueTicket())
        run("alternate complete state cannot rebind object",s=alt)
        run("expired state cannot rebind older question",s=late)
        run("unapproved but equivalent policy object cannot rebind",p=replace(policy))
        for cut,idx in ((early,0),(late,1)):
            ev=cut.journal[idx];before_id=ev.tx_id
            try:
                object.__setattr__(ev,"tx_id","lr126:tx:peer_changed_cut")
                ck("mutated journal remains structurally valid",real_inspect(policy,early) is not None and real_inspect(policy,late) is not None)
                run("historical reader revalidates both exact cut digests",inspections=2)
            finally:
                object.__setattr__(ev,"tx_id",before_id)
        p=P.prepare_draft_test_fixture();sibling=P.prepare_draft_test_fixture()
        cases=("personal","personal_present","joint","household","public","tenant","tenant_before","tenant_end")
        for key in cases:
            hand=p.cases[key]
            new=B.PropertyRead(p.subject,hand.scope,hand.asset,hand.observation,p.reader,hand.permit)
            legacy=previous.PropertyRead(p.subject,hand.scope,hand.asset,hand.observation,p.reader,hand.permit)
            expected=previous.property_view(legacy)
            clean=budgets.copy()
            got=B.property_view(new)
            ck("property only unchanged classifications: "+key,got==expected|{
                "schema":B.SCHEMA,"effects":expected["effects"]|{"is_current_state":False}})
            ck("property route does not read economy: "+key,budgets-clean==Counter(property=1))
            run("property request cannot enter history",q=new)
            run("edited property label cannot enter history",q=got|{"due_id":due,"payer":E.HL,"nominal_units":115})
            for bad in (replace(new,asset="sim126_assumed_garden"),replace(new,reader=sibling.reader),
                        replace(new,scope=replace(new.scope,tick=new.scope.tick+1)),replace(new,permit=None)):
                ck("stale, refused, invented and garden property remains blank",B.property_view(bad)==blank)
                run("stale property request cannot enter history",q=bad)
        ck("step-45 after step-55 is only the same historical label",
           run("after expiry no current read",mode="current")==blank and
           run("after expiry historical label unchanged",out=yes,inspections=2)==history)
        ck("economic labels are ordinary outputs not a future money input",all(
            run("edited/copied historical label is no ticket",t=value)==blank for value in (history,dict(history),{"owner":True,"amount":115})))
        ck("balances journals and budget unchanged",snapshots==tuple(B._state_digest(state) for state in states) and
           all(mapping(s)==initial_funds for s in states) and initial_funds[E.HL]==520 and sum(initial_funds.values())==2990)
        ck("no projection even in valid historical mode",budgets["projections"]==0)
    finally:
        E.inspect,E.project,P.classify_draft=real_inspect,real_project,real_classify
    ck("previous sources and peer freeze unchanged after replay",
       seal(OLD,OLD_SUMS,OLD_MAN,"source-replay.json",OLD_RES)==oh and
       seal(PEER,PEER_SUMS,PEER_MAN,"independent-result.json",PEER_RES)==ph)
    result={
      "schema":"orom.lr126.property-economy-boundary.historical-source-replay/1",
      "verdict":"ONE_PINNED_TOY_HISTORICAL_PAIR_ONLY__CURRENT_AND_ALL_EFFECTS_HELD",
      "lineage":{"prior_manifest":OLD_MAN,"prior_receipt":OLD_RES,"routine_peer_manifest":PEER_MAN,
                 "routine_peer_receipt":PEER_RES,"pin_policy_sha256":B._POLICY_PIN,
                 "pin_early_state_sha256":B._EARLY_PIN,"pin_exclusive_expiry_state_sha256":B._LATER_PIN},
      "groups":dict(CASES),"named_assertions_by_group":dict(COUNTS),"named_assertions":sum(COUNTS.values()),"vectors":sum(CASES.values()),
      "property_rules_unchanged":True,"real_or_current_state_observed":False,"trusted_host_clock":False,
      "old_alternate_and_mixed_case_reproduced":True,"arbitrary_pair_preparation_allowed":False,
      "explicit_historical_repeat_before_and_after_55":True,"current_read_before_or_after_55":False,
      "per_fixture_wallet_balance_unchanged":True,"household_toy_units_unchanged":520,"total_toy_units_unchanged":2990,
      "money_projector_calls_from_boundary":0,"real_money_native_save_UI_service_CI_build_or_public_write":False,
    }
    print(json.dumps(result,sort_keys=True,indent=2))
if __name__=="__main__":main()

