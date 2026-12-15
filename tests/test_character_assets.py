"""Validate the actual offline human assets prepared by the build pipeline."""
import hashlib
import json
from pathlib import Path
import struct
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'assets/characters'


def read_document(path):
    data = path.read_bytes()
    magic, version, size = struct.unpack_from('<III', data)
    if (magic, version, size) != (0x46546C67, 2, len(data)):
        raise AssertionError('Malformed GLB')
    length = struct.unpack_from('<I', data, 12)[0]
    return json.loads(data[20:20 + length])


class HumanSourceTests(unittest.TestCase):
    def test_sources_are_pinned_and_licensed(self):
        source = json.loads((ASSETS / 'sources.json').read_text())
        self.assertEqual(source['license'], 'MIT')
        self.assertEqual(len(source['upstream']['commit']), 40)
        self.assertEqual(len(source['conversion']['commit']), 40)
        for item in source['models'] + source['animations'] + list(source['build_inputs'].values()):
            self.assertRegex(item['sha256'], r'^[a-f0-9]{64}$')
            self.assertGreater(item['bytes'], 0)
        for name in ['LICENSE-MICROSOFT.md', 'LICENSE-CONVERSION.md', 'LICENSE-MESHOPTIMIZER.md']:
            self.assertIn('Permission is hereby granted', (ASSETS / name).read_text())


@unittest.skipUnless((ASSETS / 'manifest.json').is_file(), 'run tools/fetch_character.py to validate generated assets')
class BuiltHumanTests(unittest.TestCase):
    def test_all_models_are_skinned_animated_and_within_geometry_budget(self):
        manifest = json.loads((ASSETS / 'manifest.json').read_text())
        self.assertEqual(len(manifest['models']), 7)
        self.assertEqual(len({m['source_id'] for m in manifest['models']}), 7)
        total_triangles = 0
        for item in manifest['models']:
            path = ASSETS / item['file']
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), item['sha256'])
            document = read_document(path)
            self.assertGreaterEqual(len(document['skins'][0]['joints']), 60)
            clips = {a['name'] for a in document['animations']}
            self.assertTrue({'idle', 'idle_breathe', 'walk', 'run', 'sit_down_chair', 'sit_chair_idle', 'stand_up_chair', 'wave', 'phone_text', 'phone_talk'} <= clips)
            for mesh in document['meshes']:
                for primitive in mesh['primitives']:
                    self.assertTrue({'JOINTS_0', 'WEIGHTS_0'} <= set(primitive['attributes']))
                    total_triangles += document['accessors'][primitive['indices']]['count'] // 3
        self.assertLess(total_triangles, 60000)

    def test_runtime_needs_no_web_asset_or_unsupported_gltf_extension(self):
        for path in ASSETS.glob('*.glb'):
            document = read_document(path)
            self.assertNotIn('EXT_meshopt_compression', document.get('extensionsRequired', []))
            self.assertNotIn('KHR_mesh_quantization', document.get('extensionsRequired', []))
            for image in document['images']:
                self.assertNotIn('://', image['uri'])
                target = (ASSETS / image['uri']).resolve()
                self.assertTrue(target.is_relative_to(ASSETS))
                with Image.open(target) as pixels:
                    self.assertLessEqual(max(pixels.size), 1024)

    def test_first_person_hands_use_the_same_skin_without_duplicate_motion(self):
        full = read_document(ASSETS / 'player.glb')
        hands = read_document(ASSETS / 'player_arms.glb')
        self.assertEqual([n.get('name') for n in full['nodes']], [n.get('name') for n in hands['nodes']])
        self.assertNotIn('animations', hands)
        triangles = sum(hands['accessors'][p['indices']]['count'] // 3
                        for mesh in hands['meshes'] for p in mesh['primitives'])
        self.assertGreater(triangles, 200)
        # Preserve authored fingers and elbows; a 3k cap prevents a whole-body FP duplicate.
        self.assertLess(triangles, 3000)
        self.assertLess((ASSETS / 'player_arms.glb').stat().st_size, 1024 * 1024)


if __name__ == '__main__':
    unittest.main()
