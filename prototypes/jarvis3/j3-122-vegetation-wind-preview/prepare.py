"""Stage an isolated preview from exactly pinned J3-010 Git blobs.

No Git mutation, network, checkout, Godot user data, or stock asset writes.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

PRODUCER = "c5ed58ebd8a3decc7a4949d0f76bb4a07e9ae454"
TREE = "f7787893536a30cf2ccd4dc4190afc5ba901892a"
PREFIX = "assets/jarvis3/j3-010-native-vegetation"
FILES = {
    "alpine_cushion_far.gltf":"327f8a42a22eb55b2e4227e171230014b4e4e1e9",
    "alpine_cushion_near.gltf":"e6a296ff40f236f3d85350fbae0580962086edde",
    "manifest.json":"9385e1a4baaec0a9f437fb6075ca9f640e446466",
    "mountain_juniper_far.gltf":"9054f1dfdc19585a0654bcb5f6ecbe2cf2d0aaa5",
    "mountain_juniper_near.gltf":"05099b781789a255f0cd21b5161a74612b4c25f2",
    "sage_scrub_far.gltf":"4037b56ca486fcbed699b1499837664f4951d26b",
    "sage_scrub_near.gltf":"3c86c10a28d4aced6c80ab14562fae65f2711be6",
}
REPLAY = ["project.godot","preview.tscn","preview.gd","phase.gd","sway.gdshader"]


def git_read(d: Path, *args: str) -> bytes:
    env = {k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
    env |= {"GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,"GIT_OPTIONAL_LOCKS":"0"}
    return subprocess.run(["git","--no-replace-objects","-c","protocol.allow=never","--git-dir",str(d),*args],
                          capture_output=True,env=env,check=True,timeout=15).stdout


def git_object(d: Path, kind: str, oid: str) -> bytes:
    result = git_read(d,"cat-file",kind,oid)
    actual = hashlib.sha1(kind.encode()+b" "+str(len(result)).encode()+b"\0"+result).hexdigest()
    if actual!=oid:
        raise ValueError("wrong exact Git object")
    return result


def verify_tree_bindings(repo: Path) -> None:
    found = {}
    for entry in git_read(repo,"--literal-pathspecs","ls-tree","-r","-z",PRODUCER,"--",PREFIX).split(b"\0")[:-1]:
        meta, path = entry.decode("ascii").split("\t", 1)
        mode, kind, sha = meta.split()
        if mode!="100644" or kind!="blob" or not path.startswith(PREFIX+"/"):
            raise ValueError("unexpected producer path or file mode")
        relative = path[len(PREFIX)+1:]
        if relative in found:
            raise ValueError("producer path repeated")
        found[relative] = sha
    if found!=FILES:
        raise ValueError("producer tree file bindings do not match")


def verify_files(data: dict[str, bytes]) -> dict:
    if set(data)!=set(FILES):
        raise ValueError("producer paths do not match")
    for name,raw in data.items():
        if hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest()!=FILES[name]:
            raise ValueError("wrong pinned producer blob: "+name)
    pin=json.loads(data["manifest.json"])
    if set(pin["files"])!=set(data)-{"manifest.json"} or pin["scope"]!="j3-010-native-vegetation":
        raise ValueError("producer manifest scope")
    for name,raw in data.items():
        if name=="manifest.json":
            continue
        info=pin["files"][name]
        if len(raw)!=info["bytes"] or hashlib.sha256(raw).hexdigest()!=info["sha256"]:
            raise ValueError("producer SHA-256 manifest differs: "+name)
    return pin


def prepare(git_dir:Path, output:Path) -> dict:
    repo=git_dir.resolve()
    project=output.absolute()
    # Never add files to an existing directory or a symlink.
    if project.exists() or project.is_symlink():
        raise ValueError("destination already exists")
    commit=git_object(repo,"commit",PRODUCER)
    if commit.splitlines()[0]!=b"tree "+TREE.encode():
        raise ValueError("producer tree not pinned")
    git_object(repo,"tree",TREE)
    verify_tree_bindings(repo)
    data={name:git_object(repo,"blob",oid) for name,oid in FILES.items()}
    pin=verify_files(data)
    here=Path(__file__).resolve().parent
    project.mkdir(parents=False)
    assets=project/"pack"
    assets.mkdir()
    for name in REPLAY:
        shutil.copyfile(here/name,project/name)
    for name,raw in data.items():
        (assets/name).write_bytes(raw)
    return {"producer_commit":PRODUCER,"producer_tree":TREE,"producer_path":PREFIX,
            "meshes":len(pin["files"]),"bytes":sum(x["bytes"] for x in pin["files"].values())}


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    try:
        print(json.dumps(prepare(**vars(p.parse_args())),sort_keys=True))
    except (ValueError,OSError,KeyError,subprocess.SubprocessError) as exc:
        print("REFUSED: "+str(exc),file=sys.stderr)
        sys.exit(1)
