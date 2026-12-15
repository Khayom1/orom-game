#!/usr/bin/env python3
"""Run the unchanged TERRAIN-01 native gates with their original CI bounds.

No workflow/fixture edits, Android export or phone performance claim. Raw failure
logs survive. The extra walking gate uses real input outward and back.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import resource
import subprocess
import time
from datetime import datetime, timezone
from terrain_quality_render import host_snapshot

ROOT = Path(__file__).resolve().parents[1]
ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
GATES = [
    ("coast_haze_test", "OROM_COAST_HAZE_OK", 60, False),
    ("coast_boundary_test", "OROM_COAST_BOUNDARY_OK", 120, False),
    ("coast_boundary_equivalence_test", "OROM_COAST_BOUNDARY_EQUIVALENCE_OK", 120, False),
    ("world_stream_test", "OROM_WORLD_STREAM_OK", 120, False),
    ("world_stream_seam_test", "OROM_WORLD_STREAM_SEAM_OK", 120, False),
    ("rural_layout_test", "OROM_RURAL_LAYOUT_OK", 90, False),
    ("rural_water_test", "OROM_RURAL_WATER_OK", 120, False),
    ("rural_banks_test", "OROM_RURAL_BANKS_OK", 120, False),
    ("rural_travel_test", "OROM_RURAL_TRAVEL_OK", 240, True),
    ("terrain_quality_walk_test", "OROM_TERRAIN_QUALITY_WALK_OK", 180, True),
]
ERRORS = re.compile(r"(?m)^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:|FAIL |WARNING:.*(?:leaked|in use at exit))")


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def sources():
    paths = [ROOT / "shaders/terrain.gdshader", ROOT / "shaders/rural_terrain.gdshader",
             ROOT / "shaders/terrain_quality_projection.gdshaderinc", ROOT / "game/world_stream.gd",
             ROOT / "game/rural_layout.gd", ROOT / "game/shore.gd", Path(__file__).resolve(),
             ROOT / "tools/terrain_quality_render.py"]
    paths += [ROOT / "qa" / (row[0] + ".gd") for row in GATES]
    return {str(path.relative_to(ROOT)): digest(path) for path in paths}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", default=os.environ.get("OROM_GODOT"), required=not os.environ.get("OROM_GODOT"))
    parser.add_argument("--output", default="build/terrain-quality-native")
    parser.add_argument("--only", help="Comma-separated original gate names for a retained, diagnosed retry")
    parser.add_argument("--coordination-slot", help="Actual lead reservation/ACK; does not prove host-wide exclusivity")
    args = parser.parse_args()
    gates = GATES
    if args.only:
        selected = set(args.only.split(","))
        unknown = selected - {row[0] for row in GATES}
        if unknown:
            parser.error("unknown gates: " + ",".join(sorted(unknown)))
        gates = [row for row in GATES if row[0] in selected]
    engine = Path(args.engine).resolve()
    if digest(engine) != ENGINE_SHA:
        raise SystemExit("Official Godot4.6.3 executable hash mismatch; no tests started")
    destination = ROOT / args.output
    destination.mkdir(parents=True, exist_ok=True)
    receipt = {"utc": datetime.now(timezone.utc).isoformat(), "engine": str(engine),
               "engine_sha256": digest(engine), "source_hashes": sources(), "gates": [],
               "selected_gates": [row[0] for row in gates],
               "head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
               "working_diff": subprocess.check_output(["git", "diff", "--stat"], cwd=ROOT, text=True),
               "coordination_slot": args.coordination_slot, "host_exclusivity_verified": False,
               "host_scope": "Only this Terrain session's engine launches are controlled. Other process namespaces and host load require peer timing records; a reservation alone is not proof of no overlap.",
               "scope": "Original CI native scope gates, same bounds, plus real two-way seam/bridge walking. Fixed simulation only in gameplay tests; no performance inference. Android/integration/device checks not run."}
    (destination / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
    for name, marker, seconds, fixed in gates:
        command = [str(engine), "--headless", "--path", str(ROOT)]
        if fixed:
            command += ["--fixed-fps", "60"]
        command += ["--script", "res://qa/" + name + ".gd"]
        log_path = destination / (name + ".log")
        begin = time.monotonic()
        launch_utc = datetime.now(timezone.utc).isoformat()
        host_before = host_snapshot()
        usage_before = resource.getrusage(resource.RUSAGE_CHILDREN)
        timed_out = False
        with log_path.open("w") as log:
            try:
                result = subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, timeout=seconds)
                code = result.returncode
            except subprocess.TimeoutExpired:
                timed_out = True
                code = 124
        end_utc = datetime.now(timezone.utc).isoformat()
        usage_after = resource.getrusage(resource.RUSAGE_CHILDREN)
        text = log_path.read_text()
        errors = ERRORS.findall(text)
        passed = code == 0 and marker in text and not errors
        row = {"test": name, "command": command, "timeout_seconds": seconds, "timed_out": timed_out,
               "exit_code": code, "marker": marker, "marker_present": marker in text, "passed": passed,
               "runtime_errors": errors, "assertions_passed": len(re.findall(r"(?m)^PASS ", text)),
               "elapsed_wall_seconds": time.monotonic() - begin, "log": str(log_path.relative_to(ROOT)),
               "launch_utc": launch_utc, "end_utc": end_utc,
               "host_before": host_before, "host_after": host_snapshot(),
               "child_resources": {"user_cpu_seconds": usage_after.ru_utime - usage_before.ru_utime,
                                   "system_cpu_seconds": usage_after.ru_stime - usage_before.ru_stime,
                                   "largest_child_peak_rss_kib": usage_after.ru_maxrss,
                                   "scope": "RUSAGE_CHILDREN cumulative largest peak across this runner; not concurrent summed RSS."},
               "log_sha256": digest(log_path)}
        receipt["gates"].append(row)
        (destination / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
        print(("PASS " if passed else "FAIL ") + name + " exit=" + str(code), flush=True)
    receipt["source_unchanged"] = sources() == receipt["source_hashes"]
    receipt["engine_unchanged"] = digest(engine) == ENGINE_SHA
    receipt["passed"] = receipt["source_unchanged"] and receipt["engine_unchanged"] and all(row["passed"] for row in receipt["gates"])
    (destination / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
    return 0 if receipt["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
