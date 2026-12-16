"""OROM LR-066: matched-angle swap diagnostics. No game/editor or external data."""
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import argparse
import csv
import hashlib
import io
import json
import math
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from check import decode, require
import plate

SOURCE = HERE.parents[5]/'assets/rural/reference_pack_lr053'
# Eight positions above the horizontal: fixed axes within a near/far comparison.
VIEWS = [(az, 15 if az % 90 == 0 else 30) for az in range(0, 360, 45)]
SAMPLES = 384
FOCAL = 540/math.tan(math.radians(30))
DISTANCES = (20, 40, 80)
COLORS = [(230, 230, 220), (183, 82, 39), (42, 135, 161), (43, 61, 52)]


def read_model(path):
    # Measurement only. Conformance, winding and UV checks belong to each generator's tests.
    raw = path.read_bytes()
    header = struct.unpack_from('<I', raw, 12)[0]
    doc = json.loads(raw[20:20+header])
    data = memoryview(raw)[28+header:]
    prim, = doc['meshes'][0]['primitives']
    material, = doc['materials']
    require(prim.get('mode', 4) == 4 and material.get('alphaMode', 'OPAQUE') == 'OPAQUE',
            'unsupported topology or surface')
    attrs = prim['attributes']
    png_bytes, texture, pixels = 0, '', 0
    if 'images' in doc:
        # The material proof gets a coverage test and byte count, not a synthetic texture render.
        image, = doc['images']
        view = doc['bufferViews'][image['bufferView']]
        start = view.get('byteOffset', 0)
        png_bytes = view['byteLength']
        png = data[start:start+png_bytes]
        texture = hashlib.sha256(png).hexdigest()
        require(png == (path.parent/'atlas.png').read_bytes(), 'embedded atlas differs')
        with Image.open(io.BytesIO(png)) as im:
            pixels = im.width*im.height

        def read_array(index, columns):
            a = doc['accessors'][index]
            v = doc['bufferViews'][a['bufferView']]
            dtype = np.dtype({5126: '<f4', 5121: 'u1', 5123: '<u2', 5125: '<u4'}[a['componentType']])
            offset = v.get('byteOffset', 0) + a.get('byteOffset', 0)
            stride = v.get('byteStride', columns*dtype.itemsize)
            return np.ndarray((a['count'], columns), dtype=dtype, buffer=data,
                              offset=offset, strides=(stride, dtype.itemsize)).copy()
        p = read_array(attrs['POSITION'], 3).astype('float64')
        faces = read_array(prim['indices'], 1).reshape(-1, 3)
        normals = read_array(attrs['NORMAL'], 3)
        lit = np.full_like(p, .40)*(np.maximum(normals@plate.SUN, 0)*.74+.41)[:, None]
        require('TEXCOORD_0' in attrs and 'baseColorTexture' in material['pbrMetallicRoughness'],
                'atlas not bound')
        require(not (set(doc['nodes'][0]) & {'matrix', 'scale', 'translation', 'rotation'}), 'node transform')
    else:
        pos, normals, rgb, triangles, _ = decode(raw)
        p, faces = np.array(pos), np.array(triangles)
        lit = np.array(rgb)[:, :3]/255*(np.maximum(np.array(normals)@plate.SUN, 0)*.74+.41)[:, None]
    stats = dict(sha256=hashlib.sha256(raw).hexdigest(), glb_B=len(raw), vertices=len(p),
                 triangles=len(faces), primitive_count=1, png_B=png_bytes, texture_sha256=texture,
                 texture_rgba8_B=pixels*4,
                 material_sha256=hashlib.sha256(json.dumps(material, sort_keys=True).encode()).hexdigest())
    return (p, lit, faces), stats


def matched(models, az, el):
    a, e = np.deg2rad([az, el])
    eye = np.array([math.sin(a)*math.cos(e), math.sin(e), math.cos(a)*math.cos(e)])
    side = plate.normalize(np.cross([0., 1., 0.], eye))
    plate.CAM = np.array([side, -np.cross(eye, side), eye]).T
    plate.CW, plate.SIZE = SAMPLES, 1
    v = np.concatenate([obj[0] for obj in models]) @ plate.CAM
    centre = .5*(v.min(axis=0)+v.max(axis=0))
    ppm = (SAMPLES-24)/max(np.ptp(v[:, 0]), np.ptp(v[:, 1]))
    origin = np.array([SAMPLES/2, SAMPLES/2, 0]) - ppm*centre
    pics, masks = zip(*(plate.render(obj, ppm, origin, SAMPLES) for obj in models))
    for mask in masks:
        require(mask.any() and not (mask[[0, -1], :].any() or mask[:, [0, -1]].any()), 'empty or clipped')
    return pics, masks, ppm


