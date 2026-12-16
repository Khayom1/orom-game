#!/usr/bin/env python3
"""Offline independent functional review of the exact LR126 historical toy reader."""
import argparse
import ast
from collections import Counter
from contextlib import redirect_stdout
from dataclasses import replace
from hashlib import sha256
from io import StringIO
from itertools import product
import json
from pathlib import Path
import re
import sys
from types import ModuleType

HERE=Path(__file__).resolve().parent
NEW="orom-lr126-property-economy-boundary-v1.1"
OLD="orom-lr126-property-economy-boundary"
PEER=OLD+"-routine-peer"
REFS={
    NEW:("e5d15e52d81ff38af90d870f4436522cc6f535b2c832b90a4da196142ec48dcd",
         "51088a09524b589bd559e477d9d5e589b41d1f4b6e9e9820d24468a75b920890","source-replay.json",
         "85ec9a544b4b443affcd9d1d28729cbd18b6c6417f4916a5faf339eaaec4b0df"),
    OLD:("4b4e6d485bdb4cc3bcb76088dd91009547b118ae7558b37fd69a74203fc012d0",
         "1e5f28b358cc139471aef33fb433922808cd4b26203515d0e9a1d8f62b0954c1","source-replay.json",
         "ea4c027850fbb8d9f03539f3480f4b07e65bbfa86f0a7291b30ac17afb43269d"),
    PEER:("2981dfbb39703b209013b0d18930ddceb581df7973b84b4341caa7a5e7fe98ca",
          "99d682edb5d08d64be4c1358d8abbb5a7ee79b19d0bb8456720c408194fab9a4","independent-result.json",
          "051ca868a5c7594cad4e9c3a7ebda22e5dbfe6f2b6365f4fe975053361cdfd2d"),
}
DEPS=(
    ("household_scope","orom-lr118-household-public-j2/household_scope.py","78cea7cc534678b03c7ddef97732031598f2610600211582ce4eda914889e721"),
    ("pinned_source","orom-lr118-household-public-j2/pinned_source.py","d6f1f0d3449c24d05a22beef1dfc4d6c55df7b79a4a01fbbe9ff8e2cefa35ade"),
    ("household_graph","orom-lr125-household-graph/household_graph.py","0c850ee3a12806491e2ca889c91acf65ee21815700a9086da2d9368f7e186fd2"),
    ("property_claims","orom-lr126-household-property-claims/property_claims.py","6b915c1ee2f36ab4347cd20fe5fac653cb6fc42aa05f8732a244804f69554d1a"),
)
HIST="historical_fixture_reference"
WIRE="orom.lr126.property-economy-read-separation/2"
CHANNEL="economy_historical_fixture_reference_only"
LABEL="historical_fixture_reference_only"
DUE="lr126:due:utilities"
EXPECTED_PINS=("de6edf3e18ac29f416cec3006ee0acc84869a752195dda215e8d28942ab69bf8",
               "38cc5c6a8fd651476cd1bb16eee7205b9244d7406ea4529df3c6af65e3231392",
               "be35ed553ceecc3aa44e2e47225893f92411f5540068743b246c817cc92acb10")
LABELS={
    "personal":"declared_personal_fixture_only","personal_present":"declared_personal_fixture_only",
    "personal_unknown":"declared_personal_fixture_only","joint":"declared_joint_fixture_only",
    "household":"declared_collective_fixture_only","household_unproved_occupancy":"declared_collective_fixture_only",
    "public":"declared_public_fixture_only","tenant":"declared_tenancy_not_title",
    "tenant_start":"declared_tenancy_not_title","tenant_final_included":"declared_tenancy_not_title",
    "tenant_before":"not_disclosed","tenant_end":"not_disclosed",
}
EFFECTS=("may_create_or_rebind_due","may_change_payer_or_payee","may_change_quorum_or_wallet",
    "may_debit_or_credit","may_mint_or_transfer","may_verify_title_or_tenure","may_read_actual_profile",
    "may_activate_real_or_native_state","host_authority_verified","is_current_state","may_trigger_j4_or_services","may_write_or_save")


