#!/usr/bin/env python3
"""Record deterministic runtime-authored village art and reused asset provenance."""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "assets/settlement/manifest.json"
GENERATORS = (
    "game/settlement.gd", "game/settlement_door.gd", "game/village_vehicle.gd",
    "game/village_layout.gd", "game/model.gd", "game/nature.gd",
    "shaders/foliage.gdshader",
    "tools/build_iyvon_rug.py",
)
REUSED = (
    "assets/surfaces/japanese_cedar_planks.jpg",
    "assets/surfaces/wood_floor_deck.jpg",
    "assets/surfaces/roof_slates_02.jpg",
    "assets/surfaces/dry_river_pebbles.jpg",
    "assets/surfaces/dry_river_pebbles_normal.jpg",
    "assets/visual/ground_diff.jpg",
    "assets/vehicles/sarband_4x4.glb",
    "assets/surfaces/iyvon_masonry.jpg",
    "assets/surfaces/iyvon_masonry_normal.jpg",
    "assets/surfaces/iyvon_masonry_rough.jpg",
    "assets/surfaces/iyvon_plaster.jpg",
    "assets/surfaces/iyvon_plaster_normal.jpg",
    "assets/surfaces/iyvon_plaster_rough.jpg",
    "assets/surfaces/iyvon_roof.jpg",
    "assets/surfaces/iyvon_roof_normal.jpg",
    "assets/surfaces/iyvon_roof_rough.jpg",

)


def record(relative: str, kind: str) -> dict:
    data = (ROOT / relative).read_bytes()
    return {"file": relative, "kind": kind, "bytes": len(data),
            "sha256": hashlib.sha256(data).hexdigest()}


def manifest() -> dict:
    return {
        "asset": "Sarband inland household architecture and gardens",
        "license": "CC0-1.0",
        "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
        "dedication": "Original generated visual geometry, patterns and household paint palettes are dedicated to CC0 to the extent copyright applies. Generator code retains the repository code license.",
        "construction": "Deterministic Godot ArrayMesh batches by material plus shared MultiMesh trees/grass; no external building model or manufacturer geometry is downloaded.",
        "source_units": "metres, Godot Y-up, settlement floor 6.5m",
        "original_scope": "Three two-bedroom houses, common teahouse, furnishings including the original woven home_01 rug, curtains, supported lamps, porches, fences, planting beds and household SUV paint variants.",
        "reuse_provenance": [
            "assets/surfaces/sources.json", "assets/visual/asset_manifest.json",
            "assets/vehicles/manifest.json", "assets/vehicles/audio/manifest.json",
            "THIRD_PARTY_NOTICES.md",
        ],
        "reused_license": "CC0-1.0. Vehicle is the original unbranded Sarband 4x4; materials use CC0 Poly Haven textures identified in assets/surfaces/sources.json.",
        "runtime_geometry_generators": [record(p, "generator code") for p in GENERATORS],
        "original_assets": [record("assets/surfaces/iyvon_rug.png", "original CC0 artwork")],
        "shared_assets": [record(p, "existing shared CC0 asset") for p in REUSED],
        "limits": "Procedural stylized architecture, not photogrammetry or a documented real village. Bed-edge seated rest is not lying sleep. Household ownership and lending are not autonomous NPC driving.",
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    result = manifest()
    if args.check:
        if not MANIFEST.exists() or json.loads(MANIFEST.read_text()) != result:
            raise SystemExit("Village art provenance differs; inspect changed generators/assets and regenerate tools/settlement_assets.py")
        print(f"OROM_SETTLEMENT_ASSETS_OK files={len(GENERATORS) + len(REUSED) + 1}")
        return
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print("Wrote " + str(MANIFEST.relative_to(ROOT)))


if __name__ == "__main__":
    main()
