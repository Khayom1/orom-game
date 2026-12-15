"""Evidence-integrity checks; no renderer, baseline mutation or benchmark."""
import hashlib
import importlib.util
import copy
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
        self.assertIn('game.get_world_3d().direct_space_state.get_class()', derived)
        self.assertIn('PhysicsServer3D.body_get_direct_state(game.player.get_rid()).get_class()', derived)
        self.assertIn('"OROM_PROFILE_PHYSICS "', derived)
        self.assertIn('"full_shipping_cpu_audio_benchmark":false', derived)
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

    def physics_report(self, raw="DEFAULT"):
        return {
            "engine": "4.6.3-stable (official)",
            "engine_build_hash": profile.ENGINE_BUILD_HASH,
            "physics_backend_setting": raw,
            "physics_backend_observed": copy.deepcopy(profile.PHYSICS_OBSERVED),
            "physics_threaded": False,
        }

    def test_pinned_observed_default_and_explicit_backend_retain_raw_strings(self):
        for raw in ("DEFAULT", "GodotPhysics3D"):
            report = self.physics_report(raw)
            before = copy.deepcopy(report)
            evidence = profile.validate_physics_evidence(report, profile.ENGINE_SHA256)
            self.assertEqual(evidence["raw_setting"], raw)
            self.assertEqual(evidence["observed"], profile.PHYSICS_OBSERVED)
            self.assertEqual(report, before)

    def test_alias_string_alone_is_not_implementation_evidence(self):
        report = self.physics_report()
        del report["physics_backend_observed"]
        with self.assertRaisesRegex(RuntimeError, "Actual sampled-world physics"):
            profile.validate_physics_evidence(report, profile.ENGINE_SHA256)

    def test_generic_wrapper_class_cannot_identify_backend(self):
        report = self.physics_report()
        report["physics_backend_observed"] = {"server_class": "PhysicsServer3D"}
        with self.assertRaisesRegex(RuntimeError, "Actual sampled-world physics"):
            profile.validate_physics_evidence(report, profile.ENGINE_SHA256)

    def test_real_jolt_direct_state_control_is_rejected(self):
        for raw in ("DEFAULT", "GodotPhysics3D", "Jolt Physics"):
            report = self.physics_report(raw)
            report["physics_backend_observed"] = {
                "space_state_class": "JoltPhysicsDirectSpaceState3D",
                "body_state_class": "JoltPhysicsDirectBodyState3D",
            }
            with self.assertRaises(RuntimeError):
                profile.validate_physics_evidence(report, profile.ENGINE_SHA256)

    def test_both_independent_direct_state_classes_are_required(self):
        for key in profile.PHYSICS_OBSERVED:
            report = self.physics_report()
            report["physics_backend_observed"][key] = "PhysicsDirectState3D"
            with self.assertRaisesRegex(RuntimeError, "Actual sampled-world physics"):
                profile.validate_physics_evidence(report, profile.ENGINE_SHA256)

    def test_backend_default_rule_is_not_applied_to_another_engine(self):
        for key, value in (("engine", "4.7-stable (official)"), ("engine_build_hash", "0" * 40)):
            report = self.physics_report()
            report[key] = value
            with self.assertRaisesRegex(RuntimeError, "exact official 4.6.3"):
                profile.validate_physics_evidence(report, profile.ENGINE_SHA256)
        with self.assertRaisesRegex(RuntimeError, "exact official 4.6.3"):
            profile.validate_physics_evidence(self.physics_report(), "0" * 64)

    def test_unknown_declared_backend_or_thread_mode_is_rejected(self):
        with self.assertRaisesRegex(RuntimeError, "Unsupported declared"):
            profile.validate_physics_evidence(self.physics_report("custom"), profile.ENGINE_SHA256)
        for value in (True, None, 0, "false"):
            report = self.physics_report()
            report["physics_threaded"] = value
            with self.assertRaisesRegex(RuntimeError, "non-threaded"):
                profile.validate_physics_evidence(report, profile.ENGINE_SHA256)


if __name__ == "__main__":
    unittest.main()
