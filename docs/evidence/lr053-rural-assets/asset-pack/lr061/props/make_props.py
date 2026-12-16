"""Build the six standalone OROM LR-061 props with the original LR-053 GLB writer.

Run from a checkout with Python 3.12: python3 -B make_props.py EMPTY_DIRECTORY
"""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from build import Mesh, TAU, radial, tint

BASE = 'a930c75f42c7c20c1b5058ff2200afbf2b640af3'


def basket(mesh):
    # The entire bowl is one closed shell. Follow the outer profile up,
    # turn over the rim and come down the inner face to the raised floor.
    n = 12 if mesh.far else 32
    if mesh.far:
        profile = [
            (.168, .000, 'A96C3C'), (.222, .086, 'DCA05A'),
            (.240, .157, 'AC5233'), (.245, .194, 'E7B36E'),
            (.221, .194, 'DEA85D'), (.198, .088, 'A7713F'), (.152, .016, 'AC773B')]
    else:
        profile = [
            (.166, .000, '965330'), (.177, .008, 'B4723D'),
            (.189, .019, 'DFAC66'), (.199, .034, 'E7B462'),
            (.207, .045, 'CA8A46'), (.216, .062, 'EAB664'),
            (.223, .079, 'DEA558'), (.226, .092, 'CB8547'),
            (.230, .103, 'B2492D'), (.234, .115, 'AF4C2E'),
            (.235, .122, 'EAB66D'), (.237, .135, 'CF8E49'),
            (.239, .150, 'E8B467'), (.239, .168, 'C78342'),
            (.239, .173, '8B4729'), (.246, .180, 'D69A4E'),
            (.246, .193, 'F2BE76'), (.238, .199, 'DE9852'),
            (.227, .198, 'CA8040'), (.219, .190, 'B77337'),
            (.224, .174, 'AD6F37'), (.215, .111, 'BA7542'),
            (.203, .067, 'A66732'), (.177, .032, 'AB6D33'), (.151, .016, '986035')]
    rings, colors = [], []
    for k, (radius, y, hue) in enumerate(profile):
        ring, shades = [], []
        for i in range(n):
            phi = -TAU*i/n
            # A shallow alternating emboss, not individual interlaced strands.
            weave = 0 if mesh.far or k < 2 or k > 13 else (-1)**(i+k)
            r = radius + weave*.0019
            ring.append((r*math.cos(phi), y, .771*r*math.sin(phi)))
            shades.append(tint(hue, 1+.205*weave+.073*math.cos(6*phi)))
        rings.append(ring)
        colors.append(shades)
    mesh.loft(rings, colors, ends='AB753C')

    # Bent cane handle: the foot of each side penetrates the rim rather
    # than floating. One continuous strip preserves the opening at both LODs.
    steps = 8 if mesh.far else 24
    sides = 4 if mesh.far else 8
    rings, colors = [], []
    for i in range(steps+1):
        phi = i*math.pi/steps
        co, si = math.cos(phi), math.sin(phi)
        grip = abs(i-steps/2) <= steps/8
        binding = not mesh.far and (i in (1, 2, steps-1, steps-2, 8, 16))
        hue = '963E2D' if binding else ('80502D' if grip else 'C99554')
        radius = .015 if grip or binding else .011
        ring, shades = [], []
        for j in range(sides):
            t = TAU*j/sides
            # Tangent goes from right rim upward, then down the left side.
            r = radius*math.cos(t)
            ring.append(((.233+r)*co, .181+(.239+r)*si, -radius*math.sin(t)))
            shades.append(tint(hue, .96+.13*math.cos(2*t)))
        rings.append(ring)
        colors.append(shades)
    mesh.loft(rings, colors, ends='8B5128')


