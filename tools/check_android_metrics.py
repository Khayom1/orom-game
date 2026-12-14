#!/usr/bin/env python3
"""Require observed Android input effects, never infer movement from a screenshot."""
import json
import math
import argparse
import subprocess
import sys
import time
from pathlib import Path


def parse_sample(text, name="diagnostic"):
    sample = json.loads(text)
    if not isinstance(sample, dict):
        raise ValueError(f"{name}: diagnostic is not an object")
    position = sample.get("position")
    if not isinstance(position, list) or len(position) != 3:
        raise ValueError(f"{name}: missing 3D position")
    if not all(isinstance(value, (int, float)) and math.isfinite(value) for value in position):
        raise ValueError(f"{name}: invalid position")
    yaw = sample.get("yaw")
    if isinstance(yaw, bool) or not isinstance(yaw, (int, float)) or not math.isfinite(yaw):
        raise ValueError(f"{name}: invalid camera yaw")
    frames = sample.get("physics_frames")
    if isinstance(frames, bool) or not isinstance(frames, int) or frames < 1:
        raise ValueError(f"{name}: missing advancing physics counter")
    return sample


def read_sample(folder, name):
    return parse_sample((folder / (name + ".json")).read_text(encoding="utf-8"), name)


def pointer(sample, name):
    return sample.get(name + "_pointer", sample.get("movement_finger" if name == "move" else "look_finger", -1))


def independent_pointers(sample):
    move, look = pointer(sample, "move"), pointer(sample, "look")
    return isinstance(move, int) and isinstance(look, int) and move >= 0 and look >= 0 and move != look


def grounded_and_released(sample):
    return sample.get("on_floor", sample.get("floor")) is True and pointer(sample, "move") == -1 and pointer(sample, "look") == -1


def wait_for_diagnostic(package, timeout, *, after=None, startup=False, two_pointers=False,
                        grounded_released=False, min_horizontal_progress=0.0,
                        clock=time.monotonic, pause=time.sleep):
    """Poll actual adb bytes, not its exit status; stale/partial data cannot pass."""
    if min_horizontal_progress < 0 or not math.isfinite(min_horizontal_progress):
        raise ValueError("Minimum horizontal progress must be finite and nonnegative")
    if min_horizontal_progress > 0 and after is None:
        raise ValueError("Horizontal progress requires a previous diagnostic baseline")
    deadline = clock() + timeout
    baseline = after
    last_error = "no complete diagnostic received"
    while clock() < deadline:
        try:
            result = subprocess.run([
                "adb", "exec-out", "run-as", package, "cat", "files/diagnostics.json",
            ], capture_output=True, text=True, check=True, timeout=min(5, max(.1, deadline - clock())))
            sample = parse_sample(result.stdout)
            if startup and baseline is None:
                baseline = sample
                last_error = "waiting for the second advancing physics sample"
            elif baseline is not None and sample["physics_frames"] <= baseline["physics_frames"]:
                last_error = "physics counter has not advanced"
            elif two_pointers and not independent_pointers(sample):
                last_error = "both independent touch owners have not been observed"
            elif min_horizontal_progress > 0 and math.hypot(
                    sample["position"][0] - after["position"][0],
                    sample["position"][2] - after["position"][2]) < min_horizontal_progress:
                last_error = f"player has not moved {min_horizontal_progress:g}m horizontally from the input baseline"
            elif grounded_released and not grounded_and_released(sample):
                last_error = "player has not landed with both input owners released"
            else:
                return sample, baseline
        except (ValueError, OSError, subprocess.SubprocessError) as error:
            last_error = str(error).splitlines()[0]
        pause(min(.5, max(0, deadline - clock())))
    raise TimeoutError(f"No ready Android gameplay diagnostic within {timeout:g}s: {last_error}")


