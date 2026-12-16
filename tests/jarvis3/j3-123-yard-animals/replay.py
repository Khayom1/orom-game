#!/usr/bin/env python3
"""Read-only original horse/chicken preview and isolated target-native QA."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET

TEST=Path(__file__).resolve().parent
SLUG=TEST.name
ROOT=TEST.parents[2]
SOURCE=ROOT/"prototypes"/"jarvis3"/SLUG
EVIDENCE=ROOT/"docs"/"evidence"/"jarvis3"/SLUG
ENGINE="4.6.3.stable.official.7d41c59c4"
BINARY="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
BASELINE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
BROKEN=(
    ("yard_visual.gd","mi.visible=i==tier","mi.visible=true","inactive geometry is visible"),
    ("yard_visual.gd",'var walk:=1.0 if clip=="walk" else 0.0','var walk:=0.0',"walk lift absent"),
    ("yard_visual.gd","CHICKEN_OFFSETS := [.0,.5]","CHICKEN_OFFSETS := [.0,.0]","invalid planted support count"),
    ("yard_visual.gd","dip=-.047-.074*strike","dip=-.047-.126*strike","action geometry penetrated ground"),
    ("yard_visual.gd","var ankle:=toe+Vector3.UP*foot_thickness","var ankle:=toe+Vector3.UP*(foot_thickness+.04)","solved bone chain disconnected"),
    ("yard_visual.gd","body.position.y=bob","position.x+=.002\n body.position.y=bob","root transform changed"),
    ("preview.gd","camera.size=3.2","camera.size=.77","projected camera crop"),
)


def need(ok,why):
    if not ok:
        raise ValueError(why)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_sha(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file,"sha256").hexdigest()


def inputs():
    prod=[SOURCE/n for n in ("project.godot","preview.tscn","preview.gd","yard_visual.gd","lofts.gd","contract.json")]
    tests=[TEST/n for n in ("probe.gd","plate.gd")]
    return {p.name:p.read_bytes() for p in prod+tests}


def run(engine,root,args):
    env=dict(os.environ,HOME=str(root),LC_ALL="C",XDG_CONFIG_HOME=str(root/"config"),
             XDG_DATA_HOME=str(root/"data"),XDG_CACHE_HOME=str(root/"cache"))
    return subprocess.run((str(engine),"--headless","--path",str(root),*args),
                          capture_output=True,timeout=35,env=env,cwd=root)


def prepare(root,data):
    root.mkdir()
    for path,raw in data.items():
        (root/path).write_bytes(raw)


def validate_projection(raw,faces):
    need(0<len(raw)<175000,"projection size")
    svg=ET.fromstring(raw)
    ns="{http://www.w3.org/2000/svg}"
    need(svg.tag==ns+"svg" and svg.attrib["viewBox"]=="0 0 1180 713","projection viewport")
    need(len(list(svg.iter(ns+"path")))==faces+6,"projection facet count")
    need(all(x.tag in {ns+y for y in ("svg","title","rect","text","path","ellipse")} and
        not any("href" in k or k.startswith("on") for k in x.attrib) for x in svg.iter()),
        "unexpected projection code or reference")


def take(engine,scratch,data,i):
    root=scratch/f"positive-{i}"
    prepare(root,data)
    for args in (("--editor","--import"),("--quit-after","6")):
        result=run(engine,root,args)
        need(result.returncode==0 and not result.stderr.strip() and ENGINE.encode() in result.stdout and
             b"ERROR:" not in result.stdout,"Godot import/preview diagnostics: "+repr((result.stdout+result.stderr)[-900:]))
    result=run(engine,root,("--script","res://probe.gd"))
    lines=[x.removeprefix(b"J3_YARD ") for x in result.stdout.splitlines() if x.startswith(b"J3_YARD ")]
    need(result.returncode==0 and not result.stderr.strip() and len(lines)==1,
        "Godot native diagnostics: "+repr((result.stdout+result.stderr)[-900:]))
    stats=json.loads(lines[0])
    sv=(root/"poses.svg").read_bytes()
    validate_projection(sv,stats["svg_facets"])
    return stats,sv


def broken(engine,scratch,data,i):
    path,before,after,why=BROKEN[i]
    fixture=data.copy()
    need(fixture[path].count(before.encode())==1,"regression anchor changed")
    fixture[path]=fixture[path].replace(before.encode(),after.encode())
    root=scratch/f"negative-{i}"
    prepare(root,fixture)
    result=run(engine,root,("--script","res://probe.gd"))
    need(result.returncode==2 and ("J3_YARD_FAIL: "+why).encode() in result.stderr.splitlines()
         and b"J3_YARD " not in result.stdout,"missing negative control "+why+": "+repr((result.stdout+result.stderr)[-900:]))
    return why


def validate(contract,rows):
    need(contract["schema"]=="orom.j3.lr123.yard-visual/1" and
         set(rows["species"])==set(contract["species"])=={"horse","chicken"},"scope/contract")
    for name,r in rows["species"].items():
        s=contract["species"][name]
        need(s["lod_triangles"]==r["triangles"] and s["surfaces"]==r["active_surfaces"] and
             s["meters_above_ground"]==r["body_height_m"] and len(r["peak_lift_m"])==s["leg_count"] and
             set(s["clips_us"])==set(r["tip_y_ranges_m"]),"production receipt vs contract")
    need(contract["budget"]=={"opaque_untextured_materials":1,"texture_pixels":0,
                              "cast_shadow_in_fixture":False},"budget shape")


def replay(engine):
    need(engine.is_file() and file_sha(engine)==BINARY,"wrong 4.6.3 engine binary")
    data=inputs()
    with tempfile.TemporaryDirectory(prefix="orom-yard-") as t:
        root=Path(t)
        with ThreadPoolExecutor(max_workers=2) as pool:
            x,y=pool.map(lambda i:take(engine,root,data,i),(0,1))
            knocks=list(pool.map(lambda i:broken(engine,root,data,i),range(len(BROKEN))))
    need(x==y,"fresh native repetitions disagree")
    rows,svg=x
    validate(json.loads(data["contract.json"]),rows)
    need(inputs()==data and file_sha(engine)==BINARY,"bytes changed during replay")
    evidence={"schema":"orom.j3.lr123.yard-receipt/1","baseline":BASELINE,
              "engine_version":ENGINE,"engine_sha256":BINARY,"native_repetitions":2,
              "source_sha256":{k:sha(v) for k,v in sorted(data.items())},
              "runner_sha256":file_sha(Path(__file__)),"svg_sha256":sha(svg),
              "negative_controls":knocks,"native":rows,
              "scope":"Godot 4.6.3 Linux desktop headless, CPU diagram only; no stock gameplay, GPU, APK or A35."}
    return (json.dumps(evidence,sort_keys=True,indent=2,allow_nan=False)+"\n").encode(),svg


def main():
    parse=argparse.ArgumentParser(description=__doc__)
    parse.add_argument("--godot",type=Path,required=True)
    parse.add_argument("--capture",type=Path)
    ns=parse.parse_args()
    need(not ns.godot.is_symlink(),"engine symlink")
    receipt,svg=replay(ns.godot.resolve())
    if ns.capture:
        ns.capture.mkdir(parents=True,exist_ok=False)
        (ns.capture/"receipt.json").write_bytes(receipt)
        (ns.capture/"poses.svg").write_bytes(svg)
    else:
        need((EVIDENCE/"receipt.json").read_bytes()==receipt and (EVIDENCE/"poses.svg").read_bytes()==svg,
             "stored evidence mismatch")
    print("horse/chicken: two native captures and seven deliberate controls passed")


if __name__=="__main__":
    main()
