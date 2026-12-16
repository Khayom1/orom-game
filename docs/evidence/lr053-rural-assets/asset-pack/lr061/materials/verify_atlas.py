"""Independent LR-066 texture and geometry readback; optional bilinear GLB plate."""
import argparse
import collections
import hashlib
import json
import math
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import zlib

HERE = Path(__file__).resolve().parent
PACK = HERE.parents[5] / 'assets/rural/reference_pack_lr053/lr061/materials'
CELLS = {'stone': (0, 0), 'timber': (128, 0), 'vegetation': (0, 128), 'props': (128, 128)}
CAPS = {'stone': (340, 80), 'timber': (180, 38), 'vegetation': (880, 240), 'props': (820, 160)}
MATERIAL = {'name': 'OROM_field_atlas_01', 'alphaMode': 'OPAQUE',
            'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': .94,
                                     'baseColorTexture': {'index': 0}}}


def check(success, msg):
    if not success:
        raise ValueError(msg)


def identity(meta, raw):
    check(meta['bytes'] == len(raw) and meta['sha256'] == hashlib.sha256(raw).hexdigest(), 'hash')


def texels(raw):
    # Only the writer's deliberately narrow RGB8, filter-zero PNG profile.
    check(raw[:8] == b'\x89PNG\r\n\x1a\n', 'PNG signature')
    offset, chunks = 8, []
    while offset < len(raw):
        size, tag = struct.unpack_from('>I4s', raw, offset)
        body = raw[offset+8:offset+8+size]
        crc, = struct.unpack_from('>I', raw, offset+8+size)
        check(zlib.crc32(tag+body) == crc, 'PNG checksum')
        chunks.append((tag, body))
        offset += size+12
    check([tag for tag, _ in chunks] == [b'IHDR', b'IDAT', b'IEND'] and
          struct.unpack('>2I5B', chunks[0][1]) == (256, 256, 8, 2, 0, 0, 0), 'PNG profile')
    rows = zlib.decompress(chunks[1][1])
    check(len(rows) == 256*769 and not any(rows[::769]), 'PNG rows')
    pixels = [rows[i:i+3] for y in range(256) for i in range(y*769+1, (y+1)*769, 3)]
    for x0, y0 in CELLS.values():
        unique = set()
        for y in range(128):
            for x in range(128):
                i = x0+min(119, max(8, x))
                j = y0+min(119, max(8, y))
                c = pixels[(y0+y)*256+x0+x]
                check(c == pixels[j*256+i], 'bad extruded texel')
                unique.add(c)
        check(len(unique) >= 12, 'flat tile')
    return b''.join(pixels)


def read_mesh(raw, name, image):
    magic, version, size, js_len, tag = struct.unpack_from('<4sIII4s', raw)
    check((magic, version, size, tag) == (b'glTF', 2, len(raw), b'JSON'), 'container')
    meta = json.loads(raw[20:20+js_len])
    length, kind = struct.unpack_from('<I4s', raw, 20+js_len)
    data = raw[28+js_len:]
    check(len(data) == length and kind == b'BIN\0' and len(meta['buffers']) == 1
          and set(meta['buffers'][0]) == {'byteLength'}
          and 0 <= length-meta['buffers'][0]['byteLength'] <= 3, 'binary chunk')
    check(len(meta['nodes']) == len(meta['meshes']) == len(meta['images']) == 1 and
          len(meta['meshes'][0]['primitives']) == 1 and
          meta['textures'] == [{'source': 0, 'sampler': 0}] and meta['materials'] == [MATERIAL]
          and meta['samplers'] == [{'minFilter': 9729, 'magFilter': 9729,
                                    'wrapS': 33071, 'wrapT': 33071}], 'textured primitive')
    check(meta['nodes'][0]['mesh'] == 0 and set(meta['nodes'][0]) == {'mesh', 'name'}, 'node')
    p = meta['meshes'][0]['primitives'][0]
    check(p.get('mode', 4) == 4 and p['material'] == 0 and
          set(p['attributes']) == {'POSITION', 'NORMAL', 'TEXCOORD_0'}, 'attributes')

    def view(index):
        v = meta['bufferViews'][index]
        off, count = v['byteOffset'], v['byteLength']
        check(v['buffer'] == 0 and off % 4 == 0 and 0 <= off < off+count <=
              meta['buffers'][0]['byteLength'], 'view')
        return data[off:off+count]

    im = meta['images'][0]
    check('uri' not in im and im['mimeType'] == 'image/png' and
          view(im['bufferView']) == image, 'embedded PNG drift')

    def read(key, fmt, typ, code=5126):
        i = p['indices'] if key == 'indices' else p['attributes'][key]
        a = meta['accessors'][i]
        values = list(struct.iter_unpack(fmt, view(a['bufferView'])))
        check((a['type'], a['componentType'], a['count']) == (typ, code, len(values))
              and all(math.isfinite(x) for v in values for x in v), 'accessor: '+key)
        return values

    points = read('POSITION', '<3f', 'VEC3')
    normals = read('NORMAL', '<3f', 'VEC3')
    uv = read('TEXCOORD_0', '<2f', 'VEC2')
    indices = [x for x, in read('indices', '<H', 'SCALAR', 5123)]
    check(len(points) == len(normals) == len(uv) and not len(indices) % 3 and
          set(indices) == set(range(len(points))) and
          all(abs(math.hypot(*n)-1) < 2e-5 for n in normals), 'vertex coverage')
    for pair in uv:
        for x, origin in zip(pair, CELLS[name]):
            coord = 256*x-origin
            check(8.5 <= coord <= 119.5, 'UV outside assigned interior')
            # Conservative bilinear footprint bound through 8:1 downsampling
            # (samplers themselves request level zero only).
            for step in (1, 2, 4, 8):
                q = coord/step-.5
                check(0 <= math.floor(q) <= math.ceil(q) < 128/step, 'cell bleed')
    faces = [indices[i:i+3] for i in range(0, len(indices), 3)]
    edges = collections.Counter()
    volume = 0
    for a, b, c in faces:
        x, y, z = [i-j for i, j in zip(points[b], points[a])]
        r, s, t = [i-j for i, j in zip(points[c], points[a])]
        n = y*t-z*s, z*r-x*t, x*s-y*r
        area = math.hypot(*n)
        check(area > 1e-10 and sum(i*j for k in (a, b, c)
                                  for i, j in zip(n, normals[k])) > 0, 'area/winding')
        volume += sum(i*j for i, j in zip(points[a], n))
        du, dv = [i-j for i, j in zip(uv[b], uv[a])]
        u, v = [i-j for i, j in zip(uv[c], uv[a])]
        check(abs(du*v-dv*u) > 1e-9, 'zero UV area')
        for i, j in ((a, b), (b, c), (c, a)):
            edges[points[i], points[j]] += 1
    check(volume > 0 and all(edges[b, a] == n for (a, b), n in edges.items()), 'open geometry')
    return points, normals, uv, faces


