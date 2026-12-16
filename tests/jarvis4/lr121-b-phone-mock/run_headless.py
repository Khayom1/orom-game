"""Copy only the isolated fixture and tests to an ephemeral Godot project."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parents[2] / "tools" / "jarvis4" / HERE.name
with tempfile.TemporaryDirectory(prefix="orom-phone-mock-") as folder:
    root = Path(folder)
    project = root / "phone"
    project.mkdir()
    env = dict(os.environ, HOME=folder, GODOT_SILENCE_ROOT_WARNING="1")
    for key in ("DATA", "CONFIG", "CACHE"):
        env[f"XDG_{key}_HOME"] = str(root / key)
    for name in ("project.godot", "mock_phone.gd", "mock_panel.gd", "mock_panel.tscn"):
        shutil.copyfile(SOURCE / name, project / name)
    shutil.copyfile(HERE / "test_mock.gd", project / "test_mock.gd")
    for args in (["--quit-after", "4"], ["--script", "res://test_mock.gd"]):
        run = subprocess.run(
            ["godot", "--headless", "--path", str(project), *args],
            env=env, cwd=project, capture_output=True, text=True, timeout=30,
        )
        out = run.stdout + run.stderr
        print(out, end="")
        if run.returncode or "ERROR:" in out or "WARNING:" in out:
            raise SystemExit("Mock startup or runtime check failed")
        if "--script" in args and "MOCK_PASS " not in out:
            raise SystemExit("Missing completion marker")
