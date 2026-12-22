#!/usr/bin/env python3
"""Rebuild twice; run native swept-geometry and original showroom tests in fresh scratch."""
from hashlib import sha256
from pathlib import Path
import argparse
import json
import os
import shutil
import subprocess
import sys
HERE=Path(__file__).resolve().parent
ENGINE="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
PROJECT="\n".join(("config_version=5","[application]",'config/name="LR127 Native Art Revision"',"[rendering]",
                   'renderer/rendering_method="gl_compatibility"',"[physics]",'3d/physics_engine="Jolt Physics"',"" ))

def need(x,msg):
    if not x: raise ValueError(msg)
def sha(b):
    return sha256(b).hexdigest()
def table(path):
    return {str(p.relative_to(path)):sha(p.read_bytes()) for p in path.rglob("*") if p.is_file()}
def payload(text,prefix):
    found=[line[len(prefix):] for line in text.splitlines() if line.startswith(prefix)]
    need(len(found)==1,"missing or duplicate native receipt: "+prefix)
    return json.loads(found[0])

def replay(a):
    need(a.work.parent.is_dir() and not a.work.exists(),"fresh isolated work dir")
    need(sha(a.engine.read_bytes())==ENGINE,"require exact official Godot 4.6.3 Linux")
    a.work.mkdir()
    xdg=a.work/"home";xdg.mkdir()
    env={**os.environ,"HOME":str(xdg),"GODOT_SILENCE_ROOT_WARNING":"1","PYTHONDONTWRITEBYTECODE":"1"}
    for key,tag in [("XDG_RUNTIME_DIR","runtime"),("XDG_CACHE_HOME","cache"),("XDG_CONFIG_HOME","cfg"),("XDG_DATA_HOME","data"),("TMPDIR","tmp")]:
        d=xdg/tag;d.mkdir(mode=0o700);env[key]=str(d)
    for loc in ("sweep","showroom"): (a.work/loc).mkdir()
    for loc,opt in [("sweep",[]),("showroom",["-O"])]:
        subprocess.run([sys.executable,*opt,"-B",str(HERE/"build_revision.py"),
            "--art-v1",str(a.art_v1),"--chassis",str(a.chassis_catalog),
            "--output",str(a.work/loc/"generated")],check=True,env=env,cwd=a.work,timeout=30)
    archdir=a.work/"sweep";room=a.work/"showroom"
    evidence=table(archdir/"generated")
    need(len(evidence)==41 and evidence==table(room/"generated"),"forty indexed meshes and locked manifest must cold-replay")
    lock=HERE/"vehicle-art-manifest.json"
    if lock.is_file():
        need(sha(lock.read_bytes())==evidence["manifest.json"],"art revision differs from frozen lock")
    (archdir/"project.godot").write_text(PROJECT)
    original=("project.godot","showroom.gd","showroom.tscn","model_visual.gd")
    for n in original: shutil.copyfile(a.art_v1/"project"/n,room/n)
    shutil.copyfile(a.art_v1/"tests/art_fixture.gd",room/"art_fixture.gd")
    runtime=archdir/"runtime"
    for dest,src in [("stage/stage_visual.gd",a.stage_visual),
        ("chassis/road_chassis_3d.gd",a.chassis_runtime),("chassis/chassis_catalog.gd",a.chassis_catalog)]:
        p=runtime/dest;p.parent.mkdir(exist_ok=True,parents=True);shutil.copyfile(src,p)
    shutil.copyfile(HERE/"arch_probe.gd",archdir/"arch_probe.gd")
    def godot(d,name,*args):
        r=subprocess.run([str(a.engine),"--headless","--path",str(d),*args],cwd=a.work,
            env=env,capture_output=True,text=True,timeout=85)
        out=r.stdout+r.stderr
        (a.work/(name+".log")).write_text(out)
        if r.returncode!=0:
            if any(k in out for k in ("ARCH_RESULT ","ART_RESULT ")):
                prefix="ARCH_RESULT " if "ARCH_RESULT " in out else "ART_RESULT "
                data=payload(out,prefix)
                print(name,data["failures"],file=sys.stderr)
            else: print(out[-2500:],file=sys.stderr)
        need(r.returncode==0 and not any(t in out for t in ("SCRIPT ERROR","ERROR:","Parse Error")),name+" native failure; logs preserve detail")
        return out
    godot(archdir,"cold_arch_import","--editor","--import")
    arch=payload(godot(archdir,"native_arch","--script","res://arch_probe.gd"),"ARCH_RESULT ")
    godot(room,"cold_showroom_import","--editor","--import")
    godot(room,"native_showroom_scene","--quit-after","6","res://showroom.tscn")
    show=payload(godot(room,"native_showroom","--script","res://art_fixture.gd"),"ART_RESULT ")
    total=sum(phase["tested_wheel_poses"] for m in arch["models"].values() for phase in m["lods"].values())
    max_v=lambda tier,field:max(m["lods"][tier][field] for m in arch["models"].values())
    result={
      "schema":"orom.lr127.swept-wheel-well-receipt/1","engine_sha256":ENGINE,
      "revision_manifest_sha256":evidence["manifest.json"],"all_40_rebuild_byte_identical":True,
      "tested_wheel_poses":total,"geometries":["near exterior incl. paint, trim and glass","near interior incl. wheel tubs","far exterior"],
      "source_sha256":{n:sha(p.read_bytes()) for n,p in (("arch_probe",HERE/"arch_probe.gd"),
         ("revision_builder",HERE/"build_revision.py"),("stage_visual",a.stage_visual),
         ("native_chassis_runtime",a.chassis_runtime),("chassis_catalog",a.chassis_catalog),
         ("preexisting_showroom_geometry_test",a.art_v1/"tests/art_fixture.gd"))},
      "budgets":{detail:{field:max_v(detail,field) for field in ("triangles","surfaces")} for detail in ("near","far")},
      "native_arch":arch,"native_showroom":show,
      "scope":"Native desktop headless mesh/transform validation only; not FPS, device testing, world terrain, body collisions, occupancy, contact solver or stock mount.",
    }
    out=(json.dumps(result,sort_keys=True,allow_nan=False,indent=2)+"\n").encode()
    (a.work/"receipt.json").write_bytes(out)
    print("ART REVISION PASS",total,"poses",arch["checks"],"arch checks",show["controls"],"showroom checks; receipt",sha(out))

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for opt in ("engine","art-v1","chassis-catalog","chassis-runtime","stage-visual","work"):
        p.add_argument("--"+opt,type=lambda x:Path(x).resolve(),required=True)
    try: replay(p.parse_args())
    except (ValueError,OSError,subprocess.SubprocessError) as e:
        print("HOLD:",e,file=sys.stderr)
        raise SystemExit(2) from e
