"""Publish the three reviewed meshes once, shared by all paint variants."""
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parent
PACK = ROOT / 'viewer' / 'models'


def main():
    PACK.mkdir(exist_ok=True)
    catalog = {}
    for suffix in ('', '_lod1', '_lod2'):
        name = 'Astra' + suffix + '.glb'
        raw = (ROOT / 'out' / name).read_bytes()
        frame = subprocess.run(['zstd', '-q', '-19', '-c'], input=raw,
                               capture_output=True, check=True).stdout
        check = subprocess.run(['zstd', '-q', '-d', '-c'], input=frame,
                               capture_output=True, check=True).stdout
        if check != raw:
            raise ValueError('Zstandard round trip failed')
        (PACK / (name + '.zst')).write_bytes(frame)
        catalog[name] = dict(size=len(raw), packed=len(frame),
                             sha256=hashlib.sha256(raw).hexdigest())
    (PACK / 'index.json').write_text(json.dumps(catalog, indent=2) + '\n')
    print(catalog)


if __name__ == '__main__':
    main()
