#!/usr/bin/env python3
"""Run the exact standalone project plus handedness and calibration controls in an isolated local Godot."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
SOURCE = ROOT / "tools/jarvis4/lr121-a-handedness-calibration"
PROJECT_FILES = (
    "project.godot", "calibration_lab.tscn", "calibration_lab.gd",
    "safe_layout.gd", "aim_calibration.gd", "touch_board.gd",
)


def run(argv, env):
    process = subprocess.run(
        argv, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, check=False, timeout=45,
    )
    print(process.stdout, end="", flush=True)
    if process.returncode or re.search(r"(?m)^\s*(?:(?:SCRIPT |USER )?ERROR:|FAILED:)", process.stdout):
        raise SystemExit(f"failed: {argv[1:]} (status {process.returncode})")
    return process.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot", help="existing local executable; no downloads")
    args = parser.parse_args()
    binary = shutil.which(args.godot)
    if not binary:
        parser.exit(2, "Godot executable unavailable; no native claims.\n")
    with tempfile.TemporaryDirectory(prefix="orom-lr121-hands-") as tmp:
        scratch = Path(tmp)
        project = scratch / "project"
        project.mkdir()
        env = os.environ.copy()
        for key in ("HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_RUNTIME_DIR"):
            path = scratch / key.lower()
            path.mkdir(mode=0o700)
            env[key] = str(path)
        for name in PROJECT_FILES:
            shutil.copyfile(SOURCE / name, project / name)
        shutil.copyfile(HERE / "test_calibration.gd", project / "test_calibration.gd")
        version = run([binary, "--version"], env).strip().splitlines()[-1]
        if not version.startswith("4."):
            raise SystemExit(f"Godot 4 required, observed {version}")
        print(f"Native executable: {version}", flush=True)
        common = [binary, "--headless", "--path", str(project)]
        run(common + ["--quit-after", "4"], env)
        output = run(common + ["--script", "res://test_calibration.gd", "--quit-after", "180"], env)
        if not re.search(r"(?m)^LR121_HANDEDNESS_TESTS PASS [1-9]\d*$", output):
            raise SystemExit("native test completion marker missing")


if __name__ == "__main__":
    main()