def stool(mesh):
    # A weathered round seat assembled from three boards, cut on a
    # common ellipse and eased at the top and bottom of each edge.
    if mesh.far:
        rings = [[(.191*math.cos(-i*TAU/12), y, .173*math.sin(-i*TAU/12))
                  for i in range(12)] for y in (.291, .333)]
        mesh.loft(rings, [[tint('A6653D', s)]*12 for s in (.69, 1.)], ends='C98B54')
    else:
        # Two matching joints, 2 mm air gaps. Shape each board by walking
        # the ellipse arc down its right edge and back up the left edge.
        for lo, hi, hue in [(-.998, -.336, 'C58651'), (-.324, .324, 'D3965B'),
                            (.336, .998, 'BE7C48')]:
            arcs = [math.asin(hi)+(math.asin(lo)-math.asin(hi))*i/6 for i in range(7)]
            section = [(side*.191*math.cos(a), .173*math.sin(a))
                       for side in (1, -1) for a in (arcs if side == 1 else reversed(arcs))]
            mid = .173*(lo+hi)*.5
            rings, colors = [], []
            for y, scale, tone in [(.291, .95, .59), (.298, 1., .70),
                                   (.327, 1., .82), (.333, .966, 1.12)]:
                ring = [(x*scale, y, mid+(z-mid)*scale) for x, z in section]
                rings.append(ring)
                colors.append([tint(hue, tone*(1+.072*math.sin(i*2.38))) for i in range(14)])
            mesh.loft(rings, colors, hard=True)

    # Three feet ground on a common plane. The rod centres meet each
    # leg axis at the exact interpolated height of the bracing triangle.
    points = []
    n = 5 if mesh.far else 9
    for leg in range(3):
        angle = .78+TAU*leg/3
        wood = ('955934', '9B6037', '8E512F')[leg]

        def axis(y):
            return radial(angle, .166-.062*y/.305, y)

        sections = [(0., .022), (.305, .028)] if mesh.far else [
            (.000, .019), (.007, .022), (.025, .022), (.030, .020),
            (.085, .024), (.118, .0255), (.214, .019), (.246, .023),
            (.253, .028), (.267, .028), (.276, .025), (.305, .03)]
        rings, colors = [], []
        for y, r in sections:
            x, _, z = axis(y)
            hue = '673D29' if y < .025 else ('743A23' if .25 < y < .27 else wood)
            ring = [(x+r*math.cos(angle-i*TAU/n), y, z+r*math.sin(angle-i*TAU/n))
                    for i in range(n)]
            rings.append(ring)
            colors.append([tint(hue, .94+.12*math.sin(i*2.4)+.10*y) for i in range(n)])
        mesh.loft(rings, colors, ends='7B452A')
        points.append(axis(.106))
        if not mesh.far:
            x, _, z = axis(.305)
            mesh.cane([(x, .324, z), (x, .3337, z)], [.013, .012], 8, '9B6834', '774029')
    for a, b in zip(points, points[1:]+points[:1]):
        mesh.cane([a, b], [.011, .011], 4 if mesh.far else 7, '99603D', '8B4E2A')


def pottery(mesh):
    # The underside, body, mouth and cavity form one shell. The stepped
    # foot and the oxide-colored rings are part of the profile, not decals.
    profile = [
        (.098, 0, '944632'), (.156, .115, 'BC6947'), (.172, .232, 'C06946'),
        (.137, .313, '3F8881'), (.073, .368, 'CB8055'),
        (.084, .421, 'DF8657'), (.058, .421, '975138'),
        (.054, .369, '7D412A'), (.136, .227, '88442C'), (.085, .03, '753620')
    ] if mesh.far else [
        (.094, 0, '70311C'), (.100, .006, 'A7522C'), (.100, .023, 'AD5736'),
        (.108, .030, '8E432C'), (.126, .048, 'C67347'), (.152, .104, 'BC6741'),
        (.169, .174, 'B55F3E'), (.174, .211, 'C46845'), (.171, .240, 'CD7750'),
        (.168, .250, 'E4AE70'), (.166, .257, 'A25031'), (.163, .265, '52A19B'),
        (.149, .295, '347D79'), (.144, .302, 'E8BA82'), (.140, .308, 'A96042'),
        (.125, .327, 'CC8355'), (.092, .348, 'D99264'), (.074, .364, 'BD7050'),
        (.071, .387, 'AF6040'), (.073, .399, 'D48055'), (.084, .405, 'D68F64'),
        (.085, .419, 'D58355'), (.079, .423, 'EDAB77'), (.063, .423, 'AC6342'),
        (.057, .416, '884732'), (.057, .367, '703523'), (.070, .345, '814331'),
        (.124, .303, '683520'), (.155, .221, '663022'), (.130, .117, '6F3928'),
        (.088, .035, '673526')]
    lathe(mesh, profile, 12 if mesh.far else 28)
    for side in (-1, 1):
        pts = [(.066, .382), (.153, .387), (.188, .345), (.152, .281)] if mesh.far else [
            (.066, .382), (.099, .389), (.134, .394), (.162, .386), (.184, .366),
            (.191, .338), (.184, .315), (.167, .296), (.152, .281)]
        mesh.cane([(side*x, y, 0.) for x, y in pts],
                  [.019]+[.013]*(len(pts)-2)+[.020], 4 if mesh.far else 8, 'B86140', 'A0502A')


