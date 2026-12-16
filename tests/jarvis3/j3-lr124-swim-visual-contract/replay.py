"""Replay a native detached visual receipt. Never executes J2 or imports stock."""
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
IP = "e06bf3f36bf7210946a4b0a61ddf103053df3c6e"
IP_TREE = "9a495325081a9d3dfa5261fbc694bc10a1633f57"
LEDGER = "a58a9f80917050b6cda9dce8d2f3796e93232d90"
V = "603fa29c489ac322b9cd8bd7e84c32725943a54d"
V_TREE = "9839b3946a7c78d5b3f93f8f194e46c6263e5582"
H = "d834991b5b2d38825b6149fc04fee526568db7dc"
H_TREE = "a931e9f0520f8848eb807dac2cd1343908117779"
STOCK_PARENT = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
V_SLUG = "j3-123-human-swim-seat"
H_SLUG = "j3-123-human-motion"
V_RECEIPT = "b57844798498f3f222e6b2d1e4766799c80e7fc9e0bc44cb51200558aa31b279"
H_RECEIPT = "1a5504c22dac6269de40f7d92b5533f22aa62358a5500f9f24578f7f4d427d80"
AUTHOR_SHA = "a69c50ce27f9fd2ea74c99a2cb6c3f06d9e4cb006183ce90f0a4256f0f54a145"
PEER_SHA = "86b61cceffc30a86c7b4c042da93c040b7c01ba698b10276b78d6e9b4f63104f"
PACKET = "docs/evidence/lr113-a-swim-visual-boundary-review/"
PACKET_BLOBS = {
    "README.md": "ecf691352e8d1612bf2cab54c798261661a91a06",
    "author/README.md": "f8ab646879fef40b8561ddcae0a501f3f14fb16c",
    "author/detached_swim_visual_boundary.py": "73b2606c2a5db9a37a6f723c75f806d7dcb03b4f",
    "author/freeze-manifest.json": "bd35e2901c09f50c42c151b2f468ec38e04c35ed",
    "author/handoff.NON_RUNNABLE.json": "51b0428c3707ea8a2b55065d6de77c8f265e52e8",
    "author/public-j3-c5-preimages.json": "8fe359972ca60f544c91e119bd507c667473e431",
    "author/source-replay.json": "57a7b024c8934b1e6c85b424fc29abef60bd03a4",
    "peer/README.md": "67067b1f88951582049f24baac262233d89dcef5",
    "peer/SHA256SUMS": "f29081ea930b43d87b06bb7ff4b81b4cae53371f",
    "peer/freeze-manifest.json": "17facca69522efff61ed7422555d6bc49e245dfb",
    "peer/independent-swim-visual-result.json": "e550192a56eee6c434967a2eafc7c3b6ced05b5b",
    "peer/public-c5-peer-pins.json": "4d90290a6f666202da199b549a8d7044a9331007",
    "peer/review_swim_visual.py": "170b9ff5876cc7d2108e168e72fde3419c87be29",
}
RECEIPT_SOURCE = [SOURCE / n for n in ("fixture_label.gd","pin_manifest.json","project.godot")]
RECEIPT_SOURCE.extend(HERE / n for n in ("probe.gd","diagram.gd","replay.py","test_receipt.py"))
VISUAL = ("extension.tscn","environment_input.gd","environment_motion.gd","environment_readback.gd","poses.gd")
HUMAN = ("human_rig.tscn","motion.gd","motion_input.gd","motion_readback.gd","rig.gd","hand_motion.gd")
VERDICTS = "05a32f05be7425dfaa956585ac71b8ae5eb00f8bfbeddf6980de3aa98d2e79d7"
TRACE = "0bc20c0e791f04011d430840fb17e250ab0fbaf6c0a6dfccbc43889a7a847b75"
CONTROLS = [
    ("if game != visual or not _samples.has(game):","if not _samples.has(game):","equal native sequence not identity"),
    ('or s.get("role") != scope.role or not integer','or not integer',"wrong role"),
    ("or s.epoch != scope.epoch","","wrong epoch"),
    ('return verdict("hold_no_common_producer_scope")','return verdict("information_only",LABEL)',"raw poisoned objects"),
    ('typeof(i.get("water_y")) != TYPE_FLOAT or i.water_y != 0.78','not finite(i.get("water_y"),0.52,1.03)',
     "visual input water_y"),
    ('out[field] = false','out[field] = field == "may_command_visual"',"authority flag changed"),
    (' or not integer(o.get("result"),0,0)','',"native stale echo denied"),
    ('result.make_read_only()','pass',"snapshot not immutable"),
]


def require(ok, why):
    if not ok:
        raise ValueError(why)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def sha_file(file):
    h = hashlib.sha256()
    with file.open("rb") as handle:
        for chunk in iter(lambda:handle.read(1<<20),b""):
            h.update(chunk)
    return h.hexdigest()


