"""Bake a small, periodic two-scale density field for the mobile sky and swash shaders."""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

SIZE = 512


def field(rng, widths, falloff):
    values = np.zeros((SIZE, SIZE))
    for octave, width in enumerate(widths):
        layer = gaussian_filter(rng.standard_normal(values.shape), width, mode="wrap")
        values += falloff ** octave * layer / layer.std()
    return np.clip(0.5 + (values - values.mean()) / (5.1 * values.std()), 0, 1)


def main():
    rng = np.random.default_rng(4367)
    density = field(rng, (34, 17, 8, 4, 2, 1, 0.5), 0.72)
    detail = field(rng, (9, 4.5, 2.25, 1.125, 0.56), 0.83)
    grain = rng.uniform(size=density.shape)
    channels = np.stack((density, detail, grain), axis=-1)
    output = Path(__file__).resolve().parents[1] / "assets/surfaces/cloud_field.png"
    Image.fromarray((channels * 255).round().astype(np.uint8)).save(output, optimize=True)


if __name__ == "__main__":
    main()
