"""Reconstruct a CPU material contact sheet from the shipping PNGs, not source noise."""
from pathlib import Path
import json
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

BASE = Path(__file__).resolve().parents[5]/"assets/rural/reference_pack_lr053/lr074"


def srgb(x):
    return np.where(x <= .0031308, 12.92*x, 1.055*np.maximum(0, x)**(1/2.4)-.055)


def unit(x):
    return x/np.linalg.norm(x, axis=-1, keepdims=True)


def light(rgb, normal, rough):
    # Fixed diagnostic light; views do not represent any engine BRDF.
    diffuse = np.where(rgb <= .04045, rgb/12.92, ((rgb+.055)/1.055)**2.4)
    n = unit(normal*2 - 1)
    l = unit(np.array([-.56, .59, .67]))
    half = unit(l+np.array([0, 0, 1]))
    ndl = np.clip(n @ l, 0, 1)
    ndh = np.clip(n @ half, 0, 1)
    glint = ((1-rough)**3)*(.022+.82*ndh**(12+105*(1-rough)))
    return np.clip(diffuse*(.22+1.24*ndl[..., None])+glint[..., None], 0, 1)


def to_img(x):
    return Image.fromarray(np.rint(np.clip(x*255, 0, 255)).astype('uint8'))


def plate(path):
    inv = json.loads((BASE/"inventory.json").read_text())
    im = Image.new("RGB", (1312, 980), "#F2EEE5")
    draw = ImageDraw.Draw(im)
    regular = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
    bold = regular[:-4]+"-Bold.ttf"
    mono = regular[:-8]+"SansMono.ttf"
    def label(x, y, text, size=14, font=regular, color="#283D38"):
        draw.text((x, y), text, fill=color, font=ImageFont.truetype(font, size))
    def slot(x, y, p, sz):
        im.paste(p.resize((sz, sz), Image.Resampling.LANCZOS), (x, y))
    draw.rectangle((0, 0, im.width, 87), fill="#182E2A")
    label(36, 20, "OROM  /  Ground studies", 31, bold, "#FBF8F0")
    label(37, 59, "RURAL DISTRICT     /     EIGHT REPEATING MATERIALS     /     ORIGINAL PROCEDURAL ART", 13, mono, "#C7DBC2")
    label(1080, 39, "J2   /   LR-074", 19, mono, "#F5CB8C")
    for j, mat in enumerate(inv["materials"]):
        x, y = 36 + (j % 4)*317, 112+(j//4)*406
        label(x, y, mat["title"], 21, bold)
        label(x, y+30, f"{mat['repeat_metres']:.1f} m repeat  /  {mat['png_bytes']/1024:.1f} KiB", 14, mono)
        maps = [Image.open(BASE/mat["maps"][k]["file"]) for k in ("albedo", "normal", "roughness")]
        lit = light(*[np.asarray(m, dtype=np.float64)/255. for m in maps])
        slot(x, y+57, to_img(srgb(lit)), 190)
        # Filter the lit comparison in linear light over a 2×2 repeat.
        far = np.tile(lit, (2, 2, 1)).reshape(64, 8, 64, 8, 3).mean((1, 3))
        slot(x+198, y+57, to_img(srgb(far)), 91)
        slot(x+198, y+156, maps[0], 91)
        slot(x, y+255, maps[1], 91)
        slot(x+99, y+255, maps[2], 91)
        label(x+198, y+261, "LIT ×1", 13, bold)
        label(x+198, y+283, "FAR ×2", 13, bold)
        label(x+198, y+305, "ALBEDO", 13, bold)
        label(x, y+355, "NORMAL       ROUGHNESS", 13, mono)
    draw.line((36, 922, 1275, 922), fill="#9CA79B")
    label(36, 940, "CPU light study, not gameplay. Upper left: lit tile. Upper right: 2 × 2 filtered repeat over albedo. Bottom: +Y tangent normal and roughness.", 16)
    im.save(path, "JPEG", quality=91, subsampling=0, optimize=True)


if __name__ == "__main__":
    plate(sys.argv[1])
