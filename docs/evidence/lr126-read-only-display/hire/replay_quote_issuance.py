#!/usr/bin/env python3
"""Narrow LR126 successor: prove issued original quote cuts, preserve the separate due reader."""
from collections import Counter
from copy import copy
from dataclasses import asdict,fields,replace
from hashlib import sha1,sha256
import importlib.util
import json
from pathlib import Path
import subprocess,sys

HERE=Path(__file__).resolve().parent
S=HERE.parent
OLD=S/"orom-lr126-hire-economy-boundary"
HIRE=S/"orom-lr126-fictional-hire-transit"
ECON=S/"orom-lr126-fictional-transaction-oracle-v1.1"
OLD_M="0a29202b5f75f9295a49010801e8e319021a12d08fb372eac13773bb56f7e75d"
OLD_R="efe37d8c758e0f1c37c5e4bc2c098d10a692e3e495887e2c1cda26eeb3c5e9e0"
OLD_C="57b2651125881af2f33de3441d4a95e6331f58d373ba5d4b591ac3804bf21fe9"
OLD_V="d19ec103d9fcb3a0f76122362cc2381c3448a3d5dfd99afa11fb16f94265d908"
SOURCE="5e9564c71e9b8409af0601ae83edf84a96148992fff5830cd1105b884b133a69"
READBACK="e896cc7ec9d73acd180e00331d3db467bd099b85bf89d5c87bd088d240137b99"
INPUTS="24fd6443508f96e66648a6a11bbd09f39494f6adbe5bcbaf27ff45abc50d4738"
NO="hold_no_issued_exact_quote_cut"
CHANGE="hold_original_issued_quote_receipt_mismatch"
OK="hire_quote_reference_only"

def need(x,n):
    if not x:raise ValueError(n)

def sha(b):return sha256(b).hexdigest()

def read(p,h=None):
    need(p.is_file() and p.resolve()==p.absolute() and p.stat().st_size<1_000_000,"exact local file")
    b=p.read_bytes()
    need(h is None or sha(b)==h,"file SHA "+p.name)
    return b

def load(p,h,name):
    read(p,h)
    s=importlib.util.spec_from_file_location(name,p)
    a=importlib.util.module_from_spec(s);sys.modules[s.name]=a;s.loader.exec_module(a)
    return a

def check_source():
    old=json.loads(read(OLD/"freeze-manifest.json",OLD_M))
    need(set(old["files"])|{"freeze-manifest.json","SHA256SUMS"}=={x.name for x in OLD.iterdir()} and
         all(len(read(OLD/n,v["sha256"]))==v["bytes"] for n,v in old["files"].items()),"immutable author v1")
    earlier=read(OLD/"hire_economy_read_boundary.py",OLD_C)
    now=read(HERE/"hire_economy_read_boundary.py",SOURCE)
    tail=b"@dataclass(frozen=True,slots=True,eq=False)\nclass DuePin:"
    need(earlier.count(tail)==now.count(tail)==1 and earlier.split(tail)[1]==now.split(tail)[1],
         "separate independently pinned economy due read implementation unchanged byte for byte")
    rath=subprocess.run([sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(OLD/"verify_hire_economy_boundary.py")],
                        cwd=OLD,capture_output=True,check=True,timeout=35)
    need(rath.stdout==read(OLD/"source-replay.json",OLD_R) and not rath.stderr,"exact existing 156 controls replay")
    return old["files"]

