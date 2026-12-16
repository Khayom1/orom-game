"""Read back frozen and repaired GLBs, prove the change is local, compare fixed silhouettes."""
import argparse
from hashlib import sha1, sha256
import json
import math
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from check import PACK, decode, require

BASE = 'bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c'
MANIFEST_PIN = '7f878381c82dd23c2536aae8a47771e1700921e5'
ASSETS = ('gagea', 'honeysuckle', 'spring_patch')


def blob(raw):
    return sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()


def parts(model, start, count):
    """Absolute coordinates, vertex normals and RGBA in indexed draw order."""
    pos, normals, color, faces, _ = model
    return [(pos[i], normals[i], color[i]) for f in faces[start:start+count] for i in f]


def unchanged_surfaces(key, old, fixed):
    if key == 'gagea':
        require(parts(old, 40, 132) == parts(fixed, 120, 132), 'stem or petal changed')
    elif key == 'spring_patch':
        require(parts(old, 0, 168) == parts(fixed, 0, 168), 'poppy changed')
    else:
        i = j = 0
        for group in (3, 3, 3, 3, 2):
            require(parts(old, i, 14) == parts(fixed, j, 14), 'main cane changed')
            i += 14
            j += 14
            for _ in range(group):
                require(parts(old, i, 8) == parts(fixed, j, 8), 'side stem changed')
                i += 16
                j += 28
                require(parts(old, i, 16) == parts(fixed, j, 16), 'paired flowers changed')
                i += 16
                j += 16
        require(i == len(old[3]) and j == len(fixed[3]), 'unverified petals')


def verify(pack, baseline):
    raw = (baseline/'inventory.json').read_bytes()
    require(blob(raw) == MANIFEST_PIN, 'wrong baseline inventory')
    frozen = json.loads(raw)['assets']
    proof = json.loads((pack/'inventory.json').read_bytes())
    require(proof['base'] == BASE and proof['source_inventory_blob'] == MANIFEST_PIN
            and proof['license'] == 'CC0-1.0' and proof['units'] == 'metres'
            and proof['up'] == '+Y' and proof['replacement_tier'] == 'far', 'replacement identity')
    require(tuple(proof['assets']) == ASSETS, 'unexpected assets')
    expected = {'inventory.json'}
    data = {}
    for key, record in proof['assets'].items():
        models = []
        for level in ('near', 'far'):
            item = record['source_'+level]
            name = f'{key}_{level}.glb'
            orig = (baseline/name).read_bytes()
            require(item['file'] == f'assets/rural/reference_pack_lr053/lr061/riverside/{name}'
                    and blob(orig) == item['git_blob']
                    and sha256(orig).hexdigest() == frozen[key]['lod'][level]['sha256'],
                    'wrong frozen mesh '+name)
            models.append(decode(orig))
        name = key+'_repaired_far.glb'
        expected.add(name)
        row = record['far']
        newraw = (pack/name).read_bytes()
        require(row['file'] == name and sha256(newraw).hexdigest() == row['sha256']
                and len(newraw) == row['bytes'] <= row['byte_cap'], 'repaired far file')
        models.append(decode(newraw))
        near, old, new = models
        require(len(new[3]) == row['triangles'] <= row['triangle_cap'] <= .4*len(near[3])
                and len(new[0]) == row['vertices'], 'repaired budget')
        require(new[4] == old[4] == near[4] and row['material_slots'] == 1, 'material change')
        dims = []
        for p, *_ in models:
            lo, hi = [[f(a) for a in zip(*p)] for f in (min, max)]
            dims.append([b-a for a, b in zip(lo, hi)])
        require(all(abs(a-b) < 1.e-5 for a,b in zip(lo+hi,row['min_m']+row['max_m']))
                and -.035 < lo[1] < .012 and lo[0] < 0 < hi[0] and lo[2] < 0 < hi[2]
                and all(.95 <= n/m <= 1.05 for m,n in zip(dims[0], dims[2])),
                'repaired bounds/scale')
        unchanged_surfaces(key, old, new)
        data[key] = models
    require(expected == {p.name for p in pack.iterdir()}, 'extra asset files')
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([sys.executable, '-B', str(HERE/'build_lod.py'), tmp], check=True)
        require(all((Path(tmp)/f).read_bytes() == (pack/f).read_bytes() for f in expected),
                'binary or inventory rebuild changed')
    for broken in (newraw[:-1], b'xxxx'+newraw[4:], newraw[:-2]+b'\xff\xff'):
        try:
            decode(broken)
        except ValueError:
            continue
        raise ValueError('invalid mesh accepted')
    print('6 frozen GLB pins, 3 rebuilt GLBs + inventory, exact unaffected components, 3 negative controls')
    return data


def masks(positions, view, size):
    import numpy as np
    from PIL import Image, ImageDraw
    a, h = map(math.radians, view)
    camera = np.array([[math.cos(a), 0, -math.sin(a)],
                       [math.sin(h)*math.sin(a), -math.cos(h), math.sin(h)*math.cos(a)]])
    xyz = [p @ camera.T for p, _ in positions]
    baseline = np.concatenate(xyz[:2])
    center = (baseline.max(0)+baseline.min(0))/2
    scale = (size-(12 if size == 224 else 70))/np.ptp(baseline,axis=0).max()
    samples = []
    for p, (_, f) in zip(xyz, positions):
        coord = np.rint((p-center)*scale+(size-1)*.5).astype(int)
        require(coord.min() >= 1 and coord.max() <= size-2, 'clipped polygon')
        image = Image.new('1',(size,size))
        draw = ImageDraw.Draw(image)
        for tri in coord[f].reshape(-1,6).tolist():
            draw.polygon(tri,fill=1)
        samples.append(np.array(image))
    n, previous, fixed = samples
    scores = [float((n&other).sum()/(n|other).sum()) for other in (previous, fixed)]
    inside = [float((n&other).sum()/n.sum()) for other in (previous, fixed)]
    extra = [float((other&~n).sum()/n.sum()) for other in (previous, fixed)]
    return scores, inside, extra


