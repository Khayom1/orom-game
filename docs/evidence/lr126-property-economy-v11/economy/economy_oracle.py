"""LR-126 detached double-entry oracle for invented OROM budget units only."""
from dataclasses import dataclass
from hashlib import sha256
import json
import re

MAX_UNIT=10**8
MAX_STEP=10**8
MAX_STEP_ADVANCE=360
MAX_WALLETS=48
MAX_DUES=48
MAX_EVENTS=256
MAX_BATCH=8
POLICY_SCHEMA="orom.lr126.detached-fictional-full-policy/1"
HEX=re.compile(r"[a-f0-9]{64}",re.ASCII)
KINDS=frozenset(("personal","household","public"))
PURPOSES=frozenset(("operating","reserve"))
EXPENSES=frozenset(("food","utilities","transport","maintenance","care_budget"))
DUE_CATEGORIES=EXPENSES|{"wages"}
ACTIONS=frozenset(("recognize_due","settle_due","family_support","reserve_move"))
TOKENS={kind:re.compile(r"lr126:"+kind+r":[a-z][a-z0-9_]{0,31}",re.ASCII)
        for kind in ("world","actor","household","public","wallet","due","tx")}

@dataclass(frozen=True,slots=True)
class Wallet:
    wallet_id:str
    kind:str
    holder_id:str
    purpose:str
    opening_units:int
    approvers:tuple[str,...]
    quorum:int

@dataclass(frozen=True,slots=True)
class DuePlan:
    due_id:str
    payer:str
    payee:str
    category:str
    units:int
    due_step:int

@dataclass(frozen=True,slots=True)
class Policy:
    world_id:str
    generation:int
    wallets:tuple[Wallet,...]
    approved_due_plans:tuple[DuePlan,...]
    support_links:tuple[tuple[str,str],...]
    registrar_ids:tuple[str,...]

@dataclass(frozen=True,slots=True)
class Entry:
    wallet_id:str
    delta:int

@dataclass(frozen=True,slots=True)
class Event:
    tx_id:str
    revision:int
    step:int
    action:str
    category:str
    due_id:str|None
    approvers:tuple[str,...]
    entries:tuple[Entry,...]
    policy_sha256:str
    due_terms:DuePlan|None

@dataclass(frozen=True,slots=True)
class State:
    world_id:str
    generation:int
    revision:int
    step:int
    balances:tuple[tuple[str,int],...]
    journal:tuple[Event,...]
    policy_sha256:str

@dataclass(frozen=True,slots=True)
class Intent:
    expected_state:State
    world_id:str
    generation:int
    expected_revision:int
    tx_id:str
    step:int
    action:str
    approvers:tuple[str,...]
    due_id:str|None
    payer:str|None
    payee:str|None
    units:int
    expected_policy_sha256:str
    due_terms:DuePlan|None

@dataclass(frozen=True,slots=True)
class Projection:
    status:str
    reason:str
    state:State|None
    accepted_events:tuple[Event,...]=()
    detached_only:bool=True

@dataclass(frozen=True,slots=True)
class Preview:
    label:str
    hypothetical_units:int
    changes_balance:bool=False
    role_or_service_authorized:bool=False

class _Held(ValueError):
    pass

def _shape(x,c):
    return type(x) is c and all(hasattr(x,k) for k in c.__slots__)

def _num(x,low=0,high=MAX_UNIT):
    return type(x) is int and low<=x<=high

def _id(x,kind):
    return type(x) is str and len(x)<=52 and TOKENS[kind].fullmatch(x) is not None

def _any(x,kind):
    return x is None or _id(x,kind)

def _allow(x,values):
    return type(x) is str and x in values

def _require(p,reason):
    if not p:raise _Held(reason)

def _sha(x):
    return type(x) is str and HEX.fullmatch(x) is not None

def _due(x):
    return (_shape(x,DuePlan) and _id(x.due_id,"due") and _id(x.payer,"wallet") and _id(x.payee,"wallet")
            and x.payer!=x.payee and _allow(x.category,DUE_CATEGORIES) and _num(x.units,1)
            and _num(x.due_step,1,MAX_STEP))

