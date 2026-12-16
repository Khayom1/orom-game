"""A detached, exact-source policy splice. Observations are hypothetical data.
No clock, scene, I/O, schedule inference, dispatch, permissions or private route.
"""
from dataclasses import dataclass

import household_scope as P

SCHEMA = "orom.lr118.household-presence-read-model/1"
PUBLIC_POLICY = "e6355c9b7af4655e157673998813c2cb4e576f87"
MAX_PARTICIPANTS_PER_SITE = 6    # #90: three documented two-resident homes at each site.
INDOOR = ("own_home", "own_room", "own_bed", "common_room")
OUTSIDE = ("work", "school", "away_unknown")
EFFECTS = (*P.EFFECTS, "may_create_bed_or_seat_assignment", "may_schedule_work_or_school", "may_start_meeting",
           "may_change_occupancy_or_activity", "may_change_weather_or_safety", "may_dispatch_or_read_private_location")


@dataclass(frozen=True, slots=True)
class RoleWindow:
    """A fixture's local absence observation window; never a job/school roster."""
    start: int
    end: int


@dataclass(frozen=True, slots=True)
class Presence:
    moment: P.Moment
    actor: str
    kind: str
    place: str | None = None
    room: int | None = None
    role_window: RoleWindow | None = None


@dataclass(frozen=True, slots=True)
class Intent:
    moment: P.Moment
    actor: str
    frame: P.Frame
    safe_now: bool | None
    tired: bool | None
    wants_family_time: bool | None
    family_other: str | None = None


@dataclass(frozen=True, slots=True)
class Snapshot:
    moment: P.Moment
    shelter_needed: bool | None
    occupied: tuple[Presence, ...]
    intents: tuple[Intent, ...]


@dataclass(frozen=True, slots=True)
class Decision:
    actor: str
    pattern: str
    reason: str


@dataclass(frozen=True, slots=True)
class Trace:
    """Focus-only situation, no private anchors, coordinates or inferred duty."""
    actor: str
    before_presence_class: str
    after_presence_class: str
    reviewed_pattern: str


@dataclass(frozen=True, slots=True)
class Review:
    status: str
    reason: str
    decisions: tuple[Decision, ...] = ()
    trace: Trace | None = None

    def as_record(self):
        t = self.trace
        return {"schema": SCHEMA, "public_household_policy": PUBLIC_POLICY,
                "status": self.status, "reason": self.reason,
                "decisions":[{"actor": d.actor,"pattern": d.pattern,"reason":d.reason} for d in self.decisions],
                "trace": None if t is None else {"actor":t.actor, "before":{"typed_presence":t.before_presence_class},
                    "after":{"typed_presence":t.after_presence_class, "pattern":t.reviewed_pattern}},
                "effects":dict.fromkeys(EFFECTS,False)}


def _truth(value):
    return value is None or type(value) is bool


def _exact_home(catalog, now, actor):
    if not P.is_id(actor):
        return None
    stock = catalog.stock_homes.get(actor)
    person = catalog.residents.get(actor)
    if type(stock) is not P.StockHome or type(person) is not P.Resident or stock.site != now.site:
        return None
    if person.site != stock.site or person.household != stock.household or not P.is_id(person.roster_home):
        return None
    return person.roster_home, stock


def _presence(catalog, now, row):
    if type(row) is not Presence or row.moment is not now:
        return "stale_or_untyped_occupancy"
    exact = _exact_home(catalog, now, row.actor)
    if exact is None:
        return "roster_only_or_nonlocal_occupancy"
    home, stock = exact
    if not P.one_of(row.kind, INDOOR + OUTSIDE):
        return "unknown_occupancy_class"
    if row.kind in ("work","school"):
        window = row.role_window
        if row.place is not None or row.room is not None or type(window) is not RoleWindow:
            return "role_absence_must_not_carry_location_or_room"
        if not (P.whole(window.start) and P.whole(window.end) and window.start <= now.second < window.end):
            return "stale_or_untyped_role_window"
        return None
    if row.role_window is not None:
        return "indoor_or_unknown_cannot_carry_duty_window"
    if row.kind == "away_unknown":
        return None if row.place is None and row.room is None else "unknown_place_cannot_carry_room"
    if not P.is_id(row.place):
        return "untyped_own_location"
    if row.kind == "common_room":
        return None if row.room is None and catalog.common_rooms.get(row.place) == (now.site,home) else "not_exact_own_common_anchor"
    if row.kind == "own_home":
        return None if row.room is None and row.place == home else "not_exact_own_home"
    if not P.whole(row.room,1,2) or row.room != stock.room_index:
        return "not_exact_own_private_room"
    return None if row.place == (stock.bed if row.kind == "own_bed" else home) else "not_exact_own_bed_or_room_anchor"


