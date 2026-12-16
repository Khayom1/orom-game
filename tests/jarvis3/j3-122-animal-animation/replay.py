"""Offline read-only extraction, native replay, negative controls and optional preview."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET

TESTS = Path(__file__).resolve().parent
BASE = TESTS.parents[2]
SOURCE = BASE / "prototypes" / "jarvis3" / TESTS.name
EVIDENCE = BASE / "docs" / "evidence" / "jarvis3" / TESTS.name
PRODUCER = "2ef22cd0b9fc7843c207ddf705ee0c94f5574318"
TREE = "045066933a5f60296f61a02eb7da775244efd2b9"
PARENT = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
SUBDIR = "assets/jarvis3/j3-014-animal-prototypes"
MANIFEST = "562401873c891fe41d8a568b5e5033f8b83d4c912b57e94684f5b05469c5ecc1"
ENGINE = "4.6.3.stable.official.7d41c59c4"
BINARY = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ASSETS = {"bird_body.gltf", "bird_left_wing.gltf", "bird_right_wing.gltf",
          "bird_tail.gltf", "sheep_body.gltf", "sheep_head.gltf", "sheep_leg.gltf",
          "pivot_rigs.tscn"}
INPUTS = [SOURCE / name for name in ("project.godot", "motion.gd", "preview.tscn")]
INPUTS += [TESTS / name for name in ("probe.gd", "sheet.gd")]
# All changes below are applied only inside a disposable clean copy.
MUTATIONS = [
    ("motion.gd", "pose(Time.get_ticks_usec() - start_us)", "pose(0)", "live process stalled"),
    ("motion.gd", "right.rotation.z = -flap", "right.rotation.z = flap", "mirrored wings"),
    ("motion.gd", "clearance - bob", "clearance - bob - 0.024", "floor penetration / support"),
    ("motion.gd", "stride + 0.25 * i", "stride + 0.5 * i", "four-beat order"),
    ("motion.gd", "posmod(time_us, LOOP_US)", "time_us % LOOP_US", "clock reduction / seek"),
    ("motion.gd", "5.5 * sin(breath", "0.0 * sin(breath", "idle head"),
    ("preview.tscn", "size = 3.16", "size = 0.52", "camera crop"),
]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def sha_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def materialize(git_dir, destination):
    def get(kind, obj):
        env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="",
                   GIT_NO_REPLACE_OBJECTS="1", GIT_OPTIONAL_LOCKS="0")
        return subprocess.check_output(
            ["git", "--git-dir=" + str(git_dir), "cat-file", kind, obj],
            env=env, timeout=30)

    commit = get("commit", PRODUCER)
    header = b"commit %d\0" % len(commit)
    require(hashlib.sha1(header + commit).hexdigest() == PRODUCER, "producer commit hash")
    require(commit.splitlines()[:2] == [b"tree " + TREE.encode(), b"parent " + PARENT.encode()],
            "producer tree/parent")
    prefix = f"{PRODUCER}:{SUBDIR}/"
    raw = get("blob", prefix + "manifest.json")
    require(sha(raw) == MANIFEST, "producer manifest")
    records = json.loads(raw)["files"]
    require(set(records) == ASSETS, "producer inventory")
    for name in sorted(ASSETS):
        data = get("blob", prefix + name)
        require(sha(data) == records[name]["sha256"] and len(data) == records[name]["bytes"],
                "producer digest: " + name)
        (destination / name).write_bytes(data)
    for source in INPUTS:
        shutil.copyfile(source, destination / source.name)


def provenance():
    return {
        "scope": "J3-122 / J3-014 · isolated rigid-part animation, desktop headless only",
        "engine": ENGINE, "engine_sha256": BINARY, "producer": PRODUCER,
        "producer_tree": TREE, "producer_parent": PARENT, "manifest_sha256": MANIFEST,
        "source_sha256": {p.name: sha_file(p) for p in INPUTS + [Path(__file__)]},
    }


def validate(receipt, sheet):
    expected = {**provenance(), "positive_runs": 2, "main_scene_exit": 0,
                "rejected_controls": [item[3] for item in MUTATIONS]}
    require(set(receipt) == set(expected) | {"stats"}, "unexpected receipt schema")
    for name, target in expected.items():
        require(type(receipt[name]) is type(target) and receipt[name] == target, name)
    stats = receipt["stats"]
    fixed = {
        "clock_cases": 6, "flaps": 16, "key_cases": 5, "live_process": True,
        "period_us": 8000000, "sample_us": 2500, "samples": 3201,
        "projected_vertices": 271350, "triangles_instanced": 450,
        "stance_checks": 5020, "swing_checks": 2940, "support_min": 2,
        "swing_peaks_us": [812500, 562500, 312500, 62500],
        "hoof_lift_um": [67000] * 4, "hoof_sweep_um": [329014] * 4,
        "sheet_sha256": sha(sheet),
        "trace_sha256": "f390717a5ec151479e6924f81ff1c576868a6b0d82cca6693d2e951acd4a95bc",
    }
    ranges = {"ground_min_um": (-10, 10), "mirror_max_um": (0, 10),
              "wing_range_um": (950000, 1150000), "tail_range_um": (130000, 160000),
              "idle_muzzle_range_um": (60000, 100000), "seam_step_um": (1, 24000),
              "step_max_um": (1, 24000)}
    require(set(stats) == set(fixed) | set(ranges), "unexpected stats schema")
    for name, target in fixed.items():
        require(json.dumps(stats[name]) == json.dumps(target), "bad metric: " + name)
    for name, (low, high) in ranges.items():
        require(type(stats[name]) is int and low <= stats[name] <= high, "out of range: " + name)
    require(stats["seam_step_um"] <= stats["step_max_um"], "inconsistent seam")
    svg = ET.fromstring(sheet)
    ns = "{http://www.w3.org/2000/svg}"
    require(svg.tag == ns + "svg" and len(sheet) < 120000, "diagram envelope")
    require(len(svg.findall(ns + "path")) >= 500 and len(svg.findall(ns + "circle")) == 12,
            "diagram geometry")
    for item in svg.iter():
        require(item.tag in {ns + s for s in ("svg", "title", "rect", "path", "ellipse", "text", "circle")},
                "unexpected diagram element")


def run(engine, git_dir, show=False):
    require(sha_file(engine) == BINARY, "not the pinned Linux Godot binary")
    with tempfile.TemporaryDirectory(prefix="orom-j3-rigid-") as tmp:
        home = Path(tmp)
        project = home / "preview"
        project.mkdir()
        materialize(git_dir, project)
        env = dict(os.environ, HOME=tmp, XDG_CACHE_HOME=str(home / "cache"),
                   XDG_CONFIG_HOME=str(home / "config"), XDG_DATA_HOME=str(home / "data"),
                   GODOT_SILENCE_ROOT_WARNING="1")

        def native(*args, code=0):
            result = subprocess.run([str(engine), *args], cwd=project, env=env, text=True,
                                    capture_output=True, timeout=90)
            log = result.stdout + "\n" + result.stderr
            require(result.returncode == code and not re.search(
                r"ERROR:|SCRIPT ERROR|WARNING:|Parse Error|FATAL:", log), log[-3500:])
            return log

        require(native("--version").strip() == ENGINE, "engine version")
        flags = ("--headless", "--path", str(project))
        native(*flags, "--editor", "--import")
        native(*flags, "--quit-after", "6")
        diagram = project / "poses.svg"

        def probe(reject=None):
            if diagram.exists():
                diagram.unlink()
            log = native(*flags, "--script", "res://probe.gd", code=2 if reject else 0)
            rows = [line.removeprefix("ANIMATION_PROBE ") for line in log.splitlines()
                    if line.startswith("ANIMATION_PROBE ")]
            require(len(rows) == 1, "missing or duplicate native receipt")
            row = json.loads(rows[0])
            if reject:
                require(reject in row["errors"], "wrong rejection: " + log[-1500:])
            else:
                require(row["errors"] == [] and "REJECTED " not in log, "native rejection")
            return row["stats"], (None if reject else diagram.read_bytes())

        first = probe()
        rejected = []
        for name, old, new, reason in MUTATIONS:
            path = project / name
            source = path.read_text(encoding="utf-8")
            require(source.count(old) == 1, "control source changed: " + old)
            try:
                path.write_text(source.replace(old, new), encoding="utf-8")
                probe(reason)
                rejected.append(reason)
            finally:
                path.write_text(source, encoding="utf-8")
        second = probe()
        require(first == second, "native replay diverged after controls")
        stats, svg = first
        receipt = {**provenance(), "stats": stats, "positive_runs": 2,
                   "main_scene_exit": 0, "rejected_controls": rejected}
        validate(receipt, svg)
        if show:
            subprocess.run([str(engine), "--path", str(project)], cwd=project, env=env, check=True)
        return receipt, svg


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot", required=True, type=Path, help="official 4.6.3 Linux x86-64")
    cli.add_argument("--producer-git", required=True, type=Path, help="local .git or bare Git object store")
    cli.add_argument("--capture", type=Path, help="capture to a NEW directory instead of comparing")
    cli.add_argument("--show", action="store_true", help="also open the interactive preview on a display")
    args = cli.parse_args()
    receipt, svg = run(args.godot.resolve(), args.producer_git.resolve(), args.show)
    data = (json.dumps(receipt, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode()
    if args.capture:
        args.capture.mkdir(exist_ok=False)
        (args.capture / "receipt.json").write_bytes(data)
        (args.capture / "poses.svg").write_bytes(svg)
    else:
        require(data == (EVIDENCE / "receipt.json").read_bytes(), "checked-in receipt differs")
        require(svg == (EVIDENCE / "poses.svg").read_bytes(), "checked-in diagram differs")
    print("PASS: 2 native traces, 7 negative controls, 3201 poses, SHA-256", sha(data))


if __name__ == "__main__":
    main()
