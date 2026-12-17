#!/usr/bin/env python3
"""Pin the original rural pickup's actual generated files and authorship sources.

Normal CI verifies existing committed assets. Regeneration is an explicit local
Blender/FFmpeg operation, followed by --write-manifest and visual/physics QA.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "assets/rural_vehicle/provenance.json"
ASSETS = ["assets/rural_vehicle/rural_pickup.glb"] + [
    f"assets/rural_vehicle/audio/{name}.ogg"
    for name in ("engine", "tyres", "latch", "open", "horn")
]
SOURCES = [
    "tools/build_rural_pickup.py", "tools/rural_meshlib.py",
    "tools/dehqon_refinement/README.md", "tools/dehqon_refinement/dehqon_body.py",
    "tools/dehqon_refinement/dehqon_trim.py",
    "tools/dehqon_refinement/merge_dehqon.py", "tools/dehqon_refinement/rebuild.sh",
    "tools/dehqon_refinement/source.patch", "tools/dehqon_refinement/source.sha256",
    "tools/rural_pickup_audio.py", "tools/rural_vehicle_assets.py",
    "assets/rural_vehicle/LICENSE.txt", "game/rural_carry_visual.gd",
]


def entry(path: str) -> dict:
    data = (ROOT / path).read_bytes()
    return {"path": path, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true")
    group.add_argument("--write-manifest", action="store_true")
    args = parser.parse_args()
    if args.write_manifest:
        result = {
            "creator": "OROM project", "asset_license": "CC0-1.0",
            "originality": "Original unbranded utility pickup and synthetic audio. No third-party model, recording, manufacturer badge, or API output.",
            "source_tools": {"geometry": "Blender 4.3.2 glTF exporter", "audio": "Python 3 deterministic synthesis + FFmpeg libvorbis"},
            "regenerate": [
                "tools/dehqon_refinement/rebuild.sh <exact-a73-dehqon.glb> <empty-output-folder>; see its README",
                "python3 tools/rural_pickup_audio.py",
                "python3 tools/rural_vehicle_assets.py --write-manifest",
            ],
            "assets": [entry(path) for path in ASSETS],
            "sources": [entry(path) for path in SOURCES],
            "limits": "A source hash verifies the authored recipe; this does not assert cross-version bit-identical Blender or Vorbis encoding. Rebuilt binaries must be inspected, tested and re-pinned.",
        }
        MANIFEST.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    records = data["assets"] + data["sources"]
    assert [item["path"] for item in data["assets"]] == ASSETS
    assert [item["path"] for item in data["sources"]] == SOURCES
    for expected in records:
        actual = entry(expected["path"])
        if actual != expected:
            raise SystemExit(f"Asset/source integrity mismatch: {expected['path']}")
    model = json.loads((ROOT / "assets/rural_vehicle/manifest.json").read_text())
    assert model["sha256"] == data["assets"][0]["sha256"]
    assert model["bytes"] == data["assets"][0]["bytes"]
    audio = json.loads((ROOT / "assets/rural_vehicle/audio/manifest.json").read_text())
    for sound in audio["samples"]:
        expected = next(item for item in data["assets"] if item["path"].endswith("/" + sound["file"]))
        assert expected["sha256"] == sound["sha256"] and expected["bytes"] == sound["bytes"]
    print(f"OROM_RURAL_VEHICLE_ASSETS_OK assets={len(ASSETS)} sources={len(SOURCES)}")


if __name__ == "__main__":
    main()
