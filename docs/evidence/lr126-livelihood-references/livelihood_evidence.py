"""Detached LR126 livelihood status only. No simulation, I/O, appointment or transaction."""
from hashlib import sha256
import json
from types import MappingProxyType
from typing import NamedTuple

SCHEMA="orom.lr126.detached-livelihood-evidence/1"
OWNER="2aed6ee715ea7a3493eea49c9a150a5e0c33dc00"
ROSTER="a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
STOCK="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
CATALOG="a21ec8ae5962169c0a816fd05450eaedfe75b0b56649c503f7d0fc808890e19b"
WORLD="detached_no_actual_job_attendance_movement_inventory_money_or_authority"
SEASONS=("mild_fixture","cold_fixture","heat_fixture","unknown")
SITE_STATUS=("open_fixture","closed_fixture","unknown")
CARE_STATUS=("available","break","higher_priority","recovering","unknown")
ROLE_PROOF=("reviewed_fixture_only","not_seen","refused")
PRESENCE=("arrived_fixture","approaching","absent","unknown")
PERMISSION=("allow_local_fixture_reference","withheld","unknown")


class Person(NamedTuple):
    site:str
    home:str|None
    age:int
    label:str
    routine:str
    basis:str
    stock_role:str|None


class Venue(NamedTuple):
    category:str
    village:str|None
    option:str|None
    windows:tuple[tuple[int,int],...]
    capacity:int|None
    roles:tuple[tuple[str,str],...]
    origin:str


class Post(NamedTuple):
    venue:str
    source_role:str
    post:str
    occupation:str
    presence_strict_mm:int
    qualification_reference:str
    strict_own_home:str|None


class Catalog:
    __slots__=("__data",)
    def __init__(self,wire:bytes):
        if hasattr(self,"_Catalog__data"):
            raise TypeError("immutable exact catalog")
        if type(wire) is not bytes or not 0<len(wire)<100000 or sha256(wire).hexdigest()!=CATALOG:
            raise ValueError("exact offline livelihood catalog required")
        obj=json.loads(wire)
        if (obj["owner"],obj["stock"],obj["roster_revision"])!=(OWNER,STOCK,ROSTER):
            raise ValueError("catalog source scope mismatch")
        people=MappingProxyType({i:Person(d["site"],d["home"],d["age"],d["label"],d["routine"],d["basis"],d["stock_role"])
                                 for i,d in obj["people"].items()})
        venues=MappingProxyType({i:Venue(d["kind"],d["village"],d["option"],tuple(map(tuple,d["hours"])),d["capacity"],
                                   tuple(d["roles"].items()),d["origin"]) for i,d in obj["venue_sources"].items()})
        def posts(key):
            return MappingProxyType({i:Post(**v) for i,v in obj[key].items()})
        object.__setattr__(self,"_Catalog__data",(people,venues,posts("stock_work_posts"),posts("household_activity_refs")))

    @property
    def people(self):return self.__data[0]
    @property
    def venues(self):return self.__data[1]
    @property
    def posts(self):return self.__data[2]
    @property
    def garden(self):return self.__data[3]
    def __setattr__(self,key,value):raise AttributeError("immutable exact catalog")
    def __delattr__(self,key):raise AttributeError("immutable exact catalog")
    def __reduce_ex__(self,protocol):raise TypeError("detached catalog is not serializable")


class Stamp(NamedTuple):
    stock:str
    roster:str
    owner:str
    scope:str
    actor:str
    venue:str
    role:str
    epoch:int
    ordinal:int
    minute:int


class Qualification(NamedTuple):
    stamp:Stamp
    provenance:str
    state:str


class Arrival(NamedTuple):
    stamp:Stamp
    anchor:str
    activity:str
    distance_mm:int|None
    agent_state:str
    access:str


class Permission(NamedTuple):
    stamp:Stamp
    provenance:str
    state:str


