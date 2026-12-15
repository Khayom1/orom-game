#!/usr/bin/env python3
"""Require real OROM focus before injecting Android gameplay input.

The disposable Google-APIs emulator can present a Pixel Launcher ANR over a
running game. Only that exact background package may be stopped once, after
preserving the live window/activity/screenshot/logcat evidence. An OROM or
unknown ANR is a failure, and no input or gameplay assertion is bypassed.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import subprocess
import time

LAUNCHER = "com.google.android.apps.nexuslauncher"
PACKAGE = "com.orom.stillwaters"


def component_package(text: str) -> str | None:
    match = re.search(r"(?<![\w.])([A-Za-z][\w]*(?:\.[A-Za-z][\w]*)+)/[\w.$/]+", text)
    return match.group(1) if match else None


def anr_owner(window: str) -> str | None:
    match = re.search(r"Application Not Responding:\s*([A-Za-z][\w]*(?:\.[A-Za-z][\w]*)+)(?=[\s}])", window)
    return match.group(1) if match else None


def foreground_state(windows: str, activities: str, package: str = PACKAGE) -> dict:
    current = re.search(r"^\s*mCurrentFocus\s*=\s*(.+)$", windows, re.MULTILINE)
    window = current.group(1).strip() if current else ""
    # Top-resumed is stronger than a historical or secondary resumed activity.
    resumed = re.findall(r"^\s*(?:topResumedActivity|mTopResumedActivity)\s*[:=]\s*(.+)$", activities, re.MULTILINE)
    if not resumed:
        resumed = re.findall(r"^\s*mResumedActivity\s*[:=]\s*(.+)$", activities, re.MULTILINE)
    resumed_packages = [component_package(value) for value in resumed]
    owner = anr_owner(window)
    focused = component_package(window)
    is_anr = "Application Not Responding" in window
    return {
        "focused_window": window,
        "focused_package": focused,
        "resumed_packages": resumed_packages,
        "anr_package": owner,
        "anr_window": is_anr,
        "game_ready": not is_anr and focused == package and package in resumed_packages,
    }


def adb(*arguments: str, timeout: float = 6) -> bytes:
    return subprocess.run(["adb", *arguments], check=True, capture_output=True, timeout=timeout).stdout


def ensure_game_foreground(output: Path, package: str = PACKAGE, timeout: float = 30,
                           *, command=adb, clock=time.monotonic, pause=time.sleep) -> dict:
    if not re.fullmatch(r"[A-Za-z][\w]*(?:\.[A-Za-z][\w]*)+", package):
        raise ValueError("Invalid Android package")
    if not 1 <= timeout <= 60:
        raise ValueError("Foreground wait must be bounded to 1..60 seconds")
    output.mkdir(parents=True, exist_ok=True)
    start = clock()
    deadline = start + timeout
    observations: list[dict] = []
    recoveries = 0
    settled = 0
    report = {
        "passed": False, "package": package, "launcher_recoveries": 0,
        "scope": "Android test-environment foreground readiness; gameplay input acceptance remains separate",
        "observations": observations,
    }

    def run(*args: str) -> bytes:
        remaining = deadline - clock()
        if remaining <= 0:
            raise TimeoutError("Foreground evidence deadline reached")
        return command(*args, timeout=min(6.0, remaining))

    try:
        while clock() < deadline:
            index = len(observations)
            # Focus belongs to DisplayContent; a windows-only dump may list
            # individual windows without the current display's focus fields.
            windows = run("shell", "dumpsys", "window", "displays").decode(errors="replace")
            activities = run("shell", "dumpsys", "activity", "activities").decode(errors="replace")
            (output / f"window-{index:02d}.txt").write_text(windows, encoding="utf-8")
            (output / f"activity-{index:02d}.txt").write_text(activities, encoding="utf-8")
            state = foreground_state(windows, activities, package)
            state["elapsed_seconds"] = round(clock() - start, 3)
            observations.append(state)
            if state["anr_window"]:
                (output / f"blocked-{index:02d}.png").write_bytes(run("exec-out", "screencap", "-p"))
                (output / f"blocked-{index:02d}-logcat.txt").write_bytes(run("logcat", "-d"))
                owner = state["anr_package"]
                if owner == package:
                    raise RuntimeError("OROM has a focused Android ANR; it must not be dismissed by QA")
                if owner != LAUNCHER or package not in state["resumed_packages"]:
                    raise RuntimeError("Unapproved Android ANR or OROM not resumed: " + str(owner))
                if recoveries:
                    raise RuntimeError("Pixel Launcher ANR remained after the single permitted recovery")
                # Exact package only. Do not tap arbitrary dialogs, disable ANR
                # reporting, restart OROM, or clear either application's data.
                run("shell", "am", "force-stop", LAUNCHER)
                recoveries += 1
                report["launcher_recoveries"] = recoveries
                settled = 0
            elif state["game_ready"]:
                settled += 1
                if settled >= 2:
                    report["passed"] = True
                    report["elapsed_seconds"] = round(clock() - start, 3)
                    return report
            else:
                settled = 0
            pause(min(.25, max(0.0, deadline - clock())))
        raise TimeoutError("OROM did not obtain a focused window and resumed activity within the foreground deadline")
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        report["error"] = str(error)
        raise
    finally:
        (output / "foreground.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--package", default=PACKAGE)
    parser.add_argument("--timeout", type=float, default=30)
    args = parser.parse_args()
    result = ensure_game_foreground(args.output, args.package, args.timeout)
    print("OROM_ANDROID_FOREGROUND_OK: focused/resumed game, launcher recoveries=" + str(result["launcher_recoveries"]))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error)) from error
