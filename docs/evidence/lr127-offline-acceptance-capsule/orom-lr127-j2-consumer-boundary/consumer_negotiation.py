#!/usr/bin/env python3
"""J2 detached LR125/126 consumption experiment. Does not implement LR127/J3."""
from dataclasses import dataclass, field
from hashlib import sha256
import json,re,sys
from types import MappingProxyType,ModuleType

OWNER_LR127="757eb5434166654449dc61034b00a911a39a969e"
SOURCE_TAG="lr127:source:fixture_j3_demo"
WORLD="lr127:world:fixture_j3_j2_v1"
PRODUCER="orom.lr127.fixture-only-opaque-producer/1"
CROSS="orom.lr127.fixture-only-compatibility/1"
WITNESS="orom.lr127.fixture-only-independent-j2-witness/1"
BEFORE="orom.lr127.fixture-only-immutable-baseline/1"
LR117="842f1b21875fa73dd892b56ebcb8e4378cb8811ce4f91b38d62d3626c7d67f44"
LR125_ID="f1bd6b1f6d1a54cf1139a37d2aa6ae955a8408953ed9f0240e5396f179c35a99"
LR125_KEY="bc0c97affb270dde44e9a782ac3ed693c34c341991a016d4ee992abdb0f8e483"
LR126="eb57daef37e61fbc4fc59cb5e3576daaa67df20d69a750cb959530b1d5205bdf"
ID_FREEZE="5b03c0fec6e983788cbb361c56179264a804a0b02b5e780628cf303d7208bafe"
KEY_FREEZE="bccefa2f073e5ce0452d4e50d7f304b5ed3fbb781942e56bb32f5441d3b5dfbf"
HIRE_FREEZE="c43d384e6597f779ec578e891f51dd8bbdacb42c9016b62688381df85298e615"
CAT_SHA="98632bfae9d98a17652be022840f46fae5aead1c91402185c1237ad495b0e546"
HIRE_FIX_SHA="76860d9f2a55e243e2163b3c002e452a585fc2a5baf3d8621682eb65f302ae80"
BASE_SHA="d9e3aacacd983a6501a13bc269be78f6335285943bb247880c634722321221ff"
B_CAP=32768
ROW_CAP=16
KINDS=frozenset(("personal","dedicated_hire"))
OPAQUE=re.compile(r"lr127:j3demo:[0-9a-f]{24}",re.ASCII)
J2_ID=re.compile(r"lr125:vehicle:[a-z][a-z0-9_]{0,31}",re.ASCII)
DIGEST=re.compile(r"[0-9a-f]{64}",re.ASCII)
SEAL=object()
MISSING_FOR_REAL=(
    "exact_reviewed_J3_manifest_version_required",
    "stable_opaque_physical_instance_identity_and_lifecycle_required",
    "authorized_J3_source_revision_artifact_and_instance_binding_required",
    "independently_reviewed_one_to_one_compatibility_and_migration_required",
    "independent_J2_owner_key_eligibility_and_service_evidence_or_unknown_required",
    "separate_host_integration_permission_required",
)


class Refusal(ValueError): pass


def need(x,r):
    if not x:raise Refusal(r)

def sha(b):return sha256(b).hexdigest()

def pattern(value,p):
    return type(value) is str and p.fullmatch(value) is not None

def literal(x,v):
    return type(x) is str and x==v

def ints(x):
    return type(x) is int and 1<=x<=2_147_483_646

def raw_bytes(b):
    return type(b) is bytes and 0<len(b)<=B_CAP

def exact_payload(b,h,r):
    need(raw_bytes(b) and pattern(h,DIGEST) and sha(b)==h,r)
    return b

def exact_row(x,keys,r):
    need(type(x) is dict and set(x)==set(keys.split()),r)
    return x

def rows(x,n,reason,at_least=1):
    need(type(x) is list and at_least<=len(x)<=n,reason)
    return x

def supported_kind(v):
    return type(v) is str and v in KINDS

def same_text(x,expect):
    return type(x) is str and x==expect

def same_int(x,expect):
    return ints(x) and type(expect) is int and x==expect

