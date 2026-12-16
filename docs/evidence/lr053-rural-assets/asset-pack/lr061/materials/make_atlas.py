"""Build an original, reusable OROM sRGB atlas and four textured LOD studies.
CPython 3.12, standard library only. No network, third-party images or meshes.
"""
import argparse
import hashlib
import json
import math
from math import sin, cos, pi, tau
from pathlib import Path
import struct
import zlib

BASE = 'a930c75f42c7c20c1b5058ff2200afbf2b640af3'
ORDER = ('stone', 'timber', 'vegetation', 'props')
CELLS = {key: (128*(i % 2), 128*(i//2)) for i, key in enumerate(ORDER)}
MATERIAL = dict(name='OROM_field_atlas_01', alphaMode='OPAQUE',
                pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),
                                         metallicFactor=0, roughnessFactor=.94))


def clamp(v):
    return min(1., max(0., v))


def fade(a, b, t):
    return a+(b-a)*t


def ramp(a, b, value):
    # Quantized, muted ramps compress more tightly than unbounded pixel noise.
    t = round(28*clamp(value))/28
    return bytes(round(fade(c, d, t)) for c, d in zip(a, b))


def noise(x, y):
    def value(i, j):
        h = (i*374761393+j*668265263) & 0xffffffff
        h = ((h ^ (h >> 13))*1274126177) & 0xffffffff
        return ((h ^ (h >> 16)) & 65535)/65535

    a, b = math.floor(x), math.floor(y)
    u, v = x-a, y-b
    u, v = u*u*(3-2*u), v*v*(3-2*v)
    return fade(fade(value(a, b), value(a+1, b), u),
                fade(value(a, b+1), value(a+1, b+1), u), v)


def pigment(name, u, v):
    s = noise(3*u, 4*v)
    rough = noise(35*u, 27*v)
    if name == 'stone':
        w = v+.38*u+.16*(s-.5)+.024*(rough-.5)
        vein = max(0, 1-64*abs(w-.74))+.55*max(0, 1-96*abs(w-.813))
        flecks = .25 if rough > .84 else (-.22 if rough < .14 else 0)
        return ramp((93, 84, 79), (220, 209, 186),
                    .06+.42*s+.27*noise(u*8, w*14)+.15*rough+.43*vein+flecks)
    if name == 'timber':
        knot = math.hypot((u-.36)*1.9, (v-.46)*3.6)
        wave = v+.05*sin(6*u+4*v)+.04*s+.09*math.exp(-8*knot)*sin(25*knot)
        grain = cos(89*wave+1.3*sin(16*wave)+.65*noise(11*u, 9*v))
        level = .47+.21*s+.12*grain+.12*noise(4*u, 48*v)-.24*max(0, grain)**7
        if knot < .42:
            level = fade(level, .37+.21*sin(48*knot)-.4*math.exp(-19*knot),
                         clamp(4-10*knot))
        return ramp((81, 42, 23), (226, 169, 99), level)
    if name == 'vegetation':
        x = abs(2*u-1)
        mid = max(0, 1-20*x)
        side = max(0, 1-13*abs(sin(8*pi*(v+.31*x-.07*x*x))))*(1-x)
        level = .44+.24*s+.20*(1-v)-.32*x+.39*mid+.31*side+.08*rough
        return ramp((45, 76, 43), (194, 198, 85), level)
    # Alternating warp and weft, a rust band and a narrow teal binding.
    x, y = u*22, v*16
    dx, dy = sin(pi*(x % 1)), sin(pi*(y % 1))
    over = (int(x)+int(y)) % 2
    strength = .21+.20*dx*dy+.41*(dx if over else dy)+.12*s
    colors = ((101, 54, 31), (230, 181, 105))
    if 2 <= y < 4:
        colors = ((85, 39, 28), (187, 76, 41))
    elif 12 <= y < 13:
        colors = ((33, 62, 55), (70, 141, 117))
    return ramp(*colors, strength)


def make_png():
    # All 8 border pixels copy the nearest interior texel (including corners).
    body = {}
    for name in ORDER:
        core = [[pigment(name, x/111, y/111) for x in range(112)] for y in range(112)]
        indices = [min(111, max(0, i-8)) for i in range(128)]
        body[name] = [b''.join(core[y][x] for x in indices) for y in indices]
    data = b''.join(b'\x00'+body[ORDER[2*r]][y]+body[ORDER[2*r+1]][y]
                    for r in (0, 1) for y in range(128))

    def chunk(tag, payload):
        return (struct.pack('>I', len(payload))+tag+payload+
                struct.pack('>I', zlib.crc32(tag+payload)))
    return (b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR', struct.pack('>2I5B', 256, 256, 8, 2, 0, 0, 0))+
            chunk(b'IDAT', zlib.compress(data, 9))+chunk(b'IEND', b''))


def sub(a, b):
    return tuple(x-y for x, y in zip(a, b))


def cross(a, b):
    x, y, z = a
    u, v, w = b
    return y*w-z*v, z*u-x*w, x*v-y*u


def normalized(n):
    size = math.hypot(*n)
    return tuple(x/size for x in n)


class AtlasMesh:
    def __init__(self, name):
        self.cell = CELLS[name]
        self.vertices = []
        self.indices = []

    def loft(self, rings, uv, hard=False):
        # Upper and lower caps are independent UV islands. For a full wrap
        # split the seam without changing the geometric edge coordinates.
        n = len(rings[0])
        points = [p for ring in rings for p in ring]
        faces, normals = [], {}

        def face(group, indices, uvs):
            a, b, c = [points[i] for i in indices]
            normal = normalized(cross(sub(b, a), sub(c, a)))
            faces.append((group, indices, uvs))
            for k in indices:
                previous = normals.get((group, k), (0., 0., 0.))
                normals[group, k] = tuple(x+y for x, y in zip(previous, normal))

        for j in range(len(rings)-1):
            for i in range(n):
                a, b = j*n+i, j*n+(i+1) % n
                u, v, w, x = uv(i, j), uv(i+1, j), uv(i+1, j+1), uv(i, j+1)
                group = i if hard else 0
                face(group, (a, b, b+n), (u, v, w))
                face(group, (a, b+n, a+n), (u, w, x))
        for end in (0, 1):
            start = n*(len(rings)-1)*end
            cap = tuple(range(n)) if end else tuple(reversed(range(n)))
            center = len(points)
            points.append(tuple(sum(axis)/n for axis in zip(*points[start:start+n])))
            for j in range(n):
                side = [cap[j], cap[(j+1) % n]]
                face(-1-end, [center]+[start+i for i in side], [(.5, .5)]+
                     [(.5+.49*cos(i*tau/n), .5+.49*sin(i*tau/n)) for i in side])
        seen = {}
        for group, ids, uvs in faces:
            for k, st in zip(ids, uvs):
                # Map to centres of the first/last interior texels; no wrap.
                tex = tuple((c+8.5+111*q)/256 for c, q in zip(self.cell, st))
                key = (group, k, tex)
                if key not in seen:
                    seen[key] = len(self.vertices)
                    self.vertices.append((points[k], normalized(normals[group, k]), tex))
                self.indices.append(seen[key])

    def export(self, name, image):
        binary, views, accessors = bytearray(), [], []

        def view(raw, target=None):
            binary.extend(b'\0'*(-len(binary) % 4))
            entry = dict(buffer=0, byteOffset=len(binary), byteLength=len(raw))
            if target:
                entry['target'] = target
            views.append(entry)
            binary.extend(raw)
            return len(views)-1

        def accessor(data, fmt, shape, **kw):
            is_index = shape == 'SCALAR'
            raw = b''.join(struct.pack(fmt, *v) for v in data)
            idx = view(raw, 34963 if is_index else 34962)
            accessors.append(dict(bufferView=idx, componentType=5123 if is_index else 5126,
                                  count=len(data), type=shape, **kw))
            return len(accessors)-1

        xyz, normal, uv = zip(*self.vertices)
        low, high = [list(map(f, zip(*xyz))) for f in (min, max)]
        attr = dict(POSITION=accessor(xyz, '<3f', 'VEC3', min=low, max=high),
                    NORMAL=accessor(normal, '<3f', 'VEC3'),
                    TEXCOORD_0=accessor(uv, '<2f', 'VEC2'))
        idx = accessor([(i,) for i in self.indices], '<H', 'SCALAR')
        im = view(image)
        doc = dict(asset=dict(version='2.0', generator='OROM LR-066 / make_atlas.py'),
                   scene=0, scenes=[dict(nodes=[0])], nodes=[dict(name=name, mesh=0)],
                   meshes=[dict(name=name, primitives=[dict(attributes=attr, indices=idx, material=0)])],
                   materials=[MATERIAL], samplers=[dict(magFilter=9729, minFilter=9729,
                                                        wrapS=33071, wrapT=33071)],
                   textures=[dict(sampler=0, source=0)],
                   images=[dict(name='OROM_field_atlas_01', bufferView=im, mimeType='image/png')],
                   buffers=[dict(byteLength=len(binary))], bufferViews=views, accessors=accessors)
        js = json.dumps(doc, separators=(',', ':'), allow_nan=False).encode('utf8')
        js += b' '*(-len(js) % 4)
        binary.extend(b'\0'*(-len(binary) % 4))
        data = (struct.pack('<4sIII4s', b'glTF', 2, 28+len(js)+len(binary), len(js), b'JSON')+
                js+struct.pack('<I4s', len(binary), b'BIN\0')+binary)
        return data, [round(x, 6) for x in low], [round(x, 6) for x in high]


def stone(m, far):
    n = 8 if far else 24
    profile = [(.78, 0), (1.03, .089), (.82, .176)] if far else [
        (.77, 0), (.94, .021), (1., .065), (.99, .121), (.918, .165), (.78, .176)]
    rings = []
    for radius, y in profile:
        ring = []
        for i in range(n):
            t = -tau*i/n
            r = radius*(1+.07*sin(3*t)+.052*cos(5*t))
            ring.append((r*.315*cos(t), y, r*.216*sin(t)))
        rings.append(ring)
    m.loft(rings, lambda i, j: (i/n, 1-profile[j][1]/.176))


def timber(m, far):
    xs = [-.43, .43] if far else [-.43, -.405, -.247, -.225, -.196, .08, .28, .415, .43]
    section = [(-1, -1), (1, -1), (1, 1), (-1, 1)] if far else [
        (-1, -.84), (-.70, -1), (.70, -1), (1, -.84),
        (1, .84), (.70, 1), (-.70, 1), (-1, .84)]
    rings = []
    for x in xs:
        ring = []
        for y, z in section:
            nick = .012 if x == -.225 and z > 0 and y > 0 else 0.
            ring.append((x, .042*(1+y)-nick, .104*z-nick))
        rings.append(ring)
    v = [0., 1., 0., 1., 0.] if far else [0., .04, .25, 1., 0., .06, .25, .94, 0.]
    m.loft(rings, lambda i, j: (xs[j]/.86+.5, v[i]), hard=True)


def vegetation(m, far):
    # Each folded leaf is a closed volume. The central rib follows the
    # same texture coordinate on both sides, with split seams at the edges.
    n = 4 if far else 8
    steps = 3 if far else 8
    for k in range(5):
        theta = 2.39996*k
        height = .405-.035*k
        reach = .082+.048*k
        rings = []
        for j in range(steps+1):
            t = j/steps
            width = .003+.069*max(0., sin(pi*t))**.80
            y = height*(t+.17*sin(pi*t))
            ring = []
            for i in range(n):
                a = -tau*i/n
                side = width*cos(a)
                d = .008 + reach*t*t + .14*width*sin(a)
                ring.append((side*cos(theta)+d*sin(theta), y, d*cos(theta)-side*sin(theta)))
            rings.append(ring)
        m.loft(rings, lambda i, j: (abs(i*2/n-1), 1-j/steps))


def props(m, far):
    # Low, covered woven storage tub. Keep the lid and lift tab at both tiers.
    n = 12 if far else 28
    profile = [(.169, .0), (.200, .205), (.209, .229), (.063, .257)] if far else [
        (.169, 0.), (.179, .011), (.174, .018), (.182, .074), (.195, .156),
        (.201, .188), (.198, .196), (.208, .201), (.209, .220), (.199, .231),
        (.158, .241), (.063, .257)]
    rings = [[(r*cos(-i*tau/n), y, r*sin(-i*tau/n)) for i in range(n)] for r, y in profile]
    m.loft(rings, lambda i, j: (i/n, 1-profile[j][1]/.257))
    n = 5 if far else 10
    handle = [(.018, .251), (.026, .285)] if far else [
        (.018, .251), (.016, .268), (.028, .276), (.025, .285)]
    m.loft([[(r*cos(-i*tau/n), y, r*sin(-i*tau/n)) for i in range(n)]
            for r, y in handle], lambda i, j: (i/n, .5-.2*j/(len(handle)-1)))


def build(directory):
    image = make_png()
    (directory/'atlas.png').write_bytes(image)
    inv = dict(base=BASE, units='metres', up='+Y', license='CC0-1.0',
               source='docs/evidence/lr053-rural-assets/asset-pack/lr061/materials/make_atlas.py',
               atlas=dict(file='atlas.png', width=256, height=256, encoding='sRGB RGB8',
                          bytes=len(image), sha256=hashlib.sha256(image).hexdigest(),
                          cell_size=128, gutter_px=8, core_size=112),
               material=MATERIAL, assets={})
    for builder in (stone, timber, vegetation, props):
        name = builder.__name__
        lod = {}
        inv['assets'][name] = dict(cell_xy=CELLS[name], lod=lod)
        for level in ('near', 'far'):
            m = AtlasMesh(name)
            builder(m, level == 'far')
            stem = name+'_'+level
            raw, low, high = m.export(stem, image)
            (directory/(stem+'.glb')).write_bytes(raw)
            lod[level] = dict(file=stem+'.glb', bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest(),
                              min_m=low, max_m=high, vertices=len(m.vertices),
                              triangles=len(m.indices)//3, material_slots=1,
                              geometry_bytes=32*len(m.vertices)+2*len(m.indices))
    (directory/'inventory.json').write_text(json.dumps(inv, indent=2)+'\n', encoding='utf8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    dest = parser.parse_args().directory
    dest.mkdir(parents=True, exist_ok=True)
    if any(dest.iterdir()):
        parser.error('choose an empty output directory')
    build(dest)