class Conditions(NamedTuple):
    stamp:Stamp
    declared_open:str
    rain_milli:int|None
    wind_milli:int|None
    fog_milli:int|None
    ground:str
    rest:str
    fatigue_milli:int|None
    season:str
    volunteers:bool|None
    household_wander_milli:int|None


class Supply(NamedTuple):
    stamp:Stamp
    available_units:int|None


class Snapshot(NamedTuple):
    stamp:Stamp
    conditions:Conditions
    qualification:Qualification|None
    arrival:Arrival|None
    permission:Permission|None
    supply:Supply|None


class Verdict(NamedTuple):
    world_status:str
    disposition:str
    reason:str
    source_kind:str|None
    occupation_label:str|None
    source_role:str|None
    time_in_source_window:bool|None
    role_reference:str
    qualification_fixture:bool|None
    current_arrival_fixture:bool|None
    scope_permission_fixture:bool|None
    supply_fixture:str|None
    positive_reference_anchor:str|None
    effect_flags:tuple[()]


def _term(x,values):
    return type(x) is str and x in values


def _id(x):
    return type(x) is str and bool(x) and len(x)<=64 and x[0] in "abcdefghijklmnopqrstuvwxyz" and all(
        c in "abcdefghijklmnopqrstuvwxyz_0123456789" for c in x)


def _whole(x,lo,hi):
    return type(x) is int and lo<=x<=hi


def _opt_int(x,lo,hi):
    return x is None or _whole(x,lo,hi)


def _sha(x):
    return type(x) is str and len(x)==64 and all(v in "0123456789abcdef" for v in x)


def _stamp(s):
    return (type(s) is Stamp and all(type(x) is str for x in s[:4]) and
        s[:4]==(STOCK,ROSTER,OWNER,SCHEMA) and all(_id(x) for x in s[4:7]) and
        _whole(s.epoch,1,10**9) and _whole(s.ordinal,1,10**9) and _whole(s.minute,0,1439))


def _frame(o):
    if type(o) is not Snapshot or not _stamp(o.stamp):return False
    s=o.stamp; c=o.conditions; q=o.qualification; a=o.arrival; p=o.permission; u=o.supply
    return (type(c) is Conditions and c.stamp is s and _term(c.declared_open,SITE_STATUS) and
        all(_opt_int(t,0,1000) for t in (c.rain_milli,c.wind_milli,c.fog_milli,c.fatigue_milli,c.household_wander_milli)) and
        _term(c.ground,("dry","wet","unknown")) and _term(c.rest,CARE_STATUS) and _term(c.season,SEASONS) and
        (c.volunteers is None or type(c.volunteers) is bool) and
        (q is None or (type(q) is Qualification and q.stamp is s and _sha(q.provenance) and _term(q.state,ROLE_PROOF))) and
        (a is None or (type(a) is Arrival and a.stamp is s and _id(a.anchor) and _term(a.activity,("work","garden","other","unknown")) and
        _opt_int(a.distance_mm,0,1000000) and _term(a.agent_state,PRESENCE) and _term(a.access,("clear_fixture","blocked","unknown")))) and
        (p is None or (type(p) is Permission and p.stamp is s and _sha(p.provenance) and _term(p.state,PERMISSION))) and
        (u is None or (type(u) is Supply and u.stamp is s and _opt_int(u.available_units,0,24))))


def _blank(why):
    return Verdict(WORLD,"hold",why,None,None,None,None,"not_established",None,None,None,None,None,())


def _window(minute,w):
    return any(lo<=minute<hi for lo,hi in w)


