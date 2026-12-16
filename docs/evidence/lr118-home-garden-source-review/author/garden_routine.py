#!/usr/bin/env python3
"""Offline OROM fiction: a bounded #90 existing Bogiston household garden reference."""
from math import dist, isfinite
from types import MappingProxyType
from typing import NamedTuple, TypeAlias

Point: TypeAlias = tuple[float, float, float]
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
ROSTER_BLOB="7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
ANCHORS_BLOB="a5edddadcb965966cfd486ade0e2e18bea0a62e7"
HOLD="HOLD_SOURCE_REFERENCE_ONLY_NO_LIVE_WORK_MOVEMENT_PROPERTY_OR_LIVESTOCK"
SCOPE="lr118_bogiston_existing_home02_garden_fixture"
SITE="bogiston"
HOME="bog_home_02"
FAMILY="bog_family_02"
YARD=HOME+"_yard"
GARDEN_A=HOME+"_garden"
GARDEN_B=HOME+"_garden_b"
SOFA_A=HOME+"_sofa_a"
SOFA_B=HOME+"_sofa_b"
ENTRY=HOME+"_entry"
HALL=HOME+"_hall"
SOFA_HALL=HOME+"_sofa_hall"
OPEN_WINDOWS=((486,708),(840,960))
ORIGINAL_STANDING_LT=.48
ORIGINAL_SEATED_LT=.06
SHELTER_LIMIT=(.08,.73,.55)
POINTS=MappingProxyType({
    YARD:(-230.,34.02,779.6),
    GARDEN_A:(-230.,34.02,781.5),
    GARDEN_B:(-228.5,34.02,781.5),
    ENTRY:(-227.,34.02,779.6),
    HALL:(-224.7,34.02,779.6),
    SOFA_HALL:(-222.03,34.02,777.),
    SOFA_A:(-222.03,34.02,775.62),
    SOFA_B:(-222.03,34.02,774.38),
})
FAR_LANDMARKS=MappingProxyType({"orchard":(-405.,29.,720.),"farm":(-350.,29.,690.),"meadow":(380.,79.,1380.)})
YARD_TO_COVER=MappingProxyType({s:(YARD,ENTRY,HALL,SOFA_HALL,s) for s in (SOFA_A,SOFA_B)})
ACTUAL_NEW_FIELD_ASSIGNMENTS: tuple[()] = ()
ACTUAL_ANIMAL_CARE_OR_ROUTE_ASSIGNMENTS: tuple[()] = ()


class Grower(NamedTuple):
    identity:str
    age:int
    role_stock:str
    role_roster_label:str
    generic_roster_template:str
    model:int
    work_goal:str
    cover_goal:str


GROWERS=MappingProxyType({
    "bog_said":Grower("bog_said",44,"garden","orchard_work","paid_early",4,GARDEN_A,SOFA_A),
    "bog_zebo":Grower("bog_zebo",40,"household","gardening","garden",3,GARDEN_B,SOFA_B),
})


class Stamp(NamedTuple):
    build:str
    roster_blob:str
    anchors_blob:str
    scope:str
    site:str
    home:str
    epoch:int
    frame:int
    day:int


class Actor(NamedTuple):
    identity:str
    site:str
    household:str
    home:str
    age:int
    role:str
    sampled_activity:str
    prior_claim:str
    wander:float


class Weather(NamedTuple):
    rain:float
    wind:float
    fog:float
    approaching:bool
    surface:str


class Access(NamedTuple):
    anchor:str
    foot:Point
    arrived:bool
    seated:bool
    prior_route_empty:bool
    ground_claim:str
    segment_ids:tuple[str,...]
    segment_claim:str
    door_claim:str
    cover_claim:str


class Observation(NamedTuple):
    stamp:Stamp
    actor:Actor
    minute:int
    closure:str
    weather:Weather | None
    access:Access


class Result(NamedTuple):
    world_status:str
    state:str
    source_goal:str | None
    source_anchor_ids:tuple[str,...]
    actual_effects:tuple[()]


def _hold(k:str) -> Result:
    return Result(HOLD,k,None,(),())


def _key(v:object,values:tuple[str,...]) -> bool:
    return type(v) is str and v in values


def _int(v:object,lo:int,hi:int) -> bool:
    return type(v) is int and lo<=v<=hi


def _real(v:object,lo:float,hi:float) -> bool:
    return type(v) in (int,float) and lo<=v<=hi and isfinite(v)


def _point(p:object) -> bool:
    return type(p) is tuple and len(p)==3 and all(_real(v,-4096.,4096.) for v in p)


def _stamp(s:object) -> bool:
    return (type(s) is Stamp and all(type(v) is str for v in s[:6]) and
            s[:6]==(STOCK,ROSTER_BLOB,ANCHORS_BLOB,SCOPE,SITE,HOME) and
            _int(s.epoch,1,2**30) and _int(s.frame,1,2**31-1) and _int(s.day,0,99_999))


def _actor(a:object) -> bool:
    if (type(a) is not Actor or not _key(a.identity,tuple(GROWERS)) or
        not _key(a.site,(SITE,)) or not _key(a.household,(FAMILY,)) or not _key(a.home,(HOME,)) or
        not _int(a.age,18,120) or not _key(a.role,("garden","household"))):
        return False
    g=GROWERS[a.identity]
    return (a.age==g.age and a.role==g.role_stock and
            _key(a.sampled_activity,("idle","garden","conversation","flee","yield","night_rest","shelter",
                                     "meal","home_rest","family_time","shop","work","delivery","unknown")) and
            _key(a.prior_claim,("no_higher_priority_reported","busy","unknown")) and _real(a.wander,0.,1.))


