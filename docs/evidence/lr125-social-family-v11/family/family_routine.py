#!/usr/bin/env python3
"""Detached LR-125 household activity proposals; all accounting is fictional."""
from hashlib import sha256
import json
from types import MappingProxyType
from typing import NamedTuple, TypeAlias

STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
ROSTER="7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
CATALOG_SHA="3901ef339f179e914e72f6f81d42609e56a20b1852578959a74a9f9595b91d00"
GARDEN="daebe08d676298d135c010d6a5f98f29d87002dfd1957ef9b1027033aad06279"
BAKERY="8a88febfac43fc1a1f23bcdb35ba8fc2f0bafb6dfece4b14d98ab19d995eb4e0"
SCOPE="offline_lr125_fictional_family_routine_v1"
HOLD="HOLD_NO_ACTUAL_WORK_CARE_ENROLMENT_TRAVEL_RESOURCES_OR_WORLD_WRITES"
PANTRY_CAP=12
MAX_DIRT=16
IDEAL_PREPARED=3
FAMILY_TIME=((396,486),(726,804),(1098,1176))  # #90 RuralLife reference
MEAL_WINDOWS=((390,510),(690,825),(1050,1200)) # proposal only
CLEAN_WINDOWS=(((540,630),(930,1020)),((500,640),(915,1050))) # weekday/weekend proposal
GARDEN_WINDOWS=((486,708),(840,960))  # exact original house_02 work reference
WORK_WINDOWS=MappingProxyType({"bog_rustam":(450,975),"bog_mavluda":(540,990)})
SHOPPERS=frozenset(("bog_rustam","bog_mavluda","bog_said","bog_zebo","bog_aziz","bog_madina"))
DOMESTIC=("meal","cook","clean","rest","paper_child_check_in","paper_elder_help")
CHORE=("cook","clean","paper_child_check_in","paper_elder_help")
DUTY_KINDS=("bakery_work","bakery_customer","own_home_garden","school","field","orchard","animal","clinic","workshop")
TIME_MAX=99999
_CATALOG_SEAL=object()
_COMPLETION_SEAL=object()


class AdultRow(NamedTuple):
    identity:str
    age:int
    stock_role:str
    roster_label:str
    roster_template:str
    bed:str
    slot:int


class PaperRow(NamedTuple):
    identity:str
    age:int
    role:str
    direct_allowed_adults:tuple[str,...]


class House(NamedTuple):
    family:str
    site:str
    home:str
    common:tuple[str,str]
    yard:str
    adults:tuple[AdultRow,AdultRow]
    paper:tuple[PaperRow,...]


class Catalog:
    """Read-only catalog; its only ordinary construction input is exact source bytes."""
    __slots__=("__houses","__issued")

    def __init__(self,wire:bytes):
        if getattr(self,"_Catalog__issued",None) is not None:
            raise TypeError("canonical fictional catalog is already initialized")
        if type(wire) is not bytes or not 0<len(wire)<=30000 or sha256(wire).hexdigest()!=CATALOG_SHA:
            raise ValueError("exact offline family catalog")
        row=json.loads(wire)
        if row["base"]!=STOCK or row["roster_blob"]!=ROSTER or len(row["households"])!=9:
            raise ValueError("wrong exact catalog")
        houses={}
        for item in row["households"]:
            adults=tuple(AdultRow(v["id"],v["age"],v["stock_job"],v["roster_occupation"],v["roster_routine_label"],
                                  v["bed"],v["slot"]) for v in item["adults"])
            paper=tuple(PaperRow(v["id"],v["age"],v["paper_role"],tuple(v["exact_household_family_edges_to_allowed_adults"]))
                        for v in item["paper_dependents"])
            houses[item["household"]]=House(item["household"],item["site"],item["home"],tuple(item["own_common_labels"]),
                                            item["own_yard"],adults,paper)
        object.__setattr__(self,"_Catalog__houses",MappingProxyType(houses))
        object.__setattr__(self,"_Catalog__issued",_CATALOG_SEAL)

    @property
    def houses(self):
        return self.__houses

    def __setattr__(self,name,value):
        raise AttributeError("read-only canonical fictional catalog")

    def __delattr__(self,name):
        raise AttributeError("read-only canonical fictional catalog")

    def __copy__(self):
        return self

    def __deepcopy__(self,memo):
        return self

    def __reduce_ex__(self,protocol):
        raise TypeError("catalog is not a serialized fixture token")


