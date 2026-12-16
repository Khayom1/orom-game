#!/usr/bin/env python3
"""Pure LR125 lane-4 fictional vehicle records and inspected identity references; no actions."""
from dataclasses import dataclass,field
from hashlib import sha256
import json
import re
import sys
from types import MappingProxyType,ModuleType

CATALOG="orom.lr125.fictional-personal-vehicle-catalog/1"
BINDINGS="orom.lr125.detached-object-identity-witness/1"
LR117_SHA="842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44"
MAX_ROWS=128
MAX_TIME=2_147_483_646
MEMORY_MAX_AGE=120  # only a synthetic game-minute policy, not native timing
BYTE_CAP=65536
SID=re.compile(r"[a-z][a-z0-9_]{0,31}",re.ASCII)
PLATE=re.compile(r"OROM[ -]{0,3}FX[ -]{0,3}(BG|CH|SB)[ -]{0,3}([0-9]{4})",re.ASCII)
MODELS=frozenset(("compact_wagon","utility_pickup","rural_sedan","compact_hatch"))
PAINTS=frozenset(("slate_blue","sand_tan","dark_green","ivory"))
MARKERS=frozenset(("rack_mark","wheel_cover","fender_patch","plain_trim"))
PLATE_STATES=frozenset(("readable","dirty","obscured","unreadable"))
REG_SEAL=object()
BIND_SEAL=object()
LR117_SEAL=object()


class Refusal(ValueError):
    pass


def need(x,why):
    if not x:
        raise Refusal(why)


def stable_id(value,kind):
    p=f"lr125:{kind}:"
    return (type(value) is str and value.startswith(p) and
            SID.fullmatch(value[len(p):]) is not None)


def in_enum(x,values):
    return type(x) is str and x in values


def nint(x,lo,hi):
    return type(x) is int and lo<=x<=hi


def digest_bytes(b):
    return sha256(b).hexdigest()


def hash_tag(h):
    return type(h) is str and re.fullmatch("[0-9a-f]{64}",h,re.ASCII) is not None


def normalize_plate(x):
    """Strictly imaginary OROM-FX namespace; do not parse real registrations."""
    if type(x) is not str or not 1<=len(x)<=32 or not x.isascii():
        return None
    m=PLATE.fullmatch(x.strip(" ").upper())
    return None if m is None or m[2]=="0000" else f"OROM-FX-{m[1]}-{m[2]}"


def canonical(value):
    return (json.dumps(value,ensure_ascii=True,sort_keys=True,separators=(",",":"),allow_nan=False)+"\n").encode("ascii")


def strict_json(raw):
    need(type(raw) is bytes and 0<len(raw)<=BYTE_CAP,"bounded fixture bytes")
    try:
        text=raw.decode("ascii")
    except UnicodeError as x:
        raise Refusal("ASCII fiction only") from x
    # Bound structural nesting before Python JSON construction.
    dep=0; quoted=False; escaped=False
    for c in text:
        if quoted:
            if escaped: escaped=False
            elif c=="\\": escaped=True
            elif c=='"': quoted=False
        elif c=='"': quoted=True
        elif c in "{[": dep+=1; need(dep<=10,"JSON depth")
        elif c in "}]": dep-=1; need(dep>=0,"JSON structure")
    need(dep==0 and not quoted,"JSON structure")
    def unique(pairs):
        out={}
        for k,v in pairs:
            need(k not in out,"repeated JSON field")
            out[k]=v
        return out
    def denied(_):
        raise Refusal("JSON nonintegral primitive")
    try:
        return json.loads(text,object_pairs_hook=unique,parse_constant=denied,parse_float=denied)
    except (ValueError,RecursionError) as x:
        raise Refusal("invalid fixture JSON") from x


def exact_row(x,keys):
    need(type(x) is dict and set(x)==set(keys),"unexpected fixture schema")
    return x


def list_rows(x):
    need(type(x) is list and 1<=len(x)<=MAX_ROWS,"bounded nonempty fixture table")
    return x


def complete(x,typ):
    return type(x) is typ and all(hasattr(x,k) for k in typ.__slots__)


@dataclass(frozen=True,slots=True)
class EligibilitySource:
    _seal:object
    _bytes:bytes


def bind_lr117(raw):
    need(type(raw) is bytes and digest_bytes(raw)==LR117_SHA,"exact published LR117 source required")
    return EligibilitySource(LR117_SEAL,raw)


