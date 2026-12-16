#!/usr/bin/env python3
"""Read-only exact published input pin, isolated native LR-129 mechanical witness."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
CORE = {"runtime/chassis/chassis_catalog.gd", "runtime/chassis/road_chassis_3d.gd"}
LOCAL = ("project.godot", "load_protocol.json", "loaded_chassis_lab.gd", "offset_ballast_chassis.gd")
MODELS = [
    "opel_astra_g", "mercedes_s_class_1999", "lada_niva_4x4", "toyota_prado_120",
    "vaz_2107", "vaz_2110", "vaz_2106", "daewoo_nexia",
]


def canonical(value: object) -> bytes:
    return (json.dumps(value, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def source_from_git(git_dir: Path, protocol: dict) -> dict[str, bytes]:
    env = os.environ | {"GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0"}
    git = ["git", f"--git-dir={git_dir}"]
    obj = protocol["published_predecessor_commit"]
    tree = protocol["published_predecessor_tree"]
    commit = subprocess.check_output(git + ["rev-parse", "--verify", obj + "^{commit}"], env=env, timeout=10).decode().strip()
    actual_tree = subprocess.check_output(git + ["rev-parse", "--verify", obj + "^{tree}"], env=env, timeout=10).decode().strip()
    if commit != obj or actual_tree != tree:
        raise ValueError("published predecessor exact commit/tree not in local Git object store")
    restored = {}
    for staged, record in protocol["source_git_objects"].items():
        path = record["path"]
        row = subprocess.check_output(git + ["ls-tree", "-r", obj, "--", path], env=env, timeout=10).decode().strip()
        if row != f"100644 blob {record['blob']}\t{path}":
            raise ValueError("exact allowed Git mode/blob/path mismatch: " + path)
        restored[staged] = subprocess.check_output(git + ["cat-file", "blob", record["blob"]], env=env, timeout=10)
    return restored


def source_from_hydrated(root: Path) -> dict[str, bytes]:
    loaded = {}
    for name in CORE:
        source = root / name
        if source.is_symlink() or not source.resolve(strict=True).is_relative_to(root):
            raise ValueError("hydrated exact input is a symlink or outside its root")
        loaded[name] = source.read_bytes()
    return loaded


def verify(evidence: dict, protocol: dict) -> None:
    if (evidence["schema"] != "orom.lr129.native-loaded-chassis/1"
            or evidence["native_backend"] != protocol["backend"] or evidence["physics_hz"] != protocol["physics_hz"]
            or evidence["predecessor_commit"] != protocol["published_predecessor_commit"]
            or evidence["predecessor_tree"] != protocol["published_predecessor_tree"]
            or evidence["engine"] != "4.6.3-stable (official)"):
        raise ValueError("real native backend or provenance did not match")
    if evidence["checks"] < 750 or evidence["execution_failures"]:
        raise ValueError("failed or missing native execution checks")
    if [r["id"] for r in evidence["models"]] != MODELS or [r["id"] for r in protocol["models"]] != MODELS:
        raise ValueError("all exact eight model rows must appear in published order")
    for spec, run in zip(protocol["models"], evidence["models"], strict=True):
        required = {"curb", "laden"}
        if "axle_source" in spec:
            required.add("source_axle_laden")
        if spec["trim_id"] != run["trim_id"]:
            raise ValueError("mismatched exact durable trim")
        for case in ("static", "brakes_80_kmh", "grade_10deg", "cleat"):
            if set(run[case]) != required:
                raise ValueError("missing native matrix cell for " + spec["id"] + "/" + case)
        for method in required:
            if set(run["brakes_80_kmh"][method]) != {row["name"] for row in protocol["setup"]["surfaces"]}:
                raise ValueError("missing expected native road/weather surface")
    # Negative source comparisons are not native harness failures and remain in the receipt.


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--git-dir", type=Path, help="local bare Git object store with published predecessor")
    source.add_argument("--hydrated-root", type=Path, help="already hydrated candidate root containing runtime/chassis")
    parser.add_argument("--compare", type=Path, help="optional same-host frozen receipt for exact comparison")
    args = parser.parse_args()
    try:
        engine = args.godot.resolve(strict=True)
        protocol = json.loads((ROOT / "load_protocol.json").read_bytes())
        if (protocol["schema"] != "orom.lr129.loaded-chassis-protocol/1"
                or set(protocol["source_files"]) != CORE or set(protocol["source_git_objects"]) != CORE):
            raise ValueError("new or incomplete source scope refused")
        if args.git_dir:
            inputs = source_from_git(args.git_dir.resolve(strict=True), protocol)
        else:
            inputs = source_from_hydrated(args.hydrated_root.resolve(strict=True))
        if set(inputs) != CORE or any(digest(payload) != protocol["source_files"][name] for name, payload in inputs.items()):
            raise ValueError("exact published runtime bytes did not match pinned SHA-256")
        temporary = ROOT / ".runs"
        temporary.mkdir(exist_ok=True)
        wd = Path(tempfile.mkdtemp(prefix="loaded-", dir=temporary))
        local_pins = {}
        for file in LOCAL:
            data = (ROOT / file).read_bytes()
            (wd / file).write_bytes(data)
            local_pins[file] = digest(data)
        for file, data in inputs.items():
            path = wd / file
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        env = os.environ.copy()
        for name in ("XDG_CACHE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME"):
            path = wd / name
            path.mkdir()
            env[name] = str(path)
        version = subprocess.check_output([engine, "--version"], env=env, timeout=15).decode().strip()
        if version != protocol["engine"]:
            raise ValueError("wrong official Godot version: " + version)
        proc = subprocess.run([
            engine, "--headless", "--disable-render-loop", "--fixed-fps", "120", "--path", wd,
            "--script", "loaded_chassis_lab.gd",
        ], env=env, capture_output=True, text=True, timeout=190)
        full = proc.stdout + proc.stderr
        (wd / "native.log").write_text(full)
        marker = "LR129_RECEIPT_BEGIN\n"
        if proc.returncode or full.count(marker) != 1 or "ERROR:" in full or "WARNING:" in full:
            summary = [line for line in full.splitlines() if "LR129_FAIL" in line or "ERROR:" in line]
            raise ValueError(f"native test failed ({wd.name}): " + "; ".join(summary))
        evidence = json.loads(proc.stdout.split(marker, 1)[1])
        verify(evidence, protocol)
        evidence["source_runtime_pins"] = protocol["source_files"]
        evidence["published_git_objects"] = protocol["source_git_objects"]
        evidence["experiment_manifest_pins"] = local_pins
        payload = canonical(evidence)
        if args.compare and args.compare.read_bytes() != payload:
            raise ValueError("native result differs from frozen same-host receipt")
        sys.stdout.buffer.write(payload)
        return 0
    except (ValueError, KeyError, OSError, subprocess.SubprocessError) as e:
        print("REFUSED: " + str(e), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
