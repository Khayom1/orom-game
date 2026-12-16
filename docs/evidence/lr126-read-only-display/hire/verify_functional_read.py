#!/usr/bin/env python3
"""Supported detached quote display and independent toy due reads only."""
from collections import Counter
from dataclasses import asdict
from hashlib import sha256
from pathlib import Path
from types import ModuleType
import json,sys

ROOT=Path(__file__).resolve().parent
S=ROOT.parent
A=S/"orom-lr126-hire-economy-boundary-v1.1"
O=S/"orom-lr126-hire-economy-boundary"
H=S/"orom-lr126-fictional-hire-transit"
E=S/"orom-lr126-fictional-transaction-oracle-v1.1"
AUTH="39c669e8f33644f3eedb3ade5c0ea287b169f6295d1faeaf606cd690daa37940"
CODE="5e9564c71e9b8409af0601ae83edf84a96148992fff5830cd1105b884b133a69"
REPLAY="f4b7231e2dbf4e682748e727a03f96c82293d32d0f23ab25c86f373f8672c51d"
HARNESS="7e82aecd536d5c68d180f9e30c3606208ef750f7297e98fa03a0cf9b633fb9f2"
SETUP="d19ec103d9fcb3a0f76122362cc2381c3448a3d5dfd99afa11fb16f94265d908"
CHECKS=Counter()
EXAMPLES={}


def check(k,v):
    if not v:raise ValueError(k)
    CHECKS[k]+=1


def read(path,digest,size=None):
    check("exact_direct_fixture_or_source",path.is_file() and path.resolve()==path)
    b=path.read_bytes()
    check("sealed_hash_and_optional_size_match",sha256(b).hexdigest()==digest and (size is None or len(b)==size))
    return b


def mod(p,digest,name):
    b=read(p,digest)
    a=ModuleType(name)
    a.__file__=str(p)
    sys.modules[name]=a
    exec(compile(b,str(p),"exec"),a.__dict__)
    return a


def record(m,result,status,quote=None,due=None):
    rr=asdict(result)
    flags={k:v for k,v in rr.items() if k.startswith("may_")}
    check("exact_detached_output_and_only_correct_display_field",
          type(result) is m.Outcome and result.state==status and result.transport_quote_reference==quote and
          result.preexisting_economy_due_reference==due)
    check("all_seven_result_effect_flags_are_false",len(flags)==7 and all(v is False for v in flags.values()))
    check("result_contains_only_display_fields_and_effect_flags",set(rr)==set(flags)|
          {"state","transport_quote_reference","preexisting_economy_due_reference"})
    return rr


