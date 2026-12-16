"""Author longer original OROM material periods. Offline; no runtime importer."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parents[6]
OUT = Path("assets/rural/reference_pack_lr053/lr080/materials")
BASE = "84f0351d5660b36647df14403fac173de78c8b2e"
SETS = {
    "silt_long": ("canal_mud", (512, 512), (3.2, 3.2), 800745),
    "cart_long": ("cart_path", (256, 512), (3.2, 6.4), 800747),
}
ROLES = "albedo", "normal", "roughness"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def smooth(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def tiled_noise(rng, shape, sigma, *, peak=3):
    a = gaussian_filter(rng.standard_normal(shape), sigma, mode="wrap")
    return np.clip((a-a.mean()) / a.std(), -peak, peak)


def grit_scatter(rng, shape, count):
    h, w = shape
    dots, tint = np.zeros(shape), np.zeros(shape)
    for _ in range(count):
        px, py = rng.uniform([0, 0], [w,h])
        y, x = np.mgrid[-4:5, -4:5]
        cx, cy = (x+int(px))%w, (y+int(py))%h
        x, y = x-(px-int(px)), y-(py-int(py))
        a = rng.uniform(0, np.pi)
        length, thick = rng.uniform([1.15, .45], [3.25, 1.40])
        d = ((x*np.cos(a)+y*np.sin(a))/length)**2 + ((y*np.cos(a)-x*np.sin(a))/thick)**2
        mask = np.maximum(0, 1-d)**.71
        tint[cy,cx] = np.where(mask > dots[cy,cx], rng.uniform(-1, 1), tint[cy,cx])
        dots[cy,cx] = np.maximum(dots[cy,cx], mask)
    return dots,tint


def make(name):
    _, (w,h), (u_metres,v_metres), seed = SETS[name]
    rng = np.random.default_rng(seed)
    shape = (h,w)
    y,x = np.mgrid[:h,:w]
    u,v = x/w, y/h
    tau = 2*np.pi
    def noise(sigma):
        return tiled_noise(rng, shape, sigma)
    clump, grit, grain = noise(4), noise(1.15), noise(0)
    if name == "silt_long":
        # A slightly elongated damp patch field, smaller dry islands, and
        # low-scale asymmetric ripple striations. This is authored artwork,
        # not photographed soil, and not a water simulation.
        roll = noise((41, 36))
        margin = noise((18, 12)) + .55*clump
        thread = .21*np.sin(tau*(v*3+u+roll*.29))
        wet = 1-smooth(-.41, .22, roll + .31*margin + thread)
        crest = np.sin(tau*(v*17+u*4+roll*.25+margin*.14))
        spot, spot_tint = grit_scatter(rng, shape, 760)
        spot *= 1-wet
        crust = 1-smooth(.03, .23, abs(wet-.63))
        # Keep high-frequency roughness physically aligned to the flecks,
        # and darken damp areas independently of illumination.
        tint = (1-wet)*(5+5*roll+4*clump+3*grit+3.2*grain) + wet*(-22+2*roll+1.65*grain)
        tint += (17+13*spot_tint)*spot + 1.3*crest - 3.3*crust
        red = 1.5*roll + .8*grit - 6.0*wet
        height = (1-wet)*(.0029*roll+.00165*clump+.00086*grit+.00055*grain+.003*spot+.0013*crest)
        height += wet*(-.0018+.00027*crest)-.00065*crust
        rough = (1-wet)*(.74+.019*roll+.033*grit+.026*grain) + wet*(.25+.025*crest+.021*grit+.018*grain)
        rough += .018*crust - .056*spot
        values = [116, 87, 63]
    else:
        # Fixed nominal wheel spacing, independent rut debris and local
        # erosion. Two old lengths fit before the new pattern repeats.
        macro = noise((25, 17))
        drift = .015*np.sin(tau*(v*2+.31)) + .009*np.sin(tau*(v*3-.40)) + .006*noise((22, 6))
        flank = np.where(u > .5, 1., -1.)
        measure = abs(u-.5-drift - flank*(.205+.004*noise((31, 11))))
        width = .020 + .005*np.sin(tau*(v*2+flank*.20)) + .003*macro
        track = 1-smooth(width, width+.039, measure)
        edge = 1-smooth(width+.032, width+.060, measure)
        fragmented = smooth(-.67, .96, macro + .70*clump)
        lane_mark = track*(.74+.22*fragmented)
        grit_dots, dot_tint = grit_scatter(rng, shape, 1470)
        tint = macro*5.2 + clump*4.4 + grit*3.12 + grain*3.5 + 25*lane_mark-10*edge
        tint += (25+34*dot_tint)*grit_dots + track*noise((5, .66))*4
        red = 1.2*macro + .8*grit - 3.1*track
        material_noise = .0048*macro + .0025*clump + .00143*grit + .00074*grain
        height = material_noise+.0052*grit_dots+.0071*edge-.030*lane_mark
        rough = .835+.064*macro+.020*grit+.010*grain-.177*lane_mark-.06*grit_dots + .017*track*noise((14,5))
        values = [153, 124, 91]
    albedo = np.array(values)+tint[...,None]+red[...,None]*[1,.22,-.72]
    height = gaussian_filter(height, .65, mode="wrap")
    u_slope = (np.roll(height, -1, 1)-np.roll(height, 1,1))*w/(2*u_metres)
    v_slope = (np.roll(height, -1, 0)-np.roll(height, 1,0))*h/(2*v_metres)
    normal = np.stack((-u_slope, v_slope, np.ones(shape)), axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    maps = albedo, 127.5*(normal+1), 255*np.clip(rough,.14,.97)
    return tuple(np.rint(np.clip(a,0,255)).astype(np.uint8) for a in maps)


def blocks(w, h):
    total = 0
    while (w,h) != (1,1):
        total += ((w+3)//4)*((h+3)//4)
        w, h = max(1,w//2), max(1,h//2)
    return total+1


def generate(stage):
    dst = stage/OUT
    dst.mkdir(parents=True, exist_ok=False)
    result = dict(base=BASE, units="metres", encoding={"albedo":"sRGB RGB8",
        "normal":"linear +Y tangent RGB8", "roughness":"linear L8"}, materials={})
    for k,(prior,(w,h),period,seed) in SETS.items():
        files = {}
        for role,pixels in zip(ROLES, make(k), strict=True):
            p = dst/f"{k}_{role}.png"
            Image.fromarray(pixels).save(p, compress_level=9)
            raw = p.read_bytes()
            files[role] = dict(file=p.name, bytes=len(raw), sha256=digest(raw))
        result["materials"][k] = dict(prior=prior, size=[w,h], period=period, seed=seed,
            address_mode="Repeat U/V; apply one common origin to all three maps", maps=files,
            source_png_bytes=sum(m["bytes"] for m in files.values()),
            full_mip_blocks=blocks(w,h), estimated_full_mips_etc2_eac=blocks(w,h)*32)
    (dst/"inventory.json").write_text(json.dumps(result,indent=2)+"\n")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path)
    generate(parser.parse_args().stage)