def _own_access(row, now, actor, home, stock, state, other=False):
    if (type(row) is not P.OwnAccess or row.moment is not now or
        not P.is_id(row.observer) or row.observer != actor or not P.is_id(row.home) or row.home != home or
        not all(type(x) is bool for x in (row.reachable,row.unlocked_access_observed,row.room_access_observed)) or
        not P.one_of(row.bed_state,("unknown","clear","self","occupied"))):
        return False
    if other or state not in ("own_room","own_bed"):
        return (row.bed is None and row.room_index is None and row.bed_state=="unknown" and
                row.room_access_observed is False)
    if row.bed is None and row.room_index is None:
        return row.bed_state=="unknown" and row.room_access_observed is False
    if (not P.is_id(row.bed) or row.bed != stock.bed or not P.whole(row.room_index,1,2) or
        row.room_index != stock.room_index or (not row.room_access_observed and row.bed_state!="unknown")):
        return False
    # A verified contradictory "self"/"clear" reading cannot become a desire.
    # Unknown means absent proof; an existing self-backed bed needs a self witness.
    return (row.bed_state in ("unknown","self") if state=="own_bed" else row.bed_state!="self")


def _intent(catalog, now, item, people):
    if type(item) is not Intent or item.moment is not now:
        return "stale_or_untyped_intent"
    exact = _exact_home(catalog,now,item.actor)
    if exact is None or item.actor not in people:
        return "unobserved_or_nonstock_intent"
    if not all(_truth(x) for x in (item.safe_now,item.tired,item.wants_family_time)):
        return "untyped_needs"
    actor=item.actor
    home,stock=exact
    if item.family_other is not None:
        other = _exact_home(catalog,now,item.family_other)
        if (other is None or item.family_other==actor or other[0]!=home or
            not catalog.directed_roles.get((actor,item.family_other))):
            return "target_is_not_exact_local_stock_kin"
    f=item.frame
    if (type(f) is not P.Frame or f.moment is not now or f.seen is not None or type(f.memory) is not P.Memory or
        type(f.memory.contacts) is not tuple or type(f.memory.places) is not tuple or f.memory.contacts or f.memory.places):
        return "stale_or_nonlocal_upstream_frame"
    presence=people[actor]
    if f.access is not None:
        if presence.kind not in INDOOR or not _own_access(f.access,now,actor,home,stock,presence.kind):
            return "private_or_contradictory_current_access"
    if f.contact is not None or f.other_access is not None:
        target=item.family_other
        if (target is None or target not in people or presence.kind!="common_room" or people[target].kind!="common_room"):
            return "contact_conflicts_with_current_presence"
        other= people[target]
        if f.contact is not None:
            c=f.contact
            if (type(c) is not P.Contact or c.moment is not now or not P.is_id(c.observer) or c.observer!=actor or
                not P.is_id(c.other) or c.other!=target or not P.is_id(c.place) or c.place!=presence.place or
                c.introduction is not None or c.invitation_to_meet_here is not False or
                not all(type(x) is bool for x in (c.visible,c.calm,c.awake,c.seen_together,c.same_common_room)) or
                catalog.common_rooms.get(other.place)!=catalog.common_rooms.get(presence.place)):
                return "stale_or_misbound_current_contact"
        if f.other_access is not None:
            other_home,other_stock=_exact_home(catalog,now,target)
            if not _own_access(f.other_access,now,target,other_home,other_stock,other.kind,other=True):
                return "stale_or_private_partner_access"
    return None


def _held(actor,why):
    return Decision(actor,"none",why)


def _priority(catalog, now, shelter, row, p):
    """Return a final decision unless this actor is available for packet pairing."""
    actor=row.actor
    if p.kind in ("work","school"):
        return _held(actor,"typed_role_absent_from_home_fixture")
    if p.kind=="away_unknown":
        return _held(actor,"local_home_presence_unproved")
    if row.safe_now is False:
        return _held(actor,"unsafe_hold_without_route")
    if row.safe_now is None or shelter is None:
        return _held(actor,"unresolved_safety_or_weather")
    if shelter:
        own_home=catalog.residents[actor].roster_home
        answer=P.decide(catalog,P.Request("return_home",actor,place=own_home),row.frame)
        if answer.status=="advice" and answer.reason=="own_familiar_home_fixture" and answer.place==own_home:
            return Decision(actor,"shelter_already_in_own_home","weather_before_rest_or_family")
        return _held(actor,"safe_own_home_witness_missing")
    if row.tired is None:
        return _held(actor,"unresolved_rest_need")
    if row.tired:
        if p.kind not in ("own_room","own_bed"):
            return _held(actor,"rest_without_current_own_room_no_family_fallback")
        access=row.frame.access
        need_state="self" if p.kind=="own_bed" else "clear"
        if access is None or access.bed_state!=need_state:
            return _held(actor,"own_bed_current_state_unproven")
        stock=catalog.stock_homes[actor]
        answer=P.decide(catalog,P.Request("rest",actor,place=stock.bed),row.frame)
        if (answer.status=="advice" and answer.reason=="own_bed_fixture" and
            answer.place==stock.bed and answer.room_index==stock.room_index):
            return Decision(actor,"own_bed_observation_eligible","rest_before_family_on_exact_current_fixture")
        return _held(actor,"exact_upstream_own_bed_not_advised")
    if row.wants_family_time is not True or row.family_other is None:
        return _held(actor,"no_confirmed_local_family_intent")
    if p.kind!="common_room":
        return _held(actor,"already_present_common_room_required")
    return None


