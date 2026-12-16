"""Deterministic LR-065 timber models. Reuses the adjacent LR-053 GLB writer."""
from pathlib import Path
import argparse
import hashlib
import json
import math
import random
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from build import Mesh, add, tint, scale, sub, unit, cross, TAU

BASE = 'a930c75f42c7c20c1b5058ff2200afbf2b640af3'
BARK = ('644839', '735243', '826049', '70513B', '564137', '866147')
END = ('C59664', 'CFA978', 'DBB07B', 'C99052', 'BB8D63')
BUDGETS = {
    'planks': ('Plank stack | spaced for seasoning', (1.92, .38, .65), 1400, 390),
    'gate': ('Courtyard gate | arched slats and iron', (1.30, 1.24, .10), 1300, 230),
    'ladder': ('Orchard ladder | tripod and peg joints', (.69, 1.79, .72), 950, 155),
    'trestle': ('Trestle | splayed workshop frame', (1.14, .76, .48), 630, 125),
    'billets': ('Split firewood | five staggered courses', (1.23, .48, .42), 1800, 500),
    'hurdle': ('Orchard hurdle | bound branch rails', (2.04, .98, .13), 2300, 410),
}


def billet(m, seed, x, y):
    # Split log with a curved bark side, one broad cleft and two short bevels.
    rng = random.Random(seed)
    r = rng.uniform
    w, h = r(.079, .089), r(.054, .061)
    skew = r(-.18, .18)
    flip = (-1, 1)[rng.randrange(2)]
    cx, cy = x + r(-.006, .006), y + r(-.002, .002)
    back, front = r(-.27, -.22), r(.212, .27)
    lean, cut = r(-.018, .018), r(-.009, .009)
    wood, flesh = rng.choice(BARK), rng.choice(END)
    shape = [(-.96, -.92), (.96, -.96), (1., .23), (.58, .90),
             (-.42+skew, .98), (-1., .36)]
    if m.far:
        shape = [(-.93, -.92), (.96, -.96), (.86, .88), (-.84, .92)]

    def section(sign, f):
        return [(cx + flip*u*w*f + sign*lean, cy + flip*v*h*f,
                 (front if sign == 1 else back) + u*cut*f) for u, v in shape]

    ends = [section(-1, 1), section(1, 1)]
    n = len(shape)
    for j in range(n):
        k = (j+1) % n
        face = [ends[0][j], ends[0][k], ends[1][k], ends[1][j]]
        shade = (1.08, .86, .93, .65, 1.03, .70)[j]
        m.surface(face, [(0, 1, 2), (0, 2, 3)], [tint(flesh if j == 0 else wood, shade)]*4, True)
    for sign, ring in zip((-1, 1), ends):
        # Planar end-grain: use a narrow dark perimeter, not overlapping decals.
        pts, cols, faces = ring, [tint(flesh, .88)]*n, []
        start = 0
        if not m.far:
            pts = ring + section(sign, .79)
            cols = [tint(wood, 1.06)]*n + [tint(flesh, 1.08)]*n
            for j in range(n):
                k = (j+1) % n
                faces.extend(((j, k, k+n), (j, k+n, j+n)))
            start = n
        faces.extend((start, start+i, start+i+1) for i in range(1, n-1))
        if sign < 0:
            faces = [(a, c, b) for a, b, c in faces]
        m.surface(pts, faces, cols)


def billets(m):
    for row, (count, shift) in enumerate(((8, 0), (7, 0), (6, .012), (5, .04), (3, -.055))):
        for i in range(count):
            billet(m, 61111+row*100+i, (i - (count-1)/2)*.173 + shift, .054 + row*.102)


def binding(m, x, y, radius, sign, thick):
    # Continuous diagonal lashing. Explicit closed sections avoid seam caps.
    turns = 12 if thick else 9
    rx, rz = radius + .012, .081 if thick else .071
    ry = .076 if thick else .055
    rings, cols, faces = [], [], []
    for i in range(turns):
        t = TAU*i/turns
        side = (rx*math.cos(t), sign*ry*math.cos(t), rz*math.sin(t))
        centre = add((x, y, 0), side)
        tangent = unit((-rx*math.sin(t), -sign*ry*math.sin(t), rz*math.cos(t)))
        # The loop lies in a fixed inclined plane.
        e = unit((-sign*ry, rx, 0))
        q = cross(tangent, e)
        for j in range(4):
            phi = j*TAU/4
            d = add(scale(e, math.cos(phi)), scale(q, math.sin(phi)))
            rings.append(add(centre, scale(d, .011 if thick else .0075)))
            cols.append(tint('D8B37A', (1., .89, .63, .73)[j]))
            a, b = 4*i+j, 4*i+(j+1) % 4
            c, d = (a+4) % (4*turns), (b+4) % (4*turns)
            faces.extend(((a, b, d), (a, d, c)))
    m.surface(rings, faces, cols)


