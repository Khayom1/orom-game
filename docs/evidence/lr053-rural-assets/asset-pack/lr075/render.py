"""Offline orthographic inspection. All positions in metres; no engine or GPU."""
from dataclasses import dataclass
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import map_coordinates

from inventory import camera, norm, require

SUN = norm(np.array([-.68, 1., .41]))
BACK = (237, 235, 224)
W, H = 960, 560
CAMS = ((-9, 18), (32, 35))
TIERS = ("near", "far")


def srgb(x):
    x = np.maximum(x, 0)
    return np.clip(np.rint(255*np.where(x < .0031308, x*12.92, 1.055*x**(1/2.4)-.055)), 0, 255).astype("uint8")


def bilinear(t, uv):
    h, w = t.shape[:2]
    v = np.array([uv[:, 1]*h-.5, uv[:, 0]*w-.5])
    return np.column_stack([map_coordinates(c, v, order=1, mode="nearest") for c in t.transpose(2, 0, 1)])


def fragments(xyz, faces, two_sided, width, height):
    """Vectorized batches of bounded screen rectangles; no painter sorting."""
    p = xyz[faces]
    lo = np.maximum(np.floor(p[:, :, :2].min(1)).astype(int), (0, 0))
    hi = np.minimum(np.ceil(p[:, :, :2].max(1)).astype(int), (width, height))
    u, v = p[:, 1]-p[:, 0], p[:, 2]-p[:, 0]
    area = u[:, 0]*v[:, 1]-u[:, 1]*v[:, 0]
    keep = np.abs(area) > 1e-9 if two_sided else area < -1e-9
    sizes = np.maximum(hi-lo, 0)
    counts = sizes[:, 0]*sizes[:, 1]*keep
    ends = np.cumsum(counts)
    start = 0
    while start < len(faces):
        stop = max(start+1, np.searchsorted(ends, ends[start]+112000))
        ids = np.repeat(np.arange(start, stop), counts[start:stop])
        idx = np.arange(len(ids)) - (ends-counts)[ids] + (ends[start]-counts[start])
        start = stop
        y, x = np.divmod(idx, sizes[ids, 0])
        x += lo[ids, 0]
        y += lo[ids, 1]
        a, b = x+.5-p[ids, 0, 0], y+.5-p[ids, 0, 1]
        f = (a*v[ids, 1] - b*v[ids, 0])/area[ids]
        g = (b*u[ids, 0] - a*u[ids, 1])/area[ids]
        hit = (f >= 0) & (g >= 0) & (f+g <= 1)
        if np.any(hit):
            i, j, k = ids[hit], f[hit], g[hit]
            depth = p[i, 0, 2]+j*u[i, 2]+k*v[i, 2]
            yield (x[hit], y[hit], depth, faces[i], np.stack([1-j-k, j, k], 1), area[i] > 0)


def mesh(rgb, z, model, q, basis, scale, origin):
    xyz = q @ basis * scale + origin
    require(xyz[:, 0].min() >= 0 and xyz[:, 0].max() <= z.shape[1]
            and xyz[:, 1].min() >= 0 and xyz[:, 1].max() <= z.shape[0], "framing")
    for x, y, depth, tri, weights, back in fragments(xyz, model.faces, model.two_sided, *z.shape[::-1]):
        np.maximum.at(z, (y, x), depth)
        hit = depth == z[y, x]
        if not hit.any():
            continue
        def interpolate(data):
            return np.einsum("ij,ijk->ik", weights[hit], data[tri[hit]])
        color = interpolate(model.colors)
        n = norm(interpolate(model.normals))
        n[back[hit]] *= -1
        if model.uv is not None:
            color *= bilinear(model.texture, interpolate(model.uv))
        key = np.maximum(n @ SUN, 0.)
        fill = .33+.10*n[:, 1]+.09*np.maximum(n @ basis[:, 2], 0.)
        rgb[y[hit], x[hit]] = srgb(color*(fill+.90*key)[:, None])


