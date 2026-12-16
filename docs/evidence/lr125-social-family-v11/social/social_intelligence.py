"""LR-125 Lane 2: inert rural social decisions, independent of native OROM."""
from dataclasses import dataclass, field, replace
from types import MappingProxyType
import math

import household_scope as H
import presence_arbitration as O

SCHEMA="orom.lr125.detached-social-intelligence/2"
OWNER="9108b5c0b56a49be9161e50a3b7c43d59baf3a71"
HOUSEHOLD="e6355c9b7af4655e157673998813c2cb4e576f87"
OCCUPANCY="a98288ddf09af33bc90f9863b4724e63cbc0ffea"
PATH_SCHEMA="orom.lr125.illustrative-local-public-paths/1"
CAP=8
FAMILIAR_TTL=172800
TRUST_TTL=43200
TRUST_GAP=300
COOLDOWN=180
REFUSAL_PAUSE=900
DAY=86400
MAX=H.MAX_TICK
PURPOSE=("ordinary_visit","relative_check_in","wedding_public","community_gathering")
GOALS=("observe","greet","conversation","offer_invitation","accept_invitation","hospitality","return_home","door")
OBSERVATION=("remember_introduction","respectful_conversation","declined_contact")
WEATHER=("clear","storm","unsafe","unknown")
DUTY=("clear","school","work","care","household","unknown")
TONES=("reserved","sociable","practical")
LEARNED=("acquaintance","known_neighbor","known_coworker","reported_relative")
EFFECTS=tuple(H.EFFECTS)+(
    "may_change_player_seat_or_occupancy","may_send_or_accept_actual_invitation","may_command_route",
    "may_change_door_or_inventory","may_change_schedule_or_clinical_state","may_reveal_private_home_or_map")
_SEAL=object()
# New controlled travel arithmetic, never a surveyed/installed route.
# Exact endpoint names are already documented in LR-118 source; distances,
# timing and path identifiers below are illustrative, not geography claims.
HOME_ANCHOR=MappingProxyType({"sarband":"tea_yard_0_0","bogiston":"bogiston_tea_yard_0_0",
                             "chashmasor":"chashmasor_tea_yard_0_0"})
PATH_ROWS=(
    ("sarband_yard_out","tea_yard_0_0","tea_yard_1_0",90,118),
    ("sarband_yard_back","tea_yard_1_0","tea_yard_0_0",90,122),
    ("bogiston_yard_out","bogiston_tea_yard_0_0","bogiston_tea_yard_1_0",110,145),
    ("bogiston_yard_back","bogiston_tea_yard_1_0","bogiston_tea_yard_0_0",110,149),
    ("sarband_bogiston","tea_yard_0_0","bogiston_tea_yard_0_0",1500,2100),
    ("bogiston_sarband","bogiston_tea_yard_0_0","tea_yard_0_0",1500,2150),
    ("bogiston_chashmasor","bogiston_tea_yard_0_0","chashmasor_tea_yard_0_0",1700,2430),
    ("chashmasor_bogiston","chashmasor_tea_yard_0_0","bogiston_tea_yard_0_0",1700,2470),
)


@dataclass(frozen=True,slots=True)
class DirectPair:
    """Optional L1-style verification only; projected roles never guide access."""
    moment: H.Moment
    actor: str
    other: str
    explicit_roles_of_other: tuple[str,...]
    explicit_roles_of_actor: tuple[str,...]
    projected_lineage_roles: tuple[str,...]=()
    provenance: str="exact_authored_fictional_roster"
    source_roster_ref: str=H.ROSTER
    source_policies: tuple[str,str]=(HOUSEHOLD,OCCUPANCY)


@dataclass(frozen=True,slots=True)
class Need:
    moment: H.Moment
    actor: str
    safe: bool|None
    weather: str
    tired: bool|None
    duty: str
    available_until: int
    walk_budget_m: int
    tone: str
    social_interest: bool|None


@dataclass(frozen=True,slots=True)
class Pair:
    moment: H.Moment
    actor: str
    other: str
    place: str
    actor_willing: bool
    other_willing: bool
    other_available: bool


@dataclass(frozen=True,slots=True)
class Event:
    moment: H.Moment
    event_id: int
    kind: str
    contact: H.Contact
    pair: Pair


