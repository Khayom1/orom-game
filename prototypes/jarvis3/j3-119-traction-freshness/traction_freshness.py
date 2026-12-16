"""Detached source-only bridge for two immutable beach wheel observation cuts.

It never reads or writes a game, exposes no runtime mount, and cannot issue
native, wet-traction, support, load, or measured handling authority. The second
input is a separately supplied synthetic writer fixture and its expected digest;
a digest is not authentication or a real capture permit.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import sys

STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
STOCK_TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
VEHICLE_BLOB = "96a752486d3a60a50f44a5af59143af98a7de474"
HANDOFF = "3d5560bd35d69cac5e694b1737969a8b5aeeff1b"
HANDOFF_TREE = "7718553d004df73767261a4b99226e227a96c184"
ORDER = ("FL", "FR", "RL", "RR")
SURFACES = ("gravel", "ground", "sand")
ORIGIN = "SYNTHETIC_WRITER_CUT_ONLY"
SNAPSHOT_SCHEMA = "orom.lr119.traction-contact-cut/1"
PAIR_SCHEMA = "orom.lr119.traction-renewal-pair/1"
REPORT_SCHEMA = "orom.lr119.traction-freshness-report/1"
JSON_CAP = 24_576
UINT53 = (1 << 53)-1
UINT32 = (1 << 32)-1
SHA = re.compile(r"[0-9a-f]{64}")
LINEAGE_ID = re.compile(r"-?[1-9][0-9]{0,18}")


class Refusal(ValueError):
    """This data cannot support even the corresponding portable claim."""


def need(test, reason):
    if not test:
        raise Refusal(reason)


def keys(obj, fields, reason):
    need(type(obj) is dict and set(obj) == fields, reason)


def integer(value, low, high, reason):
    need(type(value) is int and low <= value <= high, reason)
    return value


def strict_pairs(entries):
    result = {}
    for k, v in entries:
        need(k not in result, "DUPLICATE_JSON_KEY")
        result[k] = v
    return result


def _non_int(_):
    raise Refusal("RAW_VALUES_MUST_BE_INTEGER_WORDS")


def decode(raw: bytes) -> dict:
    need(type(raw) is bytes and len(raw) <= JSON_CAP, "INPUT_LIMIT")
    try:
        parsed = json.loads(raw.decode("utf-8"), object_pairs_hook=strict_pairs,
                            parse_float=_non_int, parse_constant=_non_int)
    except Refusal:
        raise
    except (UnicodeError, ValueError, RecursionError) as exc:
        raise Refusal("BAD_JSON") from exc
    need(type(parsed) is dict, "TOP_LEVEL_OBJECT")
    return parsed


def canonical(value) -> bytes:
    try:
        data = json.dumps(value, sort_keys=True, ensure_ascii=True,
                          separators=(",", ":"), allow_nan=False).encode("ascii")
    except (TypeError, ValueError, RuntimeError) as exc:
        raise Refusal("CUT_NOT_JSON") from exc
    need(len(data) <= JSON_CAP, "INPUT_LIMIT")
    return data


def sha256_wire(value: dict) -> str:
    return hashlib.sha256(canonical(value)).hexdigest()


def f32_word(value: float) -> int:
    """Encode a binary32 test/writer value; stock contact coordinates stay raw."""
    return struct.unpack(">I", struct.pack(">f", value))[0]


def f32_value(word, low, high, reason):
    integer(word, 0, UINT32, reason)
    v, = struct.unpack(">f", struct.pack(">I", word))
    need(math.isfinite(v) and low <= v <= high, reason)
    return v


@dataclass(frozen=True, slots=True)
class Patch:
    wheel: str
    write_tick: int
    write_generation: int
    point_f32: tuple[int, int, int]
    compression_f32: int
    spin_f32: int
    surface: str

    @classmethod
    def parse(cls, row, wheel, tick, generation):
        keys(row, {"wheel", "write_tick", "write_generation", "contact", "point_f32",
                   "compression_f32", "spin_f32", "surface"}, "PATCH_SCHEMA")
        need(row["wheel"] == wheel, "PATCH_WHEEL_ORDER")
        need(row["contact"] is True, "NO_FRESH_HIT")
        p_tick = integer(row["write_tick"], 0, UINT53, "PATCH_TICK_TYPE")
        p_gen = integer(row["write_generation"], 1, UINT53, "PATCH_GENERATION_TYPE")
        need(p_tick == tick and p_gen == generation, "STALE_PATCH_WRITE")
        raw = row["point_f32"]
        need(type(raw) is list and len(raw) == 3, "POINT_WORD_ARITY")
        for word in raw:
            f32_value(word, -8192., 8192., "POINT_WORD_INVALID")
        compression = row["compression_f32"]
        cl = f32_value(compression, 0., .46, "COMPRESSION_UNRESOLVED")
        need(0. < cl < .46, "COMPRESSION_UNRESOLVED")
        spin = row["spin_f32"]
        f32_value(spin, -1e9, 1e9, "SPIN_WORD_INVALID")
        surface = row["surface"]
        need(type(surface) is str and surface in SURFACES, "UNSUPPORTED_SURFACE")
        return cls(wheel, p_tick, p_gen, tuple(raw), compression, spin, surface)


@dataclass(frozen=True, slots=True)
class Snapshot:
    lineage: tuple[str, ...]
    writer_epoch: int
    tick: int
    generation: int
    patches: tuple[Patch, Patch, Patch, Patch]
    snapshot_sha256: str

    @classmethod
    def parse(cls, row):
        keys(row, {"schema", "stock", "vehicle", "slot", "hz", "lineage", "writer_epoch",
                   "tick", "generation", "vehicle_wetness_f32", "vehicle_rain_f32",
                   "patches"}, "CUT_SCHEMA")
        need(row["schema"] == SNAPSHOT_SCHEMA and row["stock"] == STOCK and
             row["vehicle"] == "beach" and type(row["slot"]) is int and row["slot"] == 0 and
             type(row["hz"]) is int and row["hz"] == 60, "BAD_STOCK_IDENTITY")
        raw = row["lineage"]
        need(type(raw) is list and len(raw) == 11 and
             all(type(i) is str and LINEAGE_ID.fullmatch(i) and -(1 << 63) <= int(i) < (1 << 63)
                 for i in raw) and len(set(raw)) == len(raw), "LINEAGE_IDENTITY")
        epoch = integer(row["writer_epoch"], 1, UINT53, "WRITER_EPOCH")
        tick = integer(row["tick"], 0, UINT53, "TICK_TYPE")
        generation = integer(row["generation"], 1, UINT53, "GENERATION_TYPE")
        wetness = f32_value(row["vehicle_wetness_f32"], 0., 1., "VEHICLE_WETNESS_WORD")
        rain = f32_value(row["vehicle_rain_f32"], 0., 1., "VEHICLE_RAIN_WORD")
        need(wetness == rain == 0., "UNEXPLAINED_BEACH_WEATHER_WRITE")
        patches = row["patches"]
        need(type(patches) is list and len(patches) == 4, "PATCH_COUNT")
        saved = tuple(Patch.parse(p, w, tick, generation) for w, p in zip(ORDER, patches))
        return cls(tuple(raw), epoch, tick, generation, saved, sha256_wire(row))


@dataclass(frozen=True, slots=True)
class Pair:
    prior: Snapshot
    renewed: Snapshot

    @classmethod
    def parse(cls, row):
        keys(row, {"schema", "evidence_origin", "prior", "renewed"}, "PAIR_SCHEMA")
        need(row["schema"] == PAIR_SCHEMA and row["evidence_origin"] == ORIGIN, "SOURCE_ORIGIN")
        a, b = Snapshot.parse(row["prior"]), Snapshot.parse(row["renewed"])
        need(a.lineage == b.lineage, "CONTEXT_IDENTITY_CHANGED")
        need(a.writer_epoch == b.writer_epoch, "WRITER_EPOCH_CHANGED")
        need(b.tick == a.tick+1, "GAP_OR_REUSED_TICK")
        need(b.generation == a.generation+1, "GAP_OR_REUSED_GENERATION")
        return cls(a, b)


def _final(binding, same_surface, reason, **supplement):
    # These fields are always false regardless of data, or of who supplied it.
    return dict(schema=REPORT_SCHEMA, reason=reason, binding_verified=binding,
                uninterrupted_one_surface_source_candidate=same_surface, native_admitted=False,
                wet_attribution=False, contact_support_identity_proved=False,
                tyre_load_or_slip_measured=False, physics_result=False, stock_modified=False,
                status="HOLD_NO_NATIVE_OR_WET_AUTHORITY", **supplement)


def evaluate(observed, source_pair=None, expected_source_pair_sha256=None):
    """Cross-check two observed cuts against a separately pinned synthetic pair.

    No source pair, a caller-derived hash or a re-labelled observation is not a
    dynamically trusted writer token; protection against caller fabrication is
    out of scope. Keep the digest separately from mutable observations. This
    accounts for captured bytes and timing metadata only.
    """
    try:
        # Detach once before validation; point/clock and hash see one cut, even
        # if the caller later mutates its input dict/list.
        actual = Pair.parse(decode(canonical(observed)))
        need(source_pair is not None and expected_source_pair_sha256 is not None,
             "NO_SEPARATE_PINNED_SOURCE_PAIR")
        need(type(expected_source_pair_sha256) is str and SHA.fullmatch(expected_source_pair_sha256),
             "EXPECTED_DIGEST_FORMAT")
        source_wire = canonical(source_pair)
        expected = Pair.parse(decode(source_wire))
        source_digest = hashlib.sha256(source_wire).hexdigest()
        need(source_digest == expected_source_pair_sha256, "PINNED_SOURCE_PAIR_MISMATCH")
        need(actual.prior.lineage == expected.prior.lineage and actual.prior.writer_epoch == expected.prior.writer_epoch,
             "SOURCE_CONTEXT_MISMATCH")
        need(actual.prior.snapshot_sha256 == expected.prior.snapshot_sha256, "PRIOR_CUT_MISMATCH")
        need(actual.renewed.tick == expected.renewed.tick and actual.renewed.generation == expected.renewed.generation,
             "RENEWED_WRITER_CLOCK_MISMATCH")
        need(actual.renewed.snapshot_sha256 == expected.renewed.snapshot_sha256,
             "RENEWED_CUT_MISMATCH")
        old = [p.surface for p in actual.prior.patches]
        new = [p.surface for p in actual.renewed.patches]
        one = len(set(old+new)) == 1
        same_points = all(p.point_f32 == q.point_f32 for p,q in zip(actual.prior.patches, actual.renewed.patches))
        return _final(True, one, ("RENEWED_SINGLE_SURFACE_SOURCE_ONLY" if one else
                                 "RENEWED_BOUNDARY_OR_MIXED_SURFACE_HOLD"),
                      source_pair_sha256=source_digest, prior_cut_sha256=actual.prior.snapshot_sha256,
                      renewed_cut_sha256=actual.renewed.snapshot_sha256,
                      observed_tick_span=[actual.prior.tick, actual.renewed.tick],
                      confirmed_generation_span=[actual.prior.generation, actual.renewed.generation],
                      labels_prior=old, labels_renewed=new, equal_point_words=same_points)
    except Refusal as exc:
        return _final(False, False, str(exc))


def read(path):
    if path == "-":
        return decode(sys.stdin.buffer.read(JSON_CAP+1))
    with Path(path).open("rb") as handle:
        return decode(handle.read(JSON_CAP+1))


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("observed")
    cli.add_argument("--source-pair")
    cli.add_argument("--expected-source-pair-sha256")
    ns = cli.parse_args(argv)
    result = None
    try:
        need(ns.source_pair != "-" or ns.observed != "-", "USE_STDIN_ONLY_ONCE")
        actual = read(ns.observed)
        synthetic_reference = read(ns.source_pair) if ns.source_pair is not None else None
        result = evaluate(actual, synthetic_reference, ns.expected_source_pair_sha256)
    except Refusal as exc:
        result = _final(False, False, str(exc))
    except OSError:
        result = _final(False, False, "INPUT_IO")
    print(json.dumps(result, ensure_ascii=True, sort_keys=True, indent=2))
    return 0 if result["binding_verified"] else 2


if __name__ == "__main__":
    raise SystemExit(main())
