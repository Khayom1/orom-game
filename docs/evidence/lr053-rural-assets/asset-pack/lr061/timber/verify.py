"""Check the timber inventory, static geometry and rebuild. --plate needs NumPy/Pillow."""
import argparse
import hashlib
import json
from pathlib import Path
import sys
import tempfile

from timber import HERE, BUDGETS, BASE, create
from check import decode, require

PACK = HERE.parents[5]/'assets/rural/reference_pack_lr053/lr061/timber'


def verify():
    inv = json.loads((PACK/'inventory.json').read_bytes())
    require((inv['base'], inv['license'], inv['units']) == (BASE, 'CC0-1.0', 'metres'), 'identity')
    require(set(inv['assets']) == set(BUDGETS), 'model names')
    shared, total = None, 0
    with tempfile.TemporaryDirectory() as temp:
        rebuilt = Path(temp)
        create(rebuilt)
        for f in rebuilt.iterdir():
            require(f.read_bytes() == (PACK/f.name).read_bytes(), 'rebuild: '+f.name)
        require(set(PACK.glob('*.glb')) == {PACK/p.name for p in rebuilt.glob('*.glb')}, 'extra assets')
    for key, entry in inv['assets'].items():
        counts, dims = [], []
        for i, quality in enumerate(('near', 'far')):
            meta = entry['lod'][quality]
            require(meta['file'] == key+'_'+quality+'.glb', 'file')
            raw = (PACK/meta['file']).read_bytes()
            require(len(raw) == meta['bytes'] and hashlib.sha256(raw).hexdigest() == meta['sha256'], 'hash')
            total += len(raw)
            pos, normals, colors, faces, material = decode(raw)
            shared = shared or material
            require(material == shared and meta['material_slots'] == 1, 'material')
            require(len(faces) == meta['triangles'] <= meta['triangle_cap'] == BUDGETS[key][i+2], 'budget')
            require(len(pos) == meta['vertices'], 'vertex count')
            lo, hi = ([op(axis) for axis in zip(*pos)] for op in (min, max))
            require(all(abs(a-b) < 1e-5 for a, b in zip(lo+hi, meta['min_m'] + meta['max_m'])), 'bounds')
            require(-.025 <= lo[1] <= .005, 'contact')
            for l, h, c, size in zip(lo, hi, entry['proxy_hint']['center_m'], entry['proxy_hint']['size_m']):
                require(l <= c - .5*size < c + .5*size <= h, 'proxy extent')
            counts.append(len(faces))
            dims.append([b-a for a, b in zip(lo, hi)])
        require(all(.90 <= a/b <= 1.10 for a, b in zip(*dims)), 'LOD dimensions')
        require(counts[1] < counts[0]*.35, 'LOD triangle reduction')
        print(f'{key}: {counts[0]} to {counts[1]} triangles, {100*(1-counts[1]/counts[0]):.1f}% fewer')
    require(total <= 480*1024, 'GLB byte budget')
    print(f'{total} bytes; 12 GLBs + inventory reproduced')
    return inv['assets']


def illustrate(assets, destination):
    import numpy as np
    from PIL import Image, ImageDraw, ImageFont
    import plate
    plate.PACK = PACK
    page = Image.new('RGB', (1120, 1972), plate.BACK)
    draw = ImageDraw.Draw(page)

    def label(x, y, text, size, color=plate.INK, family='Sans-Bold'):
        font = ImageFont.truetype('DejaVu'+family+'.ttf', size)
        draw.text((x, y), text, fill=color, font=font)

    label(36, 30, 'OROM    /    LR-065     •     TIMBER', 16, plate.MOSS, 'SansMono-Bold')
    label(34, 60, 'Orchard & hearth', 36, family='Serif-Bold')
    label(458, 83, 'NEAR', 16, plate.SUB, 'SansMono-Bold')
    label(894, 83, 'FAR', 16, plate.SUB, 'SansMono-Bold')
    for row, (key, entry) in enumerate(assets.items()):
        y = 132 + row*293
        draw.line((36, y, 1084, y), fill='#bfc9b6', width=2)
        name, detail = entry['label'].split(' | ')
        label(36, y+52, name, 23)
        label(37, y+90, detail, 16, plate.SUB, 'Sans')
        close, far = (entry['lod'][lod] for lod in ('near', 'far'))
        label(37, y+130, f"{close['triangles']:,} → {far['triangles']:,} tri", 16, plate.MOSS, 'SansMono-Bold')
        pair = [plate.mesh(m['file']) for m in (close, far)]
        # Fixed axes and pixels per metre in both columns, including oblique side checks.
        for angle in (30, -38, 78, 0):
            a = np.deg2rad(angle)
            eye = plate.normalize([np.sin(a), .38, np.cos(a)])
            right = plate.normalize(np.cross([0, 1, 0], eye))
            plate.CAM = np.array([right, -np.cross(eye, right), eye]).T
            both = np.concatenate([p[0] for p in pair]) @ plate.CAM
            mid = (both.min(axis=0) + both.max(axis=0))*.5
            scale = plate.SIZE*min(374/np.ptp(both[:, 0]), 228/np.ptp(both[:, 1]))
            origin = np.array([plate.CW*.5, 140, 0])*plate.SIZE - mid*scale
            masks = []
            for col, mesh in enumerate(pair):
                img, mask = plate.render(mesh, scale, origin, 280)
                require(not (mask[[0, -1], :].any() or mask[:, [0, -1]].any()), 'clipped')
                masks.append(mask)
                if angle == 30:
                    page.paste(img, (260 + 424*col, y+6))
            a, b = masks
            iou = (a & b).sum()/(a | b).sum()
            print(f'{key} {angle:+}°: IoU {iou:.3f}')
            require(iou > .72, 'silhouette')
            if angle == 30:
                end = 37 + round(.5*scale/plate.SIZE)
                draw.line((37, y+198, end, y+198), fill=plate.INK, width=2)
                for x in (37, end):
                    draw.line((x, y+194, x, y+202), fill=plate.INK, width=2)
                label(end+9, y+187, '0.5 m', 15, plate.SUB, 'SansMono')
    draw.line((36, 1890, 1084, 1890), fill='#bfc9b6', width=2)
    label(36, 1921, 'Same scale within each pair. Orthographic GLB inspection, not a game capture.', 17, plate.SUB, 'Sans')
    page.quantize(256, dither=Image.Dither.NONE).save(destination)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--plate', type=Path, help='optional output PNG path')
    args = parser.parse_args()
    assets = verify()
    if args.plate:
        illustrate(assets, args.plate)
