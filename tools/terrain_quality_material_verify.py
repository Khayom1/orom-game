#!/usr/bin/env python3
"""Run one unchanged original terrain gate and preserve its previous report.

The original fixture still writes its original build path. Its previous bytes
are fsynced to the new evidence volume before launch and restored in finally.
Only a freshly written complete report, clean log and unchanged source can pass.
The original gate's bound and fixed-simulation policy are imported unchanged.
"""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import resource
import signal
import subprocess
import time

from terrain_quality_verify import GATES
from terrain_quality_material_render import ENGINE_SHA, native_processes, source_inputs, utc, volume
from terrain_quality_render import BAD, ROOT, host_snapshot, sha

REPORTS = {
    "coast_haze_test": "coast-haze-native.json",
    "coast_boundary_test": "coast-boundary-native.json",
    "coast_boundary_equivalence_test": "coast-boundary-equivalence.json",
    "world_stream_test": "world-stream.json",
    "world_stream_seam_test": "world-stream-seam.json",
    "rural_layout_test": "rural-layout.json",
    "rural_water_test": "rural-water.json",
    "rural_banks_test": "rural-banks.json",
    "rural_travel_test": "rural-travel.json",
    "terrain_quality_walk_test": "terrain-quality-walk.json",
}


def inputs():
    result = source_inputs()
    for path in [Path(__file__).resolve(), ROOT / "tools/terrain_quality_verify.py"]:
        result[str(path.relative_to(ROOT))] = {"sha256": sha(path), "bytes": path.stat().st_size}
    return result