def _due_wire(x):
    return [x.due_id,x.payer,x.payee,x.category,x.units,x.due_step]

def _signer_list(t):
    return (type(t) is tuple and 1<=len(t)<=MAX_BATCH and
            all(_id(x,"actor") for x in t) and t==tuple(sorted(set(t))))

def _authorized(given,allowed,quorum):
    return _signer_list(given) and len(given)>=quorum and set(given)<=set(allowed)

def _cash_due(d,ws):
    a=ws[d.payer];b=ws[d.payee]
    if a.purpose!="operating" or b.purpose!="operating":
        return False
    if d.category=="wages":
        return a.kind in KINDS and b.kind=="personal" and a.holder_id!=b.holder_id
    return a.kind in ("personal","household") and b.kind in ("personal","public") and a.holder_id!=b.holder_id

def _policy(p):
    if (not _shape(p,Policy) or not _id(p.world_id,"world") or not _num(p.generation,1) or
            type(p.wallets) is not tuple or not 1<=len(p.wallets)<=MAX_WALLETS or
            type(p.approved_due_plans) is not tuple or len(p.approved_due_plans)>MAX_DUES or
            type(p.support_links) is not tuple or len(p.support_links)>MAX_DUES or not _signer_list(p.registrar_ids)):
        return None
    d={};seen_purpose=set()
    for w in p.wallets:
        if (not _shape(w,Wallet) or not _id(w.wallet_id,"wallet") or w.wallet_id in d or
                not _allow(w.kind,KINDS) or not _id(w.holder_id,"actor" if w.kind=="personal" else w.kind) or
                not _allow(w.purpose,PURPOSES) or not _num(w.opening_units) or not _signer_list(w.approvers) or
                not _num(w.quorum,1,len(w.approvers)) or (w.holder_id,w.purpose) in seen_purpose or
                (w.kind=="personal" and (w.approvers!=(w.holder_id,) or w.quorum!=1))):
            return None
        d[w.wallet_id]=w;seen_purpose.add((w.holder_id,w.purpose))
    if tuple(d)!=tuple(sorted(d)) or sum(w.opening_units for w in d.values())>MAX_UNIT:
        return None
    dues={}
    for q in p.approved_due_plans:
        if (not _due(q) or q.due_id in dues or
                q.payer not in d or q.payee not in d or not _cash_due(q,d)):
            return None
        dues[q.due_id]=q
    if tuple(dues)!=tuple(sorted(dues)):return None
    support=set()
    for r in p.support_links:
        if (type(r) is not tuple or len(r)!=2 or not all(_id(x,"wallet") and x in d for x in r) or
                r in support or r[0]==r[1] or any(d[x].purpose!="operating" or d[x].kind=="public" for x in r) or
                d[r[0]].holder_id==d[r[1]].holder_id):
            return None
        support.add(r)
    if tuple(sorted(support))!=p.support_links:return None
    return d,dues,support

def _policy_sha_validated(p):
    # All order constraints belong to the already-validated policy contract.
    # Byte-identical approved facts have identical identity without sharing objects.
    canonical={
        "schema":POLICY_SCHEMA,"world_id":p.world_id,"generation":p.generation,
        "wallets":[[w.wallet_id,w.kind,w.holder_id,w.purpose,w.opening_units,list(w.approvers),w.quorum]
                   for w in p.wallets],
        "approved_due_plans":[_due_wire(d) for d in p.approved_due_plans],
        "support_links":[list(pair) for pair in p.support_links],"registrar_ids":list(p.registrar_ids)}
    raw=json.dumps(canonical,sort_keys=True,separators=(",",":"),ensure_ascii=True,allow_nan=False).encode("ascii")
    return sha256(raw).hexdigest()

def policy_sha256(p):
    """Stable identity of the entire validated fictional policy, not a signature."""
    return _policy_sha_validated(p) if _policy(p) is not None else None

def initial(p):
    maps=_policy(p)
    if maps is None:return None
    return State(p.world_id,p.generation,0,0,tuple((k,w.opening_units) for k,w in maps[0].items()),(),
                 _policy_sha_validated(p))

def invent_preview(label,units):
    """A pinned type for illustrative estimates that is never an Intent."""
    if not _allow(label,("possible_job","possible_asset","possible_gift","possible_service")) or not _num(units,1):
        return None
    return Preview(label,units)

