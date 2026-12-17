"""Original, offline OROM market geometry. Coordinates are metres, Godot Y up.
No network required. Uses NumPy/Pillow and the locally installed DejaVu Sans Bold.
"""
from pathlib import Path
import struct, io, json, random, hashlib
from math import sqrt, sin, cos, pi, tau
from functools import lru_cache
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import argparse
W = 2048
white = (1953, 1984, 2000, 2020)
wood = (1033, 8, 2039, 248)
roof = (1033, 263, 2039, 504)
sign = (1033, 519, 2039, 746)
floor = (8, 8, 1016, 760)
band = (8, 776, 1016, 873)
tile = (8, 888, 1016, 1015)

def nametag(i):
    u = 1024 + i % 4 * 256
    v = 760 + i // 4 * 97
    return (u + 6, v + 6, u + 250, v + 91)

def carpet(i):
    u = i % 4 * 256
    v = 1024 + i // 4 * 512
    return (u + 6, v + 6, u + 250, v + 506)

def canvas(i):
    u = 1024
    v = 1152 + i % 4 * 96
    return (u + 6, v + 6, u + 1018, v + 90)

def patch(i):
    u = 1024 + i % 4 * 256
    v = 1536 + i // 4 * 256
    return (u + 8, v + 8, u + 248, v + 248)

def blend(a, b, t):
    return tuple((x + (y - x) * t for x, y in zip(a, b)))

def sub(a, b):
    return tuple((x - y for x, y in zip(a, b)))

def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])

def unit(a):
    l = sqrt(sum((x * x for x in a)))
    return tuple((x / l for x in a))

def dot(a, b):
    return sum((x * y for x, y in zip(a, b)))

def tint(c, k):
    a = bytes.fromhex(c) if isinstance(c, str) else c
    return tuple((min(255, round(i * k)) for i in a))

@lru_cache(None)
def linear(c):
    a = bytes.fromhex(c) if isinstance(c, str) else c
    return tuple((round(255 * (((i / 255 + 0.055) / 1.055) ** 2.4 if i >= 11 else i / 3294.6)) for i in a)) + (255,)

def rec(r):
    a, b, c, d = r
    return [(a, d), (c, d), (c, b), (a, b)]

def uvselect(r, u0=0, v0=0, u1=1, v1=1):
    x, y, x1, y1 = r
    return (x + (x1 - x) * u0, y + (y1 - y) * v0, x + (x1 - x) * u1, y + (y1 - y) * v1)

class Mesh:
    """One static draw surface with indexed sRGB-derived tints, UVs and normals."""

    def __init__(self, far):
        self.v = []
        self.i = []
        self.lut = {}
        self.far = far

    def vert(self, xyz, n, uv, c):
        key = xyz + n + uv + linear(c)
        if key not in self.lut:
            self.lut[key] = len(self.v)
            self.v.append(key)
        return self.lut[key]

    def face(self, p, c='ffffff', tex=white, dir=None, uv=None, ao=None, norm=None):
        if uv is None:
            uv = rec(tex)[:len(p)]
        n = unit(cross(sub(p[1], p[0]), sub(p[2], p[0])))
        rev = dir and dot(n, dir) < 0
        if rev:
            n = tuple((-i for i in n))
        f = [self.vert(x, norm[i] if norm is not None else n, tuple(uv[i]), tint(c,
            ao[i]) if ao else c) for i, x in enumerate(p)]
        if rev:
            f.reverse()
        for i in range(1, len(f) - 1):
            self.i.extend((f[0], f[i], f[i + 1]))

    def box(self, x, y, z, w, h, d, c, tex=white, which='FBLRUD', ao=None):
        l = x - w / 2
        r = x + w / 2
        b = y - h / 2
        t = y + h / 2
        o = z + d / 2
        k = z - d / 2
        if 'F' in which:
            self.face([(l, b, o), (r, b, o), (r, t, o), (l, t, o)], c, tex, ao=ao)
        if 'B' in which:
            self.face([(r, b, k), (l, b, k), (l, t, k), (r, t, k)], c, tex, ao=ao)
        if 'R' in which:
            self.face([(r, b, o), (r, b, k), (r, t, k), (r, t, o)], c, tex, ao=ao)
        if 'L' in which:
            self.face([(l, b, k), (l, b, o), (l, t, o), (l, t, k)], c, tex, ao=ao)
        if 'U' in which:
            self.face([(l, t, o), (r, t, o), (r, t, k), (l, t, k)], c, tex)
        if 'D' in which:
            self.face([(l, b, k), (r, b, k), (r, b, o), (l, b, o)], c, tex)

    def beam(self, a, b, w, c, h=None, tex=wood):
        if h is None:
            h = w
        d = unit(sub(b, a))
        n = unit(cross(d, (0, 1, 0) if abs(d[1]) < 0.995 else (1, 0, 0)))
        up = cross(n, d)

        def pt(q, i, j):
            return tuple((t + 0.5 * (i * w * x + j * h * y) for t, x, y in zip(q, n, up)))
        axes = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        for i, ax in enumerate(axes):
            bx = axes[(i + 1) % 4]
            p = [pt(a, *ax), pt(b, *ax), pt(b, *bx), pt(a, *bx)]
            self.face(p, c, tex, sub(blend(p[0], p[3], 0.5), a))

    def panel(self, x, y, z, w, h, s, tex, c='ffffff', ao=None):
        self.face([(x - s * w / 2, y - h / 2, z), (x + s * w / 2, y - h / 2, z), (x + s * w / 2, y + h / 2,
            z), (x - s * w / 2, y + h / 2, z)], c, tex, ao=ao)

    def flat(self, x, y, z, w, d, c='ffffff', tex=white):
        self.face([(x - w / 2, y, z + d / 2), (x + w / 2, y, z + d / 2), (x + w / 2, y, z - d / 2),
            (x - w / 2, y, z - d / 2)], c, tex)

    def spin(self, x, y, z, steps, n, c, aspect=1, ang=0, smooth=False, top=False):
        # radial profile: (radius, y, brightness). Indexed rings share normals.

        def pt(r, h, i):
            a = i * tau / n + ang
            return (x + r * cos(a), y + h, z + aspect * r * sin(a))

        def nm(i, d):
            a = i * tau / n + ang
            return unit((cos(a), d, sin(a) / aspect))
        rings = []
        for j, (r, h, l) in enumerate(steps):
            a = steps[max(0, j - 1)]
            b = steps[min(len(steps) - 1, j + 1)]
            slope = (a[0] - b[0]) / max(1e-05, b[1] - a[1])
            rings.append([(pt(r, h, i), nm(i, slope), l) for i in range(n)])
        for j in range(len(steps) - 1):
            for i in range(n):
                k = (i + 1) % n
                p = [rings[j][k], rings[j][i], rings[j + 1][i], rings[j + 1][k]]
                u = [(1970, 2000)] * 4
                self.face([q[0] for q in p], c, uv=u, ao=[q[2] for q in p], norm=[q[1] for q in p] if smooth else None)
        if top:
            v = [k[0] for k in rings[-1]][::-1]
            for i in range(1, n - 1):
                self.face([v[0], v[i], v[i + 1]], c, uv=[(1970, 2000)] * 3)

    def write(self, jpg, tag, out):
        a = np.array(self.v)
        v = a[:, :3].astype('<f4')
        n = a[:, 3:6].astype('<f4')
        uv = np.rint(a[:, 6:8] * 65535 / W).astype('<u2')
        c = a[:, 8:].astype('u1')
        ix = np.array(self.i, dtype='<u2' if len(self.v) < 65535 else '<u4').reshape((-1, 1))
        assert abs(np.linalg.norm(n, axis=1) - 1).max() < 0.0001
        tris = v[ix.ravel()].reshape((-1, 3, 3))
        areas = np.linalg.norm(np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]), axis=1)
        assert areas.min() > 1e-10, (areas.min(), tris[areas.argmin()])
        views = []
        acc = []
        buf = bytearray()

        def view(b, target=0):
            buf.extend(b'\x00' * (-len(buf) % 4))
            d = dict(buffer=0, byteOffset=len(buf), byteLength=len(b))
            buf.extend(b)
            if target:
                d['target'] = target
            views.append(d)
            return len(views) - 1

        def add(A, typ, k, ind=False, norm=False, pos=False):
            a = dict(bufferView=view(A.tobytes(), 34963 if ind else 34962), componentType=typ, count=len(A), type=k)
            if norm:
                a['normalized'] = True
            if pos:
                a.update(min=A.min(axis=0).tolist(), max=A.max(axis=0).tolist())
            acc.append(a)
            return len(acc) - 1
        prim = dict(attributes=dict(POSITION=add(v, 5126, 'VEC3', pos=True), NORMAL=add(n, 5126, 'VEC3'),
            TEXCOORD_0=add(uv, 5123, 'VEC2', norm=True), COLOR_0=add(c, 5121, 'VEC4', norm=True)),
            indices=add(ix, 5123 if ix.itemsize == 2 else 5125, 'SCALAR', True), material=0)
        im = view(jpg)
        j = dict(asset=dict(version='2.0', generator='OROM / Chashmasor artisan market 1'), scene=0,
            scenes=[dict(nodes=[0])], nodes=[dict(mesh=0, name='Chashmasor_' + tag)],
            meshes=[dict(primitives=[prim])], bufferViews=views, accessors=acc,
            buffers=[dict(byteLength=len(buf))], images=[dict(name='OROM_Bazaar_' + tag,
            mimeType='image/jpeg', bufferView=im)], textures=[dict(source=0)],
            materials=[dict(name='Chashmasor market | painted ash and clay',
            pbrMetallicRoughness=dict(baseColorTexture=dict(index=0), metallicFactor=0.0, roughnessFactor=0.78))])
        js = json.dumps(j, separators=(',', ':'), ensure_ascii=False).encode()
        js += b' ' * (-len(js) % 4)
        buf.extend(b'\x00' * (-len(buf) % 4))
        raw = struct.pack('<4sIII4s', b'glTF', 2, 28 + len(js) + len(buf), len(js),
            b'JSON') + js + struct.pack('<I4s', len(buf), b'BIN\x00') + buf
        path = out / f'bazaar_{tag}.glb'
        path.write_bytes(raw)
        return dict(level=tag, triangles=len(ix) // 3, vertices=len(v), texture_bytes=len(jpg),
            bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest(), min_xyz=v.min(axis=0).tolist(),
            max_xyz=v.max(axis=0).tolist())
