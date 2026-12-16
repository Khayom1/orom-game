"""OROM · LR-053 source. Python 3 stdlib only; no external geometry, data or network.

Run with a fresh output directory. Every LOD is a separate reusable GLB;
there is no scene, engine hook, import manifest or runtime LOD selector here.
"""
import argparse
import hashlib
import json
import math
import random
import struct
from pathlib import Path

UP = (0., 1., 0.)
TAU = 2 * math.pi
METADATA = {
    "apricot": ("Apricot | low open vase", (0.26, 2., 0.26), 7300, 1300),
    "blossom": ("River shrub | pink sprays", None, 3000, 550),
    "wall": ("Fieldstone | dry terrace", (2.32, .69, .43), 1800, 500),
    "prunings": ("Prunings | tied bundle", (1.16, .28, .41), 1650, 450),
    "crate": ("Harvest | ventilated crate", (.64, .31, .42), 1000, 225),
}


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def scale(v, s):
    return tuple(s * x for x in v)


def dot(a, b):
    return sum(x*y for x, y in zip(a, b))


def cross(a, b):
    x, y, z = a
    r, s, t = b
    return y*t-z*s, z*r-x*t, x*s-y*r


def unit(v):
    return scale(v, 1 / math.sqrt(dot(v, v)))


def at(a, b, t):
    return add(a, scale(sub(b, a), t))


def radial(theta, radius, height=0):
    return (radius*math.cos(theta), height, radius*math.sin(theta))


def tint(hex_color, value):
    # glTF vertex colors are linear, not sRGB.
    srgb = bytes.fromhex(hex_color)
    return tuple(min(255, round(255*value*((x/255+.055)/1.055)**2.4)) for x in srgb) + (255,)


def encode(x):
    return json.dumps(x, separators=(',', ':'), allow_nan=False).encode('utf8')


