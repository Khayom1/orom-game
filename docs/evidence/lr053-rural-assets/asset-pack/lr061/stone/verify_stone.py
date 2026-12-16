"""Check LR-064 GLBs, connected component contacts, scales and caps offline."""
from collections import Counter, defaultdict
import hashlib
import itertools
import json
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
PACK = HERE.parents[5]/'assets/rural/reference_pack_lr053/lr061/stone'
sys.path.insert(0, str(HERE.parents[1]))
from check import decode, require  # noqa: E402
from build import cross, dot  # noqa: E402

# Number of closed components, triangle caps and number of proxy boxes.
LIMITS = {'shoal': (11, 1200, 270, 0), 'verge': (6, 1050, 170, 3),
          'gravel': (16, 1050, 330, 0), 'boulder': (1, 500, 90, 1),
          'cleft': (2, 440, 90, 2), 'ford': (4, 500, 120, 4),
          'cairn': (5, 720, 220, 1), 'border': (7, 1020, 200, 7)}


def shells(pos, faces):
    # Merge matching positions across split normals, not nearby points.
    graph, volume, edges = defaultdict(set), defaultdict(float), Counter()
    for face in faces:
        a, b, c = [pos[i] for i in face]
        volume[a] += dot(a, cross(b, c)) / 6
        for aa, bb in ((a, b), (b, c), (c, a)):
            graph[aa].add(bb)
            edges[(aa, bb)] += 1
    require(all(n == edges[b, a] == 1 for (a, b), n in edges.items()), 'edge incidence')
    pending = set(graph)
    while pending:
        component, queue = set(), [pending.pop()]
        while queue:
            pt = queue.pop()
            component.add(pt)
            for neighbor in graph[pt]:
                if neighbor in pending:
                    pending.remove(neighbor)
                    queue.append(neighbor)
        require(sum(volume[p] for p in component) > 1e-9, 'signed volume')
        yield component


def hull(points):
    # Monotone chain of the XZ footprint.
    data = sorted(set((x, z) for x, _, z in points))

    def chain(seq):
        result = []
        for x, y in seq:
            while len(result) >= 2:
                (a, b), (c, d) = result[-2:]
                if (c-a)*(y-b) > (x-a)*(d-b):
                    break
                result.pop()
            result.append((x, y))
        return result[:-1]

    return chain(data) + chain(reversed(data))


def separate(a, b):
    for h in (a, b):
        for (x, y), (u, v) in zip(h, h[1:]+h[:1]):
            def span(part):
                projection = [px*(v-y)-py*(u-x) for px, py in part]
                return min(projection), max(projection)
            left, right = span(a), span(b)
            if left[1] < right[0] or right[1] < left[0]:
                return True
    return False


def geometry(pos, faces, key, count):
    parts = list(shells(pos, faces))
    require(len(parts) == count, 'component count')
    spans = sorted((min(p[1] for p in part), max(p[1] for p in part)) for part in parts)
    if key == 'cairn':
        require(spans[0][0] <= 0 and all(abs(a[1]-b[0]) < 1e-6
                for a, b in zip(spans, spans[1:])), 'stack seam height')
        floors = sorted(parts, key=lambda s: min(p[1] for p in s))
        for i in range(4):
            level = spans[i][1]
            for part in floors[i:i+2]:
                rim = hull([p for p in part if abs(p[1]-level) < 1e-6])
                # A common interior point at the contact height.
                require(len(rim) >= 3 and all(a*d-b*c > 0 for (a, b), (c, d)
                        in zip(rim, rim[1:]+rim[:1])), 'stack contact patch')
    else:
        require(all(-.035 < bottom <= 0 < top for bottom, top in spans), 'ground')
        for left, right in itertools.combinations(map(hull, parts), 2):
            require(separate(left, right), f'{key} overlapping projected hulls: '
                    f'{left[0]} {right[0]}')


