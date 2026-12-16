"""Original seasonal companions. CPython 3, standard library. Pass an empty directory."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from build import Mesh, at, add, radial, TAU, tint, scale, unit, cross

BASE = 'bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c'
LEAVES = ('647E39', '87A542', '728F3E', '90A849', '9CBA55')
COPPER = ('A8562C', 'CD8131', 'DF9B34', 'ECBE50', 'C76D2F', 'AE9839')
FLOWER = ('F2A8A6', 'F8D7C9', 'E9ADA3', 'FBD9CE')
BARK = {'apricot': '8B583D', 'apple': '73503B', 'pomegranate': '936347'}


def branch(m, line, widths, color, thick=False):
    m.cane(line, widths, (5 if thick else 3) if m.far else (8 if thick else 6), color)


def apricot(m):
    """Retain #64 trained apricot stem, fork and twelve shoot anchors."""
    stem = BARK['apricot']
    branch(m, [(0, 0, 0), (0, .11, 0), (.013, .84, .012), (-.017, 1.47, .008),
               (.003, 2.37, .006)], [.119, .094, .078, .069, .052], stem, True)
    for j, (a, reach, height) in enumerate(((.26, .86, 1.70), (2.50, .79, 1.99),
                                            (4.35, .93, 1.83))):
        start = (.005, 2.21+.064*j, .009)
        knee = radial(a-.18, reach*.39, 2.55+.071*j)
        node = radial(a+.065, reach*.67, 1.74+height*.66)
        branch(m, [start, knee, node], [.047, .03, .023], stem, True)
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
            branch(m, [root, elbow, end], [.024, .016, .006], stem)
            yield end, phi, size, 4*j+u


def apple(m):
    """Inherited low tier and leader axes; no fruit after picking."""
    bark = BARK['apple']
    axis = [(0, .002, 0), (0, .17, .01), (-.09, .81, .047), (.11, 1.34, -.114),
            (.23, 2.48, .067)]
    branch(m, axis, [.184, .136, .112, .092, .038], bark, True)
    for j, (a, r, y) in enumerate(((.37, 1.62, 1.96), (1.75, 1.74, 1.84),
                                  (3.32, 1.49, 2.08), (4.61, 1.57, 1.77),
                                  (5.53, 1.28, 2.31))):
        root = at(axis[2], axis[3], .13+.19*j)
        knuckle = radial(a+.16, r*.61, .86*y)
        branch(m, [root, radial(a-.13, r*.31, 1.34+.073*j), knuckle],
               [.081, .06, .035], bark, True)
        for k, (side, spread, rise) in enumerate(((-.22, 1., 0), (.39, .71, .41))):
            phi = a+side
            center = radial(phi, r*spread, y+rise)
            branch(m, [knuckle, center], [.037, .018], bark)
            yield center, phi, .735, 2*j+k
    for i in range(2):
        end = radial(3.12*i+.11, .532, 2.86+.253*i)
        branch(m, [axis[-1], end], [.046, .021], bark)
        yield end, 2.83*i, .69, 10+i


def pomegranate(m, juvenile):
    scaffold = ((.37, 1.06, 1.54), (1.43, .97, 1.82), (2.32, .84, 1.37),
                (3.43, 1.04, 1.99), (4.57, .85, 1.51), (5.81, .78, 1.67),
                (.08, .24, 2.13))
    if juvenile:
        # Three unequal new shoots, not a rescaled copy of the mature crown.
        scaffold = ((.68, .29, .70), (2.94, .23, .82), (4.49, .18, .54))
    for j, (a, r, y) in enumerate(scaffold):
        root = radial(a, .035 if juvenile else .116, .001)
        elbow = radial(a+.19, r*.45, y*.39)
        fork = radial(a-.12, r*.89, y*.68)
        bark = '936347' if j%2 else '7B543F'
        branch(m, [root, elbow, fork], [.022, .016, .011] if juvenile else [.063, .046, .031],
               bark, True)
        for u, (side, span, rise) in enumerate(((.14, 1., 0.), (-.45, .69, -.16))):
            phi = a+side
            tip = radial(phi, span*r, y+rise*(.52 if juvenile else 1.))
            branch(m, [fork, tip], [.01, .005] if juvenile else [.027, .014], bark)
            yield tip, phi, .154 if juvenile else .397, 2*j+u


