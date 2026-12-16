"""Negative controls; never write to the source bundle."""
import json
from pathlib import Path
import sys
import tempfile
import unittest

import verify as gate


class GateTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lock = Path(gate.__file__).with_name("assets.lock.json").read_bytes()
        cls.heads, cls.files = gate.load_lock(cls.lock)
        cls.data = gate.read_bundle(ROOT, cls.files)
        gate.verify_bytes(cls.data, cls.files)
        cls.asset = next(p for p in cls.files if p.endswith("_near.glb"))

    def test_positive_control(self):
        self.assertEqual(gate.check(ROOT), json.loads(
            Path(gate.__file__).with_name("expected.json").read_bytes()))

    def test_lock_tamper(self):
        with self.assertRaisesRegex(ValueError, "lock differs"):
            gate.load_lock(self.lock + b" ")

    def test_byte_drift_same_length(self):
        altered = self.data.copy()
        b = altered[self.asset]
        altered[self.asset] = b[:-1] + bytes([b[-1] ^ 1])
        with self.assertRaisesRegex(ValueError, "blob mismatch"):
            gate.verify_bytes(altered, self.files)

    def test_missing_dependency(self):
        altered = self.data.copy()
        del altered[self.asset]
        with self.assertRaisesRegex(ValueError, "incomplete"):
            gate.verify_bytes(altered, self.files)

    def test_unscoped_addition(self):
        with self.assertRaisesRegex(ValueError, "expanded bundle"):
            gate.verify_bytes({**self.data, "unrelated.txt": b""}, self.files)

    def test_gallery_stale_branch(self):
        with self.assertRaisesRegex(ValueError, "gallery revision"):
            gate.guidance(self.data, {**self.heads, 79: self.heads[80]})

    def test_placement_hash_mismatch(self):
        altered = self.data.copy()
        altered[gate.ASSET + "apricot_near.glb"] = b"other variant"
        with self.assertRaisesRegex(ValueError, "placement source"):
            gate.guidance(altered, self.heads)

    def test_unknown_ground_lod_source(self):
        key = gate.ASSET + "lr080/ground-lod/inventory.json"
        inv = json.loads(self.data[key])
        inv["assets"]["gagea"]["source_far"]["git_blob"] = "0" * 40
        with self.assertRaisesRegex(ValueError, "LOD source"):
            gate.geometry({**self.data, key: json.dumps(inv).encode()}, self.heads)

    def test_ground_lod_cap(self):
        key = gate.ASSET + "lr080/ground-lod/inventory.json"
        inv = json.loads(self.data[key])
        inv["assets"]["gagea"]["far"]["triangle_cap"] = 1
        with self.assertRaisesRegex(ValueError, "LOD cap"):
            gate.geometry({**self.data, key: json.dumps(inv).encode()}, self.heads)

    def test_stale_terrain_baseline(self):
        with self.assertRaisesRegex(ValueError, "material base"):
            gate.surfaces(self.data, {**self.heads, 76: self.heads[64]})

    def test_surface_set_mismatch(self):
        key = gate.ASSET + "lr080/materials/inventory.json"
        inv = json.loads(self.data[key])
        del inv["materials"]["cart_long"]["maps"]["normal"]
        with self.assertRaisesRegex(ValueError, "map set"):
            gate.surfaces({**self.data, key: json.dumps(inv).encode()}, self.heads)

    def test_link_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "link").symlink_to("missing")
            with self.assertRaisesRegex(ValueError, "symlink"):
                gate.read_bundle(root, self.files)


if __name__ == "__main__":
    ROOT = Path(sys.argv.pop(1))
    unittest.main()