def verify():
    inv = json.loads((PACK/'inventory.json').read_bytes())
    require(inv['base'] == 'a930c75f42c7c20c1b5058ff2200afbf2b640af3' and
            inv['license'] == 'CC0-1.0' and inv['units'] == 'metres' and inv['up'] == '+Y'
            and set(inv['assets']) == set(LIMITS), 'metadata')
    names, hashes = set(), set()
    totals = [[0, 0] for _ in range(2)]
    for key, asset in inv['assets'].items():
        count, near_cap, far_cap, proxy_count = LIMITS[key]
        boxes = ([asset['proxy_hint']] if asset['proxy_hint'] else []) + asset['side_proxy_hints']
        require(len(boxes) == proxy_count, 'proxy count')
        bounds, dimensions, triangles = {}, [], []
        for i, lod in enumerate(('near', 'far')):
            data = asset['lod'][lod]
            name = f'{key}_{lod}.glb'
            raw = (PACK/name).read_bytes()
            names.add(name)
            hashes.add(hashlib.sha256(raw).hexdigest())
            require(data['file'] == name and data['sha256'] == hashlib.sha256(raw).hexdigest()
                    and data['bytes'] == len(raw), 'asset identity')
            pos, _, _, faces, material = decode(raw)
            require(material == {'name': 'OROM_orchard_matte', 'alphaMode': 'OPAQUE',
                                 'pbrMetallicRoughness': {'metallicFactor': 0., 'roughnessFactor': .94}}
                    and data['material_slots'] == 1, 'material')
            require(len(faces) == data['triangles'] <= data['triangle_cap'] == (near_cap, far_cap)[i]
                    and len(pos) == data['vertices'] < 65536, 'budget')
            geometry(pos, faces, key, count)
            totals[i][0] += len(faces)
            totals[i][1] += len(raw)
            lo, hi = [[func(axis) for axis in zip(*pos)] for func in (min, max)]
            bounds[lod] = (lo, hi)
            dimensions.append([h-l for l, h in zip(lo, hi)])
            triangles.append(len(faces))
            require(all(abs(x-y)<1e-5 for x, y in zip(lo+hi, data['min_m']+data['max_m'])),
                    'inventory bounds')
            require(all(l < 0 < h for l, h in zip(lo, hi)), 'origin outside')
        require(triangles[1] < .32*triangles[0] and
                all(.90 < f/n < 1.10 for n, f in zip(*dimensions)), 'LOD envelope or reduction')
        variants = asset['scale_variants']
        require(set(variants) == {'small', 'nominal', 'large'} and
                .5 <= variants['small']['scale_xyz'][0] < variants['nominal']['scale_xyz'][0] ==
                1 < variants['large']['scale_xyz'][0] <= 1.5, 'scale range')
        for variant in variants.values():
            s = variant['scale_xyz'][0]
            require(variant['scale_xyz'] == [s]*3 and len(variant['boxes']) == proxy_count,
                    'uniform transform or proxy count')
            for lohi, (lo, hi) in bounds.items():
                scaled = variant['bounds'][lohi]
                require(all(abs(x*s-y)<1e-5 for x, y in
                            zip(lo+hi, scaled['min_m']+scaled['max_m'])), 'scale mismatch')
                for p, q in zip(boxes, variant['boxes']):
                    require(p['kind'] == 'box' and all(abs(x*s-y)<1e-6 for key2 in
                            ('size_m', 'center_m') for x, y in zip(p[key2], q[key2])), 'proxy scale')
                    require(abs(q['center_m'][1]-q['size_m'][1]*.5)<1e-6 and
                            all(0 < size and low*s <= center-size/2 < center+size/2 <= high*s
                                for size, center, low, high in zip(q['size_m'], q['center_m'], lo, hi)),
                            'proxy bounds')
        print(f'{key}: {count} stones; {triangles[0]} -> {triangles[1]} triangles; '
              f'{proxy_count} boxes; 3 scales')
    require(names == {p.name for p in PACK.glob('*.glb')} and len(hashes) == 16, 'GLB set')
    require(sum(t[1] for t in totals) <= 256*1024, 'GLB storage cap')
    with tempfile.TemporaryDirectory() as out:
        subprocess.run([sys.executable, '-B', str(HERE/'make_stone.py'), out], check=True)
        for name in names | {'inventory.json'}:
            require((Path(out)/name).read_bytes() == (PACK/name).read_bytes(), 'rebuild: '+name)
    print('Byte-identical rebuild: 16 GLBs + inventory. Near/far [triangles, bytes]:', totals)


if __name__ == '__main__':
    verify()
