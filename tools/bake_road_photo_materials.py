"""Bake two full-size, data-linear PBR road studies from pinned Poly Haven CC0 maps.

Usage: python tools/bake_road_photo_materials.py /path/to/offline/verified/maps
No online/runtime dependency. Input filenames: <asset>_<Diffuse|nor_gl|Rough>.jpg.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/yozgand_real/materials"
SOURCE = json.loads((OUT / "road_photo_sources.json").read_text())
RECORDS = {(r["asset"], r["map"]): r for r in SOURCE["inputs"]}
PACKS = {
    "asphalt_06": "road_asphalt_2k.webp",
    "gravel_ground_01": "road_gravel_2k.webp",
}

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("offline_source", type=Path)
args = parser.parse_args()

def read(asset, role, mode):
    rec = RECORDS[asset, role]
    p = args.offline_source / rec["file"]
    payload = p.read_bytes()
    if len(payload) != rec["bytes"] or hashlib.sha256(payload).hexdigest() != rec["sha256"]:
        raise ValueError(f"Input digest mismatch: {p}")
    img = Image.open(p).convert(mode)
    if img.size != (2048, 2048):
        raise ValueError(f"Original 2K input required: {img.size} for {p}")
    return np.asarray(img, dtype=np.uint8)

for asset, name in PACKS.items():
    lum = read(asset, "Diffuse", "L").astype(np.float32) / 255.0
    normal = read(asset, "nor_gl", "RGB")
    rough = read(asset, "Rough", "L")
    # Gravel roughness is scalar (not alpha coverage or color): 64 levels
    # suffice at ASTC 4x4, with <=2/255 error; RGB luminance/normal channels
    # remain lossless and full 2K. Keeps the portable source pack manageable.
    if asset == "gravel_ground_01":
        rough = np.clip(((rough.astype(np.int32) + 2) // 4) * 4, 0, 255).astype(np.uint8)
    # Existing authored pigment remains independent of photographic exposure.
    # The measured luminance is centred by its median; normal XY and roughness
    # are original unmodified 8-bit data channels, never treated as sRGB.
    low, med, high = np.percentile(lum, [2, 50, 98])
    span = max(0.07, high - low)
    pigment = np.clip(0.5 + 0.82 * (lum - med) / span, 0.0, 1.0)
    packed = np.stack([np.rint(pigment * 255).astype(np.uint8), normal[..., 0],
                       normal[..., 1], rough], axis=-1)
    img = Image.fromarray(packed, "RGBA")
    # Full 2048x2048 dimensions, lossless data pack. Runtime high-quality GPU
    # compression is handled by Godot; alpha is roughness, NOT transparency.
    if asset == "gravel_ground_01":
        img.save(OUT / name, lossless=True, method=5, quality=90, exact=True)
    else:
        img.save(OUT / name, lossless=True, method=4, exact=True)
    loaded = np.asarray(Image.open(OUT / name).convert("RGBA"))
    if not np.array_equal(loaded, packed):
        raise RuntimeError(f"Lossless texture verification failed: {name}")
    print(name, img.size, (OUT / name).stat().st_size, "bytes", "p10/90",
          np.percentile(pigment, [10, 90]).round(3).tolist())
