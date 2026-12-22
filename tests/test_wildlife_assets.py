"""Catch source/cache provenance drift in the actual licensed sparrow output."""
import hashlib
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[1]
REVISION = '0943055db6ec570bcef9f2c8b41c9e5467c808f9'
PREFIX = f'https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/{REVISION}/'


class WildlifeAssets(unittest.TestCase):
    def setUp(self):
        self.manifest = json.loads((ROOT / 'assets/wildlife/source_manifest.json').read_text())

    def test_pinned_upstream_and_real_license_remain_attributed(self):
        self.assertEqual(self.manifest['revision'], REVISION)
        self.assertEqual(self.manifest['license'], 'MIT')
        self.assertFalse(self.manifest['runtime_network'])
        sources = self.manifest['sources']
        self.assertEqual(len(sources), 3)
        self.assertTrue(all(row['url'].startswith(PREFIX) for row in sources))
        self.assertEqual(len({row['url'] for row in sources}), 3)
        notice = ROOT / 'assets/wildlife/LICENSE-Microsoft-Rocketbox.txt'
        license_row = next(row for row in sources if row['url'] == PREFIX + 'LICENSE.md')
        self.assertEqual(hashlib.sha256(notice.read_bytes()).hexdigest(), license_row['sha256'])

    def test_actual_prepared_skin_matches_its_declared_output_hash(self):
        self.assertEqual(self.manifest['processed_file'], 'assets/wildlife/sparrow.glb')
        model = ROOT / self.manifest['processed_file']
        if not model.is_file():
            self.skipTest('Run the licensed wildlife preparation before the built-asset gate')
        raw = model.read_bytes()
        self.assertEqual(hashlib.sha256(raw).hexdigest(), self.manifest['processed_sha256'])
        magic, version, size = struct.unpack_from('<4sII', raw)
        self.assertEqual((magic, version, size), (b'glTF', 2, len(raw)))
        json_size, chunk = struct.unpack_from('<II', raw, 12)
        self.assertEqual(chunk, 0x4E4F534A)
        model_json = json.loads(raw[20:20 + json_size])
        self.assertTrue(any(len(skin['joints']) == 41 for skin in model_json['skins']))
        primitives = [item for mesh in model_json['meshes'] for item in mesh['primitives']]
        self.assertTrue(any({'JOINTS_0', 'WEIGHTS_0'} <= set(item['attributes']) for item in primitives))


if __name__ == '__main__':
    unittest.main()