def _eligibility_rule(source):
    need(complete(source,EligibilitySource) and source._seal is LR117_SEAL and
         type(source._bytes) is bytes and digest_bytes(source._bytes)==LR117_SHA,"exact inert eligibility dependency")
    raw=source._bytes
    mod=ModuleType("_orom_lr125_exact_lr117_inert")
    old=sys.modules.get(mod.__name__)
    sys.modules[mod.__name__]=mod
    try:
        exec(compile(raw,"<pinned detached LR117 data rules>","exec"),mod.__dict__)
    finally:
        if old is None:del sys.modules[mod.__name__]
        else:sys.modules[mod.__name__]=old
    need(mod.SCHEMA=="orom.lr117.inert-transport-plan/1.1" and mod.SYNTHETIC_NAMESPACE=="sim117_",
         "LR117 source policy version")
    def adult_policy(age,declared):
        try:return mod.eligibility(age,declared)
        except mod.Refusal as x:raise Refusal("pinned LR117 age/tri-state refusal") from x
    return adult_policy


@dataclass(frozen=True,slots=True)
class Actor:
    identity:str
    age:int
    occupation:str
    eligibility:bool|None


@dataclass(frozen=True,slots=True)
class RegisteredVehicle:
    identity:str
    plate:str
    model:str
    paint:str
    marker_refs:tuple[str,...]
    owner:str
    driver_claim:str|None


@dataclass(frozen=True,slots=True,eq=False)
class Registry:
    _seal:object
    version:int
    digest:str
    canonical_bytes:bytes
    actors:MappingProxyType
    vehicles:MappingProxyType
    plates:MappingProxyType


def marker_set(values,nonempty=False):
    return (type(values) is tuple and int(nonempty)<=len(values)<=len(MARKERS) and
            all(in_enum(m,MARKERS) for m in values) and len(set(values))==len(values))


def parse_catalog(raw,lr117):
    rule=_eligibility_rule(lr117)
    x=exact_row(strict_json(raw),("schema","version","actors","vehicles"))
    need(x["schema"]==CATALOG and nint(x["version"],1,MAX_TIME),"catalog version")
    actors={}; vehicles={}; plates={}
    actor_fields=("id","age","occupation","eligibility")
    vehicle_fields=("id","plate","model","paint","marks","owner","driver_claim")
    for raw_actor in list_rows(x["actors"]):
        a=exact_row(raw_actor,actor_fields)
        ident=a["id"]
        need(stable_id(ident,"actor") and ident not in actors and nint(a["age"],0,120) and
             type(a["occupation"]) is str and SID.fullmatch(a["occupation"]) is not None and
             (a["eligibility"] is None or type(a["eligibility"]) is bool),"unique fictional actor record")
        e=rule(a["age"],a["eligibility"])
        actors[ident]=Actor(ident,a["age"],a["occupation"],e)
    for raw_vehicle in list_rows(x["vehicles"]):
        a=exact_row(raw_vehicle,vehicle_fields)
        ident,plate,owner,driver=a["id"],normalize_plate(a["plate"]),a["owner"],a["driver_claim"]
        marks=tuple(a["marks"]) if type(a["marks"]) is list else None
        need(stable_id(ident,"vehicle") and ident not in vehicles and plate is not None and plate not in plates,
             "unique stable vehicle and normalized fictional plate")
        need(in_enum(a["model"],MODELS) and in_enum(a["paint"],PAINTS) and marker_set(marks,True),
             "fictional appearance")
        need(stable_id(owner,"actor") and owner in actors and actors[owner].age>=18,"exact adult registered fictional owner")
        need(driver is None or (stable_id(driver,"actor") and driver!=owner and driver in actors and actors[driver].age>=18),
             "optional separate adult driver claim; never an access grant")
        v=RegisteredVehicle(ident,plate,a["model"],a["paint"],tuple(sorted(marks)),owner,driver)
        vehicles[ident]=v
        plates[plate]=ident
    actors=dict(sorted(actors.items()));vehicles=dict(sorted(vehicles.items()))
    cb=canonical({"schema":CATALOG,"version":x["version"],"actors":[
         {"id":a.identity,"age":a.age,"occupation":a.occupation,"eligibility":a.eligibility} for a in actors.values()],
         "vehicles":[{"id":v.identity,"plate":v.plate,"model":v.model,"paint":v.paint,"marks":list(v.marker_refs),
                      "owner":v.owner,"driver_claim":v.driver_claim} for v in vehicles.values()]})
    freeze=(x["version"],digest_bytes(cb),cb,MappingProxyType(actors),MappingProxyType(vehicles),MappingProxyType(dict(sorted(plates.items()))))
    return Registry((REG_SEAL,*freeze),*freeze)


