#!/usr/bin/env python3
"""Exact offline animal family replay; never opens a stock project or user files."""
from __future__ import annotations
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET

SLUG="j3-123-animal-family"
TEST=Path(__file__).resolve().parent
BASE=TEST.parents[2]
SOURCE=BASE/"prototypes"/"jarvis3"/SLUG
EVIDENCE=BASE/"docs"/"evidence"/"jarvis3"/SLUG
VERSION="4.6.3.stable.official.7d41c59c4"
PIN="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
BASELINE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
MUTANTS=(
    ("animal_visual.gd","m.visible=n==level","m.visible=true","one visible LOD"),
    ("animal_visual.gd","walk=1.0","walk=0.0","walk clearance absent or unbounded"),
    ("animal_visual.gd","[0.0,.55,.25,.80]","[0.0,0.0,0.0,0.0]","four-beat support"),
    ("animal_visual.gd","(reach+angle.y)*size_scale","(reach+angle.y-.025)*size_scale","floor penetration"),
    ("animal_visual.gd","degrees=-72.0","degrees=0.0","muzzle interaction poses absent"),
    ("preview.gd","camera.size=3.0","camera.size=.55","display camera cropped"),
)


def require(value,error):
    if not value:
        raise ValueError(error)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def sha_file(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream,"sha256").hexdigest()


def local_sources():
    return {p.name:p.read_bytes() for p in
        [SOURCE/n for n in ("project.godot","preview.tscn","preview.gd","animal_visual.gd","animal_meshes.gd","contract.json")]
        +[TEST/n for n in ("probe.gd","sheet.gd")]}


def run_process(godot,root,flags):
    env=dict(os.environ,HOME=str(root),LC_ALL="C",XDG_CACHE_HOME=str(root/"cache"),
             XDG_CONFIG_HOME=str(root/"config"),XDG_DATA_HOME=str(root/"data"))
    return subprocess.run([str(godot),"--headless","--path",str(root),*flags],env=env,
                          cwd=root,timeout=40,capture_output=True)


def prepare(directory,sources):
    directory.mkdir()
    for name,data in sources.items():
        (directory/name).write_bytes(data)


def validate_sheet(raw,expected_faces):
    require(0<len(raw)<175000,"projection size")
    svg=ET.fromstring(raw)
    ns="{http://www.w3.org/2000/svg}"
    require(svg.tag==ns+"svg" and svg.attrib.get("viewBox")=="0 0 1312 690","projection root")
    require(len(list(svg.iter(ns+"path")))==expected_faces+8,"projection face/bars count")
    require(not any(x.tag not in {ns+y for y in ("svg","ellipse","title","text","path","rect")} for x in svg.iter()),
            "unexpected SVG element")
    require(not any(any("href" in k or k.startswith("on") for k in x.attrib) for x in svg.iter()),"unexpected SVG reference")


def capture(godot,base,sources,index):
    home=base/("reference-"+str(index))
    prepare(home,sources)
    for flags in (("--editor","--import"),("--quit-after","6")):
        p=run_process(godot,home,flags)
        require(p.returncode==0 and VERSION.encode() in p.stdout and not p.stderr.strip() and
                b"ERROR:" not in p.stdout,f"editor or main fixture run: {(p.stderr+p.stdout)[-800:]!r}")
    p=run_process(godot,home,("--script","res://probe.gd"))
    rows=[l[len(b"J3_123_ANIMAL "):] for l in p.stdout.splitlines() if l.startswith(b"J3_123_ANIMAL ")]
    require(p.returncode==0 and not p.stderr.strip() and len(rows)==1,f"native probe: {(p.stderr+p.stdout)[-800:]!r}")
    row=json.loads(rows[0])
    svg=(home/"poses.svg").read_bytes()
    validate_sheet(svg,row["diagram_faces"])
    return row,svg


