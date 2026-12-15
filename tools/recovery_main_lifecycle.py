#!/usr/bin/env python3
"""Run the unchanged new timing observer against old/fixed Main bytes.

This is a notification/clock regression, not a device or renderer benchmark.
The borrowed asset view is read-only and never imported by this controller.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--baseline-commit", required=True,
                        help="Exact original Main commit, never the potentially corrected checkout HEAD")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    project = args.project.resolve()
    engine_hash = digest(args.engine.read_bytes())
    if engine_hash != "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3":
        raise ValueError("The verified official Godot4.6.3 executable is required")
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=project, text=True).strip()
    target = project / "game/main.gd"
    if target.is_symlink():
        raise ValueError("Runtime source must be a private regular file")
    candidate = target.read_bytes()
    baseline = args.baseline_commit
    if len(baseline) != 40 or any(char not in "0123456789abcdef" for char in baseline):
        raise ValueError("A full original-source commit SHA is required")
    original = subprocess.check_output(["git", "show", baseline + ":game/main.gd"], cwd=project)
    observer = project / "qa/frame_timing_test.gd"
    observer_hash = digest(observer.read_bytes())
    out = args.output.resolve()
    if out.exists():
        raise ValueError("Evidence output must be new; do not overwrite an earlier result")
    out.mkdir(parents=True)
    controller_hash = digest(Path(__file__).read_bytes())
    entries = []
    restored = False
    try:
        for label, source in [("before", original), ("candidate", candidate)]:
            target.write_bytes(source)
            directory = out / label
            directory.mkdir(exist_ok=True)
            env = dict(os.environ)
            for key, relative in [("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")]:
                path = directory / relative
                path.mkdir(exist_ok=True)
                env[key] = str(path)
            command = [str(args.engine), "--headless", "--path", str(project), "--audio-driver", "Dummy", "--script", "res://qa/frame_timing_test.gd"]
            report = project / "build/frame-timing.json"
            if report.exists():
                report.unlink()
            began = time.monotonic()
            started = datetime.now(timezone.utc).isoformat()
            timeout = False
            with (directory / "engine.log").open("wb") as log:
                try:
                    result = subprocess.run(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=90)
                    return_code = result.returncode
                except subprocess.TimeoutExpired:
                    timeout = True
                    return_code = None
            value = json.loads(report.read_text()) if report.is_file() else None
            if report.is_file():
                (directory / "frame-timing.json").write_bytes(report.read_bytes())
            row = {"label": label, "command": command, "source_sha256": digest(source), "observer_sha256": observer_hash,
                   "started_utc": started, "finished_utc": datetime.now(timezone.utc).isoformat(),
                   "exit_code": return_code, "timed_out": timeout, "wall_seconds": time.monotonic() - began,
                   "report": value, "source_unchanged": target.read_bytes() == source and digest(observer.read_bytes()) == observer_hash,
                   "log_sha256": digest((directory / "engine.log").read_bytes()),
                   "engine_error_lines": [line for line in (directory / "engine.log").read_text(errors="replace").splitlines()
                       if any(term in line for term in ("SCRIPT ERROR:", "ERROR:", "WARNING:", "instances leaked", "resources still in use"))]}
            entries.append(row)
            print(json.dumps({key: val for key, val in row.items() if key not in ["report", "command"]}), flush=True)
    finally:
        try:
            target.write_bytes(candidate)
            restored = target.read_bytes() == candidate
        finally:
            receipt = {"base_commit": head, "original_commit": baseline, "engine_sha256": engine_hash,
                       "engine_sha256_after": digest(args.engine.read_bytes()),
                       "controller_sha256_before": controller_hash,
                       "controller_sha256_after": digest(Path(__file__).read_bytes()),
                       "candidate_restored": restored, "entries": entries,
                       "scope": "Actual assembled Main, original five clock assertions plus both interleaved application lifecycle orders; injected notifications, no OS/device/performance claim."}
            (out / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
    if not restored or receipt["engine_sha256_after"] != engine_hash or receipt["controller_sha256_after"] != controller_hash:
        raise RuntimeError("Candidate restoration failed; isolate this checkout")
    if not entries or any(not entry["source_unchanged"] for entry in entries):
        raise RuntimeError("Source changed during the comparison")
    result = entries[-1]
    if result["exit_code"] != 0 or result["engine_error_lines"] or not result["report"] or not result["report"].get("passed"):
        raise RuntimeError("Candidate native lifecycle regression has not passed")


if __name__ == "__main__":
    main()
