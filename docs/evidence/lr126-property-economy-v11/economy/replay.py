#!/usr/bin/env python3
"""Disconnected fictional transaction-oracle acceptance trace; no accounts or storage."""
from collections import Counter
from dataclasses import replace
from hashlib import sha256
import json
from pathlib import Path
import runpy
import sys

OWNER="2aed6ee715ea7a3493eea49c9a150a5e0c33dc00"
OWNER_BLOB="aa94e918209e43b6ee9653d4a6bbe64ed39283ce"
COUNT=Counter()
NAMES=[]
TRACE=[]

def check(ok,why,group):
    if not ok:raise ValueError(why)
    COUNT[group]+=1
    NAMES.append([group,why])

def main():
    if not sys.flags.isolated or not sys.dont_write_bytecode:raise SystemExit("requires -IB or -IOB")
    m=runpy.run_path(str(Path(__file__).resolve().parent/"economy_oracle.py"),run_name="detached_budget")
    d=lambda k:m[k]
    policy=d("FIXTURE"); initial=d("initial")(policy)
    A,B,C,P,Q=(d(x) for x in ("A","B","C","P","Q"))
    AL,AS,BL,HL,HS,PV=(d(x) for x in ("AL","AS","BL","HL","HS","PV"))
    wage="lr126:due:wages"; food="lr126:due:food_bill"; util="lr126:due:utilities"
    transport="lr126:due:transport"; maintenance="lr126:due:maintenance"; care="lr126:due:care_budget"
    officials=(P,Q); household=(A,C)
    total=sum(w.opening_units for w in policy.wallets)
    def req(s,name,action,step,approvers,due=None,payer=None,payee=None,units=0,**overrides):
        row=dict(expected_state=s,world_id=s.world_id,generation=s.generation,expected_revision=s.revision,
                 tx_id="lr126:tx:"+name,step=step,action=action,approvers=approvers,due_id=due,
                 payer=payer,payee=payee,units=units,expected_policy_sha256=s.policy_sha256,
                 due_terms=next((v for v in policy.approved_due_plans if v.due_id==due),None))
        return d("Intent")(**(row|overrides))
    def rec(s,name,due,step=1,approvers=officials):
        return req(s,name,"recognize_due",step,approvers,due)
    def pay(s,name,due,payer,payee,amount,step,approvers):
        return req(s,name,"settle_due",step,approvers,due,payer,payee,amount)
    def direct(s,name,op,payer,payee,amount,step,approvers):
        return req(s,name,op,step,approvers,None,payer,payee,amount)
    def invariants(state,group="conservation"):
        numbers=dict(state.balances)
        check(d("inspect")(policy,state) is not None and sum(numbers.values())==total
              and all(type(z) is int and z>=0 for z in numbers.values()),
              "every reachable cut conserves original finite funded units",group)
        for event in state.journal:
            if event.action=="recognize_due":
                check(event.entries==(),"recognition creates a due but no money",group)
            else:
                x,y=event.entries
                check(x.wallet_id!=y.wallet_id and x.delta<0 and y.delta>0 and x.delta+y.delta==0,
                      "independent two-entry invariant",group)
        return numbers
    def run(s,commands,group="positive"):
        q=tuple(commands)
        out=d("project")(policy,s,q)
        check(out.status=="candidate" and out.detached_only is True and out.state.revision==s.revision+1
              and len(out.accepted_events)==len(q),"valid atomic "+",".join(x.action for x in q),group)
        check(out.state.journal[:len(s.journal)]==s.journal and
              out.state.journal[len(s.journal):]==out.accepted_events,
              "old journal immutable, both entries appended together",group)
        invariants(out.state)
        return out.state
    def held(s,qs,why,group="refusal"):
        out=d("project")(policy,s,qs)
        check(out.status=="hold" and out.state is s and not out.accepted_events and out.reason==why,why,group)
        return out
    def owes(s):
        return {key:(category,units,status,step) for key,category,units,status,step in d("unsettled")(policy,s)}
    b0=invariants(initial)
    check(total==2990 and len(initial.balances)==6 and initial.revision==0 and initial.step==0 and
          d("unsettled")(policy,initial)==(),"one explicit, nonuniform seed for six synthetic wallets","base")
    check({x.kind for x in policy.wallets}=={"personal","household","public"} and
          all(x.quorum==1 for x in policy.wallets if x.kind=="personal") and
          all(x.quorum==2 for x in policy.wallets if x.kind in ("household","public")),
          "wallet scope and approval types are distinct, not interchangeable","base")

    for proposal in (d("invent_preview")("possible_job",2000),d("invent_preview")("possible_asset",4000),
                     d("invent_preview")("possible_gift",300),d("invent_preview")("possible_service",700)):
        check(proposal is not None and not proposal.changes_balance and not proposal.role_or_service_authorized,
              "hypothetical opportunity or holding isn't currency","proposal")
        held(initial,(proposal,),"invalid_typed_intent_batch","proposal")
    for action in ("mint","credit_only","debit_only","wager","buy_token","run_real_charge","merge_household_wallets"):
        z=req(initial,"bad_auth",action,0,(A,),None,AL,BL,1)
        held(initial,(z,),"invalid_typed_intent_batch","proposal")
    for policy0 in (replace(policy,wallets=(policy.wallets[0],)*6),
                    replace(policy,wallets=tuple(replace(w,opening_units=10**8) for w in policy.wallets)),
                    replace(policy,wallets=tuple(replace(w,approvers=(C,)) if w.wallet_id==AL else w for w in policy.wallets)),
                    replace(policy,approved_due_plans=policy.approved_due_plans+(policy.approved_due_plans[0],)),
                    replace(policy,support_links=((PV,AL),)),replace(policy,generation=True)):
        check(d("initial")(policy0) is None,"invalid fixture registry never creates a balance","base")

    w=rec(initial,"record_wages",wage,10)
    f=rec(initial,"record_food",food,10)
    for row in ((w,), (f,)):
        alt=d("project")(policy,initial,row)
        check(alt.status=="candidate" and alt.state.balances==initial.balances and
              alt.state.journal[0].entries==(),"recognized obligation doesn't mint funds","obligation")
    combined=d("project")(policy,initial,(w,f));flipped=d("project")(policy,initial,(f,w))
    check(combined==flipped and combined.status=="candidate" and combined.state.revision==1,
          "disjoint due recognition order-independent at one cut","atomic")
    accrued=combined.state
    check(owes(accrued)[wage]==("wages",300,"owed_later",40) and
          owes(accrued)[food]==("food",85,"owed_later",35),"owed-now and future tracking don't modify holdings","obligation")
    held(initial,(rec(initial,"pretend_work","lr126:due:unknown"),),"unapproved_due_or_nonempty_recognition_post","obligation")
    held(initial,(rec(initial,"only_a_claim",wage,10,(A,)),),"unapproved_due_or_missing_registrar","obligation")
    held(initial,(replace(w,units=300),),"unapproved_due_or_nonempty_recognition_post","obligation")
    held(initial,(pay(initial,"pre_record_wage",wage,PV,AL,20,40,officials),),"due_not_previously_recognized","obligation")
    held(initial,(rec(initial,"same_cut_wage_record",wage,40),
                  pay(initial,"same_cut_wage_payment",wage,PV,AL,20,40,officials)),
         "due_not_previously_recognized","obligation")
    held(accrued,(rec(accrued,"record_again",wage,11),),"already_recognized_due","obligation")
    held(accrued,(pay(accrued,"early",wage,PV,AL,12,39,officials),),"obligation_not_yet_due","obligation")
    held(accrued,(pay(accrued,"wrong_payee",wage,PV,BL,12,40,officials),),"wrong_exact_due_payment_route","obligation")
    held(accrued,(pay(accrued,"wrong_payer",wage,HL,AL,12,40,officials),),"wrong_exact_due_payment_route","obligation")
    held(accrued,(pay(accrued,"not_authorized",wage,PV,AL,12,40,(A,)),),"payer_wallet_approval_missing_or_wrong_kind","auth")
    held(accrued,(pay(accrued,"public_single",wage,PV,AL,12,40,(P,)),),"payer_wallet_approval_missing_or_wrong_kind","auth")
    held(accrued,(pay(accrued,"other_household_approver",food,HL,BL,20,40,(A,B)),),"payer_wallet_approval_missing_or_wrong_kind","auth")
    held(accrued,(pay(accrued,"one_household_approver",food,HL,BL,20,40,(C,)),),"payer_wallet_approval_missing_or_wrong_kind","auth")
    held(accrued,(pay(accrued,"duplicate_approver",food,HL,BL,20,40,(A,A)),),"invalid_typed_intent_batch","auth")

    mid=run(accrued,[pay(accrued,"first_wage",wage,PV,AL,120,40,officials),
                     pay(accrued,"food_paid",food,HL,BL,85,40,household)])
    check(owes(mid)[wage]==("wages",180,"owed_now",40) and owes(mid)[food]==("food",0,"settled",35),
          "partial wage and full expense preserve exact balances due","obligation")
    check(dict(mid.balances)|{}=={**b0,PV:b0[PV]-120,AL:b0[AL]+120,HL:b0[HL]-85,BL:b0[BL]+85},
          "disjoint two-payment atomic debit and credit exact amounts","atomic")
    held(mid,(pay(mid,"first_wage",wage,PV,AL,20,40,officials),),"duplicate_or_replayed_transaction_id","atomic")
    held(mid,(pay(mid,"food_paid_again",food,HL,BL,1,41,household),),"settlement_exceeds_owed_units","obligation")
    held(mid,(pay(mid,"overpay",wage,PV,AL,181,41,officials),),"settlement_exceeds_owed_units","obligation")
    a=pay(mid,"same_asset_one",wage,PV,AL,140,41,officials)
    b=pay(mid,"same_asset_two",wage,PV,AL,140,41,officials)
    held(mid,(a,b),"overlapping_wallets_or_obligation","atomic")
    held(mid,(a,a),"duplicate_or_replayed_transaction_id","atomic")
    r1=d("project")(policy,mid,(a,));r2=d("project")(policy,mid,(b,))
    check(r1.status==r2.status=="candidate" and r1.state!=r2.state and r1.state.revision==r2.state.revision,
          "separate projections don't select a host winner","atomic")
    held(r1.state,(b,),"stale_or_foreign_current_ledger","atomic")
    held(mid,(replace(a,expected_state=replace(mid)),),"stale_or_foreign_current_ledger","atomic")
    for q1 in (replace(a,expected_revision=True),replace(a,units=True),replace(a,units=20.0),replace(a,units=-1),
               replace(a,due_id=0),replace(a,approvers=[P,Q]),replace(a,approvers=(Q,P)),
               replace(a,tx_id="lr126:tx:UPPER")):
        held(mid,(q1,),"invalid_typed_intent_batch","types")
    for q1 in (replace(a,expected_revision=0),replace(a,generation=2),replace(a,world_id="lr126:world:other_fixture")):
        held(mid,(q1,),"stale_or_foreign_current_ledger","atomic")
    held(mid,(replace(a,step=39),),"nonmonotonic_or_excessive_fixture_time","time")
    held(mid,(replace(a,step=401),),"nonmonotonic_or_excessive_fixture_time","time")
    held(mid,(replace(a,step=41),rec(mid,"disjoint_time",maintenance,42)),"nonmonotonic_or_excessive_fixture_time","time")

    # A journal event with a partial failure must be entirely discarded.
    good=direct(mid,"a_valid_reserve","reserve_move",AL,AS,18,42,(A,))
    bad=direct(mid,"z_invalid_reserve","reserve_move",HL,HS,30,42,(A,))
    held(mid,(good,bad),"payer_wallet_approval_missing_or_wrong_kind","atomic")
    check(dict(mid.balances)[AS]==b0[AS] and all(e.tx_id!=good.tx_id for e in mid.journal),
          "a later batch refusal discards earlier temporary entries too","atomic")
    held(mid,(direct(mid,"foreign_reserve","reserve_move",AL,HS,4,43,(A,)),),
         "reserve_move_must_stay_with_same_holder","auth")
    held(mid,(direct(mid,"public_reserve","reserve_move",PV,AS,4,43,officials),),
         "reserve_move_must_stay_with_same_holder","auth")
    held(mid,(direct(mid,"unlisted_support","family_support",BL,HL,4,43,(B,)),),
         "no_explicit_fictional_support_link","auth")
    held(mid,(direct(mid,"kinship_is_not_permission","family_support",AL,HL,4,43,(C,)),),
         "payer_wallet_approval_missing_or_wrong_kind","auth")
    held(mid,(direct(mid,"same_wallet","reserve_move",AL,AL,4,43,(A,)),),
         "unbalanced_or_incomplete_entries","atomic")
    reserve=run(mid,[good,direct(mid,"house_reserve","reserve_move",HL,HS,30,42,household)])
    check(dict(reserve.balances)[AS]==b0[AS]+18 and dict(reserve.balances)[HS]==b0[HS]+30,
          "personal reserve and joint reserve remain separate and conserved","auth")
    short=run(reserve,[direct(reserve,"pocket_to_empty","reserve_move",AL,AS,dict(reserve.balances)[AL],50,(A,))])
    short=run(short,[rec(short,"register_transport_short",transport,61)])
    held(short,(pay(short,"unfunded_fare",transport,AL,PV,60,61,(A,)),),"insufficient_funded_units","obligation")
    check(owes(short)[transport][1:3]==(60,"owed_now") and dict(short.balances)[AL]==0,
          "shortfall is an outstanding expense, not automatic credit, overdraft or erasure","obligation")

    complete=run(reserve,[pay(reserve,"finish_wages",wage,PV,AL,180,54,officials)])
    check(owes(complete)[wage][1:3]==(0,"settled"),"obligation closes only when exact balance is paid","obligation")
    s=run(complete,[rec(complete,"register_utility",util,59)])
    s=run(s,[pay(s,"utility_bill",util,HL,PV,115,60,household)])
    s=run(s,[rec(s,"register_maintenance",maintenance,62),rec(s,"register_transport",transport,62)])
    s=run(s,[pay(s,"maintenance_paid",maintenance,HL,BL,155,80,household),
             pay(s,"transport_paid",transport,AL,PV,60,80,(A,))])
    s=run(s,[rec(s,"register_care_budget_not_service",care,85)])
    s=run(s,[pay(s,"care_budget_paid",care,AL,PV,75,86,(A,))])
    s=run(s,[direct(s,"contribute_to_fixture_house","family_support",AL,HL,30,90,(A,))])
    s=run(s,[direct(s,"support_from_fixture_house","family_support",HL,BL,25,91,household)])
    s=run(s,[direct(s,"draw_own_reserve","reserve_move",AS,AL,18,92,(A,))])
    check(all(v[1]==0 for v in owes(s).values()),"all six distinct recognized obligations fully settled in reference trace","obligation")
    check(dict(s.balances)=={AL:375,AS:90,BL:435,HL:140,HS:150,PV:1800},
          "independent end-of-trace per-wallet arithmetic","conservation")
    expected_journal=d("inspect")(policy,s)[1]
    check(expected_journal[0]==dict(s.balances) and expected_journal[4:]==(s.revision,s.step),
          "full journal reconstruction agrees on both money and cut","integrity")

    first_money=next(i for i,e in enumerate(s.journal) if e.entries)
    e=s.journal[first_money]
    a0,b1=e.entries
    for replacement in (replace(e,entries=(a0,)),replace(e,entries=(a0,replace(b1,delta=b1.delta+1))),
                        replace(e,entries=(replace(a0,delta=True),b1)),replace(e,entries=(a0,replace(b1,wallet_id=a0.wallet_id))),
                        replace(e,step=e.step+MAXSTEP(d)),replace(e,revision=0),replace(e,approvers=(A,)),
                        replace(e,category="mint"),replace(e,tx_id=s.journal[0].tx_id)):
        invalid=replace(s,journal=s.journal[:first_money]+(replacement,)+s.journal[first_money+1:])
        check(d("inspect")(policy,invalid) is None,"forged journal or one-sided posting fails exact audit","integrity")
        out=d("project")(policy,invalid,(req(invalid,"valid_form","family_support",95,(A,),None,AL,HL,1),))
        check(out.status=="hold" and out.state is None and out.accepted_events==(),
              "no action follows invalid current accounting","integrity")
    correct=list(s.balances)
    forged=tuple((w,units+(1 if w==AL else -1 if w==BL else 0)) for w,units in correct)
    check(d("inspect")(policy,replace(s,balances=forged)) is None,
          "same total alone cannot hide phantom balance movement","integrity")
    check(d("inspect")(policy,replace(s,balances=tuple(reversed(s.balances)))) is None,
          "canonical wallet ordering and complete ledger give reproducible readback","integrity")

    # Repeated passive fixture cycles exercise fairness/bounded budget math
    # without claiming runtime or scheduling native actors.
    cycle=s
    for j in range(1,7):
        q1=direct(cycle,"reserve_in_"+str(j),"reserve_move",AL,AS,j,92+j*10,(A,))
        cycle=run(cycle,[q1],group="bounded_cycles")
        q2=direct(cycle,"reserve_out_"+str(j),"reserve_move",AS,AL,j,92+j*10+1,(A,))
        cycle=run(cycle,[q2],group="bounded_cycles")
        check(cycle.balances==s.balances,"repeated cycle doesn't mint or drain wealth","bounded_cycles")
        TRACE.append([j,cycle.revision,cycle.step])
    # Cap test uses real valid rebalance journals before reaching the bounded
    # max; all are local ephemeral fixtures. No silent pruning occurs.
    for j in range(d("MAX_EVENTS")-len(cycle.journal)):
        from_,to=(AL,AS) if j%2==0 else (AS,AL)
        q=direct(cycle,"cap_"+str(j),"reserve_move",from_,to,1,cycle.step,(A,))
        out=d("project")(policy,cycle,(q,))
        check(out.status=="candidate" and sum(v for _,v in out.state.balances)==total,
              "every bounded accumulation preserves funds","display_capacity")
        cycle=out.state
    held(cycle,(direct(cycle,"after_cap","reserve_move",AL,AS,1,cycle.step,(A,)),),
         "fixture_journal_capacity","display_capacity")
    check(len(cycle.journal)==d("MAX_EVENTS") and d("inspect")(policy,cycle) is not None,
          "full ledger stays exactly bounded and read-only usable","display_capacity")

    report=dict(schema="orom.lr126.fictional-double-entry-offline-replay/1",
       classification="DETACHED_FICTIONAL_TRANSACTION_ORACLE__INDEPENDENT_NATIVE_AND_INTEGRATION_HOLD",
       owner_commit=OWNER,owner_ledger_blob=OWNER_BLOB,recorded_case_counts=dict(sorted(COUNT.items())),
       assertion_count=sum(COUNT.values()),trace_hash=sha256(json.dumps(NAMES,separators=(",",":")).encode()).hexdigest(),
       invented_wallets=len(policy.wallets),wallet_kinds=sorted({z.kind for z in policy.wallets}),approved_fixture_dues=len(policy.approved_due_plans),
       explicit_opening_fictional_units=total,cumulative_fictional_units=sum(dict(s.balances).values()),
       settlement_categories=sorted(d0.category for d0 in policy.approved_due_plans),
       exact_reference_cut_summary={"revision":s.revision,"step":s.step,"event_count":len(s.journal),"amount_preserved":True},
       repeated_closed_cycle_trace=TRACE,money_or_real_account_or_payment=False,private_data_or_asset_writes=False,
       shared_ui_or_stock_or_native=False,transfer_or_install_authority=False,independent_review_pending=True)
    print(json.dumps(report,sort_keys=True,indent=2))

def MAXSTEP(m):
    return m("MAX_STEP_ADVANCE")+1
if __name__=="__main__":
    main()

