"""Run a virgin project with only the authored package files and isolated state."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parents[2] / "tools" / "jarvis4" / HERE.name
with tempfile.TemporaryDirectory(prefix="orom-handset-gate-") as folder:
    root = Path(folder)
    project = root / "gate"
    project.mkdir()
    env = dict(os.environ, HOME=folder, GODOT_SILENCE_ROOT_WARNING="1")
    for key in ("DATA", "CONFIG", "CACHE"):
        env[f"XDG_{key}_HOME"] = str(root / key)
    for name in ("project.godot", "click_gate.gd", "handset_lab.gd", "handset_lab.tscn"):
        shutil.copyfile(SOURCE / name, project / name)
    shutil.copyfile(HERE / "test_gate.gd", project / "test_gate.gd")
    for args in (["--quit-after", "4"], ["--script", "res://test_gate.gd"]):
        run = subprocess.run(
            ["godot", "--headless", "--path", str(project), *args],
            env=env, cwd=project, capture_output=True, text=True, timeout=30,
        )
        out = run.stdout + run.stderr
        print(out, end="")
        if run.returncode or "ERROR:" in out or "WARNING:" in out:
            raise SystemExit("Handset gate startup or test failed")
        if "--script" in args and not re.search(r"(?m)^HANDSET_GATE_PASS [1-9]\d*$", out):
            raise SystemExit("Missing test completion marker")
