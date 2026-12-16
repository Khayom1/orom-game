"""Exact Godot 4.6.3 desktop headless companion rig/resource replay."""
from __future__ import annotations
import argparse, hashlib, json, os
from pathlib import Path
import re, shutil, subprocess, tempfile

SCOPE="j3-123-companion-animals"
CURRENT=Path(__file__).resolve().parent
ROOT=CURRENT.parents[3]
SOURCES=ROOT/"prototypes"/"jarvis3"/SCOPE
TEST=ROOT/"tests"/"jarvis3"/SCOPE/"fixture_test.gd"
FILES=("companions.tscn","companion.gd","mesh_builder.gd","preview.gd","project.godot")
EXPECTED="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
VERSION="4.6.3.stable.official.7d41c59c4"


def require(test,reason):
    if not test:
        raise ValueError(reason)


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def run(engine, render_input=None, project_staging=None):
    engine=engine.resolve()
    require(sha(engine)==EXPECTED,"wrong target executable SHA-256")
    require(render_input is None or not render_input.exists(),"render input destination is already used")
    require(project_staging is None or not project_staging.exists(),"separate staging destination is already used")
    with tempfile.TemporaryDirectory(prefix="orom-companions-") as root:
        base=Path(root)
        fixture=base/"project";fixture.mkdir()
        for name in FILES: shutil.copyfile(SOURCES/name,fixture/name)
        shutil.copyfile(TEST,fixture/TEST.name)
        for d in ("cache","config","data"): (base/d).mkdir()
        env={**os.environ,"XDG_CACHE_HOME":str(base/"cache"),"XDG_CONFIG_HOME":str(base/"config"),
             "XDG_DATA_HOME":str(base/"data"),"GODOT_SILENCE_ROOT_WARNING":"1"}
        version=subprocess.check_output([str(engine),"--version"],env=env,timeout=15,text=True).strip()
        require(version==VERSION,"wrong target version")
        def go(*args):
            cmd=[str(engine),"--headless","--path",str(fixture),*args]
            out=subprocess.run(cmd,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=50)
            require(out.returncode==0 and re.search(r"^ERROR:|SCRIPT ERROR|Parse Error|WARNING:",out.stdout,re.M) is None,
                    out.stdout[-16000:])
            return out.stdout
        go("--editor","--import")
        go("--quit-after","8","res://companions.tscn")
        args=["--quit-after","300","--script","res://fixture_test.gd"]
        posed=base/"posed.json"
        if render_input is not None: args+=["--",str(posed)]
        out=go(*args)
        rows=[json.loads(s[17:]) for s in out.splitlines() if s.startswith("COMPANION_RESULT ")]
        require(len(rows)==1 and rows[0]["failures"]==[],"native tests missing successful result")
        if render_input is not None:
            with render_input.open("xb") as dst: dst.write(posed.read_bytes())
        if project_staging is not None:
            project_staging.mkdir()
            for name in FILES: shutil.copyfile(SOURCES/name,project_staging/name)
        return dict(scope=SCOPE, source_hashes={p:sha(SOURCES/p) for p in FILES},test_sha256=sha(TEST),
                    engine=version,engine_sha256=EXPECTED,native=rows[0],original_meshes=True,
                    exterior_texture_dependencies=0,stock_runtime=False,a35=False,autonomous_ai=False)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--engine",type=Path,required=True)
    p.add_argument("--render-input",type=Path)
    p.add_argument("--project-staging",type=Path)
    args=p.parse_args()
    print(json.dumps(run(args.engine,args.render_input,args.project_staging),indent=2,sort_keys=True))