@dataclass(frozen=True,slots=True)
class Offer:
    """Addressed fictional notice; this does not prove the issuer is there."""
    moment: H.Moment
    offer_id: int
    issuer: str
    guest: str
    place: str
    purpose: str
    starts: int
    ends: int
    available_self_report: bool


@dataclass(frozen=True,slots=True)
class Path:
    moment: H.Moment
    actor: str
    offer_id: int
    path_id: str
    start_place: str
    end_place: str
    provenance: str
    observed_route_state: str


@dataclass(frozen=True,slots=True)
class Slice:
    moment: H.Moment
    need: Need
    goal: str
    target: str|None=None
    place: str|None=None
    seen: H.SeenPlace|None=None
    contact: H.Contact|None=None
    pair: Pair|None=None
    observed: Event|None=None
    direct_pair: DirectPair|None=None
    offer: Offer|None=None
    outbound: Path|None=None
    inbound: Path|None=None
    own_household: O.Snapshot|None=None
    leave_event_now: bool=False


@dataclass(frozen=True,slots=True)
class MemoryRow:
    other: str
    label: str
    level: int
    learned_at: int
    last_good: int
    pause_until: int


@dataclass(frozen=True,slots=True)
class Visit:
    offer_id: int
    host: str
    place: str
    purpose: str
    starts: int
    ends: int
    phase: str
    not_before: int # Earliest compatible clock in THIS illustrative path fixture.
    deadline: int   # Toy ETA/grace, not an inferred arrival.


@dataclass(frozen=True,slots=True,eq=False)
class _Origin:
    catalog: H.Catalog
    actor: str
    fixture: str
    epoch: int


@dataclass(frozen=True,slots=True)
class Ledger:
    """Returned fixture state only; immutability is not producer authentication."""
    seal: object=field(repr=False,compare=False)
    catalog: H.Catalog=field(repr=False,compare=False)
    origin: _Origin=field(repr=False,compare=False)
    actor: str
    fixture: str
    epoch: int
    second: int
    event_cursor: int=0
    offer_cursor: int=0
    next_social: int=0
    memory: tuple[MemoryRow,...]=()
    visit: Visit|None=None


@dataclass(frozen=True,slots=True)
class Know:
    level: str
    trust: int=0
    roles: tuple[str,...]=()


@dataclass(frozen=True,slots=True)
class Advice:
    disposition: str
    reason: str
    label: str|None=None
    public_place: str|None=None

    def as_record(self):
        return {"schema":SCHEMA,"disposition":self.disposition,"reason":self.reason,
                "label":self.label,"public_place":self.public_place,
                "effects":dict.fromkeys(EFFECTS,False)}


@dataclass(frozen=True,slots=True)
class Result:
    advice: Advice
    ledger: Ledger|None


def _old(c,p,actor):
    if (type(p) is not Ledger or p.seal is not _SEAL or p.catalog is not c or type(p.origin) is not _Origin
            or p.origin.catalog is not c or not H._actual_resident(c,actor)
            or type(p.actor) is not str or p.actor!=actor or p.origin.actor!=actor or type(p.fixture) is not str
            or p.origin.fixture!=p.fixture or not _whole(p.epoch,1) or p.origin.epoch!=p.epoch
            or not all(_whole(x) for x in (p.second,p.event_cursor,p.offer_cursor,p.next_social))
            or p.next_social>p.second+COOLDOWN or type(p.memory) is not tuple or len(p.memory)>CAP):
        return False
    known=set()
    for m in p.memory:
        if (type(m) is not MemoryRow or not H._actual_resident(c,m.other) or m.other==actor or m.other in known
                or not _choice(m.label,(*LEARNED,"unknown")) or not _whole(m.level,0,3)
                or not _whole(m.learned_at,0,p.second) or not _whole(m.last_good,m.learned_at,p.second)
                or not _whole(m.pause_until,0,_time_add(p.second,REFUSAL_PAUSE))):
            return False
        known.add(m.other)
    v=p.visit
    return (v is None or (type(v) is Visit and _whole(v.offer_id,1) and v.offer_id==p.offer_cursor
            and H._actual_resident(c,v.host) and v.host!=actor and _key(v.place) and v.place in c.public_places
            and _choice(v.purpose,PURPOSE) and _choice(v.phase,("outbound_advice","arrived_observed","homebound_advice"))
            and _whole(v.starts,0,p.second) and _whole(v.ends,v.starts+1) and
            _whole(v.not_before,v.starts) and _whole(v.deadline,v.not_before)))