def need(ok,why):
    if not ok:
        raise ValueError(why)


def sha(b):
    return sha256(b).hexdigest()


def wire(x):
    return json.dumps(x,ensure_ascii=True,sort_keys=True,allow_nan=False,separators=(",",":"))


def exact(p,expected,size=None):
    p=p.absolute()
    need(p.is_file() and p==p.resolve(strict=True) and 0 < p.stat().st_size < 800000,"not direct frozen bytes "+p.name)
    raw=p.read_bytes()
    need(sha(raw)==expected and (size is None or len(raw)==size),"frozen preimage mismatch "+p.name)
    return raw


class Trace:
    def __init__(self):
        self.count=Counter()
        self.seen=set()
        self.rows=[]
    def same(self,group,case,observed,expected):
        need((group,case) not in self.seen,"trace repeats "+case)
        need(observed==expected,f"{group}/{case}: {observed!r} != {expected!r}")
        self.count[group]+=1
        self.seen.add((group,case))
        self.rows.append((group,case,expected,observed))
    def ok(self,group,case,ok):
        self.same(group,case,bool(ok),True)


def seal(t,at,ref):
    man,sums,res,resh=ref
    mf=json.loads(exact(at/"freeze-manifest.json",man))
    data={}
    for rel,r in mf["files"].items():
        p=Path(rel)
        need(rel==p.as_posix() and not p.is_absolute() and ".." not in p.parts,"relative exact manifest member")
        data[rel]=exact(at/p,r["sha256"],r["bytes"])
    closure={}
    for l in exact(at/"SHA256SUMS",sums).decode("ascii").splitlines():
        m=re.fullmatch(r"([a-f0-9]{64})  (.+)",l)
        need(m is not None and m[2] not in closure,"exact checksum line closure")
        closure[m[2]]=m[1]
    t.ok("provenance",at.name+"_full_checksum_closure",closure=={"freeze-manifest.json":man,**{p:sha(b) for p,b in data.items()}})
    t.ok("provenance",at.name+"_receipt_hash",sha(data[res])==resh)
    return mf,data


def known(name,p,raw):
    need(name not in sys.modules,"do not use prior arbitrary module "+name)
    m=ModuleType(name)
    m.__file__=str(p)
    sys.modules[name]=m
    exec(compile(raw,str(p),"exec"),m.__dict__)
    return m


def audit(t,shared):
    m,new=seal(t,shared/NEW,REFS[NEW])
    _,old=seal(t,shared/OLD,REFS[OLD])
    _,peer=seal(t,shared/PEER,REFS[PEER])
    pins=m["lineage"]
    t.same("provenance","prior_and_review_lineage_exact",
           [pins["prior_manifest"],pins["prior_receipt"],pins["routine_peer_manifest"],pins["routine_peer_receipt"]],
           [REFS[OLD][0],REFS[OLD][3],REFS[PEER][0],REFS[PEER][3]])
    t.same("provenance","old_detached_receipts_not_reaccepted_as_live",
           [json.loads(old["source-replay.json"])["checks"],json.loads(peer["independent-result.json"])["independent_named_assertions"]],
           [189,690])
    for name,rel,digest in DEPS:
        known(name,shared/rel,exact(shared/rel,digest))
    E=known("economy_oracle",shared/OLD/"public/economy/economy_oracle.py",old["public/economy/economy_oracle.py"])
    P=known("property_claims_v11",shared/OLD/"public/property/property_claims_v11.py",old["public/property/property_claims_v11.py"])
    W=known("boundary",shared/OLD/"boundary.py",old["boundary.py"])
    B=known("_routine_lr126_exact_historical_reader",shared/NEW/"boundary_v11.py",new["boundary_v11.py"])
    R=known("_routine_lr126_exact_author_historical_replay",shared/NEW/"replay_historical.py",new["replay_historical.py"])
    tracked=list(sys.path)
    try:
        with redirect_stdout(StringIO()) as capture:
            R.main()
    finally:
        sys.path[:]=tracked
    source=capture.getvalue().encode("ascii")
    author=json.loads(source)
    t.ok("provenance","562_check_author_replay_byte_exact",source==new["source-replay.json"] and sha(source)==REFS[NEW][3])
    t.same("provenance","author_controls", [author["named_assertions"],author["vectors"],author["money_projector_calls_from_boundary"]],[562,138,0])
    tree=ast.parse(new["boundary_v11.py"])
    prop=lambda a:next(x for x in a.body if isinstance(x,ast.FunctionDef) and x.name=="property_view")
    t.ok("property","property_method_AST_identical",ast.dump(prop(tree))==ast.dump(prop(ast.parse(old["boundary.py"]))))
    calls={(x.func.value.id,x.func.attr) for x in ast.walk(tree) if isinstance(x,ast.Call) and
           isinstance(x.func,ast.Attribute) and isinstance(x.func.value,ast.Name) and x.func.value.id in ("E","P")}
    t.ok("no_effects","only_detached_read_dependencies",calls=={("E","inspect"),("E","policy_sha256"),("P","classify_draft")})
    return E,P,W,B, m, (len(new),len(old),len(peer))


