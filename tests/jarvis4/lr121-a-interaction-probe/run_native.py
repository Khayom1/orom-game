"""Run only the LR-121 tap-handoff probe in a disposable Godot project."""
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
TOOLS = HERE.parents[2] / "tools" / "jarvis4" / HERE.name
EXPECTED = "probe checks=361 failures=0"


def main():
    godot = os.environ.get("GODOT", "godot")
    with tempfile.TemporaryDirectory(prefix="orom-j4-bridge-") as path:
        root = Path(path)
        for source in (TOOLS / "project.godot", TOOLS / "context_double.gd",
                       TOOLS / "interaction_probe.gd", HERE / "test_probe.gd"):
            shutil.copyfile(source, root / source.name)
        env = dict(os.environ, HOME=path, XDG_DATA_HOME=path,
                   XDG_CONFIG_HOME=path, XDG_CACHE_HOME=path)
        run = subprocess.run(
            [godot, "--headless", "--path", path, "--script", "res://test_probe.gd"],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            encoding="utf-8", timeout=30, check=False,
        )
        print(run.stdout, end="")
        diagnostics = re.search(r"(?im)^\s*(?:script error|error|warning):", run.stdout)
        if run.returncode or diagnostics or EXPECTED not in run.stdout.splitlines():
            raise SystemExit("Native probe failed or did not report the complete suite")


if __name__ == "__main__":
    main()
