"""Read back all six pairs; optionally produce a same-scale software proof plate."""
import argparse
from collections import defaultdict
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from check import decode, require

PACK = HERE.parents[5] / 'assets/rural/reference_pack_lr053/lr061/props'
CAPS = {'basket': (2100, 290), 'stool': (1200, 180), 'pottery': (2200, 350),
        'grain': (1600, 155), 'drying': (2200, 480), 'pail': (1650, 265)}


def parts(points, faces):
    # Collapse vertices split for flat shading. Check signed volume
    # separately for each disconnected shell, not just for the whole mesh.
    graph = defaultdict(set)
    volume6 = defaultdict(float)
    for i, j, k in faces:
        a, b, c = points[i], points[j], points[k]
        graph[a].add(b)
        graph[b].add(c)
        graph[c].add(a)
        volume6[a] += (a[0]*(b[1]*c[2]-b[2]*c[1]) +
                       a[1]*(b[2]*c[0]-b[0]*c[2]) +
                       a[2]*(b[0]*c[1]-b[1]*c[0]))
    unseen = set(graph)
    shells = []
    while unseen:
        pending, nodes = [next(iter(unseen))], []
        while pending:
            q = pending.pop()
            if q in unseen:
                unseen.remove(q)
                nodes.append(q)
                pending.extend(graph[q])
        require(math.fsum(volume6[p] for p in nodes) > 1e-10, 'inverted shell')
        shells.append(nodes)
    return shells


def verify():
    inv = json.loads((PACK/'inventory.json').read_bytes())
    require(inv['base'] == 'a930c75f42c7c20c1b5058ff2200afbf2b640af3' and
            inv['license'] == 'CC0-1.0' and inv['units'] == 'metres' and
            inv['up'] == '+Y' and set(inv['assets']) == set(CAPS), 'inventory')
    expected = {}
    for name, info in inv['assets'].items():
        pair = []
        for index, lod in enumerate(('near', 'far')):
            file = name+'_'+lod+'.glb'
            raw = (PACK/file).read_bytes()
            expected[file] = raw
            obj = info['lod'][lod]
            p, _, _, faces, mat = decode(raw)
            require(obj['file'] == file and obj['bytes'] == len(raw) and
                    obj['sha256'] == hashlib.sha256(raw).hexdigest(), 'identity')
            require(mat == {'name': 'OROM_orchard_matte', 'alphaMode': 'OPAQUE',
                    'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': .94}}
                    and obj['material_slots'] == 1, 'shared material')
            require(len(p) == obj['vertices'] and len(faces) == obj['triangles']
                    and len(faces) <= obj['triangle_cap'] == CAPS[name][index], 'geometry')
            low = list(map(min, zip(*p)))
            high = list(map(max, zip(*p)))
            require(all(abs(x-y) < 1e-5 for x, y in zip(low+high, obj['min_m']+obj['max_m'])),
                    'bounds')
            require(low[1] == 0 and low[0] < 0 < high[0] and low[2] < 0 < high[2], 'pivot')
            box = info['proxy_hint']
            require(box['kind'] == 'box' and box['center_m'] == [0, box['size_m'][1]*.5, 0]
                    and all(s > 0 and lo <= c-s/2 and hi >= c+s/2 for s, lo, hi, c in
                            zip(box['size_m'], low, high, box['center_m'])), 'box')
            shells = parts(p, faces)
            grounded = [s for s in shells if min(v[1] for v in s) == 0]
            require(len(grounded) == {'stool': 3, 'drying': 2}.get(name, 1),
                    'foot count: '+file)
            if name == 'drying':
                fruit = [s for s in shells if min(v[1] for v in s) > .03]
                require(len(fruit) == 24 and all(min(v[1] for v in s) <= .036 for s in fruit),
                        '24 grounded pieces')
            pair.append((len(faces), len(raw), [b-a for a, b in zip(low, high)]))
        (t0, b0, dim0), (t1, b1, dim1) = pair
        require(t1 <= .30*t0 and b1 <= .45*b0, name+' LOD budget')
        require(all(.96 <= a/b <= 1.04 for a, b in zip(dim0, dim1)), 'extent drift')
        print(f'{name}: {t0} -> {t1} triangles; {b0} -> {b1} bytes')
    total = sum(map(len, expected.values()))
    require(total <= 400*1024 and {p.name for p in PACK.glob('*.glb')} == set(expected),
            'pack size / unlisted mesh')
    with tempfile.TemporaryDirectory() as work:
        subprocess.run([sys.executable, '-B', str(HERE/'make_props.py'), work], check=True)
        for name in [*expected, 'inventory.json']:
            require((Path(work)/name).read_bytes() == (PACK/name).read_bytes(), 'rebuild: '+name)
    print(f'{total} GLB bytes; 12 GLBs and inventory rebuilt byte-for-byte')
    return inv


