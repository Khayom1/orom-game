"""LR-125 fictional inventory key custody. Pure detached game-state algebra only."""
from dataclasses import dataclass, replace
from hashlib import sha256
import json
import re

MAX_REVISION=10**9
MAX_ACTORS=64
MAX_VEHICLES=32
MAX_BATCH=16
MAX_SNAPSHOT_BYTES=98304
SCHEMA="orom.lr125.detached-fictional-key-custody"
ACTIVE_VERSION=2
ACTIONS=frozenset(("take_out","pocket","lock","unlock","enter","start","end_session","exit","sleep","wake"))
TRANSFER_ACTIONS=frozenset(("give","borrow","lend","drop","transfer","duplicate","assign_driver"))
TOKEN={label:re.compile(r"lr125:"+label+r":[a-z][a-z0-9_]{0,31}",re.ASCII)
       for label in ("world","actor","key","vehicle")}
HEX=re.compile(r"[0-9a-f]{64}",re.ASCII)
NO_EXTERNAL_EFFECTS=("actual_vehicle_control","native_engine_changes","j4_ui_or_animation_executed",
                     "actual_profile_or_files_accessed","real_credentials_processed","live_authority_granted",
                     "ownership_or_key_transfer_executed")

@dataclass(frozen=True,slots=True)
class Registration:
    vehicle_id:str
    key_id:str
    owner_id:str

@dataclass(frozen=True,slots=True)
class Policy:
    world_id:str
    epoch:int
    actor_ids:tuple[str,...]
    registrations:tuple[Registration,...]

@dataclass(frozen=True,slots=True)
class Actor:
    actor_id:str
    asleep:bool
    seated_vehicle:str|None

@dataclass(frozen=True,slots=True)
class Key:
    key_id:str
    vehicle_id:str
    custodian_id:str
    slot:str

@dataclass(frozen=True,slots=True)
class Vehicle:
    vehicle_id:str
    locked:bool
    occupant_id:str|None
    session_started:bool

@dataclass(frozen=True,slots=True)
class State:
    world_id:str
    epoch:int
    revision:int
    actors:tuple[Actor,...]
    keys:tuple[Key,...]
    vehicles:tuple[Vehicle,...]

@dataclass(frozen=True,slots=True)
class Intent:
    expected_state:State
    expected_world_id:str
    expected_epoch:int
    expected_revision:int
    actor_id:str
    vehicle_id:str
    key_id:str
    action:str

@dataclass(frozen=True,slots=True)
class HandCue:
    # Inert render hint. No logical destination or host/UI operation is called.
    world_id:str
    epoch:int
    revision:int
    actor_id:str
    key_id:str
    vehicle_id:str
    hand_state:str
    presentation_only:bool=True

@dataclass(frozen=True,slots=True)
class Transition:
    status:str
    reason:str
    state:State|None
    cues:tuple[HandCue,...]=()
    detached_only:bool=True

@dataclass(frozen=True,slots=True)
class CheckpointExpectation:
    world_id:str
    epoch:int
    expected_revision:int
    minimum_revision:int
    expected_content_sha256:str

@dataclass(frozen=True,slots=True)
class Checkpoint:
    content:bytes
    expectation:CheckpointExpectation

@dataclass(frozen=True,slots=True)
class Readback:
    status:str
    reason:str
    candidate:State|None
    source_version:int|None=None
    installation_authorized:bool=False

def _shape(value,c):
    return type(value) is c and all(hasattr(value,k) for k in c.__slots__)

def _id(value,kind):
    return type(value) is str and len(value)<=52 and TOKEN[kind].fullmatch(value) is not None

def _int(v,lo=0,hi=MAX_REVISION):
    return type(v) is int and lo<=v<=hi

def _none_or_id(x,kind):
    return x is None or _id(x,kind)

def _literal(value,choices):
    return type(value) is str and value in choices

def _policy(p):
    if not _shape(p,Policy) or not _id(p.world_id,"world") or not _int(p.epoch,1):
        return None
    ids=p.actor_ids; reg=p.registrations
    if (type(ids) is not tuple or not 1<=len(ids)<=MAX_ACTORS or
            not all(_id(a,"actor") for a in ids) or tuple(sorted(set(ids)))!=ids or
            type(reg) is not tuple or not 1<=len(reg)<=MAX_VEHICLES):
        return None
    seen=set(); binding={}
    for v in reg:
        if (not _shape(v,Registration) or not _id(v.vehicle_id,"vehicle") or not _id(v.key_id,"key")
                or not _id(v.owner_id,"actor") or v.owner_id not in ids or
                v.key_id in seen or v.vehicle_id in binding):
            return None
        binding[v.vehicle_id]=v;seen.add(v.key_id)
    if tuple(binding)!=tuple(sorted(binding)):
        return None
    return binding