@dataclass(frozen=True,slots=True,eq=False)
class Cut:
    """Caller predeclared detached observation. Equality of values is never identity."""
    registry:Registry
    scenario:str
    epoch:int
    frame:int
    minute:int
    expected_identity_map_sha:str|None


@dataclass(frozen=True,slots=True)
class Memory:
    registry_digest:str
    actor:str
    expected_vehicle:str
    plate:str
    model:str
    paint:str
    place:str
    marks:tuple[str,...]
    observed_epoch:int
    observed_frame:int
    observed_minute:int


@dataclass(frozen=True,slots=True)
class Sighting:
    cut:Cut
    object_ref:str
    place:str
    model:str
    paint:str
    marks:tuple[str,...]
    plate_state:str
    seen_plate:str|None


@dataclass(frozen=True,slots=True)
class Capture:
    cut:Cut
    phase:str
    rows:tuple[Sighting,...]


@dataclass(frozen=True,slots=True,eq=False)
class Inspection:
    _seal:object
    cut:Cut
    digest:str
    mounted_identity:MappingProxyType


@dataclass(frozen=True,slots=True)
class Result:
    state:str
    stable_vehicle_reference:str|None=None
    relation_reference:str|None=None
    eligibility_reference:bool|None=None
    may_enter:bool=field(default=False,init=False)
    may_unlock:bool=field(default=False,init=False)
    may_start:bool=field(default=False,init=False)
    may_drive_or_move:bool=field(default=False,init=False)
    may_claim_ownership:bool=field(default=False,init=False)
    may_transfer_or_write_custody:bool=field(default=False,init=False)
    may_write_save_or_refresh_memory:bool=field(default=False,init=False)
    actual_authority:bool=field(default=False,init=False)


def registered(r):
    if not (complete(r,Registry) and type(r._seal) is tuple and len(r._seal)==7 and r._seal[0] is REG_SEAL):
        return False
    return all(actual is original for actual,original in zip(
           (r.version,r.digest,r.canonical_bytes,r.actors,r.vehicles,r.plates),r._seal[1:]))


def exact_cut(c,r):
    return (complete(c,Cut) and c.registry is r and stable_id(c.scenario,"scenario") and nint(c.epoch,1,MAX_TIME) and
            nint(c.frame,1,MAX_TIME) and nint(c.minute,0,MAX_TIME) and
            (c.expected_identity_map_sha is None or hash_tag(c.expected_identity_map_sha)))


def bind_predeclared_inspection(registry,cut,raw):
    """Pinned detached mapping cannot be derived from, or updated by, a perceived plate."""
    need(registered(registry) and exact_cut(cut,registry) and type(raw) is bytes and
         cut.expected_identity_map_sha is not None and digest_bytes(raw)==cut.expected_identity_map_sha,"pinned inspection preimage")
    row=exact_row(strict_json(raw),("schema","registry","scenario","epoch","frame","minute","objects"))
    need(row["schema"]==BINDINGS and row["registry"]==registry.digest and row["scenario"]==cut.scenario and
         all(type(row[k]) is int and row[k]==getattr(cut,k) for k in ("epoch","frame","minute")),"same inspection scope")
    seen={}; inverse=set()
    for entry in list_rows(row["objects"]):
        v=exact_row(entry,("object","vehicle"))
        obj,car=v["object"],v["vehicle"]
        need(stable_id(obj,"object") and stable_id(car,"vehicle") and obj not in seen and car not in inverse and
             car in registry.vehicles,"one-to-one independently predeclared fictional identity edge")
        seen[obj]=car; inverse.add(car)
    frozen=MappingProxyType(seen)
    return Inspection((BIND_SEAL,cut,cut.expected_identity_map_sha,frozen),cut,cut.expected_identity_map_sha,frozen)


def memory_matches(m,registry,cut,observer):
    return (complete(m,Memory) and type(m.registry_digest) is str and m.registry_digest==registry.digest and
       stable_id(m.actor,"actor") and m.actor==observer and stable_id(m.expected_vehicle,"vehicle") and
       m.expected_vehicle in registry.vehicles and stable_id(m.place,"place") and
       normalize_plate(m.plate) is not None and in_enum(m.model,MODELS) and in_enum(m.paint,PAINTS) and
       marker_set(m.marks) and nint(m.observed_epoch,cut.epoch,cut.epoch) and
       nint(m.observed_frame,1,cut.frame-1) and nint(m.observed_minute,0,cut.minute))