def _key(v):
    return H.is_id(v)


def _whole(v,low=0,high=MAX):
    return H.whole(v,low,high)


def _truth(v):
    return v is None or type(v) is bool


def _choice(v,allowed):
    return H.one_of(v,allowed)


def _public(c,site,place):
    return _key(place) and c.public_places.get(place)==site


def _finite_distance(v):
    return type(v) in (float,int) and 0<=v<2.8 and math.isfinite(v)


def _time_add(x,d):
    return min(MAX,x+d)


def start(c,now,actor):
    if (not H._catalog(c) or not H._moment(now) or now.second!=0 or not H._actual_resident(c,actor)
            or c.stock_homes[actor].site!=now.site or c.residents[actor].age<18):
        return None
    return Ledger(_SEAL,c,_Origin(c,actor,now.fixture,now.epoch),actor,now.fixture,now.epoch,0)


def _scope(l,now,allow_same=False):
    return (H._moment(now) and l.fixture==now.fixture and l.epoch==now.epoch and
            (now.second>=l.second if allow_same else now.second>l.second))


def _memory_at(l,now):
    return tuple(r for r in l.memory if max(r.learned_at,r.last_good)+FAMILIAR_TTL>now.second
                 or r.pause_until>now.second)


def _entry(l,other,now):
    return next((r for r in _memory_at(l,now) if r.other==other),None)


def _direct(c,actor,other):
    a=H.decide(c,H.Request("recognize",actor,other))
    return a.roles_of_other if a.status=="source_fact" else ()


def _pair_wire(c,now,wire,actor,other):
    if wire is None:
        return True
    return (type(wire) is DirectPair and wire.moment is now and _key(other) and other!=actor and wire.actor==actor and wire.other==other
            and type(wire.actor) is str and type(wire.other) is str and type(wire.provenance) is str
            and wire.provenance=="exact_authored_fictional_roster" and type(wire.source_roster_ref) is str
            and wire.source_roster_ref==H.ROSTER and type(wire.source_policies) is tuple
            and len(wire.source_policies)==2 and all(type(v) is str for v in wire.source_policies)
            and wire.source_policies==(HOUSEHOLD,OCCUPANCY) and type(wire.explicit_roles_of_other) is tuple
            and type(wire.explicit_roles_of_actor) is tuple and type(wire.projected_lineage_roles) is tuple
            and len(wire.projected_lineage_roles)<=4 and all(_key(v) for v in wire.projected_lineage_roles)
            and all(type(x) is str for x in (*wire.explicit_roles_of_other,*wire.explicit_roles_of_actor))
            and wire.explicit_roles_of_other==_direct(c,actor,other)
            and wire.explicit_roles_of_actor==_direct(c,other,actor))


def know(c,ledger,now,observer,other):
    """Facts and memory only; no place, availability, consent, or age output."""
    if (not _old(c,ledger,observer) or not _scope(ledger,now,allow_same=True)
            or not _key(other) or other==observer):
        return Know("unknown")
    roles=_direct(c,observer,other)
    r=_entry(ledger,other,now)
    trust=0 if r is None or r.pause_until>now.second or now.second-r.last_good>=TRUST_TTL else r.level
    return Know("canonical_direct_kin",trust,roles) if roles else (
        Know(r.label,trust) if r is not None and r.label in LEARNED else Know("unknown"))


def _has_known_person(c,ledger,now,other,remote=False):
    k=know(c,ledger,now,ledger.actor,other)
    if k.level=="canonical_direct_kin":
        return True
    return k.level in LEARNED[:-1] and k.trust>=(2 if remote else 1)


def _path(c,now,actor,offer_id,w,start,end):
    if (type(w) is not Path or w.moment is not now or w.actor!=actor or type(w.actor) is not str
            or not _whole(w.offer_id,1) or w.offer_id!=offer_id or not _key(w.path_id)
            or not _key(start) or not _key(end) or start==end
            or type(w.start_place) is not str or type(w.end_place) is not str
            or w.start_place!=start or w.end_place!=end
            or not _choice(w.provenance,(PATH_SCHEMA,)) or not _choice(w.observed_route_state,("current_fixture_clear",))
            or start not in c.public_places or end not in c.public_places):
        return None
    matches=tuple((d,t) for pid,a,b,d,t in PATH_ROWS if pid==w.path_id and a==start and b==end)
    return matches[0] if len(matches)==1 else None


