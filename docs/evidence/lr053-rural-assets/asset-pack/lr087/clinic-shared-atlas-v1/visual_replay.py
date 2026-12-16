#!/usr/bin/env python3
"""Reproduce the exact reviewed clinic visual comparisons from the shared-URI assets."""
import argparse
import json
from pathlib import Path
import sys
from types import ModuleType

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from share_atlas import KIND,checked_existing,create,extract_candidate,load_source,need,sha


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--source",type=Path,required=True)
    cli.add_argument("--candidate",type=Path,required=True)
    cli.add_argument("--visual-reference",type=Path,required=True)
    args=cli.parse_args()
    module=args.visual_reference/"civic_visual.py"
    source=module.read_bytes()
    ref=(args.visual_reference/"reference.json").read_bytes()
    need(sha(source)=="812a4ee92b8168c7b21b87fb32a97c6ce3a0c4fbb7cf88d9a924ee3693710cd6"
         and sha(ref)=="e9f033fc54ea6d4640465f3fbcb024316c5d7ccea1908d1839cf8f5cdab2bd40",
         "unsupported civic replay")
    pkg=ModuleType("civic_visual")
    pkg.__file__=str(module)
    sys.modules[pkg.__name__]=pkg
    exec(compile(source,str(module),"exec"),pkg.__dict__)
    old=load_source(args.source)
    candidate=checked_existing(args.candidate,create(old))
    witness={}
    for t,x in old.items():
        raw=extract_candidate(candidate,t,x)
        need(raw==x.original,"not an exact source-equivalent tier")
        key="clinic."+t
        report,views=pkg.result(key,raw,True)
        ref_t=json.loads(ref)["source_pairs"][key]
        need(pkg.canonical(report)==pkg.canonical(ref_t["budget"]),"different rendered asset budget")
        witness[t]={}
        for tag in pkg.VIEWS:
            actual=views[tag]["metadata"]
            need(pkg.canonical(actual)==pkg.canonical(ref_t["views"][tag]),"visual digest drift")
            witness[t][tag]={k:actual[k] for k in ("mask_sha256","albedo_sha256","lit_raster_sha256","embedded_enamel_pixels")}
    print(json.dumps({"scope":"Existing canonical CPU viewpoints using GLBs losslessly re-embedded from the "
          "external candidate. Not native sampling, physics, game rendering or Android evidence.",
          "civic_script_sha256":sha(source),"civic_reference_sha256":sha(ref),"views":witness},
          sort_keys=True,indent=2))


if __name__=="__main__":
    main()
