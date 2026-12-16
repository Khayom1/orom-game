#!/usr/bin/env python3
"""Prepare a new scratch desktop loopback fixture. Never starts Godot."""
import argparse
import hashlib
import json
import os
from pathlib import Path

HERE=Path(__file__).resolve().parents[1]
PROJECT="""config_version=5
[application]
config/name="OROM LR099 isolated loopback fixture"
config/features=PackedStringArray("4.6")
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
"""


def need(ok,message):
    if not ok:raise ValueError(message)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True,help="absent child of owned 0700 empty /tmp workspace")
    args=parser.parse_args()
    base=args.baseline.resolve(strict=True);out=Path(os.path.abspath(args.output))
    parent=out.parent
    need(parent.is_dir() and parent.resolve(strict=True)==parent and parent.stat().st_uid==os.geteuid()
         and parent.stat().st_mode&0o777==0o700 and not any(parent.iterdir())
         and parent.is_relative_to(Path("/tmp")) and not out.exists(),"wrong empty private /tmp output")
    need(not any((p/".git").exists() or (p/"project.godot").exists() for p in (parent,*parent.parents)),
         "output inside project")
    lock=json.loads((HERE/"baseline.lock.json").read_bytes())
    files={}
    for n in lock["native_fixture_requires"]:
        p=base/n
        need(p.resolve(strict=True)==p and p.is_file(),"not an exact stationary import")
        raw=p.read_bytes();spec=lock["files"][n]
        sha=hashlib.sha256(raw).hexdigest()
        oid=hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()
        need((len(raw),sha,oid)==(spec["bytes"],spec["sha256"],spec["git_blob"]),"old import mismatch: "+n)
        files[n]=raw
    for n in ("game/lr099/lan_lobby_policy.gd","game/lr099/lan_beacon.gd","game/lr099/lan_group_session.gd",
              "qa/lobby_native_replay.gd"):
        files[n]=(HERE/n).read_bytes()
    for n,b in {"project.godot":PROJECT.encode(),**files}.items():
        f=out/n
        f.parent.mkdir(parents=True,mode=0o700,exist_ok=True)
        with f.open("xb") as h:h.write(b)
    print("Exact isolated replay project prepared; Godot deliberately not invoked.")


if __name__=="__main__":
    main()
