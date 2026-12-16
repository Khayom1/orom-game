"""Offline, pinned producer extraction and native LR-123 swim / stationary sill-seat replay."""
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
EVIDENCE = BASE / "docs" / "evidence" / "jarvis3" / HERE.name
ENGINE = "4.6.3.stable.official.7d41c59c4"
ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
COMMIT = "d834991b5b2d38825b6149fc04fee526568db7dc"
TREE = "a931e9f0520f8848eb807dac2cd1343908117779"
PARENT = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
PRODUCER_RECEIPT = "1a5504c22dac6269de40f7d92b5533f22aa62358a5500f9f24578f7f4d427d80"
TRACE = "86231df8e70f96526728db5d3dade71d4d3c6efc525b35ac715c18f8c4465bed"
SLUG = "j3-123-human-motion"
PRODUCER_FILES = ("human_rig.tscn","motion.gd","motion_input.gd","motion_readback.gd","rig.gd","hand_motion.gd")
PRODUCER_HASHES = {
    "human_rig.tscn": "ad2ea69b0093e1eb7b8ebf2c295d416227c0060a1ebc2ea7953143cd3e0c800b",
    "motion.gd": "0851e4dd5b4acfc91403c0553b40e94f6ab8675b8e1aa5c0ed95b090894dd962",
    "motion_input.gd": "aa39bcac598c88b1737496df58af69e5f39164fe9df81790e899fdbfb4371926",
    "motion_readback.gd": "6c0afe2d6bb49d94cd86a90f3c0b64a7381859eabf684f750afd251ac2e6b44d",
    "rig.gd": "f32dbd687cd6856527ae28c926565413a796a1bb051f9a79600fa4fc6160c176",
    "hand_motion.gd": "1f1d0f718302f7b43524e561d3b4253fba94c7cbf2411ad1781a056fba6e4af3",
}
EXTENSION = ("extension.tscn","environment_motion.gd","environment_input.gd","environment_readback.gd",
             "poses.gd","sample_profiles.gd","preview.gd","preview.tscn","interface.json")
INPUTS = [SOURCE / name for name in EXTENSION + ("project.godot",)]
INPUTS += [HERE / name for name in ("probe.gd","sheet.gd","replay.py","test_receipt.py")]
MUTATIONS = [
    ("environment_motion.gd","if f.geometry_sequence != f.sequence:","if false:","stale geometry allowed entry"),
    ("environment_motion.gd","if f.sequence <= last_sequence:","if false:","replayed sample advanced pose"),
    ("environment_motion.gd","if f.occupancy == OC.OTHER:","if false:","occupied midroute did not hold"),
    ("environment_motion.gd","if not poses.sampled_seat_clearance(neutral,route,f.has_blocker,f.blocker):",
        "if false:","sampled blocker accepted"),
    ("environment_motion.gd","            if not f.shore_clear:\n                return R.UNSAFE\n            stage = S.LEAVE_WATER",
        "            stage = S.LEAVE_WATER","exit without shore"),
    ("poses.gd","sin(TAU*2.0*phase)*side","sin(TAU*2.0*phase)","flutter alternation"),
    ("poses.gd","wrist = wrist.lerp(brace-Body.GRIP_OFFSET,grip)","pass","seat support phases"),
    ("environment_motion.gd","            if f.occupancy != OC.THIS_PREVIEW:\n                return R.OWNER_REQUIRED",
        "            if false:\n                return R.OWNER_REQUIRED","exit without occupant"),
]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def file_sha(path):
    h = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def verify_interface():
    j = json.loads((SOURCE / "interface.json").read_text(encoding="utf-8"))
    require(j["entry"] == "extension.tscn" and j["version"] == "1.0.0" and j["engine"] == ENGINE, "entry")
    prod = j["producer"]
    require(prod["commit"] == COMMIT and prod["tree"] == TREE and prod["receipt_sha256"] == PRODUCER_RECEIPT
            and prod["runtime_files"] == list(PRODUCER_FILES) and prod["destination"] == "../producer", "producer ABI")
    for basename, deps in j["dependencies"].items():
        actual = re.findall(r'(?:preload\("|path=")([A-Za-z0-9_./]+)"', (SOURCE / basename).read_text(encoding="utf-8"))
        require(set(actual) == set(deps), "dependency manifest: " + basename)