def distance(a, b, ppm):
    # Distance *from changed coverage* to the nearest surface present at the other LOD.
    # Thus holes and missing protrusions influence this even when the bounding box is stable.
    diff = np.concatenate((distance_transform_edt(~a)[b & ~a],
                           distance_transform_edt(~b)[a & ~b]))
    shift = (np.percentile(diff, 95, method='higher')/ppm if len(diff) else 0.)
    maximum = (diff.max()/ppm if len(diff) else 0.)
    return shift, maximum


def controls():
    # A square viewed straight on: matched cameras must not recenter a moved LOD.
    square = np.array([[0., 0., 0.], [1., 0., 0.], [1., 1., 0.], [0., 1., 0.]])
    light = np.ones_like(square)*.5
    faces = np.array([[0, 1, 2], [2, 3, 0]])
    original = square, light, faces
    displaced = square + [0.1, 0., 0.], light, faces
    _, (a, b), ppm = matched((original, original), 0, 0)
    require(np.array_equal(a, b) and distance(a, b, ppm) == (0., 0.), 'identity control')
    _, (a, b), ppm = matched((original, displaced), 0, 0)
    iou = (a & b).sum()/(a | b).sum()
    span, maximum = distance(a, b, ppm)
    require(abs(iou-.9/1.1) < .01 and abs(maximum-.1) < .005 and abs(span-.095) < .005,
            '10 cm shift control')


def measure(task):
    group, key, near, far = task
    models, stats = zip(*(read_model(path) for path in (near, far)))
    require(stats[0]['material_sha256'] == stats[1]['material_sha256']
            and stats[0]['texture_sha256'] == stats[1]['texture_sha256'], 'material switch')
    rows = []
    for az, el in VIEWS:
        pics, (a, b), ppm = matched(models, az, el)
        union, both, changed = a | b, a & b, a ^ b
        shift, maximum = distance(a, b, ppm)
        color = ''
        if not stats[0]['png_B'] and both.any():
            left, right = (np.asarray(pic)[both].astype(float) for pic in pics)
            color = round(float(np.abs(left-right).mean()), 2)
        row = dict(group=group, key=key, az=az, el=el, mask_iou=round(float(both.sum()/union.sum()), 5),
                   mean_abs_rgb8=color, changed_p95_mm=round(shift*1000, 3), max_mm=round(maximum*1000, 3))
        for d in DISTANCES:
            row[f'p95_at_{d}m_px'] = round(shift*FOCAL/d, 3)
            row[f'changed_at_{d}m_px2'] = round(float(changed.sum()*(FOCAL/ppm/d)**2), 3)
        rows.append(row)
    costs = [dict(group=group, key=key, lod=lod, **s) for lod, s in zip(('near', 'far'), stats)]
    return rows, costs


def write_csv(path, rows):
    with path.open('w', newline='', encoding='utf8') as out:
        csvout = csv.DictWriter(out, fieldnames=list(rows[0]), lineterminator='\n')
        csvout.writeheader()
        csvout.writerows(rows)


def diagnostics(folder, results, jobs):
    rows, costs, report, cases = [], [], [], {}
    for (group, key, a, b), (views, bill) in zip(jobs, results):
        rows.extend(views)
        costs.extend(bill)
        weak = min(views, key=lambda v: v['mask_iou'])
        largest = max(v['p95_at_40m_px'] for v in views)
        color = max(v['mean_abs_rgb8'] for v in views)
        alerts = []
        if weak['mask_iou'] < .8:
            alerts.append('shape')
        if largest > 2:
            alerts.append('span')
        if color != '' and color > 18:
            alerts.append('RGB')
        status = ', '.join(alerts) or '—'
        report.append(f"| {group}/{key} | {weak['mask_iou']:.3f} | {weak['az']}° | {largest:.2f} | "
                      f"{color if color != '' else 'n/a'} | {status} |")
        if group not in cases or cases[group][0]['mask_iou'] > weak['mask_iou']:
            cases[group] = (weak, a, b)
    write_csv(folder/'views.csv', rows)
    write_csv(folder/'costs.csv', costs)
    overview = [
        '# LR-066 · Swap sensitivity',
        '',
        f'{len(jobs)} pairs · {len(rows)} matched views · [method and limitations](README.md)',
        '',
        '| Set | Pairs | Triangles, near → far | GLB bytes, near → far |',
        '|---|---:|---:|---:|',
    ]
    for group in cases:
        lines = [r for r in costs if r['group'] == group]
        def compare(field):
            return ' → '.join(f"{sum(r[field] for r in lines if r['lod'] == lod):,}" for lod in ('near', 'far'))
        overview.append(f"| {group} | {len(lines)//2} | {compare('triangles')} | {compare('glb_B')} |")
    materials = {r['material_sha256'] for r in costs}
    textures = {r['texture_sha256']: r['texture_rgba8_B'] for r in costs if r['png_B']}
    embedded = sum(r['png_B'] for r in costs)
    overview.extend([
        '', f'Material JSON definitions: {len(materials)}. Unique embedded images: {len(textures)}. '
        f'{embedded:,} image bytes stored across all GLBs; {sum(textures.values()):,} bytes at RGBA8 if each '
        'unique image is decoded once, excluding mip levels. No automatic deduplication assumed.',
        '', '![Lowest silhouette overlap for each set](changes.png)',
        '', 'The angle refers to the lowest IoU. The span and RGB columns show independent maxima over all views. '
        'Flags identify review cases, not release verdicts.', '',
        '| Set / pair | Min IoU | Angle | Max p95 at 40 m (px) | Max RGB error | Review |',
        '|---|---:|---:|---:|---:|---|',
    ])
    (folder/'report.md').write_text('\n'.join(overview+report)+'\n', encoding='utf8')
    make_sheet(folder/'changes.png', cases)
    print(f'{len(jobs)} near/far pairs, {len(rows)} projections, {len(costs)} GLBs')


