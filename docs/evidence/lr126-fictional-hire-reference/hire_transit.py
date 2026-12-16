#!/usr/bin/env python3
"""Detached LR126 taxi/minibus information. No dispatch, driving, money or stock effects."""
from collections import defaultdict
from dataclasses import dataclass,field
from hashlib import sha256
import json,re,sys
from types import MappingProxyType,ModuleType

SCHEMA="orom.lr126.detached-fictional-hire-transit/1"
CURRENCY="orom_fixture_fare_units"
LR117="842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44"
LR125="f1bd6b1f6d1a54cf1139a37d2aa6ae955a8408953ed9f0240e5396f179c35a99"
MAX_CLOCK=7*1440
MAX_HORIZON=120
MAX_QUEUE=120
MAX_TARIFF=250
MAX_TABLE=64
SLUG=re.compile("[a-z][a-z0-9_]{0,31}",re.ASCII)
MODES=frozenset(("taxi","minibus"))
ROLE={"taxi":"taxi_driver","minibus":"minibus_driver"}
SEATS={"taxi":(1,4),"minibus":(6,16)}
PERSONAL=frozenset("lr125:vehicle:"+x for x in ("bogiston_01","bogiston_02","chashmasor_01"))
PACK=object()
SOURCES=object()


class Refusal(ValueError): pass


def need(x,why):
    if not x: raise Refusal(why)

def sha(b):return sha256(b).hexdigest()

def sealed_doc(obj):
    return (json.dumps(obj,sort_keys=True,ensure_ascii=True,allow_nan=False,separators=(",",":"))+"\n").encode("ascii")

def label(v,kind):
    p="lr126:"+kind+":"
    return type(v) is str and v.startswith(p) and SLUG.fullmatch(v[len(p):]) is not None

def dedicated_vehicle(x):
    return (type(x) is str and re.fullmatch("lr125:vehicle:hire_[a-z][a-z0-9_]{0,26}",x,re.ASCII) is not None
            and x not in PERSONAL)

def category(x,choices):
    return type(x) is str and x in choices

def whole(v,lo,hi):
    return type(v) is int and lo<=v<=hi

def fields(x,keys):
    need(type(x) is dict and set(x)==set(keys.split()),"wrong exact fixture fields")
    return x

def rows(x,cap=MAX_TABLE,minimum=1):
    need(type(x) is list and minimum<=len(x)<=cap,"bounded fixture table")
    return x

def present(x,t):
    return type(x) is t and all(hasattr(x,n) for n in t.__slots__)

def _tripwire_pinned(raw,want,name):
    need(type(raw) is bytes and sha(raw)==want,"exact pinned predecessor bytes")
    m=ModuleType(name);p=sys.modules.get(name)
    sys.modules[name]=m
    try:
        exec(compile(raw,"<exact inert predecessor>","exec"),m.__dict__)
    finally:
        if p is None:del sys.modules[name]
        else:sys.modules[name]=p
    return m


@dataclass(frozen=True,slots=True)
class Sources:
    _seal:object
    lr117_bytes:bytes
    lr125_bytes:bytes


def predeclare_sources(a,b):
    need(type(a) is bytes and sha(a)==LR117 and type(b) is bytes and sha(b)==LR125,
         "both exact published/frozen predecessor files required")
    return Sources(SOURCES,a,b)


@dataclass(frozen=True,slots=True)
class Operator:
    id:str
    age:int
    role:str
    eligible:bool|None
    credential_class:str|None
    credential_state:str
    credential_window:object


@dataclass(frozen=True,slots=True)
class Vehicle:
    id:str
    mode:str
    seats:int
    service_certificate:str
    certificate_window:object


@dataclass(frozen=True,slots=True)
class Line:
    id:str
    mode:str
    stops:tuple[str,...]
    offsets:tuple[int,...]
    departures:tuple[int,...]
    open_window:object
    fare_window:object
    tariff_version:int
    base:int
    per_segment:int


@dataclass(frozen=True,slots=True)
class Duty:
    id:str
    route:str
    actor:str
    vehicle:str
    window:object


@dataclass(frozen=True,slots=True,eq=False)
class Plan:
    _seal:object
    digest:str
    canonical_bytes:bytes
    operators:MappingProxyType
    vehicles:MappingProxyType
    lines:MappingProxyType
    duties:MappingProxyType
    per_line:MappingProxyType