def compare(data, dest):
    import csv
    import numpy as np
    from PIL import Image, ImageDraw
    import plate
    original = [(a,12) for a in range(0,180,30)]
    holdout = [(a, h) for a in range(0,360,15) for h in (0,12,29,55)]
    firsts = {k: [] for k in data}
    allcams = {k: [] for k in data}
    with (dest/'scores.csv').open('w', newline='', encoding='utf-8') as fp:
        writer = csv.writer(fp, lineterminator='\n')
        writer.writerow(['asset','protocol','azimuth_deg','pitch_deg','old_iou','repaired_iou',
                         'old_near_coverage','repaired_near_coverage','old_excess','repaired_excess'])
        for key, models in data.items():
            pos = [(np.array(m[0]), np.array(m[3])) for m in models]
            for rule, angles, size, results in (
                    ('historical', original, 224, firsts), ('dense', holdout, 480, allcams)):
                for angle in angles:
                    overlap, coverage, excess = masks(pos, angle, size)
                    require(overlap[1] > overlap[0], f'not improved: {key}, {rule}, {angle}')
                    writer.writerow([key,rule,*angle,*[f'{a:.5f}' for a in overlap+coverage+excess]])
                    results[key].append(overlap)
                a,b = np.array(results[key]).min(0)
                require(b >= (.88 if rule == 'historical' else .84), 'min silhouette')
                print(f'{key} {rule}: {a:.5f} → {b:.5f} ({len(angles)} comparisons)')
    # Account for viewing/antialiasing separately from binary mask scores.
    # All nine panes use the same light and exact frozen-pair fit within a row.
    w,h,margin = 300,265,26
    plate.CW = w
    sheet = Image.new('RGB',(3*w+2*margin, 158+3*h+66), plate.BACK)
    plate.draw = ImageDraw.Draw(sheet)
    plate.label(margin,20,'OROM / LR-080                                               REFERENCE GROUND COVERS',
                16,plate.MOSS,True,'SansMono')
    plate.label(margin,52,'Where the silhouette went',37,plate.INK,True,'Serif')
    for x,label in enumerate(('PINNED NEAR','ORIGINAL FAR','REPAIRED FAR')):
        plate.label(margin+w*x+12,113,label,17,plate.SUB,True,'SansMono')
    for row,(key, models) in enumerate(data.items()):
        choice = min(range(6),key=lambda i:firsts[key][i][0])
        az, el = map(math.radians,original[choice])
        eye = plate.normalize([math.sin(az)*math.cos(el), math.sin(el), math.cos(az)*math.cos(el)])
        right = plate.normalize(np.cross([0,1,0],eye))
        plate.CAM = np.array([right, -np.cross(eye,right), eye]).T
        photos = []
        for p,n,color,f,_ in models:
            light = np.maximum(0,np.array(n)@plate.SUN)*.74+.41
            photos.append((np.array(p), np.array(color)[:,:3]/255*light[:,None], np.array(f)))
        env = np.concatenate([r[0] for r in photos[:2]])@plate.CAM
        center = (env.min(0)+env.max(0))*.5
        scale = plate.SIZE*min((w-36)/np.ptp(env[:,0]), (h-86)/np.ptp(env[:,1]))
        shift = np.array([w*.5,(h-51)*.5,0])*plate.SIZE-center*scale
        y = 145+row*h
        plate.draw.line((margin,y,sheet.width-margin,y), fill='#c6cab8',width=2)
        for col,photo in enumerate(photos):
            rgb,mask = plate.render(photo,scale,shift,h-52)
            require(mask.any() and not mask[:,[0,-1]].any()
                    and not mask[[0,-1],:].any(),'render clipped')
            sheet.paste(rgb,(margin+col*w,y+5))
        plate.label(margin+10,y+h-40,key.replace('_',' ').title(),19,plate.INK,True)
        a,b = firsts[key][choice]
        plate.label(margin+w+13,y+h-38,f'{a:.3f} IoU at {original[choice][0]}°',17,plate.SUB)
        plate.label(margin+2*w+13,y+h-38,f'{b:.3f} IoU at {original[choice][0]}°',17,plate.MOSS)
    plate.label(margin,sheet.height-45,'Worst original angle in each row. Same framing within row. GLB software rendering; not gameplay.',16)
    sheet.quantize(256,dither=Image.Dither.NONE).save(dest/'comparison.png')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--pack', type=Path, default=PACK/'lr080/ground-lod')
    parser.add_argument('--baseline', type=Path, default=PACK/'lr061/riverside')
    parser.add_argument('--views', type=Path, help='new directory for CSV and illustration')
    args = parser.parse_args()
    data = verify(args.pack, args.baseline)
    if args.views:
        args.views.mkdir(parents=True,exist_ok=True)
        if any(args.views.iterdir()):
            parser.error('choose an empty views directory')
        compare(data,args.views)
