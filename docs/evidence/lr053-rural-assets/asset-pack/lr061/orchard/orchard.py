"""Static companion orchard trees for OROM. Python 3, stdlib; pass an empty output folder."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from build import Mesh, add, at, radial, tint, TAU

BASE = 'a930c75f42c7c20c1b5058ff2200afbf2b640af3'


def leaf(m, base, angle, length, width, drop, shade):
    """Thin, closed blade, central ridge above a cupped heart and pointed tip."""
    centre = add(base, radial(angle, length*.43, drop*.35))
    top = add(centre, (0, .34*width, 0))
    belly = add(centre, (0, -.16*width, 0))
    tip = add(base, radial(angle, length, drop))
    right = add(centre, radial(angle+math.pi/2, width, -.05*width))
    left = add(centre, radial(angle-math.pi/2, width*.81, .05*width))
    pts = [base, right, tip, left, top, belly]
    faces = []
    for i in range(4):
        faces.extend([(i, (i+1)%4, 4), ((i+1)%4, i, 5)])
    m.surface(pts, faces, [tint(shade, x) for x in (.70, .91, 1.16, .98, 1.24, .49)])


def shoot(m, p, angle, r, i, mulberry):
    """The same spatial anchor and core seed at both LODs. Coarsen the
    envelope, not the tree's branching pattern. Slender sprays stay near only."""
    green = (('48763F', '6B8D47', '467149', '608D50', '769E52') if mulberry
             else ('78A94D', '9FAF43', '88AA3E', '8FB652', '75983F'))
    body = green[(i*13+1)%5]
    y = r * (.81 if mulberry else 1.32)
    tilt = -.14 if mulberry else .34
    k = 1.137 if m.far else 1.
    m.tuft(p, (k*r, y*(1.04 if m.far else 1), k*.89*r), body, 141*i+3,
           6 if m.far else 9, tilt, angle, .132, hard=False)
    if m.far:
        return
    # Alternate halo sprays. The exterior leaves are closed on both faces;
    # they remain visible from below without alpha sorting or double siding.
    for j in range(5):
        a = angle + j*TAU/5 + .22*math.sin(i+j)
        h = (-.40, .44, -.08, .37, -.28)[j]
        pos = add(p, radial(a, r*(.72+.09*math.sin(i*3+j)), h*y))
        shade = green[(2*i+3*j)%5]
        if not mulberry or j % 2:
            m.cane([p, pos], [r*.022, r*.013], 3, '7E5A38')
        m.tuft(pos, (.47*r, .46*y, .44*r), shade, i*47+j, 5,
               -.33 if mulberry else .23, a, .19, hard=False)
        for side in (-1, 1):
            start = add(pos, radial(a+.5*side, .24*r, .08*y*side))
            leaf(m, start, a+.61*side, .41*r, .159*r,
                 (-.24 if mulberry else .19*side)*r, ('8DAD56' if mulberry else 'C4CC59'))
        if mulberry and j == 0 and i % 2:
            # Two pendant fruit clusters, deliberately oversized for readability.
            for b in (-1, 1):
                end = add(pos, radial(a+.23*b, .27*r, -.56*y+.037*b))
                m.cane([pos, end], [.011, .005], 3, '7D5C3A')
                m.tuft(end, (.041, .076, .038), '7C334C' if b == -1 else 'A94F55',
                       31*i+b, 5, .1, a, .12, hard=False)


def training_apricot(m):
    # Three offset main scaffolds open over a high, deliberately clear stem.
    stem = '8B583D'
    m.cane([(0, 0, 0), (0, .11, 0), (.013, .84, .012), (-.017, 1.47, .008), (.003, 2.37, .006)],
           [.119, .094, .078, .069, .052], 5 if m.far else 9, stem, 'BD9261')
    for j, (a, reach, height) in enumerate(((.26, .86, 1.70), (2.50, .79, 1.99),
                                            (4.35, .93, 1.83))):
        start = (.005, 2.21+.064*j, .009)
        knee = radial(a-.18, reach*.39, 2.55+.071*j)
        node = radial(a+.065, reach*.67, 1.74+height*.66)
        m.cane([start, knee, node], [.047, .03, .023], 4 if m.far else 7, stem)
        if not m.far:
            cut = add(knee, radial(a-.96, .092, .072))
            m.cane([knee, cut], [.023, .018], 6, '7F5039', 'DFB177')
        for u, (turn, distance, lift, size) in enumerate((
                (-.44, 1.02, .06, .323), (.41, 1.22, -.21, .29),
                (.04, .74, .27, .30), (.73, .66, -.50, .215))):
            phi = a+turn
            end = radial(phi, reach*distance, 1.74+height+lift)
            root = knee if u == 3 else node
            elbow = add(at(root, end, .57), radial(phi+.45, .063, -.05))
            if m.far:
                m.cane([root, end], [.022, .009], 3, stem)
            else:
                m.cane([root, elbow, end], [.024, .016, .006], 5, stem)
                # Sparse bright leaves along the still visible training shoot.
                for q in (-1, 1):
                    where = at(root, elbow, .77+.12*q)
                    leaf(m, where, phi+1.25*q, .129, .046, .065, '98AE48')
            shoot(m, end, phi, size, 4*j+u, False)


