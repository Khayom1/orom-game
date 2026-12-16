"""LR-073: eight original OROM courtyard designs. Python 3.12, no downloads.

Parameter sketches use millimetres, converted to metres before GLB export.
"""
import argparse
import hashlib
import json
from math import cos, pi, sin
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from build import Mesh, TAU, tint

BASE = 'bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c'
TEAL, INK, CREAM, GOLD, RED = '338E89', '233E50', 'F7E6C4', 'DEA84C', 'AC392A'


def spin(m, steps, profile, x=0, z=0, decorate=None):
    """Closed profile with integral foot and top; reverse radial sweep on the return wall."""
    rings, colors = [], []
    for row, (radius, h, color) in enumerate(profile):
        ring, shades = [], []
        for j in range(steps):
            phi = -TAU*j/steps
            r, y, shade = (decorate(row, j, phi, radius, h, color)
                           if decorate else (radius, h, color))
            ring.append((x+r*cos(phi), y, z+r*sin(phi)))
            shades.append(tint(shade, .966+.032*sin(5*phi+.23)))
        rings.append(ring)
        colors.append(shades)
    m.loft(rings, colors, ends=profile[-1][2])


def teapot(m):
    # One profile through a flared ring foot, rounded body, inset lid, knob.
    profile = [
        (47, 0, INK), (79, 25, TEAL), (89, 50, GOLD), (92, 71, INK), (87, 93, CREAM),
        (72, 116, TEAL), (51, 131, INK), (56, 137, GOLD), (15, 151, TEAL),
        (13, 168, INK)
    ] if m.far else [
        (46, 0, INK), (48, 5, INK), (47, 9, GOLD), (64, 14, TEAL),
        (78, 25, INK), (85, 38, TEAL), (89, 49, CREAM), (90, 52, GOLD),
        (91, 56, INK), (92, 65, INK), (92, 74, TEAL), (91, 83, INK),
        (90, 89, INK), (89, 92, GOLD), (88, 95, CREAM), (81, 108, TEAL),
        (72, 117, INK), (56, 126, TEAL), (51, 129, GOLD), (51, 132, INK),
        (58, 133, INK), (58, 137, GOLD), (49, 141, CREAM), (32, 148, TEAL),
        (13, 151, INK), (9, 154, CREAM), (14, 160, GOLD), (12, 166, TEAL), (7, 169, INK)]
    def petal(k, j, phi, r, y, hue):
        if m.far and k == 3:
            hue = '947D55' if j % 2 else INK
        if not m.far and k in (9, 10, 11):
            if abs(k-10) + abs(j % 5-2) < 2:
                hue = CREAM if k != 10 or j % 5 != 2 else GOLD
            else:
                hue = INK
        return r, y, hue
    spin(m, 12 if m.far else 40, profile, decorate=petal)

    # The spout has a dark blind end; both roots enter the body.
    p = [(-67, 43, 0), (-101, 67, 0), (-120, 112, 0), (-156, 127, 0)]
    r = [26, 19, 11, 13]
    if not m.far:
        p = [p[0], (-89, 57, 0), (-104, 71, 0), (-112, 86, 0),
             (-119, 105, 0), (-130, 118, 0), (-146, 124, 0), p[3]]
        r = [26, 24, 18, 15, 13, 11, 10, 13]
    m.cane(p, r, 5 if m.far else 12, TEAL, '283735')
    path = [(58, 116, 0), (110, 137, 0), (141, 116, 0),
            (136, 77, 0), (76, 35, 0)]
    if not m.far:
        path = [path[0], (88, 132, 0), path[1], (129, 131, 0), path[2],
                (143, 98, 0), path[3], (118, 59, 0), path[4]]
    m.cane(path, [13]+[9]*(len(path)-2)+[14], 5 if m.far else 10, INK, TEAL)


