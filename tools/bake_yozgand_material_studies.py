"""Bake the documented CC0 source maps from an explicit local directory."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ids = {"white_plaster_rough_02": "lime_plaster.webp", "dry_ground_rocks": "packed_ground.webp"}
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("input_path", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
out = root / "assets/yozgand_real/materials"
out.mkdir(parents=True, exist_ok=True)
sources = json.loads((args.input_path / "verified-material-inputs.json").read_text())
records = {(r["asset"], r["map"]): r for r in sources}

def read(asset, role, mode):
    rec = records[asset, role]
    p = args.input_path / (asset + "_" + role + ".jpg")
    assert hashlib.sha256(p.read_bytes()).hexdigest() == rec["sha256"], str(p)
    img = Image.open(p).convert(mode).resize((512, 512), Image.Resampling.LANCZOS)
    return np.asarray(img, dtype=np.float32) / 255.

for asset, name in ids.items():
    lum = read(asset, "Diffuse", "L")
    normal = read(asset, "nor_gl", "RGB")
    rough = read(asset, "Rough", "L")
    ao = read(asset, "AO", "L")
    # Keep the game's authored pigment; this is local light/dark material detail.
    low, high = np.percentile(lum, [3, 97])
    pigment = np.clip((lum - low) / max(high - low, .02), .0, 1.)
    if asset == "white_plaster_rough_02":
        # Remove large exposure gradients/photographed stains before tiling
        # around metre-scale facades. Keep the true fine pores and chipped coat.
        pad = np.pad(pigment,24,mode="wrap")
        soft = Image.fromarray(np.rint(pad*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(12))
        lowpass = np.asarray(soft,dtype=np.float32)[24:-24,24:-24]/255.
        pigment = np.clip(.5+.92*(pigment-lowpass)+.10*(lowpass-.5),0,1)

    packed = np.stack([pigment, normal[..., 0], normal[..., 1], ao*.78+(1.-rough)*.22], axis=-1)
    img = Image.fromarray(np.rint(packed*255).astype(np.uint8))
    img.save(out / name, quality=91, method=6)
