#!/usr/bin/env python3
"""Prepare stock Touch and the pure input gate in a new private scratch project, without Godot."""
import argparse
import importlib.util
import os
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("pin",ROOT/"build_exact_patch.py")
builder=importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stock",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    out=Path(os.path.abspath(a.output)); parent=out.parent
    builder.need(parent.is_dir() and parent.resolve(strict=True)==parent and parent.is_relative_to(Path("/tmp"))
                 and parent.stat().st_uid==os.geteuid() and parent.stat().st_mode&0o777==0o700
                 and not any(parent.iterdir()) and not out.exists(),"expected absent child of empty private /tmp directory")
    builder.need(not any((i/"project.godot").exists() or (i/".git").exists() for i in (parent,*parent.parents)),
                 "no live or source workspace output")
    stock=builder.preimages(a.stock)
    files={"project.godot":b'config_version=5\n[application]\nconfig/name="OROM isolated held input replay"\n'
        b'config/features=PackedStringArray("4.6")\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n',
        "game/touch_controls.gd":stock["game/touch_controls.gd"].encode()}
    for i in ("game/lr102_startup_input_gate.gd","qa/lr102_input_gate_native_test.gd"):
        files[i]=(ROOT/i).read_bytes()
    for name,data in files.items():
        f=out/name
        f.parent.mkdir(parents=True,mode=0o700,exist_ok=True)
        with f.open("xb") as h:h.write(data)
    print("Prepared 4 exact isolated inputs; no engine or live data opened.")


if __name__=="__main__":
    main()
