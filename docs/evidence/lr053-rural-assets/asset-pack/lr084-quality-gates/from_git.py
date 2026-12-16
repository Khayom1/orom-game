"""Materialize ONLY the frozen blobs already available in a trusted local Git store."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

import verify


def export(repo, destination):
    lock = Path(verify.__file__).with_name("assets.lock.json")
    _, files = verify.load_lock(lock.read_bytes())
    if destination.exists() or destination.is_symlink():
        raise ValueError("use a fresh destination outside any game project")
    env = {"PATH": os.environ["PATH"], "GIT_CONFIG_NOSYSTEM": "1",
           "GIT_CONFIG_GLOBAL": os.devnull, "GIT_NO_LAZY_FETCH": "1",
           "GIT_ALLOW_PROTOCOL": "", "GIT_TERMINAL_PROMPT": "0"}
    with tempfile.TemporaryDirectory(dir=destination.parent) as temp:
        bundle = Path(temp) / "frozen"
        for path, (_, oid, size) in files.items():
            data = subprocess.check_output(
                ["git", "--no-replace-objects", "-C", str(repo), "-c",
                 "protocol.allow=never", "cat-file", "blob", oid],
                env=env, stdin=subprocess.DEVNULL)
            verify.require(len(data) == size and verify.blob(data) == oid, "unmatched file")
            out = bundle / path
            out.parent.mkdir(parents=True, exist_ok=True)
            with out.open("xb") as stream:
                stream.write(data)
        verify.check(bundle)
        bundle.rename(destination)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: python3 -B from_git.py TRUSTED_LOCAL_REPO NEW_BUNDLE")
    export(Path(sys.argv[1]), Path(sys.argv[2]))