def _weather(w:object) -> bool:
    return (w is None or (type(w) is Weather and all(_real(v,0.,1.) for v in w[:3]) and
            type(w.approaching) is bool and _key(w.surface,("dry","wet","unknown"))))


def _access(a:object) -> bool:
    return (type(a) is Access and _key(a.anchor,tuple(POINTS)) and _point(a.foot) and
            all(type(v) is bool for v in (a.arrived,a.seated,a.prior_route_empty)) and
            _key(a.ground_claim,("fixture_supported","unknown","blocked")) and
            type(a.segment_ids) is tuple and len(a.segment_ids)<=6 and
            all(_key(k,tuple(POINTS)) for k in a.segment_ids) and
            _key(a.segment_claim,("fixture_clear","unknown","blocked")) and
            _key(a.door_claim,("same_home_witnessed_open","blocked","unknown","not_needed")) and
            _key(a.cover_claim,("free_or_same_actor","occupied","unknown")))


def _snapshot(o:object) -> bool:
    return (type(o) is Observation and _stamp(o.stamp) and _actor(o.actor) and
            _int(o.minute,0,1439) and _key(o.closure,("none_reported","pause_reported","unknown")) and
            _weather(o.weather) and _access(o.access))


def _position_bound(a:Access,g:Grower) -> bool:
    if not (a.arrived and a.prior_route_empty and a.ground_claim=="fixture_supported"):
        return False
    if a.anchor not in (YARD,g.work_goal,g.cover_goal):
        return False
    if a.anchor==g.cover_goal:
        return a.seated and a.cover_claim=="free_or_same_actor" and dist(a.foot,POINTS[a.anchor])<ORIGINAL_SEATED_LT
    return not a.seated and dist(a.foot,POINTS[a.anchor])<ORIGINAL_STANDING_LT


def _segment(a:Access,goal:str,path:tuple[str,...],state:str) -> Result:
    if a.segment_claim!="fixture_clear" or a.segment_ids!=path:
        return _hold("hold_segment_not_bound_or_blocked")
    if ENTRY in path and a.door_claim!="same_home_witnessed_open":
        return _hold("hold_own_entry_not_verified")
    return Result(HOLD,state,goal,path,())


def _local_only(state:str,goal:str) -> Result:
    return Result(HOLD,state,goal,(),())


def choose(task:str,initial:Observation,terminal:Observation) -> Result:
    """No callback or reads; both complete exact primitive captures must agree."""
    if not _key(task,("household_garden","orchard","farm","meadow","livestock")):
        return _hold("unknown_or_outside_task")
    if not _snapshot(initial) or not _snapshot(terminal):
        return _hold("invalid_detached_fixture")
    if initial.stamp is not terminal.stamp or initial!=terminal:
        return _hold("fixture_capture_changed")
    if task in ("orchard","farm"):
        return _hold("landmark_without_mapped_worker_plot_or_route")
    if task=="meadow":
        return _hold("pasture_landmark_without_household_access_or_rights")
    if task=="livestock":
        return _hold("separate_historical_livestock_caretaker_proposals_held")
    o=terminal
    v,a,w=o.actor,o.access,o.weather
    g=GROWERS[v.identity]
    if not _position_bound(a,g):
        return _hold("hold_current_actor_pose_or_local_owner")
    if v.prior_claim=="unknown" or v.sampled_activity=="unknown":
        return _hold("hold_unknown_resident_priority")
    if v.prior_claim=="busy" or v.sampled_activity not in ("idle","garden","shelter"):
        return _hold("preserve_reported_ordinary_priority")
    if v.sampled_activity=="garden" and a.anchor!=g.work_goal:
        return _hold("hold_garden_report_conflicts_with_arrival")
    if v.sampled_activity=="shelter" and a.anchor!=g.cover_goal:
        return _hold("hold_shelter_report_conflicts_with_arrival")
    if w is None or w.surface=="unknown":
        return _hold("hold_unknown_weather_or_surface")
    if w.approaching or w.surface=="wet" or any(x>lim for x,lim in zip(w[:3],SHELTER_LIMIT)):
        # Rain does not turn a covered seat into a work post. Other household
        # places, routes, work and alternative seats are not inferred.
        if a.anchor==g.cover_goal:
            return _local_only("stay_at_own_covered_reference",g.cover_goal)
        if a.cover_claim!="free_or_same_actor":
            return _hold("hold_no_confirmed_own_cover")
        p=YARD_TO_COVER[g.cover_goal]
        return _segment(a,g.cover_goal,(g.work_goal,*p) if a.anchor==g.work_goal else p,
                        "own_cover_reference_no_chores")
    if v.sampled_activity=="shelter":
        return _hold("hold_shelter_not_released_in_fixture")
    if o.closure=="unknown":
        return _hold("hold_unknown_work_pause")
    scheduled=any(first<=o.minute<last for first,last in OPEN_WINDOWS)
    if not scheduled or o.closure=="pause_reported":
        if a.anchor==g.work_goal:
            return _segment(a,YARD,(g.work_goal,YARD),"leave_garden_to_own_yard_reference")
        return _hold("outside_garden_window_or_paused")
    if v.role=="household" and v.wander<=.35:
        return _hold("household_garden_interest_below_stock_gate")
    if a.anchor==g.work_goal:
        return _local_only("retain_reported_own_garden_reference" if v.sampled_activity=="garden"
                           else "start_at_current_own_garden_reference",g.work_goal)
    if a.anchor==g.cover_goal:
        route=tuple(reversed(YARD_TO_COVER[g.cover_goal]))+(g.work_goal,)
        return _segment(a,g.work_goal,route,"resume_own_garden_reference")
    return _segment(a,g.work_goal,(YARD,g.work_goal),"start_own_garden_reference")