def scan_bookend(a,cut,phase):
    if not (complete(a,Capture) and a.cut is cut and type(a.phase) is str and a.phase==phase and
            type(a.rows) is tuple and len(a.rows)<=MAX_ROWS):
        return None
    seen={}
    for v in a.rows:
        if not (complete(v,Sighting) and v.cut is cut and stable_id(v.object_ref,"object") and v.object_ref not in seen and
                stable_id(v.place,"place") and in_enum(v.model,MODELS) and in_enum(v.paint,PAINTS) and
                marker_set(v.marks) and in_enum(v.plate_state,PLATE_STATES) and
                ((normalize_plate(v.seen_plate) is not None) if v.plate_state=="readable" else v.seen_plate is None)):
            return None
        seen[v.object_ref]=v
    return seen


def recognize(registry,cut,observer,memory,first,last,inspection=None):
    """Read-only advice. Never manufacture an inspection, update memory, or return an actionable object."""
    if not registered(registry) or not exact_cut(cut,registry) or not stable_id(observer,"actor") or observer not in registry.actors:
        return Result("hold_foreign_or_invalid_context")
    alpha=scan_bookend(first,cut,"initial")
    omega=scan_bookend(last,cut,"terminal")
    if alpha is None or omega is None or first is last or alpha!=omega:
        return Result("hold_unpaired_changed_or_invalid_sighting")
    if not memory_matches(memory,registry,cut,observer):
        return Result("hold_foreign_invalid_or_revised_memory")
    if cut.minute-memory.observed_minute>MEMORY_MAX_AGE:
        return Result("inspect_stale_memory_reference")
    expected=registry.vehicles[memory.expected_vehicle]
    relation=("registered_owner_reference_only" if observer==expected.owner else
              "optional_driver_claim_reference_only" if observer==expected.driver_claim else None)
    if relation is None:
        return Result("hold_no_registered_owner_or_driver_claim")
    if (normalize_plate(memory.plate)!=expected.plate or memory.model!=expected.model or memory.paint!=expected.paint or
        not set(memory.marks)<=set(expected.marker_refs)):
        return Result("hold_memory_conflicts_with_registry")
    visible={}
    for item in alpha.values():
        if item.plate_state!="readable": continue
        normalized=normalize_plate(item.seen_plate)
        if normalized in visible:
            return Result("hold_duplicate_visible_plate")
        visible[normalized]=item
    candidate=visible.get(expected.plate)
    if candidate is None:
        if any(v.model==memory.model and v.paint==memory.paint and v.plate_state!="readable" for v in alpha.values()):
            return Result("inspect_similar_vehicle_without_readable_plate")
        return Result("hold_remembered_plate_not_seen")
    if candidate.model!=expected.model or candidate.paint!=expected.paint or not set(memory.marks)<=set(candidate.marks):
        return Result("hold_plate_appearance_conflict")
    if inspection is None:
        return Result("inspect_relocated_appearance_requires_independent_binding" if candidate.place!=memory.place
                      else "inspect_plausible_appearance_requires_independent_binding")
    if not (complete(inspection,Inspection) and type(inspection._seal) is tuple and len(inspection._seal)==4 and
            inspection._seal[0] is BIND_SEAL and inspection.cut is cut and inspection._seal[1] is cut and
            type(inspection.digest) is str and inspection.digest==cut.expected_identity_map_sha and
            inspection.digest is inspection._seal[2] and inspection.mounted_identity is inspection._seal[3]):
        return Result("hold_foreign_or_stale_inspection")
    if set(inspection.mounted_identity)!=set(alpha):
        return Result("hold_inspection_scope_not_complete")
    # Cross-check all readable attached labels against the independently declared fixture.
    for normalized,seen in visible.items():
        if registry.vehicles[inspection.mounted_identity[seen.object_ref]].plate!=normalized:
            return Result("hold_swapped_or_detached_plate")
    if inspection.mounted_identity[candidate.object_ref]!=expected.identity:
        return Result("hold_swapped_or_detached_plate")
    return Result("reference_match_after_predeclared_inspection",expected.identity,relation,registry.actors[observer].eligibility)