def piyola(m):
    # One empty bowl and one with tea. Keep both short ring feet on the table.
    profile = [
        (25, 0, INK), (28, 10, TEAL), (47, 23, GOLD), (54, 37, INK), (58, 53, CREAM),
        (55, 53, CREAM), (45, 27, CREAM), (25, 13, 'DDCFAD')
    ] if m.far else [
        (24, 0, INK), (25, 6, INK), (24, 8, GOLD), (35, 12, TEAL),
        (43, 18, TEAL), (46, 21, CREAM), (48, 24, GOLD), (49, 26, INK),
        (52, 32, TEAL), (54, 38, INK), (56, 43, INK), (57, 47, CREAM),
        (58, 51, GOLD), (58, 53, INK), (55, 53, CREAM), (54, 47, 'E4C995'),
        (52, 42, CREAM), (46, 29, CREAM), (39, 21, 'E4D1A4'), (23, 13, 'EADAB7')]
    def glaze(k, j, phi, r, y, hue):
        if k in (8, 9) and j % 4 == k-8:
            hue = CREAM
        return r, y, hue
    for sign in (-1, 1):
        spin(m, 12 if m.far else 28, profile, sign*64, -sign*17, glaze)
    spin(m, 12 if m.far else 28, [(43, 32, '7A450E'), (52.7, 40, 'BE7F2C')], 64, -17)


def non(m):
    # The stamp is modelled into the upper crust. Its central field is lower
    # than the outer lip; the circumference has a mild hand-shaped deviation.
    p = [
        (109, 0, '965326'), (136, 9, 'C6732A'), (135, 29, 'DC8D3E'),
        (112, 42, 'D17A28'), (85, 26, 'EDA945'), (62, 17, 'D48936'), (21, 19, 'E6A45A')
    ] if m.far else [
        (103, 0, 'A9642F'), (120, 2, 'D28744'), (132, 7, 'AF5C28'),
        (138, 17, 'E4A151'), (138, 25, 'F6BC69'), (132, 34, 'DE8738'),
        (122, 40, 'C46921'), (112, 42, 'C56524'), (102, 40, 'D28835'),
        (94, 35, 'EB9F40'), (83, 25, 'F8C76F'), (78, 20, 'DB8F2A'),
        (72, 18, 'AB5920'), (66, 21, 'EBA448'), (60, 18, '99501F'),
        (53, 19, 'EDAD5E'), (42, 20, 'E4A653'), (31, 18, 'F4B44F'),
        (20, 19, 'D07821'), (14, 20, 'EEB95F'), (9, 17, 'AF5322')]
    def stamp(k, j, phi, r, y, hue):
        r *= 1+.016*sin(3*phi)+.012*cos(5*phi+.7)
        if m.far and k == 3 and j % 2:
            hue = 'E9A453'
        if m.far and k == 5 and j % 2:
            hue = 'A05B2A'
        if not m.far and 5 <= k <= 9:
            y -= 3*(j % 3 == 0)
            if j % 3 == 0:
                hue = 'EBA342'
        if not m.far and (k in (12, 14, 18) and j % 2 == 0 or
                          15 <= k <= 17 and (j+k) % 6 == 0):
            y -= 4
            hue = '883F18'
        return r, y, hue
    spin(m, 20 if m.far else 72, p, decorate=stamp)


