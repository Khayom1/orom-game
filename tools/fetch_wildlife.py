#!/usr/bin/env python3
"""Prepare a genuine rigged MIT-licensed sparrow from a pinned Microsoft source."""
from pathlib import Path
import hashlib
import json
import subprocess
from urllib.parse import quote
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / '.asset-cache/wildlife'
OUT = ROOT / 'assets/wildlife'
REVISION = '0943055db6ec570bcef9f2c8b41c9e5467c808f9'
BASE = f'https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/{REVISION}/'
SOURCES = [
    ('Assets/Animals/Bird_Sparrow_01/Export/Bird_Sparrow_01.fbx',
     '2d3f92dda12ecc25e4b43a71b2ba667486ecac9f1702e20c1c32d1b724bbd992'),
    ('Assets/Animals/Bird_Sparrow_01/Textures/sparrow_color.tga',
     'f6e28c848a4f0cea68b5c0d2b0d1f97a5ea60b6cfa7093f6337f457f887cc492'),
    ('LICENSE.md', '17474e386e0b9e1a700cc3d06b2b0882a2c376d9c6b49c7f8274409b8f8d2352'),
]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fetch_source(source: str, expected: str) -> bytes:
    if (source, expected) not in SOURCES:
        raise ValueError('Unexpected wildlife source pin')
    api = ('https://api.github.com/repos/microsoft/Microsoft-Rocketbox/contents/'
           + quote(source, safe='/') + '?ref=' + REVISION)
    for url in (BASE + source, api):
        headers = {'User-Agent': 'OROM-asset-build/0.2'}
        if url == api:
            headers['Accept'] = 'application/vnd.github.raw+json'
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=45) as response:
                content = response.read(16 * 1024 * 1024 + 1)
        except OSError:
            if url == api:
                raise
            continue
        if len(content) <= 16 * 1024 * 1024 and hashlib.sha256(content).hexdigest() == expected:
            return content
    raise RuntimeError(f'Pinned wildlife SHA256 mismatch: {source}')


def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    records = []
    for source, expected in SOURCES:
        target = CACHE / Path(source).name
        if not target.is_file() or digest(target) != expected:
            content = fetch_source(source, expected)
            temporary = target.with_suffix(target.suffix + '.part')
            temporary.write_bytes(content)
            temporary.replace(target)
        records.append({'url': BASE + source, 'sha256': expected, 'bytes': target.stat().st_size})
    (OUT / 'LICENSE-Microsoft-Rocketbox.txt').write_bytes((CACHE / 'LICENSE.md').read_bytes())
    subprocess.run([
        'blender', '--background', '--factory-startup', '--python', str(ROOT / 'tools/convert_wildlife.py'),
        '--', str(CACHE / 'Bird_Sparrow_01.fbx'), str(CACHE / 'sparrow_color.tga'), str(OUT / 'sparrow.glb'),
    ], check=True)
    output = OUT / 'sparrow.glb'
    if not output.exists() or output.stat().st_size < 10000:
        raise RuntimeError('Skinned sparrow conversion did not produce a valid model')
    manifest = {
        'provider': 'Microsoft Rocketbox', 'license': 'MIT', 'revision': REVISION,
        'sources': records, 'processed_file': 'assets/wildlife/sparrow.glb',
        'processed_sha256': digest(output), 'rig': 'Authored 41-bone sparrow skeleton with skin weights',
        'animation': 'OROM procedural bone animation on the licensed rig; source FBX has no motion clips',
        'runtime_network': False,
    }
    (OUT / 'source_manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    print('OROM_WILDLIFE_READY', output.stat().st_size, 'bytes', digest(output))


if __name__ == '__main__':
    main()
