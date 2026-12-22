"""Original contact/weathering mask for the existing game street geometry.

Red: settlement contact around visible walls. Green: silt and wear beyond lane
and gate edges. Blue: untreated foliage-friendly verge next to mapped edges.
This is an art mask, not a cadastral or land-use map.
"""
from pathlib import Path
import json

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
N = 1536
EXTENT_M = 1024.0
ORIGIN = (-412.0, -462.0)
PXM = N / EXTENT_M
village = ROOT / "game/yozgand"

def data(p):
    return json.loads(p.read_text())

def empty():
    return Image.new("L", (N,N))

def pixels(raw):
    return [((x-ORIGIN[0])*PXM, (z-ORIGIN[1])*PXM) for x,z in raw]

def line(image, coords, width, fill=255, close=False):
    xy = pixels(coords)
    if len(xy)<2: return
    ImageDraw.Draw(image).line(xy + (xy[:1] if close else []), fill=fill,
                              width=max(1,round(width*PXM)), joint="curve")

def smooth(img, metres):
    return np.asarray(img.filter(ImageFilter.GaussianBlur(metres*PXM)),dtype=np.float32)/255.

scene = data(village/"yozgand.json")
front = data(village/"frontages.json")
civil = data(village/"civic.json")
homes = data(ROOT/"world/yozgand/family_sites.json")["placements"]
excluded = {h["source_id"] for h in homes}
excluded.update(i for site in civil for i in site["removed_ids"])
fitted = {r["id"]:r["outline"] for r in data(village/"route_play_clearance.json")["shells"]}
hard = empty()
wall = empty()
for b in scene["buildings"]:
    if b["id"] in excluded: continue
    outline = fitted.get(b["id"],b["footprint"])
    if len(outline)<3: continue
    ImageDraw.Draw(hard).polygon(pixels(outline),fill=255)
    line(wall,outline,.9,close=True)
for b in front["borders"]:
    line(wall,b["points"],.78)
for site in civil:
    line(wall,[site["gate"],site["join"]],.30,fill=74)
narrow = empty()
wide = empty()
for r in scene["roads"]:
    width = float(r["width_m"])
    line(narrow,r["points"],width+1.05)
    line(wide,r["points"],width+4.3)
for r in front["gate_aprons"]:
    line(narrow,r["points"],1.92)
    line(wide,r["points"],4.6,fill=207)
for r in homes:
    line(narrow,[r["gate_xz"],r["road_join_xz"]],1.72)
    line(wide,[r["gate_xz"],r["road_join_xz"]],3.28)
line(narrow,scene["north_ditch"],2.2)
contact = np.clip(1.65*smooth(wall,.55)+.72*smooth(wall,1.8),0,1)
wear = np.clip(smooth(wide,1.25)-.54*smooth(narrow,.54),0,1)
green = np.clip(1.90*smooth(wall,1.33) + .55*smooth(wide,1.6) - .88*smooth(narrow,.92),0,1)
mask = 1.-np.asarray(hard,dtype=np.float32)/255.
out = np.dstack([contact,wear,green])*mask[...,None]
Image.fromarray(np.rint(np.clip(out,0,1)*255).astype(np.uint8)).save(
    ROOT/"assets/yozgand_real/materials/ground_contacts.webp",lossless=True,method=6)
