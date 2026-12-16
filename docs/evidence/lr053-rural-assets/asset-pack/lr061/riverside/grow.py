"""Author original OROM LR-061/063 plants and clustered variants. Python stdlib only."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from build import Mesh, TAU, add, at, cross, radial, scale, sub, tint, unit

PARENT = 'a930c75f42c7c20c1b5058ff2200afbf2b640af3'
SOURCE = 'docs/evidence/lr053-rural-assets/asset-pack/lr061/riverside/grow.py'


def lance(mesh, base, tip, width, depth, bend, phi, colour, sections):
    """Closed, keeled leaf/spikelet along a bent axis; no translucent cards."""
    axis = unit(sub(tip, base))
    up = unit(cross(axis, radial(phi, 1.)))
    side = cross(up, axis)
    pts = [base, tip]
    cols = [tint(colour, .64), tint(colour, 1.16)]
    faces = []
    # Distant fine details use a triangular ridge; the large blades retain a keel.
    slim = (mesh.far and len(sections) == 1 and width <= .056 and depth/width <= .4
            and abs(bend[1]) <= .038)
    ring_size = 3 if slim else 4
    for k, (t, extent) in enumerate(sections):
        centre = add(at(base, tip, t), scale(bend, 4*t*(1-t)))
        ring = [(side, width, .89), (up, depth, 1.14), (side, -width, 1.), (up, -depth, .79)]
        if slim:
            ring = [(add(side, scale(up, -.48*depth/width)), width, .89),
                    (up, 1.27*depth, 1.14),
                    (add(scale(side, -1.), scale(up, -.48*depth/width)), width, 1.)]
        for vec, w, light in ring:
            pts.append(add(centre, scale(vec, extent*w)))
            cols.append(tint(colour, light*(.76+.38*t)))
        for j in range(ring_size):
            a = 2+ring_size*k+j
            b = 2+ring_size*k+(j+1) % ring_size
            if k == 0:
                faces.append((0, b, a))
            else:
                faces.extend(((a-ring_size, b-ring_size, b), (a-ring_size, b, a)))
            if k == len(sections)-1:
                faces.append((1, a, b))
    if slim:
        # Tip normals and radial ridge normals avoid bias from averaging six
        # unequal facet angles on the thin, triangular cross-section.
        start = len(mesh.vertices)
        normals = [scale(axis, -1.), axis, unit(add(side, scale(up, -.58))),
                   up, unit(add(scale(side, -1.), scale(up, -.58)))]
        mesh.vertices.extend(zip(pts, normals, cols))
        mesh.triangles.extend(tuple(i+start for i in f) for f in faces)
    else:
        mesh.surface(pts, faces, cols)


def willow(m):
    # Exposed bank roots, a short weathered kink and uneven upright scaffold.
    bark = '62544A'
    trunk = [(0., -.003, 0.), (.021, .49, .019), (-.057, .92, .005), (.096, 1.5, -.035)]
    m.cane(trunk, [.185, .134, .106, .083], 6 if m.far else 10, bark)
    if not m.far:
        for j in range(6):
            a = j*TAU/6+.28
            m.cane([(0., .34, 0.), radial(a, .186, .094),
                    radial(a-.17, .29+.09*math.cos(4*j), .004)],
                   [.066, .054, .012], 5, '746049')
    sprays = ('6E966D', '9BB16B', '799E65', '96B77B', '678861', '82A577')
    # Azimuth, reach, shoulder height; not a radial copy of the orchard crown.
    scaffold = [(.12, 1.19, 2.86), (1.48, .84, 3.61), (2.28, 1.17, 2.56),
                (3.26, .83, 3.31), (4.35, 1.18, 2.99), (5.54, .46, 4.29)]
    for i, (a, r, h) in enumerate(scaffold):
        base = at(trunk[2], trunk[3], .17+i*.161)
        elbow = radial(a-.13, r*.52, 1.72+i*.107)
        centre = radial(a+.08, r, h)
        m.cane([base, elbow, centre], [.084, .062, .024], 4 if m.far else 7, bark)
        for j, (turn, reach, rise) in enumerate([(-1.11, .42, .23), (.27, .33, -.19),
                                                (1.55, .44, .42)]):
            angle = a+turn
            limb = at(elbow, centre, .69)
            knot = add(centre, radial(angle, reach, rise))
            m.cane([limb, knot], [.035, .014], 3 if m.far else 5, '7C6547')
            leaf = sprays[(i+2*j) % len(sprays)]
            # Dense interior crown and drooping strands attached at its edge.
            m.tuft(knot, (.5, .36, .43), leaf, 71*i+j, 5 if m.far else 7,
                   -.12, angle, rough=.14, hard=False)
            for k in range(4):
                az = angle + TAU*k/4+.23*i
                length = .79+.28*math.sin(2.3*i+1.8*k+j)+.11*j
                start = add(knot, radial(az, .17, .11))
                end = add(start, radial(az+.26, .48, -length))
                bow = radial(az, .129)
                shade = sprays[(i+2*j+k) % len(sprays)]
                span = .181+.021*math.cos(i*7+k+2*j)
                if m.far:
                    profile = [(.39, 1.24)]
                else:
                    profile = [(.21, .88), (.42, 1.), (.73, .59)]
                lance(m, start, end, span, span*.77, bow, az+1.57, shade, profile)
                if m.far:
                    continue
                # Offset outer tips break the broad mass at the lower edge.
                for sign, t in [(-1., .34), (1., .48), (-1., .63)]:
                    p = add(at(start, end, t), scale(bow, 4*t*(1-t)))
                    q = add(p, radial(az+sign*.96, .182, -.33-.079*math.sin(i+k)))
                    lance(m, p, q, .060, .033, radial(az, .044), az+1.1,
                          sprays[(k+j+4) % len(sprays)], [(.40, 1.)])


def reedbed(m):
    # Nine culms: a wind-leaning centre flanked by two shorter fringes.
    for j, height in enumerate((1.26, 1.07, 1.46, .88, 1.28, .92, 1.24, .73, 1.02)):
        az = j*2.39996+.38
        base = radial(az, .031+.026*j, -.004)
        top = add(base, radial(az+.15, .039+.013*j, height))
        top = add(top, (.081, 0., -.019))
        cane = ('A7AA55', '949443', '98AB56', 'B4A664')[j % 4]
        if m.far:
            m.cane([base, top], [.016, .009], 3, cane)
        else:
            # Two raised culm nodes below alternate leaves; rounder basal sheath.
            heights = [0., .109, .12, .139, .51, .526, .542, 1.]
            stem = [at(base, top, t) for t in heights]
            m.cane(stem, [.015, .014, .018, .014, .011, .015, .011, .008], 4, cane)
        for i in range(4):
            # Alternating left/right fans, shorter at the top. Bent centre
            # and pointed tips survive the replacement with one diamond.
            t = .12+i*.203
            root = at(base, top, t)
            turn = az + math.pi*i + .425*math.sin(i*2+j)
            reach = (.39-.057*i)*(.87+.16*math.cos(6.6*j+i))
            rise = .092+.038*i+.043*math.sin(j+2*i)
            tip = add(root, radial(turn, reach, rise))
            green = ('829544', '8EA147', '8AA34C', '91A858', '9DA459')[(i+3*j) % 5]
            if i == 0 and j % 3 == 0:
                green = 'B79E59'
            bow = (0., (.079-.009*i)*(1.09 if m.far else 1.), 0.)
            sections = [(.46, 1.16)] if m.far else [(.19, .63), (.46, 1.), (.71, .57)]
            lance(m, root, tip, .037-.003*i, .013, bow, turn+math.pi/2, green, sections)
        if j % 2:
            # Unflowered stems terminate in a folded upright leaf.
            lance(m, at(base, top, .91), add(top, radial(az, .072, .143)),
                  .024, .012, radial(az, .016), az+1.4, '9AAF59', [(.41, 1.)])
            continue
        tip = add(top, (.094, .197+.037*math.cos(j), -.019))
        seed = ('C38863', 'C9A266', 'BA8D62')[(j//2) % 3]
        lance(m, at(base, top, .978), tip, .056, .046, (0., .018, 0.),
              az, seed, [(.39, 1.14)] if m.far else [(.22, .81), (.53, 1.), (.71, .64)])
        if not m.far:
            for k in range(6):
                theta = az+k*2.4
                root = at(top, tip, .10+.088*k)
                point = add(root, radial(theta, .062, .074))
                lance(m, root, point, .017, .014, (0., .011, 0.),
                      theta+1.1, 'D9B779', [(.48, 1.)])


# Outdoor accents use the same cross-section convention for blades and petals.
LEAF = [(.22, .69), (.51, 1.), (.77, .48)]
HULL = [(.50, 1.13)]


def leaf(m, foot, angle, reach, rise, width, color, bend=.0, depth=.38):
    tip = add(foot, radial(angle, reach, rise))
    # The outer blades keep two ridges; inner upright sedge keeps one.
    if bend > .09 or (bend > .040 and (not m.far or reach >= .14)):
        profile = [(.31, .94), (.66, .85)] if m.far else [
            (.12, .568), (.31, .934), (.51, 1.), (.69, .68), (.87, .32)]
    else:
        profile = HULL if m.far else LEAF
    lance(m, foot, tip, width, width*depth, (0., bend*(1.09 if m.far else 1.), 0.),
          angle+1.57, color, profile)
    return tip


def stem(m, foot, tip, radius, colour='7F994A'):
    r = radius*(1.12 if m.far else 1.)
    m.cane([foot, tip], [r, r*.61], 3 if m.far else 5, colour)


def sedge(m):
    # Basal rosette on gravel; three-sided seed spikes sit inside the fan.
    for j in range(15):
        a = 2.39996*j
        foot = radial(a, .018+.003*j, -.003)
        leaf(m, foot, a, .044+.013*j, .295-.016*j+.019*math.cos(5*j), .015,
             ('8CA454', '719345', 'A8B456')[j % 3], .048)
    for j in range(3):
        a = TAU*j/3
        foot = radial(a, .03)
        top = radial(a, .099, .239+.028*j)
        stem(m, foot, top, .004)
        leaf(m, top, a, .011, .073, .012, '866842', depth=.89)
        if not m.far:
            leaf(m, at(foot, top, .92), a+2., .028, .054, .009, 'ACA264', depth=.89)


def ravenna(m):
    # Arching tussock of tall grass with airy, pale, spreading panicles.
    for j in range(20):
        a = 2.39996*j
        leaf(m, radial(a, .012+.005*j, -.004), a, .18+.023*j,
             .84-.034*j+.1*math.cos(j), .031, ('BCB469', 'A1A060', 'A19D51')[j % 3], .185)
    for j in range(4):
        a = j*1.7+.4
        foot = radial(a, .071, -.002)
        top = radial(a, .186+.053*j, 1.39+.18*math.sin(j*3.8))
        stem(m, foot, top, .015, 'AB995A')
        leaf(m, at(foot, top, .91), a, .065, .422, .071, 'E2D2A0', depth=.91)
        if not m.far:
            for i in range(8):
                origin = at(foot, top, .94+.014*i)
                leaf(m, origin, i*2.4, .071, .132+.011*i, .023, 'E1D2AF', depth=.84)


def poppy(m):
    # Four flared red petals per cup. The dark centre is separate, not a decal.
    for j in range(3):
        a = 2.4*j
        foot = radial(a, .043, -.002)
        top = radial(a, .128, .323+.057*math.cos(3.9*j))
        stem(m, foot, top, .005)
        for i in range(3):
            leaf(m, at(foot, top, .16*i+.04), a+i*2.8, .104-.016*i, .053,
                 .022, '6F914F', .019)
        for i in range(4):
            leaf(m, top, a+i*TAU/4, .058, .039+.011*math.cos(i+j), .041,
                 ('D54C32', 'E65433')[i % 2], -.008, .22)
        m.tuft(add(top, (0., .013, 0.)), (.015, .016, .015), '4A362F', j,
               3 if m.far else 6, hard=False)


def gagea(m):
    # Asterisks of six narrow yellow tepals over a low grassy base.
    for i in range(5):
        leaf(m, (0., -.002, 0.), 2.4*i, .089+.012*i, .115-.014*i, .012,
             '7A9545', .037)
    for j in range(3):
        a = 2.4*j+.51
        foot = radial(a, .015, -.002)
        top = radial(a, .084, .14+.039*math.sin(j*2.06))
        stem(m, foot, top, .003)
        for i in range(6):
            leaf(m, top, a+i*TAU/6, .036, .018-.006*(i % 2), .010,
                 ('F4C337', 'F9D45C')[i % 2], -.003, .21)
        if not m.far:
            m.tuft(add(top, (0., .006, 0.)), (.007, .009, .007), 'BA8735', j, 5, hard=False)


def fritillary(m):
    # Mountain-edge subject. Hanging orange bells under an upright crown.
    base = (0., -.003, 0.)
    crown = (.025, .732, -.025)
    stem(m, base, crown, .017, '708749')
    for i in range(3):
        for j in range(4):
            leaf(m, at(base, crown, .11+.093*i), i+j*TAU/4, .172-.014*i,
                 .071+.031*i, .037, ('567E47', '638A56', '709251')[i], .033)
    for i in range(7):
        a = i*TAU/7
        leaf(m, crown, a, .094, .09+.056*math.cos(i), .024, '729547', .033)
    for i in range(5):
        a = i*TAU/5
        collar = add(crown, radial(a, .072, -.018))
        stem(m, crown, collar, .007)
        # A flared trumpet with a darker cap reads as an orange throat.
        ring_count = 5 if m.far else 9
        rings, colors = [], []
        levels = [(.0, .014), (.103, .049)] if m.far else [
            (.0, .013), (.033, .036), (.077, .038), (.103, .051)]
        for y, r in levels:
            axis = add(collar, radial(a, .23*y, -y))
            rings.append([add(axis, radial(TAU*k/ring_count, r)) for k in range(ring_count)])
            colors.append([tint('E96F31', 1.14-y*3.9)]*ring_count)
        m.loft(rings, colors, ends='AC4729')


def wheat(m):
    for j in range(6):
        a = j*2.39996
        foot = radial(a, .033+.014*j, -.003)
        top = radial(a, .099+.016*j, .713+.083*math.sin(2.08*j))
        stem(m, foot, top, .006, 'BEA151')
        for k in range(2):
            leaf(m, at(foot, top, .29+.32*k), a+3*k, .166, .089+.032*k, .016,
                 'BAA953', .043)
        tip = leaf(m, top, a, .047, .146, .028 if m.far else .024, 'D8AE51', depth=.82)
        # Alternating grains and awns merge into a single distant ear.
        if not m.far:
            for k in range(7):
                grain = at(top, tip, .056+k*.109)
                end = add(grain, radial(a+k*math.pi, .024, .043))
                lance(m, grain, end, .012, .009, (0., 0., 0.), a+1.57, 'E7C171', HULL)



def maize(m):
    base = (0., -.005, 0.)
    silk = (.065, 1.75, -.038)
    if m.far:
        stem(m, base, silk, .032, '8F9B46')
    else:
        times = (0., .191, .377, .563, .749, 1.)
        m.cane([at(base, silk, t) for t in times], [.032, .03, .028, .026, .022, .018], 6, '8F9B46')
    for j in range(9):
        a = j*2.95+.44
        origin = at(base, silk, .097+.093*j)
        leaf(m, origin, a, .55-.022*j, .092+.036*j, .073-.003*j,
             ('63903D', '7E9D42', '97AC50')[j % 3], .167-.009*j)
    for i in range(2):
        a = math.pi*i+1.08
        ear = at(base, silk, .419+.171*i)
        end = leaf(m, ear, a, .133, .236, .052, 'B2B35A', depth=.9)
        leaf(m, at(ear, end, .91), a, .048, .099, .019, 'A56F37', depth=.7)
        if not m.far:
            for k in (-1, 1):
                leaf(m, at(ear, end, .18), a+.37*k, .134, .171, .032, '9FA74E')
    for j in range(5):
        leaf(m, silk, j*2.4, .12-.018*j, .093+.029*j, .013, 'D7B57A', depth=.88)
    if not m.far:
        leaf(m, silk, .83, .018, .238, .013, 'CFAD65', depth=.82)


def cotton(m):
    base = (0., -.007, 0.)
    crown = (.021, .853, -.029)
    stem(m, base, crown, .019, '846A40')
    for j in range(7):
        a = j*2.39996
        top = radial(a, .299-.029*j, .44+.082*j)
        origin = at(base, crown, .185+.121*j)
        stem(m, origin, top, .012, '9D7747')
        for k in (-1, 0, 1):
            leaf(m, at(origin, top, .56), a+.81*k, .123, .041-.036*abs(k), .055,
                 '709248', .028)
        m.tuft(top, (.055, .048, .056), '93673F', j, 4, rough=.1, hard=False)
        p = add(top, (0., .039, 0.))
        if m.far:
            m.tuft(p, (.067, .049, .064), 'F5EBD4', j, 4, rough=.11, hard=False)
        else:
            for k in range(3):
                centre = add(p, radial(k*TAU/3, .03, .009*math.cos(k)))
                m.tuft(centre, (.036, .044, .037), 'F4EAD4', j+k, 5, rough=.13, hard=False)


def scrub(m, style):
    # Three habitats share branching logic but not silhouettes or bloom/fruit.
    height, radius, stem_count, palette = {
        'tamarisk': (1.48, .46, 7, ('718D71', '608670', '93A777')),
        'boxthorn': (.84, .59, 6, ('718752', '839254', '7D9F6E')),
        'honeysuckle': (1.06, .54, 5, ('527840', '65894B', '739D56')),
    }[style]
    for j in range(stem_count):
        a = j*2.39996+.33
        foot = radial(a, .059, -.007)
        knee = radial(a-.27, .39*radius, height*.33)
        top = radial(a, radius*(.63+.26*math.sin(2.1*j)), height*(1-.071*j))
        m.cane([foot, knee, top], [.022, .015, .006], 3 if m.far else 6, '805638')
        for k in range(2 if j == 4 else 3):
            twist = a+2.1*k
            root = at(knee, top, .23+.36*k)
            reach, rise = {'tamarisk': (.174, .28), 'boxthorn': (.266, .028),
                           'honeysuckle': (.19, .135)}[style]
            end = add(root, radial(twist, reach, rise+.063*math.cos(j+k)))
            stem(m, root, end, .007, '8C5643')
            colour = palette[(j+k) % 3]
            if style == 'tamarisk':
                leaf(m, root, twist, reach, end[1]-root[1], .092, colour, .03, .76)
                leaf(m, at(root, end, .84), twist, .093, .143, .039, 'CA8492', depth=.86)
                if not m.far:
                    for side in (-1, 1):
                        leaf(m, at(root, end, .35), twist+.91*side, .121, .182, .038,
                             colour, .036, .7)
            elif style == 'boxthorn':
                for side in (-1, 1):
                    leaf(m, at(root, end, .36), twist+side*.79, .165, .076, .053, colour, .023)
                m.tuft(end, (.024, .036, .023), 'D96035', j+k, 3 if m.far else 5,
                       rough=.07, hard=False)
                if not m.far:
                    leaf(m, at(root, end, .66), twist, .019, .069, .006, 'AB8552')
                    for u in ((.18, .72) if (j+k) % 2 else (.66,)):
                        leaf(m, at(root, end, u), twist-1.21, .072, .044, .024, colour)
            else:
                m.tuft(at(root, end, .49), (.174, .138, .149), colour, j*3+k,
                       4 if m.far else 7, rough=.18, hard=False)
                for sign in (-1, 1):
                    leaf(m, end, twist+.59*sign, .059, .071, .024, 'EFE4AA', depth=.79)
                    if not m.far:
                        leaf(m, at(root, end, .74), twist+.92*sign, .111, .065, .046, colour)


def tamarisk(m):
    scrub(m, 'tamarisk')


def boxthorn(m):
    scrub(m, 'boxthorn')


def honeysuckle(m):
    scrub(m, 'honeysuckle')


def cluster(m, instances):
    """Bake a few irregular root positions into one small static surface."""
    for model, x, z, phi, size in instances:
        part = Mesh(m.far)
        model(part)
        c, s = math.cos(phi), math.sin(phi)

        def rotate(p):
            return (p[0]*c-p[2]*s, p[1], p[0]*s+p[2]*c)

        first = len(m.vertices)
        for p, n, colour in part.vertices:
            m.vertices.append((add(scale(rotate(p), size), (x, 0., z)), rotate(n), colour))
        for face in part.triangles:
            m.triangles.append(tuple(index+first for index in face))


def spring_patch(m):
    cluster(m, [(poppy, -.16, .053, 1.43, .94), (gagea, .162, .142, 0., .98),
                (gagea, .121, -.17, 2.46, 1.15)])


def sedge_patch(m):
    cluster(m, [(sedge, -.264, .047, 2., .97), (sedge, .038, .135, .34, .73),
                (sedge, .218, -.092, 1.14, 1.1)])


def wheat_row(m):
    cluster(m, [(wheat, -.274, -.016, 1.1, .89), (wheat, .081, .034, .08, 1.02),
                (wheat, .32, -.035, 2.2, .79)])


def scrub_patch(m):
    cluster(m, [(boxthorn, -.38, -.092, .83, .91), (tamarisk, .331, .113, 1.63, .86)])


def generate(folder):
    if folder.exists() and any(folder.iterdir()):
        raise ValueError('Use an empty destination.')
    folder.mkdir(parents=True, exist_ok=True)
    inventory = dict(units='metres', up='+Y', origin='ground / footprint centre',
                     base=PARENT, license='CC0-1.0', source=SOURCE, assets={})
    for func, label, proxy, caps in [
        (willow, 'Willow | narrow river crown', (.20, 1.29, .20), [5400, 1300]),
        (reedbed, 'Common reed | ripening plumes', None, [1850, 470]),
        (sedge, 'Sedge | gravel rosette', None, [860, 240]),
        (ravenna, 'Ravenna grass | pale panicles', None, [1950, 390]),
        (poppy, 'Poppy | red cups', None, [710, 215]),
        (gagea, 'Gagea | yellow stars', None, [715, 215]),
        (fritillary, 'Fritillary | hill bells', None, [990, 300]),
        (wheat, 'Wheat | ripening ears', None, [1100, 310]),
        (maize, 'Maize | ears & tassels', None, [770, 240]),
        (cotton, 'Cotton | open bolls', None, [1250, 370]),
        (tamarisk, 'Tamarisk | pink spires', None, [2630, 680]),
        (boxthorn, 'Boxthorn | fruiting twigs', None, [3300, 700]),
        (honeysuckle, 'Honeysuckle | paired blooms', None, [2380, 675]),
        (sedge_patch, 'Sedge patch | three rosettes', None, [2600, 720]),
        (spring_patch, 'Loess patch | poppies & stars', None, [2200, 650]),
        (wheat_row, 'Wheat row | eighteen culms', None, [3300, 930]),
        (scrub_patch, 'Scrub patch | two shrubs', None, [5850, 1390]),
    ]:
        key = func.__name__
        box = dict(kind='box', size_m=proxy, center_m=(0., proxy[1]/2, 0.)) if proxy else None
        entry = dict(label=label, proxy_hint=box, lod={})
        inventory['assets'][key] = entry
        for level, cap in zip(('near', 'far'), caps):
            m = Mesh(level == 'far')
            func(m)
            name = key + '_' + level
            raw, low, high = m.export(name)
            if len(m.triangles) > cap:
                raise ValueError((name, len(m.triangles), cap))
            (folder/(name+'.glb')).write_bytes(raw)
            entry['lod'][level] = dict(file=name+'.glb', sha256=hashlib.sha256(raw).hexdigest(),
                                       bytes=len(raw), vertices=len(m.vertices),
                                       triangles=len(m.triangles), triangle_cap=cap,
                                       material_slots=1, min_m=[round(v, 5) for v in low],
                                       max_m=[round(v, 5) for v in high])
    (folder/'inventory.json').write_text(json.dumps(inventory, indent=2)+'\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    generate(parser.parse_args().directory)