def lathe(mesh, profile, sides):
    rings, colors = [], []
    for r, height, hue in profile:
        rings.append([radial(-TAU*i/sides, r, height) for i in range(sides)])
        colors.append([tint(hue, .96+.045*math.cos(i*TAU*5/sides)) for i in range(sides)])
    mesh.loft(rings, colors, ends=profile[-1][2])


def grain(mesh):
    # The weight bulges the lower section and pulls the gathering knot
    # off-centre. Folds share a phase across height to keep a stable seam.
    profiles = [
        (.16, .00, 'B08854'), (.220, .092, 'D4AD78'), (.192, .399, 'D6AF7A'),
        (.139, .510, 'D0A573'), (.048, .568, '795034'), (.080, .652, 'C39760')
    ] if mesh.far else [
        (.155, .000, '986D42'), (.19, .014, 'AC8755'), (.211, .050, 'B5915E'),
        (.222, .108, 'CDA471'), (.216, .151, 'DAB881'), (.221, .175, 'D4AE77'),
        (.212, .244, 'DDBB87'), (.193, .374, 'DFB87E'), (.193, .406, 'D9B37D'),
        (.171, .448, 'C49B61'), (.157, .483, 'D6AC77'), (.110, .531, 'DBB68A'),
        (.058, .556, 'B68652'), (.047, .562, '875532'), (.051, .566, '643C26'),
        (.050, .576, '814D2B'), (.047, .581, '754226'), (.058, .587, 'CAA06D'),
        (.076, .625, 'D7A568'), (.080, .647, 'DBAF79'), (.066, .647, '87623E'),
        (.038, .59, '7A5331')]
    n = 12 if mesh.far else 32
    rings, colors = [], []
    for r, height, hue in profiles:
        ring, shades = [], []
        for i in range(n):
            phi = -TAU*i/n
            fold = math.cos(6*phi+.35*math.sin(15*height))
            neck = height > .49
            radius = r*(1+(.114 if neck else .035)*fold+.029*math.sin(3*phi+height))
            rim = .009*math.sin(4*phi) if height > .62 else 0.
            ring.append((radius*math.cos(phi)+.042*height,
                         height+rim, .767*radius*math.sin(phi)))
            stripe = not neck and abs(math.cos(phi+.165)) < .165
            shades.append(tint('A74A32' if stripe else hue, .91+(.21 if neck else .1)*fold))
        rings.append(ring)
        colors.append(shades)
    mesh.loft(rings, colors, ends='84532D')
    if not mesh.far:
        for offset in (-.009, .012):
            mesh.cane([(.059, .571, .016), (.098, .561, .023+offset),
                       (.118+offset, .522, .038+offset)], [.006, .004, .003],
                      5, '83472D', 'AF8252')


def drying(mesh):
    # Shallow open tray, low transverse runners and a bed of slats.
    # Keep the gaps small enough to disappear in the distant proxy.
    for side in (-1, 1):
        mesh.box((side*.171, .011, 0), (.045, .022, .33), '6E4930')
        mesh.box((0, .048, side*.165), (.538, .052, .018), 'A26B3B')
        mesh.box((side*.26, .048, 0), (.018, .052, .312), 'B9814C')
    count = 1 if mesh.far else 10
    for i in range(count):
        z = (i-(count-1)/2)*.312/count
        mesh.box((0., .029, z), (.502, .014, .312/count-(0 if mesh.far else .002)),
                 ('A9784D', 'BE8D5F', 'A7724B')[i % 3])
    # Each half touches the slats; preserve all 24 pieces at both levels.
    for i in range(6):
        for j in range(4):
            k = i*4+j
            x = (i-2.5)*.079+.004*math.cos(13*k)
            z = (j-1.5)*.073+.003*math.sin(7*k)
            r = .031+.002*math.sin(1.8*k)
            hue = ('F4A638', 'ED8F2B', 'EFAD42', 'EC8233', 'FFAD3B')[k % 5]
            rings, colors = [], []
            profile = [(.49, .0355, .79), (1., .055, 1.02)] if mesh.far else [
                (.45, .0355, .58), (.84, .042, .85), (1., .057, 1.),
                (.45, .058, 1.17), (.29, .052, .74)]
            sides = 5 if mesh.far else 8
            for f, y, light in profile:
                ring = []
                for a in range(sides):
                    theta = -a*TAU/sides+k
                    ring.append((x+r*f*math.cos(theta), y, z+.90*r*f*math.sin(theta)))
                rings.append(ring)
                colors.append([tint(hue, light)]*sides)
            mesh.loft(rings, colors, ends='FBA734' if mesh.far else 'C86821')


