#!/usr/bin/env python3
"""Resolve and hash-check CC0 assets during CI, never in the running game."""
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import urllib.parse
import urllib.request
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/visual'
CACHE = ROOT / '.asset-cache'
UA = 'OROM-StillWaters/0.1 (asset preparation)'
RECORD = []

def request(url):
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != 'https' or parsed.hostname not in {
            'api.polyhaven.com', 'dl.polyhaven.org', 'dl.polyhaven.com', 'cdn.polyhaven.com', 'polyhaven.com'}:
        raise ValueError(f'Unexpected source URL: {url}')
    req = urllib.request.Request(url, headers={'User-Agent': UA})
    return urllib.request.urlopen(req, timeout=90)

def files(asset):
    with request('https://api.polyhaven.com/files/' + asset) as res:
        return json.load(res)

def safe_path(name):
    path = PurePosixPath(urllib.parse.unquote(name))
    if path.is_absolute() or '..' in path.parts or '\\' in str(path) or not path.parts:
        raise ValueError('Unsafe asset path: ' + name)
    return Path(*path.parts)

def pick_format(entry, choices):
    if isinstance(entry, dict) and 'url' in entry:
        return entry
    for fmt in choices:
        if fmt in entry and isinstance(entry[fmt], dict) and 'url' in entry[fmt]:
            return entry[fmt]
    raise KeyError(f'No supported format: {list(entry)}')

def download(asset, entry, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    def valid(path):
        if not path.is_file():
            return False
        if entry.get('size') is not None and path.stat().st_size != int(entry['size']):
            return False
        if entry.get('md5'):
            return hashlib.md5(path.read_bytes()).hexdigest() == entry['md5'].lower()
        return False
    if not valid(target):
        temp = target.with_suffix(target.suffix + '.part')
        with request(entry['url']) as res, temp.open('wb') as dest:
            shutil.copyfileobj(res, dest)
        if not valid(temp):
            temp.unlink(missing_ok=True)
            raise RuntimeError('Hash or size mismatch: ' + entry['url'])
        os.replace(temp, target)
    RECORD.append({'asset': asset, 'url': entry['url'], 'md5': entry['md5'],
                   'sha256': hashlib.sha256(target.read_bytes()).hexdigest(), 'bytes': target.stat().st_size})
    return target

def prepare_panoramas():
    asset = 'lakeside_dawn'
    entries = files(asset)
    original = download(asset, pick_format(entries['tonemapped'], ['jpg','png']), CACHE / 'lakeside.jpg')
    with Image.open(original) as test:
        needs_hdr = test.width < 8192 or test.width != test.height * 2
    if needs_hdr:
        hdr = download(asset, pick_format(entries['hdri']['8k'], ['hdr']), CACHE / 'lakeside_8k.hdr')
        original = CACHE / 'lakeside_8k.jpg'
        subprocess.run(['blender', '-b', '--python', str(ROOT / 'tools/tonemap.py'), '--', str(hdr), str(original)], check=True)
    with Image.open(original) as image:
        image = image.convert('RGB')
        if image.width < 8192 or image.width != image.height * 2:
            raise ValueError(f'Expected 8K equirectangular image, got {image.size}')
        for width, name in ((4096, 'panorama_4k.jpg'), (8192, 'panorama_8k.jpg')):
            image.resize((width, width // 2), Image.Resampling.LANCZOS).save(OUT / name, quality=91, optimize=True)
    download(asset, pick_format(entries['hdri']['2k'], ['hdr']), OUT / 'lighting.hdr')

def prepare_ground():
    asset = 'forrest_ground_01'
    entries = files(asset)
    for key, legacy_key, name in [
            ('Diffuse', 'diff', 'ground_diff'),
            ('nor_gl', 'nor_gl', 'ground_normal'),
            ('Rough', 'rough', 'ground_rough'),
    ]:
        key = key if key in entries else legacy_key
        meta = pick_format(entries[key]['2k'], ['jpg', 'png'])
        src = download(asset, meta, CACHE / (name + '.source'))
        with Image.open(src) as im:
            im.convert('RGB').save(OUT / (name + '.jpg'), quality=95, subsampling=0)

def flatten_entries(node):
    if isinstance(node, dict):
        if 'url' in node and 'md5' in node:
            yield node
        for value in node.values():
            yield from flatten_entries(value)
    elif isinstance(node, list):
        for value in node:
            yield from flatten_entries(value)

def prepare_rock():
    asset = 'rock_07'
    entries = files(asset)
    source = pick_format(entries['gltf']['1k'], ['gltf'])
    model_dir = CACHE / 'rock'
    gltf = download(asset, source, model_dir / 'rock.gltf')
    model = json.loads(gltf.read_text())
    candidates = list(flatten_entries(source)) + list(flatten_entries(entries['gltf']['1k']))
    for item in model.get('buffers', []) + model.get('images', []):
        uri = item.get('uri', '')
        if not uri or uri.startswith('data:'):
            continue
        relative = safe_path(uri)
        target = model_dir / relative
        name = relative.name
        matches = [m for m in candidates if Path(urllib.parse.unquote(urllib.parse.urlsplit(m['url']).path)).name == name]
        if not matches:
            raise RuntimeError(f'No authenticated metadata for GLTF dependency {uri}')
        download(asset, matches[0], target)
    (OUT / 'rock').mkdir(exist_ok=True)
    subprocess.run(['blender', '-b', '--python', str(ROOT / 'tools/optimize_rock.py'), '--', str(gltf), str(OUT / 'rock/rock.glb')], check=True)
    if not (OUT / 'rock/rock.glb').is_file():
        raise RuntimeError('Rock optimization did not produce GLB')

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    CACHE.mkdir(parents=True, exist_ok=True)
    prepare_panoramas()
    prepare_ground()
    prepare_rock()
    manifest = {'source_license': 'CC0 1.0', 'provider': 'Poly Haven', 'files': RECORD,
                'processed_files': {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                                    for p in sorted(OUT.rglob('*')) if p.is_file() and p.suffix not in ('.import', '.json', '.gitkeep')}}
    (OUT / 'asset_manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    print('All required photographic assets prepared.')

if __name__ == '__main__':
    main()