def floret(m, end, a, r, n, closed=False):
    # Five folded lobes round a warm disc; read as a single rosette from afar.
    q = 1. if closed or not m.far else 1.19
    m.tuft(end, (.95*r*q, .78*r, .93*r*q), FLOWER[n%4], n+301,
           (3 if closed else 5) if m.far else (4 if closed else 6),
           .12, a, .095, hard=False)
    if m.far or closed:
        return
    for k in range(5):
        phi = a+TAU*k/5
        bud = add(end, radial(phi, .67*r, .32*r))
        m.tuft(bud, (.50*r, .33*r, .41*r), FLOWER[(n+k+1)%4], n*5+k, 3,
               .35, phi, .08, hard=False)
    m.tuft(add(end, (0, .69*r, 0)), (.26*r, .17*r, .25*r), 'E6A547', n, 4,
           rough=.08, hard=False)


def bell(m, end, a, n):
    # Tubular scarlet calyx opening into five orange tips.
    top = add(end, radial(a, .047, .079))
    if m.far:
        m.tuft(at(end, top, .7), (.063, .082, .057), 'E05530', n, 4, .42, a,
               .07, hard=False)
        return
    m.cane([end, at(end, top, .67), top], [.019, .034, .044], 6, 'C73928')
    for k in range(5):
        phi = a+TAU*k/5
        petal = add(top, radial(phi, .039, .019))
        m.tuft(petal, (.037, .038, .028), ('E34E32', 'F97839')[k%2],
               17*n+k, 3, .47, phi, .07, hard=False)


def crown(m, form, phase, anchor):
    base, a, r, i = anchor
    bear = phase == 'fruit'
    blossom = phase == 'blossom'
    bare = phase == 'dormant'
    autumn = phase == 'autumn'
    juvenile = phase == 'juvenile'
    tones = COPPER if autumn else LEAVES
    # A broken, denser centre in summer; thin alternating gaps after harvest.
    if not bare and not blossom and not (autumn and i%4 == 0):
        k = .59 if autumn else .88
        m.tuft(base, (r*k, r*k*(.78 if form == 'apple' else 1.16), r*k*.82),
               tones[(3*i+1)%len(tones)], 79*i+43, 5 if m.far else 7,
               .08, a, .14, hard=False)
    for j in range(3):
        phi = a+(.08, 1.91, -1.58)[j]+.18*math.sin(i*2+j)
        n = i*3+j
        h = (.32, .89, -.19)[j]+.18*math.cos(n)
        if form == 'apple':
            h *= .73
        if juvenile:
            h += .34
        p = add(base, radial(phi, r*(.74+.13*math.sin(n)), r*h))
        w = min(.019, r*.039)
        branch(m, [base, p], [w, .39*w], BARK[form])
        if bare:
            # Keep subterminal forks at both distances to preserve negative space.
            x = add(p, radial(phi+.72, r*.29, r*(.37+.15*math.sin(i+j))))
            branch(m, [p, x], [w*.47, w*.21], '966343')
            if not m.far:
                m.tuft(x, (w*.47, w*.94, w*.47), 'A96A3F', n, 4, .32, phi,
                       .08, hard=False)
            continue
        if blossom:
            floret(m, p, phi, .089+.008*math.sin(n), n)
            floret(m, at(base, p, .31), phi-.6, .063, n+47, closed=True)
            continue
        # Expose individual twig tips in autumn. Different sized ochre fans
        # make the canopy read as separate leaf clusters, not one tinted blob.
        if autumn and n%5 == 2:
            continue
        k = (.37+.10*math.sin(n)) if autumn else .515
        y = .82 if form == 'apple' else 1.16
        pad = 1.10 if m.far else 1.
        m.tuft(p, (r*k*pad, r*k*y*(pad if m.far else 1.), r*k*.86*pad), tones[n%len(tones)],
               41*n, 4 if m.far else 6, -.21 if autumn else .22, phi, .14, hard=False)
        if not m.far:
            for side in (-1, 1):
                tip = add(p, radial(phi+.86*side, .34*r*k, side*.61*r*k))
                m.tuft(tip, (.74*r*k, .20*r*k, .42*r*k), tones[(n+side)%len(tones)],
                       i+j+side, 4, -.42 if autumn else .31, phi+.72*side, .08, hard=False)
        if bear and j != 1:
            end = add(p, radial(phi, .057, -r*k*y-.035))
            branch(m, [p, end], [.007, .004], '95633E')
            if not m.far:
                m.tuft(end, (.043, .046, .042), ('F2A449', 'EA8034', 'F5AE42')[n%3],
                       11*i+j, 6, -.10, phi, .08, hard=False)
            else:
                m.tuft(end, (.049, .055, .049), 'F3A039', n, 4,
                       -.10, phi, .08, hard=False)
        if phase == 'flowering' and j != 2:
            end = add(p, radial(phi, .17, .069))
            branch(m, [p, end], [.009, .005], '917042')
            bell(m, end, phi, n)


