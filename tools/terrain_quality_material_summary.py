#!/usr/bin/env python3
"""Read exact native TERRAIN-02 evidence; never edit or synthesize an image.

All intervals stay in their original scenario/block. Image diagnostics are
encoded RGB measurements, not physical BRDF, visual-quality or device gates.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image
from terrain_quality_summarize import distribution

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def image_data(row, prefix, evidence_directory):
    path = ((ROOT / row["path"].removeprefix("res://")) if row["path"].startswith("res://") else Path(row["path"])).resolve()
    if path.parent != evidence_directory or path.suffix != ".png" or not path.name.startswith(prefix + "-"):
        raise ValueError("Unexpected native image path: " + str(path))
    if digest(path) != row["sha256"]:
        raise ValueError("Original image hash differs: " + str(path))
    with Image.open(path) as image:
        data = np.asarray(image.convert("RGB"), dtype=np.float32)
    return path, data


def pixel_distribution(data):
    luma = data @ np.asarray([.2126, .7152, .0722], dtype=np.float32)
    return {"pixels": int(luma.size), "mean_rgb_code": data.mean(axis=(0, 1)).tolist(),
            "mean_luma_code": float(luma.mean()), "p95_luma_code": float(np.quantile(luma, .95)),
            "p99_luma_code": float(np.quantile(luma, .99)),
            "all_rgb_at_least_240_fraction": float(np.all(data >= 240, axis=2).mean()),
            "all_rgb_at_most_16_fraction": float(np.all(data <= 16, axis=2).mean()),
            "mean_horizontal_luma_gradient": float(np.abs(np.diff(luma, axis=1)).mean()),
            "mean_vertical_luma_gradient": float(np.abs(np.diff(luma, axis=0)).mean())}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Preserve the existing summary; use a fresh output filename")
    report = json.loads(args.report.read_text())
    proof_path = args.report.with_name(args.report.stem + "-proof.json")
    proof = json.loads(proof_path.read_text())
    if not report.get("passed") or not proof.get("passed") or digest(args.report) != proof.get("report_sha256"):
        raise SystemExit("Native report/proof/hash did not pass; no accepted summary produced")
    result = {"report": args.report.name, "report_sha256": digest(args.report),
              "proof_sha256": digest(proof_path), "head": proof["head"], "tree": proof["tree"],
              "baseline_commit": report["baseline_commit"], "source_hashes": report["source_hashes"],
              "engine": report["engine"], "adapter": report["adapter"], "renderer": report["renderer"],
              "resolution": report["resolution"], "scale": report["scale"], "fps_cap": report["fps_cap"],
              "vsync": report["vsync"], "scope": report["scope"],
              "launch_utc": proof["launch_utc"], "end_utc": proof["end_utc"],
              "coordination_slot": proof["coordination_slot"], "child_resources": proof["child_resources"],
              "host_exclusivity_verified": False, "physical_device_acceptance": False,
              "visual_quality_automatically_accepted": False, "native_capture_checks_passed": True,
              "profile_views": [], "image_pairs": []}
    measurements = report.get("measurements", [])
    for label in dict.fromkeys(row["view"] for row in measurements):
        rows = [row for row in measurements if row["view"] == label]
        if [row["pass"] for row in rows] != [0, 1, 2, 3] or [row["candidate"] for row in rows] != [False, True, True, False]:
            raise ValueError("Missing original ABBA order: " + label)
        for row in rows:
            values = row["raw_frame_intervals_ms"]
            if len(values) != 60 or any(not math.isfinite(v) or v <= 0 for v in values):
                raise ValueError("Incomplete/nonfinite original intervals: " + label)
            if len(row["raw_draw_calls"]) != 60 or len(row["raw_primitives"]) != 60:
                raise ValueError("Incomplete geometry observations: " + label)
            state = row["stream"]
            if state["worker_active"] or state["finalizing"] or state["queued_cells"] or state["queued_unloads"]:
                raise ValueError("Terrain was not settled: " + label)
        calls = {v for row in rows for v in row["raw_draw_calls"]}
        primitives = {v for row in rows for v in row["raw_primitives"]}
        fog = {row["fog_enabled"] for row in rows}
        density = {row["fog_density"] for row in rows}
        if not len(calls) == len(primitives) == len(fog) == len(density) == 1:
            raise ValueError("Unmatched geometry/weather within pair: " + label)
        c4 = distribution([v for row in rows if not row["candidate"] for v in row["raw_frame_intervals_ms"]])
        candidate = distribution([v for row in rows if row["candidate"] for v in row["raw_frame_intervals_ms"]])
        result["profile_views"].append({
            "view": label, "c4": c4, "candidate": candidate,
            "change_percent": {key: 100 * (candidate[key] / c4[key] - 1) for key in ["p50_ms", "p95_ms", "p99_ms"]},
            "draw_calls": next(iter(calls)), "primitives": next(iter(primitives)),
            "fog_enabled": next(iter(fog)), "fog_density": next(iter(density)),
            "blocks": [{"pass": row["pass"], "candidate": row["candidate"],
                        "intervals": distribution(row["raw_frame_intervals_ms"]),
                        "static_bytes": row["static_bytes"], "video_bytes": row["video_bytes"],
                        "texture_bytes": row["texture_bytes"], "buffer_bytes": row["buffer_bytes"]} for row in rows]})
    result["percentile_policy"] = "p50 median; p95/p99 sorted zero-based floor(.95N)/floor(.99N), capped atN-1. Every interval, including maxima, retained; no different-scene pooling."
    for row in report["views"]:
        if "before" not in row or "after" not in row:
            continue
        before_path, before = image_data(row["before"], args.report.stem, args.report.resolve().parent)
        after_path, after = image_data(row["after"], args.report.stem, args.report.resolve().parent)
        if before.shape != after.shape or list(reversed(before.shape[:2])) != report["resolution"]:
            raise ValueError("Native image dimensions differ")
        difference = np.abs(before - after)
        pair = {"view": row["id"], "before": before_path.name, "after": after_path.name,
                "before_sha256": digest(before_path), "after_sha256": digest(after_path),
                "maximum_channel_delta": float(difference.max()), "mean_channel_delta": float(difference.mean()),
                "changed_pixel_fraction": float(np.any(difference != 0, axis=2).mean()),
                "native_climate": row.get("climate"), "effective_wetness": row.get("effective_terrain_wetness", row.get("wetness")),
                "diagnostic_moisture_only": row.get("diagnostic_moisture_only", proof["suite"] == "witness")}
        if proof["suite"] == "witness":
            height, width = before.shape[:2]
            pair["fixed_lower_half_rectangle"] = [0, height // 2, width, height]
            pair["c4_lower_half"] = pixel_distribution(before[height // 2:])
            pair["candidate_lower_half"] = pixel_distribution(after[height // 2:])
            pair["diagnostic_scope"] = "Fixed original-camera lower half, chosen from the preserved C4 white-hill witness before candidate capture. Encoded RGB statistics, not physical reflectance or proof of artistic quality. Confirm native framing by direct inspection."
        result["image_pairs"].append(pair)
    args.output.write_text(json.dumps(result, indent=2, allow_nan=False) + "\n")
    print(json.dumps({"output": str(args.output), "profiles": len(result["profile_views"]),
                      "pairs": len(result["image_pairs"]), "device_acceptance": False}, indent=2))


if __name__ == "__main__":
    main()
