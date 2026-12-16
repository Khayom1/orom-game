"""Independently inspect committed GLB bytes. stdlib; run python3 check.py."""
import hashlib
import json
import math
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
PACK = HERE.parents[3] / 'assets/rural/reference_pack_lr053'
BUDGETS = {'apricot': (7300, 1300), 'blossom': (3000, 550), 'wall': (1800, 500),
           'prunings': (1650, 450), 'crate': (1000, 225)}
BASE = 'e9421b6f6cc0d0ed65f31fcba5396abb15728cd9'


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def decode(raw):
    magic, version, size, js, tag = struct.unpack_from('<4sIII4s', raw)
    require((magic, version, size, tag) == (b'glTF', 2, len(raw), b'JSON'), 'container')
    meta = json.loads(raw[20:20+js])
    length, kind = struct.unpack_from('<I4s', raw, 20+js)
    bin_data = memoryview(raw)[28+js:]
    require(len(bin_data) == length and kind == b'BIN\0', 'binary chunk')
    require(len(meta['buffers']) == 1 and set(meta['buffers'][0]) == {'byteLength'}
            and 0 <= length-meta['buffers'][0]['byteLength'] <= 3, 'embedded buffer')
    require(len(meta['nodes']) == len(meta['meshes']) == len(meta['materials']) == 1
            and len(meta['meshes'][0]['primitives']) == 1 and 'images' not in meta
            and 'textures' not in meta and meta['materials'][0]['alphaMode'] == 'OPAQUE',
            'one opaque surface')
    require(set(meta['nodes'][0]) == {'name', 'mesh'} and meta['nodes'][0]['mesh'] == 0,
            'no transforms')
    primitive = meta['meshes'][0]['primitives'][0]
    require(primitive.get('mode', 4) == 4 and primitive['material'] == 0, 'triangle mesh')

    def get(i, fmt, typ, code):
        a = meta['accessors'][i]
        v = meta['bufferViews'][a['bufferView']]
        offset = v['byteOffset']
        stop = offset+v['byteLength']
        require((a['type'], a['componentType']) == (typ, code)
                and stop <= meta['buffers'][0]['byteLength'] and offset % 4 == 0
                and struct.calcsize(fmt)*a['count'] == v['byteLength'], 'accessor')
        return list(struct.iter_unpack(fmt, bin_data[offset:stop]))

    attr = primitive['attributes']
    pos = get(attr['POSITION'], '<3f', 'VEC3', 5126)
    norm = get(attr['NORMAL'], '<3f', 'VEC3', 5126)
    color = get(attr['COLOR_0'], '<4B', 'VEC4', 5121)
    idx = get(primitive['indices'], '<H', 'SCALAR', 5123)
    require(len(idx) % 3 == 0 and len(pos) == len(norm) == len(color), 'accessor counts')
    require(all(math.isfinite(x) for v in pos for x in v), 'positions')
    require(all(abs(math.hypot(*n)-1.) < 2e-5 for n in norm), 'normals')
    require(meta['accessors'][attr['COLOR_0']]['normalized'] and
            all(c[3] == 255 for c in color), 'alpha')
    require({i[0] for i in idx} == set(range(len(pos))), 'index coverage')
    faces = [tuple(v[0] for v in idx[i:i+3]) for i in range(0, len(idx), 3)]
    edges = {}
    for a, b, c in faces:
        x, y, z = (p-q for p, q in zip(pos[b], pos[a]))
        s, t, u = (p-q for p, q in zip(pos[c], pos[a]))
        n = (y*u-z*t, z*s-x*u, x*t-y*s)
        require(math.hypot(*n) > 1e-9, 'zero-area face')
        require(sum(v*w for k in (a, b, c) for v, w in zip(n, norm[k])) > 0,
                'normal faces inward')
        for i, j in [(a, b), (b, c), (c, a)]:
            pair = pos[i], pos[j]
            edges[pair] = edges.get(pair, 0)+1
    require(all(edges.get((b, a)) == ct for (a, b), ct in edges.items()), 'open surface')
    return pos, norm, color, faces, meta['materials'][0]


def verify():
    inv = json.loads((PACK/'inventory.json').read_bytes())
    require(inv['base'] == BASE and inv['license'] == 'CC0-1.0' and inv['units'] == 'metres'
            and set(inv['assets']) == set(BUDGETS), 'inventory')
    shared = None
    total = 0
    examples = {}
    for key, asset in inv['assets'].items():
        item = {}
        for i, lod in enumerate(('near', 'far')):
            f = asset['lod'][lod]
            name = key+'_'+lod+'.glb'
            raw = (PACK/name).read_bytes()
            total += len(raw)
            require(f['file'] == name and f['bytes'] == len(raw) and
                    f['sha256'] == hashlib.sha256(raw).hexdigest(), 'identity')
            pos, norm, color, faces, material = decode(raw)
            shared = shared or material
            require(shared == material and f['material_slots'] == 1, 'material consistency')
            require(len(pos) == f['vertices'] and len(faces) == f['triangles'] and
                    len(faces) <= f['triangle_cap'] == BUDGETS[key][i], 'triangle budget')
            low = [min(v) for v in zip(*pos)]
            high = [max(v) for v in zip(*pos)]
            require(all(abs(a-b) < 1e-5 for a, b in zip(low+high, f['min_m']+f['max_m'])),
                    'bounds')
            require(-.035 < low[1] < .01 and low[0] < 0 < high[0] and low[2] < 0 < high[2],
                    'ground contact')
            dimensions = [b-a for a, b in zip(low, high)]
            proxy = asset['proxy_hint']
            require((proxy is None) == (key == 'blossom'), 'proxy count')
            if proxy:
                require(proxy['kind'] == 'box' and
                        all(0 < s <= size+.003 for size, s in zip(dimensions, proxy['size_m']))
                        and abs(proxy['center_m'][1] - proxy['size_m'][1]*.5) < .001,
                        'proxy size and foot')
            item[lod] = (len(faces), dimensions)
            examples[name] = raw
        close, distant = item['near'], item['far']
        require(distant[0] <= .45*close[0], 'LOD saving')
        require(all(.82 <= b/a <= 1.18 for a, b in zip(close[1], distant[1])), 'LOD extent')
        print(f"{key}: {close[0]} -> {distant[0]} ({100*(1-distant[0]/close[0]):.1f}% fewer)")
    require(total <= 800*1024 and {p.name for p in PACK.glob('*.glb')} == set(examples),
            'pack size or unlisted meshes')
    for bad in [raw[:-1], b'xxxx'+raw[4:], raw[:-2]+b'\xff\xff']:
        try:
            decode(bad)
        except ValueError:
            continue
        raise ValueError('negative control accepted')
    print(f'{total} GLB bytes; 3 malformed containers/indices rejected')
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run([sys.executable, str(HERE/'build.py'), folder], check=True)
        for name in [*examples, 'inventory.json']:
            require((Path(folder)/name).read_bytes() == (PACK/name).read_bytes(),
                    'non-reproducible: '+name)
    print('10 GLBs + inventory rebuilt byte-for-byte')


if __name__ == '__main__':
    verify()