def write_original(path, data):
    with path.open("xb") as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("gate", choices=REPORTS)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--coordination-slot", required=True)
    parser.add_argument("--not-before", required=True)
    parser.add_argument("--end-by", required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    if not args.tag or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-" for c in args.tag):
        parser.error("Use a fresh lowercase letters/digits/hyphen tag")
    _, marker, bound, fixed = next(row for row in GATES if row[0] == args.gate)
    engine = Path(os.environ["OROM_GODOT"]).resolve()
    command = [str(engine), "--headless", "--path", str(ROOT)]
    if fixed:
        command += ["--fixed-fps", "60"]
    command += ["--script", "res://qa/" + args.gate + ".gd"]
    start, end = utc(args.not_before), utc(args.end_by)
    label = "terrain-quality-material-native-" + args.gate.replace("_", "-") + "-" + args.tag
    destination = args.output_dir.resolve() / label
    if args.prepare_only:
        print(json.dumps({"command": command, "original_native_bound_seconds": bound,
                          "fixed_simulation": fixed, "output": str(destination),
                          "engine_launched": False}, indent=2))
        return 0
    if destination.exists():
        raise SystemExit("Preserve the previous evidence; choose a fresh tag")
    if sha(engine) != ENGINE_SHA or native_processes(engine):
        raise SystemExit("Official engine mismatch or another local engine is active")
    if subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT, text=True).strip():
        raise SystemExit("Freeze the source before native verification")
    if volume(ROOT)["free_bytes"] < 128 * 1024 * 1024 or volume(args.output_dir)["free_bytes"] < 256 * 1024 * 1024:
        raise SystemExit("Insufficient source/cache or evidence free space")
    before = inputs()
    now = datetime.now(timezone.utc)
    if now < start or (end - now).total_seconds() < bound + 35:
        raise SystemExit("Original full gate bound and cleanup do not fit the granted window")
    destination.mkdir()
    original = ROOT / "build" / REPORTS[args.gate]
    previous = original.read_bytes() if original.exists() else None
    previous_stat = original.stat() if previous is not None else None
    previous_sha = sha(original) if previous is not None else None
    if previous is not None:
        write_original(destination / ("preexisting-" + original.name), previous)
        if sha(destination / ("preexisting-" + original.name)) != previous_sha:
            raise SystemExit("Prior evidence backup digest differs; no engine launched")
    log = destination / "native.log"
    report_path = destination / original.name
    host_before = host_snapshot()
    usage_before = resource.getrusage(resource.RUSAGE_CHILDREN)
    launch = datetime.now(timezone.utc)
    began = time.monotonic()
    began_ns = time.time_ns()
    timed_out = False
    report = None
    report_error = None
    code = None
    try:
        with log.open("x") as stream:
            process = subprocess.Popen(command, cwd=ROOT, stdout=stream,
                                       stderr=subprocess.STDOUT, start_new_session=True)
            try:
                code = process.wait(timeout=bound)
            except subprocess.TimeoutExpired:
                timed_out = True
                os.killpg(process.pid, signal.SIGTERM)
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
                    process.wait(timeout=5)
                code = 124
        if not original.exists() or original.stat().st_mtime_ns < began_ns:
            report_error = "Original fixture did not write a fresh report"
        else:
            write_original(report_path, original.read_bytes())
            try:
                report = json.loads(report_path.read_text())
            except (ValueError, OSError) as error:
                report_error = str(error)
    finally:
        if previous is not None:
            with original.open("wb") as stream:
                stream.write(previous)
                stream.flush()
                os.fsync(stream.fileno())
            os.utime(original, ns=(previous_stat.st_atime_ns, previous_stat.st_mtime_ns))
    ended = datetime.now(timezone.utc)
    usage_after = resource.getrusage(resource.RUSAGE_CHILDREN)
    log_text = log.read_text()
    errors = BAD.findall(log_text)
    restored = previous is None or sha(original) == previous_sha
    report_ok = (isinstance(report, dict) and report.get("passed") is True
                 and isinstance(report.get("checks"), list) and bool(report["checks"])
                 and all(row.get("passed") is True for row in report["checks"]))
    result = {"gate": args.gate, "command": command, "native_bound_seconds": bound,
              "fixed_simulation": fixed, "exit_code": code, "timed_out": timed_out,
              "launch_utc": launch.isoformat(), "end_utc": ended.isoformat(),
              "elapsed_wall_seconds": time.monotonic() - began,
              "coordination_slot": args.coordination_slot, "not_before": start.isoformat(), "end_by": end.isoformat(),
              "head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
              "tree": subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=ROOT, text=True).strip(),
              "source_hashes": before, "source_unchanged": before == inputs(),
              "engine_sha256": sha(engine), "engine_unchanged": sha(engine) == ENGINE_SHA,
              "marker": marker, "marker_found": marker in log_text, "errors": errors,
              "log_sha256": sha(log), "report_error": report_error,
              "report_sha256": sha(report_path) if report_path.exists() else None,
              "report_checks_passed": report_ok, "previous_report_sha256": previous_sha,
              "previous_report_restored": restored, "remaining_local_engine_pids": native_processes(engine),
              "host_before": host_before, "host_after": host_snapshot(), "host_exclusivity_verified": False,
              "source_volume_after": volume(ROOT), "evidence_volume_after": volume(destination),
              "child_resources": {"user_cpu_seconds": usage_after.ru_utime - usage_before.ru_utime,
                                  "system_cpu_seconds": usage_after.ru_stime - usage_before.ru_stime,
                                  "largest_child_peak_rss_kib": usage_after.ru_maxrss},
              "scope": "Unchanged original native physics/terrain gate, source-bound fresh raw evidence. Fixed simulation only where the original gate uses it. No rendered FPS, A35 or visual-quality acceptance."}
    result["passed"] = (code == 0 and not timed_out and report_ok and marker in log_text and not errors
                        and result["source_unchanged"] and result["engine_unchanged"] and restored
                        and not result["remaining_local_engine_pids"])
    write_original(destination / "proof.json", (json.dumps(result, indent=2) + "\n").encode())
    print(("PASS " if result["passed"] else "FAIL ") + label, flush=True)
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
