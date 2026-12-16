"""LR-073: generate original irrigation and garden props into an empty directory."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from build import Mesh, TAU, add, at, cross, scale, sub, tint, unit

BASE = 'bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c'
WOOD, LIGHT, DARK = 'A67041', 'D4A163', '73452F'
IRON, STEEL, RUST, BRASS = '4F5552', '8B9690', 'AD5734', 'D7A95D'
BLUE, TEAL, GREEN, LINEN = '33616A', '478584', '486C55', 'E4BE84'
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
LIMITS = {
    'turnout': ('Canal turnout | Lift board in guides', 1200, 300),
    'standpipe': ('Standpipe | Wheel and outlet', 1900, 440),
    'coil': ('Water line | Spiral with brass union', 2000, 490),
    'watering': ('Watering can | Rolled lip and rose', 1900, 420),
    'rake': ('Garden rake | Ten bent teeth', 1350, 320),
    'nursery': ('Nursery flat | Ten shoots, twelve cells', 2300, 510),
    'trellis': ('Vine trellis | Tied double Y frame', 1900, 460),
    'sieve': ('Grading sieve | Riveted wood hoop', 2200, 500),
}


def rod(m, a, b, r, color, n=8, distant=4, end=None, r2=None):
    m.cane([a, b], [r, r if r2 is None else r2], distant if m.far else n, color, end or color)


def loop(m, center, axis, guide, radius, section, color, count, hard=True):
    """Sweep a closed polygon about an axis. Section is (radius delta, height, shade)."""
    side = cross(axis, guide)
    points, colors, faces = [], [], []
    size = len(section)
    for i in range(count):
        t = TAU*i/count
        radial = add(scale(guide, math.cos(t)), scale(side, math.sin(t)))
        for j, (dr, h, light) in enumerate(section):
            points.append(add(center, add(scale(radial, radius+dr), scale(axis, h))))
            colors.append(tint(color, light*(.96+.04*math.sin(3*t))))
            a, b = size*i+j, size*i+(j+1) % size
            c, d = (a+size) % (count*size), (b+size) % (count*size)
            faces.extend(((a, c, d), (a, d, b)))
    m.surface(points, faces, colors, hard=hard)


def rim(m, center, radius, half, color, n, axis=Y, guide=X):
    # Rounded hexagonal bead for hand wheels, brass collars, binding and rolled lips.
    sides = 4 if m.far else 6
    section = [(half*math.cos(TAU*j/sides), half*math.sin(TAU*j/sides),
                .91 + .16*math.sin(TAU*j/sides)) for j in range(sides)]
    loop(m, center, axis, guide, radius, section, color, n, hard=False)


def turnout(m):
    # A raised check-board, not a house gate. Flow direction along local Z.
    mineral, face = 'A69B84', 'C0B59C'
    m.box((0, .056, 0), (1.29, .112, .54), mineral)
    for s in (-1, 1):
        x = s*.524
        m.box((x, .337, -.014), (.23, .48, .50), face)
        if not m.far:
            m.box((x, .576, -.014), (.246, .044, .517), mineral)
        m.box((s*.419, .511, 0), (.059, .824, .12), BLUE)
        if not m.far:
            for front in (-1, 1):
                m.box((s*.4, .506, front*.045), (.074, .819, .024), TEAL)
            for y in (.679, .842):
                rod(m, (s*.418, y, .05), (s*.418, y, .075), .014, STEEL, 6)
    m.box((0, .899, 0), (.941, .073, .139), BLUE)
    if m.far:
        m.box((0, .422, 0), (.804, .451, .059), '996535')
        for x in (-.269, .269):
            m.box((x, .424, .036), (.046, .439, .017), IRON)
    else:
        for row, c in enumerate((DARK, '926039', WOOD, 'BE8B52')):
            m.box((0, .252+row*.113, 0), (.8, .112, .062), c)
        for x in (-.269, .269):
            m.box((x, .424, .037), (.046, .439, .017), IRON)
            for y in (.252, .365, .478, .591):
                rod(m, (x, y, .044), (x, y, .056), .011, STEEL, 6)
        m.box((0, .64, .014), (.17, .081, .048), RUST)
        m.box((0, .934, 0), (.13, .052, .116), STEEL)
    rod(m, (0, .617, 0), (0, 1.085, 0), .0225, IRON)
    rod(m, (-.17, 1.078, 0), (.17, 1.078, 0), .023, RUST, 9)
    if not m.far:
        for s in (-1, 1):
            rod(m, (s*.11, 1.078, 0), (s*.176, 1.078, 0), .027, DARK)


def standpipe(m):
    # High-contrast rim and four spokes remain legible in both tiers.
    m.box((0, .049, 0), (.395, .098, .354), 'AD9D81')
    rod(m, (0, .076, 0), (0, .678, 0), .075, BLUE, 16, 8)
    rod(m, (0, .51, 0), (.245, .51, 0), .058, TEAL, 14, 8)
    rod(m, (.197, .51, 0), (.253, .51, 0), .08, IRON, 14, 8)
    rod(m, (.25, .51, 0), (.256, .51, 0), .049, '302F29', 14, 8)
    rod(m, (0, .648, 0), (0, .695, 0), .098, TEAL, 14, 8)
    rod(m, (0, .688, 0), (0, .801, 0), .021, BRASS)
    rim(m, (0, .788, 0), .136, .012, RUST, 12 if m.far else 22)
    for v in (X, Z):
        rod(m, add((0, .788, 0), scale(v, -.135)), add((0, .788, 0), scale(v, .135)), .009, RUST)
    rod(m, (0, .096, 0), (0, .132, 0), .124, IRON, 14, 6)
    if m.far:
        return
    rod(m, (0, .695, 0), (0, .724, 0), .046, IRON, 12, r2=.035)
    rod(m, (0, .773, 0), (0, .813, 0), .032, BRASS, 6)
    for h in (.222, .596):
        rim(m, (0, h, 0), .076, .006, TEAL, 12)
    for j in range(6):
        x, z = .10*math.cos(j*TAU/6), .10*math.sin(j*TAU/6)
        rod(m, (x, .127, z), (x, .147, z), .011, STEEL, 6)
        rod(m, (.246, .51+x*.63, z*.63), (.262, .51+x*.63, z*.63), .009, STEEL, 6)


def coil(m):
    # A single, continuous growing spiral. Parallel transport in Mesh.cane
    # preserves the hose cross section from one turn into the next.
    count = 45 if m.far else 102
    pts = []
    for i in range(count+1):
        t = i/count
        a = TAU*(3*t - .25)
        r = .17 + .114*t
        pts.append((r*math.cos(a), .021, r*math.sin(a)))
    pts += [(.126, .021, -.294), (.206, .031, -.266), (.252, .031, -.229)]
    m.cane(pts, [.017]*len(pts), 4 if m.far else 7, GREEN, DARK)
    tip = pts[-1]
    forward = unit(sub(tip, pts[-2]))
    def collar(a, b, radius, color):
        rod(m, add(tip, scale(forward, a)), add(tip, scale(forward, b)), radius, color, 10)
    collar(-.007, .065, .029 if m.far else .026, BRASS)
    if m.far:
        collar(.062, .066, .015, DARK)
        for x in (-.226, .226):
            m.box((x, .039, 0), (.15, .011, .029), LINEN)
    else:
        collar(.002, .018, .029, IRON)
        collar(.045, .058, .03, LIGHT)
        collar(.064, .067, .014, DARK)
        for s in (-1, 1):
            m.box((s*.226, .04, 0), (.15, .008, .03), LINEN)
            for r in (.151, .302):
                m.box((s*r, .023, 0), (.008, .044, .03), WOOD)


def watering(m):
    n = 8 if m.far else 18
    # Hollow body with a recessed floor: retain negative space in the far silhouette.
    loop(m, (0, 0, 0), Y, X, 0,
         [(.119, .002, .37), (.127, .002, .78), (.115, .238, 1.12), (.107, .238, .69)], TEAL, n)
    rod(m, (0, 0, 0), (0, .012, 0), .123, BLUE, n, n, end='304B47')
    a, b = (.084, .066, 0), (.342, .237, 0)
    rod(m, a, b, .041, TEAL, 12, 6, r2=.017)
    rod(m, (.331, .23, 0), (.373, .258, 0), .016, BRASS, 14, 6, r2=.051)
    # Two handles; do not replace the open contours with a filled sheet.
    for arc in [[(-.112, .224, 0), (-.086, .305, 0), (-.052, .34, 0), (.052, .34, 0),
                 (.086, .305, 0), (.112, .224, 0)],
                [(-.106, .206, 0), (-.177, .205, 0), (-.207, .165, 0), (-.209, .091, 0),
                 (-.174, .054, 0), (-.105, .056, 0)]]:
        m.cane(arc, [.012]*len(arc), 4 if m.far else 8, BLUE, BLUE)
    if m.far:
        rod(m, (-.055, .34, 0), (.055, .34, 0), .015, LIGHT)
    else:
        for h, r, c in ((.012, .127, BLUE), (.051, .126, TEAL), (.193, .118, TEAL),
                        (.238, .111, LINEN)):
            rim(m, (0, h, 0), r, .0055, c, n)
        rod(m, (-.057, .34, 0), (.057, .34, 0), .0148, LIGHT)
        rod(m, (.089, .213, 0), (.248, .174, 0), .006, BLUE)
        u = unit((.042, .028, 0))
        for i in range(9):
            t = TAU*i/9
            offset = add(scale(Z, .034*math.cos(t)), scale(cross(Z, u), .034*math.sin(t)))
            p = add((.373, .258, 0), offset)
            rod(m, add(p, scale(u, -.003)), add(p, scale(u, .001)), .0033, DARK, 5)


def rake(m):
    # Lean the shaft back; the teeth sit on the ground (place against a wall).
    a, b = (0, .085, .006), (.032, 1.485, -.215)
    rod(m, a, b, .02, LIGHT, 10, 5, end=WOOD, r2=.016)
    m.box((0, .091, 0), (.464, .038, .036), IRON)
    for i in range(10):
        x = (i-4.5)*.047
        if m.far:
            rod(m, (x, .092, 0), (x, .003, .037), .0095, IRON, distant=4, r2=.007)
        else:
            m.cane([(x, .088, 0), (x, .043, .011), (x, .0025, .037)],
                   [.0105, .009, .0068], 7, IRON, STEEL)
    for s in (-1, 1):
        rod(m, (s*.163, .092, .003), at(a, b, .10), .0075, IRON)
    rod(m, a, at(a, b, .13), .025, BLUE, 10, r2=.0215)
    rod(m, at(a, b, .89), at(a, b, 1.001), .02, DARK)
    if not m.far:
        for h in (.135, .88, .91, .977):
            rod(m, at(a, b, h), at(a, b, h+.009), .022, RUST)


def nursery(m):
    # Three by four cells set into a reusable rim. Uneven germination, no cloned crowns.
    m.box((0, .029, 0), (.465, .058, .345), '3A4A42')
    m.box((0, .062, 0), (.494, .016, .37), GREEN)
    m.box((0, .071, 0), (.466, .006, .342), '69432E')
    for i in range(12):
        x, z = (i % 4 - 1.5)*.114, (i//4-1)*.112
        h = .119 + .018*math.cos(i*1.1)
        if not m.far:
            rod(m, (x, .07, z), (x, .079, z), .051, '372D25', 8)
            rod(m, (x, .075, z), (x, .082, z), .043, '845438', 8)
        if i in (2, 9):
            continue
        color = ('74943C', '88A649', '578347', '91A84B')[i % 4]
        if m.far:
            rod(m, (x, .07, z), (x, h, z), .005, GREEN, distant=3)
            for j in range(2):
                t = i*.89 + j*math.pi
                p = (x+.02*math.cos(t), h+.004*j, z+.02*math.sin(t))
                m.tuft(p, (.033, .015, .025), color, 71*i+j, 4, tilt=.28, spin=t, rough=.09)
        else:
            rod(m, (x, .077, z), (x, h, z), .0038, GREEN, 5)
            for j in range(3):
                t = i*.89 + j*TAU/3
                p = (x+.021*math.cos(t), h+.006*j, z+.021*math.sin(t))
                m.tuft(p, (.032, .011, .017), color, 31*i+j, 5,
                       tilt=.28, spin=t, rough=.1, hard=False)


def trellis(m):
    # Twin Y-wire training row, not the timber pack's flat hurdle.
    for side in (-1, 1):
        x = 1.02*side
        rod(m, (x, 0, 0), (x, 1.39, 0), .064, WOOD, 9, 5, end=LIGHT, r2=.052)
        for s in (-1, 1):
            p = (x, 1.25, 0)
            q = (x, 1.96, .54*s)
            rod(m, p, q, .04, WOOD, 8, 4, end=LIGHT, r2=.035)
            if not m.far:
                for t in (.57, .91):
                    rod(m, at(p, q, t-.025), at(p, q, t+.025), .044, LINEN, 8)
        rod(m, (x, 1.72, -.37), (x, 1.72, .37), .027, DARK)
        if not m.far:
            for h in (.56, .99, 1.255, 1.30):
                rod(m, (x, h, 0), (x, h+.033, 0), .068, LINEN, 9)
            rod(m, (x, .001, 0), (x, .19, 0), .069, '625343', 9)
    for y, z in ((.576, 0), (1.006, 0), (1.655, .308), (1.655, -.308),
                 (1.896, .491), (1.896, -.491)):
        pts = [(-1.04, y, z), (0, y-.033, z), (1.04, y, z)]
        m.cane(pts, [.0075]*3, 3 if m.far else 6, IRON, IRON)


def sieve(m):
    # A wooden hoop with a recessed, visibly open grading grid and copper seam straps.
    count = 12 if m.far else 28
    loop(m, (0, 0, 0), Y, X, .262,
         [(-.01, 0, .55), (.01, 0, .73), (.01, .11, 1.17), (-.01, .11, .98)], LIGHT, count)
    for j in range(-5, 6):
        d = j*.043
        length = math.sqrt(.257**2 - d**2)
        for u, v, h in ((X, Z, .018), (Z, X, .026)):
            c = add(scale(Y, h), scale(u, d))
            a, b = sub(c, scale(v, length)), add(c, scale(v, length))
            if m.far:
                size = (.009, .008, 2*length) if u == X else (2*length, .008, .009)
                m.box(c, size, WOOD)
            else:
                rod(m, a, b, .005, WOOD, 7)
    if not m.far:
        for y in (.017, .09):
            rim(m, (0, y, 0), .273, .004, DARK, count)
        for s in (-1, 1):
            m.box((0, .055, s*.271), (.05, .108, .009), RUST)
            for h in (.031, .078):
                rod(m, (0, h, s*.27), (0, h, s*.282), .0065, BRASS, 6)


def build(dest):
    if dest.exists() and any(dest.iterdir()):
        raise ValueError('use an empty output directory')
    dest.mkdir(parents=True, exist_ok=True)
    inv = dict(base=BASE, license='CC0-1.0', units='metres', up='+Y',
               source='docs/evidence/lr053-rural-assets/asset-pack/lr073/utility/make_utility.py',
               origin='ground under primary support or footprint', assets={})
    for author in (turnout, standpipe, coil, watering, rake, nursery, trellis, sieve):
        key = author.__name__
        label, near_cap, far_cap = LIMITS[key]
        asset = inv['assets'][key] = dict(label=label, proxy_hint=None, lod={})
        for tier, cap in [('near', near_cap), ('far', far_cap)]:
            m = Mesh(tier == 'far')
            author(m)
            # Snap to contact while preserving the same horizontal pivot.
            base = min(p[1] for p, _, _ in m.vertices)
            verts = [(sub(p, (0, base, 0)), n, c) for p, n, c in m.vertices]
            vertex_ids = {v: i for i, v in enumerate(dict.fromkeys(verts))}
            m.triangles = [tuple(vertex_ids[verts[i]] for i in tri) for tri in m.triangles]
            m.vertices = list(vertex_ids)
            name = key+'_'+tier
            data, lo, hi = m.export(name)
            if len(m.triangles) > cap:
                raise ValueError(f'{name}: {len(m.triangles)} > {cap}')
            (dest/(name+'.glb')).write_bytes(data)
            asset['lod'][tier] = dict(file=name+'.glb', bytes=len(data), sha256=hashlib.sha256(data).hexdigest(),
                                      vertices=len(m.vertices), triangles=len(m.triangles), triangle_cap=cap,
                                      material_slots=1, min_m=[round(i, 6) for i in lo], max_m=[round(i, 6) for i in hi])
    (dest/'inventory.json').write_text(json.dumps(inv, indent=2)+'\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('destination', type=Path)
    build(parser.parse_args().destination)
