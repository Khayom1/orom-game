#!/usr/bin/env python3
"""Require observed Android input effects, never infer movement from a screenshot."""
import json
import math
import sys
from pathlib import Path


def read_sample(folder, name):
    sample = json.loads((folder / (name + ".json")).read_text(encoding="utf-8"))
    position = sample.get("position")
    if not isinstance(position, list) or len(position) != 3:
        raise ValueError(f"{name}: missing 3D position")
    if not all(isinstance(value, (int, float)) and math.isfinite(value) for value in position):
        raise ValueError(f"{name}: invalid position")
    return sample


def pointer(sample, name):
    return sample.get(name + "_pointer", sample.get("movement_finger" if name == "move" else "look_finger", -1))


def verify(folder):
    before, during, moved, returned = (read_sample(folder, name) for name in ("before", "multitouch", "moved", "return"))
    distance = math.hypot(moved["position"][0] - before["position"][0], moved["position"][2] - before["position"][2])
    yaw_delta = abs(math.remainder(moved["yaw"] - before["yaw"], math.tau))
    resume_drift = math.dist(moved["position"], returned["position"])
    checks = {
        "touch_changes_world_position": distance > 0.35,
        "second_touch_changes_camera_yaw": yaw_delta > 0.08,
        "two_independent_pointer_owners": pointer(during, "move") >= 0 and pointer(during, "look") >= 0 and pointer(during, "move") != pointer(during, "look"),
        "touch_release_clears_owners": pointer(moved, "move") == -1 and pointer(moved, "look") == -1,
        "resume_preserves_position": resume_drift < 0.5,
        "resume_clears_stuck_input": pointer(returned, "move") == -1 and pointer(returned, "look") == -1,
        "resume_runs_new_physics_frames": returned.get("physics_frames", 0) > moved.get("physics_frames", 0),
    }
    report = {
        "platform": "Android x86_64 emulator with SwiftShader",
        "physical_galaxy_a35_test": False,
        "performance_claim": None,
        "input": "native Android MotionEvents injected through shell InputManager",
        "horizontal_displacement_m": distance,
        "yaw_change_radians": yaw_delta,
        "resume_position_drift_m": resume_drift,
        "checks": checks,
        "passed": all(checks.values()),
    }
    (folder / "android-input-report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    for label, passed in checks.items():
        print(f"{'PASS' if passed else 'FAIL'} {label}")
    if not report["passed"]:
        raise SystemExit("Android input or lifecycle evidence failed")
    print("OROM_ANDROID_INPUT_OK")


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
