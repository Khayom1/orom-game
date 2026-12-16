#!/usr/bin/env python3
"""Replay the detached peer course against exact read-only producer runtime files."""
from __future__ import annotations

import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import mkdtemp

ROOT = Path(__file__).resolve().parent
PIN_SCHEMA = "orom.lr127.peer-dynamics-inputs/1"
ENGINE = "4.6.3.stable.official.7d41c59c4"
NATIVE = "4.6.3-stable (official)"
KEYS = [
    "opel_astra_g", "mercedes_s_class_1999", "lada_niva_4x4", "toyota_prado_120",
    "vaz_2107", "vaz_2110", "vaz_2106", "daewoo_nexia",
]
FILES = [
    "chassis/chassis_catalog.gd", "chassis/road_chassis_3d.gd", "powertrain/powertrain.gd",
    "powertrain/powertrain_input.gd", "powertrain/powertrain_output.gd", "powertrain/powertrain_specs.json",
]


def canonical(raw: object) -> bytes:
    return (json.dumps(raw, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()


def stage(lanes: Path) -> tuple[Path, dict, dict]:
    pins = json.loads((ROOT / "input_pins.json").read_bytes())
    if pins.get("schema") != PIN_SCHEMA or set(pins.get("files", {})) != set(FILES):
        raise ValueError("incomplete or expanded exact input runtime set")
    materialized = {}
    for name in FILES:
        file = lanes / name
        if not file.resolve(strict=True).is_relative_to(lanes) or file.is_symlink():
            raise ValueError(f"producer path escaped or was replaced: {name}")
        data = file.read_bytes()
        receipt = pins["files"][name]
        if len(data) != receipt["bytes"] or sha256(data).hexdigest() != receipt["sha256"]:
            raise ValueError(f"producer input lost exact source pin: {name}")
        materialized[name] = data

    runs = ROOT / ".runs"
    runs.mkdir(exist_ok=True)
    workspace = Path(mkdtemp(prefix="peer-", dir=runs))
    for name, data in materialized.items():
        path = workspace / "lanes" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    for name in ("project.godot", "peer_bench.gd"):
        (workspace / name).write_bytes((ROOT / name).read_bytes())
    env = os.environ.copy()
    for key in ("XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME"):
        value = workspace / key.lower()
        value.mkdir()
        env[key] = str(value)
    return workspace, env, pins


def require_rows(rows, label):
    if not isinstance(rows, list) or [x.get("model") for x in rows] != KEYS:
        raise ValueError(f"{label} missing or reordered exact model rows")


def additional_checks(j: dict) -> None:
    if (j.get("schema") != "orom.lr127.peer-dynamics/1" or j.get("engine") != NATIVE
            or j.get("tick_hz") != 60 or j.get("backend") != "JoltPhysicsDirectSpaceState3D"):
        raise ValueError("failed live Jolt 60 Hz witness or official engine pin")
    if j.get("failures") or j.get("checks", 0) < 430:
        raise ValueError("native scenario checks failed or unexpectedly missing")
    require_rows(j["sprint"], "sprint")
    require_rows(j["matched_surfaces"]["turns"], "matched turns")
    require_rows(j["matched_surfaces"]["brake"], "matched braking")
    require_rows(j["directional"], "direction/sign/grade")
    trim_ids = {r["model"]: r["trim_id"] for r in j["sprint"]}
    for r in j["sprint"] + j["matched_surfaces"]["turns"] + j["matched_surfaces"]["brake"] + j["directional"]:
        if r["trim_id"] != trim_ids[r["model"]]:
            raise ValueError(f"trim drift across scenarios: {r['model']}")
    if any(not r["complete_both_metrics"] for r in j["sprint"]):
        raise ValueError("censored 0–100 or quarter-mile crossing")
    if j["controls"]["deliberate_duplicate"]["routing_errors"] <= 30:
        raise ValueError("duplicate torque route falsifier did not discriminate")
    if len(j["clutch_falsifier"]) != 2 or len(j["auto_cruise"]) != 2:
        raise ValueError("missing paired clutch/automatic roll-on control")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--godot", type=Path, required=True, help="official 4.6.3 executable")
    ap.add_argument("--lanes", type=Path, default=ROOT.parent / "lanes", help="read-only pinned lane root")
    ap.add_argument("--compare", type=Path, help="optional canonical receipt for exact same-host comparison")
    args = ap.parse_args()
    try:
        godot = args.godot.resolve(strict=True)
        workspace, env, pins = stage(args.lanes.resolve(strict=True))
        version = subprocess.check_output([godot, "--version"], env=env, text=True, timeout=12).strip()
        if version != ENGINE:
            raise ValueError("wrong Godot executable: " + version)
        proc = subprocess.run([
            godot, "--headless", "--disable-render-loop", "--fixed-fps", "120",
            "--path", workspace, "--script", "peer_bench.gd",
        ], env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=160)
        (workspace / "godot.log").write_text(proc.stdout)
        marker = "PEER_RECEIPT_BEGIN\n"
        if proc.returncode or "ERROR:" in proc.stdout or "WARNING:" in proc.stdout or proc.stdout.count(marker) != 1:
            lines = [q for q in proc.stdout.splitlines() if "PEER_FAIL" in q or "ERROR:" in q]
            raise ValueError(f"native course did not pass ({workspace.name}): " + "; ".join(lines))
        receipt = json.loads(proc.stdout.split(marker, 1)[1])
        additional_checks(receipt)
        receipt["exact_input_runtime"] = pins
        payload = canonical(receipt)
        if args.compare and args.compare.read_bytes() != payload:
            raise ValueError("receipt differs from known same-host frozen result")
        sys.stdout.buffer.write(payload)
    except (KeyError, OSError, ValueError, subprocess.SubprocessError) as exc:
        print(f"REFUSED: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
