#!/usr/bin/env python3
"""Test only the isolated native vehicle dashboard; do not import the repository."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[3]
PROJECT = ROOT / "tools/jarvis4/lr121-c-vehicle-dashboard"
TEST = Path(__file__).with_name("test_dashboard.gd")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", default="godot", help="already installed Godot")
    parser.add_argument("--expect-version", help="exact expected Godot --version output")
    args = parser.parse_args()
    executable = shutil.which(args.engine)
    if executable is None:
        parser.exit(2, "No Godot executable; no native test performed.\n")
    version = subprocess.check_output([executable, "--version"], text=True).strip()
    print(version, flush=True)
    if args.expect_version is not None and version != args.expect_version:
        parser.exit(2, "Unexpected Godot build; requested build was not tested.\n")
    with tempfile.TemporaryDirectory(prefix="lr121-cx-") as temporary:
        workspace = Path(temporary)
        project = workspace / "dashboard"
        shutil.copytree(PROJECT, project, ignore=shutil.ignore_patterns(".godot", "*.uid"))
        shutil.copy2(TEST, project)
        env = os.environ.copy()
        for suffix in ("DATA", "CACHE", "CONFIG"):
            directory = workspace / suffix.lower()
            directory.mkdir()
            env[f"XDG_{suffix}_HOME"] = str(directory)
        base = [executable, "--headless", "--path", str(project)]
        stages = [(["--editor", "--import", "--quit"], False),
                  (["--quit-after", "4"], False),
                  (["--script", "res://test_dashboard.gd"], True)]
        for extra, require_marker in stages:
            result = subprocess.run(base + extra, env=env, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=60, check=False)
            log = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", result.stdout)
            print(log, end="")
            error = re.search(r"(?m)^(?:SCRIPT ERROR|ERROR):", log)
            marker = re.search(r"(?m)^LR121_CX_PASS checks=\d+ engine=", log)
            if result.returncode or error or (require_marker and not marker):
                return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
