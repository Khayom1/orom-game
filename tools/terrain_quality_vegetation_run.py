#!/usr/bin/env python3
"""One exact-source vegetation observation after a fresh named-executor GO.

Preparation never starts Godot. Mesh120/150, pairs/profile/motion600/630;
every admission reserves another35s for owned-group shutdown and evidence.
"""
import argparse
from datetime import datetime, timezone
from functools import wraps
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
from terrain_quality_bank_run import RUNTIME, group_members, write_new

SUITES = {
    "mesh": ("qa/terrain_quality_vegetation_mesh.gd", "OROM_TERRAIN_QUALITY_VEGETATION_MESH_OK", 120),
    "pairs": ("qa/terrain_quality_vegetation_capture.gd", "OROM_TERRAIN_VEGETATION_CAPTURE_OK", 600),
    "profile": ("qa/terrain_quality_vegetation_capture.gd", "OROM_TERRAIN_VEGETATION_CAPTURE_OK", 600),
    "motion": ("qa/terrain_quality_vegetation_motion.gd", "OROM_TERRAIN_VEGETATION_MOTION_OK", 600),
}
CONTROL_FILES = ["tools/terrain_quality_vegetation_run.py", "tools/terrain_quality_bank_run.py",
                 "tools/terrain_quality_material_render.py"]
LATE_SIGNALS = []


def retain_termination_receipt(function):
    """Keep post-child TERM/INT from discarding the source/evidence audit."""
    @wraps(function)
    def wrapped(*args, **kwargs):
        LATE_SIGNALS.clear()

        def retain(number, _frame):
            LATE_SIGNALS.append({"signal": int(number), "utc": datetime.now(timezone.utc).isoformat()})

        handlers = {number: signal.signal(number, retain) for number in (signal.SIGTERM, signal.SIGINT)}
        try:
            return function(*args, **kwargs)
        finally:
            for number, previous in handlers.items():
                signal.signal(number, previous)
    return wrapped


def source_inputs():
    result = inputs()
    for name in CONTROL_FILES:
        path = ROOT / name
        result[name] = {"sha256": sha(path), "bytes": path.stat().st_size}
    return result


def prepared_inputs(receipt_path, source):
    receipt = json.loads(receipt_path.read_text())
    if Path(receipt["private_checkout"]).resolve() != ROOT or receipt["target_commit"] != source:
        raise ValueError("Private prepared-input receipt belongs to another checkout/source")
    if not receipt.get("no_hardlinks_or_symlinks") or not receipt.get("independent_inodes"):
        raise ValueError("Private cache isolation is not recorded")
    records = receipt.get("files", {})
    if not records or not any(name.startswith(".godot/imported/") for name in records):
        raise ValueError("Complete private imported-file and MD5 provenance is required")
    for name, expected in records.items():
        path = ROOT / name
        if Path(name).is_absolute() or ".." in Path(name).parts or path.is_symlink():
            raise ValueError("Unsafe/nonprivate prepared input: " + name)
        if not path.is_file() or path.stat().st_size != expected["bytes"] or sha(path) != expected["sha256"]:
            raise ValueError("Prepared raw/import/MD5 input changed: " + name)
    actual_imports = {str(path.relative_to(ROOT)) for path in (ROOT / ".godot/imported").rglob("*") if path.is_file()}
    if actual_imports != {name for name in records if name.startswith(".godot/imported/")}:
        raise ValueError("Imported cache membership changed")
    return records