def old_source(raw,expected,name):
    exact_payload(raw,expected,"hold_local_review_preimage_missing")
    m=ModuleType(name);old=sys.modules.get(name)
    sys.modules[name]=m
    try:exec(compile(raw,"<pinned local J2 module>","exec"),m.__dict__)
    finally:
        if old is None:del sys.modules[name]
        else:sys.modules[name]=old
    return m


@dataclass(frozen=True,slots=True)
class Reviewed:
    _seal:object
    base:MappingProxyType
    owners_and_keys:MappingProxyType
    eligibility:MappingProxyType
    hire_references:MappingProxyType
    parse:object


def shaped(x,c):
    return type(x) is c and all(hasattr(x,n) for n in c.__slots__)


def _json(decode,raw,why):
    need(raw_bytes(raw),why)
    try:return decode(raw)
    except ValueError as e:raise Refusal(why) from e


def bind_local_reviews(lr117,id_code,id_catalog,key_code,hire_code,hire_data,base_raw):
    """Read exact portable rules and tables, never evaluate/key/custody action or scene."""
    ident=old_source(id_code,LR125_ID,"_lr127_pinned_j2_identity")
    key=old_source(key_code,LR125_KEY,"_lr127_pinned_j2_key")
    hire=old_source(hire_code,LR126,"_lr127_pinned_j2_hire")
    catalog=ident.parse_catalog(exact_payload(id_catalog,CAT_SHA,"hold_local_catalog_missing"),ident.bind_lr117(lr117))
    transit=hire.load_service_fixture(exact_payload(hire_data,HIRE_FIX_SHA,"hold_local_hire_fixture_missing"),
                                     hire.predeclare_sources(lr117,id_code))
    registrations=key._policy(key.FIXTURE_POLICY)
    need(type(registrations) is dict and set(registrations)==set(catalog.vehicles) and
         set(catalog.vehicles).isdisjoint(transit.vehicles),"hold_non_disjoint_personal_hire_bindings")
    static_owner={}
    for vid,value in catalog.vehicles.items():
        k=registrations[vid]
        need(k.owner_id==value.owner,"hold_local_owner_key_disagreement")
        static_owner[vid]=(value.owner,k.key_id)
    existing={vid:("personal" if vid in catalog.vehicles else "dedicated_hire") for vid in (*catalog.vehicles,*transit.vehicles)}
    jobs={d.id:(d.vehicle,d.route,d.actor,transit.lines[d.route].mode) for d in transit.duties.values()}
    eligibility={a.identity:a.eligibility for a in catalog.actors.values()}
    expected=exact_row(_json(ident.strict_json,exact_payload(base_raw,BASE_SHA,"hold_unknown_compatibility_baseline"),
                            "hold_invalid_baseline"),"schema source instances","hold_invalid_baseline_fields")
    need(same_text(expected["schema"],BEFORE) and same_text(expected["source"],SOURCE_TAG),"hold_unknown_compatibility_baseline")
    base={}
    for x in rows(expected["instances"],ROW_CAP,"hold_invalid_baseline_rows"):
        y=exact_row(x,"instance vehicle kind incarnation","hold_invalid_baseline_fields")
        a,v,k,n=y["instance"],y["vehicle"],y["kind"],y["incarnation"]
        need(pattern(a,OPAQUE) and pattern(v,J2_ID) and supported_kind(k) and ints(n) and a not in base and
             existing.get(v)==k,"hold_invalid_baseline_edge")
        base[a]=(v,k,n)
    need({v for v,_,_ in base.values()}==set(existing) and len(base)==len(existing),
         "hold_invalid_baseline_not_one_to_one")
    f=(MappingProxyType(base),MappingProxyType(static_owner),MappingProxyType(eligibility),MappingProxyType(jobs),ident.strict_json)
    return Reviewed((SEAL,*f),*f)


def verified_local(approved):
    if not (shaped(approved,Reviewed) and type(approved._seal) is tuple and len(approved._seal)==6 and approved._seal[0] is SEAL):
        return False
    return all(x is y for x,y in zip((approved.base,approved.owners_and_keys,approved.eligibility,approved.hire_references,
                                      approved.parse),approved._seal[1:]))