names = ['МЕВА', 'САБЗАВОТ', 'НОНИ ГАРМ', 'ХУШКМЕВА', 'АСАЛ', 'ҲУНАРҲО', 'МАТОЪ', 'ШИРИНИҲО']
alt = ['АНОР', 'КАБУДӢ', 'КУЛЧА', 'ЧОРМАҒЗ', 'МУРАББО', 'САФОЛ', 'АТЛАС', 'ҲАЛВО']
names = [v for k in zip(names, alt) for v in k]
pals = ['993d29', '286650', '995827', '793348', 'af6426', '214d66', '783a38', '43756d']

def price(i):
    u = 1792 + i % 2 * 124
    v = 1792 + i // 2 * 40
    return (u + 4, v + 2, u + 120, v + 38)

def atlas(font_path):
    """Bake a single source sheet for the market, including original Tajik lettering."""
    rng = random.Random(7201)
    rg = np.random.default_rng(462)
    im = Image.new('RGB', (W, W), '#906644')
    d = ImageDraw.Draw(im)

    def rect(r, col):
        d.rectangle(r, fill='#' + col if type(col) == str else col)

    def line(p, col, w=1):
        d.line(p, fill='#' + col if type(col) == str else col, width=w, joint='curve')

    def sym(x, y, a, b, c):
        d.polygon([(x - a, y), (x, y - b), (x + a, y), (x, y + b)], fill='#' + c)

    def font(s, box, col):
        x, y, x1, y1 = map(round, box)
        f = ImageFont.truetype(str(font_path), 124)
        temp = Image.new('L', (1600, 200))
        pen = ImageDraw.Draw(temp)
        pen.text((0, 0), s, font=f, fill=255)
        m = temp.crop(temp.getbbox()).resize((x1 - x, y1 - y), Image.Resampling.LANCZOS)
        im.paste('#2e2824', (x + 1, y + 3, x1 + 1, y1 + 3), m)
        im.paste('#' + col, (x, y, x1, y1), m)

    def noise(w, h, n, m):
        return np.asarray(Image.fromarray(rg.normal(size=(m, n)).astype('f')).resize((w, h), Image.Resampling.BICUBIC))
    # 22×16m flush staggered pavers with contact darkening beneath the stalls.
    rect((0, 0, 1023, 767), '827363')
    for i in range(54):
        y = i * 15
        for j in range(-1, 37):
            x = j * 30 + i % 2 * 15
            co = tint(rng.choice(['bba788', 'c0ae92', 'c9b699', 'c3ac8e', 'b7ab99', 'b9aa93']), rng.uniform(0.925, 1.07))
            rect((x, y, x + 28, y + 13), co)
            line([(x, y + 13), (x, y), (x + 28, y)], tint(co, 1.12), 1)
            line([(x + 1, y + 13), (x + 28, y + 13), (x + 28, y + 1)], tint(co, 0.91))
    for x in (63, 414, 610, 961):
        for y in range(0, 768, 24):
            rect((x - 6, y, x + 6, y + 22), '876552')
            rect((x - 3, y, x + 3, y + 21), 'cda979')
    for y in (59, 293, 475, 709):
        for x in range(0, 1024, 24):
            rect((x, y - 6, x + 22, y + 6), '876552')
            rect((x, y - 3, x + 21, y + 3), 'cda979')
    for r, c in [(73, '8c654f'), (68, 'e5c797'), (64, '6e817b'), (60, '9b6753'), (55, 'e3c6a1')]:
        d.ellipse((512 - r, 384 - r, 512 + r, 384 + r), fill='#' + c)
    for j in range(12):
        a = j * tau / 12

        def star(r, s=0):
            return (512 + r * cos(a + s), 384 + r * sin(a + s))
        d.polygon([star(53), star(28, 0.26), star(13), star(28, -0.26)], fill='#94715c' if j % 2 else '#577973')
        d.polygon([star(45), star(28, 0.15), star(23), star(28, -0.15)], fill='#d1b487')
    for r, c in [(19, '57716a'), (15, 'ddbd91'), (11, 'a1634c')]:
        d.ellipse((512 - r, 384 - r, 512 + r, 384 + r), fill='#' + c)
    y, x = np.mgrid[:768, :1024]
    X = abs((x - 512) * 22 / 1008)
    Z = abs((y - 384) * 16 / 752)
    A = np.asarray(im.crop((0, 0, 1024, 768)), dtype='f')

    def G(a, b):
        return np.exp(-0.5 * (a / b) ** 2)
    fac = 1 + 0.065 * noise(1024, 768, 65, 45) + 0.038 * noise(1024, 768, 11, 8) + 0.045 * noise(1024, 768, 1024, 768)
    fac -= 0.41 * G(np.maximum(0, abs(X - 6) - 3.54), 0.28) * G(np.maximum(0, abs(Z - 4) - 1.81), 0.31)
    fac -= 0.14 * G(np.maximum(0, abs(X - 6) - 3.62), 0.72) * G(np.maximum(0, abs(Z - 4) - 1.94), 0.73)
    for x0 in [2.4, 6, 9.6]:
        fac -= 0.19 * G(X - x0, 0.28) * G(abs(Z - 4) - 1.91, 0.26)
    im.paste(Image.fromarray(np.clip(A * fac[:, :, None], 0, 255).astype('u1')), (0, 0))
    # Ash joinery, folded clay roofing, tilework, applique fascias.
    v = np.arange(256)[:, None] + 4 * noise(1024, 256, 5, 6) + 0.75 * noise(1024, 256, 17, 61)
    grain = 222 + 12 * noise(1024, 256, 7, 138) + 9 * np.sin(v * 1.5) + 8 * noise(1024, 256, 38,
        200) + 4 * noise(1024, 256, 978, 256)
    im.paste(Image.fromarray(np.clip(grain, 0, 255).astype('u1')).convert('RGB'), (1024, 0))
    yr, xr = np.mgrid[:256, :1024]
    u = xr % 22 / 22
    v = yr % 31 / 31
    l = 219 + 14 * np.cos(6.283 * u) + 11 * noise(1024, 256, 45, 9) + 6 * noise(1024, 256, 320,
        73) + 4 * noise(1024, 256, 1024, 256)
    l -= 49 * G(v - 0.95, 0.055) + 38 * G(u - 0.92, 0.08)
    l += 17 * G(v - 0.81, 0.055) + 15 * G(u - 0.13, 0.09)
    im.paste(Image.fromarray(np.clip(l, 0, 255).astype('u1')).convert('RGB'), (1024, 256))
    rect((1024, 512, 2047, 753), '114f54')
    for q, c, w in [(1, '663e2b', 8), (9, 'efb563', 4), (17, '328f87', 6), (25, '9dcbac', 2)]:
        d.rounded_rectangle((1027 + q, 512 + q, 2044 - q, 752 - q), radius=20, outline='#' + c, width=w)
    font('БОЗОРЧА', (1157, 560, 1916, 650), 'fff2c7')
    font('ЧАШМАСОР', (1346, 675, 1726, 706), 'ffc975')
    for x in (1100, 1972):
        for r, c in [(37, 'ecc589'), (29, '804330'), (20, 'd89e58'), (12, '9c3435')]:
            sym(x, 632, r, r * 1.72, c)
    for i, name in enumerate(names):
        l, b, r, t = nametag(i)
        c = pals[i // 2]
        rect((l - 5, b - 5, r + 5, t + 5), c)
        for y in (b + 4, t - 5):
            line([(l + 4, y), (r - 4, y)], 'f7d68c', 3)
        for x in (l + 16, r - 16):
            sym(x, (t + b) / 2, 8, 14, 'ffd288')
            sym(x, (t + b) / 2, 4, 7, c)
        w = min(185, len(name) * 27)
        font(name, ((l + r - w) / 2, b + 21, (l + r + w) / 2, t - 21), 'fff3d2')
    for rect0, nu, cs in [(band, 14, ['133e45', 'd9ac5e', '762f25', 'efdcad', '397a72']), (tile, 18,
        ['16374a', '2f9996', 'eedcac', '143955', 'dba350'])]:
        l, t, r, b = rect0
        y = (t + b) / 2
        w = (r - l) / nu
        h = (b - t) / 2
        rect((l - 6, t - 6, r + 6, b + 6), cs[0])
        for j in range(nu):
            x = l + (j + 0.5) * w
            for f, c in zip([0.98, 0.78, 0.6, 0.38, 0.21], cs[1:] + [cs[1]]):
                sym(x, y, w * 0.625 * f, h * 0.9 * f, c)
            for s in [-1, 1]:
                line([(x - w * 0.3, y + s * h * 0.72), (x, y + s * h * 0.9), (x + w * 0.3, y + s * h * 0.72)], cs[4], 3)
        for iy in (t + 2, b - 2):
            line([(l, iy), (r, iy)], cs[1], 3)
    for i, c in enumerate(pals[:4]):
        l, t, r, b = canvas(i)
        rect((l - 5, t - 5, r + 5, b + 5), c)
        for x in range(l - 5, r, 56):
            rect((x, t - 4, x + 19, b + 4), 'f9e0b7')
            rect((x + 22, t - 4, x + 24, b + 4), 'f9e0b7')
            rect((x + 52, t - 4, x + 53, b + 4), 'efc784')
        for y in (t + 4, b - 4):
            line([(l, y), (r, y)], 'f9d996', 2)
    for i, c in enumerate(pals):
        l, t, r, b = carpet(i)
        rect((l - 4, t - 4, r + 4, b + 4), c)
        pal = [['f6c684', '8c2b1e', '293c49', 'e9e1c5', '420e19'], ['ebaa52', '144e5c', 'b2d5a1', 'f8f0c8',
            '7b382d'], ['f2ca80', '702931', 'b3d9cf', 'efe2b9', '27475d']][i % 3]
        for k in range(6):
            a = 5 + k * 4
            d.rectangle((l + a, t + a, r - a, b - a), outline='#' + pal[k % 5], width=3)
        for side in (l + 18, r - 18):
            for iy in range(t + 25, b - 21, 27):
                sym(side, iy, 10, 13, pal[1])
                sym(side, iy, 6, 8, pal[0])
                sym(side, iy, 3, 4, pal[3])
        if i in (2, 3, 5):
            for j in range(11):
                x = l + 32 + j * 18
                for k in range(6):
                    y = t + 48 + k * 79 + 16 * sin(j * 1.4)
                    for q, co in enumerate(pal[:4]):
                        sym(x, y, 16 - q * 3, 40 - q * 9, co)
        else:
            for j in range(3):
                x = l + 122
                y = t + 105 + j * 145
                for q, co in enumerate(pal):
                    r0 = 78 - 14 * q
                    d.polygon([(x + (r0 if a % 2 == 0 else 0.58 * r0) * cos(a * pi / 8),
                        y + (r0 if a % 2 == 0 else 0.58 * r0) * sin(a * pi / 8)) for a in range(16)], fill='#' + co)
                for a in (-1, 1):
                    for k in (-1, 1):
                        sym(x + a * 68, y + k * 51, 12, 18, pal[3])
                        sym(x + a * 68, y + k * 51, 6, 12, pal[1])
    for i in range(7):
        l, t, r, b = patch(i)
        rect((l - 4, t - 4, r + 4, b + 4), '623b21')
        for j in range(8):
            for k in range(8):
                x = l + 15 + j * 30 + rng.uniform(-3, 3)
                y = t + 15 + k * 30 + rng.uniform(-3, 3)
                c = ['cd3026', 'dd9330', '90ac40', '915030', 'b99758', '528c3e', 'd4ad5a'][i]
                co = tint(c, rng.uniform(0.8, 1.17))
                for q in range(7):
                    rad = 16 - q * 1.8
                    d.ellipse((x - rad - q * 0.6, y - rad - q * 0.65, x + rad - q * 0.6,
                        y + rad - q * 0.65), fill=tint(co, 0.61 + 0.105 * q))
                if i in (0, 1, 2):
                    line([(x, y), (x + 1, y - 5)], '534024', 2)
        if i == 6:
            for j in [25, 52, 99]:
                d.ellipse((l + 120 - j, t + 120 - j, l + 120 + j, t + 120 + j), outline='#ffd27c', width=4)
    for i in range(8):
        l, t, r, b = price(i)
        rect((l - 3, t - 3, r + 3, b + 3), '163632')
        d.rectangle((l + 1, t + 1, r - 1, b - 1), outline='#e0ddbb', width=3)
        font(str([8, 12, 15, 5, 9, 14, 6, 10][i]), (l + 32, t + 5, r - 32, b - 5), 'f6eace')
    rect((1899, 1960, 2047, 2047), 'ffffff')
    data = np.array(im).astype('f')
    # Sun-faded fabrics; weathered wood. Sign spaces retain extra contrast.
    L = data[:, :, :1] * 0.25 + data[:, :, 1:2] * 0.65 + data[:, :, 2:3] * 0.1
    data[:, :, :] = data * 0.85 + L * 0.15
    data += rg.normal(0, 1.6, (W, W, 1))
    data[768:] += noise(2048, 1280, 99, 57)[:, :, None] * 3.6
    data[768:] += noise(2048, 1280, 39, 159)[:, :, None] * 3.2
    weave = np.arange(1280)[:, None] % 3
    data[768:] += (weave - 1)[:, :, None] * 2.8
    data[:256, 1024:] += noise(1024, 256, 14, 61)[:, :, None] * 12.0
    data[256:512, 1024:] += noise(1024, 256, 45, 9)[:, :, None] * 12.0
    data[:256, 1024:] *= 0.938
    data[256:512, 1024:] *= 0.875
    data[1152:1536, 1024:] *= 0.911
    data[1960:, 1900:] = 255
    return Image.fromarray(np.clip(data, 0, 255).astype('u1'))

def generate(far):
    """Build both LODs from the same circulation layout and roof outlines."""
    m = Mesh(far)
    rng = random.Random(2325)
    box = m.box
    face = m.face
    panel = m.panel
    spin = m.spin
    flat = m.flat
    beam = m.beam
    timber = '9e613a'
    dark = '663d26'
    gold = 'c29259'
    teal = '35645f'
    ivory = 'f2d5ac'
    wtex = lambda: uvselect(wood, rng.uniform(0.02, 0.23), rng.uniform(0.02, 0.32), rng.uniform(0.82,
        0.99), rng.uniform(0.72, 0.98))
    flat(0, 0.021, 0, 22, 16, 'ffffff', floor)
    # The perimeter is flush with the surrounding ground.
    box(0, -0.014, 0, 22, 0.07, 16, '9d876c', white, 'FBLR')
    for s in [-1, 1]:
        for t in [-1, 1]:
            X = s * 6
            Z = t * 4
            # Hipped roof and folded ridges
            for a in [-1, 1]:
                roofcol = 'b37052' if s * t > 0 else 'a46449'
                r = roof
                face([(X - 4.23, 3.08, Z + a * 2.45), (X + 4.23, 3.08, Z + a * 2.45), (X + 1.78, 4.09, Z),
                    (X - 1.78, 4.09, Z)], roofcol, r, (0, 1, 0), [(1033, 504), (2039, 504), (1748, 263), (1324, 263)])
                face([(X + a * 4.23, 3.08, Z - 2.45), (X + a * 4.23, 3.08, Z + 2.45), (X + a * 1.78, 4.09,
                    Z)], roofcol, r, (0, 1, 0), [(1243, 504), (1829, 504), (1536, 263)])
                if not far:
                    for e in [-1, 1]:
                        beam((X + a * 4.23, 3.096, Z + e * 2.45), (X + a * 1.78, 4.112, Z), 0.074, 'be704b', 0.071, wood)
                    panel(X, 2.991, Z + a * 2.456, 8.43, 0.122, a, band)
                    face([(X + a * 4.236, 2.93, Z + a * 2.45), (X + a * 4.236, 2.93, Z - a * 2.45),
                        (X + a * 4.236, 3.054, Z - a * 2.45), (X + a * 4.236, 3.054, Z + a * 2.45)], 'ffffff',
                        band, (a, 0, 0))
            box(X, 3.0, Z, 8.46, 0.16, 4.9, dark, wood, 'FBLRD')
            if not far:
                box(X, 4.108, Z, 3.62, 0.09, 0.132, 'ad5b3a', wood, 'FBLRU')
                for x in np.linspace(X - 4, X + 4, 12):
                    box(x, 2.895, Z, 0.113, 0.093, 4.83, timber, wtex(), 'FBLRD')
                for z in [Z - 1.87, Z + 1.87]:
                    box(X, 2.82, z, 7.92, 0.25, 0.23, dark, wood, 'FBLRD')
                    box(X, 2.707, z, 7.92, 0.048, 0.24, gold, wood, 'FBLR')
            box(X, 1.316, Z, 7.16, 2.59, 0.32, '774829', wood, 'FBLR', ao=(0.62, 0.62, 0.88, 0.88))
            for a in [-1, 1]:
                # Clear service strips behind the two counter rows at each stall.
                shop = (0 if t == 1 else 4) + (0 if s == -1 else 1) + (0 if t == a else 2)
                col = pals[shop]
                z = Z + a * 1.515
                for k in range(3):
                    x = (2.4 + k * 3.6) * s
                    wide = 0.255 if k == 0 else 0.183
                    box(x, 1.46, Z + a * 1.87, wide, 2.9, wide, timber, wood, 'FBLR', ao=(0.59, 0.59, 0.86, 0.86))
                    if not far:
                        for h, b, d0, c in [(0.136, 0.23, 0.062, 'b3a086'), (0.296, 0.088, 0.04, 'e6c398'),
                            (0.395, 0.102, 0.017, teal), (2.31, 0.074, 0.022, teal), (2.397, 0.07, 0.035,
                            gold), (2.6, 0.31, 0.067, dark), (2.767, 0.044, 0.09, gold)]:
                            box(x, h, Z + a * 1.87, wide + 2 * d0, b, wide + 2 * d0, c, wtex(), 'FBLRU')
                        for e in [-1, 1]:
                            if k + e not in [-1, 3]:
                                beam((x, 2.247, Z + a * 1.87), (x + e * s * 0.692, 2.755, Z + a * 1.87), 0.128, timber)
                box(X, 0.452, z, 7.2, 0.862, 0.825, '835332', wood, 'FBLR', ao=(0.55, 0.55, 0.91, 0.91))
                box(X, 0.893, z, 7.21, 0.071, 0.863, 'c58c56', wood, 'FBLRU')
                # Textured backing and counterstalls, varied woven screens and fronts.
                for j in range(2):
                    x = X + (-1 if j == 0 else 1) * 1.8
                    if not far:
                        panel(x, 1.69, Z + a * 0.163, 3.45, 1.69, a, carpet((shop + 2 * j) % 8), 'e5c7a4',
                            ao=(0.68, 0.68, 0.82, 0.82))
                        panel(x, 0.47, z + a * 0.416, 3.33, 0.642, a, band,
                            'e2c9ae' if (shop + j) % 3 else 'a7bbab', ao=(0.6, 0.6, 0.89, 0.89))
                        for h in [0.163, 0.797]:
                            box(x, h, z + a * 0.421, 3.36, 0.056, 0.044, timber, wtex(), 'FBLRU')
                        for q in [-1, 1]:
                            box(x + q * 1.67, 0.48, z + a * 0.421, 0.08, 0.71, 0.045, timber, wtex(), 'FBLR')
                    else:
                        panel(x, 0.47, z + a * 0.416, 3.33, 0.642, a, band, 'd5ba98')
                        panel(x, 1.715, Z + a * 0.163, 3.45, 1.65, a, carpet((shop + 2 * j) % 8), 'b78d70')
                        box(x, 1.025, z, 3.19, 0.197, 0.69, ['ce9860', '9a9159', 'd7af65', 'a57347',
                            'b07442', '6e9690', '90729b', 'ce995a'][shop], wood, 'FBLRU')
                        for h in [1.29, 1.89]:
                            panel(x, h, Z + a * 0.191, 3.14, 0.233, a, uvselect(patch([0, 2, 4, 3, 1, 5, 6,
                                4][shop]), 0, 0.2, 1, 0.586), '927c63')
                # Scalloped shade and striped sewn seams.
                n = 48 if not far else 2
                ctex = canvas(shop % 4)
                l, b, r, h = ctex
                for k in range(n):
                    u = k / n
                    v = (k + 1) / n

                    def point(f, j):
                        x = X + (f - 0.5) * 7.14
                        fold = 0.025 * cos(f * 16 * pi) - 0.045 * abs(sin(f * 2 * pi)) if not far else 0
                        if j == 0:
                            return (x, 2.84, Z + a * 1.2)
                        if j == 1:
                            return (x, 2.47 + fold, Z + a * 2.78)
                        return (x, 2.314 + 0.051 * cos(f * 16 * pi) + fold * 0.38, Z + a * 2.799)
                    tex = uvselect(ctex, u, 0, v, 1)
                    face([point(u, 1), point(v, 1), point(v, 0), point(u, 0)],
                        'eae5d7' if shop % 2 == 0 else 'f7f4df', tex, (0, 1, 0), ao=(0.94, 0.94, 0.72, 0.72))
                    if not far:
                        face([point(u, 1), point(v, 1), point(v, 0), point(u, 0)], 'ddc5b0', tex, (0, -1, 0))
                    face([point(u, 2), point(v, 2), point(v, 1), point(u, 1)], 'e7e0d3', tex, (0, 0, a))
                for j in range(2):
                    x = X + 1.8 * (-1 if j == 0 else 1)
                    # A hanging enamel board above each stand. No copied labels or billboards.
                    panel(x, 2.118, Z + a * 2.204, 1.794, 0.318, a, nametag(shop * 2 + j), 'fffce9')
                    if not far:
                        box(x, 2.118, Z + a * 2.162, 1.842, 0.365, 0.076, dark, wood, 'FBLRUD')
                        for q in [-1, 1]:
                            box(x + q * 0.738, 2.52, Z + a * 2.162, 0.03, 0.451, 0.029, '7a562d', white, 'FBLR')
                if not far:
                    merchandise(m, rng, X, Z, a, shop)
    # Segmented lamp strings over the lateral passage, no runtime lights.
    if not far:
        for x in (-6.0, -2.4, 2.4, 6.0):

            def cab(u):
                return (x, 2.912 - 0.229 * sin(u * pi), 4.26 * (u - 0.5))
            for i in range(8):
                beam(cab(i / 8), cab((i + 1) / 8), 0.017, '483631', 0.017, white)
            for i in [2, 4, 6]:
                x1, y1, z1 = cab(i / 8)
                spin(x1, y1, z1, [(0.033, -0.247, 0.71), (0.104, -0.155, 1.07), (0.074, -0.066, 0.89)], 6,
                    'eec484', top=True)
                spin(x1, y1, z1, [(0.106, -0.086, 0.75), (0.051, -0.045, 1), (0.023, 0.01, 0.74)], 6, '66462c', top=True)
        for t in (-1, 1):
            for s in (-1, 1):
                for k in range(5):
                    x = s * (2.9 + k * 1.54)
                    beam((x, 2.843, t * 5.83), (x, 2.418, t * 6.75), 0.033, '614030')
                    beam((x, 2.843, t * 2.17), (x, 2.418, t * 1.25), 0.033, '614030')
    gate(m, far, rng)
    return m

def gate(m, far, rng):
    box = m.box
    face = m.face
    panel = m.panel
    spin = m.spin
    flat = m.flat
    beam = m.beam
    timber = '9e613a'
    dark = '663d26'
    gold = 'c29259'
    teal = '35645f'
    ivory = 'f2d5ac'
    # Raised, carved gateway; repeated lantern drum with a blue glazed, faceted roof.
    for t in [-1, 1]:
        for s in [-1, 1]:
            h = 4.42 if t == 1 else 3.22
            for a in [2.13, 5.87]:
                box(2.4 * s, h / 2 + 0.01, t * a, 0.324, h, 0.324, '744128', wood, 'FBLR')
                if not far:
                    for y, b, w, c in [(0.19, 0.33, 0.399, 'afa28d'), (0.39, 0.09, 0.36, gold), (0.55,
                        0.19, 0.35, teal), (2.315, 0.19, 0.369, gold), (2.448, 0.064, 0.4, dark), (h - 0.36,
                        0.31, 0.44, teal), (h - 0.138, 0.141, 0.554, gold)]:
                        box(2.4 * s, y, t * a, w, b, w, c, wood, 'FBLRU')
                    beam((2.4 * s, h - 1.04, t * a), (1.55 * s, h - 0.156, t * a), 0.161, timber)
                    beam((2.4 * s, h - 1.04, t * a), (2.4 * s, h - 0.156,
                        t * (a + (0.89 if a < 3 else -0.89))), 0.161, timber)
    box(0, 3.109, -4.05, 5.0, 0.206, 5.12, dark, wood, 'FBLRD')
    for s in [-1, 1]:
        face([(-2.54, 3.213, -4.05 + 2.58 * s), (2.54, 3.213, -4.05 + 2.58 * s), (0, 3.99, -4.05)],
            '367e80', roof, (0, 1, 0), [(1033, 504), (2039, 504), (1536, 263)])
        face([(2.54 * s, 3.213, -1.47), (2.54 * s, 3.213, -6.63), (0, 3.99, -4.05)], '377677', roof, (0, 1,
            0), [(1033, 504), (2039, 504), (1536, 263)])
    panel(0, 3.04, -6.63, 4.93, 0.872, -1, sign)
    box(0, 3.04, -6.535, 5.01, 0.95, 0.18, '643c29', wood, 'FBLRUD')
    box(0, 4.515, 4.18, 5.05, 0.204, 5.38, '73442a', wood, 'FBLRD')
    box(0, 4.641, 4.18, 5.16, 0.1, 5.48, 'ce9959', wood, 'FBLRU')
    for s in [-1, 1]:
        panel(0, 4.515, 4.18 + s * 2.699, 5.04, 0.19, s, tile)
        for z in [2.13, 5.87]:
            box(0, 4.273, z, 4.92, 0.22, 0.23, '764123', wood, 'FBLRD')
    box(0, 3.963, 6.332, 4.97, 0.802, 0.794, dark, wood, 'FBLRUD')
    panel(0, 3.963, 6.734, 4.816, 0.783, 1, sign)
    panel(0, 3.963, 5.93, 4.816, 0.783, -1, sign)
    # Flared segmented spandrels; opening remains well over pedestrian height.
    for s in [-1, 1]:
        n = 3 if far else 9
        for j in range(n):

            def arch(u, h, z):
                return (s * 2.27 * sin(u * pi / 2), 2.676 + (0.965 + h) * cos(u * pi / 2) + 0.093 * (1 - u), z)
            u = j / n
            v = (j + 1) / n
            for z, dr in [(6.265, 1), (5.93, -1)]:
                p = arch(u, -0.04, z)
                q = arch(v, -0.04, z)
                face([p, q, (q[0], 3.81, z), (p[0], 3.81, z)], '784527', wood, (0, 0, dr))
                if not far:
                    r = arch(u, -0.04, z + dr * 0.011)
                    t = arch(v, -0.04, z + dr * 0.011)
                    face([r, t, (t[0] + 0.048 * s, t[1] + 0.098, t[2]), (r[0] + 0.048 * s, r[1] + 0.098,
                        r[2])], gold, wood, (0, 0, dr))
            face([arch(u, -0.04, 5.93), arch(v, -0.04, 5.93), arch(v, -0.04, 6.265), arch(u, -0.04,
                6.265)], '925836', wood, (-s, -1, 0))
        if not far:
            box(s * 2.396, 3.297, 6.08, 0.363, 1.432, 0.443, dark, wood, 'FBLR')
            panel(s * 2.396, 3.297, 6.306, 0.294, 1.39, 1, carpet(1))
            for y in [2.624, 3.694]:
                box(s * 2.396, y, 6.08, 0.431, 0.114, 0.508, gold, wood, 'FBLRUD')
    # Octagonal lantern with scalloped eaves and small brass spindle.
    spin(0, 0, 4.15, [(1.906, 4.691, 0.69), (1.77, 4.919, 1)], 8, 'ad6a37', ang=pi / 8)
    spin(0, 0, 4.15, [(1.735, 4.918, 0.64), (1.735, 5.607, 0.84)], 8, '255956', ang=pi / 8)
    spin(0, 0, 4.15, [(1.762, 5.585, 0.6), (2.126, 5.722, 0.86), (2.126, 5.808, 1.0)], 8, 'c29454', ang=pi / 8)
    spin(0, 0, 4.15, [(2.149, 5.808, 0.66), (1.523, 5.986, 0.99), (0.692, 6.426, 1.05), (0.145, 6.823,
        0.94)], 8, '287377', ang=pi / 8, top=True)
    spin(0, 0, 4.15, [(0.14, 6.816, 0.77), (0.15, 6.928, 1), (0.034, 7.181, 1.1)], 8, gold, ang=pi / 8, top=True)
    for j in range(8):
        a = (j + 0.5) * pi / 4

        def p(r, h, d=0):
            return (cos(a + d) * r, h, 4.15 + sin(a + d) * r)
        q1 = p(1.753, 4.954)
        q2 = p(1.753, 4.954, pi / 4)
        face([q1, q2, p(1.753, 5.572, pi / 4), p(1.753, 5.572)], 'dbd8be', uvselect(tile, 0, 0, 0.205, 1),
            (cos(a), 0, sin(a)))
        if not far:
            box(*p(1.746, 5.274), 0.127, 0.689, 0.127, 'bc793f', wood, 'FBLR')
            for r, h, r2, h2 in [(2.149, 5.827, 1.523, 6.005), (1.523, 6.005, 0.692, 6.45), (0.692, 6.45, 0.145, 6.842)]:
                beam(p(r, h), p(r2, h2), 0.04, '97b4a0', 0.041, wood)
    if not far:
        for x in np.linspace(-2.11, 2.11, 8):
            box(x, 4.282, 4.18, 0.119, 0.128, 4.16, timber, wood, 'FBLRD')
        for x in [-1.56, 0, 1.56]:
            box(x, 3.952, 4.16, 0.021, 0.78, 0.021, '50382a', white, 'FBLR')
            spin(x, 0, 4.16, [(0.04, 3.16, 0.72), (0.185, 3.34, 1.06), (0.152, 3.538, 0.93), (0.063, 3.618,
                0.65)], 8, 'f5b14f', top=True)
            for h, r in [(3.214, 0.094), (3.484, 0.171), (3.538, 0.165)]:
                spin(x, 0, 4.16, [(r, h - 0.015, 0.7), (r, h + 0.015, 1)], 8, '5b462f')

def merchandise(m, rng, X, Z, a, shop):
    """Stock one double stall facing along Z in direction a."""
    box = m.box
    face = m.face
    panel = m.panel
    flat = m.flat
    spin = m.spin
    z = Z + a * 1.515

    def tub(x, z, y, r, c, style=0):
        profile = [(0.68, 0, 0.45), (0.97, 0.68, 0.88), (1.04, 1.07, 1), (1, 1.14,
            0.9)] if style == 0 else [(0.51, 0, 0.49), (0.86, 0.42, 0.84), (1, 1.37, 1.03), (0.51, 1.77,
            0.83), (0.38, 2.23, 0.7), (0.53, 2.31, 1.1)]
        spin(x, y, z, [(r * q, r * w, s) for q, w, s in profile], 10, c, smooth=True)
        spin(x, y, z, [(profile[-1][0] * r, r * profile[-1][1], 0.69), ((profile[-1][0] + 0.052) * r,
            r * (profile[-1][1] + 0.104), 0.97)], 10, 'dbad6e' if style == 0 else '64b9ad', top=True)
        if style:
            spin(x, y, z, [(r * 1.002, 1.29 * r, 0.78), (r * 1.013, 1.385 * r, 1.04)], 10, 'e6ac5f', smooth=True)
            spin(x, y, z, [(r * 0.364, 2.415 * r, 0.7), (r * 0.364, 2.425 * r, 0.8)], 10, '432b24', top=True)

    def jar(x, z, y, r, c):
        spin(x, y, z, [(r * 0.87, 0, 0.52), (r, 0.37 * r, 0.91), (r, 1.97 * r, 1), (r * 0.77, 2.31 * r,
            1.04)], 8, c, smooth=True)
        spin(x, y, z, [(r * 0.9, 2.31 * r, 0.81), (r * 0.884, 2.64 * r, 1)], 8, 'f1c675', top=True)
        spin(x, y, z, [(r * 1.019, 0.77 * r, 0.81), (r * 1.019, 1.47 * r, 1)], 8, 'f9e6b8', smooth=True)

    def loaf(x, z, y, r, variant):
        spin(x, y, z, [(r * 0.82, 0, 0.58), (r, 0.13 * r, 0.84), (r * 0.92, 0.36 * r, 1.12), (r * 0.61,
            0.46 * r, 0.98), (r * 0.49, 0.29 * r, 0.92)], 10, variant, smooth=True, top=True)
        for k in range(10):
            t = k * tau / 10
            spin(x + cos(t) * r * 0.705, y + r * 0.42, z + sin(t) * r * 0.705, [(r * 0.062, 0, 0.8),
                (r * 0.047, r * 0.057, 1)], 4, '945127', top=True)
        spin(x, y + 0.289 * r, z, [(r * 0.36, 0, 0.83), (r * 0.355, 0.018 * r, 1)], 10, 'c28238', top=True)

    def tray(x, iz, w, f):
        y = 0.934
        box(x, 1.013, iz, w, 0.169, 0.615, '704d30', wood, 'FBLRU')
        for b in (-1, 1):
            box(x + b * (w / 2 - 0.023), 1.041, iz, 0.051, 0.225, 0.643, 'ba8e57', wood, 'FBLRU', ao=(0.67, 0.67, 1, 1))
        panel(x, 1.004, iz + a * 0.31, w - 0.073, 0.044, a, wood, 'b67b44')
        panel(x, 1.072, iz + a * 0.31, w - 0.073, 0.056, a, wood, 'c39458')
        flat(x, 1.1, iz, w - 0.05, 0.588, 'ffffff', patch(f))

    def weigh(x, iz):
        box(x, 0.995, iz, 0.431, 0.13, 0.36, '296563', wood, 'FBLRU')
        box(x, 1.117, iz - a * 0.05, 0.203, 0.126, 0.14, '72948b', wood, 'FBLR')
        spin(x, 1.178, iz - a * 0.05, [(0.131, 0, 0.53), (0.243, 0.073, 1), (0.251, 0.083, 0.86)], 12,
            'd2d1bb', aspect=0.77, top=True)
        panel(x, 0.996, iz + a * 0.184, 0.304, 0.072, a, white, '1a3131')
        panel(x, 0.997, iz + a * 0.186, 0.109, 0.052, a, price(6), '93dca7')

    def goods(x, y, z, r, c, aspect=1):
        if shop < 2:
            spin(x, y, z, [(0.75 * r, 0, 0.38), (r, 0.52 * r, 0.88), (0.87 * r, 1.02 * r, 1.04), (0.39 * r,
                1.32 * r, 1.12)], 8, c, aspect, rng.random(), True, True)
        else:
            spin(x, y, z, [(0.82 * r, 0, 0.52), (r, 0.6 * r, 1.03), (0.47 * r, 1.21 * r, 1.14)], 6, c,
                aspect, rng.random(), True, True)
    for j in range(2):
        xx = X + (-1 if j == 0 else 1) * 1.8
        # Rack shades cast in the texture and narrow grooved rails.
        for yy in [1.23, 1.84] if shop not in (2, 6) else [1.23]:
            box(xx, yy, Z + a * 0.246, 3.27, 0.061, 0.161, 'b78050', wood, 'FBLRUD')
            for k in (-1, 1):
                box(xx + k * 1.366, yy - 0.103, Z + a * 0.219, 0.048, 0.19, 0.087, '755034', wood, 'FBLR')
            if shop in (0, 1, 2, 3):
                for k in range(4):
                    if (k + 2 * j + shop + int(yy * 10)) % 7 == 0:
                        continue
                    xc = xx + (k - 1.5) * 0.775
                    box(xc, yy + 0.156, Z + a * 0.24, 0.713, 0.245, 0.146, '906642', wood, 'FBLRU',
                        ao=(0.63, 0.63, 0.92, 0.92))
                    # Painted stash/baskets; front plane backs tall enough to show the stock.
                    panel(xc, yy + 0.239, Z + a * 0.318, 0.672, 0.197, a,
                        uvselect(patch((shop + j + k + int(yy * 10) + 1) % 7), 0.03, 0.24, 0.98, 0.74),
                        'c3aa89', ao=(0.74, 0.74, 1, 1))
                    for h in (yy + 0.08, yy + 0.149):
                        panel(xc, h, Z + a * 0.321, 0.693, 0.061, a, wood, 'b68859')
            elif shop in (4, 5, 7):
                for k in range(7):
                    c = rng.choice(['9f5037', '40695e', 'ac7437', 'b79445', '814231'])
                    xc = xx + (k - 3) * 0.458
                    if shop == 5:
                        tub(xc, Z + a * 0.268, yy + 0.033, rng.uniform(0.091, 0.143), c, 1)
                    else:
                        jar(xc, Z + a * 0.268, yy + 0.033, rng.uniform(0.068, 0.09), c)
        if shop in (0, 1, 3, 7):
            # A tiled bed of produce beneath raised clusters with independent highlights.
            for k in range(4):
                x = xx + (k - 1.5) * 0.778
                if k == 3 and j == 1:
                    weigh(x, z)
                    continue
                palette = [(0, 1, 2, 0, 0, 1, 0, 2), (5, 2, 0, 5, 5, 4, 2, 5), (), (3, 4, 3, 1, 4, 3, 4,
                    3), (), (), (), (6, 4, 6, 3, 6, 3, 1, 6)]
                f = palette[shop][4 * j + k]
                c = ['b83922', 'e79035', '89a441', '85523a', 'c79758', '588441', 'd7a054'][f]
                tray(x, z, 0.718, f)
                for q in range(3):
                    for h in range(2):
                        r = rng.uniform(0.064, 0.103) if shop in (0, 1) else rng.uniform(0.048, 0.073)
                        xf = x + (q - 1) * 0.209 + rng.uniform(-0.021, 0.021)
                        zf = z + (h - 0.5) * 0.247 + rng.uniform(-0.035, 0.035)
                        goods(xf, 1.081, zf, r, tint(c, rng.uniform(0.84, 1.08)), 1.32 if f == 5 else 1.0)
                        if h == 1 and shop == 0:
                            scale = r * 0.7
                            lp = (xf, 1.081 + 1.42 * r, zf)
                            q0 = (xf + scale, lp[1] + 0.028, zf + 0.028)
                            q1 = (xf + scale * 0.55, lp[1] + 0.005, zf - 0.022)
                            q2 = (xf + scale * 0.36, lp[1] + 0.019, zf + 0.033)
                            face([lp, q1, q0, q2], '52732a', white, (0, 1, 0))
                            spin(xf, 1.081 + 1.249 * r, zf, [(0.01, 0, 0.6), (0.016 if j else 0.008, 0.027,
                                1)], 4, '544125', top=True)
                if shop < 2:
                    for q in [-1, 1]:
                        goods(x + q * rng.uniform(0.093, 0.139), 1.143, z + rng.uniform(-0.03, 0.03),
                            rng.uniform(0.079, 0.098), tint(c, rng.uniform(0.81, 1.12)))
                if k in (0, 2):
                    box(x + 0.101, 1.118, z + a * 0.315, 0.036, 0.16, 0.012, 'dcb47b', wood, 'FBLR')
                    box(x + 0.101, 1.186, z + a * 0.318, 0.194, 0.102, 0.022, '253b38', wood, 'FBLRU')
                    panel(x + 0.101, 1.186, z + a * 0.332, 0.185, 0.089, a, price((shop + j * 4 + k) % 8))
        if shop == 2:
            for k in range(5):
                x = xx + (k - 2) * 0.586
                for h in range((k + 2 * j) % 3 + 1):
                    loaf(x + rng.uniform(-0.024, 0.024), z + rng.uniform(-0.063, 0.063), 0.929 + h * 0.082,
                        rng.uniform(0.197, 0.275), rng.choice(['dd954e', 'dfaf6c', 'e7ac59']))
        elif shop == 4:
            for k in range(6):
                x = xx + (k - 2.5) * 0.478
                if k == 0 and j == 0:
                    weigh(x, z)
                    continue
                for h in range(2):
                    jar(x + rng.uniform(-0.085, 0.085), z + (h - 0.5) * 0.309, 0.929, rng.uniform(0.093,
                        0.142), rng.choice(['cc7918', 'd08f21', '9d5229'] if j == 0 else ['a33632', '903a1f', '733534']))
        elif shop == 5:
            for k in range(6):
                x = xx + (k - 2.5) * 0.508
                c = rng.choice(['985033', '297b76', 'e1b581', '255e6d', '804635'])
                tub(x, z - a * 0.091, 0.929, rng.uniform(0.156, 0.224), c, 1)
                if k % 2 == 0:
                    tub(x + 0.096, z + a * 0.209, 0.929, 0.117, 'a66e46', 0)
        elif shop == 6:
            for k in range(4):
                x = xx + (k - 1.5) * 0.716
                for q in range(2 + (k + j) % 3):
                    c = (shop + k + q + j) % 8
                    xc = x + rng.uniform(-0.026, 0.026)
                    box(xc, 0.977 + q * 0.096, z, 0.652, 0.096, 0.665, pals[c], wood, 'FBLRU')
                    panel(xc, 0.977 + q * 0.096, z + a * 0.334, 0.647, 0.089, a, uvselect(carpet(c), 0, 0.32, 1, 0.4))
                    flat(xc, 1.026 + q * 0.096, z, 0.651, 0.663, 'ffffff', carpet(c))
                panel(x, 1.889, Z + a * 0.231, 0.621, 1.114, a, carpet((j * 4 + k) % 8))
                box(x, 2.473, Z + a * 0.198, 0.661, 0.054, 0.076, 'd18e51', wood, 'FBLRU')
                for q in range(7):
                    panel(x + (q - 3) * 0.088, 1.294, Z + a * 0.233, 0.035, 0.077, a, white, 'efd398')
        # One linen strip per stand, tucked over the rail.
        if shop not in [0, 1, 3, 7]:
            x = xx + 1.148
            panel(x, 0.561, z + a * 0.451, 0.431, 0.733, a, carpet((shop + j) % 8))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, required=True,
        help='Output directory; replaces bazaar_near.glb and bazaar_far.glb there')
    parser.add_argument('--font', type=Path,
        default=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'), help='Local path to DejaVuSans-Bold.ttf')
    args = parser.parse_args()
    if not args.font.is_file():
        parser.error('DejaVu Sans Bold is required. Pass the local .ttf file via --font.')
    args.out.mkdir(parents=True, exist_ok=True)
    im = atlas(args.font)
    report = []
    for far in [True, False]:
        tag = 'far' if far else 'near'
        edge = 512 if far else 1536
        tex = im.resize((edge, edge), Image.Resampling.LANCZOS)
        stream = io.BytesIO()
        tex.save(stream, 'JPEG', quality=75 if far else 80, optimize=True, subsampling=1)
        market = generate(far)
        data = market.write(stream.getvalue(), tag, args.out)
        report.append(data)
    print(json.dumps(report, indent=2))
if __name__ == '__main__':
    main()
