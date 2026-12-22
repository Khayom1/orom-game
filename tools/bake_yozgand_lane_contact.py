"""Bake an art-directed, procedural contact map for one of OROM's Yozgand lanes.

No source imagery or private parcels. The coordinates attach decorative tones
to existing game footprint, wall extents, and doorstep approaches. This file
does not change height, collision, traffic, or road-map geometry.
"""
import json
import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
X0, Z0 = -66.0, 173.0
DX, DZ = 82.0, 80.0
NX, NZ = 144, 144
ART_IDS = frozenset({
    "049f5939745882", "480e0338d3bd69", "484f42ef1ae18b",
    "581c7fb728df9f", "5f09f670b910dd", "e39d797170d74c", "fccd89829c74a3",
})
YARD = ROOT / "game/yozgand"
RENDER = ROOT / "assets/panj_yozgand_real/terrain"
LAYOUT = json.loads((YARD / "yozgand.json").read_text())
FRONT = json.loads((YARD / "frontages.json").read_text())
SEGMENTS = []
SEEDS = set()
for building in LAYOUT["buildings"]:
    if building["id"] in ART_IDS:
        SEEDS.add(building["seed"])
        pp = building["footprint"]
        SEGMENTS.extend((a, b, 1.18) for a, b in zip(pp, pp[1:] + pp[:1]))
assert len(SEEDS) == len(ART_IDS)
SEGMENTS += [(o["points"][0], o["points"][1], .60) for o in FRONT["borders"] if o["seed"] in SEEDS]
PATHS = []
for o in FRONT["gate_aprons"]:
    if o["seed"] not in SEEDS:
        continue
    a, b = o["points"]
    v = (b[0] - a[0], b[1] - a[1])
    scale = math.hypot(*v)
    # Wear diminishes as the apron enters the court. Blend it, don't add a new path.
    c = (b[0] + v[0] * 2.8 / scale, b[1] + v[1] * 2.8 / scale)
    PATHS.extend([(a, b, .78), (b, c, .55)])
ROAD = [[13.89, 115.51], [-35.41, 249.19]]

def dist(x, y, a, b):
    dx, dy = b[0]-a[0], b[1]-a[1]
    t = min(1, max(0, ((x-a[0])*dx+(y-a[1])*dy) / (dx*dx+dy*dy)))
    return math.hypot(x-a[0]-dx*t, y-a[1]-dy*t)

def fade(a, b, x):
    t = min(1., max(0., (x-a)/(b-a)))
    return t*t*(3.-2.*t)

def to_byte(x):
    return max(0, min(255, round(x*255)))

raw = bytearray()
for iy in range(NZ):
    raw.append(0)
    y = Z0 + (iy + .5)*DZ/NZ
    for ix in range(NX):
        x = X0 + (ix + .5)*DX/NX
        border = min(x-X0, X0+DX-x, y-Z0, Z0+DZ-y)
        blend = fade(0., 10., border)
        under = max((math.exp(-1.85*(dist(x,y,a,b)/s)**2) for a,b,s in SEGMENTS), default=0.)
        sweep = max((math.exp(-1.15*(dist(x,y,a,b)/s)**2) for a,b,s in PATHS), default=0.)
        street = dist(x,y,*ROAD)
        shoulder = math.exp(-1.16*((street-3.58)/.54)**2)
        variance = .72 + .15*math.sin(x*.78+y*.33) + .08*math.sin(x*1.31-y*.91)
        almost_grass = fade(.02,.46,under*.56+shoulder*.54)*variance*(1.-.82*sweep)
        raw.extend((to_byte(blend*under),to_byte(blend*sweep),to_byte(blend*almost_grass)))

def chunk(kind, payload):
    return (struct.pack(">I", len(payload)) + kind + payload
            + struct.pack(">I", zlib.crc32(kind+payload)))

data = (
    b"\x89PNG\r\n\x1a\n"
    + chunk(b"IHDR", struct.pack(">IIBBBBB", NX, NZ, 8, 2, 0, 0, 0))
    + chunk(b"IDAT", zlib.compress(raw, 9))
    + chunk(b"IEND", b"")
)
(RENDER / "lane_contact.png").write_bytes(data)
print("Lane contact; art anchors:",len(SEEDS),"boundary faces:",len(SEGMENTS),"bytes:",len(data))