def run_owned(command, cwd, env, log_path, bound):
    """Wait for and release only the one newly created process group.

    TERM/INT become a recorded interruption. Defer raising during the tiny
    Popen handoff so the child inherits an ordinary unblocked signal mask.
    Cleanup is masked so a late signal cannot skip waiting/reaping the child.
    The caller writes a failure proof even when this function was interrupted.
    """
    process = None
    timed_out = False
    failure = None
    caught_signal = None
    code = None
    remaining = []
    launching = False
    signals = {signal.SIGTERM, signal.SIGINT}
    old_handlers = {}
    launched = datetime.now(timezone.utc)
    began = time.monotonic()

    def interrupted(number, _frame):
        nonlocal caught_signal
        caught_signal = int(number)
        if not launching:
            raise InterruptedError("Wrapper received " + signal.Signals(number).name)

    for number in signals:
        old_handlers[number] = signal.signal(number, interrupted)
    try:
        with log_path.open("x") as stream:
            launching = True
            try:
                process = subprocess.Popen(command, cwd=cwd, env=env, stdout=stream,
                                           stderr=subprocess.STDOUT, start_new_session=True)
            finally:
                launching = False
            if caught_signal is not None:
                raise InterruptedError("Wrapper received a signal during child creation")
            code = process.wait(timeout=bound)
    except subprocess.TimeoutExpired:
        timed_out = True
    except BaseException as error:
        failure = type(error).__name__ + ": " + str(error)
    finally:
        old_mask = signal.pthread_sigmask(signal.SIG_BLOCK, signals)
        before_cleanup = group_members(process.pid) if process is not None else []
        cleanup_signalled = False
        if process is not None and process.poll() is not None and before_cleanup:
            failure = failure or "Owned descendants remained after the direct child exited"
        try:
            if process is not None:
                if process.poll() is None or before_cleanup:
                    cleanup_signalled = True
                    try:
                        os.killpg(process.pid, signal.SIGTERM)
                    except ProcessLookupError:
                        pass
                    try:
                        process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        pass
                    if group_members(process.pid):
                        try:
                            os.killpg(process.pid, signal.SIGKILL)
                        except ProcessLookupError:
                            pass
                    process.wait(timeout=5)
                    deadline = time.monotonic() + 5
                    while group_members(process.pid) and time.monotonic() < deadline:
                        time.sleep(.05)
                else:
                    process.wait()
                code = process.returncode
            remaining = group_members(process.pid) if process is not None else []
        except BaseException as error:
            failure = failure or "Cleanup " + type(error).__name__ + ": " + str(error)
            remaining = group_members(process.pid) if process is not None else []
            code = process.poll() if process is not None else None
        finally:
            # Consume pending TERM/INT while still masked; record them, rather
            # than restoring a terminating default before the proof is written.
            for number in signals.intersection(signal.sigpending()):
                signal.sigwait({number})
                caught_signal = int(number)
                failure = failure or "Signal received during owned-group cleanup"
            for number, previous in old_handlers.items():
                signal.signal(number, previous)
            signal.pthread_sigmask(signal.SIG_SETMASK, old_mask)
    return {"engine_launched": process is not None, "launch_utc": launched.isoformat(),
            "end_utc": datetime.now(timezone.utc).isoformat(),
            "elapsed_wall_seconds": time.monotonic() - began, "exit_code": code,
            "timed_out": timed_out, "wrapper_error": failure, "interrupted_signal": caught_signal,
            "owned_process_group": process.pid if process is not None else None,
            "owned_group_before_cleanup": before_cleanup, "cleanup_signalled": cleanup_signalled,
            "remaining_owned_group": remaining}


