#!/usr/bin/env python3
"""LR126 isolated typed read-only hire/economy seam. No conversion or posting endpoint."""
from dataclasses import asdict,dataclass,field
from hashlib import sha256
import json,re,sys
from types import MappingProxyType,ModuleType

HIRE_SHA="eb57daef37e61fbc4fc59cb5e3576daaa67df20d69a750cb959530b1d5205bdf"
ECON_SHA="16ad32d411215a66f5b93504175fb07676120b9828df89565a0fedd0f936fdd5"
HIRE="6ced9e5cc751d79fd90af543cceb7fa9948e5f8b"
ECON="0d0f2f84c4fbb04be566fd2b1ffee8bba132ad3a"
DUE_DOMAIN="orom.lr126.detached-independent-existing-due-read/1"
HEX=re.compile("[0-9a-f]{64}",re.ASCII)
DUE_ID=re.compile("lr126:due:[a-z][a-z0-9_]{0,31}",re.ASCII)
WORLD_ID=re.compile("lr126:world:[a-z][a-z0-9_]{0,31}",re.ASCII)
HIRE_MODES={"taxi":"fictional_per_trip_not_per_person","minibus":"fictional_flat_per_person"}
HIRE_ONLY_FIELDS=frozenset(("may_open_or_assign_service","may_drive_or_use_vehicle","may_dispatch_or_reserve",
  "may_board_or_allocate_seat","may_price_real_or_collect_fare","may_transfer_money_or_record_transaction",
  "may_issue_route_or_commit_trip","may_touch_custody_key_or_save","actual_real_or_native_authority"))
_SEAL=object()
_ISSUE=object()
QUOTE_INPUTS="24fd6443508f96e66648a6a11bbd09f39494f6adbe5bcbaf27ff45abc50d4738"
ORIGINAL_HIRE_DATA="76860d9f2a55e243e2163b3c002e452a585fc2a5baf3d8621682eb65f302ae80"
ORIGINAL_HIRE_RECEIPT="a7b15d8a0c08dd334f27bca1212831f5808f223d53d04b924782826d21e1ef99"
ORIGINAL_HIRE_VERIFIER="652f98a73e9b97a9bd432366c4e27ee971e55af93c9e16a5e23e08cac7d0a021"
INP_SCHEMA="orom.lr126.pinned-published-hire-before-terminal-inputs/1"
# Complete canonical input and output receipts for exactly the two archived cases.
_APPROVED_RECEIPTS=MappingProxyType({
    "taxi":("87a943d1fd185511e1ec75ee0af02f7178b1b4ed25cbc8c6cd19f3ba1d9f64ca",
            "4ec31069814601e88e16cf46dba50210f48317867e165dba0266af11b8e0a593"),
    "minibus":("8302088d9f42fdb0ad87a286c55e46b190c36ed18ca8de841d88af4d88a62905",
               "69bdeb24d06aa41b48d3704ea4e9347e0587cb518b668b5590b62feb91a58350"),
})


class Refusal(ValueError): pass


def require(x,msg):
    if not x:raise Refusal(msg)

def sha(b):return sha256(b).hexdigest()

def canonical(v):
    return json.dumps(v,sort_keys=True,separators=(",",":"),ensure_ascii=True,allow_nan=False).encode("ascii")

def digest(v):return sha(canonical(v))

def has(x,t):
    return type(x) is t and all(hasattr(x,f) for f in t.__slots__)

def exact_str(a,b):
    return type(a) is str and a==b

def match(v,regex):
    return type(v) is str and regex.fullmatch(v) is not None

def whole(v,lo,hi):
    return type(v) is int and lo<=v<=hi

def pinned(raw,want,name):
    require(type(raw) is bytes and 0<len(raw)<32768 and sha(raw)==want,"exact reviewed source bytes required")
    m=ModuleType(name)
    old=sys.modules.get(name)
    sys.modules[name]=m
    try:exec(compile(raw,"<pinned detached predecessor module>","exec"),m.__dict__)
    finally:
        if old is None:del sys.modules[name]
        else:sys.modules[name]=old
    return m


@dataclass(frozen=True,slots=True,eq=False)
class Reviewed:
    _seal:object
    _hire:object
    _economy:object