def negative_controls(image, sample):
    meta = json.loads(sample[20:20+struct.unpack_from('<I', sample, 12)[0]])
    start = 28+struct.unpack_from('<I', sample, 12)[0]
    primitive = meta['meshes'][0]['primitives'][0]
    views = meta['bufferViews']

    def byte_offset(accessor):
        return start+views[meta['accessors'][accessor]['bufferView']]['byteOffset']

    uv = byte_offset(primitive['attributes']['TEXCOORD_0'])
    a, b = struct.unpack_from('<2H', sample, byte_offset(primitive['indices']))
    png = start+views[meta['images'][0]['bufferView']]['byteOffset']
    for offset, replacement, expected in [
            (uv+8*a, struct.pack('<2f', .75, .75), 'UV outside assigned interior'),
            (uv+8*b, sample[uv+8*a:uv+8*a+8], 'zero UV area'),
            (png, b'!', 'embedded PNG drift')]:
        changed = bytearray(sample)
        changed[offset:offset+len(replacement)] = replacement
        try:
            read_mesh(changed, 'stone', image)
        except ValueError as error:
            check(str(error) == expected, 'wrong failure: '+str(error))
        else:
            raise ValueError('accepted '+expected)
    print('Rejected a cross-tile UV, collapsed UV triangle and mismatched embedded image.')


def verify():
    inv = json.loads((PACK/'inventory.json').read_bytes())
    image = (PACK/'atlas.png').read_bytes()
    identity(inv['atlas'], image)
    check(inv['material'] == MATERIAL and inv['license'] == 'CC0-1.0' and
          inv['base'] == 'a930c75f42c7c20c1b5058ff2200afbf2b640af3' and
          set(inv['assets']) == set(CELLS) and len(image) <= 32*1024, 'inventory or texture cap')
    pixels = texels(image)
    files, models = set(), {}
    geometry, triangles, size = [0, 0], [0, 0], [0, 0]
    for name, cell in CELLS.items():
        info = inv['assets'][name]
        check(tuple(info['cell_xy']) == cell, 'cell')
        pair, extents, counts = [], [], []
        for number, lod in enumerate(('near', 'far')):
            obj = info['lod'][lod]
            filename = name+'_'+lod+'.glb'
            files.add(filename)
            raw = (PACK/filename).read_bytes()
            identity(obj, raw)
            result = read_mesh(raw, name, image)
            points, _, _, faces = result
            pair.append(result)
            low, high = [list(map(f, zip(*points))) for f in (min, max)]
            check(low[1] == 0 and all(abs(x-y) < 1e-5 for x, y in
                  zip(low+high, obj['min_m']+obj['max_m'])), 'ground/bounds')
            byte_count = len(points)*32+len(faces)*6
            check(obj['file'] == filename and obj['material_slots'] == 1 and
                  byte_count == obj['geometry_bytes'] and len(points) == obj['vertices']
                  and len(faces) == obj['triangles'] <= CAPS[name][number], 'mesh budget')
            geometry[number] += byte_count
            triangles[number] += len(faces)
            size[number] += len(raw)
            counts.append(len(faces))
            extents.append([b-a for a, b in zip(low, high)])
        check(counts[1] <= .35*counts[0] and
              all(.93 <= a/b <= 1.07 for a, b in zip(*extents)), 'LOD budget')
        models[name] = pair
    check(size[0]+size[1] <= 300*1024 and geometry[0] <= 64*1024 and geometry[1] <= 16*1024
          and {p.name for p in PACK.glob('*.glb')} == files, 'total budget')
    print('Triangles:', triangles, 'geometry bytes:', geometry, 'GLB bytes:', size,
          'atlas bytes:', len(image))
    negative_controls(image, (PACK/'stone_near.glb').read_bytes())
    with tempfile.TemporaryDirectory() as d:
        subprocess.run([sys.executable, '-B', str(HERE/'make_atlas.py'), d], check=True)
        for file in files | {'atlas.png', 'inventory.json'}:
            check((PACK/file).read_bytes() == (Path(d)/file).read_bytes(), 'rebuild: '+file)
    print('All eight GLBs, atlas and inventory reproduced.')
    return models, pixels


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--plate', type=Path, help='optional output PNG with NumPy and Pillow')
    args = parser.parse_args()
    models, pixels = verify()
    if args.plate:
        from atlas_plate import render
        if args.plate.exists():
            parser.error('choose a new output path')
        render(models, pixels, args.plate)

