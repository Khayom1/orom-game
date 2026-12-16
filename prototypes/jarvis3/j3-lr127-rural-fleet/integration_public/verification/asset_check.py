#!/usr/bin/env python3
"""Replay every authored v2 wheel pose on the exact public staged scene resources."""
from pathlib import Path
import argparse
import json
import sys
import tempfile
from verify import Held,digest,editor_import,godot,machine,need,octets,parsed,prepare

HERE=Path(__file__).resolve().parent
ARCH=HERE.parent.parent/"lanes/art_revision/arch_probe.gd"
ARCH_SHA="872e75b9e78b829b9b0c77fbf7ce811f702ce7b79d22813e0bf218683cd82484"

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
        arch=octets(ARCH,100_000)
        need(digest(arch)==ARCH_SHA,"exact reviewed wheel probe bytes")
        with tempfile.TemporaryDirectory(prefix="lr127-public-wheels-") as t:
            root=Path(t)
            project,meta,art=prepare(a,root)
            editor_import(a.godot,project,root,True)
            (project/"arch_probe.gd").write_bytes(arch)
            proc,_=godot(a.godot,project,"res://arch_probe.gd",[],"arch",root,timeout=85)
            native=parsed(proc,"ARCH_RESULT ")
            tiers=[tier for model in native["models"].values() for tier in model["lods"].values()]
            number=sum(t["tested_wheel_poses"] for t in tiers)
            need(native["failures"]==[] and native["checks"]==90 and len(tiers)==16 and number==2880 and
                 all(not t["crossings"] and t["max_planar_socket_error_um"]==0 for t in tiers),"complete public wheel endpoint scope")
            receipt={"schema":"orom.lr127.public-wheel-endpoint-receipt/1","arch_probe_sha256":ARCH_SHA,
                     "candidate_manifest_sha256":meta["candidate_manifest_sha256"],"art_manifest_sha256":art["manifest_sha256"],
                     "tested_wheel_poses":number,"native":native,"real_terrain_or_actor_collision_claim":False}
        a.receipt.write_text(json.dumps(receipt,indent=2,sort_keys=True,allow_nan=False)+"\n",encoding="utf-8")
        print(f"2880 NATIVE WHEEL ENDPOINT SAMPLES PASS, 90 controls, public mount {meta['candidate_manifest_sha256']}")
        return 0
    except (Held,ValueError,KeyError,TypeError,OSError) as ex:
        print("HOLD:",ex,file=sys.stderr)
        return 2

if __name__=="__main__":
    raise SystemExit(main())
