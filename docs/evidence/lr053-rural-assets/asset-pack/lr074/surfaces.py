"""Original OROM rural patterns. Offline only; write to an empty staging root."""
from pathlib import Path
from hashlib import sha256
from argparse import ArgumentParser
import json
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[5]
REL = Path("assets/rural/reference_pack_lr053/lr074")
BASE = "bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c"
N = 256
Y, X = np.mgrid[:N, :N] / N
T = 2 * np.pi
SPECS = [
    ("orchard_loam", "Orchard loam", 741, 1.6, "Clods, leaf fragments and fine mineral flecks."),
    ("cracked_clay", "Dry terrace clay", 742, 1.6, "Oxide-rich plates divided by irregular narrow cracks."),
    ("bar_gravel", "River gravel", 743, 1.6, "Worn flattened stones in a fine alluvial matrix."),
    ("split_stone", "Split fieldstone", 744, 2.0, "Broad angular pieces with oblique mineral bands."),
    ("canal_mud", "Canal silt", 745, 1.6, "Damp smooth hollows interrupted by rough drying crust."),
    ("straw_verge", "Straw verge", 746, 1.6, "Matted stems, crossed tufts and glimpses of ochre earth."),
    ("cart_path", "Cart lane", 747, 3.2, "A parallel pair of compressed wheel lines along V."),
    ("ripple_sand", "Fine bank sand", 748, 1.6, "Low sinuous ridges and tiny dark mineral grains."),
]
CHANNELS = ("albedo", "normal", "roughness")


def smooth(a, b, x):
    f = np.clip((x-a)/(b-a), 0, 1)
    return f*f*(3-2*f)


def lerp(a, b, t):
    return a + (b-a)*t