def load_service_fixture(raw,src):
    need(present(src,Sources) and src._seal is SOURCES,"exact predecessor capsule")
    a=_tripwire_pinned(src.lr117_bytes,LR117,"_lr126_prior117")
    b=_tripwire_pinned(src.lr125_bytes,LR125,"_lr126_prior125")
    need(a.MAX_TICK==MAX_CLOCK,"exact previous interval model")
    def interval(x):
        try:return a.Interval.parse(x)
        except a.Refusal as e:raise Refusal("invalid exact LR117 half-open time interval") from e
    def is_vehicle(x):
        return dedicated_vehicle(x) and b.stable_id(x,"vehicle")
    try:decoded=b.strict_json(raw)
    except b.Refusal as e:raise Refusal("wrong fixture JSON") from e
    fn=fields(decoded,"schema operators vehicles lines duties")
    need(fn["schema"]==SCHEMA,"exact fictional hire model")
    op={}; fleet={}; lines={}; duties={}
    for x in rows(fn["operators"]):
        x=fields(x,"id age role eligibility credential_class credential_state credential_window")
        id=x["id"]
        need(label(id,"operator") and id not in op and whole(x["age"],0,120) and
             category(x["role"],("taxi_driver","minibus_driver","mechanic","none")) and
             (x["credential_class"] is None or category(x["credential_class"],MODES)) and
             category(x["credential_state"],("confirmed_fixture","denied","unknown")),"operator fields")
        need(x["eligibility"] is None or type(x["eligibility"]) is bool,"explicit eligibility only")
        try:e=a.eligibility(x["age"],x["eligibility"])
        except a.Refusal as bad:raise Refusal("exact LR117 eligibility refused") from bad
        op[id]=Operator(id,x["age"],x["role"],e,x["credential_class"],x["credential_state"],interval(x["credential_window"]))
    for x in rows(fn["vehicles"]):
        x=fields(x,"id mode seats scope service_certificate certificate_window")
        id=x["id"];mode=x["mode"]
        need(is_vehicle(id) and id not in fleet and category(mode,MODES) and x["scope"]=="dedicated_service_fixture" and
             whole(x["seats"],*SEATS[mode]) and category(x["service_certificate"],("confirmed_fixture","denied","unknown")),
             "unique dedicated vehicle/capacity; private references excluded")
        fleet[id]=Vehicle(id,mode,x["seats"],x["service_certificate"],interval(x["certificate_window"]))
    for x in rows(fn["lines"]):
        x=fields(x,"id mode stops offsets departures open_window tariff")
        id=x["id"];mode=x["mode"]
        need(label(id,"line") and id not in lines and category(mode,MODES),"line identity")
        sto=tuple(rows(x["stops"],8,2));offs=tuple(rows(x["offsets"],8,2));dep=tuple(rows(x["departures"],MAX_TABLE,0))
        need(all(label(v,"stop") for v in sto) and len(set(sto))==len(sto) and len(offs)==len(sto) and
             all(whole(v,0,MAX_HORIZON) for v in offs) and offs[0]==0 and all(c<d for c,d in zip(offs,offs[1:])),
             "ordered hypothetical symbolic stop list")
        opening=interval(x["open_window"])
        need((mode=="minibus" and len(dep)>0 and all(whole(v,0,MAX_CLOCK-1) and
              opening.start<=v and v+offs[-1]<=opening.end for v in dep) and
              all(c+offs[-1]<=d for c,d in zip(dep,dep[1:]))) or (mode=="taxi" and not dep),
              "minibus full-run departures without collision; taxi has no pseudo-timetable")
        t=fields(x["tariff"],"version base per_segment effective")
        need(whole(t["version"],1,MAX_CLOCK) and whole(t["base"],1,MAX_TARIFF) and
             whole(t["per_segment"],0,MAX_TARIFF) and (mode!="minibus" or t["per_segment"]==0) and
             t["base"]+t["per_segment"]*(len(sto)-1)<=MAX_TARIFF,"bounded fictional tariff")
        lines[id]=Line(id,mode,sto,offs,dep,opening,interval(t["effective"]),t["version"],t["base"],t["per_segment"])
    by_actor=defaultdict(list);by_car=defaultdict(list);by_line=defaultdict(list)
    for x in rows(fn["duties"]):
        x=fields(x,"id line actor vehicle window"); id=x["id"]
        need(label(id,"duty") and id not in duties and label(x["line"],"line") and x["line"] in lines and
             label(x["actor"],"operator") and x["actor"] in op and is_vehicle(x["vehicle"]) and x["vehicle"] in fleet,
             "typed existing duty pair")
        d=Duty(id,x["line"],x["actor"],x["vehicle"],interval(x["window"]))
        duties[id]=d;by_actor[d.actor].append(d);by_car[d.vehicle].append(d);by_line[d.route].append(d)
    for axis in (by_actor,by_car,by_line):
        for v in axis.values():
            v.sort(key=lambda i:(i.window.start,i.window.end,i.id))
            need(all(not x.window.overlaps(y.window) for x,y in zip(v,v[1:])),
                 "overlapping synthetic actor, vehicle or line duties")
    stable={k:sorted(fn[k],key=lambda item:item["id"]) for k in ("operators","vehicles","lines","duties")}
    payload=sealed_doc({"schema":SCHEMA}|stable)
    bundle=(sha(payload),payload,MappingProxyType(op),MappingProxyType(fleet),MappingProxyType(lines),
            MappingProxyType(duties),MappingProxyType({k:tuple(v) for k,v in by_line.items()}))
    return Plan((PACK,*bundle),*bundle)


