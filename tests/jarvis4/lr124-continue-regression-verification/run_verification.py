"""Replay independently pinned source receipts, J4 UX and isolated native edge handling."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
EVIDENCE = HERE.parents[2] / "docs" / "evidence" / "jarvis4" / HERE.name
ENGINE_VER = "4.8.stable.official.6b1d9928d"
PORTABLE = "LR124_CONTINUE_PORTABLE_PASS checks=310"
NATIVE = "LR124_CONTINUE_NATIVE_FIXTURE_PASS checks=22 failures=0"
PROJECT = 'config_version=5\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n'


def git(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args])


def artifact_bytes(spec, repo, sources):
    name, ref, path = (spec[key] for key in ("name", "commit", "path"))
    if sources:
        candidate = sources / name
        if candidate.is_symlink() or not candidate.is_file():
            raise SystemExit(f"Missing exact regular source input: {name}")
        data = candidate.read_bytes()
    else:
        expected_tree = spec.get("git_tree")
        if expected_tree and git(repo, "rev-parse", f"{ref}^{{tree}}").decode().strip() != expected_tree:
            raise SystemExit(f"Tree mismatch: {name}")
        data = git(repo, "show", f"{ref}:{path}")
    blob = hashlib.sha1(f"blob {len(data)}\0".encode("ascii") + data).hexdigest()
    if blob != spec["git_blob"]:
        raise SystemExit(f"Wrong published blob: {name}")
    return data


def run(command, directory, env):
    result = subprocess.run(command, cwd=directory, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                            check=False, timeout=30)
    print(result.stdout, end="")
    if result.returncode or re.search(r"(?im)^\s*(?:SCRIPT ERROR|ERROR|WARNING):", result.stdout):
        raise SystemExit("Replay failed")
    return result.stdout.splitlines()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--repo", type=Path, help="local git checkout already containing every exact source")
    source.add_argument("--sources", type=Path, help="folder of exact blobs named per published-inputs.json")
    args = parser.parse_args()
    engine = os.environ.get("GODOT", "godot")
    version = subprocess.check_output([engine, "--version"], text=True).strip()
    if version != ENGINE_VER:
        raise SystemExit(f"Unverified Godot build: {version}")
    locks = json.loads((EVIDENCE / "published-inputs.json").read_text(encoding="utf-8"))
    with tempfile.TemporaryDirectory(prefix="orom-lr124-continue-") as tmp:
        directory = Path(tmp)
        for spec in locks:
            (directory / spec["name"]).write_bytes(artifact_bytes(spec, args.repo, args.sources))
        (directory / "project.godot").write_text(PROJECT, encoding="utf-8")
        shutil.copyfile(HERE / "test_edges.gd", directory / "test_edges.gd")
        env = dict(os.environ, HOME=tmp, XDG_DATA_HOME=tmp, XDG_CONFIG_HOME=tmp, XDG_CACHE_HOME=tmp)
        portable = run(["node", str(HERE / "test_continue.cjs"), tmp], tmp, env)
        if PORTABLE not in portable:
            raise SystemExit("Portable check did not complete")
        native = run([engine, "--headless", "--path", tmp, "--script", "res://test_edges.gd"], tmp, env)
        if NATIVE not in native:
            raise SystemExit("Native fixture check did not complete")


if __name__ == "__main__":
    main()