def _event(e):
    return (_shape(e,Event) and _id(e.tx_id,"tx") and _num(e.revision,1,MAX_EVENTS) and _num(e.step,0,MAX_STEP)
            and _allow(e.action,ACTIONS) and _allow(e.category,DUE_CATEGORIES|{"family_support","reserve_move"})
            and _any(e.due_id,"due") and _signer_list(e.approvers) and type(e.entries) is tuple
            and _sha(e.policy_sha256) and (e.due_terms is None or _due(e.due_terms)))

def _deltas(entries):
    _require(len(entries)==2 and all(_shape(x,Entry) and _id(x.wallet_id,"wallet")
            and type(x.delta) is int and 1<=abs(x.delta)<=MAX_UNIT for x in entries),"unbalanced_or_incomplete_entries")
    a,b=entries
    _require(a.wallet_id!=b.wallet_id and a.delta<0 and b.delta==-a.delta,"unbalanced_or_incomplete_entries")
    return a.wallet_id,b.wallet_id,b.delta

def _touch(e,maps):
    ws,ds,links=maps
    if e.action in ("recognize_due","settle_due"):
        plan=ds.get(e.due_id)
        _require(plan is not None and e.due_terms==plan and e.category==plan.category,
                 "recorded_due_tuple_custody_mismatch")
        if e.action=="recognize_due":
            _require(e.entries==(),"unapproved_due_or_nonempty_recognition_post")
            return {plan.payer,plan.payee},{plan.due_id}
    else:
        _require(e.due_terms is None,"unbound_due_tuple_on_direct_action")
    debit,credit,units=_deltas(e.entries)
    _require(debit in ws and credit in ws,"unknown_debit_or_credit_wallet")
    return {debit,credit},({e.due_id} if e.due_id is not None else set())

def _advance(p,e,maps,balance,recognized,paid):
    ws,ds,links=maps
    if e.action=="recognize_due":
        d=ds.get(e.due_id)
        _require(d is not None and d.category==e.category and e.entries==() and
                 _authorized(e.approvers,p.registrar_ids,len(p.registrar_ids)),"unapproved_due_or_missing_registrar")
        _require(e.due_id not in recognized,"already_recognized_due")
        recognized[e.due_id]=(e.revision,e.step,e.due_terms); paid[e.due_id]=0
        return
    a,b,units=_deltas(e.entries)
    _require(a in ws and b in ws and _authorized(e.approvers,ws[a].approvers,ws[a].quorum),
             "payer_wallet_approval_missing_or_wrong_kind")
    if e.action=="settle_due":
        d=ds.get(e.due_id)
        _require(d is not None and e.due_id in recognized and recognized[e.due_id][0]<e.revision,
                 "due_not_previously_recognized")
        _require(recognized[e.due_id][2]==e.due_terms,"recognized_due_tuple_custody_mismatch")
        _require((a,b,e.category)==(d.payer,d.payee,d.category),"wrong_exact_due_payment_route")
        _require(e.step>=d.due_step,"obligation_not_yet_due")
        _require(units<=d.units-paid[d.due_id],"settlement_exceeds_owed_units")
    elif e.action=="family_support":
        _require(e.due_id is None and e.category=="family_support" and (a,b) in links,
                 "no_explicit_fictional_support_link")
    elif e.action=="reserve_move":
        _require(e.due_id is None and e.category=="reserve_move" and ws[a].kind in ("personal","household")
                 and ws[a].kind==ws[b].kind and ws[a].holder_id==ws[b].holder_id and ws[a].purpose!=ws[b].purpose,
                 "reserve_move_must_stay_with_same_holder")
    else:
        raise _Held("unknown_monetary_action")
    _require(balance[a]>=units,"insufficient_funded_units")
    _require(balance[b]+units<=MAX_UNIT,"credit_balance_capacity")
    balance[a]-=units; balance[b]+=units
    if e.action=="settle_due":paid[e.due_id]+=units