def plan_is_exact(p):
    if not (present(p,Plan) and type(p._seal) is tuple and len(p._seal)==8 and p._seal[0] is PACK):
        return False
    return all(x is y for x,y in zip((p.digest,p.canonical_bytes,p.operators,p.vehicles,p.lines,p.duties,p.per_line),p._seal[1:]))


@dataclass(frozen=True,slots=True,eq=False)
class Cut:
    plan:Plan
    scope:str
    epoch:int
    frame:int
    minute:int


@dataclass(frozen=True,slots=True)
class Intent:
    line:str
    origin:str
    destination:str
    departure:int
    party:int


@dataclass(frozen=True,slots=True)
class Evidence:
    cut:Cut
    phase:str
    line:str
    duty:str
    observed_operator:str
    observed_vehicle:str
    observed_mode:str
    actor_state:str
    road_state:str
    weather_state:str
    vehicle_state:str
    fare_version:int
    demand_unit:str
    total_waiting:int|None
    nominal_load:int|None


@dataclass(frozen=True,slots=True)
class Info:
    status:str
    mode:str|None=None
    departure_reference:int|None=None
    limited_arrival_reference:int|None=None
    fare_basis:str|None=None
    fare_units:int|None=None
    currency:str|None=None
    anonymous_waiting_reference:int|None=None
    may_open_or_assign_service:bool=field(default=False,init=False)
    may_drive_or_use_vehicle:bool=field(default=False,init=False)
    may_dispatch_or_reserve:bool=field(default=False,init=False)
    may_board_or_allocate_seat:bool=field(default=False,init=False)
    may_price_real_or_collect_fare:bool=field(default=False,init=False)
    may_transfer_money_or_record_transaction:bool=field(default=False,init=False)
    may_issue_route_or_commit_trip:bool=field(default=False,init=False)
    may_touch_custody_key_or_save:bool=field(default=False,init=False)
    actual_real_or_native_authority:bool=field(default=False,init=False)


def cut_valid(c,p):
    return (present(c,Cut) and c.plan is p and label(c.scope,"scope") and whole(c.epoch,1,MAX_CLOCK) and
            whole(c.frame,1,2_147_483_646) and whole(c.minute,0,MAX_CLOCK-1))


def obs(x,c,phase):
    return (present(x,Evidence) and x.cut is c and type(x.phase) is str and x.phase==phase and label(x.line,"line") and
            label(x.duty,"duty") and label(x.observed_operator,"operator") and
            dedicated_vehicle(x.observed_vehicle) and
            category(x.observed_mode,MODES) and category(x.actor_state,("ready_fixture","away","break","unknown")) and
            all(category(k,("clear","blocked","unknown")) for k in (x.road_state,x.weather_state,x.vehicle_state)) and
            whole(x.fare_version,1,MAX_CLOCK) and category(x.demand_unit,("pending_requests","waiting_people")) and
            all(v is None or whole(v,0,MAX_QUEUE) for v in (x.total_waiting,x.nominal_load)))


