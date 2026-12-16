"""Standalone LR-122 storage/migration-readiness envelope for synthetic condition fixtures.

No stock save codec, write destination, driving permission or device admission.
Operations return detached candidates for later policy/authority review.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import hmac
import json
import os
import stat
import re
import sys
import threading
from types import ModuleType

PRODUCER = {
    "commit": "d1b37f195c881225d904aa9166df660dc6d450f8",
    "tree": "51521288b4208d92c6c4124bcd86d3702448d257",
    "git_blob": "df3f29b0b07bd6a084b621e4492b46a54d2b66fe",
    "sha256": "d719f5c9ee4d157c95a79b63a20bf4a035caba2938f8f27846391e66069303d1",
    "path": "prototypes/jarvis3/j3-119-vehicle-condition/vehicle_condition.py",
}
FIXTURE_SCHEMA = "orom.synthetic-condition-fixture/0"
STORE_SCHEMA = "orom.synthetic-condition-envelope/1"
BATCH_SCHEMA = "orom.synthetic-condition-transaction/1"
ORIGIN = "SYNTHETIC_LOCAL_FIXTURE_ONLY"
MAX_BYTES = 262_144
MAX_RECORDS = 48
MAX_REV = (1 << 31)-1
MAX_EXACT_INT = (1 << 53)-1
PIN = re.compile(r"[0-9a-f]{64}")
LOCAL_ID = re.compile(r"fixture:[A-Za-z0-9][A-Za-z0-9_.:-]{0,55}")
SAFE_EXT = re.compile(r"[A-Za-z0-9_.:-]{1,48}")
WORDS = re.compile(r"[^a-z0-9]+")
CAMEL = re.compile(r"([a-z0-9])([A-Z])")
RECORD_FIELDS = frozenset("""
schema_version vehicle_id profile components odometer_m fuel_ml tank_ml
last_sample_id wear_remainder fuel_remainder
""".split())
RESTRICTED = frozenset({
    "rights", "right", "licence", "license", "permission", "permissions", "authorized", "authority",
    "driver", "driving", "role", "owner", "ownership", "eligibility", "device", "a35", "handset",
    "stock", "runtime", "native", "real", "user", "save", "approval", "classgrant",
})
CODEC_LOCK = threading.RLock()


class Hold(ValueError):
    """A boundary refusal, not an interpretation of game/player records."""


def need(ok, code):
    if not ok:
        raise Hold(code)


def revision(v, code):
    need(type(v) is int and 0 <= v <= MAX_REV, code)
    return v


def same(actual, expected, code):
    need(type(expected) is str and PIN.fullmatch(expected) is not None, "INVALID_DIGEST_PIN")
    need(hmac.compare_digest(actual, expected), code)


def local_id(name, code):
    need(type(name) is str and LOCAL_ID.fullmatch(name) is not None, code)
    return name


def native_header(raw):
    s = raw.lstrip(b" \t\r\n").removeprefix(b"\xef\xbb\xbf").lstrip(b" \t\r\n")
    return s[:64].lstrip(b'"').startswith(b"OROMWORLD")


def _pairs(items):
    out = {}
    for k,v in items:
        need(k not in out, "DUPLICATE_KEY")
        out[k] = v
    return out


def _parse_int(s):
    need(len(s) <= 17, "INTEGER_LIMIT")
    v = int(s)
    need(abs(v) <= MAX_EXACT_INT, "INTEGER_LIMIT")
    return v


def _nonportable(_):
    raise Hold("FLOAT_OR_NONFINITE_NOT_ALLOWED")


def _screen(v, depth=0):
    need(depth <= 12, "NESTING_LIMIT")
    if type(v) is list:
        need(len(v) <= 128, "ARRAY_LIMIT")
        for x in v:
            _screen(x,depth+1)
    elif type(v) is dict:
        need(len(v) <= 128, "OBJECT_LIMIT")
        for k,x in v.items():
            need(type(k) is str and 0 < len(k) <= 128, "OBJECT_KEY_LIMIT")
            if k.casefold() in {"magic","schema","format","version"} and type(x) is str and x.startswith("OROMWORLD"):
                raise Hold("REAL_OROMWORLD_FORMAT_UNSUPPORTED")
            # No authority/device claims are part of this neutral data contract.
            if RESTRICTED.intersection(WORDS.split(CAMEL.sub(r"\1_\2", k).casefold())):
                raise Hold("RIGHTS_DEVICE_OR_ACTUAL_SAVE_FIELD_UNSUPPORTED")
            _screen(x,depth+1)
    elif type(v) is str:
        try:
            need(len(v.encode("utf-8")) <= 4096, "STRING_LIMIT")
        except UnicodeEncodeError as exc:
            raise Hold("BAD_UTF8") from exc
    else:
        need(v is None or type(v) is bool or type(v) is int and abs(v) <= MAX_EXACT_INT, "VALUE_NOT_PORTABLE")


def decode(raw):
    need(type(raw) is bytes, "RAW_BYTES_REQUIRED")
    need(not native_header(raw), "REAL_OROMWORLD_FORMAT_UNSUPPORTED")
    need(len(raw) <= MAX_BYTES, "INPUT_LIMIT")
    try:
        value = json.loads(raw.decode("utf-8"),object_pairs_hook=_pairs,parse_int=_parse_int,
                           parse_float=_nonportable,parse_constant=_nonportable)
    except Hold:
        raise
    except (UnicodeError,ValueError,RecursionError) as exc:
        raise Hold("BAD_JSON") from exc
    need(type(value) is dict, "OBJECT_REQUIRED")
    _screen(value)
    return value


def wire(obj):
    try:
        data=json.dumps(obj,sort_keys=True,separators=(",",":"),ensure_ascii=False,allow_nan=False).encode("utf-8")
    except (TypeError,UnicodeError,ValueError,RuntimeError) as exc:
        raise Hold("BAD_PORTABLE_OBJECT") from exc
    need(len(data)<=MAX_BYTES, "OUTPUT_LIMIT")
    return data


def detached(obj):
    return decode(wire(obj))


def digest(obj):
    return hashlib.sha256(wire(obj)).hexdigest()


def schema(obj, tag, required):
    need(obj.get("schema")==tag, "UNKNOWN_SCHEMA")
    need(set(obj)==required, "PARTIAL_OR_EXTRA_STRUCTURAL_FIELDS")
    need(obj["origin"]==ORIGIN, "NOT_SYNTHETIC_ORIGIN")


def load_codec(raw):
    """Compile only the exact published condition module, no mutable-path imports."""
    need(type(raw) is bytes and len(raw)<=131_072,"PRODUCER_SIZE_OR_TYPE")
    same(hashlib.sha256(raw).hexdigest(),PRODUCER["sha256"],"UNPINNED_CONDITION_PRODUCER")
    oid=hashlib.sha1(b"blob "+str(len(raw)).encode("ascii")+b"\x00"+raw).hexdigest()
    need(oid==PRODUCER["git_blob"],"PRODUCER_GIT_BLOB_MISMATCH")
    name="_orom_lr122_pinned_condition"
    with CODEC_LOCK:
        need(name not in sys.modules,"PRODUCER_NAMESPACE_CONFLICT")
        mp=ModuleType(name)
        sys.modules[name]=mp
        try:
            exec(compile(raw,PRODUCER["path"],"exec",dont_inherit=True),mp.__dict__)
        finally:
            del sys.modules[name]
    return _PinnedCodec(mp)


@dataclass(frozen=True)
class _PinnedCodec:
    module: ModuleType

    def record(self, row):
        need(type(row) is dict,"INVALID_CONDITION_RECORD")
        need("schema_version" in row,"PARTIAL_CONDITION_RECORD_NO_DEFAULTS")
        v=row["schema_version"]
        need(type(v) is int and v==1,"UNKNOWN_CONDITION_SCHEMA")
        need(RECORD_FIELDS<=set(row),"PARTIAL_CONDITION_RECORD_NO_DEFAULTS")
        need(set(row)<=RECORD_FIELDS|{"extensions"},"UNKNOWN_CONDITION_RECORD_FIELDS")
        if "extensions" in row:
            suffix=row["extensions"]
            need(type(suffix) is dict and set(suffix)<={"labels","comment"} and bool(suffix),
                 "UNKNOWN_CONDITION_EXTENSION_SHAPE")
            if "comment" in suffix:
                need(type(suffix["comment"]) is str and 1<=len(suffix["comment"])<=128,
                     "UNKNOWN_CONDITION_EXTENSION_SHAPE")
            if "labels" in suffix:
                labels=suffix["labels"]
                need(type(labels) is list and len(labels)<=12 and
                     all(type(x) is str and SAFE_EXT.fullmatch(x) is not None for x in labels),
                     "UNKNOWN_CONDITION_EXTENSION_SHAPE")
        local_id(row.get("vehicle_id"),"NON_SYNTHETIC_VEHICLE_ID")
        try:
            tested=self.module.validate_state(row)
        except self.module.ConditionError as exc:
            raise Hold("INVALID_PINNED_CONDITION_PAYLOAD") from exc
        # No implicit initialization, upgrade, coercion or reordered list.
        need(wire(tested)==wire(row),"CONDITION_REQUIRES_SILENT_REWRITE")
        return tested


def id_order(src, codec):
    items, order=src["records"],src["vehicle_order"]
    need(type(items) is list and type(order) is list and 1<=len(items)==len(order)<=MAX_RECORDS,
         "PARTIAL_OR_OVERSIZED_RECORDS")
    order=[local_id(r,"NON_SYNTHETIC_VEHICLE_ID") for r in order]
    need(len(order)==len(set(order)),"DUPLICATE_VEHICLE_ID")
    rows=[codec.record(r) for r in items]
    need([r["vehicle_id"] for r in rows]==order,"VEHICLE_ORDER_OR_ID_MISMATCH")
    return rows


def seal(payload):
    return {"payload":payload,"payload_sha256":digest(payload)}


def migrate_fixture(fixture, codec, *, expected_fixture_revision, expected_fixture_sha256):
    f=detached(fixture)
    schema(f,FIXTURE_SCHEMA,{"schema","origin","dataset_id","fixture_revision","vehicle_order","records"})
    fixture_rev=revision(f["fixture_revision"],"INVALID_FIXTURE_REVISION")
    need(revision(expected_fixture_revision,"INVALID_EXPECTED_FIXTURE_REVISION")==fixture_rev,
         "STALE_OR_WRONG_FIXTURE_REVISION")
    actual_digest=digest(f)
    same(actual_digest,expected_fixture_sha256,"FIXTURE_INDEPENDENT_PIN_CONFLICT")
    rows=id_order(f,codec)
    store=dict(schema=STORE_SCHEMA,origin=ORIGIN,dataset_id=local_id(f["dataset_id"],"NON_SYNTHETIC_DATASET_ID"),
               storage_revision=0,parent_payload_sha256=None,producer=dict(PRODUCER),
               source_fixture_revision=fixture_rev,source_fixture_sha256=actual_digest,
               vehicle_order=list(f["vehicle_order"]),records=rows)
    result=seal(store)
    # Bound the envelope, not just the payload.
    wire(result)
    return result


def open_envelope(envelope, codec, *, expected_payload_sha256=None, expected_storage_revision=None):
    env=detached(envelope)
    need(set(env)=={"payload","payload_sha256"} and type(env["payload"]) is dict,"PARTIAL_OR_UNKNOWN_ENVELOPE")
    obj=env["payload"]
    schema(obj,STORE_SCHEMA,{"schema","origin","dataset_id","storage_revision","parent_payload_sha256",
                             "producer","source_fixture_revision","source_fixture_sha256","vehicle_order","records"})
    actual=digest(obj)
    same(actual,env["payload_sha256"],"CORRUPT_PAYLOAD_CHECKSUM")
    valid_rev=revision(obj["storage_revision"],"INVALID_STORAGE_REVISION")
    if expected_storage_revision is not None:
        need(valid_rev==revision(expected_storage_revision,"INVALID_EXPECTED_STORAGE_REVISION"),
             "STALE_OR_WRONG_ENVELOPE_REVISION")
    if expected_payload_sha256 is not None:
        same(actual,expected_payload_sha256,"STALE_OR_CONFLICTING_PAYLOAD_PIN")
    need(obj["producer"]==PRODUCER,"UNKNOWN_PRODUCER_VERSION")
    revision(obj["source_fixture_revision"],"INVALID_ORIGIN_FIXTURE_REVISION")
    verify_sha(obj["source_fixture_sha256"])
    local_id(obj["dataset_id"],"NON_SYNTHETIC_DATASET_ID")
    if not valid_rev:
        need(obj["parent_payload_sha256"] is None,"INVALID_GENESIS_PARENT")
    else:
        verify_sha(obj["parent_payload_sha256"])
        need(obj["parent_payload_sha256"]!=actual,"LOOPING_PARENT")
    id_order(obj,codec)
    return env


def verify_sha(value):
    need(type(value) is str and PIN.fullmatch(value) is not None,"INVALID_DIGEST_PIN")


def apply_batch(envelope, transaction, codec):
    b=detached(transaction)
    schema(b,BATCH_SCHEMA,{"schema","origin","dataset_id","expected_storage_revision","expected_payload_sha256",
                          "edit_order","edits"})
    revision(b["expected_storage_revision"],"INVALID_EXPECTED_STORAGE_REVISION")
    verify_sha(b["expected_payload_sha256"])
    a=open_envelope(envelope,codec,expected_payload_sha256=b["expected_payload_sha256"],
                    expected_storage_revision=b["expected_storage_revision"])
    src=a["payload"]
    need(src["dataset_id"]==local_id(b["dataset_id"],"NON_SYNTHETIC_DATASET_ID"),"DATASET_CONFLICT")
    need(src["storage_revision"]<MAX_REV,"REVISION_OVERFLOW")
    edit_order,edits=b["edit_order"],b["edits"]
    need(type(edit_order) is list and type(edits) is list and 1<=len(edit_order)==len(edits)<=len(src["records"]),
         "PARTIAL_OR_OVERSIZED_TRANSACTION")
    expected_ids=[local_id(v,"NON_SYNTHETIC_VEHICLE_ID") for v in edit_order]
    need(len(expected_ids)==len(set(expected_ids)),"DUPLICATE_TRANSACTION_ID")
    need([key for key in src["vehicle_order"] if key in expected_ids]==expected_ids,
         "TRANSACTION_ORDER_OR_ID_CONFLICT")
    old_rows={r["vehicle_id"]:r for r in src["records"]}
    staged={}
    for id_, e in zip(expected_ids,edits):
        need(type(e) is dict and set(e)=={"vehicle_id","expected_record_sha256","replacement"},
             "PARTIAL_OR_EXTRA_EDIT_FIELDS")
        need(e["vehicle_id"]==id_,"EDIT_ORDER_OR_ID_CONFLICT")
        old=old_rows[id_]
        same(digest(old),e["expected_record_sha256"],"STALE_OR_CONFLICTING_RECORD_PIN")
        new=codec.record(e["replacement"])
        need(new["vehicle_id"]==id_,"REPLACEMENT_ID_CONFLICT")
        need(new["profile"]==old["profile"] and new["tank_ml"]==old["tank_ml"],"VEHICLE_LAYOUT_CONFLICT")
        need(new["odometer_m"]>=old["odometer_m"] and new["last_sample_id"]>=old["last_sample_id"] and
             (new["odometer_m"]==old["odometer_m"] or new["last_sample_id"]>old["last_sample_id"]),
             "CONDITION_CURSOR_REGRESSION_OR_CONFLICT")
        need(wire(new)!=wire(old),"NO_OP_EDIT")
        staged[id_]=new
    new_payload={**src,"parent_payload_sha256":a["payload_sha256"],"storage_revision":src["storage_revision"]+1,
                 "records":[staged.get(r["vehicle_id"],r) for r in src["records"]]}
    return open_envelope(seal(new_payload),codec)


NATIVE_PROBE_BYTES = len(b"OROMWORLD2")
PREFIX_LIMIT = 128
BOM = b"\xef\xbb\xbf"
ASCII_SPACE = b" \t\r\n"


def _probe_pending(prefix):
    first=prefix.lstrip(ASCII_SPACE)
    if first.startswith(BOM):
        first=first[len(BOM):].lstrip(ASCII_SPACE)
    elif first and BOM.startswith(first):
        return True
    first=first.removeprefix(b'"')
    # The generic OROMWORLD marker suffices to reject any numbered revision.
    need(not first.startswith(b"OROMWORLD"),"REAL_OROMWORLD_FORMAT_UNSUPPORTED")
    return b"OROMWORLD".startswith(first)


def _bounded_reader(raw, cap):
    """Raw regular-file read: a native marker never consumes its binary body."""
    prefix=raw.read(NATIVE_PROBE_BYTES)
    while _probe_pending(prefix):
        need(len(prefix)<PREFIX_LIMIT,"AMBIGUOUS_LEADING_PREFIX")
        more=raw.read(1)
        if not more:
            return prefix
        prefix+=more
    result=prefix+raw.read(cap+1-len(prefix))
    need(len(result)<=cap,"INPUT_LIMIT")
    return result


def load(path, cap=MAX_BYTES):
    need(path!="-","READ_ONLY_REGULAR_FILE_REQUIRED")
    flags=os.O_RDONLY|getattr(os,"O_NOFOLLOW",0)|getattr(os,"O_NONBLOCK",0)|getattr(os,"O_BINARY",0)
    with os.fdopen(os.open(path,flags),"rb",buffering=0) as raw:
        need(stat.S_ISREG(os.fstat(raw.fileno()).st_mode),"READ_ONLY_REGULAR_FILE_REQUIRED")
        return _bounded_reader(raw,cap)

def main(argv=None):
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--condition-module",required=True,help="exact read-only LR-119 module bytes")
    sub=cli.add_subparsers(dest="op",required=True)
    p=sub.add_parser("migrate-synthetic")
    p.add_argument("fixture")
    p.add_argument("--expected-revision",required=True,type=int)
    p.add_argument("--expected-sha256",required=True)
    p=sub.add_parser("verify-synthetic")
    p.add_argument("envelope")
    p.add_argument("--expected-sha256",required=True)
    p.add_argument("--expected-revision",required=True,type=int)
    p=sub.add_parser("apply-synthetic")
    p.add_argument("envelope")
    p.add_argument("transaction")
    a=cli.parse_args(argv)
    try:
        codec=load_codec(load(a.condition_module,cap=131_072))
        if a.op=="migrate-synthetic":
            out=migrate_fixture(decode(load(a.fixture)),codec,
                                expected_fixture_revision=a.expected_revision,expected_fixture_sha256=a.expected_sha256)
        elif a.op=="verify-synthetic":
            out=open_envelope(decode(load(a.envelope)),codec,
                              expected_payload_sha256=a.expected_sha256,expected_storage_revision=a.expected_revision)
        else:
            out=apply_batch(decode(load(a.envelope)),decode(load(a.transaction)),codec)
        sys.stdout.buffer.write(wire(out)+b"\n")
        return 0
    except (Hold,OSError) as exc:
        code=str(exc) if isinstance(exc,Hold) else "READ_ONLY_INPUT_UNAVAILABLE"
        print(json.dumps({"status":"HOLD_NO_WRITE_NO_RIGHTS","reason":code}),file=sys.stderr)
        return 2


if __name__=="__main__":
    raise SystemExit(main())