def sealed_catalog(wire:bytes) -> Catalog:
    return Catalog(wire)


class Stamp(NamedTuple):
    stock:str
    roster:str
    scope:str
    family:str
    site:str
    home:str
    epoch:int
    day:int
    minute:int
    frame:int


class Adult(NamedTuple):
    stamp:Stamp
    identity:str
    age:int
    role:str
    home:str
    place_kind:str
    anchor:str
    own_access:str
    occupancy:str
    priority:str
    hunger:int
    fatigue:int
    wander_milli:int


class Weather(NamedTuple):
    rain_milli:int
    wind_milli:int
    fog_milli:int
    surface:str
    approaching:bool


class UseSlots(NamedTuple):
    prep:str
    cleaning:str
    care:str


class PaperCare(NamedTuple):
    stamp:Stamp
    subject:str
    home:str
    kind:str
    paper_presence:str
    common_room_projection:str
    willingness:str


class Duty(NamedTuple):
    stamp:Stamp
    actor:str
    kind:str
    site:str
    target:str
    program_sha256:str
    state:str


class Frame(NamedTuple):
    stamp:Stamp
    adults:tuple[Adult,...]
    weather:Weather | None
    slots:UseSlots
    demands:tuple[PaperCare,...]
    duties:tuple[Duty,...]


class Load(NamedTuple):
    actor:str
    unpaid:int
    rest:int


class Ledger(NamedTuple):
    kind:str
    family:str
    epoch:int
    day:int
    week:int
    last_slot:int
    raw:int
    prepared:int
    dirty:int
    clean_day:int
    loads:tuple[Load,...]


class Ref(NamedTuple):
    actor:str
    decision:str
    existing_anchor:str | None
    paper_subject:str | None


class Plan(NamedTuple):
    world_status:str
    reasons:str
    slots:tuple[Ref,...]
    held_demands:int
    effect_flags:tuple[()]


class _FixtureBinding:
    # Immutable in ordinary host use; not process security or native provenance.
    __slots__=("catalog","base","initial","terminal","claim","issued")

    def __init__(self,key,catalog,base,initial,terminal,claim):
        if key is not _COMPLETION_SEAL or getattr(self,"issued",None) is not None:
            raise TypeError("fixture completion needs a reviewed pair")
        for name,value in zip(self.__slots__,(catalog,base,initial,terminal,claim,key)):
            object.__setattr__(self,name,value)

    def __setattr__(self,name,value):
        raise AttributeError("immutable fixture completion binding")

    def __delattr__(self,name):
        raise AttributeError("immutable fixture completion binding")

    def __copy__(self):
        return self

    def __deepcopy__(self,memo):
        return self

    def __reduce_ex__(self,protocol):
        raise TypeError("completion binding cannot be serialized")


class Completion(NamedTuple):
    stamp:Stamp
    actor:str
    decision:str
    anchor:str
    paper_subject:str | None
    proof:str
    binding:_FixtureBinding | None=None


class Settled(NamedTuple):
    world_status:str
    state:str
    ledger:Ledger | None
    virtual_completions:tuple[tuple[str,str],...]
    effect_flags:tuple[()]


def _in(x:object,lo:int,hi:int) -> bool:
    return type(x) is int and lo<=x<=hi


def _s(x:object,opts) -> bool:
    return type(x) is str and x in opts


def _digest(s:object) -> bool:
    return type(s) is str and len(s)==64 and all(v in "0123456789abcdef" for v in s)


def _catalog(c:object) -> bool:
    return (type(c) is Catalog and getattr(c,"_Catalog__issued",None) is _CATALOG_SEAL and
            type(getattr(c,"_Catalog__houses",None)) is MappingProxyType)


def _stamp(s:object,h:House) -> bool:
    return (type(s) is Stamp and all(type(x) is str for x in s[:6]) and
            s[:6]==(STOCK,ROSTER,SCOPE,h.family,h.site,h.home) and
            _in(s.epoch,1,10**9) and _in(s.day,0,TIME_MAX) and _in(s.minute,0,1439) and _in(s.frame,1,10**9))


def _clock(s:Stamp) -> int:
    return 96*s.day+s.minute//15


