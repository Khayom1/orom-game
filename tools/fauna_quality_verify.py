#!/usr/bin/env python3
"""Run selected original/scoped Fauna gates and preserve source-bound evidence.

This does not replace or modify the project's Android/full acceptance workflow.
Each attempt has a new directory, raw logs, command/exit/timeout records, exact
runtime source hashes, and fresh test outputs. Fixed simulation is only used by
the deterministic motion/navigation fixtures, never by performance/audio.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
BAD_LOG = re.compile(r"SCRIPT ERROR|Parse Error|ERROR:|ObjectDB instances leaked|resources still in use|\bFAIL\b")


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_hashes() -> dict[str, str]:
    paths = [p for folder in ("game", "shaders", "assets/rural_fauna", "assets/audio/fauna")
             for p in (ROOT / folder).rglob("*") if p.is_file() and p.suffix not in (".import", ".uid")]
    return {str(p.relative_to(ROOT)): sha(p) for p in sorted(paths)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--only", required=True, help="comma-separated gate names")
    parser.add_argument("--label", required=True, help="new evidence directory name")
    args = parser.parse_args()
    if not re.fullmatch(r"[a-zA-Z0-9_-]+", args.label):
        parser.error("label must use letters, digits, underscore or hyphen")
    engine = Path(args.godot).resolve()
    if sha(engine) != ENGINE_SHA:
        raise SystemExit("Refusing a different/corrupt acceptance engine")
    native = [str(engine), "--headless", "--path", str(ROOT), "--script"]
    gates: dict[str, tuple[list[str], int, str, list[str]]] = {
        "fauna": (native + ["res://qa/rural_fauna_test.gd"], 150, "OROM_RURAL_FAUNA_OK", ["build/rural-fauna.json"]),
        "world": (native + ["res://qa/rural_fauna_world_test.gd"], 150, "OROM_RURAL_FAUNA_WORLD_OK", ["build/rural-fauna-world.json"]),
        "motion": (native + ["res://qa/fauna_quality_motion_test.gd", "--fixed-fps", "60"], 90, "OROM_FAUNA_QUALITY_MOTION_OK", ["build/fauna-quality-motion.json"]),
        "flee": (native + ["res://qa/fauna_quality_flee_test.gd", "--fixed-fps", "24"], 90, "OROM_FAUNA_QUALITY_FLEE_OK", ["build/fauna-quality-flee.json"]),
        "turn": (native + ["res://qa/fauna_quality_turn_test.gd", "--fixed-fps", "15"], 90, "OROM_FAUNA_QUALITY_TURN_OK", ["build/fauna-quality-turn.json"]),
        "recovery": (native + ["res://qa/fauna_quality_recovery_test.gd", "--fixed-fps", "60"], 90, "OROM_FAUNA_QUALITY_RECOVERY_OK", ["build/fauna-quality-recovery.json"]),
        "behavior": (native + ["res://qa/fauna_quality_behavior_test.gd", "--fixed-fps", "60"], 90, "OROM_FAUNA_QUALITY_BEHAVIOR_OK", ["build/fauna-quality-behavior.json"]),
        "lifecycle": (native + ["res://qa/fauna_quality_lifecycle_test.gd", "--fixed-fps", "60"], 90, "OROM_FAUNA_QUALITY_LIFECYCLE_OK", ["build/fauna-quality-lifecycle.json"]),
        "audio": (native + ["res://qa/fauna_quality_audio_test.gd"], 120, "OROM_FAUNA_QUALITY_AUDIO_OK", ["build/fauna-quality-audio"]),
        "cold-save": ([sys.executable, "tools/test_world_save.py", "--godot", str(engine)], 310, "OROM_WORLD_COLD_SAVE_OK", ["build/world-save.json", "build/world-save-write.json", "build/world-save-read.json", "build/world-save-write.log", "build/world-save-read.log"]),
        "session-save": (native + ["res://qa/world_save_session_test.gd"], 150, "OROM_WORLD_SAVE_SESSION_OK", ["build/world-save-session.json"]),
        "lan": ([sys.executable, "tools/test_rural_lan.py", "--godot", str(engine)], 280, "OROM_RURAL_LAN_OK", ["build/rural-lan"]),
        "python": ([sys.executable, "-m", "unittest", "discover", "-s", "tests", "-v"], 150, "\nOK", []),
    }
    for name in ("phone", "settlement", "rural", "rural_vehicle", "rural_fauna"):
        gates[name + "-assets"] = ([sys.executable, f"tools/{name}_assets.py", "--check"], 90, "_ASSETS_OK", [])
    gates["audio-assets"] = ([sys.executable, "tools/fauna_quality_audio.py", "--check"], 90, "FAUNA", [])
    names = args.only.split(",")
    if any(name not in gates for name in names):
        parser.error("available gates: " + ",".join(gates))
    dest = ROOT / "build/fauna-quality-verification" / args.label
    dest.mkdir(parents=True, exist_ok=False)
    before = source_hashes()
    report = {"label": args.label, "engine_sha256": sha(engine), "source_before": before,
              "git_head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
              "dirty_status": subprocess.check_output(["git", "status", "--short"], cwd=ROOT, text=True),
              "scope": "Scoped local proof; full integrated Android, real handset FPS and subjective audio remain separate", "gates": []}
    for name in names:
        command, timeout, marker, outputs = gates[name]
        started = time.time()
        log_path = dest / (name + ".log")
        timed_out = False
        with log_path.open("w") as log:
            try:
                result = subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, timeout=timeout, check=False)
                code = result.returncode
            except subprocess.TimeoutExpired:
                code = 124
                timed_out = True
        text = log_path.read_text(errors="replace")
        copied = {}
        for item in outputs:
            path = ROOT / item
            candidates = list(path.rglob("*")) if path.is_dir() else [path]
            for source in candidates:
                if not source.is_file() or source.stat().st_mtime < started:
                    continue
                target = dest / name / source.relative_to(ROOT / "build")
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, target)
                copied[str(target.relative_to(dest))] = sha(target)
        gate = {"name": name, "command": command, "timeout_s": timeout, "exit_code": code,
                "timed_out": timed_out, "elapsed_wall_s": time.time() - started,
                "marker_found": marker in text, "error_or_fail_log": bool(BAD_LOG.search(text)),
                "log_sha256": sha(log_path), "fresh_outputs": copied}
        gate["passed"] = code == 0 and gate["marker_found"] and not gate["error_or_fail_log"]
        report["gates"].append(gate)
        (dest / "receipt.json").write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps({key: gate[key] for key in ("name", "passed", "exit_code", "elapsed_wall_s", "error_or_fail_log")}), flush=True)
    report["source_after"] = source_hashes()
    report["engine_after_sha256"] = sha(engine)
    report["runtime_source_unchanged"] = before == report["source_after"]
    report["passed"] = all(g["passed"] for g in report["gates"]) and report["runtime_source_unchanged"] and sha(engine) == ENGINE_SHA
    (dest / "receipt.json").write_text(json.dumps(report, indent=2) + "\n")
    print("FAUNA_SCOPED_VERIFICATION", "PASS" if report["passed"] else "FAIL", dest, flush=True)
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
