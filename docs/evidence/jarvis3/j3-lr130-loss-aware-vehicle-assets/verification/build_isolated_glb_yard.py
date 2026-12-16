#!/usr/bin/env python3
"""Build a scratch-only public yard for physically controlled glTF/GLB comparison."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import sys
import tempfile

from contract import BASE_ART_SHA,BASE_MOUNT_SHA,BASE_RELEASE,PACK_REV,canon,digest,json_clean,need,package,parity,safe_file

# This was the exact public visual renderer-side script, not a physics file.
VISUAL_SHA="3b22874b24712a6cd5fd0d199665896d672de9242db12ceec1b899a22384320d"
PROJECT_SHA="b2e0a3689bea86ce4697db8d133bad96ccb1df89d9f20e57b99b1c8babdb5b2a"
VISUAL_PATH="runtime/stage/stage_visual.gd"
AUTHORITY={
 "stock_authority":False,"device_authority":False,
}
DIRECT_FILES=frozenset({"project.godot","integration-manifest.json","data/detached_registry.json"})
GUARD_TOP=frozenset({"generated","runtime","packed","packed_assets"})


def stage(before,packed,mount_hash,out):
    need(out.parent.is_dir() and not out.exists(),"STAGE_OUTPUT","new isolated destination required")
    old=safe_file(before,"integration-manifest.json",500_000)
    need(digest(old)==BASE_MOUNT_SHA,"EXACT_PUBLISHED_RUNTIME","do not stage a derived or stock predecessor as source")
    spec=json_clean(old)
    original,old_assets,raw=package(before,"gltf",BASE_ART_SHA)
    repacked,new_assets,raw_pack=package(packed,"glb",mount_hash)
    parity(original,old_assets,repacked,new_assets)
    mesh_paths={v["path"] for v in old_assets.values()}|{"generated/manifest.json"}
    replacements={"generated/manifest.json":raw_pack}
    replacements.update({v["path"]:v["data"] for v in new_assets.values()})
    files={}
    roles={}
    for row in spec["files"]:
        name=row["path"]
        b=safe_file(before,name,8_000_000)
        need(digest(b)==row["sha256"],"BASELINE_RUNTIME_CHANGED","exact published source file replaced "+name)
        if name not in mesh_paths:
            files[name]=b
            roles[name]=row["role"]
    vis=files[VISUAL_PATH]
    project=safe_file(before,"project.godot")
    need(digest(vis)==VISUAL_SHA and digest(project)==PROJECT_SHA,"PHYSICAL_SOURCE_VISUAL_OR_PROJECT","base visual/project exact")
    script=vis.decode("utf8")
    original_line=' if x is Dictionary and x.get("schema") == "orom.lr127.vehicle-art/1" and x.get("no_engines_bays_or_mechanical_internals") == true:'
    replacement=(' if x is Dictionary and x.get("schema") == "orom.lr127.vehicle-art/1" and x.get("no_engines_bays_or_mechanical_internals") == true and '
                 f'x.get("transport_revision") == "{PACK_REV}" and FileAccess.get_sha256("res://generated/manifest.json") == "{mount_hash}":')
    need(script.count(original_line)==1 and script.count(' + ".gltf":')==1,"BASE_VISUAL_ADAPTER_SOURCE","narrow transport suffix input pin")
    files[VISUAL_PATH]=script.replace(original_line,replacement).replace(' + ".gltf":',' + ".glb":').encode()
    for name,w in replacements.items():
        need(name not in files,"STAGE_DUPLICATE_ROLE","explicit replacement same physical layout")
        files[name]=w
        roles[name]="art_manifest" if name=="generated/manifest.json" else "art_mesh"
    spec["edition"]="lr130_disposable_glb_physical_guard"
    spec["predecessor_mount_manifest_sha256"]=BASE_MOUNT_SHA
    spec["glb_transport_manifest_sha256"]=mount_hash
    spec["regenerated_art_evidence_sha256"]=mount_hash
    spec["source_release"]=BASE_RELEASE
    spec["files"]=[{"path":name,"sha256":digest(b),"role":roles[name]} for name,b in sorted(files.items())]
    files["project.godot"]=project
    files["integration-manifest.json"]=canonical_pretty(spec)
    with tempfile.TemporaryDirectory(prefix=".lr130-glb-physical-stage-",dir=out.parent) as w:
        stage=Path(w)/"root"
        stage.mkdir()
        for n,b in files.items():
            dest=stage/n
            dest.parent.mkdir(parents=True,exist_ok=True)
            dest.write_bytes(b)
        shutil.move(stage,out)
    return {"schema":"orom.lr130.disposable-glb-physical-stage-pin/1",
      "independent_scope":"separate scratch comparison; released stage untouched, not production or progressive-loader integration",
      "predecessor_mount_sha256":BASE_MOUNT_SHA,"glb_transport_manifest_sha256":mount_hash,
      "derived_comparison_mount_sha256":digest(files["integration-manifest.json"]),
      "stage_input_tree_for_physical_guard_sha256":physical_hash(out),
      "protected_non_visual_files_changed":False,
      "only_runtime_edit":{"path":VISUAL_PATH,"original_sha256":VISUAL_SHA,"derived_sha256":digest(files[VISUAL_PATH])},
      "files":{p:digest(b) for p,b in sorted(files.items())}}

def canonical_pretty(x):
    return (json.dumps(x,indent=2,sort_keys=True,allow_nan=False,ensure_ascii=True)+"\n").encode()

def physical_hash(root):
    full={}
    for f in root.rglob("*"):
        if not f.is_file():
            continue
        name=f.relative_to(root).as_posix()
        flags=set(f.relative_to(root).parts)
        if name not in DIRECT_FILES and (f.relative_to(root).parts[0] not in GUARD_TOP or
                                        flags & {".godot",".git",".runs","__pycache__"}):
            continue
        need(not f.is_symlink(),"PHYSICAL_TREE_PATH","nonregular physical witness file")
        full[name]=digest(f.read_bytes())
    return digest(canon(full))

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("before","packed","output","receipt"):
        p.add_argument("--"+k,type=Path,required=True)
    p.add_argument("--packed-sha256",required=True)
    a=p.parse_args()
    try:
        evidence=stage(a.before.resolve(),a.packed.resolve(),a.packed_sha256,a.output.absolute())
        a.receipt.write_bytes(canonical_pretty(evidence))
        print(evidence["stage_input_tree_for_physical_guard_sha256"])
    except (OSError,ValueError,TypeError,KeyError) as e:
        print("HOLD:",getattr(e,"code","PHYSICAL_PACK_STAGE"),str(e),file=sys.stderr)
        return 2
    return 0

if __name__=="__main__":
    raise SystemExit(main())
