#!/usr/bin/env python3
"""Summarize retained ABBA intervals without discarding slow samples.

This is a report reader, not a performance acceptance gate. A clean capture
does not establish faster rendering, active gameplay performance or phone FPS.
"""
import argparse
import hashlib
import json
from pathlib import Path
from statistics import median


def distribution(values):
    ordered = sorted(values)
    return {
        "count": len(ordered),
        "p50_ms": median(ordered),
        "p95_ms": ordered[min(int(len(ordered) * .95), len(ordered) - 1)],
        "p99_ms": ordered[min(int(len(ordered) * .99), len(ordered) - 1)],
        "minimum_ms": ordered[0],
        "maximum_ms": ordered[-1],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    report = json.loads(args.report.read_text())
    if not report["passed"]:
        raise SystemExit("Capture report failed; it cannot be summarized as validated input")
    proof_path = args.report.with_name(args.report.stem + "-proof.json")
    proof = json.loads(proof_path.read_text())
    if not proof["passed"]:
        raise SystemExit("Wrapper proof failed; do not promote incomplete data")
    result = {
        "report": args.report.name,
        "report_sha256": hashlib.sha256(args.report.read_bytes()).hexdigest(),
        "baseline_commit": report["baseline_commit"],
        "source_hashes": report["source_hashes"],
        "engine": report["engine"],
        "adapter": report["adapter"],
        "renderer": report["renderer"],
        "resolution": report["resolution"],
        "scale": report["scale"],
        "fps_cap": report["fps_cap"],
        "vsync": report["vsync"],
        "percentiles": "p50 is median; p95/p99 are zero-based floor(.95*N)/floor(.99*N), capped at N-1. All intervals retained; no outlier removal.",
        "scope": report["scope"],
        "physical_device_acceptance": False,
        "wrapper_proof_sha256": hashlib.sha256(proof_path.read_bytes()).hexdigest(),
        "coordination_slot": proof.get("coordination_slot"),
        "launch_utc": proof.get("launch_utc"), "end_utc": proof.get("end_utc"),
        "host_exclusivity_verified": proof.get("host_exclusivity_verified", False),
        "host_scope": proof.get("host_scope", "External host load/overlap was not excluded."),
        "child_resources": proof.get("child_resources"),
        "views": [],
    }
    labels = list(dict.fromkeys(row["view"] for row in report["measurements"]))
    for label in labels:
        rows = [row for row in report["measurements"] if row["view"] == label]
        assert [row["pass"] for row in rows] == [0, 1, 2, 3], label
        assert [row["candidate"] for row in rows] == [False, True, True, False], label
        assert all(len(row["raw_frame_intervals_ms"]) == 60 for row in rows), label
        calls = {value for row in rows for value in row["raw_draw_calls"]}
        primitives = {value for row in rows for value in row["raw_primitives"]}
        assert len(calls) == len(primitives) == 1, (label, calls, primitives)
        settled = all(not row["stream"]["worker_active"]
                      and not row["stream"]["finalizing"]
                      and row["stream"]["queued_cells"] == 0
                      and row["stream"]["queued_unloads"] == 0 for row in rows)
        assert settled, label
        fog_states = {row.get("fog_enabled") for row in rows}
        fog_densities = {row.get("fog_density") for row in rows}
        assert len(fog_states) == len(fog_densities) == 1, label
        before = distribution([value for row in rows if not row["candidate"]
                               for value in row["raw_frame_intervals_ms"]])
        after = distribution([value for row in rows if row["candidate"]
                              for value in row["raw_frame_intervals_ms"]])
        result["views"].append({
            "view": label, "source16": before, "candidate": after,
            "change_percent": {key: 100 * (after[key] / before[key] - 1)
                               for key in ["p50_ms", "p95_ms", "p99_ms"]},
            "draw_calls": next(iter(calls)), "primitives": next(iter(primitives)),
            "fog_enabled": next(iter(fog_states)), "fog_density": next(iter(fog_densities)),
            "terrain_queues_settled": settled,
            "blocks": [{"pass": row["pass"], "candidate": row["candidate"],
                        "intervals": distribution(row["raw_frame_intervals_ms"]),
                        "static_mib": row["static_bytes"] / 1048576,
                        "video_mib": row["video_bytes"] / 1048576,
                        "texture_mib": row["texture_bytes"] / 1048576,
                        "buffer_mib": row["buffer_bytes"] / 1048576} for row in rows],
        })
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    for row in result["views"]:
        print(row["view"], "source16", row["source16"], "candidate", row["candidate"],
              "change_percent", row["change_percent"])


if __name__ == "__main__":
    main()