def _at_public(c,q,actor,place):
    s=q.seen; m=q.moment
    return type(s) is H.SeenPlace and s.moment is m and type(s.observer) is str and s.observer==actor and (
        type(s.place) is str and s.place==place and s.physically_seen is True and _public(c,m.site,place)
        and H.decide(c,H.Request("familiar_place",actor,place=place),H.Frame(m,seen=s)).status=="advice")


def _pair(c,now,actor,other,place,p,mutual=True):
    return (type(p) is Pair and p.moment is now and all(_key(v) for v in (p.actor,p.other,p.place))
            and p.actor==actor and p.other==other and p.place==place and actor!=other
            and H._actual_resident(c,other) and c.residents[other].age>=18
            and all(type(x) is bool for x in (p.actor_willing,p.other_willing,p.other_available))
            and (not mutual or (p.actor_willing and p.other_willing and p.other_available)))


def _visible(c,now,actor,other,place,contact):
    return (type(contact) is H.Contact and contact.moment is now and type(contact.observer) is str
            and contact.observer==actor and type(contact.other) is str and contact.other==other
            and type(contact.place) is str and contact.place==place and _finite_distance(contact.distance_m)
            and H.decide(c,H.Request("greet",actor,other,place),H.Frame(now,contact=contact)).status=="advice")


def _learn(c,q,l):
    now=q.moment; actor=l.actor; obs=q.observed
    if obs is None:
        return l,None
    if (type(obs) is not Event or obs.moment is not now or not _whole(obs.event_id,l.event_cursor+1)
            or not _choice(obs.kind,OBSERVATION) or type(obs.contact) is not H.Contact):
        return l,"stale_or_invalid_observation"
    x=obs.contact; other=x.other
    if not _key(other) or other==actor or not _key(x.place):
        return l,"personally_observed_public_contact_required"
    old=_entry(l,other,now)
    if not _at_public(c,q,actor,x.place) or not _visible(c,now,actor,other,x.place,x):
        return l,"personally_observed_public_contact_required"
    # Bind both independently supplied consent records to the same current
    # cut BEFORE consuming the event or learning. A copied object identity
    # cannot certify an independent observer; this is still fixture data.
    mutual=obs.kind!="declined_contact"
    if not _pair(c,now,actor,other,x.place,obs.pair,mutual=mutual):
        return l,"observation_pair_not_current_and_reciprocal"
    if (obs.pair is q.pair or not _pair(c,now,actor,other,x.place,q.pair,mutual=False)
            or q.pair!=obs.pair):
        return l,"independent_current_consent_missing_or_conflicting"
    if ((q.target is not None and (not _key(q.target) or q.target!=other))
            or (q.place is not None and (not _key(q.place) or q.place!=x.place))
            or (q.contact is not None and
                (not _visible(c,now,actor,other,x.place,q.contact) or q.contact!=x))):
        return l,"independent_current_observation_conflicts_with_learning"
    if obs.kind=="remember_introduction":
        seen=H.decide(c,H.Request("recognize",actor,other),H.Frame(now,contact=x))
        label=seen.acquaintance
        if seen.reason!="locally_observed_acquaintance" or not _choice(label,LEARNED):
            return l,"introduction_does_not_prove_relationship"
        if (old is None or old.label=="unknown" or
            (old.label=="reported_relative" and label in LEARNED[:-1])):
            # A later physically witnessed introduction can supersede a weak
            # relative report; neither becomes documentary kinship.
            row=MemoryRow(other,label,0 if label=="reported_relative" else 1,now.second,now.second,
                          old.pause_until if old is not None else 0)
        else:
            # No retagging or stacked trust merely because an introduction repeated.
            row=old
    elif obs.kind=="respectful_conversation":
        if x.introduction is not None or old is None or old.label not in LEARNED[:-1] or old.pause_until>now.second:
            return l,"conversation_cannot_infer_relationship_or_override_boundary"
        if now.second-old.last_good>=TRUST_GAP:
            prior=0 if now.second-old.last_good>=TRUST_TTL else old.level
            row=replace(old,level=min(3,prior+1),last_good=now.second)
        else:
            row=old
    else:
        if x.introduction is not None or obs.pair.actor_willing is not True or obs.pair.other_willing is not False:
            return l,"decline_witness_requires_own_intent_and_explicit_other_no"
        row=MemoryRow(other,"unknown",0,now.second,now.second,_time_add(now.second,REFUSAL_PAUSE)) if old is None else (
            replace(old,level=max(0,old.level-1),pause_until=_time_add(now.second,REFUSAL_PAUSE)))
    rows=[r for r in l.memory if r.other!=other]+[row]
    # Recent boundaries have eviction priority. Overflow from a ninth live
    # refusal is held by the separate packet; never evict a live refusal.
    if sum(m.pause_until>now.second for m in rows)>CAP:
        return l,"active_boundary_capacity_do_not_forget_refusal"
    rows.sort(key=lambda k:(k.pause_until<=now.second,-max(k.learned_at,k.last_good),k.other))
    return replace(l,memory=tuple(rows[:CAP]),event_cursor=obs.event_id),None


