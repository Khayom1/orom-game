#!/usr/bin/env python3
"""Prepare licensed, hash-pinned skinned people and authored motion for Godot.

Only the build machine uses the network. The game loads the resulting native
resources offline. Meshopt and integer vertex attributes are expanded before
Godot import. The first-person arms are cut from the same authored human mesh.
"""
from __future__ import annotations

import copy
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import time
from urllib.parse import quote, urlsplit
from urllib.request import Request, urlopen

from zipfile import ZipFile

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/characters'
CACHE = ROOT / '.asset-cache/characters'
SOURCES = json.loads((OUT / 'sources.json').read_text())
MICROSOFT = 'https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/' + SOURCES['upstream']['commit'] + '/'
MICROSOFT_API = {
    key: 'https://api.github.com/repos/microsoft/Microsoft-Rocketbox/contents/'
         + quote(SOURCES['build_inputs'][key]['path'], safe='/') + '?ref=' + SOURCES['upstream']['commit']
    for key in ('run', 'run_reference')
}
DTYPES = {5120: '<i1', 5121: '<u1', 5122: '<i2', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
COMPONENTS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
CLIPS = {'idle', 'idle_breathe', 'idle_look_around', 'yawn', 'walk', 'stroll', 'sit_down_chair',
         'sit_chair_idle', 'stand_up_chair', 'talk', 'listen', 'wave', 'phone_text', 'phone_talk'}
LOOPS = {'idle', 'idle_breathe', 'idle_look_around', 'walk', 'stroll', 'run', 'sit_chair_idle', 'talk', 'listen', 'phone_text', 'phone_talk'}
ARCHIVE_URL = 'https://github.com/ch-bas/rocketbox-threejs/releases/download/v0.1.3/rocketbox-threejs-animations.zip'
ANIMATION_FILES = {'rocketbox-anims-female.glb', 'rocketbox-anims-male.glb'}
MODEL_ARCHIVE_URL = 'https://github.com/ch-bas/rocketbox-threejs/releases/download/v0.1.3/rocketbox-threejs-mid.zip'
MODEL_ARCHIVE_NAME = 'rocketbox-threejs-mid.zip'
MODEL_ARCHIVE_BYTES = 107_382_880
MODEL_ARCHIVE_SHA256 = '6b212909b4dc295462f95c3d6dd925f50e13116224373fec84e5a43d35b8ada7'


class AssetMismatch(ValueError):
    """A downloaded body did not match the checked-in asset pin."""


EXPRESSIONS = {'AK_09_EyeBlinkLeft', 'AK_10_EyeBlinkRight', 'AK_25_JawOpen',
               'AK_44_MouthSmileLeft', 'AK_45_MouthSmileRight', 'AK_03_BrowInnerUp'}


def download(url: str, name: str, checksum: str, expected_bytes: int | None = None) -> Path:
    api_route = url in MICROSOFT_API.values()
    if not api_route and url != ARCHIVE_URL and (urlsplit(url).scheme != 'https' or urlsplit(url).hostname not in {
            'ch-bas.github.io', 'raw.githubusercontent.com'}):
        raise ValueError('Unapproved character source')
    headers = {'User-Agent': 'OROM-Asset-Builder/0.2'}
    if api_route:
        headers['Accept'] = 'application/vnd.github.raw+json'
    target = CACHE / name
    target.parent.mkdir(parents=True, exist_ok=True)
    if (target.is_file() and (expected_bytes is None or target.stat().st_size == expected_bytes)
            and hashlib.sha256(target.read_bytes()).hexdigest() == checksum):
        return target
    for attempt in range(3):
        try:
            with urlopen(Request(url, headers=headers), timeout=45) as stream:
                data = stream.read(24 * 1024 * 1024 + 1)
            if len(data) > 24 * 1024 * 1024 or (expected_bytes is not None and len(data) != expected_bytes):
                raise AssetMismatch('Character asset size mismatch: ' + name)
            if hashlib.sha256(data).hexdigest() != checksum:
                raise AssetMismatch('Character asset SHA256 mismatch: ' + name)
            temporary = target.with_suffix(target.suffix + '.part')
            temporary.write_bytes(data)
            temporary.replace(target)
            return target
        except (OSError, TimeoutError):
            if attempt == 2:
                raise
            time.sleep(attempt + 1)
    raise RuntimeError('Download did not finish')


def microsoft_fbx(key: str) -> Path:
    entry = SOURCES['build_inputs'][key]
    alternate = MICROSOFT_API[key]
    args = (entry['file'], entry['sha256'], entry['bytes'])
    try:
        return download(MICROSOFT + entry['path'], *args)
    except (OSError, AssetMismatch) as reason:
        # The official public contents API returns the same immutable commit
        # bytes when raw CDN delivery fails or serves an incomplete response.
        # Both paths enforce exactly the original digest and size.
        print(f'OROM Rocketbox input: raw delivery unavailable ({reason}); trying official same-commit contents API')
        return download(alternate, *args)


def animation_archive_members(entries: list[dict]) -> dict[str, Path]:
    if len(entries) != len(ANIMATION_FILES) or {e['file'] for e in entries} != ANIMATION_FILES:
        raise ValueError('Unexpected animation member pins')
    pin = SOURCES['animation_archive']
    if pin['url'] != ARCHIVE_URL or pin['file'] != 'rocketbox-threejs-animations.zip':
        raise ValueError('Unapproved animation release archive')
    archive = download(pin['url'], pin['file'], pin['sha256'], pin['bytes'])
    verified = {}
    with ZipFile(archive) as release:
        for entry in entries:
            name = entry['file']
            matches = [row for row in release.infolist() if row.filename == name]
            if len(matches) != 1 or matches[0].is_dir() or matches[0].file_size != entry['bytes']:
                raise AssetMismatch('Missing, duplicate, or wrong-sized release member: ' + name)
            with release.open(matches[0]) as member:
                body = member.read(entry['bytes'] + 1)
            if len(body) != entry['bytes'] or hashlib.sha256(body).hexdigest() != entry['sha256']:
                raise AssetMismatch('Animation release member mismatch: ' + name)
            verified[name] = body
    # No archive path is extracted. Publish two exact bytes into the normal cache
    # only after both independently match their existing byte count and digest.
    for name, body in verified.items():
        output = CACHE / name
        temporary = output.with_suffix('.glb.part')
        temporary.write_bytes(body)
        temporary.replace(output)
    return {name: CACHE / name for name in verified}


def animation_inputs(entries: list[dict]) -> dict[str, Path]:
    active = [e for e in entries if e['file'] in ANIMATION_FILES]
    try:
        return {e['file']: download(SOURCES['page_base'] + 'animations/' + e['file'],
                                    e['file'], e['sha256'], e['bytes']) for e in active}
    except (OSError, AssetMismatch) as reason:
        print(f'OROM character animations: Pages input unavailable ({reason}); checking pinned v0.1.3 archive')
        return animation_archive_members(active)


def model_archive() -> Path:
    # Bound download size and disk/memory use; this official archive is too
    # large for the small single-model downloader and never ships in the APK.
    target = CACHE / MODEL_ARCHIVE_NAME
    CACHE.mkdir(parents=True, exist_ok=True)

    def exact(path: Path) -> bool:
        if not path.is_file() or path.stat().st_size != MODEL_ARCHIVE_BYTES:
            return False
        with path.open('rb') as source:
            return hashlib.file_digest(source, 'sha256').hexdigest() == MODEL_ARCHIVE_SHA256

    if exact(target):
        return target
    temporary = target.with_suffix('.zip.part')
    try:
        with urlopen(Request(MODEL_ARCHIVE_URL, headers={'User-Agent': 'OROM-Asset-Builder/0.2'}), timeout=60) as source:
            with temporary.open('wb') as output:
                remaining = MODEL_ARCHIVE_BYTES + 1
                while remaining and (chunk := source.read(min(remaining, 1 << 20))):
                    output.write(chunk)
                    remaining -= len(chunk)
        if not exact(temporary):
            raise AssetMismatch('Pinned Rocketbox mid-model archive size or SHA256 mismatch')
        temporary.replace(target)
    finally:
        temporary.unlink(missing_ok=True)
    return target


def model_archive_members(entries: list[dict]) -> dict[str, Path]:
    pins = {e['file']: e for e in SOURCES['models']}
    if len(entries) != len(pins) or set(e['file'] for e in entries) != set(pins) or any(
            e['bytes'] != pins[e['file']]['bytes'] or e['sha256'] != pins[e['file']]['sha256'] for e in entries):
        raise ValueError('Unexpected model archive member pins')
    checked = {}
    with ZipFile(model_archive()) as archive:
        for entry in entries:
            name = entry['file']
            matches = [m for m in archive.infolist() if not m.is_dir() and Path(m.filename).name == name]
            if len(matches) != 1 or matches[0].file_size != entry['bytes']:
                raise AssetMismatch('Missing, duplicate or wrong-sized Rocketbox model: ' + name)
            with archive.open(matches[0]) as source:
                data = source.read(entry['bytes'] + 1)
            if len(data) != entry['bytes'] or hashlib.sha256(data).hexdigest() != entry['sha256']:
                raise AssetMismatch('Pinned Rocketbox model size or SHA256 mismatch: ' + name)
            checked[name] = data
    paths = {}
    for name, data in checked.items():
        output = CACHE / name
        temporary = output.with_suffix('.glb.part')
        temporary.write_bytes(data)
        temporary.replace(output)
        paths[name] = output
    return paths


def model_inputs(entries: list[dict]) -> dict[str, Path]:
    try:
        return {e['file']: download(SOURCES['page_base'] + e['file'], e['file'], e['sha256'], e['bytes'])
                for e in entries}
    except (OSError, AssetMismatch) as reason:
        print(f'OROM character meshes: Pages input unavailable ({reason}); checking pinned v0.1.3 mid-model archive')
        return model_archive_members(entries)


def load_glb(path: Path) -> tuple[dict, bytearray]:
    raw = path.read_bytes()
    magic, version, size = struct.unpack_from('<III', raw)
    if (magic, version, size) != (0x46546C67, 2, len(raw)):
        raise ValueError('Invalid glTF 2 GLB: ' + str(path))
    length, kind = struct.unpack_from('<II', raw, 12)
    if kind != 0x4E4F534A:
        raise ValueError('Missing GLB JSON')
    doc = json.loads(raw[20:20 + length])
    binary_length, binary_type = struct.unpack_from('<II', raw, 20 + length)
    if binary_type != 0x004E4942:
        raise ValueError('Missing GLB binary')
    return doc, bytearray(raw[28 + length:28 + length + binary_length])


def save_glb(path: Path, doc: dict, binary: bytearray) -> None:
    binary += bytes((-len(binary)) % 4)
    doc['buffers'] = [{'byteLength': len(binary)}]
    raw_json = json.dumps(doc, separators=(',', ':')).encode()
    raw_json += b' ' * ((-len(raw_json)) % 4)
    data = (struct.pack('<III', 0x46546C67, 2, 28 + len(raw_json) + len(binary))
            + struct.pack('<II', len(raw_json), 0x4E4F534A) + raw_json
            + struct.pack('<II', len(binary), 0x004E4942) + binary)
    temporary = path.with_suffix(path.suffix + '.part')
    temporary.write_bytes(data)
    temporary.replace(path)


def read_accessor(doc: dict, binary: bytes, index: int) -> np.ndarray:
    accessor = doc['accessors'][index]
    count, components = accessor['count'], COMPONENTS[accessor['type']]
    dtype = np.dtype(DTYPES[accessor['componentType']])
    result = np.zeros((count, components), dtype=dtype)
    if 'bufferView' in accessor:
        view = doc['bufferViews'][accessor['bufferView']]
        offset = view.get('byteOffset', 0) + accessor.get('byteOffset', 0)
        stride = view.get('byteStride', dtype.itemsize * components)
        result = np.ndarray((count, components), dtype=dtype, buffer=binary, offset=offset,
                            strides=(stride, dtype.itemsize)).copy()
    sparse = accessor.get('sparse')
    if sparse:
        spec = sparse['indices']
        view = doc['bufferViews'][spec['bufferView']]
        ids = np.frombuffer(binary, dtype=DTYPES[spec['componentType']], count=sparse['count'],
                            offset=view.get('byteOffset', 0) + spec.get('byteOffset', 0))
        spec = sparse['values']
        view = doc['bufferViews'][spec['bufferView']]
        values = np.frombuffer(binary, dtype=dtype, count=sparse['count'] * components,
                              offset=view.get('byteOffset', 0) + spec.get('byteOffset', 0)).reshape(-1, components)
        result[ids] = values
    if accessor.get('normalized') and np.issubdtype(dtype, np.integer):
        result = np.maximum(result.astype(np.float32) / np.iinfo(dtype).max, -1.0)
    return result


def append_accessor(doc: dict, binary: bytearray, values: np.ndarray, kind: str,
                    component_type: int = 5126) -> int:
    values = np.asarray(values, dtype=DTYPES[component_type])
    binary += bytes((-len(binary)) % 4)
    offset = len(binary)
    binary += values.tobytes()
    view = len(doc.setdefault('bufferViews', []))
    doc['bufferViews'].append({'buffer': 0, 'byteOffset': offset, 'byteLength': values.nbytes})
    accessor = {'bufferView': view, 'componentType': component_type, 'count': len(values), 'type': kind}
    if len(values):
        accessor['min'] = np.min(values.reshape(len(values), -1), axis=0).tolist()
        accessor['max'] = np.max(values.reshape(len(values), -1), axis=0).tolist()
    doc.setdefault('accessors', []).append(accessor)
    return len(doc['accessors']) - 1


def dequantize(doc: dict, binary: bytearray) -> None:
    """Expand mesh quantization, preserving the existing node/skin transforms."""
    targets = set()
    for mesh in doc.get('meshes', []):
        for primitive in mesh['primitives']:
            for semantic, index in primitive['attributes'].items():
                if not semantic.startswith('JOINTS'):
                    targets.add(index)
            for target in primitive.get('targets', []):
                targets.update(target.values())
    for index in sorted(targets):
        accessor = doc['accessors'][index]
        if accessor['componentType'] != 5126:
            values = read_accessor(doc, binary, index)
            new_index = append_accessor(doc, binary, values, accessor['type'])
            doc['accessors'][index] = doc['accessors'].pop(new_index)
    for name in ['extensionsUsed', 'extensionsRequired']:
        if name in doc:
            doc[name] = [x for x in doc[name] if x != 'KHR_mesh_quantization']


def extract_textures(doc: dict, binary: bytearray, name: str) -> None:
    directory = OUT / 'textures'
    directory.mkdir(exist_ok=True)
    for old in directory.glob(name + '_*.png'):
        old.unlink()
    for index, image in enumerate(doc.get('images', [])):
        view = doc['bufferViews'][image['bufferView']]
        start = view.get('byteOffset', 0)
        pixels = Image.open(io.BytesIO(binary[start:start + view['byteLength']]))
        safe_name = ''.join(c if c.isalnum() or c == '_' else '_' for c in image.get('name', str(index)))
        file_name = f'{name}_{safe_name}.png'
        pixels.save(directory / file_name, optimize=True)
        image.pop('bufferView')
        image['mimeType'] = 'image/png'
        image['uri'] = 'textures/' + file_name
    for texture in doc.get('textures', []):
        extension = texture.get('extensions', {}).pop('EXT_texture_webp', None)
        if extension:
            texture['source'] = extension['source']
        if not texture.get('extensions'):
            texture.pop('extensions', None)
    for name in ['extensionsUsed', 'extensionsRequired']:
        if name in doc:
            doc[name] = [x for x in doc[name] if x != 'EXT_texture_webp']
            if not doc[name]:
                del doc[name]


def reduce_expressions(doc: dict) -> None:
    for mesh in doc.get('meshes', []):
        names = mesh.get('extras', {}).get('targetNames', [])
        if not names:
            continue
        keep = [i for i, name in enumerate(names) if name in EXPRESSIONS]
        mesh['extras']['targetNames'] = [names[i] for i in keep]
        mesh['weights'] = [0.0] * len(keep)
        for primitive in mesh['primitives']:
            if 'targets' in primitive:
                primitive['targets'] = [primitive['targets'][i] for i in keep]
    for node in doc['nodes']:
        if 'weights' in node and 'mesh' in node:
            node['weights'] = [0.0] * len(doc['meshes'][node['mesh']].get('weights', []))


def merge_animations(doc: dict, binary: bytearray, source: tuple[dict, bytearray], selected: set[str]) -> None:
    other, source_binary = source
    node_map = {node.get('name'): index for index, node in enumerate(doc['nodes']) if node.get('name')}
    pelvis = doc['nodes'][node_map['Bip01 Pelvis']]['translation'][1]
    reference = next(node['translation'][1] for node in other['nodes'] if node.get('name') == 'Bip01 Pelvis')
    seat_back = 0.0
    for clip in other.get('animations', []):
        if clip['name'] != 'sit_down_chair':
            continue
        for channel in clip['channels']:
            target = channel['target']
            if target['path'] == 'translation' and other['nodes'][target['node']].get('name') == 'Bip01 Pelvis':
                values = read_accessor(other, source_binary, clip['samplers'][channel['sampler']]['output'])
                seat_back = float(-values[-1, 2])
    for animation in other.get('animations', []):
        name = animation['name']
        if name not in selected:
            continue
        new = {'name': name, 'samplers': [], 'channels': [], 'extras': {'loop': name in LOOPS}}
        for channel in animation['channels']:
            target = channel['target']
            node_name = other['nodes'][target['node']].get('name')
            if node_name not in node_map or target['path'] not in {'rotation', 'translation'}:
                continue
            sampler = animation['samplers'][channel['sampler']]
            times = read_accessor(other, source_binary, sampler['input']).astype(np.float32)
            values = read_accessor(other, source_binary, sampler['output']).astype(np.float32)
            if target['path'] == 'translation':
                # Preserve limb lengths. Walking/running never move the skin
                # away from its collision body. Chair clips need the authored
                # backward hip shift: each source clip was recentered separately.
                if node_name != 'Bip01 Pelvis':
                    continue
                values[:, 0] = 0.0
                if name == 'sit_chair_idle':
                    values[:, 2] -= seat_back
                elif name == 'stand_up_chair':
                    travel = float(values[-1, 2])
                    values[:, 2] = values[:, 2] * (seat_back / max(travel, 0.001)) - seat_back
                elif name != 'sit_down_chair':
                    values[:, 2] = 0.0
                values[:, 1:3] *= pelvis / reference
            else:
                values /= np.maximum(np.linalg.norm(values, axis=1, keepdims=True), 1e-8)
            if name in LOOPS and len(values) > 1:
                values[-1] = values[0]
            input_index = append_accessor(doc, binary, times, 'SCALAR')
            output_index = append_accessor(doc, binary, values, 'VEC4' if target['path'] == 'rotation' else 'VEC3')
            sampler_index = len(new['samplers'])
            new['samplers'].append({'input': input_index, 'output': output_index, 'interpolation': 'LINEAR'})
            new['channels'].append({'sampler': sampler_index,
                                    'target': {'node': node_map[node_name], 'path': target['path']}})
        if len(new['channels']) < 20:
            raise ValueError('Animation does not bind to the character: ' + name)
        doc.setdefault('animations', []).append(new)


def compact(doc: dict, binary: bytearray) -> tuple[dict, bytearray]:
    """Drop dead streams and exactly coalesce repeated animation samples."""
    used_accessors = set()
    for mesh in doc.get('meshes', []):
        for primitive in mesh['primitives']:
            used_accessors.update(primitive['attributes'].values())
            if 'indices' in primitive:
                used_accessors.add(primitive['indices'])
            for target in primitive.get('targets', []):
                used_accessors.update(target.values())
    for skin in doc.get('skins', []):
        used_accessors.add(skin['inverseBindMatrices'])
    animation_accessors = set()
    for animation in doc.get('animations', []):
        for sampler in animation['samplers']:
            animation_accessors.update((sampler['input'], sampler['output']))
    # Do not pool animation data with mesh or bind data. Preserve the type,
    # component encoding and complete bit pattern for each shared sample.
    animation_only = animation_accessors - used_accessors
    used_accessors.update(animation_accessors)
    pooled_animation = {}
    packed = {'accessors': [], 'bufferViews': []}
    packed_binary = bytearray()
    mapping = {}
    for index in sorted(used_accessors):
        source = doc['accessors'][index]
        values = read_accessor(doc, binary, index)
        ctype = 5126 if source.get('normalized') else source['componentType']
        if index in animation_only:
            key = (source['type'], ctype, values.shape, values.tobytes())
            if key not in pooled_animation:
                pooled_animation[key] = append_accessor(packed, packed_binary, values, source['type'], ctype)
            mapping[index] = pooled_animation[key]
        else:
            mapping[index] = append_accessor(packed, packed_binary, values, source['type'], ctype)
    for mesh in doc.get('meshes', []):
        for primitive in mesh['primitives']:
            primitive['attributes'] = {k: mapping[v] for k, v in primitive['attributes'].items()}
            if 'indices' in primitive:
                primitive['indices'] = mapping[primitive['indices']]
            for target in primitive.get('targets', []):
                for key in target:
                    target[key] = mapping[target[key]]
    for skin in doc.get('skins', []):
        skin['inverseBindMatrices'] = mapping[skin['inverseBindMatrices']]
    for animation in doc.get('animations', []):
        for sampler in animation['samplers']:
            sampler['input'], sampler['output'] = mapping[sampler['input']], mapping[sampler['output']]
    doc['accessors'], doc['bufferViews'] = packed['accessors'], packed['bufferViews']
    return doc, packed_binary


def arms_only(doc: dict, binary: bytearray) -> tuple[dict, bytearray]:
    """Use the original skin and hands, omitting head/torso/leg triangles in FP."""
    doc, binary = copy.deepcopy(doc), bytearray(binary)
    # The runtime copies the evaluated full-body bone poses. There is no second
    # animation library/mixer, and the PNG textures are shared with the body.
    doc.pop('animations', None)
    for node in doc['nodes']:
        if 'mesh' not in node or 'skin' not in node:
            continue
        joints = doc['skins'][node['skin']]['joints']
        arm_joints = {i for i, joint in enumerate(joints)
                      if any(part in doc['nodes'][joint].get('name', '')
                             for part in ['UpperArm', 'Forearm', 'Hand', 'Finger'])}
        primitives = []
        for primitive in doc['meshes'][node['mesh']]['primitives']:
            attrs = primitive['attributes']
            ids = read_accessor(doc, binary, attrs['JOINTS_0']).astype(int)
            weights = read_accessor(doc, binary, attrs['WEIGHTS_0'])
            arm_weight = np.where(np.isin(ids, list(arm_joints)), weights, 0.0).sum(axis=1)
            faces = read_accessor(doc, binary, primitive['indices']).reshape(-1, 3).astype(int)
            faces = faces[np.all(arm_weight[faces] >= 0.6, axis=1)]
            if not len(faces):
                continue
            primitive['indices'] = append_accessor(doc, binary, faces.reshape(-1, 1), 'SCALAR', 5125)
            primitives.append(primitive)
        doc['meshes'][node['mesh']]['primitives'] = primitives
        if not primitives:
            node.pop('mesh')
            node.pop('skin')
    kept = {node['mesh'] for node in doc['nodes'] if 'mesh' in node}
    mapping = {old: new for new, old in enumerate(sorted(kept))}
    doc['meshes'] = [doc['meshes'][i] for i in sorted(kept)]
    for node in doc['nodes']:
        if 'mesh' in node:
            node['mesh'] = mapping[node['mesh']]
    return compact(doc, binary)


def build() -> None:
    CACHE.mkdir(parents=True, exist_ok=True)
    decoder_entry = SOURCES['build_inputs']['decoder']
    decoder = download(decoder_entry['url'], decoder_entry['file'], decoder_entry['sha256'], decoder_entry['bytes'])
    node = shutil.which('node')
    if not node:
        raise RuntimeError('Node is required for build-time meshopt decoding')
    def decoded(path: Path) -> tuple[dict, bytearray]:
        output = path.with_name(path.stem + '-decoded.glb')
        subprocess.run([node, str(ROOT / 'tools/decode_character.mjs'), str(path), str(output), str(decoder)], check=True)
        return load_glb(output)
    animations = {}
    inputs = animation_inputs(SOURCES['animations'])
    for entry in SOURCES['animations']:
        if not entry['file'].endswith('.glb'):
            continue
        animations[entry['skeleton']] = decoded(inputs[entry['file']])
    run_source = microsoft_fbx('run')
    run_rig = microsoft_fbx('run_reference')
    run = CACHE / 'run.glb'
    subprocess.run(['blender', '-b', '-P', str(ROOT / 'tools/convert_character_run.py'), '--',
                    '--input', str(run_source), '--rig', str(run_rig), '--name', 'run', '--output', str(run)], check=True)
    run_animation = load_glb(run)
    manifest = {'license': 'MIT', 'source': SOURCES['upstream'], 'models': []}
    meshes = model_inputs(SOURCES['models'])
    for entry in SOURCES['models']:
        doc, binary = decoded(meshes[entry['file']])
        dequantize(doc, binary)
        extract_textures(doc, binary, entry['name'])
        reduce_expressions(doc)
        merge_animations(doc, binary, animations[entry['gender']], CLIPS)
        # The neutral running cycle retargets by named bone rotations to every
        # rig; pelvis height is adapted while each person's limb lengths remain.
        merge_animations(doc, binary, run_animation, {'run'})
        doc, binary = compact(doc, binary)
        target = OUT / (entry['name'] + '.glb')
        save_glb(target, doc, binary)
        if entry['name'] == 'player':
            arm_doc, arm_binary = arms_only(doc, binary)
            save_glb(OUT / 'player_arms.glb', arm_doc, arm_binary)
        triangles = sum(doc['accessors'][primitive['indices']]['count'] // 3
                        for mesh in doc['meshes'] for primitive in mesh['primitives'])
        manifest['models'].append({'file': target.name, 'source_id': entry['id'], 'triangles': triangles,
                                   'sha256': hashlib.sha256(target.read_bytes()).hexdigest(),
                                   'bytes': target.stat().st_size, 'bones': len(doc['skins'][0]['joints']),
                                   'animations': [a['name'] for a in doc['animations']]})
        print('OROM character:', target.name, triangles, 'triangles,', len(doc['animations']), 'authored clips')
    (OUT / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')


if __name__ == '__main__':
    build()