def material(maps, key, x, z):
    color, normal, rough, period = maps[key]
    # +V is image down (+Z), i.e. tangent +Y is -Z in world.
    ix, iz = np.floor(x*256/period+128).astype(int)%256, np.floor(z*256/period+128).astype(int)%256
    n = normal[iz, ix]
    key_light = np.maximum(0., n @ np.array([SUN[0], -SUN[2], SUN[1]]))
    return color[iz, ix]*(.29+1.12*key_light[:, None]) + ((1-rough[iz, ix])**3*.044)[:, None]


def ground(study, variant, x, z, maps):
    def tex(k):
        return material(maps, k, x, z)
    def mix(a, b, t):
        return a + (b-a)*np.clip(t[:, None], 0, 1)
    wiggle = .073*np.sin(z*4.4) + .039*np.cos(x*9+z*5.1)
    if study == "orchard":
        d = np.abs(x) + wiggle
        dirt = mix(tex("cart_path"), tex("orchard_loam"), (d-.96)*3.6)
        return mix(dirt, tex("straw_verge"), (d-1.88+.21*np.cos(z*3+x*4))*2.7)
    if study == "bank":
        d = x + wiggle
        bank = mix(tex("bar_gravel"), tex("canal_mud"), (d+.9)*1.6)
        bank = mix(bank, tex("orchard_loam"), (d-.2)*2.3)
        # Water color is a reference strip; no water mesh or simulated flow.
        ribbon = np.abs(x+.02+.025*np.sin(z*2.6))
        water = np.array([.088, .205, .175])*(.95+.06*np.sin(26*z+np.cos(x*12)))[:, None]
        return mix(water, bank, (ribbon-.345)*19.)
    lane = tex("canal_mud" if variant == "wet" else "cart_path")
    return mix(lane, tex("split_stone"), (np.abs(x-.22)-.48+wiggle*.42)*9.)


@dataclass
class Study:
    key: str
    name: str
    choices: dict
    pad: tuple
    staff: tuple


STUDIES = [
    Study("orchard", "Orchard lane",
          dict(training_apricot="Trained", apricot_blossom="Blossom", apricot_fruit="Fruit",
               apricot_autumn="Autumn", apricot_dormant="Dormant"), (7.18, 3.02), (.06, 1.83)),
    Study("bank", "Irrigation edge", dict(channel="Summer"), (5.18, 2.64), (4.1, .31)),
    Study("yard", "Working courtyard", dict(dry="Dry", wet="Wet"), (1.94, 1.34), (1.57, -.88)),
]


def setup(key, choice):
    if key == "orchard":
        # Baseline control is intentionally constant; only the right-hand model changes.
        return [("apricot", -4.0, 0, -.24), (choice, 4.0, 0, -.24),
                ("crate", 1.62, 0, 1.46), ("prunings", -3.85, 0, 1.78)]
    if key == "bank":
        return [("willow", -3.0, 0, -.35), ("turnout", 0, 0, -.93),
                ("verge_alluvium", -1.72, 0, 1.5), ("shoal", -1.05, 0, .98),
                ("reedbed", -.94, 0, .14), ("sedge_patch", .91, 0, 1.58),
                ("maize_archleaf", 1.81, 0, -.93), ("maize_archleaf", 2.54, 0, -.39)]
    return [("standpipe", .96, 0, -.93), ("watering", .97, 0, .1),
            ("coil", 1.28, 0, .75), ("jar_redslip", -.65, 0, -.72),
            ("low_table", -1.23, 0, .07), ("teapot", -1.34, .266, -.065),
            ("piyola", -1.355, .266, .185), ("non", -1.06, .266, .08),
            ("kurpacha", -1.24, 0, .97)]


