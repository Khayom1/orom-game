"""Run the exact target-engine isolated A1 geometry/render-operation audit."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE=Path(__file__).resolve().parent
SOURCE=HERE.parents[2]/"prototypes"/"jarvis3"/"j3-123-hamlet-graphics-audit"
sys.path.insert(0,str(SOURCE))
sys.dont_write_bytecode=True
import hydrate


def run(command,env,where,timeout=55):
    q=subprocess.run(command,cwd=where,env=env,capture_output=True,text=True,timeout=timeout)
    report=q.stdout+q.stderr
    if q.returncode or any(x in report for x in ("SCRIPT ERROR:","Parse Error:","ERROR:")):
        raise RuntimeError(report)
    return report


def real_result(out,key):
    rows=[hydrate.strict(x.split(" ",1)[1]) for x in out.splitlines() if x.startswith(key+" ")]
    if len(rows)!=1 or rows[0]["failures"]:
        raise RuntimeError("native validator failed: "+out)
    return rows[0]


def replay(args):
    godot,repo=args.godot.resolve(),args.git_dir.resolve()
    hydrate.require(hydrate.sha(godot.read_bytes())==hydrate.ENGINE_SHA256,"NOT_EXACT_TARGET_ENGINE_BINARY")
    source,props,packages=hydrate.source_bundle(repo)
    with tempfile.TemporaryDirectory(prefix="j3-a1-hamlet-audit-") as td:
        top=Path(td)
        profile=top/"profile"
        profile.mkdir(mode=0o700)
        env=os.environ|{"XDG_CACHE_HOME":str(profile),"XDG_CONFIG_HOME":str(profile),"XDG_DATA_HOME":str(profile),
                        "XDG_RUNTIME_DIR":str(profile),"GODOT_SILENCE_ROOT_WARNING":"1",
                        "PYTHONDONTWRITEBYTECODE":"1","PYTHONPATH":str(SOURCE),"OROM_HAMLET_PRODUCER_GIT":str(repo)}
        actual=run([str(godot),"--version"],env,top).strip()
        hydrate.require(actual==hydrate.ENGINE_VERSION,"WRONG_TARGET_ENGINE_VERSION")
        py={}
        for flavor,opt in (("normal","-B"),("optimized","-OB")):
            log=run([sys.executable,opt,"-m","unittest","-v","test_hydrate"],env,HERE)
            hydrate.require("Ran 13 tests " in log and log.rstrip().endswith("OK"),"PORTABLE_CHECKS_NOT_RUN")
            py[flavor]=13
        main=top/"exact"
        inventory=hydrate.create_fixture(main,source,props)
        sparse=top/"missing"
        # Make a fresh incomplete control BEFORE any import so no cached glTF
        # resource can make the missing hidden branch look healthy.
        hydrate.create_fixture(sparse,source,props)
        (sparse/"dependencies/rocks/ridgeline_far.gltf").unlink()
        try:
            hydrate.check_materialized(sparse,source,props)
        except ValueError as e:
            if str(e)!="MATERIALIZED_ASSET_MISSING_OR_SYMLINK:dependencies/rocks/ridgeline_far.gltf":
                raise
        else:
            raise RuntimeError("preflight accepted a missing dependency")
        outcomes={}
        for path,key,args2 in ((main,"J3_HAMLET_PEER",[]),
                               (sparse,"J3_HAMLET_MISSING",["--","--expect-missing"])):
            shutil.copyfile(SOURCE/"budget_scan.gd",path/"budget_scan.gd")
            shutil.copyfile(HERE/"peer_probe.gd",path/"peer_probe.gd")
            launch=[str(godot),"--headless","--path",str(path)]
            run([*launch,"--editor","--import"],env,top)
            if path==main:
                run([*launch,"--quit-after","10"],env,top)
            outcomes[key]=real_result(run([*launch,"--script","peer_probe.gd",*args2],env,top),key)
        return {"a1_commit":hydrate.A1_SHA,"a1_tree":hydrate.A1_TREE,"read_only_baseline":hydrate.BASE,
                "engine_sha256":hydrate.ENGINE_SHA256,"engine_version":actual,"producer_packages":packages,
                "inventory":inventory,"normal_preflight_and_main_scene_passed":True,"portable_tests":py,
                "native_headless_audit":outcomes["J3_HAMLET_PEER"],"native_missing_asset_refusal":outcomes["J3_HAMLET_MISSING"],
                "limits":["visible-in-tree/camera AABB candidate not actual backend culling or draws",
                          "material texture references and shadow-map configuration not allocated GPU memory",
                          "no native hardware GPU, device, FPS, stock, shared integration, CI or APK"]}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",type=Path,required=True)
    p.add_argument("--godot",type=Path,required=True)
    print(json.dumps(replay(p.parse_args()),indent=2,sort_keys=True))
