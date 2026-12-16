"""Read-only against input. Mutations are confined to temporary local copies."""
import argparse
import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import check_catalog as c

OPTIONS = None
# Reviewed expected outcome for this published catalog revision.
PENDING = {k: "HOUSE_ENTRANCE_AND_OVERHEAD_REVIEW_REQUIRED"
           for k in ("gil_i_safed", "havlii_bogh", "du_hujra")}


class CatalogTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.fresh = tempfile.TemporaryDirectory(prefix="orom-j2-review-")
        cls.addClassCleanup(cls.fresh.cleanup)
        cls.base = Path(cls.fresh.name)
        cls.lock = c.source_lock()
        cls.files, cls.origin, cls.old = c.collect(cls.lock, bundle=OPTIONS.bundle, git=OPTIONS.git)
        cls.snapshot = c.build(cls.lock, cls.files, cls.origin, cls.old)
        cls.published = c.parse((c.HERE / "catalog.json").read_bytes())
        cls.bundle = cls.base / "snapshot"
        for name, data in cls.files.items():
            p = cls.bundle / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(data)

    def changed(self, fn):
        proposed = copy.deepcopy(self.published)
        fn(proposed)
        with self.assertRaises(c.Refusal):
            c.compare(self.snapshot, proposed)

    def altered(self, path, new):
        target = self.bundle / path
        target.write_bytes(new)
        try:
            with self.assertRaises(c.Refusal):
                c.check(bundle=self.bundle)
        finally:
            target.write_bytes(self.files[path])

    def test_exact_plan(self):
        c.compare(self.snapshot, self.published)
        self.assertEqual(len(self.snapshot["buildings"]), 8)
        self.assertEqual(self.snapshot["shell_triangle_sum_excluding_leaves"],
                         {"near": 20654, "far": 5688})
        self.assertEqual(self.snapshot["blocking_source_holds"], PENDING)
        self.assertEqual(self.snapshot["paired_source_preflight"], "HOLD" if PENDING else "SOURCE_ONLY")
        self.assertFalse(self.snapshot["apk_authorized"])
        self.assertFalse(self.snapshot["placement_authorized"])
        self.assertEqual(self.snapshot["native_acceptance"], "UNVERIFIED")
        self.assertEqual(self.snapshot["device_acceptance"], "UNVERIFIED")
        self.assertEqual(self.snapshot["verified_files"],
                         358 + len(self.lock["motion_references"]) + sum(len(p["files"]) for p in self.lock["packages"].values()))

    def test_cli_codes_and_hash_locked_receipt(self):
        command = [sys.executable, "-IB", str(c.HERE / "check_catalog.py"),
                   "--bundle", str(self.bundle), "--intake"]
        result = subprocess.run(command, capture_output=True)
        self.assertEqual(result.returncode, 2 if PENDING else 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["blocking_source_holds"], PENDING)
        plan = self.base / "tampered.json"
        plan.write_bytes(c.encode(self.snapshot | {"apk_authorized": True}))
        result = subprocess.run(command + ["--compare", str(plan)], capture_output=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn(b"SOURCE_REFUSED", result.stderr)

    def test_missing_historical_motion_input(self):
        self.altered(next(iter(self.lock["motion_references"])), b"")

    def test_no_mixed_runtime_motion(self):
        self.changed(lambda d: d["buildings"]["visitor-office"].update(
            historical_motion_commit=d["buildings"]["general"]["historical_motion_commit"]))

    def test_no_old_visitor_colliders_or_disabled_lod(self):
        self.changed(lambda d: d["buildings"]["visitor-office"].update(
            proxy_contract=d["buildings"]["visitor-office"]["superseded_reference_only"]))
        self.changed(lambda d: d["buildings"]["visitor-office"].pop("lod_contract_pointer"))

    def test_no_omitted_grocery_overhead(self):
        self.changed(lambda d: d["buildings"]["grocery"].pop("overhead"))
        self.changed(lambda d: d["buildings"]["grocery"].update(
            overhead=d["buildings"]["general"]["overhead"]))

    def test_missing_legacy_source(self):
        path = next(p for p in self.files if self.origin[p] == "pr-93" and p.endswith(".glb"))
        f = self.bundle / path
        f.unlink()
        try:
            with self.assertRaises(c.Refusal):
                c.check(bundle=self.bundle)
        finally:
            f.write_bytes(self.files[path])

    def test_missing_foreground_mesh(self):
        path = c.KIT + "school/school_near.glb"
        f = self.bundle / path
        f.unlink()
        try:
            with self.assertRaises(c.Refusal):
                c.check(bundle=self.bundle)
        finally:
            f.write_bytes(self.files[path])

    def test_extra_unapproved_manifest(self):
        f = self.bundle / "supplement.json"
        f.write_bytes(b"{}")
        try:
            with self.assertRaises(c.Refusal):
                c.check(bundle=self.bundle)
        finally:
            f.unlink()

    def test_same_size_forged_contract(self):
        path = c.KIT + "general-canopy-v1/canopy-contract.json"
        b = self.files[path]
        self.altered(path, b[:-1] + bytes([b[-1] ^ 1]))

    def test_unapproved_source_lock(self):
        original = c.LOCK_SHA
        try:
            c.LOCK_SHA = "0" * 64
            with self.assertRaises(c.Refusal):
                c.source_lock()
        finally:
            c.LOCK_SHA = original

    def test_superseded_grocery_mesh(self):
        self.altered(c.KIT + "grocery-door-v2/grocery-near-v2.glb",
                     self.files[c.KIT + "shops/grocery-near.glb"])

    def test_symlink_even_if_same_bytes(self):
        path = c.KIT + "shops/README.md"
        target = self.bundle / path
        other = self.base / "same-bytes"
        other.write_bytes(self.files[path])
        target.unlink()
        try:
            target.symlink_to(other)
            with self.assertRaises(c.Refusal):
                c.check(bundle=self.bundle)
        finally:
            if target.is_symlink():
                target.unlink()
            target.write_bytes(self.files[path])

    def test_executable_mode(self):
        target = self.bundle / (c.KIT + "shops/verify_shops.py")
        old_mode = target.stat().st_mode
        target.chmod(0o755)
        try:
            with self.assertRaises(c.Refusal):
                c.check(bundle=self.bundle)
        finally:
            target.chmod(old_mode)

    def test_duplicate_json_key(self):
        with self.assertRaises(c.Refusal):
            c.parse(b'{"apk_authorized":true,"apk_authorized":false}')

    def test_traversal_and_aliases(self):
        for k in ("docs/../assets", "../docs", "docs//abc", "/assets/abc",
                  "docs/./file", "docs/file:file", "docs/a\\b"):
            with self.subTest(k=k):
                self.assertFalse(c.valid_path(k))

    def test_manifest_omissions(self):
        for key in self.published["buildings"]:
            with self.subTest(asset=key):
                self.changed(lambda d: d["buildings"].pop(key))

    def test_legacy_omission(self):
        self.changed(lambda d: d["lineage_lr084"]["source_sets"].pop())

    def test_general_mixed_leaf(self):
        self.changed(lambda d: d["buildings"]["general"].update(
            leaf=d["buildings"]["general"]["stock_leaf_reference_only"]))

    def test_general_mixed_pivot(self):
        self.changed(lambda d: d["buildings"]["general"].update(hinge_m=[1.131, 0.12, 2.705]))

    def test_grocery_mixed_far(self):
        self.changed(lambda d: d["buildings"]["grocery"].update(
            far=d["buildings"]["grocery"]["replaced_shells_reference_only"]["far"]))

    def test_missing_general_canopy(self):
        self.changed(lambda d: d["buildings"]["general"].pop("overhead"))

    def test_empty_or_duplicate_overhead(self):
        for n in (0, 2):
            with self.subTest(n=n):
                self.changed(lambda d: d["buildings"]["general"].update(extra_static_shapes=n))

    def test_missing_or_forged_approval(self):
        for key in self.snapshot["reviewed_corrections"]:
            with self.subTest(correction=key):
                self.changed(lambda d: d["reviewed_corrections"].pop(key))
        self.changed(lambda d: d["reviewed_corrections"].update(new="0"*40))

    def test_omitted_pending_corrective_scope(self):
        for key in PENDING:
            with self.subTest(pending=key):
                self.changed(lambda d: d["blocking_source_holds"].pop(key))
                self.changed(lambda d: d["buildings"][key].update(source_hold=None))
        self.changed(lambda d: d.update(paired_source_preflight="READY_FOR_PLAY"))

    def test_no_implicit_placement_or_release(self):
        self.changed(lambda d: d.update(placement_authorized=True))
        self.changed(lambda d: d.update(apk_authorized=True))
        self.changed(lambda d: d.update(apk_authorized=0))
        self.changed(lambda d: d.update(device_acceptance="PASS"))
        self.changed(lambda d: d["buildings"]["school"].update(native="PASS"))

    def test_legacy_placement_hold_not_erased(self):
        self.changed(lambda d: d["lineage_lr084"].update(restrictions=[]))

    def test_threshold_and_turn_not_upgraded(self):
        self.changed(lambda d: d["buildings"]["du_hujra"]["entry"].update(yard_y_m=0))
        self.changed(lambda d: d["buildings"]["school"].update(constraints=[]))

    def test_corner_evidence_required(self):
        self.changed(lambda d: d["buildings"]["general"].pop("overhead_evidence"))
        self.changed(lambda d: d["buildings"]["grocery"].pop("hinge_evidence"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    src = parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--bundle", type=Path)
    src.add_argument("--git", type=Path)
    OPTIONS = parser.parse_args()
    unittest.main(argv=[sys.argv[0]], verbosity=2)