def _hold(l,reason):
    return Result(Advice("hold",reason),l)


def _info(l,reason,label,place=None,cooldown=False):
    if cooldown:
        l=replace(l,next_social=_time_add(l.second,COOLDOWN))
    return Result(Advice("information_only",reason,label,place),l)


def _household(c,q,actor):
    if q.own_household is None:
        return None
    if type(q.own_household) is not O.Snapshot or q.own_household.moment is not q.moment:
        return False
    v=O.resolve(c,q.moment,q.own_household,trace_focus=actor)
    if v.status!="reviewed_fixture" or v.trace is None or any(v.as_record()["effects"].values()):
        return False
    row=next((x for x in v.decisions if x.actor==actor),None)
    if row is None:
        return False
    # Only actor's own bounded pattern, never its home or someone else's row.
    return row,v.trace.before_presence_class


def _need(c,now,actor,n):
    return (type(n) is Need and n.moment is now and type(n.actor) is str and n.actor==actor
            and _truth(n.safe) and _choice(n.weather,WEATHER) and _truth(n.tired)
            and _choice(n.duty,DUTY) and _whole(n.available_until,now.second,MAX)
            and _whole(n.walk_budget_m,0,20000) and _choice(n.tone,TONES) and _truth(n.social_interest))


def _offer(c,l,q):
    v=q.offer; actor=l.actor; now=q.moment
    if (type(v) is not Offer or v.moment is not now or type(v.guest) is not str or v.guest!=actor
        or not _whole(v.offer_id,l.offer_cursor+1) or not _key(v.issuer) or v.issuer==actor
        or not H._actual_resident(c,v.issuer) or c.residents[v.issuer].age<18
        or type(q.target) is not str or q.target!=v.issuer or type(q.place) is not str or q.place!=v.place
        or not _key(v.place) or v.place not in c.public_places or not _choice(v.purpose,PURPOSE)
        or not _whole(v.starts) or not _whole(v.ends) or not (v.starts<=now.second<v.ends<=v.starts+21600)
        or v.available_self_report is not True):
        return None
    # A relative-check-in vocabulary item is descriptive only and requires
    # documented reciprocal source kin. No symptoms or medical data exist.
    if v.purpose=="relative_check_in" and (not _direct(c,actor,v.issuer) or not _direct(c,v.issuer,actor)):
        return None
    return v


def _already_met(c,l,q,visit):
    m=q.moment; a=l.actor
    return (_at_public(c,q,a,visit.place) and _pair(c,m,a,visit.host,visit.place,q.pair) and
            _visible(c,m,a,visit.host,visit.place,q.contact) and q.contact.invitation_to_meet_here is True
            and q.target==visit.host and q.place==visit.place)


def _home_anchor(c,l):
    return HOME_ANCHOR[c.stock_homes[l.actor].site]