def reject(godot,base,sources,index):
    source,old,new,why=MUTANTS[index]
    data=sources.copy()
    old=old.encode()
    require(data[source].count(old)==1,"mutation anchor changed")
    data[source]=data[source].replace(old,new.encode())
    home=base/("control-"+str(index))
    prepare(home,data)
    p=run_process(godot,home,("--script","res://probe.gd"))
    require(p.returncode==2 and ("J3_123_FAIL: "+why).encode() in p.stderr.splitlines() and
            b"J3_123_ANIMAL " not in p.stdout,f"negative control did not fail {why}: {(p.stdout+p.stderr)[-800:]!r}")
    return why


def validate_contract(contract,row):
    require(contract["schema"]=="orom.j3.lr123.animal-visual/1","contract schema")
    require(set(row["animals"])==set(contract["identity"])=={"cattle","goat"},"species identity")
    for name,v in row["animals"].items():
        require(v["withers_m"]==contract["meters_withers"][name] and
                v["triangle_counts"]==[contract["lod"][str(i)][name+"_triangles"] for i in range(2)] and
                v["surface_counts"]==[contract["lod"]["surfaces_per_active_animal"]]*2 and
                v["unique_meshes_two_lods"]==contract["lod"]["unique_meshes_per_animal_across_both_lods"] and
                set(v["nose_m"])==set(contract["rig"]["clip_period_us"]),"mesh/motion metadata")
    require(contract["lod"]["texture_pixels"]==0 and contract["rig"]["target_desktop_engine"]==VERSION,
            "texture and engine contract")


def replay(godot):
    require(godot.is_file() and not godot.is_symlink() and sha_file(godot)==PIN,"expected official 4.6.3 executable")
    sources=local_sources()
    with tempfile.TemporaryDirectory(prefix="orom-animal-family-") as temp:
        base=Path(temp)
        with ThreadPoolExecutor(max_workers=2) as pool:
            a,b=list(pool.map(lambda n:capture(godot,base,sources,n),(0,1)))
            rejects=list(pool.map(lambda n:reject(godot,base,sources,n),range(len(MUTANTS))))
    require(a==b,"fresh processes disagree")
    row,svg=a
    validate_contract(json.loads(sources["contract.json"]),row)
    require(local_sources()==sources and sha_file(godot)==PIN,"source or executable changed")
    return {"schema":"orom.j3.lr123.animal-family-receipt/1","baseline":BASELINE,"godot_binary_sha256":PIN,
            "godot_version":VERSION,"fresh_native_repetitions":2,"negative_controls":rejects,
            "source_sha256":{k:sha(v) for k,v in sorted(sources.items())},
            "projection_sha256":sha(svg),"replay_sha256":sha(Path(__file__).read_bytes()),
            "projection_kind":"CPU polygon diagram from actual Godot mesh and poses, not GPU capture.",
            "measurement":row,"scope":"Isolated Godot 4.6.3 desktop headless, no stock game, AI, mobile or device acceptance."},svg


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot",required=True,type=Path)
    cli.add_argument("--capture",type=Path,help="new output directory; default verifies archived evidence")
    a=cli.parse_args()
    if a.godot.is_symlink():
        cli.error("use the exact regular engine binary")
    d,svg=replay(a.godot.resolve())
    raw=(json.dumps(d,sort_keys=True,indent=2,allow_nan=False)+"\n").encode()
    if a.capture:
        a.capture.mkdir(parents=True,exist_ok=False)
        (a.capture/"receipt.json").write_bytes(raw)
        (a.capture/"poses.svg").write_bytes(svg)
    else:
        require((EVIDENCE/"receipt.json").read_bytes()==raw and (EVIDENCE/"poses.svg").read_bytes()==svg,
                "archived animal evidence differs")
    print(f'{len(d["measurement"]["animals"])} species, two exact Godot captures, {len(MUTANTS)} negative controls.')


if __name__=="__main__":
    main()