def hurdle(m):
    # Eight upright poles and two uneven horizontal rails. Keep the openings at both LODs.
    def level(k, x):
        return (.335+.035*x if k == 0 else .851-.036*x) + (.018 if k else -.021)*(1-abs(x))
    for k in range(2):
        xs = (-1.106, -.56, .02, .59, 1.103) if not m.far else (-1.106, .02, 1.103)
        pts = [(x, level(k, x), .04) for x in xs]
        m.cane(pts, [.042-.006*x for x in xs], 5 if m.far else 9, ('7C5437', '987052')[k], 'DDB780')
    stalks = [(-.968, 1.21, -.032, .054), (-.727, 1.026, .064, .026),
              (-.40, 1.089, -.045, .031), (-.175, .973, .026, .023),
              (.135, 1.032, -.052, .029), (.371, 1.085, .056, .035),
              (.70, .97, -.026, .025), (.985, 1.145, .018, .053)]
    for i, (base, h, lean, radius) in enumerate(stalks):
        thick = radius > .045
        def pole(y):
            return base + lean*(y/h) + .012*math.sin(math.pi*y/h)*(1 if i % 2 else -1)
        ys = [-.012, h*.52, h] if m.far else [-.012, .31, .55, .845, h]
        m.cane([(pole(y), y, -.025) for y in ys],
               [radius*(1.16-.29*y/h) for y in ys], 5 if m.far else 8, BARK[i % len(BARK)], 'D1A36E')
        if not m.far:
            for k in range(2):
                x = pole(level(k, base))
                binding(m, x, level(k, x), radius, 1 if k == 0 else -1, thick)
            if i in (1, 4, 6):
                p = (pole(.665), .665, -.025)
                m.cane([p, add(p, (.077, .098, -.019))], [.018, .009], 5, '815B3F', 'CDA46A')


def board(m, a, b, width, depth, color, guide=(0, 0, 1), end='BE9162', seed=0):
    """Sawcut beam with chamfered edges and an axial color variation near the centre."""
    rng = random.Random(seed)
    u = unit(sub(b, a))
    v = unit(cross(guide, u))
    w = cross(u, v)
    h, d = width*.5, depth*.5
    bevel = min(.009, h*.21, d*.27)
    outline = [(-h, -d), (h, -d), (h, d), (-h, d)] if m.far else [
        (-h+bevel, -d), (h-bevel, -d), (h, -d+bevel), (h, d-bevel),
        (h-bevel, d), (-h+bevel, d), (-h, d-bevel), (-h, -d+bevel)]
    rings, colors = [], []
    for t in ([0., 1.] if m.far else [0., .41, 1.]):
        center = add(a, scale(sub(b, a), t))
        rings.append([add(center, add(scale(v, x), scale(w, y))) for x, y in outline])
        colors.append([tint(color, rng.uniform(.78, 1.13)+.17*x/h) for x, _ in outline])
    m.loft(rings, colors, hard=True, ends=end)


def planks(m):
    # Two ventilation stickers per course. Offset ends and warm sapwood edges.
    rng = random.Random(651)
    pine = ('B78A59', 'B38755', 'A1734E', 'BC925F', 'D1A571')
    for row in range(5):
        y = row*.082
        for x in (-.64, .64):
            board(m, (x, y+.016, -.37), (x, y+.016, .37), .081, .032,
                  '7D573A', guide=(0, 1, 0), seed=row)
        for j in range(4 if row < 4 else 3):
            z = (j-1.5)*.182
            a, b = rng.uniform(-1.08, -.945), rng.uniform(.932, 1.082)
            board(m, (a, y+.057, z), (b, y+.057, z), .05, .174,
                  rng.choice(pine), seed=10*row+j)


def gate(m):
    # A loose leaf, not a functioning gate. Gaps and curved shoulder survive simplification.
    for j in range(9):
        x = (j-4)*.147
        height = 1.43 - .155*(abs(j-4)/4)**2
        color = ('856143', '9A714E', 'B1855D', '96704D', '7A573F')[(j*3) % 5]
        board(m, (x, 0, -.044), (x, height, -.044), .137, .048, color, seed=17+j)
    for y in (.177, 1.075):
        board(m, (-.642, y, .007), (.642, y, .007), .113, .054, '755139')
        board(m, (-.682, y, .043), (-.294, y, .043), .044, .029 if m.far else .023, '57534B', end='48483F')
        if not m.far:
            m.cane([(-.672, y-.078, .038), (-.672, y+.078, .038)],
                   [.021, .021], 8, '46433B', '706E5C')
            for j in range(-4, 5):
                x = j*.147
                z = .053 if j < -2 else .033
                m.cane([(x, y, z), (x, y, z+.011)], [.012, .008], 6, '534839', '80705C')
    board(m, (-.565, .260, .009), (.562, .992, .009), .098, .058, 'A47C55')
    board(m, (.425, .693, .014), (.661, .693, .014), .057, .068, '57534B', end='48483F')
    if not m.far:
        m.cane([(.511, .693, .043), (.511, .693, .068)], [.017, .014], 7, '5B554B', '998464')