def blade(m, base, phi, reach, rise, bend, width, shade, dry=False):
    # A closed, curved midrib with tapered flanks. Rolled foliage has a
    # deeper keel and tighter spread instead of simply a different colour.
    steps, sides = (4, 4) if m.far else (9, 7)
    side = radial(phi+TAU/4, 1)
    rings, tints = [], []
    for i in range(steps+1):
        t = i/steps
        center = add(base, radial(phi, reach*t, rise*t+4*bend*t*(1-t)))
        tangent = unit(radial(phi, reach, rise+4*bend*(1-2*t)))
        up = unit(cross(side, tangent))
        w = width*(.41*(1-t)+.68*math.sin(math.pi*t)+.046)
        ring, shades = [], []
        for k in range(sides):
            theta = TAU*k/sides
            offset = add(scale(side, w*math.cos(theta)),
                         scale(up, -w*(.58 if dry else .17)*math.sin(theta)))
            ring.append(add(center, offset))
            color = 'C0934E' if dry and t >= .75 else shade
            shades.append(tint(color, .78+.3*t-.12*math.sin(theta)))
        rings.append(ring)
        tints.append(shades)
    m.loft(rings, tints)


def maize(m, phase):
    juvenile, cut = phase == 'juvenile', phase == 'stubble'
    base = (0., -.005, 0.)
    tip = (.065, 1.75, -.038)
    h = .198 if juvenile else (.129 if cut else .89)
    r = .014 if juvenile else .032
    m.cane([at(base, tip, h*t) for t in (0., .48, 1.)], [r, r*.89, r*(.84 if cut else .59)],
           4 if m.far else 9, 'A28850' if cut else '829543', 'E1C18C' if cut else None)
    if cut:
        # Torn lower sheaths, cut stalk and a sparse ring of brace roots.
        for j in range(5):
            phi = j*TAU/5+.55
            root = at(base, tip, .049)
            branch(m, [root, radial(phi, .076, .009)], [.012, .006], '94734B')
        for j in range(3):
            blade(m, at(base, tip, .053+j*.016), .91+j*2.11, .106+j*.017,
                  -.037-.018*j, .067-.017*j, .023, 'BF9858', True)
        return
    for j in range(5 if juvenile else 9):
        a = j*2.95+.44
        p = at(base, tip, h*(.097+(.184 if juvenile else .093)*j))
        if juvenile:
            blade(m, p, a, .294-.048*j, .057+.045*j, .069-.009*j, .034,
                  ('76A441', '8EAD4D', '91B752')[j%3])
        else:
            blade(m, p, a, .454-.021*j, -.138+.068*j, .16-.011*j,
                  .034-.001*j, ('BA984E' if j < 2 else '80933E'), True)
    if not juvenile:
        for j in range(5):
            a = j*2.4
            p = at(base, tip, h)
            branch(m, [p, add(p, radial(a, .12-.019*j, .10+.028*j))],
                   [.012, .006], 'C9A363')
        for j in range(2):
            x = at(base, tip, .416+.017*j)
            blade(m, x, .74+.23*j, .085, .17, .016, .032, '8B954F', True)