def _replay(p,maps,journal,policy_sha):
    ws,ds,_=maps
    b={k:v.opening_units for k,v in ws.items()}; dues={};paid={};ids=set()
    wallets=set(); refs=set(); last_revision=0;step=0; group=0; last_tx=""
    for e in journal:
        _require(_event(e) and e.tx_id not in ids,"malformed_or_duplicate_journal_event")
        _require(e.policy_sha256==policy_sha,"journal_policy_custody_mismatch")
        if e.revision!=last_revision:
            _require(e.revision==last_revision+1 and step<=e.step<=step+MAX_STEP_ADVANCE,"nonmonotonic_journal_or_replay_step")
            last_revision=e.revision;step=e.step;wallets=set();refs=set();group=0;last_tx=""
        _require(e.step==step and group<MAX_BATCH and (not last_tx or e.tx_id>last_tx),"noncanonical_or_oversized_batch")
        used,seen=_touch(e,maps)
        _require(not (used&wallets or seen&refs),"overlapping_wallets_or_obligation")
        wallets|=used;refs|=seen;ids.add(e.tx_id);group+=1;last_tx=e.tx_id
        _advance(p,e,maps,b,dues,paid)
    return b,dues,paid,ids,last_revision,step

def inspect(p,s):
    maps=_policy(p)
    if (maps is None or not _shape(s,State) or not _id(s.world_id,"world") or s.world_id!=p.world_id or
            not _num(s.generation,1) or s.generation!=p.generation or not _num(s.revision,0,MAX_EVENTS) or
            not _num(s.step,0,MAX_STEP) or type(s.journal) is not tuple or len(s.journal)>MAX_EVENTS or
            type(s.balances) is not tuple or len(s.balances)!=len(maps[0]) or
            not all(type(t) is tuple and len(t)==2 and _id(t[0],"wallet") and _num(t[1]) for t in s.balances)):
        return None
    policy_sha=_policy_sha_validated(p)
    if not _sha(s.policy_sha256) or s.policy_sha256!=policy_sha:
        return None
    try:
        data=_replay(p,maps,s.journal,policy_sha)
    except _Held:
        return None
    b,_,_,_,last,step=data
    if s.balances!=tuple(b.items()) or s.revision!=last or s.step!=step or sum(b.values())!=sum(w.opening_units for w in maps[0].values()):
        return None
    return maps,data

def unsettled(p,s):
    data=inspect(p,s)
    if data is None:return ()
    maps,(_,recognized,paid,_,_,step)=data
    claims=((k,recognized[k][2]) for k in maps[1] if k in recognized)
    return tuple((k,d.category,d.units-paid[k],
                  "settled" if paid[k]==d.units else ("owed_now" if step>=d.due_step else "owed_later"),
                  d.due_step) for k,d in claims)

def _intent(q):
    return (_shape(q,Intent) and _id(q.world_id,"world") and _num(q.generation,1) and
            _num(q.expected_revision,0,MAX_EVENTS) and _id(q.tx_id,"tx") and _num(q.step,0,MAX_STEP) and
            _allow(q.action,ACTIONS) and _signer_list(q.approvers) and _any(q.due_id,"due") and
            _any(q.payer,"wallet") and _any(q.payee,"wallet") and _num(q.units)
            and _sha(q.expected_policy_sha256) and (q.due_terms is None or _due(q.due_terms)))

