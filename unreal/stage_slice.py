#!/usr/bin/env python3
"""Stage a licensed local copy of the Panj market and real route data for UE 5.9."""
from __future__ import annotations
import argparse
import hashlib
import json
from math import hypot
from pathlib import Path
import shutil
import struct

ASSETS = (
    "assets/bazaar/bazaar_near.glb",
    "assets/bazaar/bazaar_far.glb",
)

def materialize(root: Path, target: Path) -> dict:
    route = json.loads((root / "game/yozgand/route.json").read_text())
    assert route["osm_license"], "Route attribution must be present."
    points = route["samples"]
    trailing: list[tuple[float, float, float]] = [tuple(points[-1])]
    distance = 0.0
    for e, z, height in reversed(points[:-1]):
        last = trailing[-1]
        step = hypot(e-last[0], z-last[1])
        if distance + step > 80:
            t = (80-distance)/step
            trailing.append((last[0]+(e-last[0])*t,last[1]+(z-last[1])*t,last[2]+(height-last[2])*t))
            distance = 80
            break
        trailing.append((e,z,height))
        distance += step
    assert abs(distance-80) < 0.001
    origin = points[-1]
    local_cm = [[round((origin[1]-z)*100,3),round((e-origin[0])*100,3),round((height-origin[2])*100,3)]
                for e,z,height in reversed(trailing)]
    assert local_cm[-1] == [0,0,0]
    files = []
    for ref in ASSETS:
        src = root / ref
        raw = src.read_bytes()
        magic, version, length, n = struct.unpack_from("<4sIII",raw)
        assert magic == b"glTF" and version == 2 and length == len(raw)
        scene = json.loads(raw[20:20+n])
        assert scene.get("meshes") and all("uri" not in image for image in scene.get("images",[]))
        dst=target/src.name
        shutil.copyfile(src,dst)
        files.append({"source":ref,"file":dst.name,"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()})
    shutil.copyfile(root/"THIRD_PARTY_NOTICES.md",target/"THIRD_PARTY_NOTICES.md")
    meta={"scope":"Panj market and last 80 m of authored source-route centerline; not a drivable Unreal level",
          "units":"Unreal centimeters; X north, Y east, Z up; origin is Panj route endpoint",
          "profile":"Use the original Godot route for final road grade/surface; source samples here are unsmoothed.",
          "assets":files,"centerline":local_cm,"route_length_m":distance,
          "route_source":"game/yozgand/route.json","attribution":{"osm":route["osm_license"],"elevation":route["dsm_credit"]}}
    (target/"panj_approach.json").write_text(json.dumps(meta,indent=2,ensure_ascii=False)+"\n")
    return meta

if __name__ == "__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("destination",type=Path,help="A new staging directory; no existing files are overwritten.")
    cli.add_argument("--godot-root",type=Path,default=Path(__file__).resolve().parents[1])
    a=cli.parse_args()
    a.destination.mkdir(parents=True,exist_ok=False)
    meta=materialize(a.godot_root.resolve(),a.destination)
    print(f"Staged {len(meta['assets'])} validated GLBs and {len(meta['centerline'])} samples over {meta['route_length_m']:.0f} m.")
