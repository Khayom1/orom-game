"""Tests use disposable copies of the exact pinned, licensed OROM packages."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import struct
import tempfile
import unittest

HERE = Path(__file__).resolve()
TOOL = HERE.parents[3] / "tools/jarvis3/j3-007-asset-catalog-validation"
spec = importlib.util.spec_from_file_location("orom_catalog", TOOL / "catalog.py")
c = importlib.util.module_from_spec(spec)
spec.loader.exec_module(c)
PINS = json.loads((TOOL / "pins.json").read_text())


class CatalogTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        shutil.copytree(os.environ["OROM_PACKAGES"], self.root, dirs_exist_ok=True)

    def asset(self, scope, name):
        slug = PINS[scope-1]["slug"]
        return self.root / slug / c.AF / slug / name

    def reject(self, message):
        with self.assertRaisesRegex(ValueError, message):
            c.catalog(self.root, PINS)

    def update_payload(self, p, data):
        p.write_bytes(data)
        manifest = p.parent / "MANIFEST.json"
        m = json.loads(manifest.read_text())
        m["files"][p.name] = {"size": len(data), "sha256": c.sha256(data)}
        manifest.write_text(json.dumps(m))

    def test_real_catalog(self):
        rep = c.catalog(self.root, list(reversed(PINS)))
        self.assertEqual((rep["asset_count"], rep["bytes"]), (21, 321616))
        ids = [x["id"] for p in rep["packages"] for x in p["assets"]]
        meshes = [m for p in rep["packages"] for x in p["assets"] for m in x.get("mesh_ids", [])]
        self.assertEqual(len(set(ids + meshes)), 41)
        self.assertEqual(sum(len(x.get("dependencies", []))
                             for p in rep["packages"] for x in p["assets"]), 15)
        self.assertEqual(rep["packages"][0]["import"]["rerun"], "not_run")
        self.assertEqual(rep, c.catalog(self.root, PINS))

    def test_corrupt_payload(self):
        p = self.asset(1, "visual_samples.glb")
        data = p.read_bytes()
        p.write_bytes(data[:-1] + bytes([data[-1] ^ 1]))
        self.reject("manifest integrity")

    def test_missing_payload(self):
        self.asset(1, "visual_samples.glb").unlink()
        self.reject("missing file")

    def test_manifest_duplicate_key(self):
        p = self.asset(1, "MANIFEST.json")
        p.write_text(p.read_text().replace('"scope": 1', '"scope": 1, "scope": 1'))
        self.reject("duplicate JSON key")

    def test_duplicate_mesh_identifier(self):
        p = self.asset(1, "visual_samples.glb")
        b = p.read_bytes()
        end = 20 + struct.unpack_from("<I", b, 12)[0]
        j = json.loads(b[20:end])
        j["meshes"][1]["name"] = j["meshes"][0]["name"].upper()
        data = json.dumps(j).encode()
        self.update_payload(p, b[:12] + struct.pack("<I", len(data)) + b[16:20] + data + b[end:])
        self.reject("duplicate canonical asset identifier")

    def test_path_alias_collision(self):
        seen = set()
        c.claim(seen, "res://assets/Jarvis3/Café")
        with self.assertRaisesRegex(ValueError, "duplicate canonical"):
            c.claim(seen, "res://assets/jarvis3/cafe\u0301")

    def test_dependency_hop(self):
        p = self.asset(4, "preview_1.tres")
        self.update_payload(p, p.read_bytes().replace(b"./ripple_1.png", b"../ripple_1.png"))
        self.reject("out-of-package dependency")

    def test_repacked_payload_cannot_bypass_lock(self):
        p = self.asset(1, "visual_samples.glb")
        self.update_payload(p, p.read_bytes() + b"\0")
        self.reject("pinned blob changed")

    def test_provenance_drift(self):
        p = self.asset(1, "MANIFEST.json")
        p.write_text(p.read_text().replace(c.LICENSE, "unknown rights"))
        self.reject("license/provenance")

    def test_missing_import_fixture(self):
        slug = PINS[0]["slug"]
        (self.root / slug / c.EF / slug / "import_check.gd").unlink()
        self.reject("missing file")

    def test_unpinned_script_never_runs(self):
        slug = PINS[0]["slug"]
        (self.root / slug / c.EF / slug / "generate.py").write_text("raise RuntimeError('not pinned')")
        self.reject("pinned blob changed")

    def test_no_symlink_payload(self):
        p = self.asset(1, "visual_samples.glb")
        saved = self.root / "copy.glb"
        p.rename(saved)
        p.symlink_to(saved)
        self.reject("symlink")


if __name__ == "__main__":
    unittest.main()