class Mesh:
    def __init__(self, far):
        self.far = far
        self.vertices, self.triangles = [], []

    def surface(self, pts, faces, colors, hard=False):
        """Fold a closed shell into the indexed primitive. Caps may use hard edges."""
        normals = [(0, 0, 0)] * len(pts)
        for a, b, c in faces:
            n = unit(cross(sub(pts[b], pts[a]), sub(pts[c], pts[a])))
            for k in (a, b, c):
                normals[k] = add(normals[k], n)
        start = len(self.vertices)
        if not hard:
            self.vertices.extend((p, unit(n), col) for p, n, col in zip(pts, normals, colors))
        for a, b, c in faces:
            if hard:
                n = unit(cross(sub(pts[b], pts[a]), sub(pts[c], pts[a])))
                first = len(self.vertices)
                self.vertices.extend((pts[k], n, colors[k]) for k in (a, b, c))
                self.triangles.append((first, first+1, first+2))
            else:
                self.triangles.append((a+start, b+start, c+start))

    def loft(self, rings, tints, hard=False, ends=None):
        """Ring order: CCW looking down the path from the far end."""
        n = len(rings[0])
        faces = []
        for low in range(0, (len(rings)-1)*n, n):
            for i in range(n):
                a, b = low+i, low+(i+1) % n
                faces.extend(((a, b, b+n), (a, b+n, a+n)))
        pts = sum(rings, [])
        cols = sum(tints, [])
        for k, ring in enumerate((rings[0], rings[-1])):
            i0 = (len(rings)-1)*k*n
            cap = list(range(n))
            if k == 0:
                cap.reverse()
            faces_end = [(cap[0], cap[i], cap[i+1]) for i in range(1, n-1)]
            if ends:
                self.surface(ring, faces_end, [tint(ends, 1.)]*n, True)
            else:
                faces.extend(tuple(i+i0 for i in f) for f in faces_end)
        self.surface(pts, faces, cols, hard)

    def cane(self, pts, radii, n, color, ends=None):
        direction = unit(sub(pts[-1], pts[0]))
        seed = (1, 0, 0) if abs(direction[0]) < .85 else (0, 0, 1)
        side = unit(cross(direction, seed))
        rings, tints = [], []
        for k, (p, r) in enumerate(zip(pts, radii)):
            tangent = unit(sub(pts[min(len(pts)-1, k+1)], pts[max(0, k-1)]))
            side = unit(sub(side, scale(tangent, dot(side, tangent))))
            other = cross(tangent, side)
            ring, shades = [], []
            for j in range(n):
                phi = j*TAU/n
                v = add(scale(side, math.cos(phi)), scale(other, math.sin(phi)))
                ring.append(add(p, scale(v, r)))
                shades.append(tint(color, (.83 + .17*k/(len(pts)-1)) * (1 + .15*math.sin(4.7*j))))
            rings.append(ring)
            tints.append(shades)
        self.loft(rings, tints, ends=ends)

    def tuft(self, p, size, color, seed, n=7, tilt=0., spin=0., rough=.22, hard=True):
        # Asymmetric two-latitude volume; paired tips shape tapering foliage.
        rng = random.Random(seed)
        x, y, z = size
        cs, sn = math.cos(spin), math.sin(spin)

        def point(u, v, w):
            u, v, w = x*u, y*v, z*w
            return add(p, (cs*u-sn*w, v+tilt*u, sn*u+cs*w))

        pts = [point(-.18, -.99, 0), point(.12, .98, .08)]
        colors = [tint(color, .41), tint(color, 1.26)]
        faces = []
        layers = 1 if n < 5 else 2
        for k in range(layers):
            for i in range(n):
                phi = TAU*(i+.41*k)/n
                r = (1 + rng.uniform(-rough, rough)) * (1 if k == 0 else .89)
                v = (0 if layers == 1 else (-.34, .45)[k]) + rng.uniform(-rough, rough)
                pts.append(point(r*math.cos(phi), v, -r*math.sin(phi)))
                colors.append(tint(color, (.88+.4*v)*rng.uniform(.84, 1.15)))
        for i in range(n):
            a, b = 2+i, 2+(i+1) % n
            faces.append((0, b, a))
            if layers == 2:
                faces.extend(((a, b, b+n), (a, b+n, a+n)))
                a, b = a+n, b+n
            faces.append((1, a, b))
        self.surface(pts, faces, colors, hard)

    def box(self, center, size, color):
        x, y, z = (s/2 for s in size)
        self.loft([[add(center, (xx, yy, zz)) for xx, zz in
                    ((-x, z), (x, z), (x, -z), (-x, -z))] for yy in (-y, y)],
                  [[tint(color, v)]*4 for v in (.86, 1.02)], hard=True)

    def export(self, name):
        floats = lambda v: struct.pack('<3f', *v)
        xyz = [p for p, n, c in self.vertices]
        data = bytearray()
        views, accessors = [], []

        def source(raw, target, component, count, shape, **options):
            data.extend(b'\x00' * (-len(data) % 4))
            accessors.append(dict(bufferView=len(views), componentType=component,
                                  count=count, type=shape, **options))
            views.append(dict(buffer=0, byteOffset=len(data), byteLength=len(raw), target=target))
            data.extend(raw)
            return len(accessors)-1

        low, high = [[f(axis) for axis in zip(*xyz)] for f in (min, max)]
        p = source(b''.join(map(floats, xyz)), 34962, 5126, len(xyz), 'VEC3', min=low, max=high)
        n = source(b''.join(floats(v[1]) for v in self.vertices), 34962, 5126, len(xyz), 'VEC3')
        c = source(b''.join(bytes(v[2]) for v in self.vertices), 34962, 5121, len(xyz), 'VEC4',
                   normalized=True)
        i = source(b''.join(struct.pack('<3H', *t) for t in self.triangles), 34963, 5123,
                   3*len(self.triangles), 'SCALAR')
        doc = dict(
            asset=dict(version='2.0', generator='OROM / LR-053 / build.py'),
            scene=0, scenes=[dict(nodes=[0])], nodes=[dict(name=name, mesh=0)],
            meshes=[dict(name=name, primitives=[dict(attributes=dict(POSITION=p, NORMAL=n, COLOR_0=c),
                                                     material=0, indices=i)])],
            materials=[dict(name='OROM_orchard_matte', alphaMode='OPAQUE',
                            pbrMetallicRoughness=dict(metallicFactor=0., roughnessFactor=.94))],
            buffers=[dict(byteLength=len(data))], bufferViews=views, accessors=accessors)
        js = encode(doc)
        js += b' ' * (-len(js) % 4)
        data.extend(b'\x00' * (-len(data) % 4))
        return (struct.pack('<4sIII4s', b'glTF', 2, 28+len(js)+len(data), len(js), b'JSON') +
                js + struct.pack('<I4s', len(data), b'BIN\x00') + data), low, high