def evaluate(c:Catalog,initial:Snapshot,terminal:Snapshot) -> Verdict:
    """Two complete immutable fixture reports about the same reviewed slice."""
    if type(c) is not Catalog or type(getattr(c,"_Catalog__data",None)) is not tuple:
        return _blank("exact_catalog_required")
    if not _frame(initial) or not _frame(terminal):
        return _blank("malformed_or_unscoped_complete_observation")
    if initial.stamp is not terminal.stamp or initial!=terminal:
        return _blank("same_current_capture_not_confirmed")
    s=terminal.stamp; x=terminal.conditions; p=c.people.get(s.actor); venue=c.venues.get(s.venue)
    if not p or not venue:
        return _blank("unknown_reviewed_actor_or_venue")
    occupations=dict(venue.roles)
    if s.role not in occupations:
        return _blank("role_outside_this_reviewed_venue")
    family=venue.category=="voluntary_home_reference"
    match=p.label==occupations[s.role] and (venue.village is None or p.site==venue.village)
    row=(c.garden if family else c.posts).get(s.actor)
    source=(row if row is not None and row.venue==s.venue and row.source_role==s.role and
            row.occupation==p.label and p.age>=18 and p.basis=="stock_adult" else None)
    window=_window(s.minute,venue.windows) if venue.windows else None
    historical=p.label if match else None
    base="voluntary_household_reference" if source and family else "exact_stock_post_reference" if source else (
         "occupation_label_only" if match else "no_matching_local_label")
    qualification=arrival=permission=stock=None

    def output(why,anchor=None):
        return Verdict(WORLD,"fixture_reference_only" if anchor is not None else "hold",why,venue.category,historical,
                       source.source_role if source else None,window,base,qualification,arrival,permission,stock,anchor,())

    if venue.category=="detached_proposal":
        return output("detached_facility_has_no_assigned_staff_or_current_open_service")
    if venue.category=="delegated":
        return output("separate_transit_lane_no_driver_vehicle_fare_or_route_evaluation")
    if source is None:
        return output("occupation_not_a_registered_local_role_or_owned_garden_reference")
    q=terminal.qualification; a=terminal.arrival; g=terminal.permission; u=terminal.supply
    qualification=(q.state=="reviewed_fixture_only" and q.provenance==source.qualification_reference) if q is not None else None
    arrival=(a.agent_state=="arrived_fixture" and a.activity==("garden" if family else "work") and
        a.anchor==source.post and a.distance_mm is not None and a.distance_mm<source.presence_strict_mm and
        a.access=="clear_fixture") if a is not None else None
    permission=(g.state=="allow_local_fixture_reference" and g.provenance==source.qualification_reference) if g is not None else None
    needs_stock=venue.option=="bakery" or s.role=="tea_host"
    stock=("unknown" if u is None or u.available_units is None else "empty" if not u.available_units else "positive") if needs_stock else None
    if not needs_stock and u is not None:
        return output("stock_report_does_not_apply_to_this_role")
    if not window or x.declared_open!="open_fixture":
        return output("outside_reference_window_or_closed_or_unknown_fixture")
    if x.rest!="available" or x.fatigue_milli is None or x.fatigue_milli>790:
        return output("rest_break_or_higher_priority_before_optional_livelihood")
    if (x.ground!="dry" or any(value is None or value>limit for value,limit in
                              zip((x.rain_milli,x.wind_milli,x.fog_milli),(80,730,550)))):
        return output("weather_or_current_access_conditions_unknown_or_unsuitable")
    if family and (x.volunteers is not True or x.season!="mild_fixture" or p.home!=source.strict_own_home or
                   (s.role=="household" and (x.household_wander_milli is None or x.household_wander_milli<=350))):
        return output("seasonal_own_garden_is_optional_and_no_new_land_or_work_is_assigned")
    if qualification is not True:
        return output("no_exact_current_role_qualification_fixture")
    if arrival is not True:
        return output("no_current_arrival_and_access_at_exact_role_post")
    if permission is not True:
        return output("no_separate_local_review_scope_permission_fixture")
    if needs_stock and stock!="positive":
        return output("service_availability_held_no_ready_stock_in_fixture")
    return output("consider_voluntary_own_garden_reference_only" if family else
                  "consider_existing_staff_post_reference_only",source.post)