def scene(study, variant, tier, angle, models, maps):
    w, h = W*2, H*2
    basis = camera(*CAMS[angle])
    dx, dz = study.pad
    pad = np.array([[-dx, 0, -dz], [dx, 0, -dz], [dx, 0, dz], [-dx, 0, dz]])
    depth = dz*.085
    floor = pad-[0, depth, 0]
    # Fit the same measured union of all candidate tiers, states and scale staff.
    crew = [models[k, t].points+[x, y, z] for state in study.choices
            for k, x, y, z in setup(study.key, state) for t in TIERS]
    sx, sz = study.staff
    staff = np.array([[sx, 0, sz], [sx, 1.7, sz]])
    box = np.concatenate([floor, pad, staff] + crew) @ basis
    scale = min((w-116)/np.ptp(box[:, 0]), (h-97)/np.ptp(box[:, 1]))
    origin = np.array([w/2, h/2-8, 0]) - .5*(box.min(0)+box.max(0))*scale
    origin[2] = 0

    def xy(p):
        return np.rint(p @ basis[:, :2]*scale + origin[:2]).astype(int)

    backdrop = Image.new("RGB", (w, h), BACK)
    side = ImageDraw.Draw(backdrop)
    for i in range(4):
        j = (i+1)%4
        side.polygon(xy(np.array([pad[i], pad[j], floor[j], floor[i]])).ravel().tolist(),
                     fill=("#AB8B69", "#AA8257", "#885F42", "#B1916E")[i])
    rgb = np.array(backdrop)
    z = np.full((h, w), -np.inf)
    shadow = Image.new("L", (w, h))
    brush = ImageDraw.Draw(shadow)
    objects = []
    for name, a, b, c in setup(study.key, variant):
        m = models[name, tier]
        q = m.points + [a, b, c]
        objects.append((m, q))
        cast = q-q[:, 1:2]*SUN/SUN[1]
        for poly in xy(cast)[m.faces].reshape(-1, 6).tolist():
            brush.polygon(poly, fill=180)

    # Direct rasterized floor, source UV scale is not normalized to the whole plinth.
    inv = np.linalg.inv(basis[[0, 2], :2])
    shade = np.asarray(shadow.filter(ImageFilter.GaussianBlur(2.8)), dtype=np.float32)/255
    start, end = xy(pad)[:, 1].min(), xy(pad)[:, 1].max()
    for lo in range(start, end, 90):
        yy, xx = np.mgrid[lo:min(lo+90, end), :w]
        u, v = xx+.5-origin[0], yy+.5-origin[1]
        tx, tz = u*inv[0, 0]+v*inv[1, 0], u*inv[0, 1]+v*inv[1, 1]
        on = (np.abs(tx) < dx*scale) & (np.abs(tz) < dz*scale)
        x, y = xx[on], yy[on]
        X, Z = tx[on]/scale, tz[on]/scale
        lin = ground(study.key, variant, X, Z, maps)
        lin *= (1.-.63*shade[y, x])[:, None]
        rgb[y, x] = srgb(lin)
        z[y, x] = tx[on]*basis[0, 2]+tz[on]*basis[2, 2]
    for m, q in objects:
        mesh(rgb, z, m, q, basis, scale, origin)
    im = Image.fromarray(rgb)
    # Diagram annotation. Not geometry or a substitute for collision tests.
    draw = ImageDraw.Draw(im)
    p, q = xy(staff)
    draw.line([tuple(p), tuple(q)], fill="#FFFAEB", width=9)
    for k in range(17):
        a = p+(q-p)*k/17
        b = p+(q-p)*(k+1)/17
        draw.line([tuple(a), tuple(b)], width=6, fill=("#E07646", "#572C1B")[k%2])
    for a in (p,q):
        draw.line([(a[0]-12, a[1]), (a[0]+12, a[1])], fill="#582B19", width=4)
    return im.resize((W,H), Image.Resampling.LANCZOS), round(scale/2, 4)


def catalog(models, keys):
    """Two side-by-side object views per strip; staged in a single contact sheet."""
    width, height = 216, 166
    sheet = Image.new("RGB", (width*2*4, height*((len(keys)+3)//4)), BACK)
    basis = camera(24, 21)
    for i, k in enumerate(keys):
        pair = [models[k, t] for t in TIERS]
        xyz = np.concatenate([m.points for m in pair]) @ basis
        scale = min((2*width-32)/np.ptp(xyz[:, 0]), (2*height-29)/np.ptp(xyz[:, 1]))
        origin = np.array([width, height, 0])-.5*(xyz.max(0)+xyz.min(0))*scale
        for n, m in enumerate(pair):
            rgb = np.full((2*height, 2*width, 3), BACK, np.uint8)
            z = np.full(rgb.shape[:2], -np.inf)
            mesh(rgb, z, m, m.points, basis, scale, origin)
            image = Image.fromarray(rgb).resize((width, height), Image.Resampling.LANCZOS)
            sheet.paste(image, ((2*(i%4)+n)*width, (i//4)*height))
    return sheet
