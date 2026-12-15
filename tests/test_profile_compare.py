"""Evidence-integrity checks; no renderer, baseline mutation or benchmark."""
import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("profile_compare", ROOT / "tools/profile_compare.py")
profile = importlib.util.module_from_spec(spec)
spec.loader.exec_module(profile)


class ProfileProof(unittest.TestCase):
    def test_actual_blob_identity_rejects_mutated_source(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            content = b"retained baseline\n"
            (root / "project.godot").write_bytes(content)
            blob = hashlib.sha1(b"blob " + str(len(content)).encode() + b"\0" + content).hexdigest()
            tree = ("100644 blob " + blob + "\tproject.godot\0").encode()
            self.assertEqual(profile.tracked_snapshot(root, tree)["project.godot"]["blob"], blob)
            (root / "project.godot").write_bytes(content + b"changed")
            with self.assertRaisesRegex(RuntimeError, "Tracked source differs"):
                profile.tracked_snapshot(root, tree)

    def test_symlink_source_cannot_substitute_mutable_external_bytes(self):
        tree = ("120000 blob " + "a" * 40 + "\texternal\0").encode()
        with self.assertRaisesRegex(RuntimeError, "Unsupported source tree"):
            profile.tracked_snapshot(Path("/unused"), tree)

    def test_external_outputs_preserve_actual_sampler(self):
        original = (ROOT / "qa/profile_route.gd").read_text()
        derived = profile.external_harness(original, Path("/tmp/profile comparison"), "current", "1" * 40)
        self.assertEqual(profile.measurement_code(original), profile.measurement_code(derived))
        self.assertIn('save_png("/tmp/profile comparison/current-"+title+".png")', derived)
        self.assertIn('FileAccess.open("/tmp/profile comparison/current.json",FileAccess.WRITE)', derived)
        self.assertNotIn('"res://build/profile.json"', derived)
        self.assertIn('"physics_backend_setting":ProjectSettings.get_setting(', derived)
        self.assertEqual(derived.count('"source_commit":'), 1)

    def test_existing_baseline_commit_field_is_replaced_once(self):
        original = (ROOT / "qa/profile_route.gd").read_text()
        original = original.replace("var result:={", 'var result:={"source_commit":"' + "0" * 40 + '",')
        derived = profile.external_harness(original, Path("/tmp/new-proof"), "baseline04", "2" * 40)
        self.assertEqual(derived.count('"source_commit":'), 1)
        self.assertIn('"source_commit":"' + "2" * 40 + '"', derived)
        self.assertNotIn('"source_commit":"' + "0" * 40 + '"', derived)

    def test_unknown_output_schema_fails_without_old_evidence_write(self):
        original = (ROOT / "qa/profile_route.gd").read_text()
        changed = original.replace('"res://build/profile-"+title+".png"', '"unexpected.png"')
        with self.assertRaisesRegex(RuntimeError, "screenshot output"):
            profile.external_harness(changed, Path("/tmp/new-proof"), "current", "1" * 40)

    def test_sampler_change_is_detectable(self):
        original = (ROOT / "qa/profile_route.gd").read_text()
        changed = original.replace("for frame in 60:", "for frame in 59:")
        self.assertNotEqual(profile.measurement_code(original), profile.measurement_code(changed))


if __name__ == "__main__":
    unittest.main()
