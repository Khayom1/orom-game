"""Replay the context policy in a clean, offline Godot project, not the game."""
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile

EXPECTED_CHECKS = 629
HERE = Path(__file__).resolve().parent
TOOLS = HERE.parents[2] / "tools" / "jarvis4" / HERE.name


def main():
    godot = os.environ.get("GODOT", "godot")
    with tempfile.TemporaryDirectory(prefix="orom-j4-context-") as tmp:
        root = Path(tmp)
        for source in (TOOLS / "project.godot", TOOLS / "context_policy.gd",
                       HERE / "test_context_policy.gd"):
            shutil.copyfile(source, root / source.name)
        env = dict(os.environ, HOME=tmp, XDG_DATA_HOME=tmp, XDG_CONFIG_HOME=tmp,
                   XDG_CACHE_HOME=tmp)
        process = subprocess.run(
            [godot, "--headless", "--path", tmp, "--script", "res://test_context_policy.gd"],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, timeout=30, check=False,
        )
        print(process.stdout, end="")
        if process.returncode or re.search(r"(?im)^\s*(?:script error|error|warning):", process.stdout):
            raise SystemExit("Godot diagnostics or nonzero exit")
        if f"context-policy checks={EXPECTED_CHECKS} failures=0" not in process.stdout.splitlines():
            raise SystemExit("Missing successful native test summary")


if __name__ == "__main__":
    main()