def plate(inv, output):
    import numpy as np
    from PIL import Image, ImageDraw, ImageFont
    import plate as render

    render.PACK = PACK
    # The default LR-053 camera, two lateral angles and an elevated rear.
    views = ((.49, .32, .84), (-.60, .28, .65), (.98, .19, .10), (.23, .93, -.71))
    row_height = 322
    image = Image.new('RGB', (1220, 190+row_height*len(CAPS)+93), render.BACK)
    draw = ImageDraw.Draw(image)

    def text(x, y, title, size, color=render.INK, face='Sans-Bold'):
        draw.text((x, y), title, fill=color,
                  font=ImageFont.truetype('DejaVu'+face+'.ttf', size))

    text(44, 29, 'OROM    /    LR-065                                         RURAL PROPS    ·    06 PAIRS',
         19, render.MOSS, 'SansMono-Bold')
    text(40, 66, 'From harvest to courtyard', 48, face='Serif-Bold')
    text(44, 153, 'ONE MATERIAL', 17, render.SUB, 'SansMono-Bold')
    for i, title in enumerate(('01   NEAR', '02   FAR')):
        text(365+render.CW*i, 153, title, 17, render.SUB, 'SansMono-Bold')
    y = 190
    for key, item in inv['assets'].items():
        title, note = item['label'].split(' | ')
        levels = [item['lod'][l] for l in ('near', 'far')]
        pair = [render.mesh(obj['file']) for obj in levels]
        scores = []
        draw.line((44, y, 1176, y), fill='#c6cab8', width=2)
        text(44, y+38, title, 29)
        text(45, y+85, note, 18, render.SUB, 'Sans')
        text(45, y+138, '{:,} → {:,} tri'.format(*(obj['triangles'] for obj in levels)),
             18, render.MOSS, 'SansMono-Bold')
        for view, eye in enumerate(views):
            eye = render.normalize(eye)
            right = render.normalize(np.cross([0, 1, 0], eye))
            render.CAM = np.array([right, -np.cross(eye, right), eye]).T
            both = np.concatenate([model[0] for model in pair]) @ render.CAM
            mid = (both.min(axis=0)+both.max(axis=0))*.5
            px = min((render.CW-64)/np.ptp(both[:, 0]), (row_height-66)/np.ptp(both[:, 1]))
            scale = render.SIZE*px
            origin = np.array((render.CW*.5, row_height*.5, 0))*render.SIZE-mid*scale
            masks = []
            for i, model in enumerate(pair):
                picture, mask = render.render(model, scale, origin, row_height-12)
                require(not (mask[:, [0, -1]].any() or mask[[0, -1], :].any()), 'clipped mask')
                masks.append(mask)
                if view == 0:
                    image.paste(picture, (331+render.CW*i, y+5))
            a, b = masks
            scores.append((a & b).sum()/(a | b).sum())
            if view == 0:
                end = 45+round(px*.10)
                row = y+row_height-55
                draw.line((45, row, end, row), fill=render.INK, width=2)
                for x in (45, end):
                    draw.line((x, row-4, x, row+4), fill=render.INK, width=2)
                text(end+12, row-11, '10 cm', 16, render.SUB, 'SansMono')
        print(key, ' '.join(f'{score:.3f}' for score in scores))
        require(min(scores) >= .82, 'silhouette drift: '+key)
        text(45, y+171, f'Min. IoU   {min(scores):.3f}', 16, render.SUB, 'SansMono')
        y += row_height
    draw.line((44, y, 1176, y), fill='#c6cab8', width=2)
    text(44, y+18, 'Matched scale per pair. Minimum silhouette overlap across four views.', 18)
    text(44, y+49, 'GLB software projection, not an engine capture. The scale varies between rows.',
         16, render.SUB, 'Sans')
    image.quantize(256, dither=Image.Dither.NONE).save(output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--plate', type=Path, help='optional PNG output, requires Pillow and NumPy')
    args = parser.parse_args()
    inventory = verify()
    if args.plate:
        if args.plate.exists():
            parser.error('choose a new plate path')
        plate(inventory, args.plate)

