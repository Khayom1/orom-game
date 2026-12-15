"""Validate the exact CC0 samples shipped in the offline mobile project."""
import hashlib
import json
from pathlib import Path
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / 'assets/surfaces'


class SurfaceTests(unittest.TestCase):
    def test_cc0_maps_are_bounded_and_hash_pinned(self):
        entries = json.loads((ROOT / 'sources.json').read_text())
        self.assertEqual(set(entries), {path.name for path in ROOT.glob('*.jpg')})
        self.assertTrue({'sand_01.jpg', 'coast_sand_02.jpg', 'dry_river_pebbles.jpg'} <= entries.keys())
        for name, entry in entries.items():
            with self.subTest(name):
                self.assertEqual(entry['license'], 'CC0-1.0')
                self.assertTrue(entry['url'].startswith('https://dl.polyhaven.org/'))
                content = (ROOT / name).read_bytes()
                self.assertEqual(len(content), entry['bytes'])
                self.assertEqual(hashlib.sha256(content).hexdigest(), entry['sha256'])
                with Image.open(ROOT / name) as im:
                    self.assertEqual(im.size, (1024, 1024))
                    im.verify()

    def test_density_tile(self):
        with Image.open(ROOT / 'cloud_field.png') as field:
            self.assertEqual(field.size, (512, 512))
            self.assertEqual(field.mode, 'RGB')
            for low, high in field.getextrema():
                self.assertGreater(high - low, 205)