def state_hash(s):
    # Independently reconstruct the exact historical representation from the toy typed values.
    journal=[]
    for e in s.journal:
        due=e.due_terms
        terms=None if due is None else [due.due_id,due.payer,due.payee,due.category,due.units,due.due_step]
        journal.append([e.tx_id,e.revision,e.step,e.action,e.category,e.due_id,list(e.approvers),e.policy_sha256,terms,
                        [[entry.wallet_id,entry.delta] for entry in e.entries]])
    state=[s.world_id,s.generation,s.revision,s.step,s.policy_sha256,[list(x) for x in s.balances],journal]
    return sha(json.dumps(state,ensure_ascii=True,allow_nan=False,separators=(",",":")).encode("ascii"))


def exercise(t,E,P,W,B,manifest):
    policy=E.FIXTURE
    p_hash=E.policy_sha256(policy)
    base=E.initial(policy)
    plans={q.due_id:q for q in policy.approved_due_plans}
    def records(*rows):
        out=[]
        for i,(tx,owed,step) in enumerate(rows,1):
            plan=plans[owed]
            out.append(E.Event("lr126:tx:"+tx,i,step,"recognize_due",plan.category,plan.due_id,
                               tuple(policy.registrar_ids),(),p_hash,replace(plan)))
        return E.State(base.world_id,base.generation,len(out),out[-1].step,tuple(base.balances),tuple(out),p_hash)
    n0=("bond_prior_note",DUE,45); n1=("bond_future_cut","lr126:due:transport",55)
    early,late=records(n0),records(n0,n1)
    ep,lp=state_hash(early),state_hash(late)
    ms=manifest["lineage"]
    t.same("pinned_history","independent_preimages_match_author_exact_three",
           [p_hash,ep,lp],[ms["pin_policy_sha256"],ms["pin_early_state_sha256"],ms["pin_exclusive_expiry_state_sha256"]])
    t.same("pinned_history","independent_policy_early_expiry_sha_pins",(p_hash,ep,lp),EXPECTED_PINS)
    t.ok("pinned_history","exact_pair_is_distinct_object_from_its_own_late_prefix_but_equal_values",
         early.journal==late.journal[:1] and early.journal[0] is not late.journal[0])
    altn0=("peer_normal_other_note",DUE,45)
    upper=(
        ("pinned_exact_early",early),("reconstructed_exact_early",records(n0)),
        ("ordinary_alt_early",records(altn0)),("normal_mid_or_outside_step",records(("bond_prior_note",DUE,46))),
        ("wrong_earlier_obligation",records(("bond_prior_note","lr126:due:food_bill",45))),
        ("later_cut_in_early_position",late),("empty_earlier",base),("missing_earlier",None))
    lower=(
        ("original_later",late),("reconstructed_exact_later",records(n0,n1)),
        ("alternate_common_prefix",records(altn0,n1)),("ordinary_alt_later_label",records(n0,("peer_normal_later_note",n1[1],55))),
        ("ordinary_alt_later_due",records(n0,(n1[0],"lr126:due:food_bill",55))),
        ("ordinary_step54",records(n0,(n1[0],n1[1],54))),("ordinary_step56",records(n0,(n1[0],n1[1],56))),
        ("unrelated_short_prefix",records(altn0)),("missing_expiry",None),("empty_expiry",base))
    all_states=[s for _,s in upper+lower if s is not None]
    opening=dict(base.balances)
    t.ok("pinned_history","all_ordinary_alternative_cases_independently_valid_no_new_balances",
         all(E.inspect(policy,s) is not None and dict(s.balances)==opening and all(e.entries==() for e in s.journal) for s in all_states))
    original_states=tuple(state_hash(s) for s in all_states)
    snapshot={}
    pair_counts=Counter()
    miss_counts=Counter()
    for (u,x),(v,y) in product(upper,lower):
        expected=x is not None and y is not None and state_hash(x)==ep and state_hash(y)==lp
        try:
            pair=B._prepare_reference_test_fixture(policy,x,y)
        except ValueError:
            pair=None
        t.same("preparation",u+"__"+v,pair is not None,expected)
        if pair is None:
            miss_counts["missing_input" if x is None or y is None else
                        "inconsistent_prefix" if x.journal!=y.journal[:1] else "other_unpinned_history"]+=1
        else:
            snapshot[(u,v)]=pair
        pair_counts["prepared_fixed_pair" if expected else "not_prepared"]+=1
    t.same("pinned_history","ordinary_complete_pair_matrix",dict(pair_counts),{"prepared_fixed_pair":4,"not_prepared":76})
    old_alt_book,old_alt_records=W._prepare_reference_test_fixture(policy,upper[2][1],lower[2][1])
    old_mix_book,old_mix_records=W._prepare_reference_test_fixture(policy,upper[2][1],late)
    old_fixed_book,old_fixed_records=W._prepare_reference_test_fixture(policy,early,late)
    past=old_fixed_records["at_exclusive_expiry"]
    t.same("pinned_history","exact_old_exclusive_55_was_already_not_disclosed",
           W.due_reference(policy,past.state,past.question,book=old_fixed_book,ticket=past.ticket)["display_label"],
           "not_disclosed")
    for label,b,m in (("alternate_comparison",old_alt_book,old_alt_records),("mixed_comparison",old_mix_book,old_mix_records)):
        k=m["before_expiry"]
        t.same("pinned_history",label+"_previous_behavior_limited_to_old_archive",
               W.due_reference(policy,k.state,k.question,book=b,ticket=k.ticket)["display_label"],
               "previously_recognized_fictional_due_reference_only")

    blank={"schema":WIRE,"channel":"none","display_label":"not_disclosed","detached_only":True,"effects":dict.fromkeys(EFFECTS,False)}
    expected_wire=blank|{"channel":CHANNEL,"display_label":LABEL}
    counters=Counter()
    e_inspect,e_project,p_classify=E.inspect,E.project,P.classify_draft
    def inspect(*a,**kw):
        counters["inspect"]+=1
        return e_inspect(*a,**kw)
    def disabled_projector(*a,**kw):
        counters["project"]+=1
        raise ValueError("this offline reader must not project game state")
    def classify(*a,**kw):
        counters["property"]+=1
        return p_classify(*a,**kw)
    def measured():
        return tuple(counters[k] for k in ("inspect","project","property"))
    def change(b):
        return [new-old for new,old in zip(measured(),b)]
    def ask(b,k,mode=HIST,*,q_not=None,s_not=None,t_not=None,p=policy):
        return B.due_reference(p,k.state if s_not is None else s_not,k.question if q_not is None else q_not,
                               mode=mode,book=b,ticket=k.ticket if t_not is None else t_not)
    E.inspect,E.project,P.classify_draft=inspect,disabled_projector,classify
    modes=(HIST,None,"current","latest","today","live_status","CURRENT","historical","Historical_fixture_reference",
           "historical_fixture_reference ","historical_fixture_reference/2","",True)
    modes_count=Counter()
    sample=None
    try:
        for (u,v),(b,cards) in snapshot.items():
            a,z=cards["historical_step_45"],cards["closed_step_55"]
            for label,k in (("original_45",a),("closed_55",z)):
                b0=measured()
                observed=B.due_reference(policy,k.state,k.question,book=b,ticket=k.ticket)
                t.same("normal_mode",u+"__"+v+"__"+label+"_mode_omitted",observed["channel"],"none")
                t.ok("normal_mode",u+"__"+v+"__"+label+"_no_current_data",observed==blank and change(b0)==[0,0,0])
                for mode in modes:
                    before=measured()
                    output=ask(b,k,mode)
                    good=mode==HIST and k is a
                    need(output==(expected_wire if good else blank) and change(before)==([2,0,0] if good else [0,0,0]),
                         "ordinary exact historical mode matrix")
                    modes_count["historical_label" if good else "uniform_blank_prelookup"]+=1
                    if good and sample is None:
                        sample=output
            b0=measured()
            sequence=(ask(b,a),ask(b,z),ask(b,a,"latest"),ask(b,a))
            t.ok("normal_mode",u+"__"+v+"_past_output_after_55_still_never_current",
                 sequence==(expected_wire,blank,blank,expected_wire) and change(b0)==[4,0,0])
        t.same("normal_mode","all_normal_serial_label_cases",dict(modes_count),{"historical_label":4,"uniform_blank_prelookup":100})
        t.ok("no_effects","response_contains_only_historical_text_and_false_effect_flags",
             sample==expected_wire and len(sample["effects"])==12 and
             json.loads(wire(sample))==sample and not set(sample)&{"profile","payer","payee","amount","journal","balance"} and
             not any(x in wire(sample) for x in ("lr126:due:","lr126:actor:","lr126:wallet:","bond_prior_note","115")))
        xs=list(snapshot.items())
        for (name_a,(b,a)),(name_z,(c,z)) in product(xs,repeat=2):
            if name_a==name_z:
                continue
            q=a["historical_step_45"]
            r=z["historical_step_45"]
            b0=measured()
            out=ask(b,r)
            t.ok("normal_mode",str(name_a)+"__"+str(name_z)+"_sibling_card_not_same_reference",
                 out==blank and change(b0)==[0,0,0] and q is not r)
        b,cards=snapshot[("pinned_exact_early","original_later")]
        a,z=cards["historical_step_45"],cards["closed_step_55"]
        for k,kw in (("no_prepared_book",{"ticket":a.ticket}),("no_card_ticket",{"book":b})):
            b0=measured()
            omitted=B.due_reference(policy,a.state,a.question,mode=HIST,**kw)
            t.ok("normal_mode",k+"_explicit_history_is_still_blank",omitted==blank and change(b0)==[0,0,0])
        for name, sub in (("not_the_bound_policy",{"p":replace(policy)}),
                          ("content_equal_separate_cut",{"s_not":records(n0)}),
                          ("valid_later_cut_for_earlier_card",{"s_not":late}),
                          ("same_value_new_question",{"q_not":replace(a.question)}),
                          ("current_result_wire",{"q_not":blank}),
                          ("historical_result_wire",{"q_not":sample})):
            b0=measured()
            t.ok("normal_mode",name,ask(b,a,**sub)==blank and change(b0)==[0,0,0])

        current=P.prepare_draft_test_fixture()
        other=P.prepare_draft_test_fixture()
        for name,label in LABELS.items():
            k=current.cases[name]
            args=(current.subject,k.scope,k.asset,k.observation,current.reader,k.permit)
            expected_property=blank if label=="not_disclosed" else blank|{"channel":"property_reference_only","display_label":label}
            b0=measured()
            old=W.property_view(W.PropertyRead(*args))
            got=B.property_view(B.PropertyRead(*args))
            t.ok("property",name+"_same_classification_under_wire_v2",
                 got==expected_property and old["display_label"]==got["display_label"] and old["channel"]==got["channel"] and
                 got["effects"]==old["effects"]|{"is_current_state":False} and change(b0)==[0,0,2])
            refused=(replace(B.PropertyRead(*args),reader=other.reader),
                     replace(B.PropertyRead(*args),asset="sim126_garden_common"),
                     replace(B.PropertyRead(*args),scope=replace(k.scope,tick=k.scope.tick+1)))
            for j,q in enumerate(refused):
                before=measured()
                t.ok("property",name+"_other_time_or_property_reference_"+str(j),B.property_view(q)==blank and change(before)==[0,0,1])
            b0=measured()
            t.ok("property",name+"_cross_display_is_not_another_domain",
                 B.property_view(sample)==blank and ask(b,a,q_not=got)==blank and change(b0)==[0,0,0])

        output_mutable_copy=json.loads(wire(sample))
        output_mutable_copy["display_label"]="now"
        output_mutable_copy["effects"]["is_current_state"]=True
        output_mutable_copy["effects"]["may_debit_or_credit"]=True
        t.ok("no_effects","editing_a_local_display_copy_does_not_affect_next_read",
             ask(b,a)==expected_wire and ask(b,a,"current")==blank and B.property_view(output_mutable_copy)==blank)
        t.same("no_effects","detached_reader_calls_no_game_state_projector",counters["project"],0)
    finally:
        E.inspect,E.project,P.classify_draft=e_inspect,e_project,p_classify
    t.ok("no_effects","all_canonical_and_alternative_preimages_unchanged",
         tuple(state_hash(s) for s in all_states)==original_states and
         all(s.balances==base.balances and dict(s.balances)==opening for s in all_states))
    t.ok("no_effects","fixed_toy_wallets_unchanged_and_not_in_output",
         opening=={E.HL:520,E.HS:120,E.AL:240,E.AS:90,E.BL:170,E.PV:1850} and sum(opening.values())==2990)
    return {"prepared_pair_classes":dict(pair_counts),"ordinary_preparation_denials":dict(miss_counts),
            "historical_vs_current_mode_controls":dict(modes_count),"property_fixture_cards_preserved":len(LABELS),
            "exact_pinned_state_hashes":[ep,lp],"boundary_projection_calls":counters["project"],
            "fixture_tuple_changed":False,"historic_label_can_claim_current":False,"trusted_clock_or_game_effect_applied":False}


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--shared",type=Path,required=True)
    ap.add_argument("--table",action="store_true")
    arg=ap.parse_args()
    need(sys.flags.isolated and sys.dont_write_bytecode,"use isolated Python -IB or -IOB")
    shared=arg.shared.absolute()
    t=Trace()
    E,P,W,B,m,files=audit(t,shared)
    observed=exercise(t,E,P,W,B,m)
    for d,ref in REFS.items():
        exact(shared/d/"freeze-manifest.json",ref[0])
        exact(shared/d/ref[2],ref[3])
        t.ok("provenance",d+"_manifest_and_receipt_unchanged_after_reader",True)
    result={"schema":"orom.lr126.historical-property-economy-independent-functional-review/1",
            "verdict":"PASS_EXACT_OFFLINE_FICTIONAL_HISTORY_ONLY__CURRENT_AND_ALL_EFFECTS_HELD",
            "author_manifest":REFS[NEW][0],"author_receipt":REFS[NEW][3],"author_replayed_assertions":562,"author_replayed_vectors":138,
            "prior_and_review_archives_preserved":True,"verified_frozen_member_counts":dict(zip((NEW,OLD,PEER),files)),
            "independent_assertions":len(t.rows),"independent_assertions_by_scope":dict(t.count),
            "observations":observed,"real_money_real_finance_security_testing_native_CI_APK_public_or_previous_writes":False,
            "rows":t.rows}
    if arg.table:
        print("scope\tcase\texpected\tobserved")
        for a,b,c,d in t.rows:
            print(a+"\t"+b+"\t"+wire(c)+"\t"+wire(d))
    else:
        print(json.dumps(result,sort_keys=True,indent=2,ensure_ascii=True,allow_nan=False))


if __name__=="__main__":
    try:
        main()
    except (ValueError,TypeError,AttributeError,IndexError,KeyError,OSError) as error:
        print("HOLD:",str(error),file=sys.stderr)
        raise SystemExit(2)