def courtyard_mulberry(m):
    # Unequal root flares and an old dogleg trunk. Crown carried by five arms
    # at staggered heights, with a low skirt around the two taller leaders.
    bark = '645043'
    m.cane([(0, -.004, 0), (0, .18, 0), (.107, .79, -.03), (-.102, 1.48, -.009), (-.074, 2.37, .02),
            (-.04, 2.89, .061)], [.485, .354, .263, .273, .262, .28], 7 if m.far else 12, bark)
    if not m.far:
        for j in range(7):
            a = j*TAU/7+.21
            m.cane([(.066, .59, -.02), radial(a, .39, .148),
                    radial(a+.098, .63+.083*math.cos(j), .019)],
                   [.124, .095, .029], 6, '635043')
    for j, (a, span, y) in enumerate(((.41, 2.22, 3.30), (1.90, 1.95, 3.83),
                                     (3.14, 2.17, 3.07), (4.21, 1.86, 3.61),
                                     (5.40, 2.09, 3.34))):
        root = (-.06, 2.41+.103*j, .02)
        crook = radial(a+.13, span*.39, 3.17+.17*math.sin(j))
        joint = radial(a-.085, span*.68, .95+y*.83)
        m.cane([root, crook, joint], [.208, .145, .086], 5 if m.far else 9, bark)
        if not m.far:
            m.cane([crook, add(crook, radial(a-.91, .245, .096))],
                   [.085, .059], 8, bark, 'BE9363')
        for u, (turn, distance, lift, size) in enumerate((
                 (.33, 1.06, -.21, 1.03), (-.32, .98, .21, .98),
                 (.07, .69, .93, 1.17), (.64, .32, 1.31, 1.02))):
            phi = a+turn
            centre = radial(phi, span*distance, .95+y+lift+.11*math.sin(j+u))
            node = crook if u == 3 else joint
            middle = add(at(node, centre, .52), radial(phi-.58, .19, .127))
            if m.far:
                m.cane([node, centre], [.09, .032], 4, bark)
            else:
                m.cane([node, middle, centre], [.092, .053, .021], 6, bark)
            shoot(m, centre, phi, size, 4*j+u+12, True)


# The following six forms share only bark and crown primitives. Branch layout
# is authored separately in metres, not a uniform rescale of one master tree.
def limb(m, points, radii, bark, slim=False):
    m.cane(points, radii, (3 if slim else 5) if m.far else (5 if slim else 8), bark)


def tuft(m, p, angle, size, seed, palette, lean=0., hanging=False):
    x, y, z = size
    tone = palette[seed % len(palette)]
    # Wide levels preserve the lower crown lip at a distance.
    pad = 1.081 if m.far else 1.
    m.tuft(p, (x*pad, y*pad, z*pad), tone, seed, 6 if m.far else 8,
           lean, angle, .14, hard=False)
    if m.far:
        return
    for k in range(4):
        a = angle + TAU*k/4
        h = (.37, -.26, .45, -.18)[k]
        center = add(p, radial(a, .76*(x if k%2 == 0 else z), h*y))
        col = palette[(seed+k+1) % len(palette)]
        m.tuft(center, (.405*x, y*(.64 if hanging else .49), .405*z),
               col, seed*91+k, 4, -.35 if hanging else .09, angle, .14, hard=False)
        if (k+seed) % 2 == 0:
            r = min(x, z)
            leaf(m, center, a, .58*r, .16*r, (-.73 if hanging else .18)*y, col)


