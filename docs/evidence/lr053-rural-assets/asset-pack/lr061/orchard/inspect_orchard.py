"""Read the twenty binaries independently from the generators. Optional NumPy/Pillow plate."""
import argparse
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

PACK = HERE.parents[5] / 'assets/rural/reference_pack_lr053/lr061/orchard'
BUDGETS = {'training_apricot': (4250, 650), 'courtyard_mulberry': (6900, 1100),
           'orchard_apple': (2900, 650), 'leader_pear': (2400, 640),
           'split_pomegranate': (2650, 720), 'old_walnut': (2650, 940),
           'lane_poplar': (2280, 720), 'bank_willow': (2780, 950),
           'spring_apple': (3950, 650), 'autumn_poplar': (2280, 720)}


def sweep(positions, faces, bottom, top):
    """Exact radial upper bound of triangles clipped by a closed Y interval.
    Max radial distance occurs at a vertex of each convex clipped polygon."""
    points = []
    for face in faces:
        corners = [positions[i] for i in face]
        for (x, y, z), (xx, yy, zz) in zip(corners, corners[1:]+corners[:1]):
            if bottom <= y <= top:
                points.append((x, z))
            for plane in (bottom, top):
                if min(y, yy) < plane < max(y, yy):
                    t = (plane-y)/(yy-y)
                    points.append((x+(xx-x)*t, z+(zz-z)*t))
    require(points, 'empty cross-section')
    return max(math.hypot(*p) for p in points)


def inspect(pack):
    inv = json.loads((pack/'inventory.json').read_bytes())
    require(set(inv['assets']) == set(BUDGETS) and inv['up'] == '+Y'
            and inv['units'] == 'metres' and inv['license'] == 'CC0-1.0'
            and inv['base'] == 'a930c75f42c7c20c1b5058ff2200afbf2b640af3', 'manifest')
    expected = {'inventory.json'}
    nbytes = 0
    material = None
    for tree, limits in BUDGETS.items():
        lods = []
        entry = inv['assets'][tree]
        for level, cap in zip(('near', 'far'), limits):
            label = tree+'_'+level
            name = label+'.glb'
            expected.add(name)
            raw = (pack/name).read_bytes()
            nbytes += len(raw)
            row = entry['lod'][level]
            require(row['file'] == name and row['bytes'] == len(raw)
                    and row['sha256'] == hashlib.sha256(raw).hexdigest(), 'file identity')
            positions, _, _, faces, surface = decode(raw)
            material = material or surface
            require(surface == material and row['material_slots'] == 1, 'material parity')
            require(row['vertices'] == len(positions) and len(faces) == row['triangles']
                    and len(faces) <= cap == row['triangle_cap'], 'triangle cap')
            low, high = [[f(axis) for axis in zip(*positions)] for f in (min, max)]
            size = [h-l for h, l in zip(high, low)]
            require(all(abs(a-b) < 1e-5 for a, b in zip(low+high, row['min_m']+row['max_m']))
                    and -.035 < low[1] < .01 and low[0] < 0 < high[0] and low[2] < 0 < high[2],
                    'bounds and ground')
            proxy = entry['proxy_hint']
            require(proxy['kind'] == 'box' and all(0 < a <= b for a, b in zip(proxy['size_m'], size))
                    and proxy['center_m'] == [0, proxy['size_m'][1]*.5, 0], 'proxy')
            r = [sweep(positions, faces, *interval)
                 for interval in ((1.80, 1.80), (1.55, 2.), (.65, 2.15), (0., 2.15))]
            print(label, len(faces), 'tri, radial bounds:', *(f'{x:.5f}' for x in r))
            if tree == 'training_apricot':
                require(r[-1] <= .13, 'apricot protrudes below clear fork')
            lods.append((size, len(faces), r[0]))
        (near, n, rn), (far, f, rf) = lods
        require(f <= .40*n and all(.88 <= b/a <= 1.12 for a, b in zip(near, far)), 'LOD')
        if tree == 'training_apricot':
            require(abs(rn-rf) < .01, 'head-height LOD mismatch')
    require(nbytes <= 1024*1024 and expected == {p.name for p in pack.iterdir()}, 'package')
    for malformed in (raw[:-1], b'xxxx'+raw[4:], raw[:-2]+b'\xff\xff'):
        try:
            decode(malformed)
        except ValueError:
            continue
        raise ValueError('malformed GLB passed')
    # A broad overhanging triangle can have no vertices in the tested slab.
    # The section test must still catch its 1.8 m crossing.
    require(sweep([(0, 1, 0), (2, 2.6, 0), (0, 2.6, 1)], [(0, 1, 2)], 1.8, 1.8) == 1.,
            'failed to detect crossing edge')
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([sys.executable, '-B', str(HERE/'orchard.py'), tmp], check=True)
        for name in expected:
            require((Path(tmp)/name).read_bytes() == (pack/name).read_bytes(), 'rebuild: '+name)
    print(nbytes, 'GLB bytes; twenty meshes and inventory reproduced')