def inspect(p,s):
    """Return mutable local indices, never the source state, after exact validation."""
    reg=_policy(p)
    if (reg is None or not _shape(s,State) or not _id(s.world_id,"world") or s.world_id!=p.world_id or
            not _int(s.epoch,1) or s.epoch!=p.epoch or not _int(s.revision) or
            type(s.actors) is not tuple or len(s.actors)!=len(p.actor_ids) or
            type(s.vehicles) is not tuple or len(s.vehicles)!=len(reg) or
            type(s.keys) is not tuple or len(s.keys)!=len(reg)):
        return None
    actors={}; keys={}; vehicles={}; in_hand=set()
    for a in s.actors:
        if (not _shape(a,Actor) or not _id(a.actor_id,"actor") or a.actor_id in actors or
                type(a.asleep) is not bool or not _none_or_id(a.seated_vehicle,"vehicle") or
                (a.asleep and a.seated_vehicle is not None)):
            return None
        actors[a.actor_id]=a
    if tuple(actors)!=p.actor_ids:
        return None
    for k in s.keys:
        if (not _shape(k,Key) or not _id(k.key_id,"key") or k.key_id in keys or
                not _id(k.vehicle_id,"vehicle") or not _id(k.custodian_id,"actor") or
                not _literal(k.slot,("pocket","hand"))):
            return None
        v=reg.get(k.vehicle_id)
        if v is None or (k.key_id,k.custodian_id)!=(v.key_id,v.owner_id):
            return None
        if k.slot=="hand":
            a=actors[k.custodian_id]
            if a.asleep or k.custodian_id in in_hand or a.seated_vehicle not in (None,k.vehicle_id):
                return None
            in_hand.add(k.custodian_id)
        keys[k.key_id]=k
    if tuple(keys)!=tuple(sorted(v.key_id for v in reg.values())):
        return None
    for v in s.vehicles:
        if (not _shape(v,Vehicle) or not _id(v.vehicle_id,"vehicle") or v.vehicle_id in vehicles or
                v.vehicle_id not in reg or type(v.locked) is not bool or type(v.session_started) is not bool or
                not _none_or_id(v.occupant_id,"actor") or
                (v.locked and v.occupant_id is not None) or (v.session_started and v.occupant_id is None)):
            return None
        if v.occupant_id is not None:
            a=actors.get(v.occupant_id)
            if a is None or a.asleep or v.occupant_id!=reg[v.vehicle_id].owner_id or a.seated_vehicle!=v.vehicle_id:
                return None
        vehicles[v.vehicle_id]=v
    if tuple(vehicles)!=tuple(reg):
        return None
    for a in actors.values():
        if a.seated_vehicle is not None:
            v=vehicles.get(a.seated_vehicle)
            if v is None or v.occupant_id!=a.actor_id:
                return None
    return reg,actors,keys,vehicles

def initial(p):
    reg=_policy(p)
    if reg is None:return None
    return State(p.world_id,p.epoch,0,tuple(Actor(k,False,None) for k in p.actor_ids),
                 tuple(Key(r.key_id,r.vehicle_id,r.owner_id,"pocket") for r in sorted(p.registrations,key=lambda x:x.key_id)),
                 tuple(Vehicle(v,True,None,False) for v in reg))

def _effects():
    return dict.fromkeys(NO_EXTERNAL_EFFECTS,False)