def _return(c,l,q,from_place,ticket):
    n=q.need; now=q.moment
    home=_home_anchor(c,l)
    # A source-documented public arrival anchor is not an unlocked house.
    if _at_public(c,q,l.actor,home):
        return _info(replace(l,visit=None),"already_observed_home_site_public_anchor","return_arrival_observed",home)
    proof=_path(c,now,l.actor,ticket,q.inbound,from_place,home)
    if proof is None or not _at_public(c,q,l.actor,from_place):
        return _hold(l,"exact_current_own_return_path_or_origin_missing")
    distance,seconds=proof
    if distance>n.walk_budget_m or l.second+seconds+120>n.available_until:
        return _hold(l,"insufficient_observed_return_capacity")
    if l.visit is None:
        # Retain the pure "homeward suggested" state only for explicitly
        # anchored unfinished visits. No general route enumeration.
        return _hold(l,"no_current_visit_to_return_from")
    v=replace(l.visit,phase="homebound_advice",not_before=_time_add(l.second,seconds),
              deadline=_time_add(l.second,seconds+600))
    return _info(replace(l,visit=v),"exact_known_public_return_path_fixture_only","consider_return_home",home)


def _lifecycle(c,l,q):
    v=l.visit; now=q.moment
    if v is None:
        return None
    a=l.actor
    if v.phase=="homebound_advice":
        if now.second>v.deadline:
            return _hold(replace(l,visit=None),"expired_homebound_ticket_retired_no_arrival_attribution")
        if _at_public(c,q,a,_home_anchor(c,l)):
            if now.second<v.not_before:
                return _hold(l,"early_return_claim_conflicts_with_typed_travel_clock")
            return _info(replace(l,visit=None),"already_observed_home_site_public_anchor",
                         "return_arrival_observed",_home_anchor(c,l))
        return _hold(l,"homebound_requires_new_arrival_observation")
    if v.phase=="outbound_advice":
        if now.second>=v.ends or now.second>v.deadline or q.goal=="return_home" or q.leave_event_now:
            # Late arrival/time expiry is not proof that the visit happened.
            home=_home_anchor(c,l)
            if _at_public(c,q,a,home):
                return _info(replace(l,visit=None),"proposed_visit_not_observed_and_already_at_home_site",
                             "proposal_expired_without_visit",home)
            return _return(c,l,q,q.seen.place if type(q.seen) is H.SeenPlace else None,v.offer_id)
        matched=_already_met(c,l,q,v)
        if matched and now.second<v.not_before:
            return _hold(l,"early_visit_claim_conflicts_with_typed_travel_clock")
        if (q.need.social_interest is not True or q.need.available_until<=now.second or
            not (6*3600<=now.second%DAY<20*3600) or not matched):
            return _hold(l,"outbound_requires_explicit_current_arrival_and_reciprocal_welcome")
        return _info(replace(l,visit=replace(v,phase="arrived_observed")),"witnessed_public_arrival_not_assignment",
                     "public_visit_already_observed",v.place,cooldown=True)
    if v.phase!="arrived_observed":
        return _hold(l,"invalid_or_unsupported_visit_state")
    if q.goal=="return_home" or q.leave_event_now or now.second>=v.ends:
        return _return(c,l,q,q.seen.place if type(q.seen) is H.SeenPlace else None,v.offer_id)
    return _hold(l,"visit_already_observed_no_repeated_social_command")


