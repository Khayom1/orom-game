"""Derive a neutral charcoal 256px seat swatch from one verified ambientCG CC0 material.
Pass the official Fabric012_1K-JPG.zip and an output PNG. No network access at build or runtime.
"""
import argparse
import hashlib
import io
from pathlib import Path
from zipfile import ZipFile
import numpy as np
from PIL import Image

PIN = "86811a1e4eb18def5ce8e1ed5b894407958f40b3d68966edf735efc43f7a0896"
def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("source", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    if hashlib.sha256(args.source.read_bytes()).hexdigest() != PIN:
        raise SystemExit("Unexpected Fabric012 archive; inspect version and rights before updating.")
    with ZipFile(args.source) as archive:
        sample = Image.open(io.BytesIO(archive.read("Fabric012_1K-JPG_Color.jpg"))).convert("L")
    # Preserve the original graphite insert's mean hue; retain the source's weave geometry.
    sample = sample.resize((256, 256), Image.Resampling.LANCZOS)
    grey = np.asarray(sample).astype(np.float32)
    centered = np.clip(grey-grey.mean(), -29, 36)*.93
    rgb = np.clip(np.rint(centered[:,:,None]+[52,53,54]), 0, 255).astype(np.uint8)
    Image.fromarray(rgb).save(args.output, optimize=True)

if __name__ == "__main__":
    main()