@retain_termination_receipt
def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", choices=SUITES)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--source", required=True)
    parser.add_argument("--views", default="")
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--inputs-receipt", type=Path, required=True)
    parser.add_argument("--coordination-slot", required=True)
    parser.add_argument("--not-before", required=True)
    parser.add_argument("--end-by", required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    if not args.tag or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-" for c in args.tag):
        parser.error("Use a fresh lowercase letters/digits/hyphen tag")
    if len(args.source) != 40 or any(c not in "0123456789abcdef" for c in args.source):
        parser.error("--source requires the exact frozen commit SHA")
    if args.views and (args.suite in {"mesh", "motion"} or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-," for c in args.views)):
        parser.error("Views are supported only by pairs/profile")
    script, marker, bound = SUITES[args.suite]
    label = "terrain-quality-vegetation-" + args.suite + "-" + args.tag
    destination = args.output_dir.resolve() / label
    report_path = destination / (label + ".json")
    command = [sys.executable, "tools/local_render.py", "--script", "res://" + script, "--"]
    if args.suite == "mesh":
        command += ["--output=" + str(report_path)]
    else:
        command += ["--prefix=" + label, "--output-dir=" + str(destination)]
        if args.views:
            command += ["--views=" + args.views]
        if args.suite == "profile":
            command += ["--profile"]
    start, end = utc(args.not_before), utc(args.end_by)
    outer = bound + 30
    plan = {"command": command, "source": args.source, "native_bound_seconds": bound,
            "outer_bound_seconds": outer, "required_remaining_seconds": outer + 35,
            "coordination_slot": args.coordination_slot, "not_before": start.isoformat(),
            "end_by": end.isoformat(), "inputs_receipt": str(args.inputs_receipt.resolve()),
            "engine_launched": False}
    if args.prepare_only:
        print(json.dumps({**plan, "source_assets_imports_validated": False}, indent=2))
        return 0
    if args.coordination_slot.upper().startswith(("REQUEST", "FRESH", "UNGRANTED")):
        raise SystemExit("An actual source-specific lead allocation is required")
    now = datetime.now(timezone.utc)
    if now < start or (end - now).total_seconds() < outer + 35:
        raise SystemExit("The full original bound+35 does not fit the allocation")
    if destination.exists():
        raise SystemExit("Evidence already exists; retain it and choose a fresh tag")
    engine = Path(os.environ["OROM_GODOT"]).resolve()
    if sha(engine) != ENGINE_SHA or native_processes(engine):
        raise SystemExit("Official engine mismatch or another local engine is active")
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    tree = subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=ROOT, text=True).strip()
    if head != args.source or subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT).strip():
        raise SystemExit("Freeze the exact clean source before execution")
    tracked = subprocess.check_output(["git", "ls-files", "-z", "--", "game", "shaders", "qa", "tools", "assets", "project.godot"], cwd=ROOT).decode().split("\0")
    missing = [name for name in tracked if name and not (ROOT / name).is_file()]
    if missing:
        raise SystemExit("Incomplete runtime checkout: " + ", ".join(missing[:12]))
    args.output_dir.mkdir(parents=True, exist_ok=True)
    if volume(ROOT)["free_bytes"] < 128 * 1024 * 1024 or volume(args.output_dir)["free_bytes"] < 256 * 1024 * 1024:
        raise SystemExit("Insufficient source/cache or evidence free space")
    icd = Path(os.environ["VK_ICD_FILENAMES"]).resolve()
    library = Path(json.loads(icd.read_text())["ICD"]["library_path"])
    runtime = {"icd_sha256": sha(icd), "vulkan_library_sha256": sha(library)}
    if runtime != RUNTIME:
        raise SystemExit("Pinned private Vulkan runtime differs")
    prepared = prepared_inputs(args.inputs_receipt, head)
    receipt_hash = sha(args.inputs_receipt)
    before = source_inputs()
    if (end - datetime.now(timezone.utc)).total_seconds() < outer + 35:
        raise SystemExit("Preflight finished too late; no process launched")
    if LATE_SIGNALS:
        raise SystemExit("Terminated during preparation; no process launched")
    destination.mkdir()
    write_new(destination / "plan.json", plan)
    log_path = destination / "native.log"
    env = os.environ.copy()
    env["OROM_RENDER_METHOD"] = "mobile"
    env["OROM_RENDER_TIMEOUT"] = str(bound)
    host_before = host_snapshot()
    usage_before = resource.getrusage(resource.RUSAGE_CHILDREN)
    process_result = run_owned(command, ROOT, env, log_path, outer)
    usage_after = resource.getrusage(resource.RUSAGE_CHILDREN)
    report = None
    report_error = None
    input_error = None
    try:
        report = json.loads(report_path.read_text())
    except (OSError, ValueError) as error:
        report_error = str(error)
    try:
        prepared_unchanged = prepared == prepared_inputs(args.inputs_receipt, head) and sha(args.inputs_receipt) == receipt_hash
    except (OSError, ValueError, KeyError) as error:
        prepared_unchanged = False
        input_error = str(error)
    report_ok = (isinstance(report, dict) and report.get("passed") is True
                 and isinstance(report.get("checks"), list) and bool(report["checks"])
                 and all(row.get("passed") is True for row in report["checks"]))
    log_text = log_path.read_text()
    result = {**plan, **process_result, "head": head, "tree": tree,
              "commit_unchanged": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip() == head,
              "source_hashes": before, "source_unchanged": before == source_inputs(),
              "engine_sha256": sha(engine), "engine_unchanged": sha(engine) == ENGINE_SHA,
              "runtime_inputs": runtime, "runtime_unchanged": runtime == {"icd_sha256": sha(icd), "vulkan_library_sha256": sha(library)},
              "private_inputs_receipt_sha256": receipt_hash, "private_inputs_unchanged": prepared_unchanged,
              "private_inputs_error": input_error, "marker": marker, "marker_found": marker in log_text,
              "errors": BAD.findall(log_text), "log_sha256": sha(log_path),
              "report_sha256": sha(report_path) if report_path.exists() else None,
              "report_error": report_error, "report_checks_passed": report_ok,
              "remaining_local_engine_pids": native_processes(engine), "host_before": host_before,
              "host_after": host_snapshot(), "host_exclusivity_verified": False,
              "child_resources": {"user_cpu_seconds": usage_after.ru_utime - usage_before.ru_utime,
                                  "system_cpu_seconds": usage_after.ru_stime - usage_before.ru_stime,
                                  "largest_child_peak_rss_kib": usage_after.ru_maxrss},
              "source_volume_after": volume(ROOT), "evidence_volume_after": volume(destination),
              "physical_device_acceptance": False}
    result["post_release_signals"] = list(LATE_SIGNALS)
    result["passed"] = (result["exit_code"] == 0 and not result["timed_out"] and not result["wrapper_error"]
                        and not result["interrupted_signal"] and not result["cleanup_signalled"] and not result["post_release_signals"]
                        and report_ok and result["marker_found"] and not result["errors"]
                        and result["source_unchanged"] and result["commit_unchanged"] and result["engine_unchanged"]
                        and result["runtime_unchanged"] and prepared_unchanged
                        and not result["remaining_owned_group"] and not result["remaining_local_engine_pids"])
    write_new(destination / "proof.json", result)
    if LATE_SIGNALS != result["post_release_signals"]:
        write_new(destination / "post-proof-signal.json", {"signals": LATE_SIGNALS,
                  "native_proof_already_written": True, "wrapper_accepted": False})
        print("INTERRUPTED after native proof was retained: " + label, flush=True)
        return 1
    print(("PASS " if result["passed"] else "FAIL ") + label, flush=True)
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
