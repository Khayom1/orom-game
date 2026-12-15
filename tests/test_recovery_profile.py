#!/usr/bin/env python3
"""Adversarial controller fixtures only; these tests never run Godot/profile."""
import copy
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import stat
import tempfile
import unittest
from unittest import mock
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("orom_recovery_profile", ROOT / "tools/recovery_profile.py")
rp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rp)


class RecoveryProfileTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)

    def origin(self):
        return {"id": rp.ORIGINAL_RUN, "head_sha": rp.CURRENT, "status": "completed",
                "conclusion": "success", "run_attempt": 1, "workflow_id": rp.WORKFLOW_ID,
                "path": ".github/workflows/android.yml", "event": "push",
                "head_branch": "feature/orom-sarband",
                "repository": {"id": rp.REPOSITORY_ID, "full_name": "Khayom1/orom-game", "private": False},
                "head_repository": {"id": rp.REPOSITORY_ID}}

    def archive(self, entries=None):
        path = self.root / "prepared.zip"
        with ZipFile(path, "w", ZIP_DEFLATED) as bundle:
            for name, data in entries or [("visual/sky.hdr", b"fixture HDR"), ("characters/person.glb", b"fixture GLB")]:
                bundle.writestr(name, data)
        return path

    def receipt(self, path):
        with ZipFile(path) as bundle:
            count = sum(not item.is_dir() for item in bundle.infolist())
        value = rp.sha256(path)
        return {"name": rp.PREPARED_NAME, "id": 123, "source_commit": rp.CURRENT,
                "workflow_run": {"id": rp.ORIGINAL_RUN, "head_sha": rp.CURRENT},
                "expired": False, "digest": "sha256:" + value, "downloaded_zip_sha256": value,
                "downloaded_zip_bytes": path.stat().st_size, "size_in_bytes": path.stat().st_size,
                "files": count, "crc_verified": True}

    def row(self):
        intervals = [30.0 + index / 10.0 for index in range(60)]
        calls = [140 + index % 3 for index in range(60)]
        primitives = [40000 + index for index in range(60)]
        elapsed = sum(intervals) / 1000 + .0001
        return {"scenario": "coast", "sample_frames": 60, "raw_frame_intervals_ms": intervals,
                "raw_draw_calls": calls, "raw_primitives": primitives, "elapsed_seconds": elapsed,
                "mean_fps": 60 / elapsed, "frame_p50_ms": sorted(intervals)[30],
                "frame_p95_ms": sorted(intervals)[57], "median_draw_calls": sorted(calls)[30],
                "median_primitives": sorted(primitives)[30], "engine_static_mib": 128.0,
                "reported_video_mib": 300.0, "render_scale": .82}

    def report(self, commit=rp.BASELINE):
        return {"passed": True, "source_commit": commit, "engine": "4.6.3-stable (official)",
                "engine_build_hash": rp.ENGINE_BUILD, "renderer": "mobile", "display_server": "X11",
                "resolution": [1280, 720], "actual_cap": 30, "adaptive": False, "physical_A35": False,
                "time_scale": 1.0, "physics_ticks": 60, "physics_backend_setting": "DEFAULT",
                "physics_backend_observed": dict(rp.PHYSICS_CLASSES), "physics_threaded": False,
                "inspection_scope": {"inspection_mode": True, "soundscape_enabled": False,
                    "guest_saving_enabled": False, "world_saving_enabled": None,
                    "vehicle_audio_enabled": [], "full_shipping_cpu_audio_benchmark": False},
                "readiness": {"ready": True, "player_on_floor": True, "stream_area_ready": True,
                              "elapsed_seconds": 1.0}, "warmup_draws": 18, "sample_draws": 60,
                "climate_seconds_start": 0, "climate_seconds_end": 3.0, "samples": [self.row()]}

    def test_exact_origin(self):
        self.assertEqual(rp.validate_origin(self.origin())["head_sha"], rp.CURRENT)

    def test_failed_running_other_attempt_or_source_rejected(self):
        for key, value in (("status", "in_progress"), ("conclusion", "failure"), ("run_attempt", 2),
                           ("head_sha", "a" * 40), ("workflow_id", 0), ("id", rp.ORIGINAL_RUN + 1), ("run_attempt", True)):
            with self.subTest(key=key):
                data = self.origin(); data[key] = value
                with self.assertRaises(rp.Refusal):
                    rp.validate_origin(data)

    def test_different_repository_rejected(self):
        data = self.origin(); data["repository"]["id"] = 1
        with self.assertRaises(rp.Refusal):
            rp.validate_origin(data)

    def test_safe_path_is_not_normalized_away(self):
        for name in ("../x", "/tmp/x", "assets//x", "assets/./x", "assets/a/../b", "C:/x", "x\\y", ""):
            with self.subTest(name=name), self.assertRaises(rp.Refusal):
                rp.safe_path(name)

    def test_unexpected_resource_roots_and_keys_rejected(self):
        for name in ("game/main.gd", "assets/surfaces/new.png", "characters/.env/config",
                     "assets/visual/private.jks", "assets/characters/.godot/cache"):
            with self.subTest(name=name), self.assertRaises(rp.Refusal):
                rp.resource_path(name)

    def test_both_supported_prepared_roots_canonicalize(self):
        self.assertEqual(str(rp.resource_path("visual/sky.hdr")), "assets/visual/sky.hdr")
        self.assertEqual(str(rp.resource_path("assets/visual/sky.hdr")), "assets/visual/sky.hdr")

    def test_complete_hash_bound_prepared_inventory(self):
        path = self.archive()
        rows = rp.prepared_inventory(path, self.receipt(path))
        self.assertEqual(len(rows), 2)
        self.assertEqual(rows["visual/sky.hdr"]["sha256"], hashlib.sha256(b"fixture HDR").hexdigest())

    def test_prepared_explicit_assets_directory_allowed(self):
        path = self.archive([("assets/", b""), ("assets/visual/sky.hdr", b"fixture")])
        self.assertEqual(len(rp.prepared_inventory(path, self.receipt(path))), 1)

    def test_prepared_identity_crc_and_hash_refused(self):
        path = self.archive()
        receipt = self.receipt(path)
        for key, value in (("name", "orom-build-evidence"), ("source_commit", rp.BASELINE),
                           ("crc_verified", False), ("expired", True), ("digest", "sha256:" + "0" * 64),
                           ("downloaded_zip_bytes", 1), ("files", 0)):
            with self.subTest(key=key):
                bad = dict(receipt); bad[key] = value
                with self.assertRaises(rp.Refusal):
                    rp.prepared_inventory(path, bad)

    def test_prepared_wrong_workflow(self):
        path = self.archive(); receipt = self.receipt(path)
        receipt["workflow_run"]["id"] += 1
        with self.assertRaises(rp.Refusal):
            rp.prepared_inventory(path, receipt)

    def test_prepared_member_receipt_mismatch(self):
        path = self.archive(); receipt = self.receipt(path)
        receipt["members_sha256"] = "0" * 64
        with self.assertRaises(rp.Refusal):
            rp.prepared_inventory(path, receipt)

    def test_duplicate_canonical_resource_rejected(self):
        path = self.archive([("visual/a.hdr", b"one"), ("assets/visual/a.hdr", b"two")])
        with self.assertRaises(rp.Refusal):
            rp.prepared_inventory(path, self.receipt(path))

    def test_case_collision_rejected(self):
        path = self.archive([("visual/A.hdr", b"one"), ("visual/a.hdr", b"two")])
        with self.assertRaises(rp.Refusal):
            rp.prepared_inventory(path, self.receipt(path))

    def test_file_shadowing_directory_rejected(self):
        path = self.archive([("visual/path", b"one"), ("visual/path/a.hdr", b"two")])
        with self.assertRaises(rp.Refusal):
            rp.prepared_inventory(path, self.receipt(path))

    def test_link_and_special_file_rejected(self):
        for mode in (stat.S_IFLNK | 0o777, stat.S_IFIFO | 0o644):
            with self.subTest(mode=mode):
                item = ZipInfo("visual/object")
                item.create_system = 3; item.external_attr = mode << 16
                path = self.archive([(item, b"target")])
                with self.assertRaises(rp.Refusal):
                    rp.prepared_inventory(path, self.receipt(path))

    def test_expansion_bound_applied_before_restore(self):
        path = self.archive([("visual/large.hdr", b"x" * 20)])
        with mock.patch.object(rp, "MAX_EXPANDED_BYTES", 10), self.assertRaises(rp.Refusal):
            rp.prepared_inventory(path, self.receipt(path))
        self.assertEqual(sorted(p.name for p in self.root.iterdir()), ["prepared.zip"])

    def test_tracked_art_and_manifest_are_never_overwritten(self):
        path = self.archive([("visual/sky.hdr", b"new HDR"), ("visual/manifest.json", b"new metadata"),
                             ("characters/person.glb", b"new missing model")])
        inventory = rp.prepared_inventory(path, self.receipt(path))
        project = self.root / "baseline"
        (project / "assets/visual").mkdir(parents=True)
        (project / "assets/visual/sky.hdr").write_bytes(b"original HDR")
        (project / "assets/visual/manifest.json").write_bytes(b"original metadata")
        tree = {name: {"blob": "fixture"} for name in ("assets/visual/sky.hdr", "assets/visual/manifest.json")}
        result = rp.restore_missing_assets(project, tree, path, inventory)
        self.assertEqual((project / "assets/visual/sky.hdr").read_bytes(), b"original HDR")
        self.assertEqual((project / "assets/visual/manifest.json").read_bytes(), b"original metadata")
        self.assertEqual((project / "assets/characters/person.glb").read_bytes(), b"new missing model")
        self.assertEqual(result["tracked_overwrites"], [])
        self.assertEqual(len(result["tracked_resources_preserved"]), 2)

    def test_existing_untracked_resource_is_not_silently_reused(self):
        path = self.archive([("visual/sky.hdr", b"fixture")])
        inventory = rp.prepared_inventory(path, self.receipt(path))
        project = self.root / "project"; (project / "assets/visual").mkdir(parents=True)
        (project / "assets/visual/sky.hdr").write_bytes(b"unknown")
        with self.assertRaises(rp.Refusal):
            rp.restore_missing_assets(project, {}, path, inventory)

    def test_changed_tracked_blob_rejected(self):
        project = self.root / "project"; project.mkdir()
        path = project / "project.godot"; original = b"tracked"
        path.write_bytes(original)
        blob = hashlib.sha1(b"blob 7\0" + original).hexdigest()
        tree = {"project.godot": {"blob": blob, "mode": "100644"}}
        self.assertEqual(rp.tracked_snapshot(project, tree)["project.godot"]["git_blob"], blob)
        path.write_bytes(b"changed")
        with self.assertRaises(rp.Refusal):
            rp.tracked_snapshot(project, tree)

    def test_original_source16_timing_loop_is_preserved(self):
        original = (ROOT / "qa/profile_route.gd").read_text()
        harness = rp.external_harness(original, self.root, "1-baseline04", rp.BASELINE)
        self.assertEqual(rp.measured_block(harness), rp.measured_block(original))
        self.assertEqual(harness.count("await sample(\"coast\")"), 1)
        self.assertNotIn("await sample(\"phone-home\")", harness)
        self.assertIn('"raw_frame_intervals_ms"', harness)
        self.assertGreater(harness.index("var raw_intervals"), harness.index("var elapsed:="))

    def test_changed_sampler_rejected(self):
        original = (ROOT / "qa/profile_route.gd").read_text().replace("for frame in 60:", "for frame in 61:")
        with self.assertRaises(rp.Refusal):
            rp.external_harness(original, self.root, "fixture", rp.CURRENT)

    def test_valid_raw_math(self):
        value = rp.validate_metrics(self.row())
        self.assertAlmostEqual(value["sampling_tail_overhead_ms"], .1, places=6)

    def test_nan_inf_bool_or_negative_raw_samples_rejected(self):
        for value in (float("nan"), float("inf"), True, -1.0, 0.0):
            row = self.row(); row["raw_frame_intervals_ms"][10] = value
            with self.subTest(value=value), self.assertRaises(rp.Refusal):
                rp.validate_metrics(row)

    def test_missing_raw_samples_rejected(self):
        row = self.row(); row["raw_draw_calls"].pop()
        with self.assertRaises(rp.Refusal):
            rp.validate_metrics(row)

    def test_unrelated_fps_or_percentile_rejected(self):
        for field in ("mean_fps", "frame_p50_ms", "frame_p95_ms", "median_draw_calls", "median_primitives"):
            row = self.row(); row[field] += 1
            with self.subTest(field=field), self.assertRaises(rp.Refusal):
                rp.validate_metrics(row)

    def test_elapsed_must_match_interval_sum(self):
        row = self.row(); row["elapsed_seconds"] += 1; row["mean_fps"] = 60 / row["elapsed_seconds"]
        with self.assertRaises(rp.Refusal):
            rp.validate_metrics(row)

    def test_exact_default_observed_godot_backend_accepted(self):
        rp.validate_pass(self.report(), rp.BASELINE)
        value = self.report(rp.CURRENT); value["physics_backend_setting"] = "GodotPhysics3D"
        rp.validate_pass(value, rp.CURRENT)

    def test_jolt_generic_or_wrong_engine_rejected(self):
        for key, value in (("physics_backend_setting", "Jolt Physics"),
                           ("physics_backend_observed", {"space_state_class": "PhysicsDirectSpaceState3D", "body_state_class": "PhysicsDirectBodyState3D"}),
                           ("engine_build_hash", "0" * 40), ("physics_threaded", True)):
            data = self.report(); data[key] = value
            with self.subTest(key=key), self.assertRaises(rp.Refusal):
                rp.validate_pass(data, rp.BASELINE)

    def test_renderer_cap_resolution_or_adaptation_change_rejected(self):
        for key, value in (("renderer", "gl_compatibility"), ("display_server", "headless"),
                           ("resolution", [640, 360]), ("actual_cap", 60), ("adaptive", True),
                           ("time_scale", 2.0), ("source_commit", rp.CURRENT), ("physical_A35", True)):
            data = self.report(); data[key] = value
            with self.subTest(key=key), self.assertRaises(rp.Refusal):
                rp.validate_pass(data, rp.BASELINE)

    def test_active_sounds_or_saves_not_misrepresented_as_inspection(self):
        for key, value in (("soundscape_enabled", True), ("guest_saving_enabled", True),
                           ("world_saving_enabled", True), ("world_saving_enabled", 0),
                           ("vehicle_audio_enabled", [None]), ("vehicle_audio_enabled", [True])):
            data = self.report(); data["inspection_scope"][key] = value
            with self.subTest(key=key, value=value), self.assertRaises(rp.Refusal):
                rp.validate_pass(data, rp.BASELINE)

    def test_unready_or_unbounded_loading_rejected(self):
        for key, value in (("ready", False), ("player_on_floor", False),
                           ("stream_area_ready", False), ("elapsed_seconds", 90.0)):
            data = self.report(); data["readiness"][key] = value
            with self.subTest(key=key), self.assertRaises(rp.Refusal):
                rp.validate_pass(data, rp.BASELINE)

    def test_preview_retains_original_bytes_and_fresh_provenance(self):
        output = self.root / "out"; output.mkdir()
        (output / "summary.json").write_text('{"fixture":true}')
        (output / "source-proof.json").write_text('{"fixture":true}')
        image = output / "1-baseline04-coast.png"; image.write_bytes(b"UNIT FIXTURE, NOT AN IMAGE")
        proof = {"controller": {"commit": "a" * 40}, "recovery_workflow_run_id": 99}
        index = rp.publish_preview(output, proof, [{"pass_id": "1-baseline04"}])
        self.assertEqual(index["review_status"], "pending")
        self.assertEqual(index["source_commit"], rp.CURRENT)
        row = next(row for row in index["files"] if row["path"].endswith(".png"))
        self.assertEqual(row["kind"], "profile_supplement")
        self.assertNotIn("artifact_id", row)
        self.assertNotIn("member", row)
        self.assertEqual(row["sha256"], rp.sha256(image))
        self.assertEqual((output / "preview" / image.name).read_bytes(), image.read_bytes())


if __name__ == "__main__":
    unittest.main()
