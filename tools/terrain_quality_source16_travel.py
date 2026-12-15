#!/usr/bin/env python3
"""Run one unchanged original travel gate with the pinned source16 shaders.

Call only with no other Godot process from this session running. The C4 product
is restored in finally, including after the retained 240-second test failure.
This is failure attribution, not a performance benchmark or a candidate PASS.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
PAIRS = [
    ("shaders/rural_terrain.gdshader", "qa/terrain_quality_rural_source16.gdshader",
     "66f940835ec4206afd3e409addef2aa92a717e203ea2baae702165aa3db8c224",
     "3c1045e7c4c5150b5b2a3be9579d478408760569dabcf0b0b5e247f8f76588ed"),
    ("shaders/terrain.gdshader", "qa/terrain_quality_coast_source16.gdshader",
     "25ba9057e59e8e72c7d5704e64dfe2ff4a15bc90883dfea2abd7f58a6caa9635",
     "b2ecad36deaa24c1925037f71e65d0fccf43f367b0b98e5472d34827b84598d3"),
]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", required=True)
    parser.add_argument("--coordination-slot", help="Actual lead reservation/ACK for this bounded control")
    args = parser.parse_args()
    destination = ROOT / "build/terrain-quality-native-source16-control"
    if destination.exists():
        raise SystemExit("Control destination exists; refusing to overwrite prior evidence")
    originals = {}
    references = {}
    for target, fixture, candidate_sha, source16_sha in PAIRS:
        originals[target] = (ROOT / target).read_bytes()
        references[target] = (ROOT / fixture).read_bytes()
        assert digest(originals[target]) == candidate_sha, target
        assert digest(references[target]) == source16_sha, fixture
    receipt = {
        "utc": datetime.now(timezone.utc).isoformat(),
        "source16_commit": "1cefb799ad4b6519b02ead0aded31d546c5cdf31",
        "candidate_head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "candidate_working_diff": subprocess.check_output(["git", "diff", "--stat"], cwd=ROOT, text=True),
        "previous_product_checkpoint": "b3e62ff03c7e51c29eb7bdfca021cda10c83f276",
        "candidate_hashes": {name: digest(data) for name, data in originals.items()},
        "coordination_slot": args.coordination_slot,
        "source16_hashes": {name: digest(data) for name, data in references.items()},
        "scope": "Same recovered project, assets, official engine, original QA and fixed60 simulation/240s bound. Only two owned terrain shaders temporarily restored to exact source16. New unreferenced helper remains unused. No candidate result inferred from a baseline pass or failure.",
    }
    (ROOT / "build/terrain-quality-source16-control-start.json").write_text(
        json.dumps(receipt, indent=2) + "\n")
    try:
        for target, data in references.items():
            (ROOT / target).write_bytes(data)
        command = [sys.executable, "tools/terrain_quality_verify.py", "--engine", args.engine,
                   "--only=rural_travel_test", "--output", str(destination.relative_to(ROOT))]
        if args.coordination_slot:
            command += ["--coordination-slot", args.coordination_slot]
        receipt["command"] = command
        result = subprocess.run(command, cwd=ROOT)
        receipt["test_runner_exit_code"] = result.returncode
    finally:
        for target, data in originals.items():
            (ROOT / target).write_bytes(data)
        receipt["candidate_restored"] = all((ROOT / target).read_bytes() == data
                                              for target, data in originals.items())
        assert receipt["candidate_restored"], "Candidate restoration failed"
        (ROOT / "build/terrain-quality-source16-control-restore.json").write_text(
            json.dumps(receipt, indent=2) + "\n")
    return receipt["test_runner_exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
