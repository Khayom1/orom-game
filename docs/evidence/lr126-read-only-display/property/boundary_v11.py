"""Detached LR-126 reader. Exactly one historical toy pair; never a current wallet view."""
from dataclasses import dataclass
from hashlib import sha256
import json
from types import MappingProxyType
import economy_oracle as E
import property_claims_v11 as P

SCHEMA="orom.lr126.property-economy-read-separation/2"
HISTORICAL_MODE="historical_fixture_reference"
HISTORICAL_LABEL="historical_fixture_reference_only"
HISTORICAL_CHANNEL="economy_historical_fixture_reference_only"
PUBLIC_COMMIT="0d0f2f84c4fbb04be566fd2b1ffee8bba132ad3a"
_SCOPE="fixture_lr126_historical_due_reference_review"
_PROFILE="fixture_lr126_household_budget_reader"
_DUE="lr126:due:utilities"
_EXPIRY=55
# Fixed from the original author recipe. Never substitute caller-provided digests.
_POLICY_PIN="de6edf3e18ac29f416cec3006ee0acc84869a752195dda215e8d28942ab69bf8"
_EARLY_PIN="38cc5c6a8fd651476cd1bb16eee7205b9244d7406ea4529df3c6af65e3231392"
_LATER_PIN="be35ed553ceecc3aa44e2e47225893f92411f5540068743b246c817cc92acb10"
_TRUSTED_TEST_SETUP=object()
FALSE_FIELDS=("may_create_or_rebind_due","may_change_payer_or_payee","may_change_quorum_or_wallet",
              "may_debit_or_credit","may_mint_or_transfer","may_verify_title_or_tenure",
              "may_read_actual_profile","may_activate_real_or_native_state","host_authority_verified","is_current_state",
              "may_trigger_j4_or_services","may_write_or_save")

@dataclass(frozen=True,slots=True)
class PropertyRead:
    subject:object
    scope:object
    asset:object
    observation:object|None=None
    reader:object|None=None
    permit:object|None=None

@dataclass(frozen=True,slots=True)
class DueScope:
    fixture:str
    profile:str
    world_id:str
    generation:int
    revision:int
    historical_fixture_step:int

@dataclass(frozen=True,slots=True)
class DueQuestion:
    scope:DueScope
    due_id:str
    payer:str
    payee:str
    nominal_units:int
    exclusive_expiry:int
    policy_sha256:str

class DueTicket:
    __slots__=()

@dataclass(frozen=True,slots=True)
class _DueBinding:
    question:DueQuestion
    value:tuple
    state:object
    state_sha256:str
    plan:object

class _Book:
    __slots__=("_origin","_policy","_pair","_records")
    def __init__(self,key,policy,pair,records):
        if key is not _TRUSTED_TEST_SETUP:
            raise ValueError("trusted detached fixture setup only")
        object.__setattr__(self,"_origin",key)
        object.__setattr__(self,"_policy",policy)
        object.__setattr__(self,"_pair",pair)
        object.__setattr__(self,"_records",MappingProxyType(dict(records)))
    def __setattr__(self,k,v):
        raise AttributeError("read-only toy reference book")

@dataclass(frozen=True,slots=True)
class _TestCard:
    state:object
    question:DueQuestion
    ticket:DueTicket

def _shape(x,k):
    return type(x) is k and all(hasattr(x,n) for n in k.__slots__)

def _read(channel="none",label="not_disclosed"):
    return {"schema":SCHEMA,"channel":channel,"display_label":label,"detached_only":True,
            "effects":dict.fromkeys(FALSE_FIELDS,False)}

def property_view(q):
    """Consumes only the separately reviewed typed property fixture capability."""
    if not _shape(q,PropertyRead):
        return _read()
    row=P.classify_draft(q.subject,q.scope,q.asset,q.observation,reader=q.reader,permit=q.permit)
    if (row["status"]!="new_fiction_property_reference_only" or row.get("host_viewer_authenticated") is not False
            or not all(v is False for v in row["effects"].values())):
        return _read()
    kind=row.get("asset_class")
    title=row.get("viewer_title_claim")
    tenancy=row.get("viewer_tenure_claim")
    display={
      ("personal","declared_single_holder"):"declared_personal_fixture_only",
      ("joint","declared_joint_member"):"declared_joint_fixture_only",
      ("household","collective_household_link_not_personal"):"declared_collective_fixture_only",
      ("public",None):"declared_public_fixture_only",
    }.get((kind,title))
    if title is None and tenancy=="tenant":
        display="declared_tenancy_not_title"
    return _read("property_reference_only",display) if display is not None else _read()

def _question_stamp(q):
    if not _shape(q,DueQuestion) or not _shape(q.scope,DueScope):
        return None
    s=q.scope
    a=(s.fixture,s.profile,s.world_id,q.due_id,q.payer,q.payee,q.policy_sha256)
    b=(s.generation,s.revision,s.historical_fixture_step,q.nominal_units,q.exclusive_expiry)
    if not (all(type(x) is str and 1<=len(x)<=96 for x in a)
            and all(type(x) is int and 0<=x<=10**8 for x in b)):
        return None
    return a+b

