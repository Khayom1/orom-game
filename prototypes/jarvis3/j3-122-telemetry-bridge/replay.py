#!/usr/bin/env python3
"""Offline replay and optional fresh native captures, using immutable LR-119 blobs."""
from __future__ import annotations

import argparse
import dataclasses
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import types

from telemetry import HEADER, MAX_BYTES, Rejected, adapt, observe, require

HERE = Path(__file__).resolve().parent
SLUG = "j3-122-telemetry-bridge"
DOCS = HERE.parents[2] / "docs" / "evidence" / "jarvis3" / SLUG
PHYSICS = "07144e70a89254677a387ec56243a34cfd677509"
CONDITION = "d1b37f195c881225d904aa9166df660dc6d450f8"
ENGINE = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
BLOBS = {
    "project.godot": "22f2f45018cf3c87b4087e0adb352f85c0674f8313c0880ce58350e59a084c4b",
    "vehicle_body.gd": "5cb85aa858d955cc3c7f14362c8dd7bd3f6a8cb2b356ed81830611b296b80f59",
    "vehicle_spec.gd": "43a5f783e82462e2b213d1373f928d0d5e9467828232390a70c70e80f693fce3",
    "vehicle_condition.py": "d719f5c9ee4d157c95a79b63a20bf4a035caba2938f8f27846391e66069303d1",
}


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(obj):
    return (json.dumps(obj, sort_keys=True, indent=2, allow_nan=False) + "\n").encode()


def read_bounded(path):
    with path.open("rb") as fp:
        data = fp.read(MAX_BYTES + 1)
    require(0 < len(data) <= MAX_BYTES, "file size")
    return data


def sources(repo):
    files = {}
    for name, digest in BLOBS.items():
        lane, pin = ("condition", CONDITION) if name.endswith(".py") else ("physics", PHYSICS)
        path = f"prototypes/jarvis3/j3-119-vehicle-{lane}/{name}"
        raw = subprocess.run(
            ["git", "--no-replace-objects", "--git-dir", str(repo), "cat-file", "blob", f"{pin}:{path}"],
            capture_output=True, timeout=12, check=True, env={**os.environ, "GIT_NO_LAZY_FETCH": "1"},
        ).stdout
        require(sha(raw) == digest, "pinned blob mismatch: " + name)
        files[name] = raw
    return files


def condition_module(raw):
    require(sha(raw) == BLOBS["vehicle_condition.py"], "unverified condition module")
    name = "_j3_lr122_pinned_condition"
    module = types.ModuleType(name)
    sys.modules[name] = module  # dataclasses resolves annotations by module name
    try:
        exec(compile(raw, "pinned_vehicle_condition.py", "exec"), module.__dict__)
    finally:
        del sys.modules[name]
    return module


def evaluate(raw, model):
    measured = adapt(raw)
    sample = measured["condition_sample"]
    typed = model.Sample.from_mapping(sample)
    prior = model.new_state(HEADER["vehicle_id"], HEADER["profile"])
    before = model.dump_state(prior)
    applied = model.advance(prior, sample)
    state = applied["state"]
    require(model.dump_state(prior) == before and model.advance(prior, typed) == applied,
            "nonrepeatable transition or changed input")
    require(state["odometer_m"] == sample["distance_m"] and state["last_sample_id"] == 1
            and not any(applied["impact_loss"].values()) and not applied["severe_impact"],
            "unexpected condition effect")
    try:
        model.advance(state, sample)
    except model.ConditionError as error:
        require("sample_id" in str(error), "unexpected duplicate denial")
    else:
        raise Rejected("duplicate condition replay accepted")
    return {
        "telemetry": measured,
        "condition": {
            "normalized_sample": dataclasses.asdict(typed),
            "prior_state_sha256": sha(before.encode()),
            "state_sha256": sha(model.dump_state(state).encode()),
            "odometer_m": state["odometer_m"], "fuel_burned_ml": applied["fuel_burned_ml"],
            "wear_remainder": state["wear_remainder"], "impact_loss": applied["impact_loss"],
            "duplicate_denied": True,
        },
    }


def engine_checked(binary):
    with binary.open("rb") as fp:
        require(hashlib.file_digest(fp, "sha256").hexdigest() == ENGINE_SHA256, "wrong engine digest")
    with tempfile.TemporaryDirectory(prefix="j3-122-version-") as work:
        version = subprocess.run([str(binary), "--version"], timeout=10, text=True, check=True,
                                 env=engine_env(work), cwd=work, capture_output=True)
    require(version.stdout.strip() == ENGINE and not version.stderr, "wrong engine version")


