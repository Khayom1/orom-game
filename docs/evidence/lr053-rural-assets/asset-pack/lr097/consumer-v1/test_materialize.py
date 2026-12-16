"""Exercise real disposable transactions and reject stale or incompatible payloads."""
import argparse
import contextlib
import copy
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import materialize as m

OPTIONS = None
EXPECTED_RECEIPTS = {
    False: "a2f83f73e2c1be7aa909f43d581210314f4bc21b977dcd677f01fbceb8d6c9f9",
    True: "0e9c00a87ef2d556202093d0dd350db528f777731deb474150c114e1b2d2762b",
}


def args(opt=False, **changes):
    cfg = vars(OPTIONS) | {"opt_in_du_mat": opt, "mat_source": OPTIONS.mat_source if opt else None}
    return SimpleNamespace(**(cfg | changes))


class TestHandoff(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.default_source = m.Sources(args())
        cls.mat_source = m.Sources(args(True))
        cls.default = m.Selection(cls.default_source)
        cls.alt = m.Selection(cls.mat_source)

    @contextlib.contextmanager
    def scratch(self, *, base=None):
        with tempfile.TemporaryDirectory(prefix="orom-lr097-test-", dir=base) as p:
            yield Path(p)

    def check_sequence(self, plan):
        with self.scratch() as root:
            inode, mode = root.stat().st_ino, root.stat().st_mode
            dry = m.operate("dry-run", root, plan)
            self.assertEqual(m.names(root), set())
            materialized = m.operate("stage", root, plan)
            verified = m.operate("verify", root, plan)
            self.assertEqual(dry, materialized)
            self.assertEqual(dry, verified)
            sealed = root / m.BUNDLE_NAME
            result = m.json_bytes(m.operate("rollback", root, plan))
            self.assertEqual(result["restored_pre_stage_tree"], [])
            self.assertEqual(result["exact_receipt_sha256"], m.sha(dry))
            self.assertEqual(m.names(root), set())
            self.assertFalse(sealed.exists())
            self.assertEqual((root.stat().st_ino, root.stat().st_mode), (inode, mode))
            return dry

    def test_frozen_default_receipt(self):
        converted = m.json_bytes(self.check_sequence(self.default))
        self.assertEqual(m.sha(m.jbytes(converted)), EXPECTED_RECEIPTS[False])
        self.assertEqual(converted["verified_catalog_source_files"], 497)
        self.assertEqual(converted["payload_file_count"], 225)
        self.assertEqual(converted["payload_bytes"], 8_575_134)
        self.assertEqual(converted["verified_optional_input_files"], 0)
        self.assertIs(converted["optional_du_mat"]["selected"], False)

    def test_frozen_local_optional_receipt(self):
        converted = m.json_bytes(self.check_sequence(self.alt))
        self.assertEqual(m.sha(m.jbytes(converted)), EXPECTED_RECEIPTS[True])
        self.assertEqual(converted["payload_file_count"], 227)
        self.assertEqual(converted["payload_bytes"], 8_594_594)
        self.assertEqual(converted["verified_optional_input_files"], 9)
        self.assertIs(converted["optional_du_mat"]["selected"], True)

    def test_mat_rollback_full_default_bytes(self):
        with self.scratch() as root:
            m.operate("stage", root, self.default)
            tree = root / m.BUNDLE_NAME
            before = {name: (tree / name).read_bytes() for name in m.inventory(tree)[0]}
            m.operate("rollback", root, self.default)
            m.operate("stage", root, self.alt)
            m.operate("rollback", root, self.alt)
            m.operate("stage", root, self.default)
            after = {name: (tree / name).read_bytes() for name in m.inventory(tree)[0]}
            self.assertEqual(before, after)
            m.operate("rollback", root, self.default)

    def test_tampered_payload_not_deleted(self):
        with self.scratch() as root:
            m.operate("stage", root, self.default)
            f = root / m.BUNDLE_NAME / self.default.receipt["buildings"]["grocery"]["roles"]["near"]["file"]
            before = f.read_bytes()
            corrupt = before[:-1] + bytes([before[-1] ^ 1])
            f.write_bytes(corrupt)
            for op in ("verify", "rollback"):
                with self.assertRaisesRegex(ValueError, "handoff byte mismatch"):
                    m.operate(op, root, self.default)
            self.assertEqual(f.read_bytes(), corrupt)
            f.write_bytes(before)
            m.operate("rollback", root, self.default)

    def test_missing_ramp_does_not_verify(self):
        with self.scratch() as root:
            m.operate("stage", root, self.default)
            r = self.default.receipt["buildings"]["du_hujra"]["roles"]["persistent_ramp_mesh"]["file"]
            f = root / m.BUNDLE_NAME / r
            blob = f.read_bytes()
            f.unlink()
            with self.assertRaises(ValueError):
                m.operate("verify", root, self.default)
            m.write_private(f, blob)
            m.operate("rollback", root, self.default)

    def test_optional_cannot_verify_as_default_or_rollback_by_default(self):
        with self.scratch() as root:
            m.operate("stage", root, self.alt)
            for op in ("verify", "rollback"):
                with self.assertRaises(ValueError):
                    m.operate(op, root, self.default)
            m.operate("rollback", root, self.alt)

    def test_only_du_changes_and_no_wrong_companions(self):
        a, b = self.default.receipt["buildings"], self.alt.receipt["buildings"]
        self.assertEqual({k for k in a if a[k] != b[k]}, {"du_hujra"})
        before, after = a["du_hujra"]["roles"], b["du_hujra"]["roles"]
        self.assertEqual({k for k in before if before[k] != after[k]}, {"near", "matched_selector", "overhead_contract"})
        for name in ("far", "fixed_proxy_contract", "persistent_ramp_mesh", "threshold_hulls_and_directions"):
            self.assertEqual(before[name], after[name])
        self.assertFalse(before["near"]["file"] in self.alt.payload)
        self.assertFalse(after["near"]["file"] in self.default.payload)
        self.assertEqual(after["overhead_contract"]["json_pointer"], "/overhead")
        self.assertTrue(after["far"]["file"].endswith("/houses/du_hujra_far.glb"))

    def test_source_only_holds_are_not_erased(self):
        for plan in (self.default, self.alt):
            r = plan.receipt
            self.assertEqual(set(r["remaining_acceptance_holds"]), {
                "legacy_siting", "school_forecourt", "native", "mobile", "packaging", "release"})
            self.assertEqual(r["game_integration"], "HOLD")
            self.assertEqual(r["native_acceptance"], "UNVERIFIED")
            self.assertEqual(r["device_acceptance"], "UNVERIFIED")
            for key in ("placement_authorized", "release_authorized", "apk_authorized"):
                self.assertIs(r[key], False)
            self.assertFalse(r["buildings"]["school"]["policy"]["verified_site_join"])

    def test_legacy_variants_separate_and_counted(self):
        foundations = self.default.receipt["foundation"]
        self.assertEqual(foundations["verified_legacy_total_inputs"], 358)
        self.assertEqual(foundations["pair_count"], 69)
        self.assertEqual(len(foundations["base_material_triplets"]), 8)
        for k, pair in foundations["near_far_pairs"].items():
            self.assertTrue(pair["near"]["file"].endswith(k + "_near.glb"))
            self.assertTrue(pair["far"]["file"].endswith(k + "_far.glb"))
        for p in foundations["deferred_assets_by_source_path"]:
            self.assertFalse("payload/" + p in self.default.payload, p)
        self.assertFalse(any(x.endswith(".py") or "references/" in x or "/.github/" in x for x in self.default.payload))
        self.assertIn("SITING_HOLD_DEFERRED", foundations["deferred_assets_by_source_path"].values())

    def test_existing_tree_not_overwritten(self):
        with self.scratch() as root:
            p = root / "other.log"
            p.write_bytes(b"do not replace")
            for op in ("dry-run", "stage", "verify", "rollback"):
                with self.assertRaises(ValueError):
                    m.operate(op, root, self.default)
            self.assertEqual(p.read_bytes(), b"do not replace")

    def test_refuse_live_checkout_or_link(self):
        with self.scratch() as h:
            for marker in (".git", "project.godot", ".godot", ".github"):
                p = h / marker
                p.touch()
                scratch = h / "stage"
                scratch.mkdir(mode=0o700, exist_ok=True)
                with self.assertRaisesRegex(ValueError, "inside project"):
                    m.operate("stage", scratch, self.default)
                p.unlink()
            alias = h / "alias"
            alias.symlink_to(scratch, target_is_directory=True)
            with self.assertRaises(ValueError):
                m.operate("stage", alias, self.default)

    def test_refuse_nonprivate_workspace(self):
        with self.scratch() as p:
            p.chmod(0o755)
            with self.assertRaises(ValueError):
                m.operate("stage", p, self.default)
            self.assertEqual(m.names(p), set())

    def test_source_and_workspace_do_not_overlap(self):
        with self.assertRaises(ValueError):
            m.refuse_live_workspace(self.default_source.catalog_dir, [self.default_source.catalog_dir])

    def test_no_overwrite_even_empty_destination_for_atomic_rename(self):
        with self.scratch() as p:
            x, y = p / "staged", p / "foreign"
            x.mkdir()
            y.mkdir()
            (x / "control").touch()
            with self.assertRaises(FileExistsError):
                m.rename_once(x, y)
            self.assertEqual(m.names(y), set())
            self.assertEqual(m.names(x), {"control"})

    def test_injected_write_failure_returns_to_empty(self):
        with self.scratch() as p, patch.object(m, "write_private", side_effect=OSError("fixture disk failure")):
            with self.assertRaisesRegex(OSError, "fixture disk failure"):
                m.operate("stage", p, self.default)
            self.assertEqual(m.names(p), set())

    def test_extra_empty_directory_in_staged_tree_blocks_rollback(self):
        with self.scratch() as root:
            m.operate("stage", root, self.default)
            p = root / m.BUNDLE_NAME / "payload" / "foreign"
            p.mkdir(mode=0o700)
            with self.assertRaisesRegex(ValueError, "extra entry"):
                m.operate("rollback", root, self.default)
            self.assertTrue(p.is_dir())
            p.rmdir()
            m.operate("rollback", root, self.default)

    def test_symlink_and_hard_link_block_rollback(self):
        with self.scratch() as root, self.scratch() as other:
            m.operate("stage", root, self.default)
            p = root / m.BUNDLE_NAME / m.RECEIPT
            q = other / "original"
            m.write_private(q, p.read_bytes())
            p.unlink()
            p.symlink_to(q)
            with self.assertRaises(ValueError):
                m.operate("rollback", root, self.default)
            p.unlink()
            p.hardlink_to(q)
            with self.assertRaises(ValueError):
                m.operate("verify", root, self.default)
            p.unlink()
            m.write_private(p, q.read_bytes())
            m.operate("rollback", root, self.default)

    def test_old_identical_length_selector_receipt_cannot_be_injected(self):
        with self.scratch() as root:
            m.operate("stage", root, self.alt)
            p = root / m.BUNDLE_NAME / m.RECEIPT
            raw = p.read_bytes()
            changed = raw.replace(b'"apk_authorized": false', b'"apk_authorized": true ', 1)
            self.assertEqual(len(raw), len(changed))
            p.write_bytes(changed)
            with self.assertRaises(ValueError):
                m.operate("verify", root, self.alt)
            p.write_bytes(raw)
            m.operate("rollback", root, self.alt)

    def test_old_equal_length_du_near_cannot_be_injected(self):
        with self.scratch() as root:
            m.operate("stage", root, self.alt)
            default = self.default.receipt["buildings"]["du_hujra"]["roles"]["near"]["file"]
            alternate = self.alt.receipt["buildings"]["du_hujra"]["roles"]["near"]["file"]
            p = root / m.BUNDLE_NAME / alternate
            original = p.read_bytes()
            self.assertEqual(len(original), len(self.default.payload[default]))
            p.write_bytes(self.default.payload[default])
            with self.assertRaises(ValueError):
                m.operate("verify", root, self.alt)
            p.write_bytes(original)
            m.operate("rollback", root, self.alt)

    def test_old_selector_with_corrected_mat_refused_even_if_metadata_is_adjusted(self):
        other = copy.copy(self.mat_source)
        other.files = dict(other.files)
        mat_spec = m.MAT + "mat-contract-v3.json"
        settings = other.doc(mat_spec)
        d = other.catalog["buildings"]["du_hujra"]
        settings["overhead"] = other.doc(d["overhead"]["path"])["compounds"]["du_hujra"]
        other.files[mat_spec] = m.jbytes(settings)
        with self.assertRaisesRegex(ValueError, "wrong combined mat binding"):
            other.test_mat_compatibility()

    def test_catalog_script_hash_checked_before_load(self):
        with self.scratch() as root:
            d = root / "fake"
            shutil.copytree(OPTIONS.catalog, d)
            (d / "check_delta.py").write_text("raise RuntimeError('must never execute')")
            with self.assertRaisesRegex(ValueError, "upstream byte pin failed"):
                m.Sources(args(catalog=d))

    def test_catalog_extra_and_missing_rejected(self):
        with self.scratch() as root:
            d = root / "catalog"
            shutil.copytree(OPTIONS.catalog, d)
            (d / "not-pinned").mkdir()
            with self.assertRaises(ValueError):
                m.Sources(args(catalog=d))
            (d / "not-pinned").rmdir()
            (d / "independent-catalog-delta-result.json").unlink()
            with self.assertRaises(ValueError):
                m.Sources(args(catalog=d))

    def test_mat_requires_explicit_opt_in(self):
        with self.assertRaisesRegex(ValueError, "requires explicit opt-in"):
            m.Sources(args(mat_source=OPTIONS.mat_source))
        if OPTIONS.bundle is not None:
            with self.assertRaisesRegex(ValueError, "requires pinned mat subtree"):
                m.Sources(args(True, mat_source=None))

    def test_mat_separate_wrong_or_unmarked_source_refused(self):
        with self.scratch() as root:
            d = root / "mat"
            shutil.copytree(OPTIONS.mat_source, d)
            target = d / "mat-contract-v3.json"
            b = target.read_bytes()
            target.write_bytes(b[:-1])
            with self.assertRaises(ValueError):
                m.Sources(args(True, mat_source=d))
            target.write_bytes(b)
            (d / "du_hujra_mat_near_indexed.glb").unlink()
            with self.assertRaises(ValueError):
                m.Sources(args(True, mat_source=d))

    def test_unrelated_project_and_empty_folder_refused_in_exact_flat_input(self):
        if OPTIONS.bundle is None:
            self.skipTest("flat input only: do not consider unrelated Git object database entries")
        with self.scratch() as root:
            d = root / "input"
            shutil.copytree(OPTIONS.bundle, d)
            (d / "extra_init").mkdir()
            with self.assertRaisesRegex(ValueError, "unregistered source subtree"):
                m.Sources(args(bundle=d))
            (d / "extra_init").rmdir()
            f = d / "project.godot"
            f.write_text("[application]")
            with self.assertRaises(ValueError):
                m.Sources(args(bundle=d))

    def test_role_contracts_do_not_include_stock_shop_or_office(self):
        selected = self.default.receipt["buildings"]
        self.assertTrue(selected["general"]["roles"]["moving_leaf_mesh"]["file"].split("/")[-2] == "general-hinge-v2")
        self.assertTrue(selected["grocery"]["roles"]["near"]["file"].split("/")[-2] == "grocery-door-v2")
        self.assertEqual(selected["grocery"]["policy"]["moving_leaf_boxes"], 6)
        self.assertEqual(selected["visitor-office"]["policy"]["fixed_boxes"], 18)
        self.assertEqual(selected["school"]["policy"]["fixed_boxes"], 23)
        for source in ("shops/general-door-leaf.glb", "shops/grocery-near.glb", "shops/grocery-far.glb",
                       "shops/grocery-door-leaf.glb", "public-office/placement.json", "school/school.json"):
            self.assertFalse("payload/" + m.KIT + source in self.default.payload, source)

    def test_substituted_native_file_extra_refused(self):
        with self.scratch() as root:
            m.operate("stage", root, self.default)
            p = root / m.BUNDLE_NAME / "payload" / "project.godot"
            m.write_private(p, b"[application]")
            with self.assertRaises(ValueError):
                m.operate("verify", root, self.default)
            with self.assertRaises(ValueError):
                m.operate("rollback", root, self.default)
            self.assertTrue(p.exists())
            p.unlink()
            m.operate("rollback", root, self.default)

    def test_cli_unrecognized_profile_cannot_promote(self):
        result = subprocess.run([sys.executable, "-IB", str(m.HERE / "materialize.py"), "release"],
                                capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn(b"apk_authorized", result.stdout)

    def test_preloaded_git_optional_objects_if_requested(self):
        if OPTIONS.mat_git is None:
            self.skipTest("separate disposable Git store not provided")
        plan = m.Selection(m.Sources(args(True, git=OPTIONS.mat_git, bundle=None, mat_source=None)))
        self.assertEqual(plan.receipt_bytes, self.alt.receipt_bytes)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", type=Path, required=True)
    parser.add_argument("--base", type=Path, required=True)
    parser.add_argument("--mat-source", type=Path, required=True)
    parser.add_argument("--mat-git", type=Path)
    input_args = parser.add_mutually_exclusive_group(required=True)
    input_args.add_argument("--git", type=Path)
    input_args.add_argument("--bundle", type=Path)
    OPTIONS = parser.parse_args()
    unittest.main(argv=[sys.argv[0]], verbosity=2)
