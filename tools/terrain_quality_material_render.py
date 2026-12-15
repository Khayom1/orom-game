#!/usr/bin/env python3
"""Source-bound TERRAIN-02 witnesses, with an explicit coordinated run window.

No engine is launched by --prepare-only. Existing renderer and inherited native
QA bounds are retained. A reused evidence prefix, stale report, process error,
source change or marker-only success is rejected. No physical-device inference.
"""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import resource
import signal
import subprocess
import sys
import time

from terrain_quality_render import BAD, ROOT, host_snapshot, inputs, sha

ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
SUITES = {
    "witness": ("qa/terrain_quality_wet_witness.gd", "OROM_TERRAIN_WET_WITNESS_OK", 300),
    "pairs": ("qa/terrain_quality_material_capture.gd", "OROM_TERRAIN_MATERIAL_CAPTURE_OK", 600),
    "profile": ("qa/terrain_quality_material_capture.gd", "OROM_TERRAIN_MATERIAL_CAPTURE_OK", 600),
}


def source_inputs():
    result = inputs()
    here = Path(__file__).resolve()
    result[str(here.relative_to(ROOT))] = {"sha256": sha(here), "bytes": here.stat().st_size}
    return result


def native_processes(engine):
    result = []
    for path in Path("/proc").iterdir():
        if not path.name.isdecimal():
            continue
        try:
            if (path / "exe").resolve() == engine:
                result.append(int(path.name))
        except OSError:
            pass
    return result


def utc(value):
    result = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if result.tzinfo is None:
        raise ValueError("Run-window times require an explicit timezone")
    return result.astimezone(timezone.utc)