def apricot(m):
    # Short, kinked trunk with a low fork: no central leader above the bowl.
    bark = '714637'
    m.cane([(0, .01, 0), (.06, .42, -.02), (-.055, .91, .04), (.06, 1.31, 0)],
           [.235, .174, .147, .13], 6 if m.far else 11, bark)
    for i in range(5):
        phi = .37+i*TAU/5
        if not m.far:
            m.cane([(.04, .32, 0), radial(phi, .23, .125), radial(phi+.13, .47, .012)],
                   [.094, .068, .016], 6, '674738')
    # Hand-placed primary branches vary tilt, length, twist and height.
    for j, (phi, reach, y) in enumerate(((.25, 1.72, 2.51), (1.61, 1.54, 2.97),
                                         (2.73, 1.88, 2.62), (4.14, 1.43, 3.33),
                                         (5.2, 1.78, 2.77))):
        start = (0., 1.13 + j*.032, .015)
        elbow = radial(phi-.14, reach*.37, 1.62 + .07*j)
        shoulder = radial(phi+.08, reach*.65, y*.84)
        crown = radial(phi, reach, y)
        m.cane([start, elbow, shoulder, crown], [.114, .087, .055, .025],
               4 if m.far else 8, bark)
        if not m.far:
            # Old pruning scar on the exposed lower scaffold.
            cut = add(elbow, radial(phi-.95, .165, .184))
            m.cane([elbow, cut], [.052, .038], 7, '674439', 'BD8A62')
        for k, (offset, span, lift, rad) in enumerate(((0, 1., 0, .81), (-.35, .8, .3, .73),
                                                      (.42, 1.11, .05, .65), (.21, .49, .64, .62))):
            theta = phi+offset
            p = radial(theta, reach*span, y+lift)
            root = elbow if k == 3 else shoulder
            if k != 0:
                m.cane([root, p], [.045, .014], 3 if m.far else 6, '7D5341')
            color = ('78993D', '94A647', '669449', '91A947', '79A04F')[(2*j+k) % 5]
            sil = 1.12 if m.far else 1.
            m.tuft(p, (sil*rad, .79*rad, .89*sil*rad), color, 409*j+k,
                   6 if m.far else 9, -.14 if k != 3 else .11, theta, hard=False)
            if m.far:
                continue
            for q in range(4):
                a = theta + q*TAU/4 + .19*j
                r = rad*(.8+.07*math.cos(j+q))
                tip = add(p, radial(a, r, rad*(.38 if q % 2 else -.26)))
                m.cane([p, tip], [.019, .008], 4, '6E4729')
                m.tuft(tip, (rad*.52, rad*.44, rad*.47), color, j*71+k*9+q, 6, -.16, a)
                # Folded tips and fruit join the outer branch rather than floating.
                spur = add(tip, radial(a, .13, -.14))
                m.tuft(spur, (.22, .064, .146), 'A7B957', j*31+k*8+q, 4, -.38, a)
                if (j+k+q) % 3 == 0:
                    end = add(tip, radial(a, .14, -rad*.55))
                    m.cane([tip, end], [.011, .006], 3, '826439')
                    m.tuft(end, (.052, .059, .053), 'FEA038', j+q, 4, rough=.07, hard=False)


