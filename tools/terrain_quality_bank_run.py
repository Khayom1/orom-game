#!/usr/bin/env python3
"""One source-bound bank observation inside a fresh explicit lead allocation.

Preparation prints argv only: it does not assert that the sparse source has
assets/imports or launch an engine. Mesh60s, sections180s, pairs/profile600s, with the
original local-render outer30s and a further35s shutdown/evidence reserve.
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
from terrain_quality_material_render import ENGINE_SHA, native_processes, utc, volume

SUITES = {
    "mesh": ("qa/terrain_quality_bank_mesh.gd", "OROM_TERRAIN_QUALITY_BANK_MESH_OK", 60),
    "sections": ("qa/terrain_quality_bank_sections.gd", "OROM_TERRAIN_BANK_SECTIONS_OK", 180),
    "pairs": ("qa/terrain_quality_bank_capture.gd", "OROM_TERRAIN_BANK_CAPTURE_OK", 600),
    "profile": ("qa/terrain_quality_bank_capture.gd", "OROM_TERRAIN_BANK_CAPTURE_OK", 600),
}
RUNTIME = {"icd_sha256": "29b7b53ee1945975a4c15f5c14262838743f30e595a93c184f7d64ae510ca758",
           "vulkan_library_sha256": "0004262f4dc95585492d55925face67a79a7c869ad8760b42ae01bd0bdb807a2"}


def source_inputs():
    result = inputs()
    for name in ["tools/terrain_quality_bank_run.py", "tools/terrain_quality_material_render.py"]:
        path = ROOT / name
        result[name] = {"sha256": sha(path), "bytes": path.stat().st_size}
    return result


def group_members(group):
    result = []
    for path in Path("/proc").iterdir():
        if not path.name.isdecimal():
            continue
        try:
            fields = (path / "stat").read_text().rsplit(")", 1)[1].split()
            if int(fields[2]) == group and fields[0] != "Z":
                result.append(int(path.name))
        except (OSError, ValueError, IndexError):
            continue
    return sorted(result)


def write_new(path, value):
    with path.open("x") as stream:
        stream.write(json.dumps(value, indent=2) + "\n")
        stream.flush()
        os.fsync(stream.fileno())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", choices=SUITES)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--source", required=True)
    parser.add_argument("--views", default="")
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--coordination-slot", required=True)
    parser.add_argument("--not-before", required=True)
    parser.add_argument("--end-by", required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    if not args.tag or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-" for c in args.tag):
        parser.error("Use a fresh lowercase letters/digits/hyphen tag")
    if args.views and (args.suite in {"mesh", "sections"} or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-," for c in args.views)):
        parser.error("Views are only supported by render observations")
    if len(args.source) != 40 or any(c not in "0123456789abcdef" for c in args.source):
        parser.error("--source requires the exact frozen commit SHA")
    script, marker, bound = SUITES[args.suite]
    label = "terrain-quality-bank-" + args.suite + "-" + args.tag
    destination = args.output_dir.resolve() / label
    report_path = destination / (label + ".json")
    engine = Path(os.environ["OROM_GODOT"]).resolve()
    if args.suite in {"mesh", "sections"}:
        command = [str(engine), "--headless", "--path", str(ROOT), "--script", "res://" + script,
                   "--", "--output=" + str(report_path)]
        outer_bound = bound
    else:
        command = [sys.executable, "tools/local_render.py", "--script", "res://" + script,
                   "--", "--prefix=" + label, "--output-dir=" + str(destination)]
        if args.views:
            command += ["--views=" + args.views]
        if args.suite == "profile":
            command += ["--profile"]
        outer_bound = bound + 30
    start, end = utc(args.not_before), utc(args.end_by)
    plan = {"command": command, "source": args.source, "native_bound_seconds": bound,
            "outer_bound_seconds": outer_bound, "required_remaining_seconds": outer_bound + 35,
            "coordination_slot": args.coordination_slot, "not_before": start.isoformat(),
            "end_by": end.isoformat(), "engine_launched": False}
    if args.prepare_only:
        print(json.dumps({**plan, "source_assets_imports_validated": False}, indent=2))
        return 0
    now = datetime.now(timezone.utc)
    if now < start or (end - now).total_seconds() < outer_bound + 35:
        raise SystemExit("The full bound plus cleanup does not fit the explicit allocation")
    if destination.exists():
        raise SystemExit("Evidence already exists; retain it and choose a fresh tag")
    if sha(engine) != ENGINE_SHA or native_processes(engine):
        raise SystemExit("Official engine mismatch or another local engine is active")
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    tree = subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=ROOT, text=True).strip()
    if head != args.source or subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT, text=True).strip():
        raise SystemExit("Freeze the exact complete source before launching")
    tracked = subprocess.check_output(["git", "ls-files", "-z", "--", "game", "shaders", "qa", "tools", "assets", "project.godot"], cwd=ROOT).decode().split("\0")
    missing = [name for name in tracked if name and not (ROOT / name).is_file()]
    if missing:
        raise SystemExit("Sparse/incomplete runtime checkout: " + ", ".join(missing[:12]))
    args.output_dir.mkdir(parents=True, exist_ok=True)
    if volume(ROOT)["free_bytes"] < 128 * 1024 * 1024 or volume(args.output_dir)["free_bytes"] < 256 * 1024 * 1024:
        raise SystemExit("Insufficient source/cache or evidence free space")
    icd = Path(os.environ["VK_ICD_FILENAMES"]).resolve()
    library = Path(json.loads(icd.read_text())["ICD"]["library_path"])
    runtime_before = {"icd_sha256": sha(icd), "vulkan_library_sha256": sha(library)}
    if runtime_before != RUNTIME:
        raise SystemExit("Pinned private Vulkan runtime differs")
    before = source_inputs()
    now = datetime.now(timezone.utc)
    if (end - now).total_seconds() < outer_bound + 35:
        raise SystemExit("Preflight finished too late; no engine launched")
    destination.mkdir()
    write_new(destination / "plan.json", plan)
    log_path = destination / "native.log"
    env = os.environ.copy();env["OROM_RENDER_METHOD"] = "mobile";env["OROM_RENDER_TIMEOUT"] = str(bound)
    host_before = host_snapshot();usage_before = resource.getrusage(resource.RUSAGE_CHILDREN)
    launched = datetime.now(timezone.utc);began = time.monotonic();timed_out = False
    with log_path.open("x") as stream:
        process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream,
                                   stderr=subprocess.STDOUT, start_new_session=True)
        try:
            code = process.wait(timeout=outer_bound)
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL);process.wait(timeout=5)
            code = 124
    remaining_group = group_members(process.pid)
    cleanup_signalled = False
    if remaining_group:
        # The private local renderer and its Xorg/Godot children inherit this
        # one new group. Never signal a peer or a PID found only by its name.
        cleanup_signalled = True
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        deadline = time.monotonic() + 5
        while group_members(process.pid) and time.monotonic() < deadline:
            time.sleep(.05)
    ended = datetime.now(timezone.utc);usage_after = resource.getrusage(resource.RUSAGE_CHILDREN)
    report = None;report_error = None
    try:
        report = json.loads(report_path.read_text())
    except (OSError, ValueError) as error:
        report_error = str(error)
    report_ok = (isinstance(report, dict) and report.get("passed") is True
                 and isinstance(report.get("checks"), list) and bool(report["checks"])
                 and all(row.get("passed") is True for row in report["checks"]))
    log_text = log_path.read_text();errors = BAD.findall(log_text)
    result = {**plan, "engine_launched": True, "launch_utc": launched.isoformat(),
              "end_utc": ended.isoformat(), "elapsed_wall_seconds": time.monotonic() - began,
              "head": head, "tree": tree,
              "commit_unchanged": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip() == head,
              "exit_code": code, "timed_out": timed_out, "source_hashes": before,
              "source_unchanged": before == source_inputs(), "engine_sha256": sha(engine),
              "engine_unchanged": sha(engine) == ENGINE_SHA, "runtime_inputs": runtime_before,
              "runtime_unchanged": runtime_before == {"icd_sha256": sha(icd), "vulkan_library_sha256": sha(library)},
              "marker_found": marker in log_text, "marker": marker, "errors": errors,
              "log_sha256": sha(log_path), "report_sha256": sha(report_path) if report_path.exists() else None,
              "report_error": report_error, "report_checks_passed": report_ok,
              "remaining_local_engine_pids": native_processes(engine), "owned_process_group": process.pid,
              "owned_group_after_wrapper": remaining_group, "cleanup_signalled": cleanup_signalled,
              "remaining_owned_group": group_members(process.pid), "host_before": host_before,
              "host_after": host_snapshot(), "host_exclusivity_verified": False,
              "child_resources": {"user_cpu_seconds": usage_after.ru_utime - usage_before.ru_utime,
                                  "system_cpu_seconds": usage_after.ru_stime - usage_before.ru_stime,
                                  "largest_child_peak_rss_kib": usage_after.ru_maxrss},
              "source_volume_after": volume(ROOT), "evidence_volume_after": volume(destination),
              "physical_device_acceptance": False}
    result["passed"] = (code == 0 and not timed_out and report_ok and marker in log_text and not errors
                        and result["source_unchanged"] and result["commit_unchanged"] and result["engine_unchanged"] and result["runtime_unchanged"]
                        and not result["remaining_local_engine_pids"] and not remaining_group and not result["remaining_owned_group"])
    write_new(destination / "proof.json", result)
    print(("PASS " if result["passed"] else "FAIL ") + label, flush=True)
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
