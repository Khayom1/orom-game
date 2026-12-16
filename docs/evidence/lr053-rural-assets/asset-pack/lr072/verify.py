"""Read back the 24 original files; compare their pinned hosts and optional matched views."""
import argparse
from hashlib import sha1, sha256
import json
import math
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from check import decode, require, PACK

PIN = 'bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c'
INVENTORIES = {'orchard': '01364012464e88e65bd08ec312926a7959b6c15b',
               'riverside': '7f878381c82dd23c2536aae8a47771e1700921e5'}
HOSTS = {
    'apricot': ('orchard/training_apricot', ['blossom', 'fruit', 'autumn', 'dormant']),
    'apple': ('orchard/orchard_apple', ['autumn', 'dormant']),
    'pomegranate': ('orchard/split_pomegranate', ['juvenile', 'flowering', 'dormant']),
    'maize': ('riverside/maize', ['juvenile', 'stress', 'stubble']),
}
LODS = ('near', 'far')


def shape(points):
    """Order-, translation- and scale-independent position signature; ignore colours."""
    lo = [min(xs) for xs in zip(*points)]
    span = [max(xs)-a for xs, a in zip(zip(*points), lo)]
    require(min(span) > 0, 'flat bounding box')
    return frozenset(tuple(round((v-a)/s, 5) for v, a, s in zip(p, lo, span)) for p in points)


def trunk_reach(points, faces):
    """Clip to the [0, 2.15] slab. Include edge crossings of either plane."""
    reach = 0.
    for tri in faces:
        corners = [points[i] for i in tri]
        for (x, y, z), (xx, yy, zz) in zip(corners, corners[1:]+corners[:1]):
            if 0 <= y <= 2.15:
                reach = max(reach, math.hypot(x, z))
            for plane in (0, 2.15):
                if min(y, yy) < plane < max(y, yy):
                    u = (plane-y)/(yy-y)
                    reach = max(reach, math.hypot(x+(xx-x)*u, z+(zz-z)*u))
    return reach


def host_shapes(path):
    seen, material = set(), None
    for group, pin in INVENTORIES.items():
        blobs = (path/group/'inventory.json').read_bytes()
        require(sha1(f'blob {len(blobs)}\0'.encode()+blobs).hexdigest() == pin,
                'wrong host inventory: '+group)
        baseline = json.loads(blobs)['assets']
        for name, _ in HOSTS.values():
            host, key = name.split('/')
            if host != group:
                continue
            for level in LODS:
                meta = baseline[key]['lod'][level]
                raw = (path/group/(key+'_'+level+'.glb')).read_bytes()
                require(sha256(raw).hexdigest() == meta['sha256'], 'wrong host bytes')
                pos, _, _, _, surf = decode(raw)
                material = material or surf
                require(surf == material, 'host material')
                seen.add(shape(pos))
    require(len(seen) == 8, 'host signatures')
    return seen, material


def verify(folder, baseline):
    seen, material = host_shapes(baseline)
    inventory = json.loads((folder/'inventory.json').read_bytes())
    keys = [form+'_'+phase for form, (_, states) in HOSTS.items() for phase in states]
    entries = inventory['assets']
    require(inventory['up'] == '+Y' and inventory['units'] == 'metres'
            and inventory['base'] == PIN and inventory['license'] == 'CC0-1.0'
            and list(entries) == keys, 'unexpected inventory')
    expected, total = {'inventory.json'}, 0
    sums = {lod: [0, 0, 0] for lod in LODS}
    for key, entry in entries.items():
        form, phase = key.split('_')
        require(entry['phase'] == phase and entry['variant_of'] == 'lr061/'+HOSTS[form][0],
                'variant linkage: '+key)
        sizes, counts = [], []
        for level in LODS:
            meta = entry['lod'][level]
            name = key+'_'+level+'.glb'
            expected.add(name)
            raw = (folder/name).read_bytes()
            total += len(raw)
            pos, _, _, faces, surf = decode(raw)
            sig = shape(pos)
            require(sig not in seen, 'duplicate geometry including scale/recolour: '+name)
            seen.add(sig)
            require(sha256(raw).hexdigest() == meta['sha256'] and len(raw) == meta['bytes']
                    and name == meta['file'] and len(pos) == meta['vertices'], 'identity')
            require(surf == material and meta['material_slots'] == 1, 'material')
            require(len(faces) == meta['triangles'] <= meta['triangle_cap']
                    <= (6000 if level == 'near' else 1750), 'budget: '+name)
            sums[level] = [x+y for x, y in zip(sums[level], [len(faces), len(pos), len(raw)])]
            lo, hi = [[fn(a) for a in zip(*pos)] for fn in (min, max)]
            require(all(abs(a-b) <= 1e-5 for a, b in zip(lo+hi, meta['min_m']+meta['max_m']))
                    and -.035 < lo[1] < .01 and lo[0] < 0 < hi[0] and lo[2] < 0 < hi[2],
                    'bounds and contact: '+name)
            dims = [b-a for a, b in zip(lo, hi)]
            proxy = entry['proxy_hint']
            require((proxy is None) == (form == 'maize'), 'unexpected proxy')
            if proxy:
                require(proxy['kind'] == 'box' and proxy['center_m'] == [0, proxy['size_m'][1]/2, 0]
                        and all(0 < x <= y for x, y in zip(proxy['size_m'], dims)), 'core hint')
            if form == 'apricot':
                require(0.118 < trunk_reach(pos, faces) < .120, 'high-fork regression: '+name)
            sizes.append(dims)
            counts.append(len(faces))
        require(counts[1] <= .4*counts[0] and all(.95 <= y/x <= 1.05
                for x, y in zip(*sizes)), 'LOD bounds or savings: '+key)
    require(total <= 1024**2 and set(p.name for p in folder.iterdir()) == expected,
            'unexpected file or package size')
    for invalid in (raw[:-1], b'xxxx'+raw[4:], raw[:-2]+b'\xff\xff'):
        try:
            decode(invalid)
        except ValueError:
            continue
        raise ValueError('corrupt GLB accepted')
    require(shape([(0., 1., 2.), (1., 2., 3.)]) == shape([(5., 6., 9.), (1., 2., 7.)]),
            'scaled duplicate control')
    with tempfile.TemporaryDirectory() as work:
        subprocess.run([sys.executable, '-B', str(HERE/'seasons.py'), work], check=True)
        for name in expected:
            require((Path(work)/name).read_bytes() == (folder/name).read_bytes(),
                    'non-reproducible: '+name)
    print('24 distinct GLBs + inventory rebuilt, 8 host binaries verified. Triangles/vertices/bytes:', sums)
    return entries