def git_control(git_dir):
    env = dict(os.environ,GIT_ALLOW_PROTOCOL="",GIT_NO_LAZY_FETCH="1",GIT_OPTIONAL_LOCKS="0",GIT_NO_REPLACE_OBJECTS="1")
    def git(*args):
        return subprocess.check_output(["git","--git-dir="+str(git_dir),*args],env=env,timeout=30)
    def commit(rev, tree):
        buf = git("cat-file","commit",rev)
        require(hashlib.sha1((b"commit %d\0"%len(buf))+buf).hexdigest()==rev,"commit hash")
        require(buf.splitlines()[:2]==[b"tree "+tree.encode(),b"parent "+STOCK_PARENT.encode()], "parent/tree")
    for rev, tree in [(IP,IP_TREE),(V,V_TREE),(H,H_TREE)]:
        commit(rev,tree)
    names = git("diff-tree","-r","--no-commit-id","--name-status",STOCK_PARENT,IP).decode().splitlines()
    require(set(names)=={"A\t"+PACKET+p for p in PACKET_BLOBS},"not the exact thirteen-file J2 release")
    parts = {}
    for path, blob in PACKET_BLOBS.items():
        data = git("cat-file","blob",f"{IP}:{PACKET}{path}")
        require(hashlib.sha1((b"blob %d\0"%len(data))+data).hexdigest()==blob,"packet file "+path)
        parts[path] = data
    require(sha(parts["author/detached_swim_visual_boundary.py"])==AUTHOR_SHA
            and sha(parts["peer/independent-swim-visual-result.json"])==PEER_SHA,"packet witnesses")
    peer = json.loads(parts["peer/independent-swim-visual-result.json"])["independent"]
    require(peer["test_count"]==185 and peer["outcomes"]["information_only"]==10 and peer["raw_calls_ever_permitted"]==0
            and peer["action_flags_always_false"]==9 and peer["toy_cue_is_only_fixed_static_text"] is True,"J2 peer semantics")
    hold = json.loads(parts["author/handoff.NON_RUNNABLE.json"])
    require(hold["raw_comparable"] is False and hold["native_integration"]=="HOLD"
            and hold["real_actions_permitted"] is False,"release source remains held")
    def materialize(dest, rev, slug, receipt_pin, files):
        record = git("cat-file","blob",f"{rev}:docs/evidence/jarvis3/{slug}/receipt.json")
        require(sha(record)==receipt_pin,"C5 source receipt")
        observed = json.loads(record)["source_sha256"]
        dest.mkdir()
        for p in files:
            data = git("cat-file","blob",f"{rev}:prototypes/jarvis3/{slug}/{p}")
            require(sha(data)==observed[p],f"C5 source {p}")
            (dest/p).write_bytes(data)
    return materialize


def evidence_constants():
    manifest = json.loads((SOURCE/"pin_manifest.json").read_text(encoding="utf-8"))
    expected = manifest["release_evidence"]
    require([expected[k] for k in ("reciprocal_ledger_commit","j2_public_commit","j2_tree","j2_author_sha256","j2_peer_sha256")] ==
            [LEDGER,IP,IP_TREE,AUTHOR_SHA,PEER_SHA],"pin manifest")
    require(expected["j2_author_or_peer_executed"] is False and manifest["may_command_visual"] is False
            and manifest["raw_producers_joinable"] is False and manifest["stock_or_native_game_authority"] is False,
            "manifest operational scope")
    return {"scope":"LR-124 detached swim visual verification. Fixed label only; no raw game/visual bridge.",
            "engine":ENGINE,"engine_sha256":ENGINE_SHA,"reciprocal_ledger":LEDGER,"j2_commit":IP,"j2_tree":IP_TREE,
            "j2_packet_files":len(PACKET_BLOBS),"j2_peer":{"holds":175,"toy_labels":10,"raw_admissions":0},
            "j2_author_executed":False,"c5_visual_commit":V,"c5_visual_tree":V_TREE,"c5_human_commit":H,
            "c5_human_tree":H_TREE,"c5_visual_receipt_sha256":V_RECEIPT,"c5_human_receipt_sha256":H_RECEIPT,
            "source_sha256":{p.name:sha_file(p) for p in RECEIPT_SOURCE},"native_runs":2,
            "rejected_controls":[n[2] for n in CONTROLS]}