def bind(hire_source,economy_source):
    h=pinned(hire_source,HIRE_SHA,"_lr126_seam_exact_hire")
    e=pinned(economy_source,ECON_SHA,"_lr126_seam_exact_economy")
    require(h.SCHEMA=="orom.lr126.detached-fictional-hire-transit/1" and
            e.POLICY_SCHEMA=="orom.lr126.detached-fictional-full-policy/1" and
            {k for k in h.Info.__slots__ if k.startswith("may_") or k=="actual_real_or_native_authority"}==HIRE_ONLY_FIELDS,
            "exact disjoint predecessor domains")
    return Reviewed((_SEAL,h,e),h,e)


def armed(b):
    return (has(b,Reviewed) and type(b._seal) is tuple and len(b._seal)==3 and b._seal[0] is _SEAL and
            b._seal[1] is b._hire and b._seal[2] is b._economy)


@dataclass(frozen=True,slots=True)
class Outcome:
    state:str
    transport_quote_reference:tuple[str,str,int,int,int]|None=None
    preexisting_economy_due_reference:tuple[str,int,str,int]|None=None
    may_admit_booking_or_route:bool=field(default=False,init=False)
    may_settle_recognize_or_mint:bool=field(default=False,init=False)
    may_claim_earnings_or_debt:bool=field(default=False,init=False)
    may_allocate_or_mutate_wallet:bool=field(default=False,init=False)
    may_issue_collectible_fare_or_record:bool=field(default=False,init=False)
    may_convert_units_or_identifiers:bool=field(default=False,init=False)
    may_change_stock_or_native_state:bool=field(default=False,init=False)


def _quote_shape(b,info):
    # Type and numeric shape alone are never a public display path.
    return (armed(b) and has(info,b._hire.Info) and
            all(getattr(info,k) is False for k in HIRE_ONLY_FIELDS) and
            exact_str(info.status,"fare_and_timetable_reference_only") and type(info.mode) is str and
            info.mode in HIRE_MODES and exact_str(info.fare_basis,HIRE_MODES[info.mode]) and
            exact_str(info.currency,"orom_fixture_fare_units") and whole(info.fare_units,1,4000) and
            whole(info.departure_reference,0,10079) and whole(info.limited_arrival_reference,info.departure_reference+1,10080) and
            whole(info.anonymous_waiting_reference,0,120))


@dataclass(frozen=True,slots=True,eq=False)
class IssuedQuoteCut:
    reviewed:Reviewed
    original_case:str
    original_input_sha:str
    original_output_sha:str
    _info:object=field(repr=False)
    _seal:object=field(default=None,repr=False,compare=False)


def _exact_input(b,want):
    require(type(b) is bytes and 0<len(b)<32768 and sha(b)==want, "exact original hire fixture custody required")
    return b


def issue_predeclared_quote_cuts(b,inputs,hire_fixture,hire_receipt,lr117,lr125):
    """Issue only the two predeclared public-fixture cases. No caller selector or result is accepted."""
    require(armed(b),"exact reviewed predecessors required")
    document=json.loads(_exact_input(inputs,QUOTE_INPUTS))
    fixture=_exact_input(hire_fixture,ORIGINAL_HIRE_DATA)
    receipt=json.loads(_exact_input(hire_receipt,ORIGINAL_HIRE_RECEIPT))
    require(document["schema"]==INP_SCHEMA and document["source_commit"]==HIRE and
            document["source_verifier"]==ORIGINAL_HIRE_VERIFIER and document["source_data_sha256"]==ORIGINAL_HIRE_DATA and
            document["source_receipt_sha256"]==ORIGINAL_HIRE_RECEIPT,"original source identity and receipt required")
    h=b._hire
    try:
        plan=h.load_service_fixture(fixture,h.predeclare_sources(lr117,lr125))
    except h.Refusal as declined:
        raise Refusal("exact reviewed hire predecessor fixture required for issuance") from declined
    cases=document["cases"]
    exact=receipt["portable"]["examples"]
    require(set(cases)==set(exact)==set(HIRE_MODES),"only original named fixed quote cases")
    completed=[]
    for name in ("taxi","minibus"):
        row=cases[name]
        require(set(row)=={"cut","intent","initial","terminal"},"complete predeclared original cut and two frames")
        cut=h.Cut(plan=plan,**row["cut"])
        intent=h.Intent(**row["intent"])
        before=h.Evidence(cut=cut,**row["initial"])
        after=h.Evidence(cut=cut,**row["terminal"])
        info=h.inspect_hire(plan,cut,intent,before,after)
        require(_quote_shape(b,info) and exact_str(info.mode,name) and asdict(info)==exact[name],
                "original typed recomputation disagrees with exact public quote receipt")
        original_input,original_output=digest(row),digest(exact[name])
        require((original_input,original_output)==_APPROVED_RECEIPTS[name],"independently fixed case receipts required")
        result=IssuedQuoteCut(b,name,original_input,original_output,info)
        object.__setattr__(result,"_seal",(_ISSUE,result,b,name,result.original_input_sha,
                                          result.original_output_sha,info))
        completed.append(result)
    return tuple(completed)


