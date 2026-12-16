"""OROM LR-064 · natural and hand-laid stone. Reuse the LR-053 writer and opaque PBR settings."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from build import Mesh, tint  # noqa: E402

# Plan position X,Z; half-widths X,Z; exposed height; yaw degrees; dry sRGB.
# The line of smaller pieces trails the aligned long axes, not an even grid.
SHOAL = (
    (-.286, -.035, .105, .075, .106,  15, '9C9284'),
    (-.127, -.119, .062, .041, .049,  10, 'C0AE94'),
    (-.045,  .011, .108, .076, .114,   9, '7F8682'),
    ( .132, -.098, .116, .071, .095, -11, 'BBAE9F'),
    ( .162,  .065, .075, .055, .080,   9, 'B18162'),
    ( .285,  .028, .052, .042, .053,  21, '898A87'),
    (-.150,  .130, .106, .052, .073,   4, 'AD907A'),
    (-.316,  .076, .044, .025, .024,   6, '91918A'),
    ( .038,  .147, .059, .030, .031, -12, 'C9B998'),
    ( .326, -.087, .056, .039, .046,  11, '988472'),
    ( .283,  .142, .034, .022, .026,   9, '827D75'),
)
# Larger angular blocks, plus three smaller spalls, grounded individually.
VERGE = (
    (-.620, -.026, .252, .198, .156, -3, 'B59F86'),
    ( .000,  .000, .320, .263, .339,  5, '948B7B'),
    ( .645, -.020, .264, .241, .496, -4, 'A7947A'),
    (-.380,  .209, .073, .049, .066,  6, 'B09C83'),
    ( .372,  .262, .083, .062, .104, -6, '888980'),
    (-.733,  .252, .096, .058, .061, 11, '8D8476'),
)
# Two offset tongues of smaller gravel, intentionally neither a grid nor a
# scaled copy of the shoal. These are scenery, not dropped inventory items.
GRAVEL = (
    (-.220, -.028, .024, .014, .021,  7, '968478'),
    (-.165, -.064, .039, .026, .037,  1, '92806A'),
    (-.147,  .001, .034, .018, .021, 15, '898B83'),
    (-.093, -.041, .022, .015, .013, 10, 'C5AF96'),
    (-.076,  .025, .032, .022, .035, 12, 'AA7355'),
    (-.022, -.032, .038, .021, .028, 21, '92948C'),
    ( .020,  .029, .042, .023, .034, 12, 'BEAA91'),
    ( .069, -.028, .024, .012, .015,  5, '7B7672'),
    ( .101,  .049, .029, .026, .031, -8, 'A59880'),
    ( .147, -.007, .036, .018, .019, -9, '9F7561'),
    ( .175,  .052, .031, .020, .023,  3, '80837E'),
    ( .223,  .008, .017, .011, .019, 17, 'BEAF91'),
    (-.095, -.092, .016, .013, .011, 18, '817A72'),
    (-.025,  .082, .022, .010, .010,  2, 'AF9F8B'),
    ( .069,  .098, .017, .012, .010, 11, '826D5C'),
    ( .143, -.076, .018, .012, .016,  9, 'B39E7F'),
)
BACK = ((0., 0., .86, .565, .84, -17, '868989'),)
SPLIT = ((-.322, -.03, .295, .41, 1.14, -2, '978577'),
         ( .308,  .05, .236, .33,  .71,  5, 'AF9983'))
FORD = ((-.832, -.051, .235, .236, .087,   6, 'BAA487'),
        (-.281,  .022, .237, .301, .093,  -8, 'A49584'),
        ( .284,  .073, .235, .252, .098,  12, '9B968F'),
        ( .853, -.034, .239, .233, .106,  -7, 'B89E79'))
# Last field is the lower contact plane for each stone. Flat mating faces
# avoid the 'floating tower' problem; ledges are not displaced by random tilt.
CAIRN = (( .000,  .000, .307, .242, .150,  16, '998471', 0.),
         (-.022, -.008, .238, .168, .106,  -8, 'BFA986', .150),
         ( .007, -.004, .181, .140, .148, -28, '7D7C76', .256),
         ( .015,  .004, .157, .114, .071,   8, 'AE947B', .404),
         (-.005,  .010, .086, .071, .098,  39, 'C0AB93', .475))
BORDER = ((-.690,  .272, .116, .118, .145,  71, 'A5927D'),
          (-.580, -.012, .140, .126, .164,  46, 'B29C7E'),
          (-.334, -.222, .143, .109, .206,  25, '998777'),
          ( .000, -.291, .158, .126, .177,   0, '837E71'),
          ( .339, -.218, .132, .134, .189, -22, 'B79D80'),
          ( .579, -.007, .145, .118, .151, -50, '998678'),
          ( .704,  .268, .123, .110, .137, -78, 'B3A58D'))
# Fractional height, radius, linear brightness. Far rings expand to
# compensate for the polygon's reduced area and preserve each silhouette.
ROUND = ((.03, .54, .56), (.23, .95, .78), (.51, 1., .93),
         (.77, .86, 1.06), (.93, .54, 1.10))
ROUND_FAR = ((.215, 1.06, .72), (.72, .976, 1.03))
BROKEN = ((.00, .88, .56), (.23, .99, .81), (.48, .95, .85),
          (.52, .96, 1.26), (.58, .98, .91), (.83, .97, 1.), (.96, .80, 1.12))
BROKEN_FAR = ((.00, .98, .63), (.86, .99, 1.04))
SHAPES = {
    'slab': (BROKEN, BROKEN_FAR),
    'cobble': (ROUND, ROUND_FAR),
    'gravel': ((ROUND[0], ROUND[1], ROUND[2], ROUND[3]), ROUND_FAR),
    'glacial': (((.02,.73,.57), (.11,.92,.68), (.28,1.,.78), (.52,.93,.87),
                 (.62,.86,1.04), (.65,.84,1.46), (.68,.82,.94), (.86,.65,1.),
                 (.95,.43,1.08), (.99,.21,1.11)),
                ((.11,.96,.64), (.48,.985,.87), (.68,.85,1.04), (.95,.48,1.09))),
    'wedge': (((.00,.90,.57), (.21,1.,.74), (.35,.96,.98), (.38,.95,1.36),
               (.43,.97,.87), (.63,.86,.98), (.77,.81,1.), (.94,.70,1.09), (.99,.43,1.13)),
              ((.00,1.,.65), (.58,.94,.92), (.97,.60,1.10))),
    'stack': (((.00,.70,.55), (.15,.88,.79), (.46,1.,.94), (.73,.95,1.), (1.,.72,1.09)),
              ((.00,.86,.60), (.48,1.05,.89), (1.,.78,1.06))),
    'paver': (((.00,.94,.58), (.22,.99,.75), (.74,1.,.90), (.92,.96,1.03), (.99,.88,1.08)),
              ((.00,1.,.70), (1.,.96,1.08))),
    'edging': (((.00,.92,.52), (.19,.96,.71), (.58,.97,.88), (.81,.93,.96),
                (.93,.81,1.03), (1.,.65,1.09)),
               ((.00,1.,.60), (.91,.91,1.06))),
}
# Wind clockwise in XZ, so the top fan faces +Y.
OUTLINE = ((-.91, .55), (-.46, .99), (.23, .94), (.70, .87), (.97, .42),
           (1., -.21), (.65, -.84), (.34, -.97), (-.37, -.93),
           (-.79, -.75), (-.98, -.24), (-.99, .34))


def shell(mesh, row, index, style):
    """One closed solid; the far shape shares its placement, tilt and seed."""
    x, z, a, b, height, yaw, color = row[:7]
    base = row[7] if len(row) == 8 else 0.
    phase = index * 2.39996
    sink = 0. if base else min(height * .17, .016)
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    angular = style in ('slab', 'paver', 'wedge', 'edging')
    if angular:
        section = [OUTLINE[k] for k in (0, 1, 3, 5, 6, 8, 10)] if mesh.far else OUTLINE
    else:
        sides = {'glacial': (24, 10), 'stack': (14, 7), 'gravel': (8, 5),
                 'cobble': (12, 6) if index < 7 else (8, 5)}[style][mesh.far]
        section = [(math.cos(t*math.tau/sides), -math.sin(t*math.tau/sides))
                   for t in range(sides)]
    profile = SHAPES[style][mesh.far]
    vertices, colors, faces = [], [], []
    for t, rad, value in profile:
        for u, v in section:
            k = math.atan2(v, u) + phase
            r = rad * (1 + .045*math.cos(3*k) + .037*math.sin(2*k))
            du = u*r + .085*math.sin(phase)*t
            dv = v*r + .071*math.cos(phase)*t
            tilt = .082*u*math.cos(phase+.7) + .052*v*math.sin(phase)
            if style == 'stack':
                tilt = 0.
            elif style == 'paver':
                tilt *= .22
            elif style == 'glacial':
                du -= .28*t
                dv += .09*math.sin(math.pi*t)
                tilt = .085*v*(1-t) + .04*u
            elif style == 'wedge':
                # Inward fissure faces are flatter; outer faces shed chips.
                sign = 1 if index else -1
                du = sign * max(-.94, sign*du+.22*t)
                tilt = -.13*u*sign + .055*v
            y = base + (height + sink)*t*(1 + tilt) - sink
            vertices.append((x + a*du*c - b*dv*s, y, z + b*dv*c + a*du*s))
            colors.append(tint(color, value*(1+.067*math.sin(3*k+2*t))))
    n = len(section)
    bottom, top = len(vertices), len(vertices)+1
    crown = -.28 if style == 'glacial' else .06*math.sin(phase)
    vertices.extend(((x, base-sink, z), (x+crown*a*c, base+height, z+crown*a*s-.07*b)))
    colors.extend((tint(color, .58), tint(color, 1.09)))
    # Retain indexed vertices inside each face strip; split normals at
    # prominent corners and top/bottom edges, not every coplanar triangle.
    for i in range(n):
        strip = []
        for j in range(len(profile)-1):
            u, v = j*n+i, j*n+(i+1) % n
            strip.extend(((u, v, v+n), (u, v+n, u+n)))
        if angular:
            ids = sorted({k for face in strip for k in face})
            mesh.surface([vertices[k] for k in ids],
                         [tuple(ids.index(k) for k in tri) for tri in strip],
                         [colors[k] for k in ids])
        else:
            faces.extend(strip)
    last = n*(len(profile)-1)
    for i in range(n):
        j = (i+1) % n
        faces.extend(((bottom, j, i), (top, i+last, j+last)))
    if angular:
        ids = sorted({k for face in faces for k in face})
        mesh.surface([vertices[k] for k in ids],
                     [tuple(ids.index(k) for k in tri) for tri in faces],
                     [colors[k] for k in ids])
    else:
        mesh.surface(vertices, faces, colors)


# Proxy hints use metres at nominal scale, never an enclosing AABB across
# empty space. Each tuple: source component, then width, height and depth.
ASSETS = {
    'shoal': ('Shoal | water-worn cobbles', SHOAL, 'cobble', (1200, 270), (), (.75, 1.25)),
    'verge': ('Verge | exposed slabs', VERGE, 'slab', (1050, 170),
              ((1,.47,.29,.36), (0,.36,.13,.26), (2,.36,.41,.32)), (.80, 1.22)),
    'gravel': ('Gravel | forked drift', GRAVEL, 'gravel', (1050, 330), (), (.66, 1.30)),
    'boulder': ('Boulder | waterline seam', BACK, 'glacial', (500, 90),
                ((0,1.12,.66,.79),), (.67, 1.50)),
    'cleft': ('Cleft | split outcrop', SPLIT, 'wedge', (440, 90),
              ((0,.36,.96,.48), (1,.28,.60,.42)), (.80, 1.27)),
    'ford': ('Ford | dry crossing', FORD, 'paver', (500, 120),
             tuple((i,.37,.08,.34) for i in range(4)), (.83, 1.19)),
    'cairn': ('Cairn | loose stack', CAIRN, 'stack', (720, 220),
              ((0,.34,.40,.24),), (.70, 1.18)),
    'border': ('Border | planting crescent', BORDER, 'edging', (1020, 200),
               tuple((i,.16,.12,.15) for i in range(7)), (.76, 1.23)),
}


def box(row, size):
    return dict(kind='box', size_m=size, center_m=(row[0], size[1]/2, row[1]))


def build(folder):
    inv = dict(units='metres', up='+Y', origin='ground / footprint centre',
               ancestor='e9421b6f6cc0d0ed65f31fcba5396abb15728cd9',
               base='a930c75f42c7c20c1b5058ff2200afbf2b640af3',
               license='CC0-1.0', source='docs/evidence/lr053-rural-assets/asset-pack/lr061/stone/make_stone.py',
               assets={})
    for key, (label, rows, style, caps, boxes, scales) in ASSETS.items():
        proxies = [box(rows[i], dims) for i, *dims in boxes]
        asset = dict(label=label, proxy_hint=proxies[0] if proxies else None,
                     side_proxy_hints=proxies[1:], lod={}, scale_variants={})
        inv['assets'][key] = asset
        for far, lod in enumerate(('near', 'far')):
            mesh = Mesh(bool(far))
            for index, row in enumerate(rows):
                shell(mesh, row, index, style)
            name = f'{key}_{lod}'
            data, low, high = mesh.export(name)
            (folder/(name+'.glb')).write_bytes(data)
            asset['lod'][lod] = dict(file=name+'.glb', sha256=hashlib.sha256(data).hexdigest(),
                                     bytes=len(data), vertices=len(mesh.vertices),
                                     triangles=len(mesh.triangles), triangle_cap=caps[far],
                                     material_slots=1, min_m=[round(v, 5) for v in low],
                                     max_m=[round(v, 5) for v in high])
        # Three placement-ready transforms per form, both bounds and every
        # proxy scaled from the same foot pivot. No duplicate mesh buffers.
        for name, scale in zip(('small', 'nominal', 'large'), (scales[0], 1., scales[1])):
            def scaled(v):
                return [round(x*scale, 6) for x in v]
            bounds = {lod: {k: scaled(rec[k]) for k in ('min_m', 'max_m')}
                      for lod, rec in asset['lod'].items()}
            asset['scale_variants'][name] = dict(
                scale_xyz=[scale]*3, bounds=bounds,
                boxes=[dict(center_m=scaled(p['center_m']), size_m=scaled(p['size_m'])) for p in proxies])
    (folder/'inventory.json').write_bytes((json.dumps(inv, indent=2)+'\n').encode())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('destination', type=Path)
    path = parser.parse_args().destination
    path.mkdir(parents=True, exist_ok=True)
    if any(path.iterdir()):
        parser.error('choose a fresh directory')
    build(path)