def replay_published_inputs(m,blob):
    proof=json.loads(read(HERE/"published-input-source-readback.json",READBACK))
    raw=read(HIRE/"verify_hire_transit.py",m.ORIGINAL_HIRE_VERIFIER)
    need(proof["commit"]==m.HIRE and proof["sha256"]==sha(raw) and proof["bytes"]==len(raw) and
         sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()==proof["github_blob"],"direct exact published input extraction verifier")
    orig=load(HIRE/"verify_hire_transit.py",m.ORIGINAL_HIRE_VERIFIER,"_lr126_v11_original_published_hire_test")
    oldH,prior,_,rows=orig.load()
    saved={}
    receipt=json.loads(read(HIRE/"source-replay.json",m.ORIGINAL_HIRE_RECEIPT))
    class Extract(orig.Trials):
        def out(self,label,mode,want,*,q=None,cut=None,p=None,init=None,terminal=None,expect=None,**kw):
            response=super().out(label,mode,want,q=q,cut=cut,p=p,init=init,terminal=terminal,expect=expect,**kw)
            if ((label=="taxi is per synthetic trip not per passenger" and q.party==4) or
                label=="minibus flattened fare per person and ordered timetable"):
                ref=self.fixture if p is None else p
                c=self.cut(510,ref) if cut is None else cut
                a=self.observation(mode,c,**kw) if init is None else init
                b=replace(a,phase="terminal") if terminal is None else terminal
                view=lambda x:{y.name:getattr(x,y.name) for y in fields(x) if y.name not in ("plan","cut")}
                saved[mode]={"cut":view(c),"intent":asdict(q),"initial":view(a),"terminal":view(b)}
                need(response==receipt["portable"]["examples"][mode],"actual original fixture receipt")
            return response
    Extract(oldH,prior,rows).direct()
    need(saved==json.loads(blob)["cases"] and set(saved)=={"taxi","minibus"},"exact original named source cases and two readbacks")
    return saved


