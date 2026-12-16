"""Native standalone Godot replay and guarded fault injections for LR-123 C5."""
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

HERE = Path(__file__).resolve().parent
BASE = HERE.parents[2]
SOURCE = BASE / "prototypes" / "jarvis3" / HERE.name
DOCS = BASE / "docs" / "evidence" / "jarvis3" / HERE.name
ENGINE = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
SOURCE_NAMES = ("project.godot", "human_rig.tscn", "motion.gd", "rig.gd", "hand_motion.gd",
                "motion_input.gd", "motion_readback.gd", "studio.tscn", "studio.gd", "interface.json")
NATIVE_PROBES = ("probe.gd", "sheet.gd")
SOURCE_FILES = [SOURCE / name for name in SOURCE_NAMES]
TEST_FILES = [HERE / name for name in NATIVE_PROBES + ("host_consumer.gd", "replay.py", "test_receipt.py")]
TRACE = "9fcd8e9b37db60e03668f983097432d08ce0d1242083183646a41f2bf5dcc8cc"
MUTATIONS = [
    ("rig.gd", "attachment.on_skeleton_update()", "pass", "floor or same-frame attachment drift"),
    ("motion.gd", "    if not grounded:\n        return OUT.AIRBORNE", "    if false:\n        return OUT.AIRBORNE", "air guard"),
    ("motion.gd", "if maxf(frame.speed_mps, speed_visual) > GRACE_SPEED:", "if false:", "sit accepted at speed"),
    ("motion.gd", "if i == 1 and hand_motion.active():", "if false:", "pickup grip endpoint"),
    ("rig.gd", "Vector3(0,-0.0545,-0.013)", "Vector3(0,-0.0745,-0.013)", "sole mesh mismatch"),
    ("motion.gd", " + 0.009 * breath", "", "breathing motion"),
    ("motion.gd", " + roundi(frame.delta_us * (0.86 + 0.36 * speed_visual))) % PHASE", " + roundi(frame.delta_us * (0.86 + 0.36 * speed_visual)))", "bounded phase"),
    ("hand_motion.gd", "go(G.PHONE_UP if gesture == G.HOLD else G.PHONE_DOWN)", "go(G.PHONE_DOWN)", "phone grip endpoint"),
]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(value):
    return hashlib.sha256(value).hexdigest()


def file_hash(path):
    state = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            state.update(block)
    return state.hexdigest()


def provenance():
    return {
        "scope": "LR-123 C5 · standalone visual rig and typed adapter, desktop headless",
        "engine": ENGINE,
        "engine_sha256": ENGINE_SHA,
        "source_sha256": {p.name: file_hash(p) for p in SOURCE_FILES + TEST_FILES},
        "native_runs": 2,
        "main_scene_frames": 900,
        "namespaced_host_checks": 5,
        "rejected_controls": [row[3] for row in MUTATIONS],
        "unsupported": ["SWIM", "VEHICLE"],
    }


def validate_interface():
    d = json.loads((SOURCE / "interface.json").read_text(encoding="utf-8"))
    require(d["entry"] == "human_rig.tscn" and d["version"] == "1.0.0", "entry/version drift")
    require(d["engine_target"] == ENGINE and d["external_assets"] == [] and d["space"]["root_motion"] is False, "dependency scope")
    require(len(d["bones_ordered"]) == len(set(d["bones_ordered"])) == 19, "bone schema")
    require(set(d["sockets"]) == {"head_look/Anchor", "grip_l/Anchor", "grip_r/Anchor",
              "sole_l/Anchor", "sole_r/Anchor", "seat_contact/Anchor"}, "socket schema")
    require(d["deferred"] == ["SWIM", "VEHICLE"], "deferred actions")
    for name, paths in d["dependency_files"].items():
        source = (SOURCE / name).read_text(encoding="utf-8")
        observed = set(re.findall(r'(?:preload\("|path="|run/main_scene=")(?:res://)?([\w.]+)"', source))
        require(observed == set(paths) and observed <= set(SOURCE_NAMES), "dependency manifest: " + name)


def validate(receipt, sheet):
    validate_interface()
    base = provenance()
    require(set(receipt) == set(base) | {"stats"}, "receipt schema")
    for key, expected in base.items():
        require(type(receipt[key]) is type(expected) and receipt[key] == expected, key)
    stats = receipt["stats"]
    fixed = {"bones": 19, "meshes": 32, "frames": 1310, "socket_checks": 6550,
             "invalid_frames": 6, "trace_sha256": TRACE, "sheet_sha256": digest(sheet)}
    bounded = {"air_lift_um": (225000, 245000), "breath_range_um": (22000, 31000),
               "lap_max_error_um": (0, 22000), "max_chain_error_um": (0, 20),
               "max_socket_error_um": (0, 20), "max_step_um": (1, 60000),
               "min_floor_um": (-20, 20), "phone_error_um": (0, 20),
               "pickup_error_um": (0, 20), "run_flight_samples": (6, 40),
               "run_lift_um": (170000, 176000), "walk_double_support": (40, 120),
               "walk_lift_um": (71000, 83000)}
    require(set(stats) == set(fixed) | set(bounded), "stats schema")
    for key, value in fixed.items():
        require(type(stats[key]) is type(value) and stats[key] == value, key)
    for key, (lo, hi) in bounded.items():
        require(type(stats[key]) is int and lo <= stats[key] <= hi, key)
    ns = "{http://www.w3.org/2000/svg}"
    diagram = ET.fromstring(sheet)
    require(diagram.tag == ns + "svg" and len(sheet) < 125000, "diagram envelope")
    require(len(diagram.findall(ns + "g")) == 7 and len(diagram.findall(".//" + ns + "path")) > 1200,
            "diagram pose groups")
    css = diagram.findall(ns + "style")
    require(len(css) == 1 and re.fullmatch(r"(?:\.p\d+\{fill:#[a-f0-9]{6};stroke:#[a-f0-9]{6}\})+", css[0].text or "") is not None, "diagram palette")
    for item in diagram.iter():
        require(item.tag in {ns + t for t in ("svg","title","rect","path","ellipse","text","g","style")},
                "unexpected diagram element")
        require(all(not key.startswith("on") and "href" not in key for key in item.attrib),
                "unexpected diagram link or handler")


