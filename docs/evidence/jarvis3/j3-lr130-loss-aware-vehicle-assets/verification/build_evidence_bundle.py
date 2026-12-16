#!/usr/bin/env python3
"""Enumerate the explicit frozen cross-lane receipts without moving or editing them."""
from pathlib import Path
import argparse
import json
import sys
from contract import digest, safe_file, Held
from final_compatibility import PACK, assemble, load

FILES={
 "transport_pack":"packed_art/art-pack-receipt.json",
 "author_native":"packed_art/native-author-receipt.json",
 "independent":"verification/evidence/packed-independent-replay.json",
 "stats":"verification/evidence/controlled-statistics-interpretation.json",
 "loading":"load_custody/native-loading-receipt.json",
 "visual_sequence":"animation_guard/sequence_receipt.json",
 "rig_rejects":"animation_guard/synthetic_receipt.json",
 "physical":"physical_guard/summary.json",
 "physical_stage":"verification/evidence/packed-physical-stage-pin.json",
 "textures":"texture_probe/evidence/receipt.json",
 "texture_native":"texture_probe/evidence/native.json",
 "texture_desktop_variance":"texture_probe/evidence/desktop-bptc-observed.json",
 "texture_software":"texture_probe/evidence/software-graphics.json",
}

def build(root):
    pins={k:{"rel":r,"sha256":digest(safe_file(root,r,500_000))} for k,r in FILES.items()}
    b={"schema":"orom.lr130.combined-evidence-bundle/1","packed_manifest_sha256":PACK,"receipts":pins}
    checked=assemble(load(root,b),pins)
    return b,checked

def write(p,value):
    p.write_text(json.dumps(value,sort_keys=True,indent=2,allow_nan=False)+"\n",encoding="utf-8")

if __name__=="__main__":
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument("--root",type=Path,required=True)
    a.add_argument("--bundle",type=Path,required=True)
    a.add_argument("--receipt",type=Path,required=True)
    args=a.parse_args()
    try:
        b,d=build(args.root)
        write(args.bundle,b)
        write(args.receipt,d)
        print(d["scoped_decision"])
    except (Held,OSError,KeyError,ValueError,TypeError) as e:
        print("HOLD:",getattr(e,"code","BUILD_SCOPE"),str(e),file=sys.stderr)
        raise SystemExit(2) from e