def engine_env(work):
    env = {"HOME": work, "GODOT_SILENCE_ROOT_WARNING": "1", "LANG": "C.UTF-8"}
    env.update({f"XDG_{name}_HOME": str(Path(work) / name.lower()) for name in ("DATA", "CONFIG", "CACHE")})
    return env


def capture(binary, files, case):
    with tempfile.TemporaryDirectory(prefix="j3-122-trace-") as work:
        folder = Path(work)
        for name in ("project.godot", "vehicle_body.gd", "vehicle_spec.gd"):
            (folder / name).write_bytes(files[name])
        for name in ("capture.gd", "probe.gd"):
            (folder / name).write_bytes((HERE / name).read_bytes())
        env = engine_env(work)
        result = subprocess.run(
            [str(binary), "--headless", "--fixed-fps", "120", "--path", work,
             "-s", "res://capture.gd", "--", case], cwd=folder, env=env,
            capture_output=True, timeout=30,
        )
        require(result.returncode == 0 and not result.stderr and b"ERROR" not in result.stdout,
                "native fixture error: " + (result.stdout + result.stderr)[:800].decode(errors="replace"))
        data = read_bounded(folder / "trace.json")
        require(observe(data)["case"] == case, "wrong fixture")
        return data


def fresh(binary, files):
    engine_checked(binary)
    pair = {}
    for case in ("return", "wall"):
        raw = capture(binary, files, case)
        require(capture(binary, files, case) == raw, "native trace mismatch: " + case)
        pair[case] = raw
    return pair["return"], pair["wall"]


def wall_control(raw):
    seen = observe(raw)
    require(seen["case"] == "wall", "not a wall trace")
    hits = seen["chassis_contact_frames"]
    require(hits, "wall control did not collide")
    try:
        adapt(raw)
    except Rejected as error:
        require(str(error).startswith("collision:"), "wrong reason for wall denial")
    else:
        raise Rejected("wall yielded sample")
    return {"case": "wall", "trace_sha256": sha(raw), "trace_bytes": len(raw), "contact_frames": len(hits),
            "first_contact_frame": hits[0], "last_contact_frame": hits[-1], "sample_emitted": False}


def receipt(raw, wall, model):
    result = evaluate(raw, model)
    m = result["telemetry"]
    require(m["path_um"] > m["net_displacement_um"] > 0 and m["reverse_throttle_input_um"] > 0
            and 0 < m["hard_brake_input_um"] < m["brake_input_um"] < m["path_um"]
            and m["brake_input_um"] + m["throttle_input_um"] == m["path_um"],
            "fixture lost reverse, soft brake or hard brake coverage")
    return {"schema": "orom.j3.telemetry-evidence.v1", "physics_commit": PHYSICS,
            "condition_commit": CONDITION, "input_sha256": BLOBS, "engine": ENGINE,
            "engine_sha256": ENGINE_SHA256, "fresh_processes_per_case": 2,
            "source_sha256": {name: sha((HERE / name).read_bytes()) for name in
                              ("probe.gd", "capture.gd", "telemetry.py", "replay.py")},
            "trace_sha256": sha(raw), "trace_bytes": len(raw), "negative_control": wall_control(wall),
            "scope": "synthetic pickup only; no stock physics, save mutation or game telemetry",
            **result}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-dir", required=True, type=Path)
    parser.add_argument("--godot", type=Path, help="also recapture both cases twice")
    parser.add_argument("--emit", action="store_true", help="explicitly write fresh evidence here")
    arg = parser.parse_args()
    if arg.emit and not arg.godot:
        parser.error("--emit requires --godot")
    files = sources(arg.git_dir.resolve())
    model = condition_module(files["vehicle_condition.py"])
    trace_file, proof_file, wall_file = DOCS / "trace.json", DOCS / "receipt.json", DOCS / "wall.json"
    if arg.godot:
        raw, wall = fresh(arg.godot.resolve(), files)
    else:
        raw = read_bounded(trace_file)
        wall = read_bounded(wall_file)
    proof = receipt(raw, wall, model)
    if arg.emit:
        DOCS.mkdir(parents=True, exist_ok=True)
        trace_file.write_bytes(raw)
        wall_file.write_bytes(wall)
        proof_file.write_bytes(encoded(proof))
    require(raw == read_bounded(trace_file) and wall == read_bounded(wall_file)
            and encoded(proof) == read_bounded(proof_file),
            "trace or receipt mismatch")
    print("PASS", "four fresh captures" if arg.godot else "both stored traces", sha(raw))
    print(json.dumps(proof["telemetry"], sort_keys=True))


if __name__ == "__main__":
    main()
