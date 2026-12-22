"""Bake original, fictional crop rotation within the supplied OSM farmland union.
No aerial images, downloaded assets, gameplay lots or geospatial claims.
Requires numpy and Pillow, not at runtime. Red: crop cover, green: strips left
unplanted, blue: amount of interior field finish. 512 texels cover 1024 metres.
"""
import json
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
N = 512
ORIGIN = (-384, -576)
M = 2.0


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t*t*(3-2*t)


def bake():
    z, x = np.mgrid[:N, :N] * M + M / 2
    x += ORIGIN[0]
    z += ORIGIN[1]
    fields = json.loads((ROOT / 'game/yozgand/yozgand.json').read_text())['fields']
    image = Image.new('L', (N, N))
    draw = ImageDraw.Draw(image)
    for f in fields:
        draw.polygon([((px-ORIGIN[0])/M, (pz-ORIGIN[1])/M) for px, pz in f['polygon']], fill=255)
    # Three supplied polygons, but two partly overlap: never introduce a border
    # through the overlap. Soft fringe is baked from the union, not mesh triangles.
    fringe = np.asarray(image.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.GaussianBlur(2.05))) / 255.
    out = np.zeros((N, N, 3))
    # East and north belong to separate fields; vary their furrow run and harvest
    # grouping. Long, slightly bowed beds with occasional staggered turning ends.
    for north, angle, seed in [(False, 0.30, 116), (True, -0.16, 211)]:
        group = (z < -180) if north else (z >= -180)
        rng = random.Random(seed)
        a = x*np.cos(angle)+z*np.sin(angle)
        b = -x*np.sin(angle)+z*np.cos(angle)
        across = b + 4.9*np.sin(a/125.+b/210.) + 2.6*np.sin(a/65.-b/157.)
        along = a + 5.4*np.sin(b/93.+a/219.)
        vigor = np.full(x.shape, .5)
        paths = np.zeros(x.shape)
        offset = -850.
        while offset < 850.:
            width = rng.uniform(23., 67.)
            nxt = offset + width
            region = (across >= offset) & (across < nxt)
            trans = -880.-rng.uniform(0., 100.)
            while trans < 950.:
                end = trans + rng.uniform(93., 251.)
                # Adjacent beds occasionally share management / no track; other
                # boundaries receive a narrow desaturated unplanted turn strip.
                level = rng.choice([.10,.20,.30,.48,.58,.65,.76,.86,.95])
                tedge = np.minimum(along-trans, end-along)
                bed = region & (tedge >= 0.)
                vigor[bed] = level
                if rng.random() < .56:
                    paths[bed] = np.maximum(paths[bed], (1.-smooth(.5,3.1,tedge[bed]))*.76)
                trans = end
            if rng.random() < .74:
                edge = np.minimum(across-offset,nxt-across)
                paths[region] = np.maximum(paths[region], (1.-smooth(.45,2.50,edge[region]))*rng.uniform(.6,1.))
            offset = nxt
        # Slow growth / moisture shift, independent of the parcel division.
        vigor += .043*np.sin(a/29.+b/31.) + .055*np.sin(a/78.-b/67.)
        out[:,:,0][group] = vigor[group]
        out[:,:,1][group] = paths[group]
    out[:,:,2] = fringe
    out[:,:,:2] *= (np.asarray(image) > 0)[:,:,None]
    result = Image.fromarray(np.uint8(np.clip(out,0,1)*255+.5))
    result.save(ROOT / 'assets/yozgand_real/field_seasons.png', optimize=True)


if __name__ == '__main__':
    bake()
