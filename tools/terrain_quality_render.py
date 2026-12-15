#!/usr/bin/env python3
"""Strict, source-bound runner for TERRAIN-01 actual Mobile render evidence.

Use the existing verified local renderer. A process marker without a clean log
is rejected. Runtime/assets/import settings are hashed before and after each
run. No Godot process may compete with the profile suite.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import resource
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
BAD = re.compile(r"(?mi)^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:|FAIL |WARNING:.*(?:leaked|in use at exit))|Shader compilation failed|Parse Error")


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def inputs():
    paths = [ROOT / "project.godot", Path(__file__).resolve(), ROOT / "tools/local_render.py"]
    for directory in ["game", "shaders", "qa", "assets"]:
        paths.extend(path for path in (ROOT / directory).rglob("*") if path.is_file())
    return {str(path.relative_to(ROOT)): {"sha256": sha(path), "bytes": path.stat().st_size} for path in sorted(paths)}


def host_snapshot():
    result = {}
    memory = Path("/proc/meminfo")
    if memory.exists():
        wanted = {"MemTotal", "MemAvailable", "Shmem", "SwapTotal", "SwapFree"}
        result["memory_kib"] = {line.split(":", 1)[0]: int(line.split(":", 1)[1].split()[0])
                                for line in memory.read_text().splitlines()
                                if line.split(":", 1)[0] in wanted}
    boot = Path("/proc/sys/kernel/random/boot_id")
    if boot.exists():
        result["boot_id_sha256"] = sha(boot)
    for name in ["cpu.max", "memory.max", "cpu.stat"]:
        path = Path("/sys/fs/cgroup") / name
        if path.exists():
            result[name] = path.read_text().strip()
    result["launcher_pid_namespace"] = os.readlink("/proc/self/ns/pid")
    result["launcher_pid"] = os.getpid()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", choices=["observers", "profile", "pairs", "motion"])
    parser.add_argument("--views", default="seam,village,north-road")
    parser.add_argument("--only", help="Comma-separated original observer labels for a diagnosed retry")
    parser.add_argument("--tag", default="", help="Evidence label suffix; preserves earlier raw logs/proofs")
    parser.add_argument("--fog-comparison", action="store_true", help="Profile actual fog and disabled-fog diagnostic in the same frozen scene")
    parser.add_argument("--reference-c3", action="store_true", help="Require exact pixel equivalence to the frozen C3 material checkpoint")
    parser.add_argument("--coordination-slot", help="Actual lead ACK/message and UTC slot; records coordination, not cross-namespace proof of exclusivity")
    args = parser.parse_args()
    if args.fog_comparison and args.suite != "profile":
        parser.error("fog comparison requires profile suite")
    if args.reference_c3 and args.suite not in {"profile", "pairs"}:
        parser.error("C3 comparison requires pairs or profile suite")
    if args.tag and not re.fullmatch(r"[a-z0-9-]+", args.tag):
        parser.error("tag must contain lowercase letters, digits or hyphens")
    if not os.environ.get("OROM_GODOT"):
        raise SystemExit("Set OROM_GODOT to the verified official4.6.3 executable")
    if args.suite == "observers":
        runs = [
            ("world-stream-observer", "qa/world_stream_capture.gd", "OROM_WORLD_STREAM_CAPTURE_OK", []),
            ("coast-boundary-observer", "qa/coast_boundary_capture.gd", "OROM_COAST_BOUNDARY_RENDER_OK", []),
            ("coast-surface-observer", "qa/coast_surface_capture.gd", "OROM_COAST_SURFACE_RENDER_OK", []),
            ("rural-terrain-observer", "qa/rural_terrain_capture.gd", "OROM_RURAL_TERRAIN_RENDER_OK", ["--transition"]),
            ("rural-banks-observer", "qa/rural_banks_capture.gd", "OROM_RURAL_BANKS_RENDER_OK", []),
        ]
        if args.only:
            selected = set(args.only.split(","))
            unknown = selected - {run[0] for run in runs}
            if unknown:
                parser.error("unknown observers: " + ",".join(sorted(unknown)))
            runs = [run for run in runs if run[0] in selected]
        if args.tag:
            runs = [(label + "-" + args.tag, script, marker, options) for label, script, marker, options in runs]
    elif args.suite == "motion":
        runs = [("terrain-quality-motion" + ("-" + args.tag if args.tag else ""), "qa/terrain_quality_motion.gd", "OROM_TERRAIN_QUALITY_MOTION_OK", [])]
    else:
        label = "terrain-quality-" + args.suite + ("-" + args.tag if args.tag else "")
        options = ["--prefix=" + label]
        if args.views:
            options.append("--views=" + args.views)
        if args.reference_c3:
            options.append("--reference-c3")
        if args.suite == "profile":
            options.append("--profile")
            if args.fog_comparison:
                options.append("--fog-comparison")
        runs = [(label, "qa/terrain_quality_capture.gd", "OROM_TERRAIN_QUALITY_CAPTURE_OK", options)]
    rows = []
    for label, script, marker, options in runs:
        before = inputs()
        env = os.environ.copy()
        env["OROM_RENDER_METHOD"] = "mobile"
        env["OROM_RENDER_TIMEOUT"] = "300" if args.suite == "observers" else "600"
        command = [sys.executable, "tools/local_render.py", "--script", "res://" + script]
        if options:
            command += ["--"] + options
        log_path = ROOT / "build" / (label + ".log")
        began = time.monotonic()
        launch_utc = datetime.now(timezone.utc).isoformat()
        host_before = host_snapshot()
        usage_before = resource.getrusage(resource.RUSAGE_CHILDREN)
        with log_path.open("w") as log:
            run = subprocess.run(command, cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=int(env["OROM_RENDER_TIMEOUT"]) + 30)
        end_utc = datetime.now(timezone.utc).isoformat()
        usage_after = resource.getrusage(resource.RUSAGE_CHILDREN)
        host_after = host_snapshot()
        text = log_path.read_text()
        after = inputs()
        errors = BAD.findall(text)
        row = {"label": label, "command": command, "exit_code": run.returncode, "marker": marker,
               "marker_found": marker in text, "errors": errors, "inputs_before": before,
               "inputs_unchanged": before == after, "elapsed_wall_seconds": time.monotonic() - began,
               "log": str(log_path.relative_to(ROOT)), "log_sha256": sha(log_path),
               "engine_sha256": sha(Path(env["OROM_GODOT"])), "icd": env.get("VK_ICD_FILENAMES", "system default"),
               "suite": args.suite, "device_acceptance": False}
        row.update({"launch_utc": launch_utc, "end_utc": end_utc,
                    "head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
                    "coordination_slot": args.coordination_slot,
                    "host_before": host_before, "host_after": host_after,
                    "host_exclusivity_verified": False,
                    "host_scope": "No other Terrain engine; external process namespaces cannot be enumerated here. Slot/peer ACK and actual launch/end records must be considered; a reservation alone is not proof of no overlap.",
                    "child_resources": {"user_cpu_seconds": usage_after.ru_utime - usage_before.ru_utime,
                                        "system_cpu_seconds": usage_after.ru_stime - usage_before.ru_stime,
                                        "largest_child_peak_rss_kib": usage_after.ru_maxrss,
                                        "scope": "RUSAGE_CHILDREN. Largest descendant peak, not summed simultaneous RSS; cumulative maximum across this runner invocation (one profile or multiple observers)."}})
        if env.get("VK_ICD_FILENAMES"):
            icd = Path(env["VK_ICD_FILENAMES"])
            row["icd_sha256"] = sha(icd)
            library = Path(json.loads(icd.read_text())["ICD"]["library_path"])
            if library.is_file():
                row["vulkan_library_sha256"] = sha(library)
        row["passed"] = run.returncode == 0 and marker in text and not errors and before == after
        (ROOT / "build" / (label + "-proof.json")).write_text(json.dumps(row, indent=2) + "\n")
        rows.append({key: value for key, value in row.items() if key != "inputs_before"})
        print(("PASS " if row["passed"] else "FAIL ") + label, flush=True)
    (ROOT / "build" / ("terrain-quality-" + args.suite + ("-" + args.tag if args.tag else "") + "-suite.json")).write_text(json.dumps(rows, indent=2) + "\n")
    return 0 if all(row["passed"] for row in rows) else 1


if __name__ == "__main__":
    raise SystemExit(main())