def low_table(m):
    # Four turned legs, apron connecting the joints, circular moulded top.
    for i in (-1, 1):
        for j in (-1, 1):
            leg = [
                (29, 0, '764128'), (20, 119, 'A46434'), (35, 233, '815133')
            ] if m.far else [
                (27, 0, '633821'), (29, 12, 'AE6F40'), (22, 21, '7F441D'),
                (32, 39, 'AC672F'), (28, 56, 'C5884F'), (18, 72, '90532E'),
                (15, 118, 'AD7442'), (21, 137, '743F28'), (30, 144, 'CC9353'),
                (31, 150, '9A6033'), (23, 159, '6A3E27'), (35, 176, 'AD7442'),
                (35, 234, '815133')]
            spin(m, 6 if m.far else 12, leg, i*276, j*276)
        for a, b in ((1, 0), (0, 1)):
            m.box((276*i*a, 201, 276*i*b), (a*22+b*542, 50, a*542+b*22), '804123')
            if not m.far:
                m.box((288*i*a, 182, 288*i*b), (a*8+b*538, 8, a*538+b*8), 'D39861')
                for j in range(-3, 4):
                    # Slanting inlay cut into each apron.
                    x, z = 286*i*a+j*66*b, 286*i*b+j*66*a
                    rings = [[(x+u*a+v*b, y, z+v*a+u*b)
                              for u, v in ((-5, 24), (5, 24), (5, -24), (-5, -24))]
                             for y in (198, 205)]
                    if b:
                        rings = [ring[::-1] for ring in rings]
                    # Offset opposite ends in height to break the straight band.
                    for k, ring in enumerate(rings):
                        rings[k] = [(xx, yy+.21*((xx-x)*b+(zz-z)*a), zz) for xx, yy, zz in ring]
                    m.loft(rings, [[tint('E8AE67', 1)]*4]*2, hard=True)
    top = [(443, 225, '693C24'), (451, 260, 'B17644'), (438, 266, 'CE9052')] if m.far else [
        (428, 224, '67331B'), (444, 228, 'AF6A37'), (449, 234, 'C58B57'),
        (443, 241, '7E4728'), (441, 246, '975C2E'), (451, 252, 'E1A266'),
        (451, 258, 'B66F37'), (440, 266, 'AC6938'), (425, 266, 'E3A56A'),
        (405, 266, '89512E'), (394, 266, 'D18F50'), (376, 266, 'E5AC6C'),
        (356, 266, 'C58A50'), (337, 266, 'D49655')]
    spin(m, 20 if m.far else 40, top)


def sanduq(m):
    # Stepped case, colour blocks, corner wraps and paired front medallions.
    m.box((0, 215, 0), (876, 350, 426), '85452B')
    m.box((0, 27, 0), (908, 54, 460), '59382A')
    m.box((0, 409, 0), (914, 60, 464), '693728')
    for i in (-1, 1):
        m.box((i*210, 214, 214), (332, 236, 14), TEAL)
        m.box((i*395, 210, 216), (40, 336, 24), GOLD)
        if not m.far:
            m.box((i*395, 409, 232), (40, 57, 14), GOLD)
            m.box((i*439, 212, 0), (9, 254, 279), '634332')
            m.box((i*450, 223, 0), (27, 30, 157), 'C08D48')
            for y in (68, 122, 310, 355, 402):
                m.cane([(i*395, y, 220), (i*395, y, 240)], [9, 6], 8, '714729')
        for k, (rx, ry, z, col) in enumerate([(157, 108, 218, INK), (118, 82, 225, GOLD),
                                               (92, 63, 232, RED), (53, 39, 239, CREAM)]):
            if m.far and k >= 2:
                break
            sides = 4 if m.far or k in (0, 3) else 16
            # Star outline uses a centre fan to avoid a concave fan cap.
            outline = []
            for j in range(sides):
                s = .61 if sides == 16 and j % 2 else 1.
                outline.append((i*210+s*rx*cos(TAU*j/sides), 214+s*ry*sin(TAU*j/sides)))
            pts = [(x, y, zz) for zz in (z, z+9) for x, y in outline]
            pts.extend([(i*210, 214, z), (i*210, 214, z+13)])
            faces = []
            for a in range(sides):
                b = (a+1) % sides
                faces.extend([(a, b, b+sides), (a, b+sides, a+sides),
                              (2*sides, b, a), (2*sides+1, a+sides, b+sides)])
            m.surface(pts, faces, [tint(col, .94)]*len(pts), hard=True)
    m.box((0, 342, 228), (68, 151, 26), GOLD)
    if not m.far:
        m.box((0, 317, 243), (27, 29, 13), '4D3829')
        for y in (82, 349):
            m.box((0, y, 214), (850, 14, 12), 'E4AF5D')
        for x in range(-375, 376, 75):
            m.box((x, 437, 0), (7, 6, 440), 'A76E44')