def _plans(c,l,q):
    n=q.need; now=q.moment; actor=l.actor
    v=_offer(c,l,q)
    if v is None:
        return _hold(l,"addressed_current_public_offer_unproven_or_already_used")
    loc=q.seen.place if type(q.seen) is H.SeenPlace else None
    if not _at_public(c,q,actor,loc):
        return _hold(l,"current_personally_seen_public_origin_missing")
    if not _pair_wire(c,now,q.direct_pair,actor,v.issuer):
        return _hold(l,"direct_kin_wire_does_not_match_exact_source")
    is_remote=c.public_places[v.place]!=now.site
    prior=_entry(l,v.issuer,now)
    if prior is not None and prior.pause_until>now.second:
        return _hold(l,"explicit_current_personal_boundary")
    if not _has_known_person(c,l,now,v.issuer,is_remote):
        return _hold(l,"host_not_personally_known_or_verified_direct_family")
    remaining=v.ends-now.second
    # Short personal visits are not assumed to occupy the full community event.
    dwell=240 if v.purpose in ("ordinary_visit","relative_check_in") else 720
    linger=min(remaining,dwell)
    if linger<120:
        return _hold(l,"meeting_window_too_short")
    ticket=Visit(v.offer_id,v.issuer,v.place,v.purpose,v.starts,v.ends,"outbound_advice",now.second,now.second)
    if v.place==loc:
        if not _already_met(c,l,q,ticket):
            return _hold(l,"public_host_is_not_currently_reciprocal_or_available")
        # A same-place acceptance at an away site still needs a return plan
        # before choosing a visit or hospitality, not proof of future travel.
        home=_home_anchor(c,l)
        back=(0,0) if loc==home else _path(c,now,actor,v.offer_id,q.inbound,loc,home)
        if back is None:
            return _hold(l,"exact_current_return_path_missing")
        if back[0]>n.walk_budget_m or now.second+linger+back[1]+120>n.available_until:
            return _hold(l,"insufficient_observed_visit_and_return_capacity")
        label={"ordinary_visit":"public_visit_already_observed","relative_check_in":"relative_check_in_social_only",
               "wedding_public":"wedding_meeting_already_observed","community_gathering":"community_meeting_already_observed"}[v.purpose]
        return _info(replace(l,offer_cursor=v.offer_id,visit=replace(ticket,phase="arrived_observed")),
                     "current_reciprocal_public_meet_without_occupancy_authority",label,v.place,cooldown=True)
    out=_path(c,now,actor,v.offer_id,q.outbound,loc,v.place)
    back=_path(c,now,actor,v.offer_id,q.inbound,v.place,_home_anchor(c,l))
    if out is None or back is None:
        return _hold(l,"exact_current_direct_outbound_and_return_paths_required")
    dm,dt=out; bm,bt=back
    # Neither scheduled availabilities nor weather are promised into the
    # future. These are conservative planning constraints for dry fixtures.
    dusk=now.second-now.second%DAY+20*3600
    if (dm+bm>n.walk_budget_m or now.second+dt+linger>=v.ends or
        now.second+dt+linger+bt+300>min(n.available_until,dusk)):
        return _hold(l,"insufficient_observed_visit_and_return_capacity")
    ticket=replace(ticket,not_before=_time_add(now.second,dt),deadline=_time_add(now.second,dt+600))
    return _info(replace(l,offer_cursor=v.offer_id,visit=ticket),"typed_illustrative_paths_no_dispatch",
                 "consider_public_visit_with_return",v.place,cooldown=True)


def _local(c,l,q):
    n=q.need; now=q.moment; a=l.actor; other=q.target
    target_is_key=_key(other) and other!=a
    place=q.place
    if (not target_is_key or not _at_public(c,q,a,place) or not _visible(c,now,a,other,place,q.contact)):
        return _hold(l,"current_public_encounter_unavailable")
    r=_entry(l,other,now)
    if r is not None and r.pause_until>now.second:
        return _hold(l,"explicit_current_personal_boundary")
    if not _pair(c,now,a,other,place,q.pair):
        return _hold(l,"both_available_willing_local_people_required")
    if not _pair_wire(c,now,q.direct_pair,a,other):
        return _hold(l,"direct_kin_wire_does_not_match_exact_source")
    k=know(c,l,now,a,other)
    known=_has_known_person(c,l,now,other)
    if q.goal=="greet":
        if not known and n.tone=="reserved":
            return _hold(l,"reserved_actor_passes_unfamiliar_contact")
        return _info(l,"current_public_contact_only","familiar_public_greeting" if known else "brief_public_greeting",
                     place,cooldown=True)
    if not known:
        return _hold(l,"familiarity_or_direct_kin_unproved")
    if q.goal=="conversation":
        if k.level!="canonical_direct_kin" and n.tone=="reserved" and k.trust<2:
            return _hold(l,"reserved_actor_needs_recent_familiarity")
        return _info(l,"current_reciprocal_public_contact_only","optional_public_conversation",place,cooldown=True)
    if q.goal=="offer_invitation":
        return _info(l,"no_invitation_sent_or_occupancy_reserved","consider_public_invitation",place,cooldown=True)
    if q.goal=="hospitality":
        # No home invitation, resource exchange, cooking or civic-service
        # authority. Even a familiar guest needs a current public welcome.
        if q.contact.invitation_to_meet_here is not True:
            return _hold(l,"explicit_current_public_welcome_absent")
        return _info(l,"public_welcome_only_no_door_service_or_inventory_effect",
                     "consider_public_hospitality",place,cooldown=True)
    return _hold(l,"unsupported_social_goal")