@dataclass(frozen=True,slots=True,eq=False)
class FixturePins:
    manifest_sha:str
    artifact_sha:str
    mapping_sha:str
    witness_sha:str|None


@dataclass(frozen=True,slots=True)
class Row:
    stable_vehicle_reference:str
    intended_consumer_kind:str
    owner_key_reference_state:str="unknown"
    eligibility_reference_state:str="unknown"
    hire_assignment_reference_state:str="unknown"


@dataclass(frozen=True,slots=True)
class Decision:
    status:str
    rows:tuple[Row,...]=()
    missing_for_real:tuple[str,...]=MISSING_FOR_REAL
    live_manifest_admission:bool=field(default=False,init=False)
    may_access_unlock_start_or_drive:bool=field(default=False,init=False)
    may_change_owner_key_or_custody:bool=field(default=False,init=False)
    may_use_hardware_or_seat:bool=field(default=False,init=False)
    may_dispatch_or_assign_service:bool=field(default=False,init=False)
    may_run_vehicle_or_persist:bool=field(default=False,init=False)
    may_publish_or_charge:bool=field(default=False,init=False)


def _provenance_header(x,sch):
    return (same_text(x["schema"],sch) and same_text(x["scope"],WORLD) and same_text(x["source"],SOURCE_TAG) and
            ints(x["epoch"]) and ints(x["revision"]))


def _peer(received,h,m):
    return (same_text(received["scope"],m["scope"]) and same_text(received["source"],m["source"]) and
            same_int(received["epoch"],m["epoch"]) and same_int(received["revision"],m["revision"]) and
            same_text(received["producer_manifest_sha"],h))


def _evidence(review,pins,raw,header,paired):
    indexes=({}, {}, {}) # matched paired model references only, never credentials
    if pins.witness_sha is None:
        need(raw is None,"hold_witness_not_independently_predeclared")
        return indexes
    b=exact_payload(raw,pins.witness_sha,"hold_missing_or_mismatched_j2_witness")
    parsed=exact_row(_json(review.parse,b,"hold_invalid_j2_witness"),
             "schema scope source epoch revision producer_manifest_sha compatibility_sha sources owners eligibility hire",
             "hold_invalid_j2_witness_fields")
    need(_provenance_header(parsed,WITNESS) and _peer(parsed,pins.manifest_sha,header) and
         same_text(parsed["compatibility_sha"],pins.mapping_sha),"hold_j2_witness_other_cut")
    links=exact_row(parsed["sources"],"identity custody eligibility hire","hold_wrong_j2_source_links")
    need(all(same_text(links[k],n) for k,n in (("identity",ID_FREEZE),("custody",KEY_FREEZE),
             ("eligibility",LR117),("hire",HIRE_FREEZE))),"hold_wrong_j2_source_links")
    by_owner,by_elig,by_hire=indexes
    for o in rows(parsed["owners"],ROW_CAP,"hold_invalid_owner_witness_rows",0):
        z=exact_row(o,"vehicle actor key","hold_invalid_owner_witness_fields")
        v=z["vehicle"]
        need(pattern(v,J2_ID) and v in paired and paired[v]=="personal" and v not in by_owner and
             type(z["actor"]) is str and type(z["key"]) is str and
             (z["actor"],z["key"])==review.owners_and_keys.get(v),"hold_wrong_owner_key_vehicle_binding")
        by_owner[v]="independent_personal_owner_key_fixture_match"
    for e in rows(parsed["eligibility"],ROW_CAP,"hold_invalid_eligibility_rows",0):
        z=exact_row(e,"vehicle actor state","hold_invalid_eligibility_fields")
        v=z["vehicle"]
        need(pattern(v,J2_ID) and v in by_owner and v not in by_elig and type(z["actor"]) is str and
             z["actor"]==review.owners_and_keys[v][0] and type(z["state"]) is bool and
             review.eligibility.get(z["actor"]) is z["state"],"hold_wrong_or_unknown_explicit_eligibility_binding")
        by_elig[v]="fictional_explicit_positive" if z["state"] else "fictional_explicit_negative"
    for h in rows(parsed["hire"],ROW_CAP,"hold_invalid_hire_witness_rows",0):
        z=exact_row(h,"vehicle duty line operator mode","hold_invalid_hire_witness_fields")
        v=z["vehicle"]
        need(pattern(v,J2_ID) and v in paired and paired[v]=="dedicated_hire" and v not in by_hire and
             all(type(z[k]) is str for k in ("duty","line","operator","mode")) and
             review.hire_references.get(z["duty"])==(v,z["line"],z["operator"],z["mode"]),
             "hold_wrong_or_foreign_dedicated_hire_assignment")
        by_hire[v]="independent_dedicated_hire_schedule_fixture_match"
    return indexes