def harvest(m, center, angle, drop, kind, i):
    """Fruit with attached pedicels; spring uses a folded petal spray instead."""
    if m.far:
        return
    if kind == 'bloom':
        for k in range(3):
            a = angle+1.56*k
            end = add(center, radial(a, drop*.89, (.31-.45*k)*drop))
            m.cane([center, end], [.008, .004], 3, '846040')
            m.tuft(end, (.113, .068, .104), ('FBE9DF', 'F5A4AC', 'FDD7D1')[k],
                   i+k, 5, .32, a, .08, hard=False)
        return
    # Bent fruiting spur terminating in a short vertical stalk. Vary the
    # reach so the fruit do not form a row of identical hanging ornaments.
    spur = add(center, radial(angle, drop*(.55+.054*math.cos(i)), -drop*.706))
    end = add(spur, (.009*math.sin(i), -.119-.021*math.cos(i), 0.))
    m.cane([center, spur], [.022, .012], 4, '735037')
    m.cane([spur, end], [.009, .005], 3, '83643E')
    leaf(m, spur, angle+.72, .133, .047, .047, '839739')
    if kind == 'pear':
        m.tuft(end, (.071, .086, .069), 'E5C758', i, 5, .12, angle, .076, hard=False)
        m.tuft(add(end, (0., .061, 0.)), (.046, .074, .044), 'BFBA42', i+17, 4,
               .11, angle, .07, hard=False)
    elif kind == 'pomegranate':
        m.tuft(end, (.088, .091, .086), 'C64234', i, 6, .12, angle, .066, hard=False)
        m.cane([add(end, (0., -.066, 0.)), add(end, (0., -.108, 0.))],
               [.017, .031], 5, '8E2E22')
    else:
        m.tuft(end, (.072, .066, .071), ('CA3931', 'F27840', 'BD2635')[i%3],
               i, 6, .10, angle, .076, hard=False)


def apple(m, spring=False):
    # A low spreading, fruit-weighted first whorl. Two tall shoots off the
    # cranked central leader leave a window over the front scaffold.
    bark = '73503B'
    colors = ('B58D84', 'D9A4A1', 'F5C6BC', 'DFA7A6') if spring else (
        '728B32', '8FA13D', '759841', '72933C')
    limb(m, [(0, .002, 0), (0, .17, .01), (-.09, .81, .047), (.11, 1.34, -.114),
             (.23, 2.48, .067)], [.184, .136, .112, .092, .038], bark)
    for j, (a, r, y) in enumerate(((.37, 1.62, 1.96), (1.75, 1.74, 1.84),
                                   (3.32, 1.49, 2.08), (4.61, 1.57, 1.77),
                                   (5.53, 1.28, 2.31))):
        root = at((-.09, .81, .047), (.11, 1.34, -.114), .13+.19*j)
        knuckle = radial(a+.16, r*.61, .86*y)
        limb(m, [root, radial(a-.13, r*.31, 1.34+.073*j), knuckle], [.081, .06, .035], bark)
        for k, (side, spread, rise) in enumerate(((-.22, 1., 0), (.39, .71, .41))):
            phi = a+side
            center = radial(phi, r*spread, y+rise)
            limb(m, [knuckle, center], [.037, .018], bark, True)
            size = .758 if not spring else .62
            tuft(m, center, phi, (size, .71*size, .81*size), 111+j*3+k, colors, -.18)
            for v in (-1, 1):
                harvest(m, center, phi+.73*v, size*.86, 'bloom' if spring else 'apple', 5*j+k+v)
    for i in range(2):
        end = radial(3.12*i+.11, .532, 2.86+.253*i)
        limb(m, [(.23, 2.48, .067), end], [.046, .021], bark, True)
        tuft(m, end, 2.83*i, (.88, .57, .73), i+140, colors, .25)


def orchard_apple(m):
    apple(m)


def spring_apple(m):
    apple(m, True)


