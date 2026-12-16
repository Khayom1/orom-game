#!/usr/bin/env python3
"""Compare two actual, source-bound captures of the same native world route."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess

FIXTURE = "qa/world_route_native_test.gd"
SCHEMA = "orom-native-world-route-v1"
ENGINE_BUILD = "7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3"
MEMORY_COUNTERS = ("engine_static_bytes", "nodes", "resources", "active_3d_physics",
                   "resident_cells", "physics_cells", "estimated_stream_arrays")


def require(condition, text):
    if not condition:
        raise ValueError(text)


def unique(rows):
    obj = dict(rows)
    require(len(obj) == len(rows), "Duplicate report key")
    return obj


def nonfinite(text):
    raise ValueError("Nonfinite JSON value: " + text)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def load(path):
    require(path.is_file() and path.stat().st_size <= 512 * 1024, "Missing/oversized native route report")
    data = path.read_bytes()
    return json.loads(data, object_pairs_hook=unique, parse_constant=nonfinite), sha(data)


def commit_sources(repo, commit, row, fixture):
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "An exact source commit is required")
    sources = row["source_before"]
    require(sources and sources == row["source_after"], "Source changed inside the native observer")
    require(FIXTURE in sources and sha(fixture.read_bytes()) == sources[FIXTURE], "Route fixture differs")
    for name, expected in sources.items():
        require(re.fullmatch(r"[A-Za-z0-9_./-]+", name) and not name.startswith("/")
                and ".." not in name.split("/") and re.fullmatch(r"[0-9a-f]{64}", expected),
                "Invalid native source/path receipt")
        if name == FIXTURE:
            continue  # The identical fixture may be an explicit QA-only overlay.
        data = subprocess.check_output(["git", "-C", str(repo), "show", f"{commit}:{name}"], timeout=10)
        require(sha(data) == expected, "Native source differs from the named commit: " + name)


def percentile(samples, rank):
    return samples[math.ceil(len(samples) * rank) - 1]


def valid(row):
    require(row["schema"] == SCHEMA and row["passed"] is True and row["engine"]["hash"] == ENGINE_BUILD,
            "Native route did not pass or wrong engine")
    require(row["platform"] == "Linux" and row["display"] == "headless",
            "This comparator is only for matched headless execution; no FPS acceptance")
    require(len(row["checks"]) >= 10 and all(c["passed"] is True for c in row["checks"]),
            "Native route checks missing or failed")
    path = row["movement"]
    require(path["stayed_dry"] is True and path["distance_metres"] >= 41.0 and path["max_step_metres"] < .25
            and len(path["cells_seen"]) >= 2 and len(path["waypoints"]) == 2
            and path["floor_ticks"] / max(path["ticks"], 1) >= .96
            and path["contact_checks"] >= 10 and path["contact_hits"] / path["contact_checks"] >= .9,
            "Actual route and physics witness incomplete")
    loop = row["process_frame_loop"]
    raw = loop["raw_interval_ms"]
    require(loop["overflow"] is False and 90 <= len(raw) == loop["frame_samples"] <= 4096
            and all(type(frame) in (float, int) and math.isfinite(frame) and frame > 0 for frame in raw),
            "Invalid/truncated native process intervals")
    sorted_raw = sorted(raw)
    for label, rank in (("p50_ms", .5), ("p95_ms", .95), ("p99_ms", .99)):
        require(math.isclose(loop[label], percentile(sorted_raw, rank), abs_tol=1e-6), "Native raw quantile mismatch")
    require(loop["over_100_ms"] == sum(frame > 100 for frame in raw), "Native stall counters mismatch")
    require(abs(sum(raw) - row["motion_wall_ms"]) <= 700,
            "Raw intervals disagree with observed motion duration")
    samples = row["samples"]
    require(len(samples) >= 8 and samples[0]["phase"] == "ordinary_main_enter" and samples[-1]["phase"] == "walk_end",
            "Missing startup or route resource samples")
    peak = {field: max(s[field] for s in samples) for field in MEMORY_COUNTERS}
    require(peak == row["engine_and_stream_memory_peaks"] and peak["engine_static_bytes"] > 0,
            "Memory/resource high-water values are not linked to sampled counters")
    require(0 < row["main_enter_ms"] <= row["coast_ready_wall_ms"] < row["wall_ms"]
            and 0 < row["village_relocation_ready_ms"] <= 30000,
            "Invalid native startup timing")
    return peak


def pair(before, after):
    left, right = valid(before), valid(after)
    identity = ("engine", "platform", "architecture", "display", "render_method_configured",
                "audio_driver", "route_id", "settings")
    require(all(before[field] == after[field] for field in identity), "Route/runtime/graphics settings do not match")
    for field in ("start_xz", "target_xz", "end_xz"):
        a, b = before["movement"][field], after["movement"][field]
        require(len(a) == len(b) == 2 and math.dist(a, b) <= .35, "Route coordinates do not match")
    require(abs(before["movement"]["distance_metres"] - after["movement"]["distance_metres"]) <= .65,
            "Travel distance did not match")
    require(before["source_before"][FIXTURE] == after["source_before"][FIXTURE], "Native route fixture changed")
    keys = ("main_enter_ms", "coast_ready_wall_ms", "village_relocation_ready_ms", "motion_wall_ms")
    timings = {k: {"before": before[k], "after": after[k], "delta": after[k] - before[k]} for k in keys}
    counters = {k: {"before": left[k], "after": right[k], "delta": right[k] - left[k]} for k in MEMORY_COUNTERS}
    loops = {}
    for field in ("frame_samples", "p50_ms", "p95_ms", "p99_ms", "over_100_ms"):
        a, b = before["process_frame_loop"][field], after["process_frame_loop"][field]
        loops[field] = {"before": a, "after": b, "delta": b - a}
    return {"scope": "Matched actual host headless process intervals and memory counters for one walk. No GPU, Android/A35 or device FPS proof.",
            "route_id": before["route_id"], "timings_ms": timings,
            "process_frame_loop": loops, "engine_and_stream_peaks": counters}


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    for name in ("before", "after", "repo", "fixture"):
        parser.add_argument("--" + name, required=True, type=Path)
    for name in ("before-commit", "after-commit"):
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--max-p95-regression-ms", type=float)
    parser.add_argument("--max-engine-peak-growth-bytes", type=int)
    args = parser.parse_args()
    before, h1 = load(args.before)
    after, h2 = load(args.after)
    commit_sources(args.repo, args.before_commit, before, args.fixture)
    commit_sources(args.repo, args.after_commit, after, args.fixture)
    result = pair(before, after)
    if args.max_p95_regression_ms is not None:
        require(math.isfinite(args.max_p95_regression_ms) and args.max_p95_regression_ms >= 0, "Nonnegative, explicit lab budget required")
        require(result["process_frame_loop"]["p95_ms"]["delta"] <= args.max_p95_regression_ms,
                "Native p95 exceeded the supplied same-host regression budget")
    if args.max_engine_peak_growth_bytes is not None:
        require(args.max_engine_peak_growth_bytes >= 0, "Nonnegative, explicit lab budget required")
        require(result["engine_and_stream_peaks"]["engine_static_bytes"]["delta"] <= args.max_engine_peak_growth_bytes,
                "Engine memory exceeded the supplied same-host growth budget")
    print(json.dumps({**result, "before_commit": args.before_commit, "after_commit": args.after_commit,
                      "reports_sha256": [h1, h2], "lab_budgets": {"native_p95_delta_ms": args.max_p95_regression_ms,
                                                                "engine_peak_growth_bytes": args.max_engine_peak_growth_bytes}},
                     indent=2))


if __name__ == "__main__":
    main()