def _ledger(m:object,h:House) -> bool:
    return (type(m) is Ledger and _s(m.kind,("hypothetical_ledger_only",)) and _s(m.family,(h.family,)) and
            _in(m.epoch,1,10**9) and _in(m.day,0,TIME_MAX) and _in(m.week,m.day//7,m.day//7) and
            _in(m.last_slot,m.day*96-1,m.day*96+95) and _in(m.raw,0,PANTRY_CAP) and
            _in(m.prepared,0,PANTRY_CAP) and m.raw+m.prepared<=PANTRY_CAP and
            _in(m.dirty,0,MAX_DIRT) and _in(m.clean_day,-1,m.day) and type(m.loads) is tuple and len(m.loads)==2 and
            all(type(l) is Load and _s(l.actor,(a.identity,)) and _in(l.unpaid,0,672) and _in(l.rest,0,672)
                for l,a in zip(m.loads,h.adults)))


def new_ledger(c:Catalog,family:str,epoch:int,day:int,raw:int,prepared:int,dirty:int) -> Ledger:
    if not _catalog(c) or not _s(family,c.houses) or not _in(day,0,TIME_MAX):
        raise ValueError("unbound fictional family model")
    h=c.houses[family]
    q=Ledger("hypothetical_ledger_only",family,epoch,day,day//7,day*96-1,raw,prepared,dirty,-1,
             tuple(Load(a.identity,0,0) for a in h.adults))
    if not _ledger(q,h):raise ValueError("bounded fictional pantry/household ledger")
    return q


def _adult(a:object,x:AdultRow,h:House,s:Stamp) -> bool:
    return (type(a) is Adult and a.stamp is s and _s(a.identity,(x.identity,)) and _in(a.age,x.age,x.age)
            and _s(a.role,(x.stock_role,)) and _s(a.home,(h.home,)) and
            _s(a.place_kind,("common","own_bed","yard","garden","bakery","away","unknown")) and
            _s(a.anchor,h.common+(x.bed,h.yard,h.home+"_garden",h.home+"_garden_b","bogiston_counter",
                                  "bogiston_staff","bogiston_assistant","none")) and
            _s(a.own_access,("fixture_verified","unknown","blocked")) and
            _s(a.occupancy,("clear_or_same","occupied","unknown")) and
            _s(a.priority,("available","busy","safety","unknown")) and
            _in(a.hunger,0,100) and _in(a.fatigue,0,100) and _in(a.wander_milli,0,1000))


def _care(d:object,h:House,s:Stamp) -> bool:
    return (type(d) is PaperCare and d.stamp is s and _s(d.subject,tuple(p.identity for p in h.paper))
            and _s(d.home,(h.home,)) and _s(d.kind,("paper_child","paper_elder"))
            and _s(d.paper_presence,("same_home_common_fixture","unseen","away"))
            and _s(d.common_room_projection,(h.home+"_common_room_fixture",))
            and _s(d.willingness,("check_in_requested","unconfirmed","declined")))


def _duty(d:object,h:House,s:Stamp) -> bool:
    return (type(d) is Duty and d.stamp is s and _s(d.actor,tuple(x.identity for x in h.adults)) and
            _s(d.kind,DUTY_KINDS) and _s(d.site,("sarband","bogiston","chashmasor")) and
            _s(d.target,("bogiston_staff","bogiston_assistant","bogiston_counter","bog_home_02_garden",
                         "bog_home_02_garden_b","school","farm","orchard","pasture","animal","clinic","workshop"))
            and _digest(d.program_sha256) and
            _s(d.state,("at_original_post_in_fixture","ready_for_dry_handoff_review",
                        "retain_reported_own_garden_reference","start_at_current_own_garden_reference","draft","unknown","closed")))


def _frame(f:object,h:House) -> bool:
    if (type(f) is not Frame or not _stamp(f.stamp,h) or type(f.adults) is not tuple or len(f.adults)!=2 or
        not all(_adult(a,x,h,f.stamp) for a,x in zip(f.adults,h.adults)) or type(f.slots) is not UseSlots or
        not all(_s(v,("fixture_available","busy","unknown")) for v in f.slots) or
        type(f.demands) is not tuple or len(f.demands)>len(h.paper) or not all(_care(x,h,f.stamp) for x in f.demands) or
        type(f.duties) is not tuple or len(f.duties)>2 or not all(_duty(x,h,f.stamp) for x in f.duties)):
        return False
    if len({d.subject for d in f.demands})!=len(f.demands) or len({x.actor for x in f.duties})!=len(f.duties):
        return False
    w=f.weather
    return (w is None or (type(w) is Weather and all(_in(x,0,1000) for x in w[:3])
            and _s(w.surface,("dry","wet","unknown")) and type(w.approaching) is bool))


def _in_windows(minute,windows):
    return any(a<=minute<b for a,b in windows)


def _dry(w):
    return w is not None and w.surface=="dry" and not w.approaching and all(x<=t for x,t in zip(w[:3],(80,730,550)))


def _current_zone(a,h,x):
    if a.own_access!="fixture_verified" or a.occupancy!="clear_or_same":return "unverified"
    if a.place_kind=="common" and a.anchor in h.common:return "common"
    if a.place_kind=="own_bed" and a.anchor==x.bed:return "own_bed"
    if a.place_kind=="yard" and a.anchor==h.yard:return "yard"
    if a.place_kind=="garden" and h.home=="bog_home_02" and (
        (a.identity=="bog_said" and a.anchor=="bog_home_02_garden") or
        (a.identity=="bog_zebo" and a.anchor=="bog_home_02_garden_b")):return "garden"
    if a.place_kind=="bakery" and h.site=="bogiston" and a.anchor in ("bogiston_counter","bogiston_staff","bogiston_assistant"):
        return "bakery"
    if a.place_kind in ("away","unknown") and a.anchor=="none":return "away"
    return "unverified"


def _external(a,h,zone,d,minute,weather):
    if d is None:
        return "hold_external_or_garden_duty_without_separate_current_proof" if zone in ("bakery","garden","away") else None
    if d.kind in ("school","field","orchard","animal","clinic","workshop"):
        return "hold_no_mapped_current_assignment_for_"+d.kind
    if not _dry(weather):
        return "hold_external_or_garden_exposure_unknown_or_unsafe"
    if d.site!=h.site or d.target!=a.anchor:
        return "hold_external_scope_or_separate_venue_mismatch"
    if (d.kind=="bakery_work" and zone=="bakery" and h.site=="bogiston" and d.program_sha256==BAKERY and
        a.identity in WORK_WINDOWS and d.target==("bogiston_staff" if a.identity=="bog_rustam" else "bogiston_assistant")
        and d.state=="at_original_post_in_fixture" and 390<=minute<990 and _in_windows(minute,(WORK_WINDOWS[a.identity],))):
        return "preserve_existing_bakery_post_reference"
    if (d.kind=="bakery_customer" and zone=="bakery" and h.site=="bogiston" and d.program_sha256==BAKERY and
        a.identity in SHOPPERS and d.target=="bogiston_counter" and d.state=="ready_for_dry_handoff_review" and 390<=minute<990):
        return "existing_bakery_customer_reference_no_purchase"
    if (d.kind=="own_home_garden" and zone=="garden" and h.home=="bog_home_02" and d.program_sha256==GARDEN and
        d.state in ("retain_reported_own_garden_reference","start_at_current_own_garden_reference") and
        _in_windows(minute,GARDEN_WINDOWS) and (a.identity=="bog_said" or a.wander_milli>350)):
        return "preserve_own_garden_reference_no_harvest"
    return "hold_external_unverified_role_window_or_receipt"


def _fail(n):
    return Plan(HOLD,n,(),0,())


def choose(c:Catalog,m:Ledger,initial:Frame,terminal:Frame) -> Plan:
    if not _catalog(c) or type(m) is not Ledger or not _s(m.family,c.houses):
        return _fail("unbound_fictional_household")
    h=c.houses[m.family]
    if not _ledger(m,h) or not _frame(initial,h) or not _frame(terminal,h):
        return _fail("malformed_ownership_or_detached_snapshot")
    if initial.stamp is not terminal.stamp or initial!=terminal:
        return _fail("capture_changed_or_unpaired")
    o=terminal;s=o.stamp
    if m.epoch!=s.epoch or s.day<m.day or s.day>m.day+1 or _clock(s)<=m.last_slot:
        return _fail("stale_epoch_spent_slice_or_unobserved_day_gap")
    zones={a.identity:_current_zone(a,h,x) for a,x in zip(o.adults,h.adults)}
    live=[a.anchor for a in o.adults if zones[a.identity] in ("common","own_bed","garden","bakery")]
    if len(live)!=len(set(live)):
        return _fail("contradictory_exclusive_current_anchor")
    identities=tuple(a.identity for a in o.adults)
    duty={d.actor:d for d in o.duties}
    counts={x.actor:0 if s.day//7!=m.week else x.unpaid for x in m.loads}
    # Rotating deterministic tie order; least prior confirmed unpaid work wins
    # otherwise equally suitable domestic claims. Neither role nor sex ties it.
    turn={k:(i-s.day)%2 for i,k in enumerate(identities)}
    ans={}
    def give(a,n,anchor=None,paper=None):
        ans[a.identity]=Ref(a.identity,n,anchor,paper)
    for a in o.adults:
        z=zones[a.identity]
        if z=="unverified" or a.priority=="unknown":
            give(a,"hold_unknown_current_access_or_priority")
        elif a.priority=="safety":
            give(a,"preserve_ordinary_safety_without_new_route")
        elif a.fatigue>=75:
            if z in ("own_bed","common"):
                give(a,"rest",a.anchor)
            else:
                give(a,"hold_tired_away_do_not_route_home")
        elif a.priority=="busy":
            give(a,"preserve_existing_other_priority")
        else:
            ext=_external(a,h,z,duty.get(a.identity),s.minute,o.weather)
            if ext is not None:
                give(a,ext,a.anchor if ext in ("preserve_existing_bakery_post_reference",
                     "existing_bakery_customer_reference_no_purchase","preserve_own_garden_reference_no_harvest") else None)
    def available():
        return [a for a in o.adults if a.identity not in ans and zones[a.identity]=="common"]
    def fair(pool):
        return min(pool,key=lambda a:(counts[a.identity],turn[a.identity],a.identity))
    meal_now=_in_windows(s.minute,MEAL_WINDOWS)
    hunger=lambda a:a.hunger>57 or (meal_now and a.hunger>=45)
    diners=sorted((a for a in available() if hunger(a)),key=lambda a:(-a.hunger,counts[a.identity],turn[a.identity]))
    for a in diners[:m.prepared]:
        give(a,"meal",a.anchor)
    depend={d.identity:d for d in h.paper}
    accepted=0
    if o.slots.care=="fixture_available":
        # All recipients are explicitly NOT stock bodies. A paper check-in can
        # be proposed only within the matched room and direct family relation.
        for care in sorted(o.demands,key=lambda d:(d.kind!="paper_child",d.subject)):
            dossier=depend[care.subject]
            ok=care.kind==dossier.role and care.paper_presence=="same_home_common_fixture" and care.willingness=="check_in_requested"
            eligible=[a for a in available() if a.identity in dossier.direct_allowed_adults and
                      a.fatigue<65 and not hunger(a)]
            if ok and eligible:
                a=fair(eligible)
                give(a,"paper_child_check_in" if care.kind=="paper_child" else "paper_elder_help",a.anchor,care.subject)
                accepted=1
                break
    if o.slots.prep=="fixture_available" and m.raw>0 and m.prepared<IDEAL_PREPARED and available():
        eligible=[a for a in available() if a.fatigue<65]
        missing=any(hunger(a) for a in available()) or (meal_now and m.prepared==0)
        if eligible and missing:
            a=fair(eligible);give(a,"cook",a.anchor)
    if o.slots.cleaning=="fixture_available" and m.dirty>0 and m.clean_day!=s.day and _in_windows(s.minute,CLEAN_WINDOWS[s.day%7>=5]):
        eligible=[a for a in available() if a.fatigue<58 and not hunger(a)]
        if eligible:
            a=fair(eligible);give(a,"clean",a.anchor)
    for a in o.adults:
        if a.identity in ans:continue
        z=zones[a.identity]
        if z in ("own_bed","common") and (a.fatigue>52 or s.minute<330 or s.minute>=1275):
            give(a,"rest",a.anchor)
        elif z=="common" and hunger(a):
            give(a,"hold_no_current_prepared_portion")
        elif z=="common":
            give(a,"own_common_family_time_reference" if _in_windows(s.minute,FAMILY_TIME) else "quiet_own_home_reference",a.anchor)
        elif z=="own_bed":
            give(a,"already_at_own_bed_reference",a.anchor)
        elif z=="yard":
            give(a,"own_yard_reference" if _dry(o.weather) else "hold_yard_exposure_without_moving",
                 a.anchor if _dry(o.weather) else None)
        else:
            give(a,"hold_not_a_current_own_indoor_slot")
    return Plan(HOLD,"two_adult_proposal_only",tuple(ans[k] for k in identities),len(o.demands)-accepted,())


def fixture_completion(c:Catalog,m:Ledger,initial:Frame,terminal:Frame,completed:Ref) -> Completion | None:
    """Explicit caller report of one completed toy proposal, not a native observer.

    Its evidence belongs to these exact immutable capture objects and this
    exact base ledger instance; a same-stamp recapture needs a new report.
    """
    if (type(completed) is not Ref or type(completed.actor) is not str or not _s(completed.decision,DOMESTIC)
            or type(completed.existing_anchor) is not str or
            (completed.paper_subject is not None and type(completed.paper_subject) is not str)):
        return None
    plan=choose(c,m,initial,terminal)
    if plan.reasons!="two_adult_proposal_only" or completed not in plan.slots:
        return None
    receipt=_FixtureBinding(_COMPLETION_SEAL,c,m,initial,terminal,completed)
    return Completion(initial.stamp,*completed,"explicit_fixture_completion_only",receipt)


def _bound_fixture_completion(x,c,m,initial,terminal):
    receipt=x.binding
    return (type(receipt) is _FixtureBinding and getattr(receipt,"issued",None) is _COMPLETION_SEAL and
            receipt.catalog is c and receipt.base is m and receipt.initial is initial and receipt.terminal is terminal and
            receipt.claim==(x.actor,x.decision,x.anchor,x.paper_subject))


def settle(c:Catalog,m:Ledger,initial:Frame,terminal:Frame,confirmed:tuple[Completion,...]) -> Settled:
    """Explicit demonstration-only commits can change an in-memory toy ledger."""
    plan=choose(c,m,initial,terminal)
    if plan.reasons!="two_adult_proposal_only":
        return Settled(HOLD,plan.reasons,None,(),())
    if (type(confirmed) is not tuple or len(confirmed)>2 or
        any(type(x) is not Completion or x.stamp is not initial.stamp or type(x.actor) is not str or
            not _s(x.decision,DOMESTIC) or type(x.anchor) is not str or
            (x.paper_subject is not None and type(x.paper_subject) is not str) or
            not _s(x.proof,("explicit_fixture_completion_only",)) for x in confirmed) or
        len({x.actor for x in confirmed})!=len(confirmed)):
        return Settled(HOLD,"invalid_synthetic_confirmation",None,(),())
    accepted={(q.actor,q.decision,q.existing_anchor,q.paper_subject) for q in plan.slots if q.decision in DOMESTIC}
    if not {(x.actor,x.decision,x.anchor,x.paper_subject) for x in confirmed}<=accepted:
        return Settled(HOLD,"unmatched_synthetic_completion_no_resource_change",None,(),())
    if not all(_bound_fixture_completion(x,c,m,initial,terminal) for x in confirmed):
        return Settled(HOLD,"unbound_or_replaced_synthetic_completion",None,(),())
    s=initial.stamp
    newweek=s.day//7
    acts={x.actor:x.decision for x in confirmed}
    loads=tuple(Load(l.actor,(0 if newweek!=m.week else l.unpaid)+int(acts.get(l.actor) in CHORE),
                     (0 if newweek!=m.week else l.rest)+int(acts.get(l.actor)=="rest")) for l in m.loads)
    made=sum(k=="cook" for k in acts.values())
    ate=sum(k=="meal" for k in acts.values())
    clean=sum(k=="clean" for k in acts.values())
    result=Ledger(m.kind,m.family,m.epoch,s.day,newweek,_clock(s),m.raw-made,m.prepared+made-ate,m.dirty-clean,
                  s.day if clean else m.clean_day,loads)
    if not _ledger(result,c.houses[m.family]):
        return Settled(HOLD,"bounded_virtual_ledger_refused",None,(),())
    return Settled(HOLD,"hypothetical_ledger_projection_only",result,tuple((k,acts[k]) for k in acts),())
