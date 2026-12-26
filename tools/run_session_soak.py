#!/usr/bin/env python3
"""Run the complete real-time offline day with durable, exact-source evidence.

The duration is intentionally not configurable. A partial/terminated run, an
engine error, altered source or unrequested IP socket cannot become a pass.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import queue
import re
import shutil
import subprocess
import threading
import time
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
DURATION_SECONDS = 1440
PROCESS_DEADLINE_SECONDS = 1590
HEARTBEAT_SECONDS = 5.0
HEARTBEAT_MAX_GAP_SECONDS = 15.0  # Three nominal periods for host scheduling.
MARKER = "OROM_SESSION_SOAK_OK"
ERROR_PATTERN = re.compile(r"SCRIPT ERROR|Parse Error|ERROR:|ObjectDB instances leaked|resources still in use at exit|Segmentation fault|Fatal signal", re.I)


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def write_json(path: Path, value: object) -> None:
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False) + "\n")


def source_inventory(repo: Path, commit: str) -> dict:
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip()
    if head != commit or not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise ValueError("Checkout does not match the required exact source commit")
    status = subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=all"], cwd=repo, text=True)
    if status:
        raise ValueError("The observed checkout is not clean: " + status[:1500])
    tree = subprocess.check_output(["git", "ls-tree", "-rz", "--full-tree", commit], cwd=repo)
    tracked = {}
    for record in tree.split(b"\0"):
        if not record:
            continue
        metadata, name = record.split(b"\t", 1)
        mode, kind, git_blob = metadata.decode().split()
        relative = name.decode()
        path = repo / relative
        if kind != "blob" or mode not in ("100644", "100755") or path.is_symlink():
            raise ValueError("Unsupported source entry: " + relative)
        content = path.read_bytes()
        actual_blob = hashlib.sha1(b"blob " + str(len(content)).encode() + b"\0" + content).hexdigest()
        if actual_blob != git_blob:
            raise ValueError("Tracked source differs from its exact Git blob: " + relative)
        tracked[relative] = {"git_blob": git_blob, "sha256": hashlib.sha256(content).hexdigest(), "bytes": len(content), "mode": mode}
    prepared = {}
    for path in sorted((repo / "assets").rglob("*")):
        if path.is_symlink():
            raise ValueError("Prepared asset path cannot be a symlink: " + str(path.relative_to(repo)))
        if not path.is_file() or path.suffix == ".import":
            continue
        relative = path.relative_to(repo).as_posix()
        if relative in tracked:
            continue
        prepared[relative] = {"sha256": sha256(path), "bytes": path.stat().st_size}
    # Include the pinned native binaries alongside the generated assets.
    for path in sorted((repo / "addons/webrtc_native/lib").glob("*.so")):
        if path.is_symlink() or not path.is_file():
            raise ValueError("Invalid WebRTC library: " + path.name)
        prepared[path.relative_to(repo).as_posix()] = {"sha256": sha256(path), "bytes": path.stat().st_size}
    return {"source_commit": commit, "tracked": tracked, "prepared_assets": prepared}


def native_command(engine: Path, repo: Path) -> list[str]:
    return [str(engine), "--headless", "--verbose", "--audio-driver", "Dummy", "--path", str(repo), "--script", "res://qa/session_soak.gd"]


def owned_ip_sockets(proc: Path) -> list[dict]:
    owned = set()
    for descriptor in (proc / "fd").iterdir():
        try:
            target = os.readlink(descriptor)
        except FileNotFoundError:
            continue  # A native descriptor can retire while the observer reads.
        match = re.fullmatch(r"socket:\[(\d+)\]", target)
        if match:
            owned.add(match.group(1))
    sockets = []
    for protocol in ("tcp", "tcp6", "udp", "udp6"):
        for line in (proc / "net" / protocol).read_text().splitlines()[1:]:
            fields = line.split()
            if len(fields) > 9 and fields[9] in owned:
                sockets.append({"protocol": protocol, "inode": fields[9], "local": fields[1], "remote": fields[2], "state": fields[3]})
    return sockets


def process_observation(pid: int) -> dict:
    proc = Path("/proc") / str(pid)
    values = {}
    for line in (proc / "status").read_text().splitlines():
        key, _, value = line.partition(":")
        if key in ("VmRSS", "VmHWM", "VmSize", "Threads"):
            values[key + ("_kib" if key != "Threads" else "")] = int(value.strip().split()[0])
    return {"pid": pid, "utc": utc_now(), "metrics": values, "owned_ip_sockets": owned_ip_sockets(proc)}


def heartbeat_errors(rows: list[dict], elapsed_seconds: object) -> list[str]:
    """Require actual process observations across the entire normal day.

    Five-second sampling is not packet capture. A scheduling gap over three
    nominal periods rejects coverage instead of silently calling it continuous.
    """
    if not isinstance(elapsed_seconds, (int, float)) or isinstance(elapsed_seconds, bool) or not math.isfinite(elapsed_seconds):
        return ["Native observation duration is not finite"]
    if not isinstance(rows, list) or len(rows) < 2:
        return ["Process heartbeat coverage is missing or truncated"]
    times = []
    pids = set()
    for row in rows:
        if not isinstance(row, dict) or type(row.get("pid")) is not int or row["pid"] <= 0:
            return ["Process heartbeat lacks its actual positive PID"]
        if row.get("owned_ip_sockets") != []:
            return ["An owned IP socket is present or socket observation is missing"]
        metrics = row.get("metrics")
        if not isinstance(metrics, dict) or not all(type(metrics.get(key)) is int and metrics[key] >= 0 for key in ("VmRSS_kib", "VmHWM_kib", "VmSize_kib", "Threads")) or metrics["Threads"] < 1:
            return ["Actual OS memory/thread observations are missing or invalid"]
        tick = row.get("process_elapsed_seconds")
        if not isinstance(tick, (int, float)) or isinstance(tick, bool) or not math.isfinite(tick) or tick < 0:
            return ["Process heartbeat time is not finite and nonnegative"]
        times.append(tick); pids.add(row["pid"])
    if len(pids) != 1:
        return ["Process heartbeat evidence changes native PID"]
    if any(right <= left or right - left > HEARTBEAT_MAX_GAP_SECONDS for left, right in zip(times, times[1:])):
        return ["Process heartbeats are reordered, duplicated or exceed the documented 15-second gap"]
    if times[0] > HEARTBEAT_MAX_GAP_SECONDS or times[-1] < max(DURATION_SECONDS, elapsed_seconds) - HEARTBEAT_MAX_GAP_SECONDS:
        return ["Process heartbeats do not span the required complete day"]
    return []


def acceptance_errors(native: dict, raw_log: str, exit_code: int | None, source_stable: bool,
                      engine_stable: bool, heartbeat_rows: list[dict], observer_error: str) -> list[str]:
    errors = []
    if observer_error:
        errors.append(observer_error)
    if exit_code != 0:
        errors.append(f"Native process did not exit cleanly: {exit_code}")
    if MARKER not in raw_log or ERROR_PATTERN.search(raw_log):
        errors.append("Native success marker missing or a runtime/teardown error was observed")
    if not source_stable or not engine_stable:
        errors.append("Exact source/assets/engine integrity was not preserved")
    if not native.get("completed") or not native.get("passed"):
        errors.append("The native complete-day observer did not pass")
    if native.get("duration_required_seconds") != DURATION_SECONDS or native.get("last", {}).get("elapsed_seconds", 0) < DURATION_SECONDS:
        errors.append("Fewer than 1440 real foreground seconds were observed")
    if native.get("samples_written") != 25 or not native.get("checks") or not all(row.get("passed") is True for row in native.get("checks", [])):
        errors.append("Complete minute observations or native assertions are missing")
    errors.extend(heartbeat_errors(heartbeat_rows, native.get("last", {}).get("elapsed_seconds")))
    if native.get("source_commit") is None:
        errors.append("Native source identity is absent")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("OROM_GODOT", "godot"))
    parser.add_argument("--source-commit", required=True)
    parser.add_argument("--output", type=Path, default=ROOT / "build/soak")
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists() and any(output.iterdir()):
        raise SystemExit("Refusing to overwrite a previous soak run; use a fresh output directory")
    output.mkdir(parents=True, exist_ok=True)
    resolved = shutil.which(args.godot)
    if resolved is None:
        raise SystemExit("Godot executable was not found")
    engine = Path(resolved).resolve()
    proof = {"schema_version": 1, "source_commit": args.source_commit, "started_utc": utc_now(),
             "required_duration_seconds": DURATION_SECONDS, "process_deadline_seconds": PROCESS_DEADLINE_SECONDS,
             "heartbeat_interval_seconds": HEARTBEAT_SECONDS, "heartbeat_max_gap_seconds": HEARTBEAT_MAX_GAP_SECONDS,
             "engine": str(engine), "engine_sha256_expected": ENGINE_SHA256, "passed": False,
             "scope": "Exact-source normal offline headless lifetime observation. No fixed FPS, time acceleration, inspection mode, scripted gameplay, forced autosave, render-performance or physical Android claim. TCP/UDP absence is sampled from this process's owned file descriptors every 5 seconds; it is not a packet-capture proof of never-transient connections."}
    write_json(output / "source-proof.json", proof)
    before = source_inventory(ROOT, args.source_commit)
    write_json(output / "source-before.json", before)
    initial_engine_hash = sha256(engine)
    if initial_engine_hash != ENGINE_SHA256:
        raise SystemExit("Official Godot4.6.3 executable SHA256 does not match")
    command = native_command(engine, ROOT)
    proof.update(command=command, engine_sha256_before=initial_engine_hash,
                 python_harness_sha256=sha256(Path(__file__)), native_harness_sha256=sha256(ROOT / "qa/session_soak.gd"))
    write_json(output / "source-proof.json", proof)
    env = os.environ.copy()
    for kind in ("DATA", "CONFIG", "CACHE"):
        location = output / "userdata" / kind.lower()
        location.mkdir(parents=True, exist_ok=True)
        env["XDG_" + kind + "_HOME"] = str(location)
    env["OROM_SOAK_DIR"] = str(output)
    env["OROM_SOAK_SOURCE"] = args.source_commit
    lines: queue.Queue[str | None] = queue.Queue()
    heartbeat_rows = []
    observer_error = ""
    native = {}
    process = None
    reader = None
    start = time.monotonic()
    last_progress = start
    next_heartbeat = start
    try:
        process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, text=True, errors="replace", bufsize=1)

        def read_output() -> None:
            assert process is not None and process.stdout is not None
            for line in process.stdout:
                lines.put(line)
            lines.put(None)

        reader = threading.Thread(target=read_output, name="orom-soak-log", daemon=True)
        reader.start()
        with (output / "engine.log").open("w") as raw, (output / "process-heartbeats.jsonl").open("w") as heartbeats:
            stream_done = False
            while process.poll() is None or not stream_done:
                try:
                    line = lines.get(timeout=.1)
                except queue.Empty:
                    line = ""
                if line is None:
                    stream_done = True
                elif line:
                    raw.write(line); raw.flush()
                    if "OROM_SOAK_PROGRESS " in line:
                        last_progress = time.monotonic()
                        print(line.rstrip(), flush=True)
                    elif ERROR_PATTERN.search(line):
                        print(line.rstrip(), flush=True)
                        raise RuntimeError("Native runtime error observed: " + line.strip()[:500])
                    elif "OROM_SOAK_INVARIANT_FAILED" in line:
                        print(line.rstrip(), flush=True)
                now = time.monotonic()
                if process.poll() is None and now >= next_heartbeat:
                    try:
                        heartbeat = process_observation(process.pid)
                    except (OSError, ValueError) as error:
                        if process.poll() is not None:
                            continue
                        raise RuntimeError("Cannot independently observe native process: " + str(error)) from error
                    heartbeat["process_elapsed_seconds"] = now - start
                    heartbeat_rows.append(heartbeat)
                    heartbeats.write(json.dumps(heartbeat, allow_nan=False) + "\n"); heartbeats.flush()
                    next_heartbeat = now + HEARTBEAT_SECONDS
                    if heartbeat["owned_ip_sockets"]:
                        raise RuntimeError("Unrequested process-owned TCP/UDP socket observed")
                if now - start > PROCESS_DEADLINE_SECONDS:
                    raise TimeoutError("Bounded full-day native process deadline exceeded")
                if now - start > 120 and now - last_progress > 100:
                    raise TimeoutError("Durable minute progress stopped for over 100 seconds")
            process.wait(timeout=5)
            reader.join(timeout=5)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        observer_error = type(error).__name__ + ": " + str(error)
        print("OROM_SOAK_OBSERVER_ERROR " + observer_error, flush=True)
    finally:
        if process is not None and process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill(); process.wait(timeout=5)
        if reader is not None:
            reader.join(timeout=5)
        # Preserve late shutdown errors even when the outer watchdog stopped
        # reading the pipe. A timeout is still a failure regardless of marker.
        with (output / "engine.log").open("a") as raw:
            while not lines.empty():
                line = lines.get_nowait()
                if line is not None:
                    raw.write(line)
        if process is not None and process.stdout is not None:
            process.stdout.close()
    source_stable = False
    engine_stable = False
    try:
        after = source_inventory(ROOT, args.source_commit)
        write_json(output / "source-after.json", after)
        source_stable = before == after
        proof["engine_sha256_after"] = sha256(engine)
        engine_stable = proof["engine_sha256_after"] == initial_engine_hash == ENGINE_SHA256
        if (output / "session-soak.json").exists():
            native = json.loads((output / "session-soak.json").read_text(), parse_constant=lambda value: (_ for _ in ()).throw(ValueError("NonfiniteJSON: " + value)))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        observer_error += " Final integrity: " + str(error)
    raw_log = (output / "engine.log").read_text()
    exit_code = process.returncode if process is not None else None
    errors = acceptance_errors(native, raw_log, exit_code, source_stable, engine_stable, heartbeat_rows, observer_error)
    if native.get("source_commit") != args.source_commit:
        errors.append("Native report differs from the exact selected commit")
    observations_path = output / "observations.jsonl"
    try:
        observations = [json.loads(line) for line in observations_path.read_text().splitlines()]
        if [row.get("minute") for row in observations] != list(range(25)):
            errors.append("Actual JSONL does not contain every minute 0 through 24 exactly once")
        if not observations or any(row.get("invariant_failures") for row in observations):
            errors.append("Actual durable observations are absent or record invariant failures")
    except (OSError, ValueError) as error:
        errors.append("Cannot verify durable observations: " + str(error))
    proof.update(passed=not errors, completed_utc=utc_now(), process_wall_seconds=time.monotonic() - start,
                 process_exit_code=exit_code, source_stable=source_stable, engine_stable=engine_stable,
                 observed_heartbeats=len(heartbeat_rows), observer_errors=errors, physical_android=False,
                 raw_log_sha256=sha256(output / "engine.log"),
                 native_report_sha256=sha256(output / "session-soak.json") if native else None,
                 process_heartbeats_sha256=sha256(output / "process-heartbeats.jsonl") if (output / "process-heartbeats.jsonl").exists() else None,
                 observations_sha256=sha256(observations_path) if observations_path.exists() else None)
    write_json(output / "source-proof.json", proof)
    print(json.dumps({"passed": proof["passed"], "source_commit": args.source_commit, "errors": errors, "process_wall_seconds": proof["process_wall_seconds"], "report": str(output / "source-proof.json")}), flush=True)
    print("OROM_OFFLINE_SOAK_OK" if proof["passed"] else "OROM_OFFLINE_SOAK_FAILED", flush=True)
    return int(not proof["passed"])


if __name__ == "__main__":
    raise SystemExit(main())