class Cases:
    def __init__(self,m,o,b,parts):
        self.m=m;self.o=o;self.b=b;self.parts=parts
        self.tests=Counter();self.states=Counter();self.old_accept=0
    def issue(self):
        return self.m.issue_predeclared_quote_cuts(self.b,*self.parts)
    def check(self,k,r,why,q=None,d=None):
        need(r.state==why and r.transport_quote_reference==q and r.preexisting_economy_due_reference==d,
             k+" got "+repr(r))
        out=asdict(r); flags={x:v for x,v in out.items() if x.startswith("may_")}
        need(len(flags)==7 and not any(v is not False for v in flags.values()) and
             set(out)==set(flags)|{"state","transport_quote_reference","preexisting_economy_due_reference"} and
             all(n not in json.dumps(out) for n in ("lr126:wallet:","lr126:due:","lr126:operator:","lr125:vehicle:")),
             "fixed output no rights or identities")
        self.tests[k]+=1;self.states[why]+=1
        return out
    def refused(self,k,fn):
        try:fn()
        except self.m.Refusal:
            self.tests[k]+=1;self.states["hold_no_issuance_for_unpinned_source"]+=1
        else:raise ValueError("unexpected issued quote for "+k)
    def batch(self):
        m,o,b=self.m,self.o,self.b
        fixture,reject=None,NO
        taxi,minibus=self.issue()
        output={
         "taxi":self.check("issued exact original source taxi quote",m.inspect_quote(b,taxi),OK,
                           ("taxi","fictional_per_trip_not_per_person",8,540,563)),
         "minibus":self.check("issued exact original source minibus quote",m.inspect_quote(b,minibus),OK,
                               ("minibus","fictional_flat_per_person",9,563,583))}
        # The exact published predecessor types still load; v1.0 accepts arbitrary valid numeric values.
        old_mod,ob,plan,_=o.load()
        old_f=o.Trials(old_mod,ob,plan); fresh,_state,_intent=old_f.hire("taxi")
        # All of these fit the old generic Info shape. None contains an exact source issue receipt.
        for changes in ({"fare_units":4000},{"fare_units":11,"departure_reference":9,"limited_arrival_reference":10},
                        {"fare_units":312,"mode":"minibus","fare_basis":"fictional_flat_per_person"},
                        {"departure_reference":538,"limited_arrival_reference":539,"anonymous_waiting_reference":119}):
            fake=replace(fresh,**changes)
            v=old_mod.inspect_quote(ob,fake)
            need(v.state==OK and not v.may_settle_recognize_or_mint,"old false display only, no transaction")
            self.old_accept+=1
            fake2=replace(taxi._info,**changes)
            self.check("all old counterfeit quote numeric vectors now blank",m.inspect_quote(b,fake2),NO)
            self.check("an issued-cut copy cannot substitute the result even if type-valid",m.inspect_quote(b,replace(taxi,_info=fake2)),NO)
        for x in (None,"taxi","minibus",{"case":"taxi"},asdict(taxi._info),taxi._info,minibus._info,
                  fixture,copy(taxi),replace(taxi),replace(minibus),replace(taxi,original_case="minibus"),
                  replace(taxi,original_output_sha="0"*64),replace(taxi,original_input_sha="0"*64),
                  replace(taxi,_seal=None),replace(taxi,_info=minibus._info),
                  m.IssuedQuoteCut(b,taxi.original_case,taxi.original_input_sha,taxi.original_output_sha,taxi._info)):
            self.check("no caller-composed selector, receipt wrapper or raw fresh result displayed",m.inspect_quote(b,x),NO)
        self.check("issued receipt not interchangeable across equal-byte binder objects",
                   m.inspect_quote(m.bind(read(HIRE/"hire_transit.py",m.HIRE_SHA),read(ECON/"economy_oracle.py",m.ECON_SHA)),taxi),NO)
        for field,v in (("fare_units",777),("departure_reference",542),("may_issue_route_or_commit_trip",True),
                        ("anonymous_waiting_reference",9)):
            damaged=self.issue()[0]
            object.__setattr__(damaged._info,field,v)
            self.check("in-place exact producer result drift still fails complete original output receipt",
                       m.inspect_quote(b,damaged),CHANGE)
        # An ordinary copy has already failed above. A synthetic self-seal plus a freshly
        # computed receipt still cannot choose an unapproved display number.
        forged_info=replace(taxi._info,fare_units=777)
        forged=m.IssuedQuoteCut(b,taxi.original_case,taxi.original_input_sha,m.digest(asdict(forged_info)),forged_info)
        object.__setattr__(forged,"_seal",(m._ISSUE,forged,b,forged.original_case,forged.original_input_sha,
                                         forged.original_output_sha,forged_info))
        self.check("self-declared matching hash and synthetic self-seal cannot choose a numeric display",
                   m.inspect_quote(b,forged),CHANGE)
        for index in range(len(self.parts)):
            parts=list(self.parts);parts[index]=parts[index]+b"\n"
            self.refused("any altered fixture/receipt/predecessor bytes fail before issuance",
                         lambda:m.issue_predeclared_quote_cuts(b,*parts))
        for raw in (None,b"",b"{}",b'{"cases":{"taxi":{"quoted_fare":4000}}}'):
            self.refused("unproven public or caller-composed fixture input is not an issuance path",
                         lambda:m.issue_predeclared_quote_cuts(b,raw,*self.parts[1:]))
        src=json.loads(self.parts[0])
        for branch,key,ed in (("taxi","intent",{"party":3}),("taxi","terminal",{"fare_version":6}),
                               ("minibus","terminal",{"total_waiting":3}),("minibus","cut",{"frame":7})):
            x=json.loads(self.parts[0]);x["cases"][branch][key].update(ed)
            forged=json.dumps(x,sort_keys=True,separators=(",",":")).encode()+b"\n"
            self.refused("numerically plausible edited body/terminal/epoch cannot reissue a quote",
                         lambda:m.issue_predeclared_quote_cuts(b,forged,*self.parts[1:]))
        raw_receipt=json.loads(self.parts[2]);raw_receipt["portable"]["examples"]["taxi"]["fare_units"]=777
        changed=json.dumps(raw_receipt,sort_keys=True,separators=(",",":")).encode()+b"\n"
        self.refused("forged public output digest is not input approval",lambda:m.issue_predeclared_quote_cuts(
                     b,self.parts[0],self.parts[1],changed,*self.parts[3:]))
        clone=self.issue()
        need(clone[0] is not taxi,"two emitted local objects")
        self.check("deterministic fixture reissuance proves no live producer",
                   m.inspect_quote(b,clone[0]),OK,("taxi","fictional_per_trip_not_per_person",8,540,563))
        # Existing due reader is byte-identical; compare same old/new held and read-only observations.
        h=b._hire
        plan=h.load_service_fixture(self.parts[1],h.predeclare_sources(*self.parts[3:]))
        new_economy=o.Trials(m,b,plan)
        before=new_economy.fixtures["recognized_before_due"]
        now=new_economy.fixtures["recognized_due_now"]
        for k,expect,ref in (("open_state_unrecognized","hold_due_not_previously_recognized",None),
                ("recognized_before_due","preexisting_independent_toy_due_read_only",("transport",8,"owed_later",540)),
                ("recognized_due_now","preexisting_independent_toy_due_read_only",("transport",8,"owed_now",540))):
            z0=old_f.fixtures[k];z1=new_economy.fixtures[k]
            prior=old_mod.existing_due_read(ob,*z0)
            after=m.existing_due_read(b,*z1)
            need(asdict(prior)==asdict(after),"same complete due evidence outcome")
            self.check("unchanged independent preexisting due read",after,expect,d=ref)
        for rec in (taxi,minibus,taxi._info,{"fare_units":8,"due_step":540,"approval":True}):
            self.check("an issued quote receipt is still not an economy input",
                       m.existing_due_read(b,now[0],rec),"hold_no_separate_independently_pinned_economy_evidence")
        self.check("an independently read due does not become quote selector",m.inspect_quote(b,before[1]),NO)
        k=(sum(n for _,n in new_economy.now.balances),len(new_economy.now.journal))
        need(k==(2990,2) and all(not e.entries for e in new_economy.now.journal),"unchanged prefunded fictional balances")
        need(src["source_receipt_sha256"]==m.ORIGINAL_HIRE_RECEIPT,"exact quote source document")
        return {"case_count":sum(self.tests.values()),"families":len(self.tests),"families_counts":dict(self.tests),
                "states":dict(self.states),"old_info_only_numeric_counterexamples":self.old_accept,
                "fixed_issued_examples":output,"actual_flags_false":7,"economic_settlement_and_booking":0,
                "known_old_regression_scope":"v1 supplied a false detached display value only; no cash/due/action",
                "toy_existing_balance_unchanged":2990}