def blossom(m):
    # A fan from a single stool, not a uniformly downscaled tree.
    for j in range(11):
        theta = 2.39996*j+.41
        h = 1.31-.050*j + .08*math.sin(j)
        spread = .12+.055*j
        root = radial(theta, .076, .012)
        elbow = radial(theta+.22, .63*spread, h*.39)
        tip = radial(theta, spread, h)
        m.cane([root, elbow, tip], [.019, .012, .004], 3 if m.far else 5, '865C49')
        green = ('527B63', '678D59', '859F61')[j % 3]
        m.tuft(at(elbow, tip, .63), (.235, h*.318, .196), green, j, 6 if m.far else 7,
               .32, theta, hard=False)
        for k in range(3):
            base = at(elbow, tip, .26+.27*k)
            t = theta+(.82 if k%2 else -.94)
            flower = add(base, radial(t, .20-.032*k, .23))
            if not m.far:
                m.cane([base, flower], [.009, .004], 4, '91705B')
                m.tuft(at(base, flower, .58), (.132, .183, .091), green, j*3+k, 5,
                       .71, t, hard=False)
            if k == 2 or not m.far:
                m.tuft(flower if not m.far else tip, (.084, .135, .081),
                       ('DE8A91', 'EDADC1', 'D96876')[(j+k) % 3],
                       46*j+k, 4 if m.far else 6, .45, t)


def wall(m):
    # Individual blocks, a staggered through-joint pattern and wider footing.
    for row, (y, h, depth, widths) in enumerate((
            (0., .275, .53, [.47, .31, .56, .43, .63]),
            (.255, .249, .47, [.27, .37, .49, .44, .48, .35]),
            (.482, .232, .423, [.39, .50, .31, .34, .46, .4]),
            (.693, .112, .448, [.6, .41, .58, .48, .33]))):
        x = -sum(widths)/2
        for i, width in enumerate(widths):
            rng = random.Random(89*row+i)
            col = ('A89578', 'AE9E8C', '807B72', '998875', 'B7AA8D')[(i+row*3) % 5]
            rings, colors = [], []
            # Eroded corners with an irregular rather than axis-aligned top.
            for v, s in ([(0., 1.), (1., .95)] if m.far else
                         [(0., .86), (.25, 1.035), (.75, 1.), (1., .88)]):
                ring = []
                section = [(-.92, 1), (.98, .98), (.95, -1), (-1, -.96)] if m.far else [
                    (-.72, 1), (.75, 1), (1, .54), (.99, -.62),
                    (.56, -1), (-.72, -.97), (-1, -.57), (-1, .64)]
                for u, w in section:
                    ring.append((x+width*.5*(1+u*s*rng.uniform(.92, 1.04)),
                                 y+v*h+(0. if v == 0 else rng.uniform(-.08, .08)*h),
                                 w*s*depth*.5*rng.uniform(.91, 1.07)))
                rings.append(ring)
                colors.append([tint(col, .69+.38*v)]*len(ring))
            m.loft(rings, colors, hard=True)
            x += width


def prunings(m):
    # Three offset tiers of cut poles with two circumferential lashings.
    for row in range(3):
        for i in range(5-row):
            j = row*5+i
            y = .046+row*.081
            z = (i-2+row*.5)*.096
            left = (-.68+.073*math.sin(j*2), y, z-.008)
            right = (.66+.082*math.cos(j*3), y+.019*math.sin(j), z+.022)
            pts = [left, right] if m.far else [
                left, (-.36, y+.008, z), (.19, y+.016, z+.006), right]
            m.cane(pts, [.046, .036] if m.far else [.046, .045, .041, .036],
                   5 if m.far else 8, ('926346', '75442F', '89563F')[j % 3], 'DCA268')
            if row == 2 and not m.far:
                fork = (.19, y+.016, z+.006)
                m.cane([fork, (.31+i*.064, y+.111, z+.056)], [.022, .012], 6, '82553F', 'DBAE78')
    for x in (-.384, .357):
        points = [(x, y, z) for y, z in ((.005, -.22), (.005, .22), (.058, .252),
                                          (.266, .137), (.277, -.137), (.061, -.251))]
        for a, b in zip(points, points[1:]+points[:1]):
            m.cane([a, b], [.01, .01], 3 if m.far else 5, 'D3B579')