def pail(mesh):
    # A tall enamel bucket, with its handle resting down on the front,
    # in contrast to the basket's high oval arch.
    profile = [
        (.123, .0, '324651'), (.147, .238, '52898C'), (.163, .301, '689C9D'),
        (.147, .301, '9CBAAA'), (.111, .016, '507577')
    ] if mesh.far else [
        (.118, .000, '33444A'), (.122, .005, '40656A'), (.123, .018, '2C4A55'),
        (.120, .021, '538E91'), (.128, .082, '497F83'), (.132, .085, '649899'),
        (.132, .092, '447274'), (.130, .097, '528B91'), (.143, .197, '528F91'),
        (.147, .201, '578E94'), (.147, .208, '37696B'), (.144, .212, '5A9998'),
        (.154, .274, '6AA3A0'), (.155, .280, 'D6C79A'), (.156, .286, 'F0D69C'),
        (.157, .289, '284F5A'), (.162, .292, '33545A'), (.162, .300, '3B5C5E'),
        (.158, .303, '446C71'), (.149, .303, '95B6AA'), (.146, .296, '8CAE9F'),
        (.14, .235, '89AB9F'), (.112, .024, '4D7570'), (.109, .013, '406968')]
    lathe(mesh, profile, 12 if mesh.far else 24)
    for side in (-1, 1):
        mesh.cane([(side*.146, .257, 0), (side*.173, .257, 0)],
                  [.022, .014], 4 if mesh.far else 8, '6A604F', '927648')
    count = 8 if mesh.far else 18
    points = [(.168*math.cos(math.pi*i/count), .257-.112*math.sin(math.pi*i/count),
               .148*math.sin(math.pi*i/count)) for i in range(count+1)]
    mesh.cane(points, [.0045]*(count+1), 4 if mesh.far else 6, '50423A', '775439')
    mesh.cane([(-.052, .148, .148), (.052, .148, .148)],
              [.012, .012], 4 if mesh.far else 8, 'B87C44', 'CF965A')


def build_props(directory):
    entries = {}
    for make, label, proxy, caps in [
            (basket, 'Harvest basket | Open shell and bent grip', (.42, .18, .32), (2100, 290)),
            (stool, 'Sorting stool | Tripod and through pegs', (.34, .33, .31), (1200, 180)),
            (pottery, 'Clay jar | Narrow lip and paired ears', (.29, .315, .29), (2200, 350)),
            (grain, 'Grain sack | Gathered neck and stripe', (.37, .5, .286), (1600, 155)),
            (drying, 'Drying tray | Slats and apricot halves', (.51, .07, .33), (2200, 480)),
            (pail, 'Water pail | Resting bail and beading', (.266, .292, .266), (1650, 265))]:
        key = make.__name__
        lod = {}
        entries[key] = dict(label=label, proxy_hint=dict(kind='box', size_m=proxy,
                            center_m=(0, proxy[1]*.5, 0)), lod=lod)
        for level, cap in zip(('near', 'far'), caps):
            m = Mesh(level == 'far')
            make(m)
            name = key+'_'+level
            raw, low, high = m.export(name)
            (directory/(name+'.glb')).write_bytes(raw)
            lod[level] = dict(file=name+'.glb', sha256=hashlib.sha256(raw).hexdigest(),
                              bytes=len(raw), vertices=len(m.vertices), triangles=len(m.triangles),
                              triangle_cap=cap, material_slots=1,
                              min_m=[round(x, 5) for x in low], max_m=[round(x, 5) for x in high])
    inv = dict(units='metres', up='+Y', origin='ground / design centre', base=BASE,
               license='CC0-1.0',
               source='docs/evidence/lr053-rural-assets/asset-pack/lr061/props/make_props.py',
               assets=entries)
    (directory/'inventory.json').write_text(json.dumps(inv, indent=2)+'\n', encoding='utf8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    output = parser.parse_args().directory
    output.mkdir(parents=True, exist_ok=True)
    if any(output.iterdir()):
        parser.error('choose an empty directory')
    build_props(output)