def inspect_quote(b,issued):
    """The only display boundary. No raw/public Info, reconstructed cut, or user selector."""
    if not (armed(b) and has(issued,IssuedQuoteCut) and type(issued._seal) is tuple and len(issued._seal)==7
            and issued._seal[0] is _ISSUE and issued._seal[1] is issued and issued._seal[2] is b and
            issued.reviewed is b and issued.original_case is issued._seal[3] and
            issued.original_input_sha is issued._seal[4] and issued.original_output_sha is issued._seal[5] and
            issued._info is issued._seal[6]):
        return Outcome("hold_no_issued_exact_quote_cut")
    q=issued._info
    if (type(issued.original_case) is not str or type(issued.original_input_sha) is not str or
            type(issued.original_output_sha) is not str or
            (issued.original_input_sha,issued.original_output_sha)!=_APPROVED_RECEIPTS.get(issued.original_case) or
            not _quote_shape(b,q) or digest(asdict(q))!=issued.original_output_sha or q.mode!=issued.original_case):
        return Outcome("hold_original_issued_quote_receipt_mismatch")
    return Outcome("hire_quote_reference_only",(q.mode,q.fare_basis,q.fare_units,q.departure_reference,
                                                q.limited_arrival_reference))


@dataclass(frozen=True,slots=True,eq=False)
class DuePin:
    world:str
    generation:int
    revision:int
    policy_sha:str
    state_sha:str
    original_due_sha:str
    due_id:str


@dataclass(frozen=True,slots=True)
class PreviouslyAuthorizedToyCut:
    pin:DuePin
    policy:object
    state:object


def _due_terms_wire(d):
    return [d.due_id,d.payer,d.payee,d.category,d.units,d.due_step]


def _state_wire(s):
    # Called only after exact pinned v1.1 inspection of state, nested events and entries.
    return {"domain":DUE_DOMAIN,"world":s.world_id,"generation":s.generation,"revision":s.revision,
            "step":s.step,"policy_sha":s.policy_sha256,"balances":[list(v) for v in s.balances],
            "journal":[[e.tx_id,e.revision,e.step,e.action,e.category,e.due_id,list(e.approvers),
                        [[x.wallet_id,x.delta] for x in e.entries],e.policy_sha256,
                        None if e.due_terms is None else _due_terms_wire(e.due_terms)] for e in s.journal]}


def existing_due_read(b,p,payload):
    """Read recognized original terms under exact host-supplied toy pins. Cannot post anything."""
    if not armed(b) or not has(p,DuePin) or not has(payload,PreviouslyAuthorizedToyCut) or payload.pin is not p:
        return Outcome("hold_no_separate_independently_pinned_economy_evidence")
    if not (match(p.world,WORLD_ID) and whole(p.generation,1,10**8) and whole(p.revision,0,256) and
            all(match(q,HEX) for q in (p.policy_sha,p.state_sha,p.original_due_sha)) and match(p.due_id,DUE_ID)):
        return Outcome("hold_invalid_economy_read_pins")
    e=b._economy
    policy,state=payload.policy,payload.state
    if not has(policy,e.Policy) or not has(state,e.State):
        return Outcome("hold_untyped_or_cross_stream_economy_input")
    if (e.policy_sha256(policy)!=p.policy_sha or not exact_str(state.world_id,p.world) or
            not whole(state.generation,p.generation,p.generation) or not whole(state.revision,p.revision,p.revision) or
            not exact_str(state.policy_sha256,p.policy_sha)):
        return Outcome("hold_policy_world_generation_or_revision_mismatch")
    if e.inspect(policy,state) is None or digest(_state_wire(state))!=p.state_sha:
        return Outcome("hold_independent_state_readback_mismatch")
    d=next((plan for plan in policy.approved_due_plans if plan.due_id==p.due_id),None)
    if d is None or digest(_due_terms_wire(d))!=p.original_due_sha:
        return Outcome("hold_original_due_terms_mismatch")
    current=tuple((category,remaining,status,step) for due,category,remaining,status,step in e.unsettled(policy,state) if due==p.due_id)
    if len(current)!=1:
        return Outcome("hold_due_not_previously_recognized")
    return Outcome("preexisting_independent_toy_due_read_only",preexisting_economy_due_reference=current[0])