def display_cues(p,out):
    """Read only typed inert hand cues consistent with this candidate state."""
    if (not _shape(out,Transition) or not _literal(out.status,("candidate",)) or
            not _literal(out.reason,("fictional_state_projection_only",)) or out.detached_only is not True or
            type(out.cues) is not tuple or len(out.cues)>MAX_BATCH):
        return ()
    valid=inspect(p,out.state)
    if valid is None:return ()
    _,_,keys,_=valid
    seen=set()
    for cue in out.cues:
        if (not _shape(cue,HandCue) or not _id(cue.world_id,"world") or not _int(cue.epoch,1) or
                not _int(cue.revision) or not _id(cue.actor_id,"actor") or not _id(cue.key_id,"key") or
                not _id(cue.vehicle_id,"vehicle") or cue.presentation_only is not True or
                cue.actor_id in seen or (cue.world_id,cue.epoch,cue.revision)!=
                (out.state.world_id,out.state.epoch,out.state.revision)):
            return ()
        k=keys.get(cue.key_id)
        if (k is None or (k.custodian_id,k.vehicle_id)!=(cue.actor_id,cue.vehicle_id) or
                not _literal(cue.hand_state,("visible_in_hand" if k.slot=="hand" else "stored_in_pocket",))):
            return ()
        seen.add(cue.actor_id)
    return out.cues

def _correct_intent(r):
    return (_shape(r,Intent) and _id(r.expected_world_id,"world") and _int(r.expected_epoch,1) and
            _int(r.expected_revision) and _id(r.actor_id,"actor") and _id(r.vehicle_id,"vehicle") and
            _id(r.key_id,"key") and _literal(r.action,ACTIONS|TRANSFER_ACTIONS))

def project(p,current,intents):
    """Compare with the exact supplied immutable current cut; return one candidate or none.

    Disjoint actors/assets can advance together. Any ambiguity, obsolete or rejected
    command holds the whole batch; there is no winner picked by queue arrival.
    """
    view=inspect(p,current)
    if view is None:return Transition("hold","invalid_registry_or_current_state",None)
    def hold(why):return Transition("hold",why,current)
    if type(intents) is not tuple or not 1<=len(intents)<=MAX_BATCH or not all(_correct_intent(r) for r in intents):
        return hold("invalid_typed_intent_batch")
    reg,actors,keys,vehicles=view
    for r in intents:
        if (r.expected_state is not current or (r.expected_world_id,r.expected_epoch,r.expected_revision)!=
                (current.world_id,current.epoch,current.revision)):
            return hold("stale_or_foreign_current_cut")
    if any(r.action in TRANSFER_ACTIONS for r in intents):
        return hold("transfer_or_duplication_not_authorized")
    if len({r.actor_id for r in intents})!=len(intents) or len({r.key_id for r in intents})!=len(intents) or len({r.vehicle_id for r in intents})!=len(intents):
        return hold("competing_or_duplicate_intents")
    for r in intents:
        v=reg.get(r.vehicle_id)
        k=keys.get(r.key_id)
        if v is None or k is None or v.key_id!=r.key_id or k.vehicle_id!=r.vehicle_id:
            return hold("wrong_or_unregistered_key_for_vehicle")
        if r.actor_id!=v.owner_id or r.actor_id!=k.custodian_id:
            return hold("actor_not_registered_owner_and_custodian")
    if current.revision>=MAX_REVISION:
        return hold("fixture_revision_capacity")
    rev=current.revision+1;notes=[]
    def slot(k,target):
        if k.slot!=target:
            keys[k.key_id]=replace(k,slot=target)
            notes.append(HandCue(current.world_id,current.epoch,rev,k.custodian_id,k.key_id,k.vehicle_id,
                                 "visible_in_hand" if target=="hand" else "stored_in_pocket"))
    for q in sorted(intents,key=lambda r:(r.actor_id,r.vehicle_id,r.key_id)):
        a=actors[q.actor_id];k=keys[q.key_id];v=vehicles[q.vehicle_id]
        cmd=q.action
        hand=next((i for i in keys.values() if i.custodian_id==a.actor_id and i.slot=="hand"),None)
        if cmd=="sleep":
            if a.asleep or a.seated_vehicle is not None:
                return hold("sleep_requires_awake_unseated_owner")
            if hand is not None:slot(hand,"pocket")
            actors[a.actor_id]=replace(a,asleep=True)
        elif cmd=="wake":
            if not a.asleep:return hold("wake_requires_sleep")
            actors[a.actor_id]=replace(a,asleep=False)
        elif a.asleep:
            return hold("owner_asleep")
        elif cmd=="take_out":
            if hand is not None or a.seated_vehicle not in (None,v.vehicle_id):
                return hold("hand_busy_or_other_vehicle_context")
            slot(k,"hand")
        elif cmd=="pocket":
            if k.slot!="hand":
                return hold("matching_key_not_in_hand")
            slot(k,"pocket")
        elif cmd in ("lock","unlock"):
            if k.slot!="hand" or a.seated_vehicle is not None or v.occupant_id is not None:
                return hold("outside_matching_key_in_hand_required")
            desired=cmd=="lock"
            if v.locked is desired:
                return hold("no_fixture_state_change")
            vehicles[v.vehicle_id]=replace(v,locked=desired)
        elif cmd=="enter":
            if v.locked or v.occupant_id is not None or a.seated_vehicle is not None:
                return hold("entry_requires_unlocked_empty_matching_fixture")
            if hand is not None:slot(hand,"pocket")
            actors[a.actor_id]=replace(a,seated_vehicle=v.vehicle_id)
            vehicles[v.vehicle_id]=replace(v,occupant_id=a.actor_id)
        elif cmd in ("start","exit","end_session"):
            if a.seated_vehicle!=v.vehicle_id or v.occupant_id!=a.actor_id:
                return hold("not_current_matching_fixture_occupant")
            if cmd=="start":
                if v.locked or v.session_started or k.slot!="hand":
                    return hold("matching_hand_key_and_unstarted_fixture_required")
                vehicles[v.vehicle_id]=replace(v,session_started=True)
                slot(k,"pocket")
            elif cmd=="end_session":
                if not v.session_started:return hold("no_fixture_state_change")
                vehicles[v.vehicle_id]=replace(v,session_started=False)
                if hand is not None:slot(hand,"pocket")
            else:
                actors[a.actor_id]=replace(a,seated_vehicle=None)
                vehicles[v.vehicle_id]=replace(v,session_started=False,occupant_id=None)
                if hand is not None:slot(hand,"pocket")
    candidate=State(current.world_id,current.epoch,rev,tuple(actors.values()),tuple(keys.values()),tuple(vehicles.values()))
    if inspect(p,candidate) is None:
        return hold("derived_fixture_invariant_hold")
    return Transition("candidate","fictional_state_projection_only",candidate,tuple(notes))