def crate(m):
    if m.far:
        # One solid contrast band instead of hidden boards, openings and nail heads.
        m.box((0., .112, 0.), (.638, .224, .418), 'BA8148')
        for side in (-1, 1):
            m.box((0., .273, side*.197), (.64, .112, .026), 'DCA769')
            m.box((side*.306, .273, 0.), (.026, .112, .37), 'D9A869')
    else:
        m.box((0., .016, 0.), (.64, .032, .42), 'A97744')
        for x in (-.278, .278):
            for z in (-.161, .161):
                m.box((x, .17, z), (.044, .30, .044), '996337')
        # Full-body handles on the short ends; slats leave real vent gaps.
        for side in (-1, 1):
            for i in range(3):
                color = ('C98F50', 'B07B48', 'DAA965')[i]
                m.box((0., .073+i*.097, side*.198), (.64, .081, .024), color)
                if i != 2:
                    m.box((side*.307, .073+i*.097, 0.), (.022, .081, .37), color)
                    continue
                for z in (-.133, .133):
                    m.box((side*.307, .253, z), (.022, .052, .104), color)
                m.box((side*.307, .304, 0.), (.022, .05, .37), color)
            for x in (-.28, .28):
                for y in (.073, .267):
                    m.cane([(x, y, side*.206), (x, y, side*.213)], [.006, .006], 6, '5A5748')
    for i in range(5 if not m.far else 3):
        for j in range(3 if not m.far else 2):
            p = ((i-(1 if m.far else 2))*(.185 if m.far else .105), .254+.01*math.sin(i+j),
                 (j-(.5 if m.far else 1))*(.14 if m.far else .102))
            m.tuft(p, (.109, .062, .08) if m.far else (.055, .052, .055),
                   ('F7A237', 'F8AC46', 'E9892F')[(j+i) % 3], i+j, 4 if m.far else 6,
                   rough=.048, hard=False)
    if not m.far:
        m.box((0., .127, 0.), (.513, .194, .299), '966644')


def build(dest):
    dest.mkdir(parents=True, exist_ok=True)
    manifest = {'units': 'metres', 'up': '+Y', 'origin': 'ground / footprint centre',
                'base': 'e9421b6f6cc0d0ed65f31fcba5396abb15728cd9',
                'license': 'CC0-1.0', 'source': 'docs/evidence/lr053-rural-assets/asset-pack/build.py',
                'assets': {}}
    for builder in (apricot, blossom, wall, prunings, crate):
        key = builder.__name__
        label, box, near, far = METADATA[key]
        proxy = dict(kind='box', size_m=box, center_m=(0., box[1]/2, 0.)) if box else None
        entry = dict(label=label, proxy_hint=proxy, lod={})
        for lod, budget in (('near', near), ('far', far)):
            m = Mesh(lod == 'far')
            builder(m)
            name = key+'_'+lod
            data, low, high = m.export(name)
            (dest/(name+'.glb')).write_bytes(data)
            entry['lod'][lod] = dict(file=name+'.glb', sha256=hashlib.sha256(data).hexdigest(),
                                     bytes=len(data), vertices=len(m.vertices), triangles=len(m.triangles),
                                     triangle_cap=budget, material_slots=1,
                                     min_m=[round(v, 5) for v in low], max_m=[round(v, 5) for v in high])
        manifest['assets'][key] = entry
    (dest/'inventory.json').write_text(json.dumps(manifest, indent=2)+'\n', encoding='utf8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    if args.directory.exists() and any(args.directory.iterdir()):
        parser.error('choose an empty destination; existing files will not be replaced')
    build(args.directory)