def extract(git_dir, target):
    env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="", GIT_OPTIONAL_LOCKS="0",
               GIT_NO_REPLACE_OBJECTS="1")
    def git(kind, name):
        return subprocess.check_output(["git","--git-dir="+str(git_dir),"cat-file",kind,name],
                                       env=env,timeout=30)
    commit = git("commit",COMMIT)
    require(hashlib.sha1((b"commit %d\0" % len(commit)) + commit).hexdigest() == COMMIT, "producer object")
    require(commit.splitlines()[:2] == [b"tree "+TREE.encode(),b"parent "+PARENT.encode()],
            "producer tree and parent")
    receipt = git("blob",f"{COMMIT}:docs/evidence/jarvis3/{SLUG}/receipt.json")
    require(sha(receipt) == PRODUCER_RECEIPT, "producer receipt")
    input_hashes = json.loads(receipt)["source_sha256"]
    for name in PRODUCER_FILES:
        blob = git("blob",f"{COMMIT}:prototypes/jarvis3/{SLUG}/{name}")
        require(sha(blob) == input_hashes[name] == PRODUCER_HASHES[name], "producer dependency: " + name)
        (target / name).write_bytes(blob)
    return {p: input_hashes[p] for p in PRODUCER_FILES}


def metadata(producer):
    return {"scope":"LR-123 C5 · visual swim and stationary sill/seat adapter, headless desktop",
            "engine":ENGINE,"engine_sha256":ENGINE_SHA,"producer_commit":COMMIT,
            "producer_tree":TREE,"producer_parent":PARENT,"producer_receipt_sha256":PRODUCER_RECEIPT,
            "producer_runtime_sha256":producer,"source_sha256":{p.name:file_sha(p) for p in INPUTS},
            "demo_launch_frames":560,"native_repeat_count":2,"rejected_controls":[m[3] for m in MUTATIONS]}


def validate(receipt, svg):
    verify_interface()
    base = metadata(PRODUCER_HASHES)
    require(set(receipt) == set(base) | {"stats"}, "receipt schema")
    for k, v in base.items():
        require(type(receipt[k]) is type(v) and receipt[k] == v, k)
    a = receipt["stats"]
    fixed = {"frames":1196,"sockets":7176,"preview_stages":7,"preview_presentation_ticks":549,
             "trace_sha256":TRACE,"sheet_sha256":sha(svg),"water_wraps":6,"water_crossings":[12,10]}
    bounds = {"max_socket_error_um":(0,20),"max_bone_error_um":(0,20),"water_head_clearance_um":(55001,90000),
              "water_step_um":(1,123000),"water_flutter_peak_um":(167001,240000),
              "water_left_hand_range_um":(310000,480000),"water_right_hand_range_um":(310000,480000)}
    for side, sill in [("left",[8,6]),("right",[6,8])]:
        prefix = f"seat_{side}_"
        fixed.update({prefix+"brace_samples":42,prefix+"sill_samples":sill,prefix+"support_samples":138})
        bounds.update({prefix+"joint_step_um":(1,110000),prefix+"reverse_error_um":(0,20),
                       prefix+"sill_touch_um":(0,2020),prefix+"sill_um":(-2000,40000)})
    arrays = {"water_hand_above_um":(62001,160000),"water_hand_below_um":(-360000,-248001)}
    require(set(a) == set(fixed) | set(bounds) | set(arrays), "metric schema")
    for name, value in fixed.items():
        require(json.dumps(a[name]) == json.dumps(value), name)
    for name, (lo,hi) in bounds.items():
        require(type(a[name]) is int and lo <= a[name] <= hi,name)
    for name, (lo,hi) in arrays.items():
        require(len(a[name]) == 2 and all(type(n) is int and lo <= n <= hi for n in a[name]),name)
    root = ET.fromstring(svg)
    ns = "{http://www.w3.org/2000/svg}"
    require(root.tag == ns+"svg" and len(svg) < 100000 and len(root.findall(ns+"g")) == 4
            and len(root.findall(".//"+ns+"path")) > 1000, "projection envelope")
    css = root.findall(ns+"style")
    require(len(css) == 1 and re.fullmatch(r"(?:\.p\d+\{fill:#[a-f0-9]{6};stroke:#[a-f0-9]{6}\})+", css[0].text or ""),
            "projection palette")
    for item in root.iter():
        require(item.tag in {ns+n for n in ("svg","title","rect","path","text","g","style")}
                and all("href" not in k and not k.startswith("on") for k in item.attrib),"projection types")