def make_sheet(target, cases):
    page = Image.new('RGB', (1120, 207 + 242*len(cases)), plate.BACK)
    draw = ImageDraw.Draw(page)
    def text(x, y, msg, size=16, fill=plate.INK, face='Sans'):
        draw.text((x, y), msg, font=ImageFont.truetype('DejaVu'+face+'.ttf', size), fill=fill)
    text(28, 24, 'OROM    /    LR-066     •     GEOMETRY', 16, plate.MOSS, 'SansMono-Bold')
    text(27, 55, 'Where the silhouette changes', 35, plate.INK, 'Serif-Bold')
    text(29, 112, 'Lowest overlap per set', 16, plate.SUB)
    text(350, 112, 'Near', 16, plate.SUB)
    text(609, 112, 'Far', 16, plate.SUB)
    text(867, 112, 'Coverage change', 16, plate.SUB)
    for i, (group, (row, pa, pb)) in enumerate(cases.items()):
        y = 151 + 242*i
        models = [read_model(p)[0] for p in (pa, pb)]
        pics, (a, b), _ = matched(models, row['az'], row['el'])
        diff = Image.fromarray(np.array(COLORS, 'uint8')[a.astype('int8')+2*b.astype('int8')])
        draw.line((28, y, 1090, y), fill='#C1C6BC')
        text(28, y+36, group.upper(), 16, plate.MOSS, 'SansMono-Bold')
        text(28, y+68, row['key'].replace('_', ' '), 19, plate.INK, 'Sans-Bold')
        text(28, y+107, f"{row['az']}° az / {row['el']}° el", 15, plate.SUB)
        text(28, y+138, f"IoU {row['mask_iou']:.3f}", 16, plate.INK, 'SansMono-Bold')
        if group == 'materials':
            text(28, y+177, 'Untextured geometry only', 14, plate.SUB)
        for j, im in enumerate((*pics, diff)):
            page.paste(im.resize((222, 222), Image.Resampling.LANCZOS), (273 + j*262, y+10))
    y = page.height-40
    for x, label, col in ((28, 'Near only', 1), (186, 'Far only', 2), (335, 'Shared', 3)):
        draw.rectangle((x, y, x+16, y+16), fill=COLORS[col])
        text(x+25, y-2, label)
    text(535, y-2, 'Equal scale per row. Software projection, not game footage.', 15, plate.SUB)
    page.quantize(256, dither=Image.Dither.NONE).save(target)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('output', type=Path, help='empty output directory for all four reports')
    cli.add_argument('--pack', type=Path, default=SOURCE)
    cli.add_argument('--workers', type=int, choices=range(1, 5), default=2)
    args = cli.parse_args()
    controls()
    jobs = []
    for group in ('baseline', 'orchard', 'riverside', 'stone', 'timber', 'props', 'materials'):
        folder = args.pack if group == 'baseline' else args.pack/'lr061'/group
        close, far = sorted(folder.glob('*_near.glb')), sorted(folder.glob('*_far.glb'))
        require(close and len(close)==len(far), f'missing or unpaired meshes in {folder}')
        inv = json.loads((folder/'inventory.json').read_bytes())['assets']
        require(len(close) == len(inv), f'unlisted or missing pair in {group}')
        for a, b in zip(close, far):
            key = a.stem.removesuffix('_near')
            require(b.name == key+'_far.glb', 'unmatched LOD file')
            for lod, f in [('near', a), ('far', b)]:
                expected = inv[key]['lod'][lod]
                require(expected['file'] == f.name and hashlib.sha256(f.read_bytes()).hexdigest()
                        == expected['sha256'], f'inventory mismatch: {f}')
            jobs.append((group, key, a, b))
    args.output.mkdir(parents=True, exist_ok=True)
    require(not any(args.output.iterdir()), 'choose an empty output directory')
    with ProcessPoolExecutor(max_workers=args.workers) as pool:
        diagnostics(args.output, list(pool.map(measure, jobs)), jobs)


if __name__ == '__main__':
    main()
