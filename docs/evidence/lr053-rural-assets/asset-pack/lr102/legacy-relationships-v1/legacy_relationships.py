#!/usr/bin/env python3
"""Read-only binding/planning of state missing from OROM's frozen v2 checkpoint."""
from __future__ import annotations

import hashlib
import json
import math
import re
import struct
from dataclasses import dataclass
from typing import Callable, Protocol

from legacy_config import PEOPLE, MAX_CONFIG, MAX_OPAQUE_BYTES, Refusal, canonical_record, exact_float, need, parse_legacy

HEAD = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
MAGIC = b"OROMWORLD2"
FORMAT = "orom-living-relationships-v1"
MAX_WORLD_PAYLOAD = 2_097_152
MAX_WORLD_FILE = len(MAGIC) + 36 + MAX_WORLD_PAYLOAD
MAX_SUPPLEMENT = 140_000
STOCK = "OROM-world-v2.save"
LEGACY = "orom-life.cfg"
HEX64 = re.compile(r"[0-9a-f]{64}")
NONCE = re.compile(r"[0-9a-f]{32,64}")
SLOTS = {"default": STOCK, **{f"{i:02d}": f"OROM-world-v2-slot-{i:02d}.save" for i in range(1,9)}}


def sha(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def hex_sha(value: object) -> bool:
    return type(value) is str and HEX64.fullmatch(value) is not None


def bare_nonce(value: object) -> bool:
    return type(value) is str and NONCE.fullmatch(value) is not None


@dataclass(frozen=True, slots=True)
class Request:
    intent: str
    role: str
    slot: str
    ticket: str
    epoch: int
    profile_scope: str
    operation: str


@dataclass(frozen=True, slots=True)
class Receipt:
    request: Request  # native owner's current, lease-bound Continue; not UI text/trust
    root_id: str
    lease_id: str
    source_commit: str
    native_checkpoint_validated: bool
    private_root_validated: bool
    exclusive_lease_validated: bool
    canonical_slot_validated: bool
    checkpoint_name: str
    checkpoint_sha256: str
    legacy_kind: str = ""
    legacy_sha256: str = ""
    supplement_sha256: str = ""


@dataclass(frozen=True, slots=True)
class Read:
    """Supplied by an independently verified, read-only local slot controller."""
    basename: str
    root_id: str
    lease_id: str
    canonical_regular_stable: bool
    link_count: int
    content: bytes


class Reader(Protocol):
    """Trusted controller can invalidate authorization during a transaction."""
    def confirms_current_authority(self, request: Request, root_id: str, lease_id: str) -> bool: ...
    def __call__(self, basename: str, cap: int) -> Read: ...


class Observations:
    """Reconcile fresh observations already collected by the exclusive owner."""
    def __init__(self, receipt: Receipt, records: dict[str,Read], live_authority: Callable[[Request,str,str],bool]):
        self.receipt=receipt
        self.records=records
        self.live_authority=live_authority

    def confirms_current_authority(self, request: Request, root_id: str, lease_id: str) -> bool:
        return (request==self.receipt.request and root_id==self.receipt.root_id and lease_id==self.receipt.lease_id
                and callable(self.live_authority) and self.live_authority(request,root_id,lease_id) is True)

    def __call__(self, basename: str, cap: int) -> Read:
        return self.records[basename]


@dataclass(frozen=True, slots=True)
class AtomicPlan:
    slot: str
    profile_scope: str
    ticket: str
    epoch: int
    operation: str
    checkpoint_name: str
    checkpoint_sha256: str
    root_id: str
    lease_id: str
    target_name: str
    content: bytes
    content_sha256: str
    source_name: str
    source_sha256: str
    target_must_be_absent: bool = True
    preserve_checkpoint_and_source: bool = True


@dataclass(frozen=True, slots=True)
class Continuation:
    slot: str
    profile_scope: str
    ticket: str
    epoch: int
    checkpoint_sha256: str
    root_id: str
    lease_id: str
    artifact_sha256: str
    resident_bits: tuple[tuple[str,str,str], ...]
    opaque: tuple[tuple[str,str,str], ...]


def literal_scope(value: object) -> bool:
    return (type(value) is Request and type(value.intent) is str and type(value.role) is str and type(value.slot) is str
            and type(value.operation) is str and type(value.epoch) is int and value.epoch > 0
            and bare_nonce(value.ticket) and bare_nonce(value.profile_scope))


def require_authority(request: Request, receipt: Receipt, operation: str) -> None:
    # Not authorization by construction: the outer native owner must issue a
    # verified receipt in-process after user intent/lease checks. An altered
    # UI field or text request must not give a tool this capability.
    need(literal_scope(request), "untrusted_request")
    need(type(request.intent) is str and type(request.role) is str and request.intent == "continue" and request.role == "offline", "no_storage_for_this_mode")
    need(type(receipt) is Receipt and literal_scope(receipt.request) and request == receipt.request, "stale_or_mismatched_continue")
    need(type(request.operation) is str and type(request.slot) is str and request.operation == operation and request.slot in SLOTS, "wrong_operation_or_slot")
    need(type(request.epoch) is int and request.epoch > 0 and bare_nonce(request.ticket) and bare_nonce(request.profile_scope)
         and bare_nonce(receipt.root_id) and bare_nonce(receipt.lease_id), "invalid_scope_or_lease")
    need(receipt.source_commit == HEAD and all(x is True for x in (receipt.native_checkpoint_validated, receipt.private_root_validated,
         receipt.exclusive_lease_validated, receipt.canonical_slot_validated)), "unverified_native_scope")
    base = SLOTS[request.slot]
    need(receipt.checkpoint_name in (base, base + ".bak") and hex_sha(receipt.checkpoint_sha256), "invalid_checkpoint_binding")


def require_live_reader(reader: Reader, receipt: Receipt) -> None:
    current=getattr(reader,"confirms_current_authority",None)
    need(callable(current),"current_reader_authority_missing")
    try:
        allowed=current(receipt.request,receipt.root_id,receipt.lease_id)
    except OSError:
        raise Refusal("reader_authority_check_failed") from None
    need(allowed is True,"reader_authority_lost")


def read_checked(reader: Reader, receipt: Receipt, basename: str, cap: int, expected: str) -> bytes:
    # Receipt validation happens before this function is reachable. The native
    # reader must perform independent no-link, regular, stable identity checks
    # with its actual platform and already-open canonical parent.
    need(callable(reader) and type(basename) is str and not any(x in basename for x in ("/", "\\", "\0"))
         and hex_sha(expected), "invalid_read_binding")
    require_live_reader(reader,receipt)
    try:
        observed = reader(basename, cap)
    except (OSError, KeyError):
        raise Refusal("bounded_read_failed") from None
    require_live_reader(reader,receipt)
    need(type(observed) is Read and observed.basename == basename and observed.root_id == receipt.root_id
         and observed.lease_id == receipt.lease_id and observed.canonical_regular_stable is True
         and type(observed.link_count) is int and observed.link_count == 1, "unsupported_or_replaced_file_identity")
    need(type(observed.content) is bytes and 0 < len(observed.content) <= cap, "bounded_read_failed")
    need(sha(observed.content) == expected, "verified_input_changed")
    return observed.content


def check_envelope(raw: bytes) -> None:
    """Envelope only; signed/typed Variant validation remains WorldCheckpoint's."""
    minimum = len(MAGIC) + 36
    need(type(raw) is bytes and minimum < len(raw) <= MAX_WORLD_FILE, "truncated_or_oversize_checkpoint")
    need(raw[:len(MAGIC)] == MAGIC, "unsupported_checkpoint_envelope")
    length = int.from_bytes(raw[len(MAGIC):len(MAGIC)+4], "little")
    need(0 < length <= MAX_WORLD_PAYLOAD and length == len(raw)-minimum, "truncated_checkpoint_payload")
    need(hashlib.sha256(raw[minimum:]).digest() == raw[len(MAGIC)+4:minimum], "bad_checkpoint_payload_digest")


def supplement_name(slot: str, checkpoint_sha256: str) -> str:
    need(type(slot) is str and slot in SLOTS and hex_sha(checkpoint_sha256), "invalid_supplement_binding")
    # Content address follows the chosen checkpoint bytes even after stock
    # rotation from primary to backup; slot basename remains authoritative.
    return SLOTS[slot] + ".relationships-v1-" + checkpoint_sha256 + ".json"


def dumps_exact(data: dict) -> bytes:
    return (json.dumps(data, ensure_ascii=True, allow_nan=False, sort_keys=True, separators=(",", ":"))+"\n").encode("ascii")


def prepare_legacy_migration(request: Request, receipt: Receipt, reader: Reader) -> AtomicPlan:
    require_authority(request,receipt,"legacy_migration")
    # A legacy .cfg declares no world ID or generation. Do not infer a pairing
    # from mtime, filename alone, or a rolled-back primary/backup.
    need(request.slot == "default" and receipt.checkpoint_name == STOCK
         and receipt.legacy_kind == "independently_reviewed_default_primary_pair"
         and hex_sha(receipt.legacy_sha256) and receipt.supplement_sha256 == "",
         "legacy_pair_unproven_or_cross_slot")
    world = read_checked(reader,receipt,receipt.checkpoint_name,MAX_WORLD_FILE,receipt.checkpoint_sha256)
    check_envelope(world)
    original = read_checked(reader,receipt,LEGACY,MAX_CONFIG,receipt.legacy_sha256)
    legacy = parse_legacy(original)
    data = {
        "format": FORMAT,
        "source_commit": HEAD,
        "slot": request.slot,
        "checkpoint_sha256": receipt.checkpoint_sha256,
        "legacy": {"name":LEGACY,"size":legacy.source_size,"sha256":legacy.source_sha256,"retain_original":True},
        "residents": [{"actor":actor,"decimal":lexeme,"binary64_be":bits} for actor,lexeme,bits in legacy.rows],
        "opaque": [{"section":section,"key":key,"record_base64":encoded} for section,key,encoded in legacy.opaque]
    }
    content = dumps_exact(data)
    need(len(content) <= MAX_SUPPLEMENT,"supplement_size_outside_bound")
    # A plan and opaque records stay in the selected private profile. They are
    # not transferable receipts, telemetry, evidence attachments or writes.
    return AtomicPlan(request.slot,request.profile_scope,request.ticket,request.epoch,request.operation,
                      receipt.checkpoint_name,receipt.checkpoint_sha256,receipt.root_id,receipt.lease_id,
                      supplement_name(request.slot,receipt.checkpoint_sha256),content,sha(content),LEGACY,legacy.source_sha256)


def unique_object(pairs: list[tuple[str,object]]) -> dict:
    out = {}
    for key,value in pairs:
        need(key not in out,"duplicate_supplement_key")
        out[key]=value
    return out


def payload_decode(raw: bytes, slot: str, checkpoint_sha: str) -> tuple[tuple[tuple[str,str,str], ...], tuple[tuple[str,str,str], ...]]:
    need(type(raw) is bytes and 0 < len(raw) <= MAX_SUPPLEMENT, "supplement_size_outside_bound")
    def no_const(_):
        raise Refusal("noncanonical_numeric_supplement")
    def bounded_int(value):
        need(len(value)<=9,"oversize_integer_supplement")
        return int(value)
    try:
        data=json.loads(raw.decode("ascii"),object_pairs_hook=unique_object,parse_constant=no_const,parse_float=no_const,parse_int=bounded_int)
    except (UnicodeDecodeError,json.JSONDecodeError,RecursionError):
        raise Refusal("invalid_supplement_encoding") from None
    need(type(data) is dict and set(data)=={"format","source_commit","slot","checkpoint_sha256","legacy","residents","opaque"},
         "unrecognized_supplement_schema")
    need(data["format"]==FORMAT and data["source_commit"]==HEAD and data["slot"]==slot and data["checkpoint_sha256"]==checkpoint_sha,
         "cross_slot_or_checkpoint_supplement")
    try:
        need(dumps_exact(data)==raw,"noncanonical_supplement_bytes")
    except (RecursionError, UnicodeError):
        raise Refusal("invalid_supplement_encoding") from None
    lineage=data["legacy"]
    need(lineage is None or (slot=="default" and type(lineage) is dict and set(lineage)=={"name","size","sha256","retain_original"}
        and lineage["name"]==LEGACY and type(lineage["size"]) is int and 0 < lineage["size"]<=MAX_CONFIG
        and hex_sha(lineage["sha256"]) and lineage["retain_original"] is True), "private_source_lineage_not_retained")
    residents=data["residents"]
    need(type(residents) is list and len(residents)==len(PEOPLE),"incomplete_resident_state")
    rows=[]
    for expected,row in zip(PEOPLE,residents):
        need(type(row) is dict and set(row)=={"actor","decimal","binary64_be"} and row["actor"]==expected,"resident_identity_changed")
        lexeme,bits=exact_float(row["decimal"])
        need(bits==row["binary64_be"],"resident_value_bits_changed")
        rows.append((expected,lexeme,bits))
    opaque=data["opaque"]
    need(type(opaque) is list and len(opaque)<=128 and (lineage is not None or not opaque),"unbound_opaque_legacy")
    corpus=[]
    seen=set()
    total=0
    for row in opaque:
        need(type(row) is dict and set(row)=={"section","key","record_base64"},"invalid_opaque_row")
        section,key,record=(row["section"],row["key"],row["record_base64"])
        raw_record=canonical_record(section,key,record)
        total+=len(raw_record)
        need((section,key) not in seen and total<=MAX_OPAQUE_BYTES,"duplicate_or_unbounded_opaque_rows")
        seen.add((section,key))
        corpus.append((section,key,record))
    return tuple(rows),tuple(corpus)


def confirm_plan_before_atomic_publish(request: Request, receipt: Receipt, plan: AtomicPlan, *,
                                       checkpoint_now: Read, legacy_now: Read, destination_absent_stable: bool,
                                       live_authority: Callable[[Request,str,str],bool]) -> str:
    """New observation/same lease; does not publish, rename or overwrite anything."""
    require_authority(request,receipt,"legacy_migration")
    need(type(plan) is AtomicPlan and request.slot=="default" and plan.slot==request.slot and
         receipt.legacy_kind=="independently_reviewed_default_primary_pair" and receipt.supplement_sha256=="" and
         receipt.checkpoint_name==STOCK and plan.checkpoint_name==receipt.checkpoint_name
         and plan.checkpoint_sha256==receipt.checkpoint_sha256 and plan.source_name==LEGACY and
         plan.source_sha256==receipt.legacy_sha256 and plan.target_name==supplement_name(plan.slot,plan.checkpoint_sha256)
         and plan.root_id==receipt.root_id and plan.lease_id==receipt.lease_id and plan.target_must_be_absent is True
         and plan.preserve_checkpoint_and_source is True and destination_absent_stable is True, "stale_or_occupied_publish_plan")
    observations={receipt.checkpoint_name:checkpoint_now, LEGACY:legacy_now}
    regen=prepare_legacy_migration(request,receipt,Observations(receipt,observations,live_authority))
    need(regen==plan and sha(plan.content)==plan.content_sha256,"publish_plan_content_changed")
    payload_decode(plan.content,plan.slot,plan.checkpoint_sha256)
    return "EXACT_CREATE_ONLY_PLAN_CALLER_ATOMIC_COMMIT_REQUIRED"


def continue_scoped(request: Request, receipt: Receipt, reader: Reader) -> Continuation:
    require_authority(request,receipt,"scoped_continue")
    need(receipt.legacy_kind=="" and receipt.legacy_sha256=="" and hex_sha(receipt.supplement_sha256),
         "scoped_continue_requires_exact_admitted_artifact")
    world=read_checked(reader,receipt,receipt.checkpoint_name,MAX_WORLD_FILE,receipt.checkpoint_sha256)
    check_envelope(world)
    basename=supplement_name(request.slot,receipt.checkpoint_sha256)
    payload=read_checked(reader,receipt,basename,MAX_SUPPLEMENT,receipt.supplement_sha256)
    relationships,opaque=payload_decode(payload,request.slot,receipt.checkpoint_sha256)
    return Continuation(request.slot,request.profile_scope,request.ticket,request.epoch,
                        receipt.checkpoint_sha256,receipt.root_id,receipt.lease_id,sha(payload),relationships,opaque)


def prepare_same_slot_followup(request: Request, receipt: Receipt, previous: Continuation,
                               captured_values: dict[str,float], reader: Reader) -> AtomicPlan:
    """Derive same-slot metadata for a later exact checkpoint, never a New."""
    require_authority(request,receipt,"scoped_followup")
    need(type(previous) is Continuation and previous.slot==request.slot and previous.profile_scope==request.profile_scope
         and previous.ticket==request.ticket and type(previous.epoch) is int and previous.epoch==request.epoch
         and previous.root_id==receipt.root_id and previous.lease_id==receipt.lease_id and previous.checkpoint_sha256!=receipt.checkpoint_sha256
         and hex_sha(previous.artifact_sha256) and receipt.supplement_sha256==previous.artifact_sha256
         and receipt.legacy_kind=="" and receipt.legacy_sha256=="", "stale_or_cross_slot_followup")
    need(type(captured_values) is dict and set(captured_values)==set(PEOPLE), "runtime_resident_identity_changed")
    new_rows=[]
    for actor in PEOPLE:
        value=captured_values[actor]
        need(type(value) is float and math.isfinite(value) and -1 <= value <= 1, "runtime_resident_value_invalid")
        lexeme,bits=exact_float(repr(value))
        new_rows.append({"actor":actor,"decimal":lexeme,"binary64_be":bits})
    world = read_checked(reader,receipt,receipt.checkpoint_name,MAX_WORLD_FILE,receipt.checkpoint_sha256)
    check_envelope(world)
    source = supplement_name(previous.slot,previous.checkpoint_sha256)
    old = read_checked(reader,receipt,source,MAX_SUPPLEMENT,previous.artifact_sha256)
    prior_rows,opaque=payload_decode(old,previous.slot,previous.checkpoint_sha256)
    need(prior_rows==previous.resident_bits and opaque==previous.opaque,"previous_runtime_receipt_changed")
    data=json.loads(old.decode("ascii"))
    data["checkpoint_sha256"]=receipt.checkpoint_sha256
    data["residents"]=new_rows
    content=dumps_exact(data)
    payload_decode(content,request.slot,receipt.checkpoint_sha256)
    return AtomicPlan(request.slot,request.profile_scope,request.ticket,request.epoch,request.operation,
                      receipt.checkpoint_name,receipt.checkpoint_sha256,receipt.root_id,receipt.lease_id,
                      supplement_name(request.slot,receipt.checkpoint_sha256),content,sha(content),source,sha(old))


def confirm_followup_before_atomic_publish(request: Request, receipt: Receipt, plan: AtomicPlan, previous: Continuation,
                                           captured_values: dict[str,float], *, checkpoint_now: Read,
                                           supplement_now: Read, destination_absent_stable: bool,
                                           live_authority: Callable[[Request,str,str],bool]) -> str:
    """Create-only plan reconciliation, performed under the same accepted lease."""
    require_authority(request,receipt,"scoped_followup")
    need(type(plan) is AtomicPlan and type(previous) is Continuation and plan.target_must_be_absent is True
         and plan.preserve_checkpoint_and_source is True and destination_absent_stable is True,
         "stale_or_occupied_publish_plan")
    source = supplement_name(previous.slot,previous.checkpoint_sha256)
    observations={receipt.checkpoint_name:checkpoint_now,source:supplement_now}
    regen=prepare_same_slot_followup(request,receipt,previous,captured_values,Observations(receipt,observations,live_authority))
    need(regen==plan and sha(plan.content)==plan.content_sha256,"publish_plan_content_changed")
    return "EXACT_CREATE_ONLY_PLAN_CALLER_ATOMIC_COMMIT_REQUIRED"