def output_path(path):
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def volume(path):
    info = os.statvfs(path)
    return {"path": str(path), "device": path.stat().st_dev,
            "free_bytes": info.f_bavail * info.f_frsize}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", choices=SUITES)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--views", default="")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "build")
    parser.add_argument("--coordination-slot", required=True)
    parser.add_argument("--not-before", required=True)
    parser.add_argument("--end-by", required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    if not args.tag or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-" for c in args.tag):
        parser.error("Use a unique lowercase letters/digits/hyphen evidence tag")
    if args.views and any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-," for c in args.views):
        parser.error("Invalid view selection")
    script, marker, bound = SUITES[args.suite]
    label = "terrain-quality-material-" + args.suite + "-" + args.tag
    destination = args.output_dir.resolve()
    options = ["--prefix=" + label, "--output-dir=" + str(destination)]
    if args.views:
        options += ["--views=" + args.views]
    if args.suite == "profile":
        options += ["--profile"]
    command = [sys.executable, "tools/local_render.py", "--script", "res://" + script, "--"] + options
    start, end = utc(args.not_before), utc(args.end_by)
    if args.prepare_only:
        print(json.dumps({"command": command, "native_bound_seconds": bound,
                          "outer_bound_seconds": bound + 30, "coordination_slot": args.coordination_slot,
                          "not_before": start.isoformat(), "end_by": end.isoformat(),
                          "engine_launched": False}, indent=2))
        return 0
    destination.mkdir(parents=True, exist_ok=True)
    output_volume = volume(destination)
    if output_volume["free_bytes"] < 256 * 1024 * 1024:
        raise SystemExit("Less than256MiB free on the evidence volume; no engine launched")
    source_volume = volume(ROOT)
    if source_volume["free_bytes"] < 128 * 1024 * 1024:
        raise SystemExit("Less than128MiB free on the source/cache volume; no engine launched")
    engine = Path(os.environ["OROM_GODOT"]).resolve()
    if sha(engine) != ENGINE_SHA:
        raise SystemExit("Official4.6.3 engine bytes mismatch; no engine launched")
    if native_processes(engine):
        raise SystemExit("Another local Terrain engine exists; no new launch")
    if subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"], cwd=ROOT, text=True).strip():
        raise SystemExit("Freeze the tracked candidate source before launching")
    if subprocess.check_output(["git", "ls-files", "--others", "--exclude-standard", "--",
                                "game", "shaders", "qa", "tools", "assets"], cwd=ROOT, text=True).strip():
        raise SystemExit("Uncommitted runtime/test source exists; freeze it before launching")
    icd = Path(os.environ["VK_ICD_FILENAMES"]).resolve()
    library = Path(json.loads(icd.read_text())["ICD"]["library_path"])
    runtime_before = {"icd_sha256": sha(icd), "vulkan_library_sha256": sha(library)}
    if runtime_before != {
        "icd_sha256": "29b7b53ee1945975a4c15f5c14262838743f30e595a93c184f7d64ae510ca758",
        "vulkan_library_sha256": "0004262f4dc95585492d55925face67a79a7c869ad8760b42ae01bd0bdb807a2",
    }:
        raise SystemExit("Pinned Vulkan runtime differs; no engine launched")
    paths = {kind: destination / (label + suffix) for kind, suffix in
             [("log", ".log"), ("report", ".json"), ("proof", "-proof.json")]}
    if any(path.exists() for path in paths.values()):
        raise SystemExit("Evidence label already exists; preserve it and choose a new tag")
    before = source_inputs()
    now = datetime.now(timezone.utc)
    if now < start or (end - now).total_seconds() < bound + 35:
        raise SystemExit("Original full run bound plus cleanup does not fit the granted window")
    env = os.environ.copy()
    env["OROM_RENDER_METHOD"] = "mobile"
    env["OROM_RENDER_TIMEOUT"] = str(bound)
    usage_before = resource.getrusage(resource.RUSAGE_CHILDREN)
    host_before = host_snapshot()
    launched = datetime.now(timezone.utc)
    began = time.monotonic()
    timed_out = False
    with paths["log"].open("w") as log:
        process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=log,
                                   stderr=subprocess.STDOUT, start_new_session=True)
        try:
            code = process.wait(timeout=bound + 30)
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait(timeout=5)
            code = 124
    ended = datetime.now(timezone.utc)
    usage_after = resource.getrusage(resource.RUSAGE_CHILDREN)
    log_text = paths["log"].read_text()
    errors = BAD.findall(log_text)
    report, report_error = None, None
    try:
        report = json.loads(paths["report"].read_text())
    except (OSError, ValueError) as error:
        report_error = str(error)
    after = source_inputs()
    remaining = native_processes(engine)
    report_ok = (isinstance(report, dict) and report.get("passed") is True
                 and isinstance(report.get("checks"), list) and bool(report["checks"])
                 and all(row.get("passed") is True for row in report["checks"]))
    result = {"suite": args.suite, "label": label, "command": command, "native_bound_seconds": bound,
              "outer_bound_seconds": bound + 30, "timed_out": timed_out, "exit_code": code,
              "launch_utc": launched.isoformat(), "end_utc": ended.isoformat(),
              "elapsed_wall_seconds": time.monotonic() - began,
              "head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
              "tree": subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=ROOT, text=True).strip(),
              "engine_sha256": sha(engine), "engine_unchanged": sha(engine) == ENGINE_SHA,
              "inputs_before": before, "inputs_unchanged": before == after,
              "marker": marker, "marker_found": marker in log_text, "errors": errors,
              "log": output_path(paths["log"]), "log_sha256": sha(paths["log"]),
              "report": output_path(paths["report"]), "report_error": report_error,
              "report_sha256": sha(paths["report"]) if paths["report"].exists() else None,
              "report_checks_passed": report_ok, "remaining_local_engine_pids": remaining,
              "coordination_slot": args.coordination_slot, "not_before": start.isoformat(), "end_by": end.isoformat(),
              "host_before": host_before, "host_after": host_snapshot(), "host_exclusivity_verified": False,
              "child_resources": {"user_cpu_seconds": usage_after.ru_utime - usage_before.ru_utime,
                                  "system_cpu_seconds": usage_after.ru_stime - usage_before.ru_stime,
                                  "largest_child_peak_rss_kib": usage_after.ru_maxrss,
                                  "scope": "RUSAGE_CHILDREN largest descendant peak, not simultaneous aggregate."},
              "output_volume_before": output_volume, "output_volume_after": volume(destination),
              "source_volume_before": source_volume, "source_volume_after": volume(ROOT),
              "physical_device_acceptance": False}
    runtime_after = {"icd_sha256": sha(icd), "vulkan_library_sha256": sha(library)}
    result.update(runtime_after)
    result["runtime_inputs_before"] = runtime_before
    result["runtime_unchanged"] = runtime_before == runtime_after
    result["passed"] = (code == 0 and not timed_out and marker in log_text and not errors and report_ok
                        and before == after and result["engine_unchanged"] and result["runtime_unchanged"] and not remaining)
    paths["proof"].write_text(json.dumps(result, indent=2) + "\n")
    print(("PASS " if result["passed"] else "FAIL ") + label, flush=True)
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