# Canonical state identities link each pair to a single existing vegetation type.
VARIANTS = (
    ('apricot', 'blossom', 'Rosettes on bare wood'),
    ('apricot', 'fruit', 'Warm summer harvest'),
    ('apricot', 'autumn', 'Open copper crown'),
    ('apricot', 'dormant', 'High winter forks'),
    ('apple', 'autumn', 'After picking'),
    ('apple', 'dormant', 'Bare leader and spurs'),
    ('pomegranate', 'juvenile', 'Three young shoots'),
    ('pomegranate', 'flowering', 'Scarlet trumpets'),
    ('pomegranate', 'dormant', 'Seven bare stems'),
    ('maize', 'juvenile', 'Five blades'),
    ('maize', 'stress', 'Rolled leaves'),
    ('maize', 'stubble', 'Cut stem and sheaths'),
)
HOSTS = {
    'apricot': ('orchard/training_apricot', [.26, 2.15, .26]),
    'apple': ('orchard/orchard_apple', [.46, .79, .46]),
    'pomegranate': ('orchard/split_pomegranate', [.62, .81, .62]),
    'maize': ('riverside/maize', None),
}


def build(folder):
    out = dict(units='metres', up='+Y', origin='ground / footprint centre',
               base=BASE, license='CC0-1.0',
               source='docs/evidence/lr053-rural-assets/asset-pack/lr072/seasons.py', assets={})
    for form, phase, description in VARIANTS:
        key = form+'_'+phase
        source, size = HOSTS[form]
        if key == 'pomegranate_juvenile':
            size = [.12, .29, .12]
        proxy = dict(kind='box', size_m=size, center_m=[0., size[1]/2, 0.]) if size else None
        row = out['assets'][key] = dict(label=form.title()+' | '+description,
                                        variant_of='lr061/'+source, phase=phase, proxy_hint=proxy, lod={})
        for lod in ('near', 'far'):
            m = Mesh(lod == 'far')
            if form == 'maize':
                maize(m, phase)
            else:
                skeleton = (apricot(m) if form == 'apricot' else apple(m) if form == 'apple'
                            else pomegranate(m, phase == 'juvenile'))
                for anchor in skeleton:
                    crown(m, form, phase, anchor)
            name = key+'_'+lod
            raw, low, high = m.export(name)
            if len(m.triangles) > CAPS[key][int(m.far)]:
                raise ValueError('over triangle budget: '+name)
            (folder/(name+'.glb')).write_bytes(raw)
            row['lod'][lod] = dict(file=name+'.glb', sha256=hashlib.sha256(raw).hexdigest(),
                                    bytes=len(raw), vertices=len(m.vertices), triangles=len(m.triangles),
                                    triangle_cap=CAPS[key][int(m.far)],
                                    material_slots=1, min_m=[round(v, 5) for v in low],
                                    max_m=[round(v, 5) for v in high])
    (folder/'inventory.json').write_text(json.dumps(out, indent=2)+'\n', encoding='utf-8')


CAPS = {
    'apricot_blossom': (4000, 1550), 'apricot_fruit': (4300, 1550),
    'apricot_autumn': (2900, 1050), 'apricot_dormant': (2500, 900),
    'apple_autumn': (2750, 1000), 'apple_dormant': (2400, 900),
    'pomegranate_juvenile': (1600, 570), 'pomegranate_flowering': (5900, 1750),
    'pomegranate_dormant': (2700, 1000), 'maize_juvenile': (800, 220),
    'maize_stress': (1700, 480), 'maize_stubble': (600, 180),
}


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('directory', type=Path)
    args = cli.parse_args()
    args.directory.mkdir(parents=True, exist_ok=True)
    if any(args.directory.iterdir()):
        cli.error('choose a fresh destination')
    build(args.directory)