def project(pack, output):
    import numpy as np
    from PIL import Image, ImageDraw
    import plate

    plate.PACK = pack
    width, height = plate.CW, 412
    canvas = Image.new('RGB', (1180, height*len(BUDGETS)+254), plate.BACK)
    plate.draw = ImageDraw.Draw(canvas)
    plate.label(38, 30, 'OROM   /   ORCHARD STUDY                                         LR-062   ·   J2', 18,
                plate.MOSS, True, 'SansMono')
    plate.label(35, 66, 'Orchard, lane & riverbank', 45, plate.INK, True, 'Serif')
    for i, text in enumerate(['NEAR', 'FAR']):
        plate.label(337+i*width, 142, text, 18, plate.SUB, True, 'SansMono')
    inv = json.loads((pack/'inventory.json').read_bytes())
    for index, (key, entry) in enumerate(inv['assets'].items()):
        y = 178 + index*height
        plate.draw.line((38, y, 1140, y), fill='#c6cab8', width=2)
        title, detail = entry['label'].split(' | ')
        plate.label(38, y+68, title, 28, plate.INK, True)
        plate.label(39, y+112, detail, 18, plate.SUB)
        n, f = [entry['lod'][k]['triangles'] for k in ('near', 'far')]
        plate.label(39, y+159, f'{n:,} → {f:,} tri', 17, plate.MOSS, True, 'SansMono')
        models = [plate.mesh(entry['lod'][k]['file']) for k in ('near', 'far')]
        overlaps = []
        for step in range(6):
            theta = .47+step*math.pi/3
            eye = plate.normalize([math.sin(theta), .17, math.cos(theta)])
            right = plate.normalize(np.cross([0, 1, 0], eye))
            plate.CAM = np.array([right, -np.cross(eye, right), eye]).T
            both = np.concatenate([m[0] for m in models])@plate.CAM
            scale = plate.SIZE*min((width-54)/np.ptp(both[:, 0]), (height-57)/np.ptp(both[:, 1]))
            center = (both.min(axis=0)+both.max(axis=0))*.5
            origin = np.array((width*.5, (height-10)*.5, 0))*plate.SIZE-center*scale
            masks = []
            for i, model in enumerate(models):
                image, m = plate.render(model, scale, origin, height-10)
                require(not (m[:, [0, -1]].any() or m[[0, -1], :].any()), 'clipped')
                masks.append(m)
                if step == 0:
                    canvas.paste(image, (300+i*width, y+5))
            if step == 0:
                end = 39+round(scale/plate.SIZE)
                plate.draw.line((39, y+277, end, y+277), fill=plate.INK, width=2)
                for x in (39, end):
                    plate.draw.line((x, y+272, x, y+282), fill=plate.INK, width=2)
                plate.label(end+10, y+267, '1 m', 16, plate.SUB, False, 'SansMono')
            overlaps.append((masks[0] & masks[1]).sum()/(masks[0] | masks[1]).sum())
        require(min(overlaps) >= .82, 'low silhouette match: '+key)
        print(key, 'six IoUs', *(f'{x:.4f}' for x in overlaps))
        plate.label(39, y+199, f'Min. mask IoU: {min(overlaps):.3f}', 16, plate.SUB)
    plate.draw.line((38, y+height, 1140, y+height), fill='#c6cab8', width=2)
    plate.label(38, y+height+22, 'Software GLB inspection  /  fixed camera and scale per row  /  no engine or device capture',
                18, plate.INK)
    canvas.quantize(256, dither=Image.Dither.NONE).save(output)


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--pack', type=Path, default=PACK)
    cli.add_argument('--plate', type=Path, help='new PNG file, optional')
    args = cli.parse_args()
    inspect(args.pack)
    if args.plate:
        if args.plate.exists():
            cli.error('choose a new output path')
        project(args.pack, args.plate)