def compare(folder, entries, out):
    import numpy as np
    from PIL import Image, ImageDraw
    import plate

    plate.PACK = folder
    w, h = 368, 300
    plate.CW = w
    for page, (stem, title) in enumerate((('orchard', 'High forks & harvest'),
                                          ('field', 'Courtyard & field'))):
        sheet = Image.new('RGB', (1104, h*6+222), plate.BACK)
        plate.draw = ImageDraw.Draw(sheet)
        plate.label(35, 21, 'OROM   /   SEASONAL STATES                                    LR-072   /   0'+str(page+1),
                    17, plate.MOSS, True, 'SansMono')
        plate.label(32, 54, title, 42, plate.INK, True, 'Serif')
        for col, text in enumerate(('NEAR', 'FAR')):
            plate.label(362+col*w, 118, text, 17, plate.SUB, True, 'SansMono')
        rows = list(entries.items())[page*6:page*6+6]
        for idx, (key, row) in enumerate(rows):
            pair = [plate.mesh(row['lod'][lod]['file']) for lod in LODS]
            overlap = []
            y = 151+idx*h
            species, detail = row['label'].split(' | ')
            plate.draw.line((35, y, 1069, y), fill='#c6cab8', width=2)
            for step in range(6):
                az = .47+step*math.pi/3
                eye = plate.normalize([math.sin(az), .17, math.cos(az)])
                side = plate.normalize(np.cross([0, 1, 0], eye))
                plate.CAM = np.array([side, -np.cross(eye, side), eye]).T
                pts = np.concatenate([p[0] for p in pair]) @ plate.CAM
                zoom = plate.SIZE*min((w-42)/np.ptp(pts[:, 0]), (h-48)/np.ptp(pts[:, 1]))
                mid = (pts.max(axis=0)+pts.min(axis=0))*.5
                shift = np.array([w/2, h/2-5, 0])*plate.SIZE-mid*zoom
                masks = []
                for col, model in enumerate(pair):
                    pic, mask = plate.render(model, zoom, shift, h-10)
                    require(mask.any() and not mask[:, [0, -1]].any()
                            and not mask[[0, -1], :].any(), 'empty or clipped: '+key)
                    masks.append(mask)
                    if step == 0:
                        sheet.paste(pic, (340+col*w, y+5))
                        px = zoom/plate.SIZE
                near, far = masks
                overlap.append((near & far).sum()/(near | far).sum())
            print(key, *(f'{v:.4f}' for v in overlap), flush=True)
            require(min(overlap) >= .80, 'mask mismatch: '+key)
            plate.label(35, y+41, species, 26, plate.INK, True)
            plate.label(36, y+83, detail, 18, plate.SUB)
            a, b = [row['lod'][lod]['triangles'] for lod in LODS]
            plate.label(36, y+125, f'{a:,} → {b:,} tri', 17, plate.MOSS, True, 'SansMono')
            plate.label(36, y+158, f'Min. mask IoU  {min(overlap):.3f}', 16, plate.SUB)
            length = max(x for x in (.05, .1, .25, .5, 1., 2.) if x*px < 149)
            end = 36+round(length*px)
            plate.draw.line((36, y+223, end, y+223), fill=plate.INK, width=2)
            for x in (36, end):
                plate.draw.line((x, y+218, x, y+228), fill=plate.INK, width=2)
            plate.label(end+10, y+212, f'{length:g} m', 16, plate.SUB, False, 'SansMono')
        plate.draw.line((35, y+h, 1069, y+h), fill='#c6cab8', width=2)
        plate.label(35, y+h+21, 'Matched light, framing and scale within each pair. Scale varies by row. GLB projection, not in-game.',
                    17, plate.INK)
        sheet.quantize(256, dither=Image.Dither.NONE).save(out/(stem+'.png'))


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--pack', type=Path, default=PACK/'lr072')
    cli.add_argument('--baseline', type=Path, default=PACK/'lr061')
    cli.add_argument('--plates', type=Path, help='Optional fresh output directory')
    args = cli.parse_args()
    rows = verify(args.pack, args.baseline)
    if args.plates:
        args.plates.mkdir(parents=True, exist_ok=True)
        if any(args.plates.iterdir()):
            cli.error('choose an empty output directory')
        compare(args.pack, rows, args.plates)