def leader_pear(m):
    bark = '896248'
    colors = ('5F9034', '94A737', '739543', '629044')
    axis = [(0, 0, 0), (0, .14, 0), (.02, 1.19, -.06), (-.11, 2.76, .12), (.079, 4.23, 0)]
    limb(m, axis, [.161, .116, .11, .063, .022], bark)
    for j in range(13):
        # A conical spiral of increasingly shorter ascending limbs.
        level = .06 + 1.72*j/12
        i = int(level)
        node = at(axis[2+i], axis[3+i], level-i)
        phi = 2.39996*j + .48
        r = 1.25 - .073*j
        end = radial(phi, r, node[1]+.80+.16*math.sin(j*1.8))
        limb(m, [node, radial(phi-.25, .58*r, node[1]+.25), end],
             [.055-.002*j, .036, .012], bark, True)
        tuft(m, end, phi, (.586-.017*j, .794-.012*j, .511-.009*j),
             j+220, colors, .46)
        if j < 10:
            harvest(m, end, phi, .82, 'pear', j)
    tuft(m, axis[-1], .15, (.46, .94, .45), 240, colors)


def split_pomegranate(m):
    # Multiple curved stems sprung from a single low stool; keep off paths.
    colors = ('54763C', '638439', '7C942F', '8A9A3B')
    for j, (a, r, y) in enumerate(((.37, 1.06, 1.54), (1.43, .97, 1.82),
                                   (2.32, .84, 1.37), (3.43, 1.04, 1.99),
                                   (4.57, .85, 1.51), (5.81, .78, 1.67),
                                   (.08, .24, 2.13))):
        root = radial(a, .116, .001)
        elbow = radial(a+.19, r*.45, y*.39)
        fork = radial(a-.12, r*.89, y*.68)
        bark = '936347' if j%2 else '7B543F'
        limb(m, [root, elbow, fork], [.063, .046, .031], bark)
        for u, (side, span, rise) in enumerate(((.14, 1., 0.), (-.45, .69, -.16))):
            phi = a+side
            tip = radial(phi, span*r, y+rise)
            limb(m, [fork, tip], [.027, .014], bark, True)
            tuft(m, tip, phi, (.425, .548, .399), 331+2*j+u, colors, .10)
            harvest(m, tip, phi+.17, .524, 'pomegranate', j*2+u)


def old_walnut(m):
    # Massive high bifurcation, lateral fans, broad connected upper dome.
    bark = '796B58'
    colors = ('476837', '658048', '527B3E', '729346')
    limb(m, [(0, .001, 0), (0, .33, 0), (.06, 1.40, -.02), (.0, 2.71, .04)],
         [.58, .445, .376, .34], bark)
    for i in range(2):
        phi = .37+i*math.pi
        shoulder = radial(phi, 1.59, 3.42+i*.46)
        end = radial(phi-.21, 1.31, 5.63+i*.49)
        limb(m, [(.0, 2.49, .04), shoulder, end], [.28, .205, .091], bark)
        tuft(m, end, phi, (1.94, 1.64, 1.76), 473+i, colors)
        for j in range(5):
            a = phi-1.35+.65*j
            rr = 2.66+.31*math.sin(2.1*j+.89*i)
            target = radial(a, rr, 4.57+.47*math.cos(j*2.23+i))
            elbow = add(at(shoulder, target, .52), radial(a+.44, .59, .201))
            limb(m, [shoulder, elbow, target], [.145, .081, .056], bark)
            tuft(m, target, a, (1.67, 1.22, 1.58), 480+5*i+j, colors, .08)
            if j % 2 == 0:
                tip = add(target, radial(a-.29, -.78, 1.42))
                limb(m, [elbow, tip], [.079, .031], bark, True)
                tuft(m, tip, a, (1.42, 1.17, 1.42), 520+5*i+j, colors, -.18)


def poplar(m, autumn=False):
    # Tightly fastigiate branches run almost parallel with the leading stem.
    colors = ('B48628', 'DC9D33', 'E9B638', 'C88724') if autumn else (
        '779135', '9DB63F', '718E32', '8DA849')
    bark = '938A72'
    axis = [(0, .004, 0), (0, .47, 0), (.041, 2.54, -.048),
            (-.113, 5.13, .071), (.117, 8.31, .14), (.19, 9.56, .106)]
    limb(m, axis, [.26, .191, .158, .11, .069, .031], bark)
    for j in range(15):
        phase = 2.58*j/14
        k = int(phase)
        root = at(axis[2+k], axis[3+k], phase-k)
        phi = 2.39996*j+.45
        r = .729+.15*math.sin(j*.41)-.026*j
        end = add(root, radial(phi, r, 1.43+.22*math.cos(j*.721)))
        limb(m, [root, add(root, radial(phi+.19, r*.74, .61)), end],
             [.058, .033, .013], bark, True)
        w = .71 if not autumn else .625
        tuft(m, end, phi, (w*r, 1.31-.018*j, .648-.017*j), 635+j, colors, .48)
    tuft(m, axis[-1], .44, (.46, 1.08, .47), 682, colors)