def project(p,current,intents):
    policy_sha=policy_sha256(p)
    if (policy_sha is not None and _shape(current,State) and _sha(current.policy_sha256) and
            current.policy_sha256!=policy_sha):
        return Projection("hold","current_policy_custody_mismatch",None)
    known=inspect(p,current)
    if known is None:return Projection("hold","invalid_policy_or_inconsistent_current_ledger",None)
    def hold(why):return Projection("hold",why,current)
    if type(intents) is not tuple or not 1<=len(intents)<=MAX_BATCH or not all(_intent(x) for x in intents):
        return hold("invalid_typed_intent_batch")
    if any(r.expected_state is not current or (r.world_id,r.generation,r.expected_revision)!=
           (current.world_id,current.generation,current.revision) for r in intents):
        return hold("stale_or_foreign_current_ledger")
    if any(r.expected_policy_sha256!=policy_sha for r in intents):
        return hold("intent_policy_custody_mismatch")
    if len(current.journal)+len(intents)>MAX_EVENTS:
        return hold("fixture_journal_capacity")
    maps,(_,recognized,_,old_ids,_,_)=known
    if len({q.tx_id for q in intents})!=len(intents) or any(q.tx_id in old_ids for q in intents):
        return hold("duplicate_or_replayed_transaction_id")
    if len({q.step for q in intents})!=1 or not current.step<=intents[0].step<=current.step+MAX_STEP_ADVANCE:
        return hold("nonmonotonic_or_excessive_fixture_time")
    ds=maps[1];now=current.revision+1;events=[]
    try:
        for q in sorted(intents,key=lambda x:x.tx_id):
            if q.action=="recognize_due":
                d=ds.get(q.due_id)
                _require(d is not None and q.units==0 and q.payer is None and q.payee is None,
                         "unapproved_due_or_nonempty_recognition_post")
                _require(q.due_terms==d,"intent_due_tuple_custody_mismatch")
                e=Event(q.tx_id,now,q.step,q.action,d.category,q.due_id,q.approvers,(),policy_sha,d)
            elif q.action=="settle_due":
                d=ds.get(q.due_id)
                _require(d is not None and q.due_id in recognized,"due_not_previously_recognized")
                _require(_num(q.units,1) and (q.payer,q.payee)==(d.payer,d.payee),"wrong_exact_due_payment_route")
                _require(q.due_terms==d and recognized[q.due_id][2]==q.due_terms,"intent_due_tuple_custody_mismatch")
                e=Event(q.tx_id,now,q.step,q.action,d.category,q.due_id,q.approvers,
                        (Entry(q.payer,-q.units),Entry(q.payee,q.units)),policy_sha,d)
            else:
                _require(q.due_id is None and q.payer is not None and q.payee is not None and _num(q.units,1),
                         "invalid_direct_fictional_transfer_shape")
                _require(q.due_terms is None,"unbound_due_tuple_on_direct_action")
                e=Event(q.tx_id,now,q.step,q.action,q.action,None,q.approvers,
                        (Entry(q.payer,-q.units),Entry(q.payee,q.units)),policy_sha,None)
            events.append(e)
        journal=current.journal+tuple(events)
        balance,_,_,_,_,step=_replay(p,maps,journal,policy_sha)
    except _Held as e:
        return hold(str(e))
    s=State(current.world_id,current.generation,now,step,tuple(balance.items()),journal,policy_sha)
    return Projection("candidate","fictional_double_entry_projection_only",s,tuple(events))

A="lr126:actor:fixture_a"
B="lr126:actor:fixture_b"
C="lr126:actor:fixture_c"
P="lr126:actor:fixture_budget"
Q="lr126:actor:fixture_clerk"
AL="lr126:wallet:personal_a_operating"
AS="lr126:wallet:personal_a_reserve"
BL="lr126:wallet:personal_b_operating"
HL="lr126:wallet:household_operating"
HS="lr126:wallet:household_reserve"
PV="lr126:wallet:public_operating"
PUBLIC="lr126:public:fixture_pool"
HOUSE="lr126:household:fixture_house"
FIXTURE=Policy("lr126:world:toy_village",1,
    (Wallet(HL,"household",HOUSE,"operating",520,(A,C),2),
     Wallet(HS,"household",HOUSE,"reserve",120,(A,C),2),
     Wallet(AL,"personal",A,"operating",240,(A,),1),
     Wallet(AS,"personal",A,"reserve",90,(A,),1),
     Wallet(BL,"personal",B,"operating",170,(B,),1),
     Wallet(PV,"public",PUBLIC,"operating",1850,(P,Q),2)),
    (DuePlan("lr126:due:care_budget",AL,PV,"care_budget",75,85),
     DuePlan("lr126:due:food_bill",HL,BL,"food",85,35),
     DuePlan("lr126:due:maintenance",HL,BL,"maintenance",155,80),
     DuePlan("lr126:due:transport",AL,PV,"transport",60,60),
     DuePlan("lr126:due:utilities",HL,PV,"utilities",115,45),
     DuePlan("lr126:due:wages",PV,AL,"wages",300,40)),
    ((HL,BL),(AL,HL)),(P,Q))