def inspect_hire(p,c,q,initial,terminal):
    """Sole output is redacted reference data. No producer update or shared permission."""
    if not plan_is_exact(p) or not cut_valid(c,p) or not present(q,Intent) or not label(q.line,"line") or q.line not in p.lines or not (
       label(q.origin,"stop") and label(q.destination,"stop") and whole(q.departure,c.minute,min(c.minute+MAX_HORIZON,MAX_CLOCK-1)) and
       whole(q.party,1,16)):
        return Info("hold_invalid_or_stale_request")
    if not (obs(initial,c,"initial") and obs(terminal,c,"terminal") and initial is not terminal and
            initial.line==q.line and all(getattr(initial,k)==getattr(terminal,k) for k in Evidence.__slots__ if k not in ("cut","phase"))):
        return Info("hold_stale_foreign_or_changed_bookends")
    line=p.lines[q.line];o=initial
    if q.origin not in line.stops or q.destination not in line.stops or line.stops.index(q.origin)>=line.stops.index(q.destination):
        return Info("hold_not_declared_directed_order")
    i,j=line.stops.index(q.origin),line.stops.index(q.destination)
    if line.mode=="minibus":
        first=q.departure-line.offsets[i]
        if first not in line.departures:
            return Info("hold_not_declared_departure")
        last=first+line.offsets[-1]
        arrival=first+line.offsets[j]
    else:
        first=q.departure
        last=arrival=first+line.offsets[j]-line.offsets[i]
    if not line.open_window.start<=first<last<=line.open_window.end:
        return Info("hold_outside_entire_reference_run")
    fitting=[d for d in p.per_line.get(line.id,()) if d.window.start<=first<last<=d.window.end]
    if len(fitting)!=1:
        return Info("hold_no_unique_full_shift_reference")
    d=fitting[0]
    if (o.duty,o.observed_operator,o.observed_vehicle,o.observed_mode)!=(d.id,d.actor,d.vehicle,line.mode):
        return Info("hold_observation_not_same_route_duty")
    actor=p.operators[d.actor];ve=p.vehicles[d.vehicle]
    if o.actor_state!="ready_fixture":
        return Info("hold_reported_absence_or_break" if o.actor_state in ("away","break") else "hold_staff_status_unknown")
    if actor.eligible is not True:
        return Info("hold_operator_eligibility_unknown" if actor.eligible is None else "hold_operator_ineligible")
    if (actor.role!=ROLE[line.mode] or actor.credential_class!=line.mode or actor.credential_state!="confirmed_fixture" or
        not actor.credential_window.start<=first<last<=actor.credential_window.end):
        return Info("hold_mode_role_or_credential")
    if ve.mode!=line.mode or ve.service_certificate!="confirmed_fixture" or not ve.certificate_window.start<=first<last<=ve.certificate_window.end:
        return Info("hold_mode_vehicle_or_certificate")
    condition=(o.road_state,o.weather_state,o.vehicle_state)
    if "blocked" in condition:
        return Info("hold_reported_access_weather_or_vehicle_blocked")
    if "unknown" in condition:
        return Info("hold_access_weather_or_vehicle_unconfirmed")
    if o.fare_version!=line.tariff_version or not line.fare_window.start<=q.departure<arrival<=line.fare_window.end:
        return Info("hold_tariff_unknown_stale_or_outside_window")
    unit="pending_requests" if line.mode=="taxi" else "waiting_people"
    if o.demand_unit!=unit or o.total_waiting is None or o.nominal_load is None:
        return Info("hold_demand_or_load_unknown_or_wrong_unit")
    if line.mode=="taxi" and (o.total_waiting>0 or o.nominal_load>0):
        return Info("hold_taxi_preexisting_demand_or_use")
    waiters=o.total_waiting if line.mode=="minibus" else 0
    if o.nominal_load>ve.seats or q.party+waiters+o.nominal_load>ve.seats:
        return Info("hold_nominal_capacity_or_demand_conflict")
    if line.mode=="taxi":
        fare,line_basis=line.base+line.per_segment*(j-i),"fictional_per_trip_not_per_person"
    else:
        fare,line_basis=line.base*q.party,"fictional_flat_per_person"
    return Info("fare_and_timetable_reference_only",line.mode,q.departure,arrival,line_basis,fare,CURRENCY,o.total_waiting)