def make(name, seed, metres):
    rng = np.random.default_rng(seed)

    def noise(sigma):
        a = gaussian_filter(rng.standard_normal((N, N)), sigma, mode="wrap")
        return np.clip((a-a.mean()) / a.std(), -3., 3.)

    def cells(count, warp, ratio=1):
        # Toroidal metric, not mirrored or feathered edges.
        q = np.stack(((X + warp*noise(5)) % 1, (Y + warp*noise(5)) % 1 * ratio), -1)
        p = rng.random((count, 2))*[1, ratio]
        d, i = cKDTree(p, boxsize=[1, ratio]).query(q, 2)
        gap = (d[..., 1] - d[..., 0])*N
        return gap, d[..., 0]*N, rng.random(count)[i[..., 0]]

    def scatter(n, length, radius, bend, drift, clusters=1):
        # Small local elliptical strokes; repeat each clipped edge fragment.
        top = np.zeros_like(X)
        hue = np.zeros_like(X)
        for _ in range(n):
            x, y = rng.uniform(0, N, 2)
            angle = rng.normal(drift, bend)
            for j in range(clusters):
                a = angle + rng.uniform(-.46, .46)
                r = rng.uniform(.45, 1.25)*radius
                k = rng.uniform(.45, 1.25)*length
                l = int(np.ceil(max(r, k)+1))
                yy, xx = np.mgrid[-l:l+1, -l:l+1]
                u = xx - (x-int(x))
                v = yy - (y-int(y))
                d = ((u*np.cos(a)+v*np.sin(a))/k)**2 + ((v*np.cos(a)-u*np.sin(a))/r)**2
                strength = np.maximum(0., 1.-d)**.62
                idx = ((int(y)+yy) % N, (int(x)+xx) % N)
                hue[idx] = np.where(strength > top[idx], rng.uniform(-1, 1), hue[idx])
                top[idx] = np.maximum(top[idx], strength)
                x = (x + rng.normal(0, 2)) % N
                y = (y + rng.normal(0, 2)) % N
        return top, hue

    macro, clump, grit, grain = noise(17), noise(4), noise(1.15), noise(0)
    h = .003*macro + .0015*clump + .0008*grit + .00042*grain
    rough = .80 + .022*macro + .02*grit + .008*grain
    tint = macro*5 + clump*4 + grit*3 + grain*3.2
    chroma = 1.5*macro+.8*grit
    if name == "orchard_loam":
        base = [124, 93, 65]
        leaf, tone = scatter(148, 5.6, 1.4, 2.5, .5)
        dot, mineral = scatter(590, 2.3, 1.4, 2., .2)
        mound = smooth(-.2, 1.3, clump+.4*grit)
        h += .008*mound + .004*leaf + .004*dot
        tint += 11*mound + (49+24*tone)*leaf + (9+34*mineral)*dot
        chroma += leaf*13
        rough += .045*mound - .14*dot
    elif name == "cracked_clay":
        base = [175, 124, 83]
        gap, _, cell = cells(65, .009)
        crack = 1-smooth(.12, 2.75, gap+.14*grit)
        lip = 1-smooth(.5, 6, gap)
        h = h*.61 + .0022*lip - .008*crack + .001*cell
        tint += -58*crack + 9*lip + 14*(cell-.5)
        chroma += 3*lip
        rough += .035 + .05*crack
    elif name == "bar_gravel":
        base = [122, 113, 99]
        # Packed, rounded river stones with exposed fines in the interstices.
        gap, dist, cell = cells(330, .0018, 1.38)
        rock = smooth(.15, 4.7, gap) * (1-smooth(5, 13, dist))
        h = .68*h + rock*(.009+.007*cell)
        light = np.sin(cell*19.3)*26
        tint += rock*(light+28) - 17*(1-rock)
        chroma += rock*(cell*22-13)
        rough -= rock*(.10+.19*cell)
    elif name == "split_stone":
        base = [128, 123, 111]
        gap, _, cell = cells(17, .005, 1.7)
        slab = smooth(.15, 5.2, gap)
        vein = np.sin(T*(X*9-Y*16+cell*.74 + .12*clump + .24*macro))
        line = smooth(.7, .99, vein)
        h = .72*h + slab*(.016 + cell*.006) + slab*line*.001
        tint = .85*tint + slab*(cell*32 + line*13 + 10) - 25 + 3*grit
        chroma += slab*(cell*15-10)
        rough -= slab*(.08+.045*line)
    elif name == "canal_mud":
        base = [116, 87, 63]
        ripple = np.sin(T*(Y*8+X*2+macro*.23))
        wet = 1-smooth(-.22, .19, macro+.21*clump+.095*grit)
        h = lerp(h+.001*ripple, -.0018+.00025*ripple, wet)
        tint = lerp(tint+5, -22+3*macro+1.5*grain+1.3*ripple, wet)
        chroma -= wet*6
        rough = lerp(rough-.09, .24+.02*ripple+.012*grit, wet)
    elif name == "straw_verge":
        base = [125, 108, 70]
        stalk, tone = scatter(725, 12, 1.04, .63, -.67, 3)
        old, hue = scatter(590, 6, 1.08, 1.6, .46)
        h = .84*h + old*.0026 + stalk*.004
        tint += (29+35*hue)*old + (54+31*tone)*stalk
        chroma += 7*stalk + 2*old
        rough += .07 + .02*stalk
    elif name == "cart_path":
        base = [153, 124, 91]
        drift = .010*np.sin(T*Y) + .003*noise((7, 3))
        d = np.abs(np.abs(X-.5-drift)-.205)
        track = 1-smooth(.023, .056, d)
        shoulder = 1-smooth(.052, .081, d)
        dot, tone = scatter(710, 2.0, 1.25, 1.7, .5)
        h = 1.7*h + .005*dot + .007*shoulder - .028*track
        tint += 24*track-10*shoulder + (24+34*tone)*dot + track*noise((5, .65))*4
        chroma -= track*3
        rough += .04 - .19*track - .06*dot
    elif name == "ripple_sand":
        base = [193, 163, 116]
        wave = T*(Y*10 + X*2 + .25*macro + .03*clump)
        crest = np.sin(wave) + .3*np.sin(wave*2+.85)
        dark, _ = scatter(195, 1.75, 1.35, 1.9, -.3)
        h = .49*h + .004*crest + .001*dark
        tint = .78*tint + 7*crest - 33*dark
        chroma += 1.6*crest
        rough += .074 + .028*crest
    else:
        raise ValueError(name)
    rgb = base + tint[..., None] + chroma[..., None]*[1, .22, -.72]
    h = gaussian_filter(h, .65, mode="wrap")
    # +X along image right; tangent +Y up, opposite PNG row order.
    slopes = [(np.roll(h, -1, axis)-np.roll(h, 1, axis))*N/(2*metres) for axis in (1, 0)]
    normal = np.stack((-slopes[0], slopes[1], np.ones_like(h)), axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    u8 = lambda z: np.rint(np.clip(z, 0, 255)).astype("uint8")
    maps = u8(rgb), u8(127.5*(normal+1)), u8(255*np.clip(rough, .14, .97))
    if name == "canal_mud":
        # Put the origin one eighth into the tile, away from the busiest
        # wet/dry transition. A phase shift only, no edge blending.
        maps = tuple(np.roll(m, (-N//8, -N//8), (0, 1)) for m in maps)
    return maps


def mip_blocks(n, size=4):
    return sum(((max(1, n >> level) + size-1)//size)**2 for level in range(n.bit_length()))


def build(root):
    dst = root / REL
    dst.mkdir(parents=True, exist_ok=False)
    entries = []
    for name, title, seed, metres, description in SPECS:
        item = dict(id=name, title=title, seed=seed, repeat_metres=metres, design=description, maps={})
        for key, data in zip(CHANNELS, make(name, seed, metres), strict=True):
            path = dst/f"{name}_{key}.png"
            Image.fromarray(data).save(path, compress_level=9)
            item["maps"][key] = dict(file=path.name, bytes=path.stat().st_size,
                                      sha256=sha256(path.read_bytes()).hexdigest())
        item["png_bytes"] = sum(v["bytes"] for v in item["maps"].values())
        entries.append(item)
    inventory = dict(base=BASE, pixels=[N, N], addressing="repeat U/V",
                     license="CC0-1.0 (original OROM rural visual patterns; see ../../LICENSE.txt)",
                     maps=dict(albedo="sRGB RGB8", normal="linear OpenGL +Y tangent RGB8",
                               roughness="linear L8, R channel"),
                     total_png_bytes=sum(i["png_bytes"] for i in entries),
                     estimated_block_bytes_full_mips_per_set={
                         "ETC2 RGB8 + EAC RG11 + EAC R11": mip_blocks(N)*32,
                         "ETC2 RGB8 only (flat normal, scalar roughness)": mip_blocks(N)*8},
                     materials=entries)
    (dst/"inventory.json").write_text(json.dumps(inventory, indent=2)+"\n")


if __name__ == "__main__":
    cli = ArgumentParser(description=__doc__)
    cli.add_argument("staging_root", type=Path)
    build(cli.parse_args().staging_root)
