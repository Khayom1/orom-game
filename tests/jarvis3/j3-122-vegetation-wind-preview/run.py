"""Fresh pinned-payload verification. Requires Python 3.10+, Git and Godot 4.6.3."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

GODOT_SHA256="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
SLUG="j3-122-vegetation-wind-preview"
ROOT=Path(__file__).resolve().parent
SRC=ROOT.parents[2]/"prototypes"/"jarvis3"/SLUG


def run(cmd,cwd,env):
    q=subprocess.run(cmd,cwd=cwd,env=env,text=True,stderr=subprocess.STDOUT,
                     stdout=subprocess.PIPE,timeout=90)
    if q.returncode:
        raise RuntimeError(q.stdout)
    return q.stdout


def gamecheck(engine,project,env,expect_good=True):
    q=subprocess.run([str(engine),"--headless","--path",str(project),"--script","probe.gd"],
                     env=env,text=True,stderr=subprocess.STDOUT,stdout=subprocess.PIPE,timeout=30)
    marker=[l for l in q.stdout.splitlines() if l.startswith("OROM_WIND_AUDIT ")]
    if len(marker)!=1:
        raise RuntimeError("no test execution marker\n"+q.stdout)
    report=json.loads(marker[0].split(" ",1)[1])
    if expect_good and (q.returncode or report["failures"] or "ERROR:" in q.stdout):
        raise RuntimeError(q.stdout)
    if not expect_good and (q.returncode!=1 or report["failures"]==0):
        raise RuntimeError("negative result unexpectedly passed\n"+q.stdout)
    return report,q.stdout


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",type=Path,required=True)
    p.add_argument("--godot",type=Path,required=True)
    p.add_argument("--egl",action="store_true",help="optional Mesa surfaceless renderer; not Godot rasterization")
    p.add_argument("--images",type=Path,help="existing directory for optional EGL images")
    a=p.parse_args()
    git=a.git_dir.resolve()
    engine=a.godot.resolve()
    if hashlib.sha256(engine.read_bytes()).hexdigest()!=GODOT_SHA256:
        raise RuntimeError("official 4.6.3 executable SHA-256 differs from exact reference")
    with tempfile.TemporaryDirectory(prefix="wind_exact_preview_") as td:
        tmp=Path(td)
        rust=tmp/"xdg"
        rust.mkdir(mode=0o700)
        env=os.environ|{"XDG_CACHE_HOME":str(rust),"XDG_CONFIG_HOME":str(rust),"XDG_DATA_HOME":str(rust),
                        "XDG_RUNTIME_DIR":str(rust),"GODOT_SILENCE_ROOT_WARNING":"1",
                        "PYTHONDONTWRITEBYTECODE":"1","LIBGL_ALWAYS_SOFTWARE":"1"}
        world=tmp/"live"
        py=sys.executable
        staged=json.loads(run([py,"-B",str(SRC/"prepare.py"),"--git-dir",str(git),"--output",str(world)],tmp,env))
        env|={"OROM_WIND_PROJECT":str(world),"OROM_WIND_SOURCE":str(SRC)}
        q=run([str(engine),"--headless","--path",str(world),"--editor","--import"],tmp,env)
        if "ERROR:" in q or "Parse Error" in q:
            raise RuntimeError(q)
        normal=run([str(engine),"--headless","--path",str(world),"--quit-after","12"],tmp,env)
        if "ERROR:" in normal or "Parse Error" in normal:
            raise RuntimeError(normal)
        shutil.copyfile(ROOT/"probe.gd",world/"probe.gd")
        actual,_=gamecheck(engine,world,env)
        outcomes={}
        for name,(file,old,new,expected) in {
            "root_leak":("phase.gd","var distance := sway(tick, species) * w * w",
                         "var distance := sway(tick, species) * (w * w + 0.1)","root position/normal untouched"),
            "wrong_phase":("preview.gd",'set_shader_parameter("phase_cycles", phase)',
                           'set_shader_parameter("phase_cycles", 0.0 * phase)',"uniform phase mismatch"),
            "no_cull_margin":("preview.gd","Wind.MAX_AMPLITUDE_M + 0.01",
                              "Wind.MAX_AMPLITUDE_M - 0.16","cull guard no smaller than true maximum"),
            "alpha_write":("sway.gdshader","ROUGHNESS = 1.0;","ROUGHNESS = 1.0;\n\tALPHA = COLOR.a;",
                           "opaque wind input contract"),
        }.items():
            control=tmp/name
            shutil.copytree(world,control)
            changed=control/file
            text=changed.read_text()
            if text.count(old)!=1:
                raise RuntimeError("negative fixture marker missing")
            changed.write_text(text.replace(old,new))
            _,log=gamecheck(engine,control,env,expect_good=False)
            if expected not in log:
                raise RuntimeError("negative control didn't exercise expected check: "+log)
            outcomes[name]=expected
        py_out={}
        for mode,flag in (("normal","-B"),("optimized","-OB")):
            q=run([py,flag,"-m","unittest","-v","test_wind"],ROOT,env)
            if "Ran 16 tests " not in q or not q.rstrip().endswith("OK"):
                raise RuntimeError(q)
            py_out[mode]=16
        print(json.dumps({"engine_sha256":GODOT_SHA256,"isolated_runtime_entry_point":"project.godot -> preview.tscn",
                          "staged":staged,"native_headless":actual,"native_negative_controls":outcomes,
                          "python_unit_tests":py_out},indent=2,sort_keys=True))
        if a.egl:
            cmd=[py,"-B",str(ROOT/"egl_reference.py"),"--pack",str(world/"pack"),"--shader",str(world/"sway.gdshader")]
            if a.images is not None:
                if not a.images.is_dir():
                    raise ValueError("image output must be an existing isolated folder")
                cmd+=["--image-dir",str(a.images.resolve())]
            print("OROM_EGL_AUDIT "+json.dumps(json.loads(run(cmd,ROOT,env)),sort_keys=True))


if __name__=="__main__":
    main()
