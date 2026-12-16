#!/usr/bin/env python3
"""Stage pinned original water and wind artwork in an isolated Godot project."""
from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
SLUG = "j3-123-rain-and-wind-cues"
ROOT = HERE.parents[2]
DOCS = ROOT / "docs" / "evidence" / "jarvis3" / SLUG
TESTS = ROOT / "tests" / "jarvis3" / SLUG
WATER_PIN = "486bb208b3a8e2cb48b2c130e698656b8b3276f4"
WIND_PIN = "03966c6010b0c90b83cb1a0d2aeab90b71ecaa4f"
PLANT_PIN = "c5ed58ebd8a3decc7a4949d0f76bb4a07e9ae454"
WATER = "assets/jarvis3/j3-004-water-surface-details/"
WIND = "prototypes/jarvis3/j3-122-vegetation-wind-preview/"
PLANT = "assets/jarvis3/j3-010-native-vegetation/sage_scrub_far.gltf"
INPUTS = {
    WATER+"foam_1.png":
        (WATER_PIN, "d1451cc78ec785f9edd79ff73fad55d3b78b2b84bf8cbf4c5703f50b22bc7795"),
    WATER+"ripple_1.png":
        (WATER_PIN, "ca53ff28373f3b90dabad06ed114801616de05fdf061ba467e82a861730f083c"),
    WATER+"preview.gdshader":
        (WATER_PIN, "1e631afc250aa40100698b98cd87c5a5be163345335b595f77df2fbecc5cf5d8"),
    WATER+"preview_1.tres":
        (WATER_PIN, "871aff6420ef15de089942bf685b61feabfeaeb4393d222436d5e76bd5effca5"),
    WIND+"phase.gd":
        (WIND_PIN, "51d761a8721ff08eb7481d922cc7bc3842c19bd6916578ecd8b071a0645b1e55"),
    WIND+"sway.gdshader":
        (WIND_PIN, "f35c110b3fd2c9abda32509a65fb62666088cf213478c857b346b5a43d3047b5"),
    PLANT:
        (PLANT_PIN, "ea68f809c22c8be0939cc344f694bca5dc30337015c0e498315873ab219d3688"),
}
AUTHORED = ("project.godot", "weather_study.tscn", "study.gd", "weather.gd",
            "yard.gd", "presentation.gd", "puddle.gdshader", "effect.gdshader")
ENGINE = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def check(condition, why):
    if not condition:
        raise ValueError(why)


def reads(repo):
    files = {}
    for path, (pin, digest) in INPUTS.items():
        raw = subprocess.run(
            ["git", "--no-replace-objects", "-c", "protocol.allow=never", "--git-dir", str(repo), "cat-file", "blob", f"{pin}:{path}"],
            capture_output=True, timeout=12, check=True, env={**{k:v for k,v in os.environ.items() if not k.startswith("GIT_")},
                 "GIT_NO_LAZY_FETCH":"1", "GIT_CONFIG_NOSYSTEM":"1",
                 "GIT_CONFIG_GLOBAL":os.devnull, "GIT_OPTIONAL_LOCKS":"0"},
        ).stdout
        check(sha(raw) == digest, "source mismatch: " + path)
        files[path] = raw
    return files


def stage(location, files):
    check(location.is_dir() and not any(location.iterdir()), "staging directory must be empty")
    check(set(files) == set(INPUTS) and all(sha(raw) == INPUTS[path][1] for path, raw in files.items()),
          "unverified pinned resources")
    for rel, raw in files.items():
        to = location/rel if rel.startswith(WATER) else location/"pinned"/Path(rel).name
        to.parent.mkdir(parents=True, exist_ok=True)
        to.write_bytes(raw)
    for name in AUTHORED:
        (location/name).write_bytes((HERE/name).read_bytes())
    (location/"probe.gd").write_bytes((TESTS/"probe.gd").read_bytes())


def env(scratch, live=False):
    e = {"HOME": str(scratch), "GODOT_SILENCE_ROOT_WARNING": "1", "LANG": "C.UTF-8"}
    e.update({f"XDG_{name}_HOME": str(scratch / name.lower()) for name in ("DATA", "CONFIG", "CACHE")})
    if live:
        e.update({k: os.environ[k] for k in ("DISPLAY", "WAYLAND_DISPLAY", "XDG_RUNTIME_DIR") if k in os.environ})
    return e


def engine(binary, scratch):
    with binary.open("rb") as fp:
        check(hashlib.file_digest(fp, "sha256").hexdigest() == ENGINE_SHA, "wrong Godot binary")
    result = subprocess.run([str(binary), "--version"], cwd=scratch, env=env(scratch), timeout=15,
                            text=True, capture_output=True, check=True)
    check(result.stdout.strip() == ENGINE and not result.stderr, "wrong Godot version")


def godot(binary, directory, args, timeout=30):
    result = subprocess.run([str(binary), "--headless", "--path", str(directory), *args], cwd=directory,
                            env=env(directory), capture_output=True, timeout=timeout)
    transcript = (result.stdout+result.stderr).decode("utf-8",errors="replace")
    check(result.returncode == 0 and "ERROR" not in transcript, transcript[-4400:])
    return transcript


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-dir", required=True, type=Path)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--destination", required=True, type=Path)
    arg = parser.parse_args()
    to = arg.destination.absolute()
    check(not to.exists() and not to.is_symlink(), "choose a new, disposable project")
    check(to.parent.resolve().parts[1] in ("tmp","workspace"), "create a disposable project in /tmp or workspace")
    to.mkdir()
    binary = arg.godot.resolve()
    stage(to, reads(arg.git_dir.resolve()))
    engine(binary, to)
    godot(binary, to, ["--editor","--import"], timeout=90)
    print(f"Prepared {to}. Run the validated binary with --path {to}.")


if __name__ == "__main__":
    main()
