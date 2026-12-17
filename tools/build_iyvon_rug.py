#!/usr/bin/env python3
"""Bake the original geometric rug for home_01 (CC0-1.0)."""
from pathlib import Path
from PIL import Image
import numpy as np

def build():
    y, x = np.mgrid[:512, :640]
    edge = np.minimum(np.minimum(x, 639 - x), np.minimum(y, 511 - y))
    color = np.full(x.shape + (3,), (124, 48, 37), dtype=np.float32)
    color[(edge > 12) & (edge < 44)] = (44, 48, 49)
    color[(edge == 8) | (edge == 11) | (edge == 44) | (edge == 47)] = (189, 144, 83)
    border = (edge >= 21) & (edge <= 34)
    color[border & ((x + y) % 22 < 9)] = (169, 114, 57)
    ox, oy = np.abs((x % 128) - 64), np.abs((y % 128) - 64)
    diamond = ox + oy
    field = edge > 53
    color[field & (diamond < 49)] = (28, 49, 48)
    color[field & (diamond < 37)] = (185, 133, 74)
    color[field & (diamond < 28)] = (48, 54, 51)
    color[field & (diamond < 14)] = (171, 73, 45)
    color[field & ((ox == 0) | (oy == 0)) & (diamond < 21)] = (213, 181, 125)
    weave = ((x & 1) * ((y & 1) * 2 - 1)) * 7
    grain = np.random.default_rng(409).normal(0.0, 3.2, x.shape)
    rgb = np.clip(color + (weave + grain)[..., None], 0, 255).astype(np.uint8)
    dest = Path(__file__).resolve().parents[1] / "assets/surfaces/iyvon_rug.png"
    Image.fromarray(rgb).save(dest, optimize=True)

if __name__ == "__main__":
    build()
