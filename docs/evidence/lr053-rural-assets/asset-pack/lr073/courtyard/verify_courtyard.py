"""Check the committed courtyard GLBs. --plate FILE.png also measures six silhouettes."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
sys.path.insert(0, str(HERE.parents[1]/'lr061/props'))
from check import decode, require
from verify_props import parts

PACK = HERE.parents[5]/'assets/rural/reference_pack_lr053/lr073/courtyard'
BUDGETS = dict(teapot=(2800, 350), piyola=(2450, 435), non=(3100, 290),
               low_table=(2900, 340), sanduq=(980, 170), kurpacha=(2600, 270),
               doira=(2450, 290), toqi=(2750, 350))
BASE = 'bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c'


def verify():
    inv = json.loads((PACK/'inventory.json').read_bytes())
    require(inv['base'] == BASE and inv['license'] == 'CC0-1.0' and inv['units'] == 'metres'
            and inv['up'] == '+Y' and set(inv['assets']) == set(BUDGETS), 'inventory')
    files = {}
    for key, info in inv['assets'].items():
        pair = []
        require(set(info['lod']) == {'near', 'far'}, 'tiers')
        for index, lod in enumerate(('near', 'far')):
            name = key+'_'+lod+'.glb'
            raw = (PACK/name).read_bytes()
            obj = info['lod'][lod]
            pos, _, _, faces, mat = decode(raw)
            require(obj['file'] == name and obj['bytes'] == len(raw) and
                    obj['sha256'] == hashlib.sha256(raw).hexdigest(), 'identity')
            require(mat == {'name': 'OROM_orchard_matte', 'alphaMode': 'OPAQUE',
                    'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': .94}}
                    and obj['material_slots'] == 1, 'material')
            require(len(pos) == obj['vertices'] and len(faces) == obj['triangles']
                    and len(faces) <= obj['triangle_cap'] == BUDGETS[key][index], 'geometry')
            low = list(map(min, zip(*pos)))
            high = list(map(max, zip(*pos)))
            require(all(abs(x-y) < 1e-5 for x, y in zip(low+high, obj['min_m']+obj['max_m'])),
                    'bounds')
            require(low[1] == 0 and low[0] < 0 < high[0] and low[2] < 0 < high[2], 'pivot')
            proxy = info['proxy_hint']
            require(bool(proxy) == (key in ('sanduq', 'low_table')), 'proxy scope')
            if proxy:
                require(proxy['kind'] == 'box' and
                        proxy['center_m'] == [0, proxy['size_m'][1]*.5, 0]
                        and all(s > 0 and lo <= c-s/2+1e-6 and hi >= c+s/2-1e-6
                                for lo, hi, c, s in zip(low, high, proxy['center_m'],
                                                       proxy['size_m'])), 'proxy extents')
            shells = parts(pos, faces)
            require(sum(min(v[1] for v in s) == 0 for s in shells)
                    == {'low_table': 4, 'piyola': 2}.get(key, 1), 'support count: '+name)
            files[name] = raw
            pair.append((len(faces), len(raw), [b-a for a, b in zip(low, high)]))
        (t0, b0, dim0), (t1, b1, dim1) = pair
        require(t1 <= .24*t0 and b1 <= .35*b0, key+' LOD budget')
        require(all(.96 <= b/a <= 1.04 for a, b in zip(dim0, dim1)), 'extent drift')
        print(f'{key}: {t0} -> {t1} triangles; {b0} -> {b1} bytes')
    total = sum(map(len, files.values()))
    require(total <= 680*1024 and {p.name for p in PACK.glob('*.glb')} == set(files),
            'pack size / unlisted mesh')
    with tempfile.TemporaryDirectory() as work:
        subprocess.run([sys.executable, '-B', str(HERE/'make_courtyard.py'), work], check=True)
        for name in [*files, 'inventory.json']:
            require((Path(work)/name).read_bytes() == (PACK/name).read_bytes(), 'rebuild: '+name)
    print(f'{total} GLB bytes; 16 GLBs and inventory rebuilt byte-for-byte')
    return inv


def plate(inv, output):
    import numpy as np
    from PIL import Image, ImageDraw, ImageFont
    import plate as render
    render.PACK = PACK
    views = ((.40, .48, .85), (-.60, .28, .65), (.98, .19, .10),
             (.23, .93, -.71), (-.41, .21, -.89), (-.05, 1., .09))
    row_height = 285
    image = Image.new('RGB', (1220, 190+row_height*len(BUDGETS)+93), render.BACK)
    draw = ImageDraw.Draw(image)

    def text(x, y, title, size, color=render.INK, face='Sans-Bold'):
        draw.text((x, y), title, fill=color,
                  font=ImageFont.truetype('DejaVu'+face+'.ttf', size))

    text(44, 29, 'OROM    /    LR-073                                      COURTYARD    ·    08 PAIRS',
         19, render.MOSS, 'SansMono-Bold')
    text(40, 66, 'Дар ҳавлӣ    /    A courtyard afternoon', 44, face='Serif-Bold')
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
        text(44, y+31, title, 30)
        text(45, y+77, note, 18, render.SUB, 'Sans')
        text(45, y+125, '{:,} → {:,} tri'.format(*(obj['triangles'] for obj in levels)),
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
                row = y+row_height-49
                draw.line((45, row, end, row), fill=render.INK, width=2)
                for x in (45, end):
                    draw.line((x, row-4, x, row+4), fill=render.INK, width=2)
                text(end+12, row-11, '10 cm', 16, render.SUB, 'SansMono')
        print(key, ' '.join(f'{score:.3f}' for score in scores))
        require(min(scores) >= .86, 'silhouette drift: '+key)
        text(45, y+161, f'Min. IoU   {min(scores):.3f}', 16, render.SUB, 'SansMono')
        y += row_height
    draw.line((44, y, 1176, y), fill='#c6cab8', width=2)
    text(44, y+18, 'Matched scale per pair. Minimum silhouette overlap across six views.', 18)
    text(44, y+49, 'GLB software projection, not an engine capture. The scale varies between rows.',
         16, render.SUB, 'Sans')
    image.quantize(256, dither=Image.Dither.NONE).save(output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--plate', type=Path, help='optional new PNG, requires Pillow and NumPy')
    args = parser.parse_args()
    inventory = verify()
    if args.plate:
        if args.plate.exists():
            parser.error('choose a new plate path')
        plate(inventory, args.plate)
