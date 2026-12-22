#!/usr/bin/env python3
"""Hash the original phone assets; --check verifies the committed provenance."""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "assets/phone/manifest.json"


def manifest():
    paths = sorted((ROOT / "assets/phone").rglob("*.svg"))
    paths += sorted((ROOT / "assets/phone/music").glob("*.ogg"))
    paths += [ROOT / "game/phone_model.gd", ROOT / "tools/phone_music.py"]
    entries = []
    for path in paths:
        relative = path.relative_to(ROOT).as_posix()
        if path.suffix == ".ogg":
            source = "Original composition and synthesis in tools/phone_music.py"
            kind = "original synthesized music; no sampled recording or melody"
        elif path.name == "phone_model.gd":
            source = "Original OROM procedural handset mesh"
            kind = "original unbranded 3D geometry"
        elif path.name == "phone_music.py":
            source = "Original OROM composition and synthesis source"
            kind = "original music generator"
        else:
            source = "Original OROM vector artwork"
            kind = "original icon or wallpaper; no copied vendor artwork"
        entries.append({"file": relative, "bytes": path.stat().st_size,
                        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                        "source": source, "kind": kind, "license": "CC0-1.0"})
    return {"version": 1, "license_file": "assets/phone/LICENSE.txt",
            "owner_reference": "User-supplied screenshots informed layout only; none are bundled",
            "dimensions_reference": "https://news.samsung.com/sg/samsung-galaxy-a55-5g-and-galaxy-a35-5g-awesome-innovations-and-security-engineered-for-everyone",
            "physical_dimensions_mm": {"height": 161.7, "width": 78.0, "depth": 8.2},
            "model_identity": "Unbranded original OROM approximation inspired by the Galaxy A35; not an official Samsung asset",
            "files": entries}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    generated = manifest()
    if args.check:
        if not MANIFEST.exists() or json.loads(MANIFEST.read_text()) != generated:
            raise SystemExit("Phone asset manifest differs; inspect changes and regenerate tools/phone_assets.py")
        print(f"OROM_PHONE_ASSETS_OK: {len(generated['files'])} original files verified")
    else:
        MANIFEST.write_text(json.dumps(generated, ensure_ascii=False, indent=2) + "\n")
        print(f"Wrote {MANIFEST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