def run(godot):
    require(file_hash(godot) == ENGINE_SHA, "wrong official Linux x86-64 binary")
    with tempfile.TemporaryDirectory(prefix="orom-j3-human-") as folder:
        home = Path(folder)
        project = home / "preview"
        project.mkdir()
        for file in SOURCE_FILES + [HERE / name for name in NATIVE_PROBES]:
            shutil.copyfile(file, project / file.name)
        env = dict(os.environ, HOME=folder, XDG_CACHE_HOME=str(home / "cache"),
                   XDG_CONFIG_HOME=str(home / "config"), XDG_DATA_HOME=str(home / "data"),
                   GODOT_SILENCE_ROOT_WARNING="1")

        def native(*args, code=0):
            result = subprocess.run([str(godot), *args], cwd=project, env=env, text=True,
                                    capture_output=True, timeout=90)
            log = result.stdout + "\n" + result.stderr
            require(result.returncode == code and not re.search(
                r"ERROR:|SCRIPT ERROR|WARNING:|Parse Error|FATAL:", log), log[-3500:])
            return log

        require(native("--version").strip() == ENGINE, "engine version")
        flags = ("--headless", "--path", str(project))
        native(*flags, "--editor", "--import")
        native(*flags, "--fixed-fps", "60", "--quit-after", "900")
        diagram = project / "poses.svg"

        def probe(reject=""):
            diagram.unlink(missing_ok=True)
            log = native(*flags, "--fixed-fps", "60", "--script", "res://probe.gd", code=2 if reject else 0)
            prefix = "HUMAN_PROBE "
            rows = [json.loads(line[len(prefix):]) for line in log.splitlines() if line.startswith(prefix)]
            require(len(rows) == 1, "missing or duplicate native receipt")
            row = rows[0]
            if reject:
                require(reject in row["errors"], "wrong control rejection: " + log[-1800:])
                return None
            require(row["errors"] == [] and "REJECTED " not in log, "native rejection")
            return row["stats"], diagram.read_bytes()

        first = probe()
        for name, old, new, reason in MUTATIONS:
            path = project / name
            original = path.read_text(encoding="utf-8")
            require(original.count(old) == 1, "control source changed: " + old)
            try:
                path.write_text(original.replace(old, new), encoding="utf-8")
                probe(reason)
            finally:
                path.write_text(original, encoding="utf-8")
        require(probe() == first, "native replay diverged")
        foreign = home / "consumer"
        component = foreign / "review_components" / "c5"
        component.mkdir(parents=True)
        (foreign / "project.godot").write_text(
            'config_version=5\n[threading]\nworker_pool/max_threads=2\n', encoding="utf-8")
        module = ("human_rig.tscn", "motion.gd", "motion_input.gd", "motion_readback.gd", "rig.gd", "hand_motion.gd")
        for name in module:
            shutil.copyfile(SOURCE / name, component / name)
            if name.endswith(".gd"):
                (foreign / name).write_text("extends RefCounted\n", encoding="utf-8")
        shutil.copyfile(HERE / "host_consumer.gd", foreign / "host_consumer.gd")
        host = native("--headless", "--path", str(foreign), "--script", "res://host_consumer.gd")
        require([json.loads(line.split(" ",1)[1]) for line in host.splitlines()
                 if line.startswith("NAMESPACED_HOST ")] == [{"checks":5,"errors":[]}],
                "namespaced host probe")
        stats, svg = first
        receipt = {**provenance(), "stats": stats}
        validate(receipt, svg)
        return receipt, svg


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot", type=Path, required=True)
    cli.add_argument("--capture", type=Path, help="write into a new directory instead of comparing")
    args = cli.parse_args()
    receipt, svg = run(args.godot.resolve())
    data = (json.dumps(receipt, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode()
    if args.capture:
        args.capture.mkdir(exist_ok=False)
        (args.capture / "receipt.json").write_bytes(data)
        (args.capture / "poses.svg").write_bytes(svg)
    else:
        require(data == (DOCS / "receipt.json").read_bytes(), "frozen receipt differs")
        require(svg == (DOCS / "poses.svg").read_bytes(), "frozen SVG differs")
    print("PASS", receipt["stats"]["frames"], "poses,", len(MUTATIONS), "rejected controls,", digest(data))


if __name__ == "__main__":
    main()