def _state_digest(s):
    # Only called after the exact oracle has validated all event and entry types.
    raw=[s.world_id,s.generation,s.revision,s.step,s.policy_sha256,s.balances,
         [[v.tx_id,v.revision,v.step,v.action,v.category,v.due_id,v.approvers,v.policy_sha256,
           None if v.due_terms is None else [v.due_terms.due_id,v.due_terms.payer,v.due_terms.payee,
              v.due_terms.category,v.due_terms.units,v.due_terms.due_step],
           [[z.wallet_id,z.delta] for z in v.entries]] for v in s.journal]]
    return sha256(json.dumps(raw,ensure_ascii=True,allow_nan=False,separators=(",",":")).encode("ascii")).hexdigest()


def _verified_pair(policy,early,later):
    """Return the fixed toy due only if both full cuts and their ancestry match."""
    if policy is not E.FIXTURE or E.policy_sha256(policy)!=_POLICY_PIN:
        return None
    if not (_shape(early,E.State) and _shape(later,E.State)
            and type(early.journal) is tuple and type(later.journal) is tuple
            and len(early.journal)==1 and len(later.journal)==2):
        return None
    a,z=E.inspect(policy,early),E.inspect(policy,later)
    if (a is None or z is None or
        (early.revision,early.step,later.revision,later.step)!=(1,45,2,_EXPIRY) or
        early.journal!=later.journal[:1] or early.balances!=later.balances or
        any(event.action!="recognize_due" or event.entries!=() for event in later.journal) or
        _state_digest(early)!=_EARLY_PIN or _state_digest(later)!=_LATER_PIN):
        return None
    maps,(_,recognized,paid,_,_,step)=a
    _,(_,recognized_later,paid_later,_,_,later_step)=z
    plan=maps[1].get(_DUE)
    if (plan is None or plan.due_step!=step or later_step!=_EXPIRY or
        recognized.get(_DUE)!=(1,45,plan) or recognized_later.get(_DUE)!=(1,45,plan) or
        paid.get(_DUE)!=0 or paid_later.get(_DUE)!=0):
        return None
    return plan


def due_reference(policy,state,q,*,mode=None,book=None,ticket=None):
    """Only explicit offline history. The default (or any current request) is blank."""
    if type(mode) is not str or mode!=HISTORICAL_MODE:
        return _read()
    if not _shape(book,_Book) or book._origin is not _TRUSTED_TEST_SETUP or book._policy is not policy or type(ticket) is not DueTicket:
        return _read()
    t=book._records.get(ticket)
    if t is None or t.question is not q or t.state is not state or _question_stamp(q)!=t.value:
        return _read()
    scope=q.scope
    if not (scope.fixture==_SCOPE and scope.profile==_PROFILE and scope.historical_fixture_step==45
            and q.exclusive_expiry==_EXPIRY and q.due_id==_DUE and state is book._pair[0]
            and t.state_sha256==_EARLY_PIN):
        return _read()
    plan=_verified_pair(policy,*book._pair)
    if (plan is None or plan!=t.plan or q.policy_sha256!=_POLICY_PIN or
        (q.payer,q.payee,q.nominal_units)!=(plan.payer,plan.payee,plan.units) or
        (state.world_id,state.generation,state.revision,state.step)!=
            (scope.world_id,scope.generation,scope.revision,scope.historical_fixture_step)):
        return _read()
    # The sealed step-45 reference is explicitly historical even after the step-55 refusal.
    # No current step, financial tuple, property link, timestamp or authority is output.
    return _read(HISTORICAL_CHANNEL,HISTORICAL_LABEL)


def _prepare_reference_test_fixture(policy,eligible_state,expired_state):
    """Private test-only assembly of a single already-reviewed pair, not a book issuer for new histories."""
    plan=_verified_pair(policy,eligible_state,expired_state)
    if plan is None:
        raise ValueError("not the complete pinned prior historical toy pair")
    cards={};records={}
    for label,state,digest in (("historical_step_45",eligible_state,_EARLY_PIN),
                               ("closed_step_55",expired_state,_LATER_PIN)):
        scope=DueScope(_SCOPE,_PROFILE,state.world_id,state.generation,state.revision,state.step)
        question=DueQuestion(scope,plan.due_id,plan.payer,plan.payee,plan.units,_EXPIRY,state.policy_sha256)
        ticket=DueTicket()
        records[ticket]=_DueBinding(question,_question_stamp(question),state,digest,plan)
        cards[label]=_TestCard(state,question,ticket)
    return _Book(_TRUSTED_TEST_SETUP,policy,(eligible_state,expired_state),records),MappingProxyType(cards)