def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    fs=check_source()
    m=load(HERE/"hire_economy_read_boundary.py",SOURCE,"_orom_hire_quote_issuance_v11")
    v=load(OLD/"verify_hire_economy_boundary.py",OLD_V,"_orom_old_hire_economy_fixture_setup")
    b=m.bind(read(HIRE/"hire_transit.py",m.HIRE_SHA),read(ECON/"economy_oracle.py",m.ECON_SHA))
    inputs=read(HERE/"published-quote-inputs.fixture.json",INPUTS)
    replay_published_inputs(m,inputs)
    eh=read(HIRE/"fictional_service_fixture.json",m.ORIGINAL_HIRE_DATA)
    rec=read(HIRE/"source-replay.json",m.ORIGINAL_HIRE_RECEIPT)
    lr117=read(S/"orom-lr117-public-j2/author/driving_contract.py",v.LR117)
    lr125=read(S/"orom-lr125-fictional-vehicle-identity/vehicle_identity.py",v.LR125)
    data=Cases(m,v,b,(inputs,eh,rec,lr117,lr125)).batch()
    print(json.dumps({
      "schema":"orom.lr126.hire-economy-issued-quote-v1.1-portable/1",
      "status":"DETACHED_PREDECLARED_QUOTE_ISSUANCE_ONLY__ECONOMY_READ_UNCHANGED_AND_ALL_ACTUAL_ACTIONS_HELD",
      "pins":{"prior_author_manifest":OLD_M,"prior_author_receipt":OLD_R,"prior_source":OLD_C,"prior_files":fs,
              "candidate":SOURCE,"public_hire_commit":m.HIRE,"public_hire_fixture":m.ORIGINAL_HIRE_DATA,
              "original_quote_input_file":INPUTS,"original_quote_receipt":m.ORIGINAL_HIRE_RECEIPT,
              "original_public_input_verifier":m.ORIGINAL_HIRE_VERIFIER,"original_input_verifier_raw_readback":READBACK,
              "public_economy_commit":m.ECON},
      "portable":data,
      "bounds":{"original_due_reader_byte_identical":True,"all_quote_output_cuts_checked_against_original_published_receipt":True,
                "selected_two_exact_detached_cases_not_user_or_native_authority":True,
                "no_stock_UI_J3_native_CI_APK_or_real_financial_processing":True,
                "v1_other_files_or_public_unchanged":True}},
      ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False))

if __name__=="__main__":
    try: main()
    except (ValueError,TypeError,AttributeError,KeyError,IndexError,OSError,subprocess.SubprocessError,RuntimeError) as exc:
        print("HOLD:",exc,file=sys.stderr);raise SystemExit(2)