def _json(v):
    return json.dumps(v,ensure_ascii=True,sort_keys=True,separators=(",",":"),allow_nan=False).encode("ascii")

def _registry_trace(p):
    return sha256(_json({"world_id":p.world_id,"epoch":p.epoch,"actor_ids":p.actor_ids,
             "registrations":[[r.vehicle_id,r.key_id,r.owner_id] for r in p.registrations]})).hexdigest()

def _wire(p,s,version):
    ka=[{"key_id":k.key_id,"vehicle_id":k.vehicle_id,"custodian_id":k.custodian_id} for k in s.keys]
    if version==2:
        for raw,k in zip(ka,s.keys):raw["slot"]=k.slot
    return {"schema":SCHEMA,"version":version,"registry_fixture_sha256":_registry_trace(p),
            "world_id":s.world_id,"epoch":s.epoch,"revision":s.revision,
            "actors":[{"actor_id":a.actor_id,"asleep":a.asleep,"seated_vehicle":a.seated_vehicle} for a in s.actors],
            "keys":ka,"vehicles":[{"vehicle_id":v.vehicle_id,"locked":v.locked,"occupant_id":v.occupant_id,
                                   "session_started":v.session_started} for v in s.vehicles]}

def checkpoint(p,s,version=ACTIVE_VERSION):
    """Encode to canonical bytes only. Synthetic v1 had no visible hand slot."""
    if (inspect(p,s) is None or not _int(version,1,2) or
            (version==1 and any(k.slot!="pocket" for k in s.keys))):
        return None
    raw=_json(_wire(p,s,version))
    if len(raw)>MAX_SNAPSHOT_BYTES:return None
    return Checkpoint(raw,CheckpointExpectation(s.world_id,s.epoch,s.revision,s.revision,sha256(raw).hexdigest()))

class _InvalidWire(ValueError):
    pass

def _object(pairs):
    r={}
    for k,v in pairs:
        if k in r:
            raise _InvalidWire("duplicate_field")
        r[k]=v
    return r

def _constant(_):
    raise _InvalidWire("nonfinite_wire")

def _row(x,keys):
    return type(x) is dict and len(x)==len(keys) and all(type(k) is str and k in keys for k in x)

