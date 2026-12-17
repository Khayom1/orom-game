#!/usr/bin/env python3
"""Bake the four original compound-leaf silhouettes used by Chashmasor.
Pillow only. Inputs are procedural, with no model weights/network/assets.
Run from a full OROM checkout: python tools/bake_chashmasor_canopy.py
The four variants are packed in 128 px cells with transparent gutters.
"""
from math import cos, pi, sin
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw

CELL, SAMPLE = 128, 3
ATLAS = Path(__file__).resolve().parents[1] / "assets/town/chashmasor_canopy.png"
PALETTES = [
    ((50, 74, 35), (135, 156, 74)),
    ((47, 70, 41), (111, 151, 82)),
    ((57, 77, 35), (137, 150, 68)),
    ((49, 80, 40), (123, 155, 74)),
]


def point(x, y):
    return round(x * SAMPLE), round(y * SAMPLE)


def leaf(draw, x, y, angle, length, width, base, lit):
    u, v = cos(angle), sin(angle)
    a, b = -v, u
    outline = [
        (0, 0), (.24, -.57), (.46, -.99), (.66, -.73),
        (.87, -.42), (1, 0), (.91, .25), (.60, .70),
        (.45, .85), (.21, .47),
    ]
    points = [point(x+u*t*length+a*s*width, y+v*t*length+b*s*width) for t, s in outline]
    draw.polygon(points, fill=base)
    draw.polygon(points[:6], fill=lit)
    draw.line([points[0], point(x+u*length*.80, y+v*length*.80)], fill=base, width=2)


def sprig(draw, rng, ox, oy, angle, length, dark, light, leaf_variant):
    u, v = cos(angle), sin(angle)
    end = ox+u*length, oy+v*length
    draw.line([point(ox, oy), point(*end)], fill=(79, 85, 46, 238), width=2*SAMPLE)
    for j in range(9):
        t = (j + .75) / 10
        x, y = ox+u*t*length, oy+v*t*length
        # Alternate leaf angle, internode and width to avoid a brush stamp.
        for side in [-1., 1.]:
            shine = rng.uniform(.10,.92)
            rgb = tuple(round(a+(b-a)*shine) for a,b in zip(dark,light))
            tone = (*rgb, 255)
            lit = (*(min(255, round(x*1.17)) for x in rgb), 255)
            heading = angle + side*rng.uniform(.63,1.28)
            size = rng.uniform(8.0,14.9)*(1-t*.29)
            leaf(draw,x+rng.uniform(-1.8,1.8),y,heading,size,size*leaf_variant*rng.uniform(.21,.34),tone,lit)


def tile(index):
    rng = Random(80281+index*164)
    layer = Image.new("RGBA", (CELL*SAMPLE, CELL*SAMPLE))
    draw = ImageDraw.Draw(layer)
    dark, light = PALETTES[index]
    for i in range(8):
        angle = i*2*pi/8+rng.uniform(-.27,.27)
        u, v = cos(angle), sin(angle)
        ox, oy = 64+u*8+rng.uniform(-7,7), 68+v*7+rng.uniform(-8,8)
        sprig(draw,rng,ox,oy,angle,rng.uniform(34,46),dark,light,.93 if index%2 else 1.12)
    # One shorter top spray and spaces in the lower crown.
    sprig(draw,rng,57,63,-1.27,31,dark,light,1.05)
    return layer.resize((CELL,CELL), Image.Resampling.LANCZOS)


def main():
    atlas = Image.new("RGBA", (CELL*2,CELL*2))
    for variant in range(4):
        atlas.paste(tile(variant), ((variant%2)*CELL,(variant//2)*CELL))
    atlas.save(ATLAS, optimize=True)
    print(ATLAS, ATLAS.stat().st_size)


if __name__ == "__main__":
    main()