def verify(folder):
    started = read_sample(folder, "startup-first")
    before, during, moved, pre_home, returned = (read_sample(folder, name) for name in ("before", "multitouch", "moved", "pre-home", "return"))
    distance = math.hypot(moved["position"][0] - before["position"][0], moved["position"][2] - before["position"][2])
    yaw_delta = abs(math.remainder(moved["yaw"] - before["yaw"], math.tau))
    resume_drift = math.dist(pre_home["position"], returned["position"])
    jumps_before, jumps_after = before.get("jump_count"), moved.get("jump_count")
    max_touches = moved.get("max_touch_count")
    pacing_samples = {name: sample.get("android_frame_pacing") for name, sample in
                      zip(("startup-first", "before", "multitouch", "moved", "pre-home", "return"),
                          (started, before, during, moved, pre_home, returned))}
    pacing_override_verified = all(value is False for value in pacing_samples.values())
    checks = {
        "cold_start_runs_new_physics_frames": before["physics_frames"] > started["physics_frames"],
        "touch_changes_world_position": distance > 0.35,
        "second_touch_changes_camera_yaw": yaw_delta > 0.08,
        "two_independent_pointer_owners": independent_pointers(during),
        "third_touch_triggers_actual_jump": type(jumps_before) is int and type(jumps_after) is int and jumps_before >= 0 and jumps_after > jumps_before,
        "three_simultaneous_touch_owners_recorded": type(max_touches) is int and max_touches >= 3,
        "touch_release_clears_owners": pointer(moved, "move") == -1 and pointer(moved, "look") == -1,
        "pre_home_baseline_is_grounded_and_released": grounded_and_released(pre_home) and pre_home["physics_frames"] > moved["physics_frames"],
        "resume_preserves_position": resume_drift < 0.5,
        "resume_clears_stuck_input": pointer(returned, "move") == -1 and pointer(returned, "look") == -1,
        "resume_runs_new_physics_frames": returned["physics_frames"] > pre_home["physics_frames"],
    }
    report = {
        "platform": "Android x86_64 emulator with SwiftShader",
        "physical_galaxy_a35_test": False,
        "performance_claim": None,
        "android_frame_pacing": before.get("android_frame_pacing"),
        "frame_pacing_samples": pacing_samples,
        "emulator_frame_pacing_override_verified": pacing_override_verified,
        "frame_pacing_override_scope": "x86_64 validation export only; ARM64 delivery retains production defaults",
        "input": "native Android MotionEvents injected through shell InputManager",
        "startup_physics_frames": [started["physics_frames"], before["physics_frames"]],
        "jump_count_before": jumps_before,
        "jump_count_after": jumps_after,
        "max_simultaneous_touch_owners": max_touches,
        "horizontal_displacement_m": distance,
        "yaw_change_radians": yaw_delta,
        "lifecycle_baseline": "pre-home.json: fresh grounded sample with both touch owners released",
        "pre_home_position": pre_home["position"],
        "returned_position": returned["position"],
        "resume_physics_frames": [pre_home["physics_frames"], returned["physics_frames"]],
        "resume_position_drift_m": resume_drift,
        "checks": checks,
        "passed": all(checks.values()) and pacing_override_verified,
    }
    (folder / "android-input-report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    for label, passed in checks.items():
        print(f"{'PASS' if passed else 'FAIL'} {label}")
    print(f"Emulator-only frame-pacing override verified: {pacing_override_verified}; observed {pacing_samples}")
    if not pacing_override_verified:
        raise SystemExit("Android emulator frame-pacing override was not observed in every diagnostic sample")
    if not report["passed"]:
        raise SystemExit("Android input or lifecycle evidence failed")
    print("OROM_ANDROID_INPUT_OK")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--wait-startup", action="store_true")
    mode.add_argument("--wait-sample", action="store_true")
    parser.add_argument("--package", default="com.orom.stillwaters")
    parser.add_argument("--timeout", type=float, default=10)
    parser.add_argument("--after", type=Path)
    parser.add_argument("--two-pointers", action="store_true")
    parser.add_argument("--grounded-released", action="store_true")
    parser.add_argument("--min-horizontal-progress", type=float, default=0.0)
    args = parser.parse_args()
    if not args.wait_startup and not args.wait_sample:
        verify(args.path)
        return
    previous = parse_sample(args.after.read_text()) if args.after else None
    sample, first = wait_for_diagnostic(args.package, args.timeout, after=previous,
                                       startup=args.wait_startup, two_pointers=args.two_pointers,
                                       grounded_released=args.grounded_released,
                                       min_horizontal_progress=args.min_horizontal_progress)
    target = args.path / "before.json" if args.wait_startup else args.path
    if args.wait_startup:
        (args.path / "startup-first.json").write_text(json.dumps(first, indent=2) + "\n")
    target.write_text(json.dumps(sample, indent=2) + "\n")
    print(f"Android diagnostic ready: {target.name}, physics frame {sample['physics_frames']}")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, TimeoutError) as error:
        raise SystemExit(str(error)) from error