def validate(receipt, svg):
    base = evidence_constants()
    require(set(receipt)==set(base)|{"native"},"receipt fields")
    for k,v in base.items():
        require(type(v) is type(receipt[k]) and v==receipt[k],k)
    fixed = {"false_rights_checks":405,"holds":42,"labels":3,"native_ticks":383,"raw_admissions":0,
             "raw_property_reads":0,"socket_max_error_um":0,"trace_phase_wraps":2,"trace_values":200,
             "trace_sha256":TRACE,"verdict_sha256":VERDICTS,"diagram_sha256":sha(svg)}
    coords = {"compatible_local_control":1,"creek_immersion_um":989998,"lake_immersion_um":1040000,
              "local_deep_lake":7,"raw_creek":7,"raw_lake":7,"shifted_local_control":10,"synthetic_actor_shift_um":20}
    a = receipt["native"]
    require(set(a)==set(fixed)|{"coordinates","trace_head_min_um","trace_palm_ranges_um"},"native marks")
    for k,v in {**fixed,"coordinates":coords}.items():
        require(json.dumps(a[k],sort_keys=True)==json.dumps(v,sort_keys=True),k)
    require(type(a["trace_head_min_um"]) is int and 60000<a["trace_head_min_um"]<70000,"native head clearance")
    require(len(a["trace_palm_ranges_um"])==2 and all(type(n) is int and 340000<n<435000 for n in a["trace_palm_ranges_um"]),
            "native stroke range")
    doc = ET.fromstring(svg)
    ns = "{http://www.w3.org/2000/svg}"
    require(doc.tag==ns+"svg" and 9000<len(svg)<15000 and len(doc.findall(ns+"path"))==8,"plot envelope")
    for tag in doc.iter():
        require(tag.tag in {ns+s for s in ("svg","title","rect","path","text")}
                and all("href" not in k and not k.startswith("on") for k in tag.attrib),"plot scope")


def run(engine, store):
    require(sha_file(engine)==ENGINE_SHA,"wrong official engine")
    materialize = git_control(store)
    with tempfile.TemporaryDirectory(prefix="orom-lr124-swim-witness-") as t:
        home = Path(t)
        dev = home/"fixture"
        dev.mkdir()
        materialize(dev/"extension",V,V_SLUG,V_RECEIPT,VISUAL)
        materialize(dev/"producer",H,H_SLUG,H_RECEIPT,HUMAN)
        (dev/"contract").mkdir()
        index = dev/"contract"/"fixture_label.gd"
        shutil.copyfile(SOURCE/"fixture_label.gd",index)
        shutil.copyfile(SOURCE/"project.godot",dev/"project.godot")
        for f in ("probe.gd","diagram.gd"):
            shutil.copyfile(HERE/f,dev/f)
        env = dict(os.environ,HOME=t,XDG_CACHE_HOME=str(home/"cache"),XDG_CONFIG_HOME=str(home/"config"),
                   XDG_DATA_HOME=str(home/"data"),GODOT_SILENCE_ROOT_WARNING="1")
        def native(*args, code=0):
            proc = subprocess.run([str(engine),*args],cwd=dev,env=env,text=True,capture_output=True,timeout=50)
            log = proc.stdout+"\n"+proc.stderr
            require(proc.returncode==code and not re.search(r"SCRIPT ERROR|ERROR:|WARNING:|Parse Error|FATAL:",log),log[-3100:])
            return log
        require(native("--version").strip()==ENGINE,"wrong engine version")
        marks = ("--headless","--path",str(dev),"--fixed-fps","60","--script","res://probe.gd")
        plot = dev/"trace.svg"
        def probe(control=""):
            plot.unlink(missing_ok=True)
            log = native(*marks,code=2 if control else 0)
            tag = "VISUAL_CONTRACT "
            row = [json.loads(l[len(tag):]) for l in log.splitlines() if l.startswith(tag)]
            require(len(row)==1,"no native receipt")
            if control:
                require(any(control in x for x in row[0]["errors"]),"wrong control rejection: "+log[-1800:])
                return None
            require(row[0]["errors"]==[],"native failure")
            return row[0]["summary"],plot.read_bytes()
        first = probe()
        original = index.read_text(encoding="utf-8")
        for source, replacement, control in CONTROLS:
            require(original.count(source)==1,"control source drift: "+source)
            try:
                index.write_text(original.replace(source,replacement),encoding="utf-8")
                probe(control)
            finally:
                index.write_text(original,encoding="utf-8")
        require(probe()==first,"healthy receipt replay differs")
        stats, svg = first
        receipt = {**evidence_constants(),"native":stats}
        validate(receipt,svg)
        return receipt,svg


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot",required=True,type=Path)
    parser.add_argument("--git-dir",required=True,type=Path,help="local exact J2 and C5 object store")
    parser.add_argument("--capture",type=Path,help="new evidence directory")
    args = parser.parse_args()
    receipt, svg = run(args.godot.resolve(),args.git_dir.resolve())
    raw = (json.dumps(receipt,sort_keys=True,indent=2,ensure_ascii=False)+"\n").encode()
    if args.capture:
        args.capture.mkdir(exist_ok=False)
        (args.capture/"receipt.json").write_bytes(raw)
        (args.capture/"trace.svg").write_bytes(svg)
    else:
        require(raw==(DOCS/"receipt.json").read_bytes(),"frozen receipt differs")
        require(svg==(DOCS/"trace.svg").read_bytes(),"frozen plot differs")
    print("PASS",receipt["native"]["native_ticks"],"native steps;",len(CONTROLS),"controls;",sha(raw))


if __name__ == "__main__":
    main()
