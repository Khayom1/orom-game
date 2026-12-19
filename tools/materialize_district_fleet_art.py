#!/usr/bin/env python3
"""Rebuild district vehicle packs from the project's pinned, separately authored vehicle art.
Usual command: python3 tools/materialize_district_fleet_art.py (stdlib + zstd CLI).
The gzip members are individually seekable; no raw GLB, viewer or old map ships.
"""
import argparse
import base64
import gzip
import hashlib
import io
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'prototypes/jarvis3/j3-lr127-rural-fleet/integration_public/stage_public.py'
ASTRA = ROOT / 'prototypes/astra_studio/viewer/models'
PACKS = ROOT / 'assets/yozgand_fleet'
ART_PIN = '221e79bcb614a50713a6397302c5c8c8dece62bdecea93dc0b7ff1a3696634e1'
ROLES = ('body_far', 'wheel_far', 'body_near', 'interior_near', 'wheel_near')
ASTRA_PINS = {1: '61bdfcd068a23824c0d694180d12f1e1e19893bc26faa5737dc299c94efef1f3',
              2: 'ff1259382111d113de0eef531fb97ff651ab5e9711c59bb0c80833fe0457e962'}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def glb(data):
    model = json.loads(data)
    require(len(model['buffers']) == 1 and not model.get('images'), 'expected self-contained untextured mesh')
    buf = model['buffers'][0]
    prefix, encoded = buf.pop('uri').split(',', 1)
    require(prefix == 'data:application/octet-stream;base64', 'unexpected source buffer')
    binary = base64.b64decode(encoded, validate=True)
    require(len(binary) == buf['byteLength'], 'GLTF binary length')
    meta = json.dumps(model, ensure_ascii=True, separators=(',', ':'), sort_keys=True).encode()
    meta += b' ' * (-len(meta) % 4)
    binary += b'\0' * (-len(binary) % 4)
    return (struct.pack('<4sIII4s', b'glTF', 2, 28 + len(meta) + len(binary), len(meta), b'JSON') +
            meta + struct.pack('<I4s', len(binary), b'BIN\0') + binary)


def gz(data):
    out = io.BytesIO()
    with gzip.GzipFile(fileobj=out, mode='wb', filename='', mtime=0, compresslevel=9) as stream:
        stream.write(data)
    return out.getvalue()


def record(name, at, packed, raw, codec):
    return dict(file=name, offset=at, packed=len(packed), size=len(raw), sha256=sha(raw), codec=codec)


COROLLA_PINS = {1: '418cb7a74ab32ed9b4dd2ca69ba8fc757a5b7ac9bdf11e6aaab48d1514ebcb47',
                2: 'a4104d70947ee4b5cc2b2e4a2e1640d666b279553c29c7a31487da8133d9ae9d'}


def corolla_record(out, packed_source):
    """Keep the source R3 gray paint and measured wheel/seat datum, no old yard stand-in."""
    art = {}
    for level, role in ((1, 'premium_near'), (2, 'premium_far')):
        filename = f'corolla_lod{level}.orom'
        source = packed_source / filename
        compressed = source.read_bytes()
        raw = subprocess.check_output(['zstd', '-dc', str(source)])
        require(sha(raw) == COROLLA_PINS[level], f'Corolla LOD{level} source drift')
        require(len(raw) <= 4_000_000 and len(compressed) <= 2_000_000, 'district loader cap')
        if (out / filename).resolve() != source.resolve():
            (out / filename).write_bytes(compressed)
        art[role] = record(filename, 0, compressed, raw, 'zstd')
    return dict(seat=[-0.341, 0.505, 0.082], radius=0.31595, files=art)


def build(src, out, full_yard=False, corolla_packs=PACKS):
    out.mkdir(parents=True, exist_ok=True)
    raw_manifest = (src / 'manifest.json').read_bytes()
    require(sha(raw_manifest) == ART_PIN, 'unverified LR127 manifest')
    manifest = json.loads(raw_manifest)
    result = dict(schema='orom.district.art/1', palette_hex=manifest['palette_hex'], models={})
    for name, row in sorted(manifest['models'].items()):
        if name != 'opel_astra_g' and not full_yard:
            continue
        art = {}
        result['models'][name] = dict(seat=row['seats']['driver'], radius=row['dimensions_m']['tire_outer_radius'], files=art)
        if name == 'opel_astra_g':
            for level, role in ((1, 'premium_near'), (2, 'premium_far')):
                source = ASTRA / f'Astra_lod{level}.glb.zst'
                compressed = source.read_bytes()
                raw = subprocess.check_output(['zstd', '-dc', str(source)])
                require(sha(raw) == ASTRA_PINS[level], f'Astra LOD{level} source drift')
                filename = f'astra_lod{level}.orom'
                (out / filename).write_bytes(compressed)
                art[role] = record(filename, 0, compressed, raw, 'zstd')
            continue
        filename = name + '.orom'
        pack = bytearray()
        for role in ROLES:
            data = (src / name / (role + '.gltf')).read_bytes()
            require(sha(data) == row['files'][role]['sha256'], f'{name}/{role} source drift')
            raw = glb(data)
            compressed = gz(raw)
            art[role] = record(filename, len(pack), compressed, raw, 'gzip')
            pack.extend(compressed)
        (out / filename).write_bytes(pack)
    if not full_yard:
        result['models']['toyota_corolla_s_2012'] = corolla_record(out, corolla_packs)
    (out / 'art_index.json').write_text(json.dumps(result, sort_keys=True, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--generated', type=Path, help='Previously verified LR127 generated directory')
    parser.add_argument('--corolla-packs', type=Path, default=PACKS, help='Verified output from build_corolla_district_lods.py')
    parser.add_argument('--output', type=Path, default=PACKS)
    parser.add_argument('--full-yard', action='store_true', help='Materialize all archived test families in an alternate --output directory')
    options = parser.parse_args()
    if options.full_yard and options.output.resolve() == PACKS.resolve():
        parser.error('--full-yard needs a separate --output directory')
    if options.generated:
        build(options.generated, options.output, options.full_yard, options.corolla_packs)
    else:
        with tempfile.TemporaryDirectory() as directory:
            stage = Path(directory) / 'stage'
            subprocess.run([sys.executable, str(SOURCE), '--output', str(stage)], check=True)
            build(stage / 'generated', options.output, options.full_yard, options.corolla_packs)