def ladder(m):
    # Tripod stance, splayed rails and an open, narrowing head.
    def width(y):
        return .441 - .138*y

    def depth(y):
        return .461 - .232*y

    for sign in (-1, 1):
        board(m, (sign*width(.006), .006, depth(.006)),
              (sign*width(2.08), 2.08, depth(2.08)), .065, .070, 'AB7244')
    for k in range(7):
        y = .238 + k*.256
        x = width(y)+.026
        z = depth(y)
        board(m, (-x, y, z), (x, y, z), .044, .060, 'C79E66', seed=34+k)
        if not m.far:
            for side in (-1, 1):
                m.cane([(side*width(y), y, z+.027), (side*width(y), y, z+.043)],
                       [.011, .009], 6, '614733', '735541')
    board(m, (-.19, 1.982, 0), (.19, 1.982, 0), .092, .098, '835637')
    board(m, (0, .008, -.478), (0, 1.982, -.039), .074, .081, '805537')


def trestle(m):
    # Four raked legs, cross-ties, longitudinal stretcher and a pale replaceable cap.
    board(m, (-.686, .753, 0), (.686, .753, 0), .122, .145, '805D43')
    board(m, (-.698, .823, 0), (.698, .823, 0), .027, .159, 'C9A26B')
    for side in (-1, 1):
        for sign in (-1, 1):
            board(m, (.497*side, .008, .285*sign), (.448*side, .741, .046*sign),
                  .088, .083, '956642', seed=38+side+sign)
        x = .509*side
        board(m, (x, .343, -.232), (x, .343, .232), .081, .053, 'BE9360', guide=(1, 0, 0))
        if not m.far:
            for z in (-.175, .175):
                m.cane([(x, .343, z), (x+.036*side, .343, z)], [.019, .013], 7, '70523C', '765134')
            m.cane([(.408*side, .753, 0), (.408*side, .846, 0)], [.016, .013], 8, '684F3D', '644635')
    board(m, (-.553, .402, 0), (.551, .402, 0), .071, .085, 'A3724E')


def create(dest):
    dest.mkdir(parents=True, exist_ok=True)
    inventory = dict(base=BASE, units='metres', up='+Y', origin='ground / footprint centre',
                     license='CC0-1.0', source='docs/evidence/lr053-rural-assets/asset-pack/lr061/timber/timber.py',
                     assets={})
    for model in (billets, hurdle, planks, gate, ladder, trestle):
        key = model.__name__
        name, box, near, far = BUDGETS[key]
        proxy = dict(kind='box', center_m=[0, box[1]/2, 0], size_m=box)
        entry = inventory['assets'][key] = dict(label=name, proxy_hint=proxy, lod={})
        for quality, cap in [('near', near), ('far', far)]:
            mesh = Mesh(quality == 'far')
            model(mesh)
            # Weld coincident hard corners only when all emitted attributes match.
            vertices = dict.fromkeys(mesh.vertices)
            unique = {v: i for i, v in enumerate(vertices)}
            mesh.triangles = [tuple(unique[mesh.vertices[i]] for i in tri) for tri in mesh.triangles]
            mesh.vertices = list(unique)
            file = f'{key}_{quality}.glb'
            data, low, high = mesh.export(file[:-4])
            if len(mesh.triangles) > cap:
                raise ValueError(f'{file} triangle budget: {len(mesh.triangles)} > {cap}')
            (dest/file).write_bytes(data)
            entry['lod'][quality] = dict(file=file, bytes=len(data), sha256=hashlib.sha256(data).hexdigest(),
                                         vertices=len(mesh.vertices), triangles=len(mesh.triangles),
                                         triangle_cap=cap, material_slots=1,
                                         min_m=[round(v, 5) for v in low], max_m=[round(v, 5) for v in high])
    (dest/'inventory.json').write_text(json.dumps(inventory, indent=2)+'\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('destination', type=Path)
    args = parser.parse_args()
    if args.destination.exists() and any(args.destination.iterdir()):
        parser.error('choose an empty destination')
    create(args.destination)
