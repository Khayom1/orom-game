"""Rebuild and read back OROM LR-063 plants plus LR-061 willow. Python stdlib."""
import hashlib
import json
import math
from pathlib import Path
import tempfile

from grow import HERE, PARENT, SOURCE, generate
from check import decode, require

PACK = HERE.parents[5] / 'assets/rural/reference_pack_lr053/lr061/riverside'
GROUND = set('reedbed sedge ravenna poppy gagea fritillary wheat maize cotton tamarisk '
             'boxthorn honeysuckle'.split())
GROUPS = set('sedge_patch spring_patch wheat_row scrub_patch'.split())


def head_band(pos, faces):
    """Max radial reach of the whole shell clipped at y=1.55 and y=2."""
    r = 0.
    for point in pos:
        if 1.55 <= point[1] <= 2.:
            r = max(r, math.hypot(point[0], point[2]))
    for tri in faces:
        for i, j in zip(tri, tri[1:]+tri[:1]):
            a, b = pos[i], pos[j]
            for h in (1.55, 2.):
                if a[1] < h < b[1] or b[1] < h < a[1]:
                    t = (h-a[1])/(b[1]-a[1])
                    r = max(r, math.hypot(*(a[k]+t*(b[k]-a[k]) for k in (0, 2))))
    return r


def verify(folder):
    inv = json.loads((PACK/'inventory.json').read_bytes())
    wanted = GROUND | GROUPS | {'willow'}
    require(set(inv['assets']) == wanted and inv['license'] == 'CC0-1.0'
            and inv['base'] == PARENT and inv['source'] == SOURCE
            and inv['up'] == '+Y' and inv['units'] == 'metres', 'inventory')
    shared = None
    checksums = set()
    names = set()
    nbytes = 0
    for key, entry in inv['assets'].items():
        require(set(entry['lod']) == {'near', 'far'}, 'pairs')
        if key == 'willow':
            require(entry['proxy_hint'] == dict(kind='box', size_m=[.2, 1.29, .2],
                                                 center_m=[0., .645, 0.]), 'trunk hint')
        else:
            require(entry['proxy_hint'] is None, 'no solid herb or shrub proxies')
        extent = []
        counts = []
        for lod in ('near', 'far'):
            spec = entry['lod'][lod]
            filename = key+'_'+lod+'.glb'
            names.add(filename)
            raw = (PACK/filename).read_bytes()
            digest = hashlib.sha256(raw).hexdigest()
            nbytes += len(raw)
            require(spec['file'] == filename and spec['sha256'] == digest
                    and digest not in checksums and spec['bytes'] == len(raw), 'file identity')
            checksums.add(digest)
            require(raw == (folder/filename).read_bytes(), 'determinism: '+filename)
            pos, _, _, faces, material = decode(raw)
            shared = shared or material
            require(material == shared and spec['material_slots'] == 1, 'material')
            require(spec['vertices'] == len(pos) and len(faces) == spec['triangles']
                    and len(faces) <= spec['triangle_cap'], 'geometry budget: '+filename)
            lo = list(map(min, zip(*pos)))
            hi = list(map(max, zip(*pos)))
            require(all(abs(a-b) < 1e-5 for a, b in zip(lo+hi, spec['min_m']+spec['max_m'])),
                    'bounds: '+filename)
            require(-.035 < lo[1] < .01 and lo[0] < 0 < hi[0] and lo[2] < 0 < hi[2],
                    'near-ground footprint: '+filename)
            extent.append([b-a for a, b in zip(lo, hi)])
            counts.append(len(faces))
            if key == 'willow':
                print('Willow', lod, f'head-band reach: {head_band(pos, faces):.4f} m')
        require(all(.95 < b/a < 1.05 for a, b in zip(*extent)), 'LOD extents: '+key)
        require(counts[1] <= counts[0]*.30, 'LOD saving: '+key)
    require(names == {p.name for p in PACK.glob('*.glb')} and nbytes <= 1024**2,
            'GLB file count and 1 MiB budget')
    require((PACK/'inventory.json').read_bytes() == (folder/'inventory.json').read_bytes(),
            'inventory reproducibility')
    for bad in (raw[:-1], b'bad!'+raw[4:], raw[:-2]+b'\xff\xff'):
        try:
            decode(bad)
        except ValueError:
            continue
        raise ValueError('accepted malformed GLB')
    print(f'{len(names)} distinct GLBs ({nbytes} bytes) + inventory verified; 3 bad inputs rejected')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as temp:
        generate(Path(temp))
        verify(Path(temp))
