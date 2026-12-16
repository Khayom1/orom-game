#!/usr/bin/env python3
"""Run actual detached demo entry/keyboard wiring in official Linux Godot, without pixels."""
from pathlib import Path
import argparse
import json
import sys
import tempfile
from verify import Held, digest, editor_import, godot, machine, need, octets, parsed, prepare

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot",type=Path,required=True)
    p.add_argument("--manifest",type=Path,required=True)
    p.add_argument("--receipt",type=Path,required=True)
    a=p.parse_args()
    a.godot=a.godot.resolve()
    a.manifest=a.manifest.resolve()
    try:
        machine(a.godot)
        source=octets(Path(__file__).resolve().parent/"extra/demo_input_probe.gd",100_000)
        with tempfile.TemporaryDirectory(prefix="lr127-godot-keyboard-") as t:
            root=Path(t)
            project,meta,art=prepare(a,root)
            editor_import(a.godot,project,root,art is not None)
            (project/"demo_input_probe.gd").write_bytes(source)
            proc,_=godot(a.godot,project,"res://demo_input_probe.gd",[],"keyboard",root,60)
            result=parsed(proc,"LR127_DEMO ")
            need(result["errors"]==[] and result["staged_yard_actual_instances"]==meta["instances"],
                 "keyboard entry held")
            result["candidate_manifest_sha256"]=meta["candidate_manifest_sha256"]
            result["keyboard_probe_sha256"]=digest(source)
        raw=json.dumps(result,indent=2,sort_keys=True,allow_nan=False)+"\n"
        a.receipt.write_text(raw,encoding="utf-8")
        print(raw,end="")
        return 0
    except (Held,ValueError,KeyError,TypeError,OSError) as ex:
        print("HOLD:",ex,file=sys.stderr)
        return 2

if __name__=="__main__":
    raise SystemExit(main())
