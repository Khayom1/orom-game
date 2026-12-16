#!/usr/bin/env python3
"""Compare source-bound native decor cadence receipts, not APK/device results."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re

SCHEMA = "orom-rural-decor-cadence-v1"
BASE_REGION_KEYS = {
    "coast": {(2, 0), (2, 1)},
    "bogiston": {(x, z) for x in range(-6, -2) for z in range(10, 14)},
}
ALLOWED_SOURCE_DIFF = {"game/rural_world.gd", "game/rural_decor_plan.gd", "game/rural_decor_worker.gd"}


def need(value, message):
    if not value:
        raise ValueError(message)


def read_report(path):
    data = path.read_bytes()
    need(len(data) <= 1024 * 1024, "Oversized native decor report")
    value = json.loads(data)
    return value, hashlib.sha256(data).hexdigest()


def validate(report, *, accept_failure=False):
    need(report["schema"] == SCHEMA and report["display"] == "headless", "Expected separate native headless fixture")
    need(report["engine"]["hash"] == "7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3", "Wrong Godot version")
    need(report["source_before"] == report["source_after"], "Source changed during native observation")
    sources = report["source_before"]
    need(all(re.fullmatch(r"[0-9a-f]{64}", hash_) for hash_ in sources.values()), "Incomplete source receipts")
    need([row["label"] for row in report["cases"]] == ["coast", "bogiston"], "Wrong canonical decor regions")
    coast, village = report["cases"]
    need(coast["ready"] is True and coast["requested_hz"] == 0 and village["requested_hz"] == report["requested_hz"],
         "Wrong reference/coast or village cadence")
    need(report["requested_hz"] in (0, 2, 5), "Unsupported nominal cadence")
    for case in (coast, village):
        need(case["slots_protected"] is True and 0 < case["wall_ms"] <= 91000, "Invalid or overflowing native observation")
        if case["requested_hz"] != 0:
            intervals = sorted(case["poll_intervals_ms"])
            need(len(intervals) >= 4 and len(intervals) + 1 == case["poll_count"]
                 and all(type(x) is int and 0 < x <= 90_000 for x in intervals), "Native cadence intervals are incomplete")
            median = intervals[len(intervals) // 2]
            cap = case["requested_hz"]
            need(case["actual_callback_p50_ms"] == median and math.floor(850 / cap) <= median <= math.ceil(1350 / cap),
                 "Actual callbacks do not match the requested cadence")
        cells = case["cells"]
        seen = {}
        for cell in cells:
            key = tuple(cell["key"])
            need(key not in seen and cell["native_ray_ok"] is True and re.fullmatch(r"[0-9a-f]{64}", cell["native_sha256"]),
                 "Duplicate decor cell or failed native collision/hash witness")
            seen[key] = cell
        required = BASE_REGION_KEYS[case["label"]]
        need(set(seen) <= required, "Unexpected/changed canonical decor cells")
        if case["ready"]:
            need(set(seen) == required and case["wall_ms"] <= 90000,
                 "Readiness must include all canonical cells within the fixed window")
    need(village["site_ids"] == ["bogiston"], "The original village must still load")
    checks = report["checks"]
    need(len(checks) >= 12 and all(type(row["passed"]) is bool for row in checks), "Truncated native regression checks")
    if not accept_failure or village["ready"]:
        need(report["passed"] is True and all(row["passed"] for row in checks),
             "Candidate native fixture did not pass")
    else:
        failed = [row["test"] for row in checks if not row["passed"]]
        need(report["passed"] is False
             and failed == ["bogiston exact retained cells and settlement achieve1500ms stability inside90s"],
             "Baseline failure is not isolated to the original timing deadline")
    return dict(coast=coast, bogiston=village, sources=sources)


def compare(reference, candidate, baseline_pressure=None):
    ref = validate(reference)
    cand = validate(candidate)
    need(reference["requested_hz"] == 0, "Need a complete uncapped reference for exact geometry")
    diffs = {name for name in ref["sources"].keys() | cand["sources"].keys()
             if ref["sources"].get(name) != cand["sources"].get(name)}
    need(diffs and diffs <= ALLOWED_SOURCE_DIFF and "game/rural_world.gd" in diffs,
         "Only the scoped production decor code may differ")
    if baseline_pressure is not None:
        before = validate(baseline_pressure, accept_failure=True)
        need(before["sources"] == ref["sources"] and baseline_pressure["requested_hz"] == candidate["requested_hz"] != 0,
             "Before/after pressure reports are not matched")
    else:
        before = ref
        need(candidate["requested_hz"] == 0, "A comparison under pressure needs a matched baseline pressure report")
    for region in ("coast", "bogiston"):
        expected = {tuple(c["key"]): c for c in ref[region]["cells"]}
        for c in [*before[region]["cells"], *cand[region]["cells"]]:
            cell = expected[tuple(c["key"])]
            need(c["native_sha256"] == cell["native_sha256"] and c["colliders"] == cell["colliders"]
                 and c["stock_fingerprint"] == cell["stock_fingerprint"],
                 "Canonical decor transform/collision output differs at " + repr(c["key"]))
    return {"scope": "Matched native decor scheduling, not assembled GPU rendering, Android installation or Galaxy A35 FPS",
            "changed_production_files": sorted(diffs), "requested_hz": candidate["requested_hz"],
            "canonical_village_cells": len(cand["bogiston"]["cells"]),
            "before_village_ready": before["bogiston"]["ready"], "after_village_ready": True,
            "before_ms": before["bogiston"]["wall_ms"], "after_ms": cand["bogiston"]["wall_ms"],
            "before_callback_p50_ms": before["bogiston"]["actual_callback_p50_ms"],
            "after_callback_p50_ms": cand["bogiston"]["actual_callback_p50_ms"]}


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--uncapped-reference", required=True, type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--baseline-pressure", type=Path)
    args = parser.parse_args()
    reference, sha1 = read_report(args.uncapped_reference)
    candidate, sha2 = read_report(args.candidate)
    baseline, sha3 = read_report(args.baseline_pressure) if args.baseline_pressure else (None, None)
    result = compare(reference, candidate, baseline)
    print(json.dumps({**result, "reference_sha256": sha1, "candidate_sha256": sha2, "pressure_baseline_sha256": sha3}, indent=2))


if __name__ == "__main__":
    main()
