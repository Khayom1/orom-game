#!/usr/bin/env python3
"""Positive/negative use of the production packer primitive against real native synthetic fixtures."""
import argparse
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile

from run import BASE, ENGINE, ENGINE_SHA, PROJECT, canonical, hashfile, make_env, native, need, sha
from synthetic_fixture import CASES, build


def check(engine,packer):
    need(hashfile(engine)==ENGINE_SHA and subprocess.check_output([str(engine),"--version"],text=True).strip()==ENGINE,
         "official Godot 4.6.3 executable")
    pinned_packer=hashfile(packer)
    spec=importlib.util.spec_from_file_location("lr130_actual_repack",packer)
    module=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    need(hashfile(packer)==pinned_packer,"packer byte drift")
    with tempfile.TemporaryDirectory(prefix="lr130-rig-falsifier-") as tmp:
        root=Path(tmp)
        (root/"project.godot").write_text(PROJECT,encoding="utf-8")
        (root/"synthetic_native.gd").write_bytes((BASE/"synthetic_native.gd").read_bytes())
        rigs={name:build(name) for name in CASES}
        for name,raw in rigs.items():
            (root/(name+".gltf")).write_bytes(raw)
        env=make_env(root/"env")
        def take():
            r=native(engine,root,env,["--script","res://synthetic_native.gd"])
            lines=[json.loads(l[16:]) for l in r.stdout.splitlines() if l.startswith("LR130_SYNTHETIC ")]
            need(len(lines)==1 and lines[0]["errors"]==[] and set(lines[0]["cases"])==set(CASES),"full rig native observation")
            return lines[0]
        observed=take()
        need(observed==take(),"synthetic rig native output differs on repeat")
        result={}
        for n,raw in rigs.items():
            if n=="rigid":
                glb, *_ = module.lossless(raw)
                need(glb[:4]==b"glTF","production primitive admits valid rigid positive")
                result[n]={"packed_sha256":sha(glb),"packed_bytes":len(glb),"disposition":"admitted only by primitive; public CLI frozen pins separate"}
            else:
                try:
                    module.lossless(raw)
                except ValueError as e:
                    need("scoped released mesh" in str(e) or "skin, morph" in str(e),
                         "unexpected scope-rejection reason: "+str(e))
                    result[n]={"disposition":"refused with no candidate bytes","reason":str(e)}
                else:
                    raise RuntimeError("repack silently stripped scoped-out data: "+n)
        need(hashfile(packer)==pinned_packer,"production primitive mutated on replay")
    return {"schema":"orom.lr130.synthetic_skin_morph_fail_closed/1","fixture_not_vehicle_art":True,
            "engine":ENGINE,"engine_sha256":ENGINE_SHA,"native_fixture_replays":2,"production_packer_sha256":pinned_packer,
            "fixture_hashes":{n:sha(raw) for n,raw in rigs.items()},"native":observed,"production_primitive":result,
            "witness_sha256":{n:hashfile(BASE/n) for n in ("run.py","synthetic_run.py","synthetic_native.gd","synthetic_fixture.py")}}


def main():
    c=argparse.ArgumentParser(description=__doc__)
    c.add_argument("--godot",type=Path,required=True)
    c.add_argument("--packer",type=Path,required=True)
    c.add_argument("--capture",type=Path)
    a=c.parse_args()
    raw=canonical(check(a.godot.resolve(),a.packer.resolve()))
    if a.capture:
        with a.capture.open("xb") as f:
            f.write(raw)
    else:
        need(raw==(BASE/"synthetic_receipt.json").read_bytes(),"frozen synthetic receipt drift")
    print("PASS 1 genuine rigid positive, 3 scoped-out skin/morph/animation refusals",sha(raw))


if __name__=="__main__":
    main()
