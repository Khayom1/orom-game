#!/usr/bin/env python3
"""Collect and compare local synthetic input receipts, never device performance."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
DRIVER = HERE / "input_workload.gd"
SCHEMA = "orom.lr121.native-touch-headless.v1"
SCOPE = "synthetic native input dispatch and intent drain; elapsed microseconds only"
DEFAULT_SEED = 1214103
PROFILE = {"warmup_blocks": 3, "blocks": 12, "rounds_per_block": 24, "drag_steps_per_round": 8}
FIXTURE = {
    "native_touch_input.gd": "012d5b5803eec73c8aae2dec0437a6fc555f7093daadcecac05eae217f66147b",
    "project.godot": "574cf88cf94f7cb2eda7112912bf9bf32424c0e8eb0dfbe45955adc238c64cf2",
    "touch_lab.gd": "e67a831f86ed15e3a15231940cbe260f16b7d070f5290cccc4d65447698317ce",
    "touch_lab.tscn": "33216cc1145b0d66a0f4ac8f0c92146b775ee9676b6dfd9c19f82cc7f7ee347e",
    "touch_router.gd": "19db74d9aee0ccf43eb726c21d4a6793e3152e9e16763c6e1cc945c762c7b120",
}
IDENTITY = ("engine", "host_class", "fixture", "driver_sha256", "workload")
HEX = re.compile(r"[0-9a-f]{64}\Z")
ENGINE = re.compile(r"4\.[A-Za-z0-9._-]{1,95}\Z")
MARKER = "LR121_INPUT_SAMPLE "


class ReceiptError(ValueError):
    pass


def require(ok, message):
    if not ok:
        raise ReceiptError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("utf-8")


def checksum(path):
    with open(path, "rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def exact_keys(obj, keys, name):
    require(isinstance(obj, dict) and set(obj) == set(keys), f"invalid {name} keys")


def good_hex(value):
    return isinstance(value, str) and HEX.fullmatch(value) is not None


def no_duplicates(items):
    obj = {}
    for key, value in items:
        require(key not in obj, f"duplicate key: {key}")
        obj[key] = value
    return obj


def decode(data):
    def deny_constant(value):
        raise ReceiptError(f"invalid constant: {value}")
    return json.loads(data, object_pairs_hook=no_duplicates, parse_constant=deny_constant)


def identify_fixture(path):
    parts = {}
    for name, pin in FIXTURE.items():
        file = path / name
        require(not file.is_symlink() and file.is_file(), f"fixture is missing regular file {name}")
        require(file.stat().st_size <= 64 * 1024, f"fixture file exceeds 64 KiB: {name}")
        parts[name] = file.read_bytes()
        require(sha(parts[name]) == pin, f"fixture SHA-256 mismatch: {name}")
    return parts


def expected_counts(seed):
    """Independent checked arithmetic. Advances the same integer LCG through warmup."""
    require(type(seed) is int and 1 <= seed <= 2147483647, "seed out of range")
    warm = PROFILE["warmup_blocks"] * PROFILE["rounds_per_block"]
    rounds = PROFILE["blocks"] * PROFILE["rounds_per_block"]
    jumps = contexts = 0
    word = seed
    for i in range(warm + rounds):
        word = (word * 1664525 + 1013904223) & 0xFFFFFFFF
        if i >= warm:
            jumps += not bool(word & 512)
            contexts += not bool(word & 16)
    return {
        "rounds": rounds, "touch_down": 5 * rounds, "touch_end": 5 * rounds,
        "drags": 24 * rounds, "duplicate_down": rounds, "unknown_drag": 8 * rounds,
        "late_up": rounds, "claimed_roles": 3 * rounds + contexts,
        "walk_or_run_samples": 6 * rounds, "run_samples": 3 * rounds,
        "look_samples": 8 * rounds, "jump_taps": jumps, "context_taps": contexts,
    }


def timings(samples):
    require(isinstance(samples, list) and len(samples) == PROFILE["blocks"], "incorrect sample block count")
    require(all(type(x) is int and 0 < x <= 45_000_000 for x in samples), "invalid elapsed sample")
    ordered = sorted(samples)
    n = len(ordered)
    return {
        "min": ordered[0], "p50": ordered[(50 * n + 99) // 100 - 1],
        "p95": ordered[(95 * n + 99) // 100 - 1], "max": ordered[-1], "sum": sum(ordered),
    }


def validate(receipt):
    exact_keys(receipt, (*IDENTITY, "schema", "scope", "controls", "block_usec", "summary_usec"), "receipt")
    require(receipt["schema"] == SCHEMA and receipt["scope"] == SCOPE, "unsupported receipt schema/scope")
    engine = receipt["engine"]
    exact_keys(engine, ("version", "sha256"), "engine")
    require(isinstance(engine["version"], str) and ENGINE.fullmatch(engine["version"]) and good_hex(engine["sha256"]), "invalid engine identification")
    require(isinstance(receipt["host_class"], str) and re.fullmatch(r"[A-Za-z0-9_.-]{1,30}/[A-Za-z0-9_.-]{1,30}", receipt["host_class"]), "invalid coarse host class")
    fixture = receipt["fixture"]
    exact_keys(fixture, ("sha256", "files"), "fixture")
    exact_keys(fixture["files"], FIXTURE, "fixture files")
    require(all(good_hex(value) for value in fixture["files"].values()), "invalid fixture file checksum")
    require(fixture["sha256"] == sha(canonical(fixture["files"])), "fixture receipt digest mismatch")
    require(good_hex(receipt["driver_sha256"]), "invalid driver checksum")
    workload = receipt["workload"]
    exact_keys(workload, ("seed", *PROFILE), "workload")
    require(all(type(workload[k]) is int and workload[k] == value for k, value in PROFILE.items()), "unsupported workload parameters")
    controls = expected_counts(workload["seed"])
    exact_keys(receipt["controls"], controls, "control")
    require(all(type(receipt["controls"][k]) is int and receipt["controls"][k] == v for k, v in controls.items()), "native controls do not match the expected count witness")
    summary = timings(receipt["block_usec"])
    exact_keys(receipt["summary_usec"], summary, "summary")
    require(all(type(receipt["summary_usec"][k]) is int and receipt["summary_usec"][k] == v for k, v in summary.items()), "timing summary does not match raw samples")
    return receipt


def compare(left, right):
    validate(left)
    validate(right)
    changes = [name for name in IDENTITY if left[name] != right[name]]
    if changes:
        return {"status": "NONCOMPARABLE", "different_inputs": changes, "performance_gate": False}
    base = left["summary_usec"]
    candidate = right["summary_usec"]
    return {
        "status": "MATCHING_DECLARED_INPUTS", "performance_gate": False,
        "baseline_usec": base, "candidate_usec": candidate,
        "candidate_minus_baseline_usec": {key: candidate[key] - base[key] for key in base},
    }


def call(argv, env):
    process = subprocess.run(argv, env=env, capture_output=True, text=True, timeout=45, check=False)
    output = process.stdout + process.stderr
    require(not process.returncode and not re.search(r"(?m)^\s*(?:(?:SCRIPT |USER )?ERROR:|FAILED:)", output),
            "Godot invocation did not complete cleanly:\n" + output[-4000:])
    return process.stdout


def collect(fixture_dir, engine_command, seed):
    expected_counts(seed)
    parts = identify_fixture(fixture_dir)
    executable = shutil.which(engine_command)
    require(executable is not None, "existing Godot executable required; no download attempted")
    binary = Path(executable).resolve(strict=True)
    binary_sha = checksum(binary)
    driver_bytes = DRIVER.read_bytes()
    with tempfile.TemporaryDirectory(prefix="orom-lr121-input-") as tmp:
        scratch = Path(tmp)
        project = scratch / "project"
        project.mkdir()
        env = os.environ.copy()
        for key in ("HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_RUNTIME_DIR"):
            folder = scratch / key.lower()
            folder.mkdir(mode=0o700)
            env[key] = str(folder)
        for name, data in parts.items():
            (project / name).write_bytes(data)
        (project / DRIVER.name).write_bytes(driver_bytes)
        versions = [line for line in call([binary, "--version"], env).splitlines() if ENGINE.fullmatch(line)]
        require(len(versions) == 1, "missing or ambiguous Godot 4 version")
        native = call([binary, "--headless", "--path", project, "--script",
                       "res://input_workload.gd", "--quit-after", "180", "--", str(seed)], env)
    require(checksum(binary) == binary_sha, "Godot executable changed during collection")
    samples = [line[len(MARKER):] for line in native.splitlines() if line.startswith(MARKER)]
    require(len(samples) == 1, "missing or ambiguous native workload completion marker")
    raw = decode(samples[0])
    exact_keys(raw, ("seed", "counts", "block_usec"), "native sample")
    require(type(raw["seed"]) is int and raw["seed"] == seed, "wrong native seed")
    version = versions[0]
    return validate({
        "schema": SCHEMA, "scope": SCOPE, "engine": {"version": version, "sha256": binary_sha},
        "host_class": f"{platform.system()}/{platform.machine()}",
        "fixture": {"sha256": sha(canonical(FIXTURE)), "files": FIXTURE},
        "driver_sha256": sha(driver_bytes), "workload": {**PROFILE, "seed": seed},
        "controls": raw["counts"], "block_usec": raw["block_usec"],
        "summary_usec": timings(raw["block_usec"]),
    })


def read_receipt(path):
    require(path.is_file() and path.stat().st_size <= 65_536, "receipt missing or exceeds 64 KiB")
    return decode(path.read_bytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    run = sub.add_parser("collect")
    run.add_argument("--fixture-dir", type=Path, default=HERE.parent / "lr121-a-native-touch")
    run.add_argument("--godot", default="godot")
    run.add_argument("--seed", type=int, default=DEFAULT_SEED)
    review = sub.add_parser("compare")
    review.add_argument("baseline", type=Path)
    review.add_argument("candidate", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "collect":
            report = collect(args.fixture_dir, args.godot, args.seed)
        else:
            report = compare(read_receipt(args.baseline), read_receipt(args.candidate))
        print(json.dumps(report, indent=2, sort_keys=True))
        return int(report.get("status") == "NONCOMPARABLE")
    except (ValueError, OSError, subprocess.TimeoutExpired) as error:
        print(f"input receipt rejected: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