def negotiate_fixture(review,pins,producer_artifact,manifest,compatibility,witness=None):
    """Only a predeclared synthetic protocol. Every real/new producer format stays HOLD."""
    if not verified_local(review):
        return Decision("hold_no_reviewed_j2_boundary")
    try:
        blob=_json(review.parse,manifest,"hold_unknown_or_malformed_producer")
        if type(blob) is not dict or not same_text(blob.get("schema"),PRODUCER):
            return Decision("hold_unreviewed_actual_J3_schema")
        need(shaped(pins,FixturePins),"hold_no_independent_fixture_pins")
        exact_payload(manifest,pins.manifest_sha,"hold_producer_manifest_pin_mismatch")
        exact_payload(producer_artifact,pins.artifact_sha,"hold_producer_artifact_pin_mismatch")
        m=exact_row(blob,"schema scope source epoch revision artifact_sha instances","hold_unknown_producer_fields")
        need(_provenance_header(m,PRODUCER) and same_text(m["artifact_sha"],pins.artifact_sha),"hold_wrong_producer_envelope")
        source_rows={}
        for e in rows(m["instances"],ROW_CAP,"hold_invalid_producer_instances"):
            z=exact_row(e,"instance kind incarnation","hold_unknown_producer_instance_fields")
            token,kind,n=z["instance"],z["kind"],z["incarnation"]
            need(pattern(token,OPAQUE) and supported_kind(kind) and ints(n) and token not in source_rows,
                 "hold_invalid_or_duplicate_opaque_instance")
            source_rows[token]=(kind,n)
        data=exact_payload(compatibility,pins.mapping_sha,"hold_missing_or_unpinned_mapping")
        f=exact_row(_json(review.parse,data,"hold_malformed_mapping"),
               "schema scope source epoch revision producer_manifest_sha entries","hold_unknown_mapping_fields")
        need(_provenance_header(f,CROSS) and _peer(f,pins.manifest_sha,m),"hold_wrong_mapping_cut")
        explicit={};target={}
        for e in rows(f["entries"],ROW_CAP,"hold_invalid_mapping_entries"):
            x=exact_row(e,"instance vehicle kind incarnation","hold_unknown_mapping_edge_fields")
            a,v,k,i=x["instance"],x["vehicle"],x["kind"],x["incarnation"]
            need(pattern(a,OPAQUE) and pattern(v,J2_ID) and supported_kind(k) and ints(i) and
                 a not in explicit and v not in target,"hold_mapping_duplicate_or_not_one_to_one")
            need(source_rows.get(a)==(k,i),"hold_mapping_unproved_instance_type_or_incarnation")
            need(review.base.get(a)==(v,k,i),"hold_unknown_or_remapped_immutable_identity")
            explicit[a]=v;target[v]=k
        # This toy cut defines its entire immutable set; no alias fallback, partial registration or migration.
        need(set(explicit)==set(source_rows)==set(review.base),"hold_mapping_or_manifest_incomplete")
        o,e,h=_evidence(review,pins,witness,m,target)
    except Refusal as refused:
        return Decision(str(refused))
    return Decision("detached_fixture_reference_only",tuple(Row(v,k,o.get(v,"unknown"),e.get(v,"unknown"),h.get(v,"unknown"))
                                                           for v,k in sorted(target.items())))

