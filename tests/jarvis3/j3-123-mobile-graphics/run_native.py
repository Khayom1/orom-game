"""Reproduce clean official Godot 4.6.3 native-resource and Python validation."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

GODOT="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ROOT=Path(__file__).resolve().parent
SOURCE=ROOT.parents[2]/"prototypes"/"jarvis3"/"j3-123-mobile-graphics"


def run(cmd,env,cwd):
    p=subprocess.run(cmd,cwd=cwd,env=env,text=True,stdout=subprocess.PIPE,
                     stderr=subprocess.STDOUT,timeout=50)
    if p.returncode or "SCRIPT ERROR:" in p.stdout or "Parse Error:" in p.stdout or "ERROR:" in p.stdout:
        raise RuntimeError(p.stdout)
    return p.stdout


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-dir",type=Path,required=True)
    parser.add_argument("--godot",type=Path,required=True)
    args=parser.parse_args()
    binary,repo=args.godot.resolve(),args.git_dir.resolve()
    if hashlib.sha256(binary.read_bytes()).hexdigest()!=GODOT:
        raise RuntimeError("engine differs from official 4.6.3 Linux x86_64 pin")
    with tempfile.TemporaryDirectory(prefix="mobile_ab_native_") as temp:
        wd=Path(temp); project=wd/"project"; profile=wd/"profile"; profile.mkdir(mode=0o700)
        env=os.environ | {"XDG_CACHE_HOME":str(profile),"XDG_CONFIG_HOME":str(profile),"XDG_DATA_HOME":str(profile),
                          "XDG_RUNTIME_DIR":str(profile),"GODOT_SILENCE_ROOT_WARNING":"1",
                          "PYTHONDONTWRITEBYTECODE":"1","PYTHONPATH":str(SOURCE),
                          "OROM_PRODUCER_GIT_DIR":str(repo)}
        staged=run([sys.executable,"-B",str(SOURCE/"native_prepare.py"),"--git-dir",str(repo),"--destination",str(project)],env,wd)
        run([str(binary),"--headless","--path",str(project),"--editor","--import"],env,wd)
        run([str(binary),"--headless","--path",str(project),"--quit-after","12"],env,wd)
        shutil.copyfile(ROOT/"native_probe.gd",project/"native_probe.gd")
        native=run([str(binary),"--headless","--path",str(project),"--script","native_probe.gd"],env,wd)
        response=[json.loads(x.split(" ",1)[1]) for x in native.splitlines() if x.startswith("OROM_NATIVE_CHUNK_AUDIT ")]
        if len(response)!=1 or response[0]["failures"]:
            raise RuntimeError("native audit marker missing or failed")
        tests={}
        for name,param in (("normal","-B"),("optimized","-OB")):
            result=run([sys.executable,param,"-m","unittest","-v","test_mobile"],env,ROOT)
            if "Ran 16 tests " not in result or not result.rstrip().endswith("OK"):
                raise RuntimeError(result)
            tests[name]=16
        print(json.dumps({"engine_sha256":GODOT,"exact_project_main_scene_loaded":True,
                          "staged":json.loads(staged),"native_headless":response[0],
                          "python_unit_tests":tests,
                          "no_renderer_transform_readback_or_native_fps_claimed":True},sort_keys=True,indent=2))