def lane_poplar(m):
    poplar(m)


def autumn_poplar(m):
    poplar(m, True)


def bank_willow(m):
    # Off-axis base at a bank. The hanging fans meet a high bent framework,
    # not the ground. This is a fictional shade form, not a specified cultivar.
    colors = ('839854', '93A563', '77934E', '62885A', '86A06D')
    bark = '67513C'
    limb(m, [(0, -.005, 0), (0, .19, 0), (.23, 1.41, -.06), (.76, 2.14, .071)],
         [.38, .319, .248, .226], bark)
    for j in range(6):
        phi = .73 + TAU*j/6
        bend = add((.76, 2.14, .071), radial(phi-.16, 1.18, 1.57+.268*math.sin(j)))
        limb(m, [(.70, 2.07, .053), bend], [.159, .092], bark)
        tuft(m, bend, phi, (1.42, .894, 1.18), 702+j, colors, -.24)
        for i in range(2):
            a = phi+(-.23 if i else .23)
            hook = add(bend, radial(a, 1.071, -.385+.174*math.sin(j*3+i)))
            end = add(hook, radial(a, .36, -1.14-.37*math.sin(j+i)))
            limb(m, [bend, hook, end], [.081, .043, .012], bark, True)
            tuft(m, end, a, (.621, 1.492, .733), 724+2*j+i, colors, -.83, True)
    tuft(m, (.76, 3.88, .071), .87, (1.85, 1.08, 1.56), 760, colors)


TREES = (
    (training_apricot, 'Young apricot | high trained fork', (.26, 2.15, .26), 4250, 650),
    (courtyard_mulberry, 'Mulberry | mature courtyard shade', (.84, 2.15, .84), 6900, 1100),
    (orchard_apple, 'Apple | crop-weighted tier', (.46, .79, .46), 2900, 650),
    (leader_pear, 'Pear | spiral leader', (.34, 1.15, .34), 2400, 640),
    (split_pomegranate, 'Pomegranate | seven stems', (.62, .81, .62), 2650, 720),
    (old_walnut, 'Walnut | twin shade fans', (.98, 2.15, .98), 2650, 940),
    (lane_poplar, 'Poplar | upright lane', (.48, 2.15, .48), 2280, 720),
    (bank_willow, 'Willow | hanging bank fans', (.99, 1.48, .99), 2780, 950),
    (spring_apple, 'Spring apple | flowering tier', (.46, .79, .46), 3950, 650),
    (autumn_poplar, 'Autumn poplar | gold lane', (.48, 2.15, .48), 2280, 720),
)


def build(folder):
    out = dict(units='metres', up='+Y', origin='ground / footprint centre',
               base=BASE, license='CC0-1.0', source='docs/evidence/lr053-rural-assets/asset-pack/lr061/orchard/orchard.py', assets={})
    for generate, label, box, near, far in TREES:
        key = generate.__name__
        proxy = dict(kind='box', size_m=box, center_m=[0, box[1]*.5, 0])
        row = out['assets'][key] = dict(label=label, proxy_hint=proxy, lod={})
        for lod, cap in [('near', near), ('far', far)]:
            mesh = Mesh(lod == 'far')
            generate(mesh)
            name = key+'_'+lod
            raw, lo, hi = mesh.export(name)
            if len(mesh.triangles) > cap:
                raise ValueError((name, len(mesh.triangles), cap))
            (folder/(name+'.glb')).write_bytes(raw)
            row['lod'][lod] = dict(file=name+'.glb', sha256=hashlib.sha256(raw).hexdigest(),
                                    bytes=len(raw), vertices=len(mesh.vertices), triangles=len(mesh.triangles),
                                    triangle_cap=cap, material_slots=1, min_m=[round(x, 5) for x in lo],
                                    max_m=[round(x, 5) for x in hi])
    (folder/'inventory.json').write_text(json.dumps(out, indent=2)+'\n', encoding='utf-8')


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('directory', type=Path)
    args = cli.parse_args()
    args.directory.mkdir(parents=True, exist_ok=True)
    if any(args.directory.iterdir()):
        cli.error('choose a fresh destination')
    build(args.directory)
