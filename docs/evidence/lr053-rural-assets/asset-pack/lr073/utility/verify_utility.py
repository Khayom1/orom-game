"""Static GLB/rebuild tests, plus optional matched-scale views and silhouette metrics."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import tempfile

from make_utility import BASE, HERE, LIMITS, build
from check import decode, require

PACK = HERE.parents[5]/'assets/rural/reference_pack_lr053/lr073/utility'
ANGLES = (30, -38, 78, 0, 143, 202)


def verify(pack):
    inv = json.loads((pack/'inventory.json').read_bytes())
    require((inv['base'], inv['license'], inv['units'], inv['up']) ==
            (BASE, 'CC0-1.0', 'metres', '+Y'), 'source identity')
    require(set(inv['assets']) == set(LIMITS), 'form count')
    hashes = set()
    totals = {tier: [0, 0] for tier in ('near', 'far')}
    material = None
    for key, asset in inv['assets'].items():
        tiers = []
        for index, tier in enumerate(totals):
            meta = asset['lod'][tier]
            filename = f'{key}_{tier}.glb'
            raw = (pack/filename).read_bytes()
            digest = hashlib.sha256(raw).hexdigest()
            require(meta['file'] == filename and meta['bytes'] == len(raw)
                    and meta['sha256'] == digest and digest not in hashes, 'identity')
            hashes.add(digest)
            pos, normals, colors, faces, mat = decode(raw)
            material = material or mat
            require(material == mat and meta['material_slots'] == 1, 'shared appearance')
            require(len(faces) == meta['triangles'] <= meta['triangle_cap'] ==
                    LIMITS[key][index+1] and len(pos) == meta['vertices'], 'geometry budget')
            low, high = [[f(axis) for axis in zip(*pos)] for f in (min, max)]
            require(all(abs(a-b) < 1e-6 for a, b in zip(low+high, meta['min_m']+meta['max_m'])),
                    'bounds')
            require(low[1] == 0 and low[0] < 0 < high[0] and low[2] < 0 < high[2], 'pivot')
            # Across the closed shells the signed volume must be positive.
            volume = sum(pos[i][0] * (pos[j][1]*pos[k][2]-pos[k][1]*pos[j][2])
                         for a, b, c in faces for i, j, k in ((a,b,c), (b,c,a), (c,a,b)))/6
            require(math.isfinite(volume) and volume > 0, 'winding')
            totals[tier][0] += len(faces)
            totals[tier][1] += len(raw)
            tiers.append((len(faces), [b-a for a,b in zip(low,high)]))
        (close, spans), (far, reduced) = tiers
        require(far <= .35*close, key+' far triangle reduction')
        require(all(.87 <= a/b <= 1.13 for a,b in zip(reduced, spans)), key+' LOD extent')
        print(f'{key:<10} {close:4d} -> {far:3d} tri   {spans[0]:.3f} x {spans[1]:.3f} x {spans[2]:.3f} m')
    with tempfile.TemporaryDirectory() as folder:
        dest = Path(folder)
        build(dest)
        require({f.name for f in dest.iterdir()} == {f.name for f in pack.iterdir()}, 'unexpected files')
        for f in dest.iterdir():
            require(f.read_bytes() == (pack/f.name).read_bytes(), 'rebuild mismatch: '+f.name)
    print('Triangles and bytes:', totals)
    require(sum(s[1] for s in totals.values()) <= 512*1024, 'source bytes')
    for bad in (raw[:-1], b'xxxx'+raw[4:], raw[:-2]+b'\xff\xff'):
        try:
            decode(bad)
        except ValueError:
            continue
        raise ValueError('malformed GLB accepted')
    print('16 GLBs + inventory rebuilt exactly. Three malformed containers/indices rejected.')
    return inv['assets']


def support_check(pack):
    from contact import contacts
    total = 0
    for source in sorted(pack.glob('*.glb')):
        pos, _, _, faces, _ = decode(source.read_bytes())
        total += contacts(pos, faces)
    # Regression: moving just the foliage above the stems must produce a failure.
    pos, _, _, faces, _ = decode((pack/'nursery_far.glb').read_bytes())
    from contact import components
    changed = list(pos)
    group = max(components(faces, pos), key=lambda g: max(pos[i][1] for f in g for i in faces[f]))
    for i in {i for f in group for i in faces[f]}:
        x, y, z = pos[i]
        changed[i] = (x, y+.2, z)
    try:
        contacts(changed, faces)
    except ValueError as exc:
        require('unsupported components' in str(exc), 'wrong rejection')
    else:
        raise ValueError('floating crown went undetected')
    print(f'{total} geometric components connected within 16 props; floating crown rejected.')


def illustrate(pack, entries, path):
    import numpy as np
    import plate
    from PIL import Image, ImageDraw, ImageFont
    plate.PACK = pack
    page = Image.new('RGB', (1140, 2430), plate.BACK)
    draw = ImageDraw.Draw(page)
    def label(x, y, s, size=17, color=plate.SUB, face='Sans'):
        font = ImageFont.truetype('DejaVu'+face+'.ttf', size)
        draw.text((x, y), s, font=font, fill=color)
    label(34, 30, 'OROM   /   LR-073     •     ОБЁРӢ ВА БОҒДОРӢ', 16, plate.MOSS, 'SansMono-Bold')
    label(33, 61, 'Along the water line', 36, plate.INK, 'Serif-Bold')
    label(514, 82, 'NEAR', face='SansMono-Bold')
    label(937, 82, 'FAR', face='SansMono-Bold')
    for row, (key, entry) in enumerate(entries.items()):
        top = 134 + row*275
        draw.line((34, top, 1106, top), fill='#bfc9b6', width=2)
        name, descriptor = entry['label'].split(' | ')
        label(34, top+37, f'0{row+1}  /', 16, plate.MOSS, 'SansMono-Bold')
        label(34, top+72, name, 24, plate.INK, 'Sans-Bold')
        label(34, top+112, descriptor, 16)
        near, far = [entry['lod'][lod] for lod in ('near', 'far')]
        label(34, top+161, f"{near['triangles']:,} → {far['triangles']:,}  tri", 16, plate.MOSS, 'SansMono-Bold')
        pair = [plate.mesh(f['file']) for f in (near, far)]
        ious = []
        for angle in ANGLES:
            t = np.deg2rad(angle)
            eye = plate.normalize([np.sin(t), .50, np.cos(t)])
            right = plate.normalize(np.cross([0,1,0], eye))
            plate.CAM = np.array([right, -np.cross(eye, right), eye]).T
            both = np.concatenate([mesh[0] for mesh in pair]) @ plate.CAM
            mid = (both.max(axis=0)+both.min(axis=0))*.5
            scale = plate.SIZE*min(378/np.ptp(both[:, 0]), 228/np.ptp(both[:, 1]))
            origin = np.array([plate.CW*.5, 131, 0])*plate.SIZE - mid*scale
            masks = []
            for col, model in enumerate(pair):
                image, mask = plate.render(model, scale, origin, 262)
                masks.append(mask)
                require(mask.any() and not mask[[0,-1],:].any() and not mask[:,[0,-1]].any(),
                        key+' clipped or empty')
                if angle == 30:
                    page.paste(image, (271+plate.CW*col, top+6))
            a, b = masks
            ious.append((a & b).sum()/(a | b).sum())
            if angle == 30:
                metres = max(x for x in (.05, .10, .25, .50, 1) if x*scale/plate.SIZE <= 136)
                end = 34+round(metres*scale/plate.SIZE)
                draw.line((34, top+220, end, top+220), fill=plate.INK, width=2)
                for x in (34, end):
                    draw.line((x, top+215, x, top+225), fill=plate.INK, width=2)
                label(end+11, top+210, f'{metres:g} m', 15, plate.SUB, 'SansMono')
        print(key, 'silhouette IoU:', ' '.join(f'{v:.3f}' for v in ious))
        require(min(ious) >= .84, key+' silhouette loss')
    draw.line((34, 2334, 1106, 2334), fill='#bfc9b6', width=2)
    label(34, 2366, 'Matched camera and scale per pair. Software views of the GLB files, not in-game footage.')
    page.quantize(256, dither=Image.Dither.NONE).save(path)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--pack', type=Path, default=PACK)
    parser.add_argument('--plate', type=Path)
    parser.add_argument('--contacts', action='store_true', help='enable NumPy shell-intersection test')
    args = parser.parse_args()
    entries = verify(args.pack)
    if args.contacts or args.plate:
        support_check(args.pack)
    if args.plate:
        illustrate(args.pack, entries, args.plate)