def _decode(p,raw):
    x=json.loads(raw.decode("ascii"),object_pairs_hook=_object,parse_constant=_constant)
    if not _row(x,("schema","version","registry_fixture_sha256","world_id","epoch","revision","actors","keys","vehicles")):
        raise _InvalidWire("bad_snapshot_shape")
    v=x["version"]
    if (not _int(v,1,2) or not _literal(x["schema"],(SCHEMA,)) or
            not _literal(x["registry_fixture_sha256"],(_registry_trace(p),)) or
            any(type(x[k]) is not list for k in ("actors","keys","vehicles")) or
            len(x["actors"])!=len(p.actor_ids) or len(x["keys"])!=len(p.registrations) or
            len(x["vehicles"])!=len(p.registrations)):
        raise _InvalidWire("foreign_registry_or_version")
    actors=[];keys=[];vehicles=[]
    for a in x["actors"]:
        if not _row(a,("actor_id","asleep","seated_vehicle")):raise _InvalidWire("bad_actor_record")
        actors.append(Actor(a["actor_id"],a["asleep"],a["seated_vehicle"]))
    for k in x["keys"]:
        fields=("key_id","vehicle_id","custodian_id","slot") if v==2 else ("key_id","vehicle_id","custodian_id")
        if not _row(k,fields):raise _InvalidWire("bad_key_record")
        keys.append(Key(k["key_id"],k["vehicle_id"],k["custodian_id"],k["slot"] if v==2 else "pocket"))
    for v0 in x["vehicles"]:
        if not _row(v0,("vehicle_id","locked","occupant_id","session_started")):raise _InvalidWire("bad_vehicle_record")
        vehicles.append(Vehicle(v0["vehicle_id"],v0["locked"],v0["occupant_id"],v0["session_started"]))
    s=State(x["world_id"],x["epoch"],x["revision"],tuple(actors),tuple(keys),tuple(vehicles))
    if inspect(p,s) is None or raw!=_json(_wire(p,s,v)):
        raise _InvalidWire("invalid_or_noncanonical_snapshot")
    return s,v

def readback(p,raw,fence,active=None):
    """Read a pinned synthetic snapshot without applying it to an active world.

    A declared fixture fence is not an authorization or proof of persistence. An
    offline reader cannot know an unreported newer cut; a separately supplied
    current cut or revision floor makes stale/conflicting snapshots refuse.
    """
    def no(reason):return Readback("hold",reason,None)
    if _policy(p) is None or (active is not None and inspect(p,active) is None):
        return no("invalid_registry_or_active_cut")
    if (not _shape(fence,CheckpointExpectation) or not _id(fence.world_id,"world") or
            not _int(fence.epoch,1) or (fence.world_id,fence.epoch)!=(p.world_id,p.epoch) or
            not _int(fence.expected_revision) or not _int(fence.minimum_revision) or
            type(fence.expected_content_sha256) is not str or HEX.fullmatch(fence.expected_content_sha256) is None):
        return no("unproved_fixture_checkpoint_fence")
    if type(raw) is not bytes or not 1<=len(raw)<=MAX_SNAPSHOT_BYTES:
        return no("invalid_snapshot_bytes")
    if sha256(raw).hexdigest()!=fence.expected_content_sha256:
        return no("checkpoint_content_mismatch")
    try:
        s,v=_decode(p,raw)
    except (_InvalidWire,UnicodeError,ValueError,TypeError,RecursionError,OverflowError):
        return no("invalid_snapshot_structure_or_provenance")
    if s.revision<max(fence.minimum_revision,active.revision if active is not None else 0):
        return no("stale_checkpoint_revision")
    if s.revision!=fence.expected_revision:
        return no("checkpoint_revision_mismatch")
    if active is not None and s.revision==active.revision:
        if active!=s:
            return no("same_revision_conflicting_checkpoint")
        return Readback("read_only","equal_to_active_fixture_no_replacement",active,v)
    return Readback("read_only","detached_checkpoint_candidate_only",s,v)

FIXTURE_POLICY=Policy(
    "lr125:world:toy_village",1,
    ("lr125:actor:fixture_owner_a","lr125:actor:fixture_owner_b","lr125:actor:fixture_owner_c","lr125:actor:fixture_visitor"),
    (Registration("lr125:vehicle:bogiston_01","lr125:key:fixture_key_a","lr125:actor:fixture_owner_a"),
     Registration("lr125:vehicle:bogiston_02","lr125:key:fixture_key_b","lr125:actor:fixture_owner_b"),
     Registration("lr125:vehicle:chashmasor_01","lr125:key:fixture_key_c","lr125:actor:fixture_owner_c")))