def kurpacha(m):
    # Three folded leaves of an upholstered pad. Top and bottom are closed
    # separately, with a seam around the curved side wall of each leaf.
    nx, nz = (4, 2) if m.far else (12, 6)
    for layer, hue in enumerate((INK, RED, TEAL)):
        pts, cols, faces = [], [], []
        bottom = layer*62
        for top in (0, 1):
            for j in range(nz+1):
                for i in range(nx+1):
                    u, v = 2*i/nx-1, 2*j/nz-1
                    dx = (438-15*v**4)*u + (-12, 9, 0)[layer]
                    dz = (214-11*u**4)*v + (7, -6, 3)[layer]
                    seam = abs(u) == 1 or abs(v) == 1
                    y = bottom
                    col = hue
                    if top:
                        y += 58 + 14*(1-u**4)*(1-v**4)
                        if seam:
                            col = 'CF8B4F'
                        elif m.far:
                            col = (RED, 'D9C698', INK)[i % 3]
                        else:
                            if (i+j) % 2 == 0:
                                col = (GOLD, RED, CREAM)[(i+2*j) % 3]
                                y -= 3.5
                            else:
                                col = INK
                    pts.append((dx, y, dz))
                    cols.append(tint(col, 1.03 if top else .8))
                    if i and j:
                        a = len(pts)-nx-3
                        b, c, d = a+1, a+nx+1, a+nx+2
                        if (i+j) % 2:
                            tris = [(a, c, d), (a, d, b)]
                        else:
                            tris = [(a, c, b), (c, d, b)]
                        faces.extend(tris if top else [t[::-1] for t in tris])
        row = nx+1
        rim = ([nz*row+i for i in range(row)] + [j*row+nx for j in range(nz-1, -1, -1)]
               + list(range(nx-1, -1, -1)) + [j*row for j in range(1, nz)])
        rings = [rim]
        for y, swell, c in (([(29, 1.040, hue)] if m.far else [
                (8, 1.022, hue), (23, 1.036, hue), (28, 1.042, GOLD),
                (32, 1.042, CREAM), (37, 1.037, hue), (51, 1.022, hue)])):
            rings.append([])
            for idx in rim:
                x, _, z = pts[idx]
                rings[-1].append(len(pts))
                pts.append((x*swell, bottom+y, z*swell))
                cols.append(tint(c, .98))
        rings.append([idx+row*(nz+1) for idx in rim])
        for aa, bb in zip(rings, rings[1:]):
            for i in range(len(rim)):
                faces.extend([(aa[i-1], aa[i], bb[i]), (aa[i-1], bb[i], bb[i-1])])
        m.surface(pts, faces, cols)


def doira(m):
    # Start on the membrane, return along the recess. A single geometry
    # rotation leaves the origin at the lowest edge of the tilted frame.
    profile = [
        (198, 62, 'BA8659'), (202, 0, '9C5938'), (216, 0, '6B3D29'), (219, 59, 'A15A32'), (216, 70, GOLD),
        (206, 75, 'E3BD83'), (172, 75, 'F3D79D')
    ] if m.far else [
        (198, 62, 'BA8659'), (202, 55, '693F27'), (202, 6, '9C5938'),
        (205, 0, 'C48A4B'), (213, 0, 'DDA455'), (216, 5, '723E25'),
        (216, 14, '9C5E34'), (218, 17, GOLD), (218, 22, 'C07C40'),
        (216, 25, '732F23'), (216, 42, RED), (218, 46, 'E2B359'),
        (218, 51, 'AB692A'), (216, 55, '773F25'), (218, 64, '95522C'),
        (214, 72, 'B77533'), (210, 75, 'D7AA6B'), (198, 75, 'DFB47F'),
        (173, 75, 'EBCB95'), (142, 75, 'F3D79D')]
    spin(m, 20 if m.far else 40, profile)
    if not m.far:
        for i in range(16):
            q = TAU*i/16
            c, s = cos(q), sin(q)
            m.cane([(211*c, 34, 211*s), (222*c, 34, 222*s)],
                   [6, 4], 6, GOLD, 'F1C571')
            # A symbolic pair of inset brass discs, not a playable assembly.
            if i % 2 == 0:
                m.cane([(193*c, 25, 193*s), (193*c, 33, 193*s)],
                       [16, 15], 10, 'AF7136', 'DFB969')
    angle = 1.29
    pts = [(x, (y-37)*cos(angle)-z*sin(angle), (y-37)*sin(angle)+z*cos(angle))
           for (x, y, z), _, _ in m.vertices]
    floor = min(p[1] for p in pts)
    m.vertices = [((x, y-floor, z), (u, v*cos(angle)-w*sin(angle),
                                    v*sin(angle)+w*cos(angle)), color)
                  for (x, y, z), (_, (u, v, w), color) in zip(pts, m.vertices)]


