#!/usr/bin/env python3
"""Compare the same actual-rig observer against original and corrected poses.

Uses ordinary headless runtime with verified immutable imported inputs. Never
runs an editor/import/export, changes a wheel anchor, or treats this as footage.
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

ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
RUNTIME = ("game/character_visual.gd", "game/resident_activity.gd", "game/rural_carry_visual.gd")


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--baseline-commit", required=True, help="Exact original Git commit; never silently use the corrected checkout HEAD")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    project, output = args.project.resolve(), args.output.resolve()
    if output.exists():
        raise ValueError("Evidence output must be new; previous failures are retained")
    engine_hash = digest(args.engine.read_bytes())
    if engine_hash != ENGINE_SHA:
        raise ValueError("Exact official Godot4.6.3 executable required")
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=project, text=True).strip()
    if any((project/name).is_symlink() for name in RUNTIME):
        raise ValueError("Runtime sources must be private regular files")
    candidate = {name: (project/name).read_bytes() for name in RUNTIME}
    baseline = args.baseline_commit
    if len(baseline)!=40 or any(char not in "0123456789abcdef" for char in baseline):
        raise ValueError("A full original-source commit SHA is required")
    original = {name: subprocess.check_output(["git", "show", baseline+":"+name], cwd=project) for name in RUNTIME}
    observer = project/"qa/steering_quality_contacts.gd"
    observer_hash = digest(observer.read_bytes())
    controller_hash = digest(Path(__file__).read_bytes())
    output.mkdir(parents=True)
    entries = []
    restored = False
    try:
        for label, sources in [("before", original), ("candidate", candidate)]:
            for name, data in sources.items():
                (project/name).write_bytes(data)
            folder = output/label
            folder.mkdir()
            env = dict(os.environ)
            for key, part in [("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")]:
                (folder/part).mkdir()
                env[key] = str(folder/part)
            command = [str(args.engine), "--headless", "--path", str(project), "--audio-driver", "Dummy", "--script", "res://qa/steering_quality_contacts.gd"]
            report = project/"build/steering-quality-contacts.json"
            report.unlink(missing_ok=True)
            started = datetime.now(timezone.utc).isoformat()
            began = time.monotonic()
            timed_out = False
            with (folder/"engine.log").open("wb") as log:
                try:
                    result = subprocess.run(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=90)
                    code = result.returncode
                except subprocess.TimeoutExpired:
                    code = None
                    timed_out = True
            value = json.loads(report.read_text()) if report.is_file() else None
            if report.is_file():
                (folder/report.name).write_bytes(report.read_bytes())
            row = {"label": label, "command": command, "started_utc": started,
                   "finished_utc": datetime.now(timezone.utc).isoformat(), "wall_seconds": time.monotonic()-began,
                   "exit_code": code, "timed_out": timed_out, "report": value,
                   "source_hashes": {name: digest(data) for name, data in sources.items()},
                   "observer_sha256": observer_hash,
                   "source_unchanged": all((project/name).read_bytes()==data for name, data in sources.items()) and digest(observer.read_bytes())==observer_hash,
                   "log_sha256": digest((folder/"engine.log").read_bytes()),
                   "engine_error_lines": [line for line in (folder/"engine.log").read_text(errors="replace").splitlines() if any(word in line for word in ("SCRIPT ERROR:", "ERROR:", "WARNING:", "instances leaked", "resources still in use"))]}
            entries.append(row)
            print(json.dumps({key: val for key, val in row.items() if key not in ("report", "command", "engine_error_lines")}), flush=True)
    finally:
        try:
            for name, data in candidate.items():
                (project/name).write_bytes(data)
            restored = all((project/name).read_bytes()==data for name, data in candidate.items())
        finally:
            receipt = {"candidate_base_commit": head, "original_commit": baseline, "engine_sha256": engine_hash,
                "engine_sha256_after": digest(args.engine.read_bytes()),
                "controller_sha256_before": controller_hash,
                "controller_sha256_after": digest(Path(__file__).read_bytes()),
                "candidate_restored": restored, "entries": entries,
                "scope": "Same actual imported player/resident rig, fixed production seat/wheel anchors and native pose-copy/length/contact assertions. Frozen-pose evidence; driving footage, visual cockpit clearance, Android and performance are separate acceptance."}
            (output/"receipt.json").write_text(json.dumps(receipt, indent=2)+"\n")
    if not restored or any(not row["source_unchanged"] for row in entries) or receipt["engine_sha256_after"] != engine_hash or receipt["controller_sha256_after"] != controller_hash:
        raise RuntimeError("Source preservation failed; quarantine this checkout")
    if len(entries)!=2 or entries[-1]["exit_code"]!=0 or entries[-1]["engine_error_lines"] or not entries[-1]["report"] or not entries[-1]["report"].get("passed"):
        raise RuntimeError("Corrected steering pose has not passed actual rig checks")


if __name__ == "__main__":
    main()
