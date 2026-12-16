#!/usr/bin/env python3
"""Run the standalone scene and GDScript fixtures without a working-tree import."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

REPOSITORY = Path(__file__).resolve().parents[3]
PROJECT = REPOSITORY / "tools/jarvis4/lr121-b-native-phone"
TEST = Path(__file__).with_name("test_phone.gd")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--engine", default="godot", help="Godot 4 executable")
    cli.add_argument("--expect-version", help="require the exact output of Godot --version")
    args = cli.parse_args()
    engine = shutil.which(args.engine)
    if engine is None:
        cli.exit(2, "Godot executable not found; no native verification performed.\n")
    version = subprocess.check_output([engine, "--version"], text=True).strip()
    print(version, flush=True)
    if args.expect_version is not None and version != args.expect_version:
        cli.exit(2, "Unexpected Godot build; requested build was not tested.\n")
    with tempfile.TemporaryDirectory(prefix="lr121-b-") as workspace:
        root = Path(workspace)
        project = root / "phone"
        shutil.copytree(PROJECT, project, ignore=shutil.ignore_patterns(".godot", "*.uid"))
        shutil.copy2(TEST, project)
        env = os.environ.copy()
        for suffix in ("DATA", "CACHE", "CONFIG"):
            directory = root / suffix.lower()
            directory.mkdir()
            env[f"XDG_{suffix}_HOME"] = str(directory)
        base = [engine, "--headless", "--path", str(project)]
        stages = [(["--editor", "--import", "--quit"], False),
                  (["--quit-after", "4"], False),
                  (["--script", "res://test_phone.gd"], True)]
        for extra, require_marker in stages:
            run = subprocess.run(base + extra, env=env, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, text=True, timeout=60, check=False)
            log = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", run.stdout)
            print(log, end="")
            diagnostics = re.search(r"(?m)^(?:SCRIPT ERROR|ERROR):", log)
            marker = re.search(r"(?m)^LR121_B_PASS checks=\d+ engine=", log)
            if run.returncode or diagnostics or (require_marker and not marker):
                return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
