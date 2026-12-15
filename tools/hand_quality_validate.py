#!/usr/bin/env python3
"""Run bounded exact-source hand gates and original/candidate Mobile captures.

Invoke inside the separately authenticated owned-Xorg wrapper. Only this worktree's
character_visual.gd is temporarily replaced by its exact source16 blob for A/B;
the candidate is restored in finally. Every raw log and per-phase hash is kept.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import time

BASE = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
ENGINE = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ERROR = re.compile(r"SCRIPT ERROR|Parse Error|Shader compilation failed|\bERROR:|ObjectDB instances leaked|resources still in use|Segmentation fault|Fatal signal", re.I)

def sha(path):
    with Path(path).open("rb") as stream:return hashlib.file_digest(stream,"sha256").hexdigest()

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot",type=Path,required=True)
    parser.add_argument("--deadline",type=int,default=540)
    args=parser.parse_args()
    root=Path(__file__).resolve().parents[1]
    os.chdir(root)
    assert os.environ.get("DISPLAY") and os.environ.get("VK_ICD_FILENAMES")
    assert sha(args.godot)==ENGINE
    candidate_commit=subprocess.check_output(["git","rev-parse","HEAD"]).decode().strip()
    subprocess.run(["git","merge-base","--is-ancestor",BASE,candidate_commit],check=True)
    changed=subprocess.check_output(["git","diff","--name-only",BASE,"--","game","shaders","project.godot","export_presets.cfg"]).decode().splitlines()
    assert set(changed)<={"game/character_visual.gd"},"A/B requires the exact source16 runtime apart from this hand correction"
    out=root/"build/hand-quality-validation"
    out.mkdir()
    runtime=root/"game/character_visual.gd"
    candidate=runtime.read_bytes()
    original=subprocess.check_output(["git","show",BASE+":game/character_visual.gd"])
    (out/"candidate-character_visual.gd").write_bytes(candidate)
    (out/"original-character_visual.gd").write_bytes(original)
    sources=[p for folder in ("game","shaders","qa") for p in (root/folder).rglob("*") if p.is_file() and p.suffix in (".gd",".tscn",".gdshader",".gdshaderinc")]
    sources += [root/"project.godot",root/"export_presets.cfg",Path(__file__)]
    def inventory():return {str(p.relative_to(root)):sha(p) for p in sources}
    initial=inventory()
    raw_assets={str(p.relative_to(root)):sha(p) for p in (root/"assets").rglob("*") if p.is_file() and p.suffix!=".import"}
    receipt={"base_commit":BASE,"candidate_commit":candidate_commit,"engine_sha256_before":sha(args.godot),"sources_initial":initial,"assets_initial":raw_assets,"stages":[],"passed":False,"scope":"Actual Mobile visual/skin validation; fixed60 capture advances animation only and is not an FPS benchmark. Native contact gates remain independently required."}
    started=time.monotonic()
    def save():
        (out/"validation.json").write_text(json.dumps(receipt,indent=2)+"\n")
    def run(label,argv,timeout,marker=None):
        left=args.deadline-(time.monotonic()-started)
        assert left>5,"Overall bounded validation deadline reached"
        assert sha(args.godot)==ENGINE
        before=inventory();tic=time.monotonic();log=out/(label+".log")
        print("HAND_STAGE_START",label,flush=True)
        with log.open("wb") as stream:
            result=subprocess.run([str(a) for a in argv],stdout=stream,stderr=subprocess.STDOUT,timeout=min(timeout,left))
        raw=log.read_text(errors="replace")
        stage={"label":label,"argv":[str(x) for x in argv],"seconds":time.monotonic()-tic,"exit_code":result.returncode,"log_sha256":sha(log),"sources":before,"source_unchanged":inventory()==before,"engine_sha256_after":sha(args.godot)}
        receipt["stages"].append(stage);save()
        assert result.returncode==0 and not ERROR.search(raw) and (marker is None or marker in raw),"Native stage rejected: "+label+" (preserved "+str(log)+")"
        assert stage["source_unchanged"] and stage["engine_sha256_after"]==ENGINE
        print("HAND_STAGE_OK",label,round(stage["seconds"],2),flush=True)
    base=[args.godot,"--path",root,"--audio-driver","Dummy"]
    try:
        run("settlement-bake",base+["--headless","--script","res://tools/bake_settlements.gd"],90,"OROM_SETTLEMENT_BAKE_OK 48")
        for label,script,marker in (("hand-quality-native","qa/hand_quality_test.gd","OROM_HAND_QUALITY_OK"),
                                    ("existing-phone-hand","qa/phone_hand_test.gd","OROM_PHONE_HAND_OK"),
                                    ("existing-phone","qa/phone_test.gd","OROM_PHONE_OK"),
                                    ("existing-character","tests/character_runtime.gd","OROM_CHARACTER_OK")):
            run(label,base+["--headless","--script","res://"+script],90,marker)
        render=base+["--display-driver","x11","--rendering-method","mobile","--rendering-driver","vulkan","--resolution","1280x720"]
        for phase,text in (("before",original),("after",candidate)):
            runtime.write_bytes(text)
            expected=dict(initial);expected["game/character_visual.gd"]=sha(runtime)
            assert inventory()==expected,"Unrelated source changed"
            run("close-"+phase,render+["--script","res://qa/phone_close_capture.gd"]+(["--","--before"] if phase=="before" else []),150,"OROM_PHONE_CLOSE_BEFORE_CAPTURED" if phase=="before" else "OROM_PHONE_CLOSE_CAPTURE_OK")
            run("grip-"+phase,render+["--fixed-fps","60","--script","res://qa/hand_quality_capture.gd"]+(["--","--after"] if phase=="after" else []),150,"OROM_GRIP_CAPTURE_OK")
        receipt["passed"]=True
    except Exception as error:
        receipt["error"]=str(error)
        raise
    finally:
        runtime.write_bytes(candidate)
        receipt["candidate_restored"]=runtime.read_bytes()==candidate
        receipt["sources_final"]=inventory()
        receipt["assets_final"]={str(p.relative_to(root)):sha(p) for p in (root/"assets").rglob("*") if p.is_file() and p.suffix!=".import"}
        # The original source16 bake creates new immutable assets; all preexisting
        # raw resources must keep their bytes. Newly baked files are inventoried.
        receipt["original_assets_unchanged"]=all(receipt["assets_final"].get(name)==value for name,value in raw_assets.items())
        receipt["engine_sha256_after"]=sha(args.godot)
        receipt["seconds"]=time.monotonic()-started
        receipt["outputs"]={str(p.relative_to(root/"build")):{"bytes":p.stat().st_size,"sha256":sha(p)} for p in (root/"build").glob("*.png") if p.name.startswith(("phone-close-","grip-"))}
        save()
    assert receipt["sources_final"]==initial and receipt["original_assets_unchanged"] and receipt["engine_sha256_after"]==ENGINE
    print("OROM_HAND_QUALITY_VALIDATED",str(out),flush=True)

if __name__=="__main__":main()