def toqi(m):
    # Crown panels grow from the deep round band. Individual vertex tints
    # describe a new zigzag-and-floret motif, without a sampled textile.
    p = [
        (95, 0, INK), (95, 15, GOLD), (95, 32, RED), (94, 44, INK),
        (73, 59, RED), (44, 73, 'BB5238'), (13, 82, GOLD)
    ] if m.far else [
        (94, 0, INK), (96, 3, INK), (96, 6, GOLD), (95, 9, INK),
        (95, 13, RED), (95, 18, TEAL), (95, 23, RED), (95, 28, INK),
        (95, 33, GOLD), (96, 37, CREAM), (96, 41, INK), (94, 45, INK),
        (88, 50, RED), (80, 55, RED), (70, 60, RED), (60, 66, RED),
        (49, 71, RED), (38, 75, RED), (27, 78, RED), (16, 81, GOLD),
        (8, 83, 'B22F23')]
    def embroidery(k, j, phi, r, y, hue):
        if m.far and k in (4, 5):
            hue = (INK, '9B4433', 'C8C0A0')[j % 3]
        if not m.far:
            if 4 <= k <= 7:
                hue = (CREAM, TEAL, GOLD, INK, RED, GOLD)[(j+abs(k-5)) % 6]
            if 12 <= k <= 18:
                a, b = abs(j % 8-4), abs(k-15)
                if (a == 0 and b < 3 or b == 0 and a < 3):
                    hue = GOLD if a+b == 0 else CREAM
                elif a+b == 3:
                    hue = TEAL
                elif a == 4 or b == 3:
                    hue = INK
                y += .9*sin(8*phi)
        return r, y, hue
    spin(m, 24 if m.far else 64, p, decorate=embroidery)


def make_pack(dest):
    entries = {}
    for make, label, caps, proxy in [
            (teapot, 'Чойник | Lidded teapot', (2800, 350), None),
            (piyola, 'Пиёла | Pair of tea bowls', (2450, 435), None),
            (non, 'Нон | Stamped flatbread', (3100, 290), None),
            (low_table, 'Миз | Short carved table', (2900, 340), (600, 266, 600)),
            (sanduq, 'Сандуқ | Painted chest', (980, 170), (868, 420, 420)),
            (kurpacha, 'Кӯрпача | Folded cotton pad', (2600, 270), None),
            (doira, 'Доира | Resting frame drum', (2450, 290), None),
            (toqi, 'Тоқӣ | Embroidered cap', (2750, 350), None)]:
        key = make.__name__
        box = dict(kind='box', size_m=[d*.001 for d in proxy],
                   center_m=(0, proxy[1]*.0005, 0)) if proxy else None
        lod = {}
        entries[key] = dict(label=label, proxy_hint=box, lod=lod)
        for label, cap in zip(('near', 'far'), caps):
            mesh = Mesh(label == 'far')
            make(mesh)
            mesh.vertices = [(tuple(v*.001 for v in pos), n, c) for pos, n, c in mesh.vertices]
            name = key+'_'+label
            raw, low, high = mesh.export(name)
            (dest/(name+'.glb')).write_bytes(raw)
            lod[label] = dict(file=name+'.glb', sha256=hashlib.sha256(raw).hexdigest(),
                              bytes=len(raw), vertices=len(mesh.vertices), triangles=len(mesh.triangles),
                              triangle_cap=cap, material_slots=1,
                              min_m=[round(x, 5) for x in low], max_m=[round(x, 5) for x in high])
    inv = dict(units='metres', up='+Y', origin='support plane / design centre', base=BASE,
               license='CC0-1.0',
               source='docs/evidence/lr053-rural-assets/asset-pack/lr073/courtyard/make_courtyard.py',
               assets=entries)
    (dest/'inventory.json').write_text(json.dumps(inv, ensure_ascii=False, indent=2)+'\n',
                                       encoding='utf8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    destination = parser.parse_args().directory
    destination.mkdir(parents=True, exist_ok=True)
    if any(destination.iterdir()):
        parser.error('choose an empty directory; existing files will not be replaced')
    make_pack(destination)
