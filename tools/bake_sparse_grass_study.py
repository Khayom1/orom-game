#!/usr/bin/env python3
"""Rebuild the packed 2K CC0 sparse-grass material from pinned local scans."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
MATERIALS = ROOT / "assets/yozgand_real/materials"
SOURCE = json.loads((MATERIALS / "sparse_grass_source.json").read_text())

def bake(source_dir: Path, output: Path):
    for key, record in SOURCE["inputs"].items():
        path = source_dir / f"{key}.jpg"
        if hashlib.sha256(path.read_bytes()).hexdigest() != record["sha256"]:
            raise ValueError(f"Source mismatch: {key}")
    diffuse = np.array(Image.open(source_dir / "Diffuse.jpg").convert("RGB"), dtype=np.float32)
    normal = np.array(Image.open(source_dir / "nor_gl.jpg").convert("RGB"))
    mask = np.array(Image.open(source_dir / "Mask.jpg").convert("L"))
    if diffuse.shape != (2048, 2048, 3) or normal.shape != diffuse.shape or mask.shape != diffuse.shape[:2]:
        raise ValueError("The scans must retain the original 2K dimensions")
    lum = diffuse @ np.array([.2126, .7152, .0722])
    low, high = SOURCE["luminance_p02_p98"]
    lum = np.rint(np.clip((lum - low) / (high - low), 0, 1) * 255).astype(np.uint8)
    mask = np.rint(np.rint(mask.astype(np.float32) / 255 * 63) / 63 * 255).astype(np.uint8)
    packed = np.stack([lum, normal[:, :, 0], normal[:, :, 1], mask], axis=-1)
    Image.fromarray(packed, "RGBA").save(output, lossless=True, method=6, exact=True)
    if not np.array_equal(np.array(Image.open(output)), packed):
        raise RuntimeError("A packed data channel was altered")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_dir", type=Path)
    parser.add_argument("--output", type=Path, default=MATERIALS / "sparse_grass_2k.webp")
    args = parser.parse_args()
    bake(args.source_dir, args.output)