def main():
    author=json.loads(read(A/"freeze-manifest.json",AUTH))
    check("author_exact_scope_and_counts",author["targeted_cases"]==56 and author["targeted_families"]==16 and
          author["old_portable_checks_replayed"]==156 and author["no_native_current_authority"] is True)
    for name,meta in author["files"].items():
        read(A/name,meta["sha256"],meta["bytes"])
    read(A/"replay_quote_issuance.py",HARNESS)
    original=json.loads(read(A/"source-replay.json",REPLAY))
    check("original_receipt_records_exact_full_fixture_outputs_only",original["portable"]["case_count"]==56 and
          original["portable"]["economic_settlement_and_booking"]==0)
    m=mod(A/"hire_economy_read_boundary.py",CODE,"_functional_quote_v11")
    v=mod(O/"verify_hire_economy_boundary.py",SETUP,"_functional_prior_toy_snapshot")
    b=m.bind(read(H/"hire_transit.py",m.HIRE_SHA),read(E/"economy_oracle.py",m.ECON_SHA))
    parts=(read(A/"published-quote-inputs.fixture.json",m.QUOTE_INPUTS),
           read(H/"fictional_service_fixture.json",m.ORIGINAL_HIRE_DATA),
           read(H/"source-replay.json",m.ORIGINAL_HIRE_RECEIPT),
           read(S/"orom-lr117-public-j2/author/driving_contract.py",v.LR117),
           read(S/"orom-lr125-fictional-vehicle-identity/vehicle_identity.py",v.LR125))
    quotes=m.issue_predeclared_quote_cuts(b,*parts)
    check("two_predeclared_detached_displays",len(quotes)==2)
    exp=(("taxi","fictional_per_trip_not_per_person",8,540,563),
         ("minibus","fictional_flat_per_person",9,563,583))
    for issue,expected in zip(quotes,exp):
        name=expected[0]
        r=record(m,m.inspect_quote(b,issue),"hire_quote_reference_only",quote=expected)
        encoded=json.loads(json.dumps(r))
        check("exact_independent_expected_and_author_exact_quote_reference",encoded==original["portable"]["fixed_issued_examples"][name])
        EXAMPLES[name]=encoded["transport_quote_reference"]
    doc=json.loads(parts[0])
    check("predeclared_party_counts_not_live_occupancy",
          doc["cases"]["taxi"]["intent"]["party"]==4 and doc["cases"]["minibus"]["intent"]["party"]==3)
    for ordinary_input in (None,"",{}):
        record(m,m.inspect_quote(b,ordinary_input),"hold_no_issued_exact_quote_cut")
    record(m,m.inspect_quote(None,None),"hold_no_issued_exact_quote_cut")
    for where in (0,1,2):
        missing=parts[:where]+(None,)+parts[where+1:]
        try:
            m.issue_predeclared_quote_cuts(b,*missing)
        except m.Refusal:
            check("missing_source_fixture_input_issues_no_display",True)
            record(m,m.inspect_quote(b,None),"hold_no_issued_exact_quote_cut")
        else:
            check("missing_source_fixture_input_issues_no_display",False)
    # Reuse previous setup snapshots exactly. The independent check only
    # reads them through the detached display boundary, never submits or
    # tests an economic operation. No setup event makes a ledger entry.
    h=b._hire
    plan=h.load_service_fixture(parts[1],h.predeclare_sources(*parts[3:]))
    old=v.Trials(m,b,plan)
    start=(old.now.balances,old.now.journal)
    for name,status,due in (
          ("open_state_unrecognized","hold_due_not_previously_recognized",None),
          ("recognized_before_due","preexisting_independent_toy_due_read_only",("transport",8,"owed_later",540)),
          ("recognized_due_now","preexisting_independent_toy_due_read_only",("transport",8,"owed_now",540))):
        r=record(m,m.existing_due_read(b,*old.fixtures[name]),status,due=due)
        EXAMPLES[name]=r["preexisting_economy_due_reference"]
    pin,_=old.fixtures["recognized_due_now"]
    for p,payload in ((None,None),(pin,None)):
        record(m,m.existing_due_read(b,p,payload),"hold_no_separate_independently_pinned_economy_evidence")
    check("existing_toy_balances_and_zero_entry_setup_unchanged",
          (old.now.balances,old.now.journal)==start and sum(x[1] for x in old.now.balances)==2990 and
          len(old.now.journal)==2 and all(not j.entries for j in old.now.journal))
    out={"schema":"orom.lr126.hire-economy-v1.1-functional-independent-review/1",
         "status":"ACCEPT_PORTABLE_DISPLAY_AND_SEPARATE_TOY_READ_ONLY__NO_CURRENT_SERVICE_OR_RUNTIME",
         "author_manifest_sha256":AUTH,"source_sha256":CODE,"author_receipt_sha256":REPLAY,
         "original_author_checks":56,"original_predecessor_checks":156,"checks":dict(CHECKS),
         "independent_assertions":sum(CHECKS.values()),"examples":EXAMPLES,
         "actual_output_effects":False,"native_ui_or_device_observation":False,
         "transactions_bookings_authorizations_or_world_updates":0}
    print(json.dumps(out,sort_keys=True,indent=2))


if __name__=="__main__":
    main()
