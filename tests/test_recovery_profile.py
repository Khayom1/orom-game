#!/usr/bin/env python3
"""Adversarial controller fixtures only; these tests never run Godot/profile."""
import copy
import hashlib
import importlib.util
import io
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
publisher_spec = importlib.util.spec_from_file_location("orom_recovery_preview", ROOT / "tools/publish_recovery_preview.py")
publisher = importlib.util.module_from_spec(publisher_spec)
publisher_spec.loader.exec_module(publisher)


class RecoveryProfileTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)

    def identity_args(self, recovery_run=None, local_invocation_id=None):
        return rp.argparse.Namespace(recovery_run=recovery_run, local_invocation_id=local_invocation_id)

    def cli_args(self):
        return [item for name in ("repo", "prepared-zip", "prepared-receipt", "run-proof",
                                  "godot", "vulkan-icd", "work", "output")
                for item in ("--" + name, str(self.root / name))]

    def test_local_identity_has_null_workflow_and_separate_label(self):
        value = rp.invocation_identity(self.identity_args(local_invocation_id="local-source16-coast-20261215-01"), {})
        self.assertEqual(value, {"execution_kind": "local", "recovery_workflow_run_id": None,
                                 "local_invocation_id": "local-source16-coast-20261215-01"})
        self.assertEqual(json.loads(json.dumps(value))["recovery_workflow_run_id"], None)

    def test_actual_actions_environment_supplies_remote_identity(self):
        value = rp.invocation_identity(self.identity_args(), {"GITHUB_ACTIONS": "true", "GITHUB_RUN_ID": "12345"})
        self.assertEqual(value, {"execution_kind": "github-actions", "recovery_workflow_run_id": 12345,
                                 "local_invocation_id": None})

    def test_explicit_remote_identity_must_match_actual_workflow(self):
        env = {"GITHUB_ACTIONS": "true", "GITHUB_RUN_ID": "12345"}
        self.assertEqual(rp.invocation_identity(self.identity_args(recovery_run=12345), env)["recovery_workflow_run_id"], 12345)
        for requested in (12346, 0, -1, True, "12345"):
            with self.subTest(requested=requested), self.assertRaises(rp.Refusal):
                rp.invocation_identity(self.identity_args(recovery_run=requested), env)

    def test_positive_cli_number_cannot_invent_a_remote_workflow(self):
        for env in ({}, {"GITHUB_RUN_ID": "12345"}, {"GITHUB_ACTIONS": "false", "GITHUB_RUN_ID": "12345"},
                    {"GITHUB_ACTIONS": "true"}, {"GITHUB_ACTIONS": "true", "GITHUB_RUN_ID": "0012345"},
                    {"GITHUB_ACTIONS": "true", "GITHUB_RUN_ID": "12345\n"}):
            with self.subTest(env=env), self.assertRaises(rp.Refusal):
                rp.invocation_identity(self.identity_args(recovery_run=12345), env)

    def test_local_label_cannot_also_claim_a_workflow(self):
        for requested, env in ((1, {}), (0, {}), (None, {"GITHUB_RUN_ID": "12345"}),
                               (None, {"GITHUB_ACTIONS": "true"}),
                               (None, {"GITHUB_ACTIONS": "TRUE"}),
                               (None, {"GITHUB_ACTIONS": "true", "GITHUB_RUN_ID": "12345"})):
            with self.subTest(requested=requested, env=env), self.assertRaises(rp.Refusal):
                rp.invocation_identity(self.identity_args(requested, "local-coast-01"), env)

    def test_missing_identity_outside_actions_is_not_guessed(self):
        with self.assertRaisesRegex(rp.Refusal, "local-invocation-id"):
            rp.invocation_identity(self.identity_args(), {})

    def test_local_identifier_is_bounded_non_path_non_url(self):
        for label in ("", "12345", "local-", "local-../x", "local-a/b", "local-a\\b", "local-a b",
                      "local-a\n", "https://example.invalid/run", "local-" + "a" * 91):
            with self.subTest(label=label), self.assertRaises(rp.Refusal):
                rp.invocation_identity(self.identity_args(local_invocation_id=label), {})

    def test_ambiguous_serialized_identity_is_rejected(self):
        good = {"execution_kind": "local", "recovery_workflow_run_id": None, "local_invocation_id": "local-coast-01"}
        for patch in ({"execution_kind": "github-actions"}, {"recovery_workflow_run_id": 1},
                      {"recovery_workflow_run_id": 0}, {"local_invocation_id": None},
                      {"execution_kind": "github-actions", "recovery_workflow_run_id": True, "local_invocation_id": None},
                      {"execution_kind": "github-actions", "recovery_workflow_run_id": "12345", "local_invocation_id": None}):
            with self.subTest(patch=patch), self.assertRaises(rp.Refusal):
                rp.validate_invocation_identity({**good, **patch})
        for field in good:
            incomplete = dict(good); del incomplete[field]
            with self.subTest(missing=field), self.assertRaises(rp.Refusal):
                rp.validate_invocation_identity(incomplete)

    def test_cli_identity_flags_are_mutually_exclusive(self):
        with mock.patch("sys.stderr", new_callable=io.StringIO), self.assertRaises(SystemExit) as caught:
            rp.parser().parse_args(self.cli_args() + ["--recovery-run", "12345", "--local-invocation-id", "local-coast-01"])
        self.assertEqual(caught.exception.code, 2)

    def test_invalid_identity_refuses_before_native_or_output_creation(self):
        args = rp.parser().parse_args(self.cli_args() + ["--recovery-run", "12345"])
        with mock.patch.dict(rp.os.environ, {"DISPLAY": ":99"}, clear=True), \
                mock.patch.object(rp, "engine_identity") as engine, \
                mock.patch.object(rp, "logged_run") as native, self.assertRaises(rp.Refusal):
            rp.execute(args)
        engine.assert_not_called(); native.assert_not_called()
        self.assertFalse(args.work.exists()); self.assertFalse(args.output.exists())

    def test_late_local_failure_keeps_its_real_invocation_identity(self):
        def fail_after_creating_output(args):
            args._invocation = rp.invocation_identity(args, {})
            args.output.mkdir(); args._created_output = True
            raise rp.Refusal("Fixture late native refusal; no profile was run")
        with mock.patch.object(rp, "execute", side_effect=fail_after_creating_output), \
                mock.patch("sys.stderr", new_callable=io.StringIO):
            result = rp.main(self.cli_args() + ["--local-invocation-id", "local-coast-01"])
        self.assertEqual(result, 2)
        failure = rp.read_json(self.root / "output/recovery-profile-failure.json")
        self.assertFalse(failure["passed"])
        self.assertEqual(failure["original_run_id"], rp.ORIGINAL_RUN)
        self.assertEqual(failure["execution_kind"], "local")
        self.assertIsNone(failure["recovery_workflow_run_id"])
        self.assertEqual(failure["local_invocation_id"], "local-coast-01")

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

    def view(self, commit=rp.BASELINE):
        result = copy.deepcopy(rp.COMMON_VIEW)
        result.update({"camera_origin": [0.0, 2.5, 10.45], "player_feet": [0.0, 1.0, 7.0],
                       "camera_basis": [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]],
                       "observed_after_warmup_draws": 18, "external_only_common_view": True,
                       "original_camera_far": 240.0 if commit == rp.BASELINE else 640.0})
        return result

    def report(self, commit=rp.BASELINE):
        return {"passed": True, "source_commit": commit, "engine": "4.6.3-stable (official)",
                "engine_build_hash": rp.ENGINE_BUILD, "renderer": "mobile", "display_server": "X11",
                "resolution": [1280, 720], "actual_cap": 30, "adaptive": False, "physical_A35": False,
                "audio_driver": "Dummy", "auditory_assessment": False, "measured_view": self.view(commit),
                "pass_id": "fixture-" + commit[:7],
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
        self.assertLess(harness.index("await draw_frames(18)"), harness.index("measured_view=observe_view()"))
        self.assertLess(harness.index("measured_view=observe_view()"), harness.index("var started:="))
        self.assertIn("game.player.camera.far=240.0", harness)
        self.assertIn("game.player.first_person=false", harness)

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
                           ("audio_driver", "ALSA"), ("auditory_assessment", True),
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
        proof = {"controller": {"commit": "a" * 40}, "execution_kind": "github-actions",
                 "recovery_workflow_run_id": 99, "local_invocation_id": None}
        index = rp.publish_preview(output, proof, [{"pass_id": "1-baseline04", "source_commit": rp.BASELINE}])
        self.assertEqual(index["review_status"], "pending")
        self.assertEqual(index["source_commit"], rp.CURRENT)
        row = next(row for row in index["files"] if row["path"].endswith(".png"))
        self.assertEqual(row["kind"], "profile_supplement")
        self.assertEqual(row["source_commit"], rp.CURRENT)
        self.assertEqual(row["rendered_source_commit"], rp.BASELINE)
        self.assertNotIn("artifact_id", row)
        self.assertNotIn("member", row)
        self.assertEqual(row["sha256"], rp.sha256(image))
        self.assertEqual((output / "preview" / image.name).read_bytes(), image.read_bytes())
        manifest = output / "preview/PREVIEW_MANIFEST.json"
        publisher.validate_preview(manifest.parent, rp.sha256(manifest), "profile", "a" * 40, 99)

    def test_local_preview_preserves_null_and_cannot_publish_as_remote(self):
        output = self.root / "out"; output.mkdir()
        (output / "summary.json").write_text('{"fixture":true}')
        (output / "source-proof.json").write_text('{"fixture":true}')
        image = output / "1-baseline04-coast.png"; image.write_bytes(b"UNIT FIXTURE, NOT AN IMAGE")
        proof = {"controller": {"commit": "a" * 40},
                 **rp.invocation_identity(self.identity_args(local_invocation_id="local-coast-01"), {})}
        index = rp.publish_preview(output, proof, [{"pass_id": "1-baseline04", "source_commit": rp.BASELINE}])
        self.assertIsNone(index["recovery_workflow_run_id"])
        self.assertEqual(index["local_invocation_id"], "local-coast-01")
        self.assertEqual(index["execution_kind"], "local")
        self.assertEqual(index["source_commit"], rp.CURRENT)
        self.assertEqual(index["run_id"], rp.ORIGINAL_RUN)
        manifest = output / "preview/PREVIEW_MANIFEST.json"
        with self.assertRaisesRegex(ValueError, "another recovery workflow"):
            publisher.validate_preview(manifest.parent, rp.sha256(manifest), "profile", "a" * 40, 99)

    def test_ambiguous_preview_identity_refused_before_writing(self):
        output = self.root / "out"; output.mkdir()
        proof = {"controller": {"commit": "a" * 40}, "execution_kind": "local",
                 "recovery_workflow_run_id": 99, "local_invocation_id": "local-coast-01"}
        with self.assertRaises(rp.Refusal):
            rp.publish_preview(output, proof, [])
        self.assertEqual(list(output.iterdir()), [])

    def test_view_configuration_and_original_far_are_not_silently_normalized(self):
        for key, value in (("far", 640.0), ("near", .1), ("fov", 75.0), ("first_person", True),
                           ("yaw", .1), ("pitch", 0), ("viewport", [800, 600]),
                           ("original_camera_far", 240.0), ("observed_after_warmup_draws", 0)):
            view = self.view(rp.CURRENT); view[key] = value
            with self.subTest(key=key), self.assertRaises(rp.Refusal):
                rp.validate_view(view, rp.CURRENT)

    def test_numeric_view_rejects_nonfinite_scaled_and_reflected_basis(self):
        for malformed in ([[1, 0, 0], [0, 1, 0], [0, 0, -1]],
                          [[2, 0, 0], [0, 1, 0], [0, 0, 1]],
                          [[float("nan"), 0, 0], [0, 1, 0], [0, 0, 1]]):
            view = self.view(); view["camera_basis"] = malformed
            with self.assertRaises(rp.Refusal):
                rp.validate_view(view, rp.BASELINE)

    def test_small_observed_pose_difference_is_disclosed(self):
        first, second = self.report(), self.report(rp.CURRENT)
        second["measured_view"]["camera_origin"][0] += .012
        proof = rp.compare_views([first, second])
        self.assertAlmostEqual(proof["observed_differences"][1]["camera_origin_delta_metres"], .012)
        self.assertEqual(proof["original_far_metres"], {"baseline04": 240.0, "source16": 640.0})
        self.assertTrue(proof["external_only_override"])

    def test_material_camera_translation_or_rotation_refused(self):
        for kind in ("translation", "rotation"):
            first, second = self.report(), self.report(rp.CURRENT)
            if kind == "translation":
                second["measured_view"]["camera_origin"][0] += .051
            else:
                angle = math.radians(1.0); c, t = math.cos(angle), math.sin(angle)
                second["measured_view"]["camera_basis"] = [[c, 0, -t], [0, 1, 0], [t, 0, c]]
            with self.subTest(kind=kind), self.assertRaises(rp.Refusal):
                rp.compare_views([first, second])

    def test_own_import_configuration_and_current_baker_are_staged(self):
        project = self.root / "project"; (project / "tools").mkdir(parents=True)
        (project / "tools/configure_imports.py").write_text("# source fixture")
        (project / "tools/bake_settlements.gd").write_text("# source fixture")
        before = rp.preparation_commands(project, rp.BASELINE, Path("/fixture/godot"))
        after = rp.preparation_commands(project, rp.CURRENT, Path("/fixture/godot"))
        self.assertEqual([row[0] for row in before], ["initial-import", "configure-imports", "configured-import"])
        self.assertEqual([row[0] for row in after], [row[0] for row in before] + ["settlement-bake"])
        for label, argv in after:
            if label != "configure-imports":
                self.assertEqual(argv[argv.index("--audio-driver") + 1], "Dummy")
        (project / "tools/bake_settlements.gd").unlink()
        with self.assertRaises(rp.Refusal):
            rp.preparation_commands(project, rp.CURRENT, Path("/fixture/godot"))

    def test_preparation_rechecks_tracked_source_after_each_stage(self):
        project = self.root / "project"; project.mkdir()
        output = self.root / "proof"; output.mkdir()
        args = type("Args", (), {"import_timeout": 30})()
        engine = Path("/fixture/godot")
        expected = {"project.godot": {"fixture": "old"}}
        with mock.patch.object(rp, "preparation_commands", return_value=[("initial-import", ["fixture"])]), \
             mock.patch.object(rp, "tracked_snapshot", side_effect=[expected, {"changed": True}]), \
             mock.patch.object(rp, "logged_run", return_value=""):
            with self.assertRaises(rp.Refusal):
                rp.prepare_project(project, {}, expected, rp.BASELINE, "A", output, {}, args, engine)

    def test_bake_manifest_requires_every_actual_resource_and_generator(self):
        project = self.root / "project"; directory = project / "assets/rural/baked"
        directory.mkdir(parents=True)
        (project / "game").mkdir()
        generators = {}
        for name in ("settlement.gd", "model.gd", "rural_layout.gd"):
            path = project / "game" / name; path.write_bytes(b"fixture generator " + name.encode())
            generators["game/" + name] = rp.sha256(path)
        rows = []
        for index in range(48):
            path = directory / ("fixture_%02d.res" % index); path.write_bytes(b"fixture mesh")
            rows.append({"file": path.relative_to(project).as_posix(), "bytes": path.stat().st_size, "sha256": rp.sha256(path)})
        rp.write_json(directory / "manifest.json", {"files": rows, "generators": generators})
        self.assertEqual(len(rp.baked_inventory(project)), 48)
        (directory / "fixture_17.res").write_bytes(b"changed")
        with self.assertRaises(rp.Refusal):
            rp.baked_inventory(project)


if __name__ == "__main__":
    unittest.main()