def _paired(catalog, a, b, people):
    ap,bp=people[a.actor],people[b.actor]
    af,bf=a.frame,b.frame
    if (a.family_other!=b.actor or b.family_other!=a.actor or af.contact is None or bf.contact is None or
        af.access is None or bf.access is None or af.other_access is not bf.access or bf.other_access is not af.access
        or type(af.contact.distance_m) not in (float,int) or type(bf.contact.distance_m) not in (float,int)
        or af.contact.distance_m != bf.contact.distance_m):
        return False
    edge=((a,ap,af,b.actor),(b,bp,bf,a.actor))
    for item,p,f,target in edge:
        answer=P.decide(catalog,P.Request("greet",item.actor,target,p.place),f)
        if answer.status!="advice" or answer.reason!="own_shared_room_greeting_fixture" or not answer.roles_of_other:
            return False
    return True


def resolve(catalog, now, snapshot, trace_focus=None):
    """Resolve one supplied snapshot; input data stays unchanged, no plans run."""
    if (not P._catalog(catalog) or not P._moment(now) or type(snapshot) is not Snapshot or
       snapshot.moment is not now or not _truth(snapshot.shelter_needed) or type(snapshot.occupied) is not tuple or
       type(snapshot.intents) is not tuple or not 1<=len(snapshot.occupied)<=MAX_PARTICIPANTS_PER_SITE or
       not 1<=len(snapshot.intents)<=MAX_PARTICIPANTS_PER_SITE):
        return Review("hold_snapshot","stale_or_invalid_snapshot")
    people={}; common=set(); failures=set()
    # An ambiguous snapshot never exposes a useful prefix. Choosing only
    # between generic failure *codes* keeps malformed-input replay repeatable
    # without using tuple order to arbitrate a room, duty or pair.
    for row in snapshot.occupied:
        problem=_presence(catalog,now,row)
        if problem is not None:
            failures.add(problem)
            continue
        if row.actor in people:
            failures.add("same_actor_multiple_occupancy_claims")
        else:
            people[row.actor]=row
        if row.kind=="common_room":
            if row.place in common:
                failures.add("same_exact_common_anchor_multiple_occupancies")
            common.add(row.place)
    if failures:
        return Review("hold_snapshot",min(failures))
    intents={}
    for item in snapshot.intents:
        problem=_intent(catalog,now,item,people)
        if problem is not None:
            failures.add(problem)
            continue
        if item.actor in intents:
            failures.add("same_actor_multiple_intents")
        else:
            intents[item.actor]=item
    if failures:
        return Review("hold_snapshot",min(failures))
    if trace_focus is not None and (not P.is_id(trace_focus) or trace_focus not in intents):
        return Review("hold_snapshot","trace_focus_not_in_scoped_intent")
    provisional={a:_priority(catalog,now,snapshot.shelter_needed,row,people[a]) for a,row in intents.items()}
    # Only final availability vectors enter meeting tests: rest/shelter/safety on
    # either side cannot be overwritten later by pair traversal or order.
    decisions=provisional.copy()
    for key in sorted(intents):
        if provisional[key] is not None:
            continue
        left=intents[key]
        peer=intents.get(left.family_other)
        if peer is None or provisional[peer.actor] is not None:
            decisions[key]=_held(key,"both_current_local_family_members_must_be_available")
        elif left.family_other is None or peer.family_other!=key or not _paired(catalog,left,peer,people):
            decisions[key]=_held(key,"exact_reciprocal_shared_room_evidence_unproved")
        else:
            decisions[key]=Decision(key,"already_shared_room_family_observation","paired_family_fixture_after_safety_weather_rest")
    ordered=tuple(decisions[a] for a in sorted(decisions))
    trace=None
    if trace_focus is not None:
        p=people[trace_focus].kind
        # No kinematics or state changes: both projections name the same
        # validated synthetic occupancy, next to the focus classification only.
        trace=Trace(trace_focus,p,p,decisions[trace_focus].pattern)
    return Review("reviewed_fixture","no_occupancy_assignment_or_action",ordered,trace)