def run(engine, git_directory, show=False):
    require(file_sha(engine) == ENGINE_SHA, "wrong official Linux x86-64 binary")
    with tempfile.TemporaryDirectory(prefix="orom-j3-env-overlay-") as tmp:
        home = Path(tmp)
        dev = home / "preview"
        (dev / "extension").mkdir(parents=True)
        (dev / "producer").mkdir()
        producer = extract(git_directory, dev / "producer")
        for name in EXTENSION:
            shutil.copyfile(SOURCE / name,dev / "extension" / name)
        shutil.copyfile(SOURCE / "project.godot",dev / "project.godot")
        for name in ("probe.gd","sheet.gd"):
            shutil.copyfile(HERE / name,dev / name)
        env = dict(os.environ,HOME=tmp,XDG_CACHE_HOME=str(home/"cache"),
                   XDG_CONFIG_HOME=str(home/"config"),XDG_DATA_HOME=str(home/"data"),
                   GODOT_SILENCE_ROOT_WARNING="1")

        def native(*args, code=0):
            proc = subprocess.run([str(engine),*args],cwd=dev,env=env,text=True,
                                  capture_output=True,timeout=90)
            log = proc.stdout+"\n"+proc.stderr
            require(proc.returncode == code and not re.search(r"ERROR:|WARNING:|Parse Error|FATAL:",log),log[-3800:])
            return log

        require(native("--version").strip() == ENGINE,"engine version")
        flags = ("--headless","--path",str(dev))
        native(*flags,"--editor","--import")
        native(*flags,"--fixed-fps","60","--quit-after","560")
        svg = dev / "poses.svg"
        def probe(expect=""):
            svg.unlink(missing_ok=True)
            log = native(*flags,"--fixed-fps","60","--script","res://probe.gd",code=2 if expect else 0)
            tag = "ENVIRONMENT_PROBE "
            rows = [json.loads(s[len(tag):]) for s in log.splitlines() if s.startswith(tag)]
            require(len(rows) == 1,"missing or duplicate native receipt")
            if expect:
                require(expect in rows[0]["errors"], "wrong control rejection: " + log[-2000:])
                return None
            require(rows[0]["errors"] == [],"native rejected healthy fixture")
            return rows[0]["stats"],svg.read_bytes()

        first = probe()
        for name, old, new, label in MUTATIONS:
            path = dev / "extension" / name
            content = path.read_text(encoding="utf-8")
            require(content.count(old) == 1,"control source drift: "+old)
            try:
                path.write_text(content.replace(old,new),encoding="utf-8")
                probe(label)
            finally:
                path.write_text(content,encoding="utf-8")
        require(probe() == first,"native replay diverged")
        stats, diagram = first
        receipt = {**metadata(producer),"stats":stats}
        validate(receipt,diagram)
        if show:
            subprocess.run([str(engine),"--path",str(dev)],cwd=dev,env=env,check=True)
        return receipt, diagram


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot",required=True,type=Path)
    cli.add_argument("--producer-git",required=True,type=Path)
    cli.add_argument("--capture",type=Path,help="capture in a new directory instead of comparing")
    cli.add_argument("--show",action="store_true",help="open preview after replay (requires graphical desktop)")
    a = cli.parse_args()
    receipt, svg = run(a.godot.resolve(),a.producer_git.resolve(),a.show)
    record = (json.dumps(receipt,ensure_ascii=False,sort_keys=True,indent=2)+"\n").encode()
    if a.capture:
        a.capture.mkdir(exist_ok=False)
        (a.capture/"receipt.json").write_bytes(record)
        (a.capture/"poses.svg").write_bytes(svg)
    else:
        require(record == (EVIDENCE/"receipt.json").read_bytes(),"frozen receipt differs")
        require(svg == (EVIDENCE/"poses.svg").read_bytes(),"frozen SVG differs")
    print("PASS",receipt["stats"]["frames"],"native ticks,",len(MUTATIONS),"controls,",sha(record))


if __name__ == "__main__":
    main()