def evaluate(c,now,prior,q):
    """Consume a hypothetical observation. No scene, scheduler, I/O or writes."""
    if (not H._catalog(c) or type(prior) is not Ledger or type(q) is not Slice or not _old(c,prior,prior.actor)
            or not _scope(prior,now) or q.moment is not now or not _need(c,now,prior.actor,q.need)
            or not _choice(q.goal,GOALS) or type(q.leave_event_now) is not bool):
        return _hold(prior if type(prior) is Ledger else None,"invalid_stale_foreign_or_duplicate_packet")
    if (q.goal=="door" or (q.place is not None and
                          (not _key(q.place) or q.place not in c.public_places))):
        return _hold(prior,"private_door_or_nonpublic_destination_not_authorized")
    if q.seen is not None and (type(q.seen) is not H.SeenPlace or q.seen.moment is not now or
                             not _at_public(c,q,prior.actor,q.seen.place)):
        return _hold(prior,"public_origin_unproved_or_stale")
    home=_household(c,q,prior.actor)
    if home is False:
        return _hold(prior,"mismatched_or_conflicting_exact_household_snapshot")
    if home is not None and q.seen is not None and home[1] in O.INDOOR:
        return _hold(prior,"conflicting_public_and_own_indoor_presence")
    if home is not None and home[1] in ("work","school") and q.need.duty=="clear":
        return _hold(prior,"conflicting_current_role_and_availability")
    # Explicit terminal same-Moment inputs; never resurrect an old packet by
    # reassigning its outer stamp or permit a dangling data source to count.
    if any(item is not None and (type(item) is not expected or item.moment is not now) for item,expected in (
           (q.contact,H.Contact),(q.pair,Pair),(q.offer,Offer),(q.outbound,Path),(q.inbound,Path),(q.observed,Event),
           (q.direct_pair,DirectPair))):
        return _hold(prior,"late_or_misbound_packet_component")
    working=replace(prior,second=now.second,memory=_memory_at(prior,now))
    working,error=_learn(c,q,working)
    if error:
        return _hold(prior,error)
    # Expiry is a local bookkeeping observation, not departure, return or
    # a fact about anyone's present location. Preserve the consumed ID.
    expired_homebound=(working.visit is not None and working.visit.phase=="homebound_advice"
                       and now.second>working.visit.deadline)
    if expired_homebound:
        working=replace(working,visit=None)
    n=q.need
    if n.safe is not True or n.weather in ("unsafe","unknown"):
        return _hold(working,"safety_or_weather_requires_hold_no_detour")
    if n.weather=="storm":
        if home is not None and home[0].pattern=="shelter_already_in_own_home":
            return _info(working,"occupied_own_home_observation_only","already_in_own_shelter")
        return _hold(working,"weather_before_route_or_social")
    if n.tired is not False:
        if n.tired is True and home is not None and home[0].pattern=="own_bed_observation_eligible":
            return _info(working,"confirmed_own_rest_only_without_bed_assignment","own_rest_already_feasible")
        return _hold(working,"rest_or_unknown_energy_before_social")
    if n.duty!="clear":
        return _hold(working,"current_obligation_or_unknown_availability")
    out=_lifecycle(c,working,q)
    if out is not None:
        return out
    if expired_homebound and q.goal in ("return_home","observe"):
        return _hold(working,"expired_homebound_ticket_retired_no_arrival_attribution")
    if q.goal=="return_home":
        return _hold(working,"no_current_visit_to_return_from")
    if q.goal=="observe":
        return _hold(working,"no_social_action_from_observation_alone")
    if not (6*3600<=now.second%DAY<20*3600) or n.available_until==now.second:
        return _hold(working,"outside_quiet_hours_or_current_availability")
    if n.social_interest is not True:
        return _hold(working,"no_own_current_social_interest")
    if now.second<working.next_social:
        return _hold(working,"personal_cooldown_prevents_scripted_repetition")
    return _plans(c,working,q) if q.goal=="accept_invitation" else _local(c,working,q)
