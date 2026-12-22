"""Synthetic artifact/security tests only; no Godot, display or FPS evidence."""
from __future__ import annotations

import copy
import contextlib
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import unittest
from unittest import mock

from PIL import Image, ImageDraw

MODULE_PATH = Path(__file__).resolve().parents[1] / "tools/render_budget_probe.py"
SPEC = importlib.util.spec_from_file_location("render_budget_probe_under_test", MODULE_PATH)
P = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(P)


def text(value):
    data = value.encode() + b"\0"
    return struct.pack("<I", len(data)) + data


def resource(dependencies=()):
    data = b"RSRC" + struct.pack("<5I", 0, 0, 4, 6, 6) + text("PackedScene")
    data += struct.pack("<QIQ", 0, 2, 17) + bytes(44) + struct.pack("<II", 0, len(dependencies))
    for name, uid in dependencies:
        data += text("Texture2D") + text(name) + struct.pack("<Q", uid)
    return data + struct.pack("<I", 0)


def fixture_report():
    required = ["actual Mobile Vulkan required", "actual output Window and readback are2340x1080",
                "actual main volume handler preserves settled resolution", "actual main explicit quality handler restores valid ceiling",
                "actual surface signal restores720p ceiling", "actual surface signal clamps prior adaptive fraction",
                "audio retires before scene teardown", "all eight ABBA blocks and originals completed", "declared source unchanged",
                "real content finishes before each frozen view", "real content finishes before each frozen view"]
    source = {"game/main.gd": "1" * 64, "qa/render_budget_capture.gd": "2" * 64}
    report = {"schema": "orom-render-budget-image-cost-v1", "passed": True,
              "checks": [{"test": name, "passed": True} for name in required], "blocks": [], "photos": [],
              "source_before": source, "source_after": source, "renderer": "mobile", "driver": "vulkan", "display": "X11",
              "adapter": "llvmpipe (LLVM19.1.7,256bits)", "window": [2340, 1080], "screen": [2340, 1080],
              "elapsed_wall_seconds": 100., "engine": {"major": 4, "minor": 6, "patch": 3, "status": "stable", "build": "official", "hash": P.BUILD},
              "loading": [{"wall_ms": 1600, "stream": {"backdrop_ready": True, "worker_active": False, "finalizing": False,
                            "queued_cells": 0, "queued_unloads": 0}, "content": {"decor_pending": False, "sites_building": []}} for _ in range(2)]}
    report["output_observations"] = [
        {"label": label, "window": size, "readback": size, "reported_texture": reported,
         "logical_ui": logical, "stretch": stretch, "mode": 1, "aspect": 4}
        for label, size, reported, logical, stretch in [
            ("initial", [2340, 1080], [3510, 1620], [1560, 720], [1.5, 1.5]),
            ("resized-small", [1280, 720], [1280, 720], [1280, 720], [1, 1]),
            ("restored", [2340, 1080], [3510, 1620], [1560, 720], [1.5, 1.5])]]
    images = {}
    for index, label in enumerate(P.LABELS):
        scale = P.scale_for(index)
        image = Image.new("RGB", P.SIZE, (30 + index, 70, 110))
        ImageDraw.Draw(image).rectangle((100, 100, 1300, 900), fill=(130, 160, 180))
        pixels = P.digest(image.tobytes()); stream = io.BytesIO(); image.save(stream, format="PNG")
        name = "render-budget-" + label + ".png"; images[name] = stream.getvalue()
        report["photos"].append({"path": "res://build/" + name, "sha256": P.digest(images[name]), "size": list(P.SIZE),
                                 "image_format": 4, "image_channels": 3, "scale": scale, "counters": {"scale": scale},
                                 "observations": [{"draw": n + 1, "pixel_sha256": pixels, "same": n > 0,
                                                   "stable": n, "wall_ms": 20 * (n + 1)} for n in range(24)]})
        start, frame = 1_000_000 + index * 7_000_000, 1000 + index * 110
        rows = [{"at_usec": start + (n + 1) * 100000, "interval_ms": 100., "frame": frame + n + 1,
                 "frame_delta": 1, "draw_calls": 200., "primitives": 400000., "texture_bytes": 1000000.,
                 "video_bytes": 2000000., "static_bytes": 3000000., "render_cpu_ms": 20., "render_gpu_ms": 80.,
                 "scale": scale} for n in range(60)]
        report["blocks"].append({"label": label, "automatic": index % 4 in (1, 2), "warm_draws": 24,
                                 "first_frame": frame, "started_usec": start, "ended_usec": rows[-1]["at_usec"], "raw": rows,
                                 "optical_unchanged": True, "optical": {"camera": "same staged camera per scenario",
                                  "clock": 510 if index < 4 else 879, "viewport": "(2340, 1080)", "fov": 65, "far": 850},
                                 "budget": {"ceiling": scale, "floor": .6, "quality": 1, "bounded": index % 4 in (1, 2), "framebuffer": list(P.SIZE)},
                                 "sampled_state": {"time_scale": 0, "main_process_mode": 4, "main_processing": False,
                                                   "physics_ticks_per_second": 60, "frame_cap": 30, "inspection": True}})
    return report, images


class ImportDictionaries(unittest.TestCase):
    def test_real_rock_generator_parameters_preserve_binding_fields(self):
        # Reproduces the legal generator_parameters field in the actual rock
        # texture sidecar that the first prepared-only invocation rejected.
        data = b'[remap]\nmetadata={\n"imported_formats": ["s3tc_bptc", "etc2_astc"],\n"vram_texture": true\n}\ngenerator_parameters={\n"md5": "47b78c0cd2a335a7fe868c927adb56fe"\n}\n[deps]\nsource_file="res://assets/visual/rock/rock_rock_07_arm_1k.jpg"\n[params]\ncompress/mode=2\n'
        config = P.import_config(data)
        self.assertEqual(config['deps']['source_file'], '"res://assets/visual/rock/rock_rock_07_arm_1k.jpg"')
        self.assertEqual(config['params']['compress/mode'], '2')

    def test_nested_scene_values_and_quoted_braces(self):
        config = P.import_config(b'[params]\n_subresources={\n"nodes": {\n"one": {"value": "}\\\"[", "array": [{"two": 1}]}\n}\n}\nscale=1.0\n')
        self.assertEqual(config['params']['scale'], '1.0')

    def test_duplicate_dictionary_key_still_rejected(self):
        with self.assertRaises(P.Refusal):
            P.import_config(b'[remap]\nmetadata={\n}\nmetadata={\n}\n')

    def test_unterminated_dictionary_is_rejected(self):
        with self.assertRaises(P.Refusal):
            P.import_config(b'[remap]\nmetadata={\n"nested": {\n}\n[deps]\nsource_file="res://other"\n')

    def test_mismatched_dictionary_delimiter_is_rejected(self):
        with self.assertRaises(P.Refusal):
            P.import_config(b'[remap]\nmetadata={\n"array": [1}\n}\n')

    def test_trailing_binding_cannot_hide_behind_dictionary(self):
        with self.assertRaises(P.Refusal):
            P.import_config(b'[remap]\nmetadata={\n} path="res://other"\n')

    def test_unknown_multiline_dictionary_is_not_silently_ignored(self):
        with self.assertRaises(P.Refusal):
            P.import_config(b'[remap]\nunreviewed={\n"path": "res://other"\n}\n')


class KernelMemoryEvidence(unittest.TestCase):
    def test_missing_peak_is_unknown_not_zero_and_actual_zero_is_preserved(self):
        self.assertIsNone(P.sampled_peak([{"native": {}}], "VmRSS"))
        self.assertEqual(P.sampled_peak([{"native": {}}, {"native": {"VmRSS": 0}}], "VmRSS"), 0)
        self.assertEqual(P.sampled_peak([{"native": {"VmHWM": 12}}, {"native": {"VmHWM": 8}}], "VmHWM"), 12)

    def test_failed_child_release_still_releases_display_and_authority(self):
        with tempfile.TemporaryDirectory() as directory:
            authority = Path(directory) / "authority"; authority.write_text("synthetic-cookie")
            child, display = object(), object()
            with mock.patch.object(P, "stop", side_effect=[OSError("synthetic failure"), {"reaped": True}]) as stop:
                result = P.release_owned(child, display, authority)
            self.assertEqual(stop.call_args_list, [mock.call(child), mock.call(display)])
            self.assertFalse(result["child_cleanup"]["reaped"])
            self.assertTrue(result["display_cleanup"]["reaped"])
            self.assertTrue(result["authority_removed"])
            self.assertFalse(authority.exists())

    def test_failed_display_release_still_removes_authority(self):
        with tempfile.TemporaryDirectory() as directory:
            authority = Path(directory) / "authority"; authority.write_text("synthetic-cookie")
            with mock.patch.object(P, "stop", side_effect=[{"reaped": True}, subprocess.TimeoutExpired("synthetic", 2)]):
                result = P.release_owned(object(), object(), authority)
            self.assertTrue(result["child_cleanup"]["reaped"])
            self.assertFalse(result["display_cleanup"]["reaped"])
            self.assertTrue(result["authority_removed"])

    def test_authority_unlink_failure_is_explicit(self):
        with mock.patch.object(P, "stop", return_value={"reaped": True}), mock.patch.object(Path, "unlink", side_effect=OSError("synthetic readonly")):
            result = P.release_owned(None, None, Path("unopened-synthetic-authority"))
        self.assertFalse(result["authority_removed"])
        self.assertIn("synthetic readonly", result["authority_cleanup_error"])

    def test_declared_counters_and_units_only(self):
        raw = "Name:\tprivate-name\nVmRSS:\t1234 kB\nVmHWM: 1800 kB\nThreads:\t9\nUid: 1000\n"
        self.assertEqual(P.memory_fields(raw, {"VmRSS": "kib", "VmHWM": "kib", "Threads": "count"}),
                         {"VmRSS": 1234, "VmHWM": 1800, "Threads": 9})

    def test_malformed_or_wrong_unit_counters_are_not_accepted(self):
        for value in ("-1 kB", "1.5 kB", "NaN kB", "1024 MB", "1024", "1 kB extra"):
            with self.subTest(value=value), self.assertRaises(P.Refusal):
                P.memory_fields("VmRSS: " + value, {"VmRSS": "kib"})

    def test_duplicate_counter_is_not_silently_overwritten(self):
        with self.assertRaises(P.Refusal):
            P.memory_fields("VmRSS: 1 kB\nVmRSS: 2 kB", {"VmRSS": "kib"})

    def test_sample_uses_owned_pid_and_selected_guest_fields(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); (root / "123").mkdir()
            (root / "meminfo").write_text("MemTotal: 10000 kB\nMemAvailable: 4000 kB\nShmem: 5000 kB\nCached: 6000 kB\n")
            (root / "123/status").write_text("Name: private-name\nVmRSS: 900 kB\nVmHWM: 1000 kB\nThreads: 2\n")
            row = P.memory_sample(123, 1.25, root)
            self.assertEqual(row["native"], {"VmRSS": 900, "VmHWM": 1000, "Threads": 2})
            self.assertEqual(row["guest"], {"MemTotal": 10000, "MemAvailable": 4000, "Shmem": 5000})
            self.assertEqual(row["errors"], [])
            self.assertNotIn("private-name", json.dumps(row))

    def test_no_pid_before_launch_is_explicit(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); (root / "meminfo").write_text("MemAvailable: 2000 kB\n")
            row = P.memory_sample(None, 0, root)
            self.assertIsNone(row["native_pid"])
            self.assertEqual(row["native"], {})
            self.assertEqual(row["errors"], [])

    def test_reaped_pid_is_missing_evidence_not_zero_memory_claim(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); (root / "meminfo").write_text("MemAvailable: 2000 kB\n")
            row = P.memory_sample(987, 3, root)
            self.assertEqual(row["native"], {})
            self.assertEqual(row["errors"][0]["scope"], "native")

    def test_bad_kernel_counter_is_diagnosed_without_inventing_a_value(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory); (root / "meminfo").write_text("MemAvailable: -1 kB\n")
            row = P.memory_sample(None, 0, root)
            self.assertEqual(row["guest"], {})
            self.assertEqual(row["errors"][0]["scope"], "guest")


class Artifacts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.original, cls.images = fixture_report()

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.directory = Path(self.temporary.name)
        for name, data in self.images.items():
            (self.directory / name).write_bytes(data)
        self.report = copy.deepcopy(self.original)

    def verify(self):
        return P.validate_report(self.report, self.directory, self.original["source_before"])

    def rejected(self, change):
        change(self.report)
        with self.assertRaises((P.Refusal, KeyError)):
            self.verify()

    def test_complete_synthetic_abba_is_parsed_not_claimed_native(self):
        result = self.verify()
        self.assertEqual(len(result["blocks"]), 8)
        self.assertEqual(len(result["images"]), 8)
        self.assertEqual(result["visual_review"], "pending")
        self.assertEqual(result["blocks"][0]["observed_fps"], 10.)
        self.assertEqual(result["blocks"][0]["nominal_3d_pixels"], [1989, 918])
        self.assertEqual(result["blocks"][1]["nominal_3d_pixels"], [1560, 720])

    def test_missing_block(self):
        self.rejected(lambda r: r["blocks"].pop())

    def test_reported_proxy_size_cannot_substitute_for_actual_image(self):
        self.rejected(lambda r: r["output_observations"][0].update(readback=[3510, 1620]))

    def test_missing_resize_readback(self):
        self.rejected(lambda r: r["output_observations"].pop(1))

    def test_actual_restored_image_cannot_retain_old_window(self):
        self.rejected(lambda r: r["output_observations"][2].update(readback=[1280, 720]))

    def test_rewritten_stretch_does_not_hide_proxy_mismatch(self):
        self.rejected(lambda r: r["output_observations"][0].update(stretch=[1, 1]))

    def test_viewport_output_mode_cannot_replace_native_canvas_ui(self):
        self.rejected(lambda r: r["output_observations"][0].update(mode=2))

    def test_missing_original_photo(self):
        self.rejected(lambda r: r["photos"].pop())

    def test_interrupted_status(self):
        self.rejected(lambda r: r.update(passed=False))

    def test_missing_declared_source(self):
        self.rejected(lambda r: r["source_before"].pop("game/main.gd"))

    def test_mutated_post_source(self):
        self.report["source_after"] = dict(self.report["source_after"], **{"game/main.gd": "3" * 64})
        with self.assertRaises(P.Refusal): self.verify()

    def test_wrong_actual_screen_even_when_window_correct(self):
        self.rejected(lambda r: r.update(screen=[1280, 720]))

    def test_headless_and_wrong_driver(self):
        for key, value in (("display", "headless"), ("driver", "opengl3"), ("renderer", "gl_compatibility")):
            with self.subTest(key=key):
                self.report = copy.deepcopy(self.original)
                self.rejected(lambda r: r.update({key: value}))

    def test_wrong_engine_hash(self):
        self.rejected(lambda r: r["engine"].update(hash="a" * 40))

    def test_native_wall_limit(self):
        self.rejected(lambda r: r.update(elapsed_wall_seconds=600.01))

    def test_missing_resize_check(self):
        self.rejected(lambda r: r["checks"].__delitem__(4))

    def test_duplicate_success_check_cannot_fill_missing_check(self):
        self.rejected(lambda r: r["checks"].append(copy.deepcopy(r["checks"][0])))

    def test_failed_native_check(self):
        self.rejected(lambda r: r["checks"][0].update(passed=False))

    def test_streaming_not_finished(self):
        self.rejected(lambda r: r["loading"][1]["stream"].update(worker_active=True))

    def test_readiness_deadline_not_extended(self):
        self.rejected(lambda r: r["loading"][0].update(wall_ms=90001))

    def test_wrong_abba_order(self):
        self.rejected(lambda r: r["blocks"].__setitem__(1, copy.deepcopy(r["blocks"][3])))

    def test_changed_camera(self):
        self.rejected(lambda r: r["blocks"][2]["optical"].update(camera="new angle"))

    def test_changed_fog_clock(self):
        self.rejected(lambda r: r["blocks"][4]["optical"].update(clock=878))

    def test_unfrozen_simulation(self):
        self.rejected(lambda r: r["blocks"][0]["sampled_state"].update(time_scale=1))

    def test_wrong_physics_target(self):
        self.rejected(lambda r: r["blocks"][0]["sampled_state"].update(physics_ticks_per_second=30))

    def test_wrong_frame_cap(self):
        self.rejected(lambda r: r["blocks"][0]["sampled_state"].update(frame_cap=60))

    def test_missing_warmup(self):
        self.rejected(lambda r: r["blocks"][0].update(warm_draws=23))

    def test_wrong_budget(self):
        self.rejected(lambda r: r["blocks"][1]["budget"].update(ceiling=.85))

    def test_missing_timing_row(self):
        self.rejected(lambda r: r["blocks"][0]["raw"].pop())

    def test_interval_not_actual_wall_timestamp(self):
        self.rejected(lambda r: r["blocks"][0]["raw"][1].update(interval_ms=50))

    def test_skipped_draw_counter(self):
        self.rejected(lambda r: r["blocks"][0]["raw"][1].update(frame_delta=2))

    def test_repeated_frame_counter(self):
        self.rejected(lambda r: r["blocks"][0]["raw"][1].update(frame=r["blocks"][0]["raw"][0]["frame"]))

    def test_nonfinite_monitor(self):
        self.rejected(lambda r: r["blocks"][0]["raw"][1].update(render_gpu_ms=float("nan")))

    def test_empty_renderer_counters(self):
        self.rejected(lambda r: r["blocks"][0]["raw"][1].update(primitives=0))

    def test_hidden_per_frame_scale_adaptation(self):
        self.rejected(lambda r: r["blocks"][1]["raw"][1].update(scale=.62))

    def test_wrong_measured_endpoint(self):
        self.rejected(lambda r: r["blocks"][0].update(ended_usec=9))

    def test_overlapping_blocks(self):
        self.rejected(lambda r: r["blocks"][1].update(started_usec=r["blocks"][0]["ended_usec"]))

    def test_missing_png(self):
        (self.directory / next(iter(self.images))).unlink()
        with self.assertRaises(P.Refusal): self.verify()

    def test_changed_png_bytes(self):
        with (self.directory / next(iter(self.images))).open("ab") as out: out.write(b"altered")
        with self.assertRaises(P.Refusal): self.verify()

    def test_png_symlink_refused(self):
        name = next(iter(self.images)); p = self.directory / name
        p.rename(self.directory / "other.png"); p.symlink_to(self.directory / "other.png")
        with self.assertRaises(P.Refusal): self.verify()

    def test_wrong_png_size_even_with_updated_sha(self):
        name = next(iter(self.images)); p = self.directory / name
        Image.new("RGB", (1280, 720)).save(p)
        self.report["photos"][0]["sha256"] = P.sha(p)
        with self.assertRaises(P.Refusal): self.verify()

    def test_wrong_png_channels_even_with_updated_sha(self):
        p = self.directory / next(iter(self.images))
        with Image.open(p) as image: rgba = image.convert("RGBA")
        rgba.save(p); self.report["photos"][0]["sha256"] = P.sha(p)
        with self.assertRaises(P.Refusal): self.verify()

    def test_no_inferred_image_format(self):
        self.rejected(lambda r: r["photos"][0].pop("image_format"))

    def test_blank_original_rejected(self):
        p = self.directory / next(iter(self.images)); image = Image.new("RGB", P.SIZE)
        image.save(p); self.report["photos"][0]["sha256"] = P.sha(p)
        with self.assertRaises(P.Refusal): self.verify()

    def test_wrong_image_member_path(self):
        self.rejected(lambda r: r["photos"][0].update(path="res://build/../private.png"))

    def test_pixel_hash_must_bind_actual_saved_png(self):
        self.rejected(lambda r: [row.update(pixel_sha256="f" * 64) for row in r["photos"][0]["observations"]])

    def test_insufficient_actual_settling_frames(self):
        self.rejected(lambda r: r["photos"][0].update(observations=r["photos"][0]["observations"][:23]))

    def test_forged_stability_tail(self):
        self.rejected(lambda r: r["photos"][0]["observations"][-1].update(stable=100))

    def test_short_stability_tail(self):
        rows = self.report["photos"][0]["observations"]
        for i, row in enumerate(rows):
            row.update(pixel_sha256=hashlib.sha256(str(i).encode()).hexdigest(), same=False, stable=0)
        with self.assertRaises(P.Refusal): self.verify()

    def test_photo_wall_bound(self):
        self.rejected(lambda r: r["photos"][0]["observations"][-1].update(wall_ms=90001))

    def test_render_counter_format_can_be_integral_json_float(self):
        self.report["blocks"][0]["raw"][0]["frame"] = float(self.report["blocks"][0]["raw"][0]["frame"])
        self.verify()

    def test_post_native_integrity_failure_revokes_pass(self):
        project = self.directory / "project"; (project / "qa").mkdir(parents=True)
        (project / P.QA).write_text('const SOURCES=["game/main.gd","qa/render_budget_capture.gd"]\n')
        source = {"commit": "a" * 40, "tree": "b" * 40,
                  "files": {name: {"sha256": value} for name, value in self.original["source_before"].items()}}
        output = self.directory / "controller-output"
        def simulated_child(_args, where, _backend, _deadline):
            native = where / "native"; native.mkdir()
            for name, data in self.images.items(): (native / name).write_bytes(data)
            (native / P.REPORT).write_text(json.dumps(self.original))
            (where / "engine.log").write_text("Vulkan - Mobile - llvmpipe\nOROM_RENDER_BUDGET_RENDER_OK\n")
            return {"returncode": 0, "wall_seconds": 101.}
        with mock.patch.object(P, "source_snapshot", side_effect=[source, P.Refusal("source mutated after native success")]), \
             mock.patch.object(P, "prepared_snapshot", return_value={"synthetic": True}), \
             mock.patch.object(P, "backend_snapshot", return_value={"synthetic": True}), \
             mock.patch.object(P, "run_native", side_effect=simulated_child), contextlib.redirect_stdout(io.StringIO()):
            result = P.main(["--project", str(project), "--godot", "/synthetic/no-engine", "--icd", "/synthetic/no-icd",
                             "--prepared-receipt", "/synthetic/receipt", "--prepared-sha256", "0" * 64,
                             "--source-commit", "a" * 40, "--source-tree", "b" * 40, "--output", str(output), "--run"])
        self.assertEqual(result, 1)
        proof = json.loads((output / "proof.json").read_text())
        self.assertFalse(proof["passed"])
        self.assertIn("mutated", proof["integrity_failure"])
        self.assertEqual(len(proof["result"]["images"]), 8)

    def test_late_png_mutation_revokes_previously_validated_result(self):
        project = self.directory / "project"; (project / "qa").mkdir(parents=True)
        (project / P.QA).write_text('const SOURCES=["game/main.gd","qa/render_budget_capture.gd"]\n')
        source = {"commit": "a" * 40, "tree": "b" * 40,
                  "files": {name: {"sha256": value} for name, value in self.original["source_before"].items()}}
        output = self.directory / "controller-output"
        def simulated_child(_args, where, _backend, _deadline):
            native = where / "native"; native.mkdir()
            for name, data in self.images.items(): (native / name).write_bytes(data)
            (native / P.REPORT).write_text(json.dumps(self.original))
            (where / "engine.log").write_text("Vulkan - Mobile - llvmpipe\nOROM_RENDER_BUDGET_RENDER_OK\n")
            return {"returncode": 0, "wall_seconds": 101., "native_started": True}
        def source_observation(*_args):
            if (output / "native").exists():
                with (output / "native" / next(iter(self.images))).open("ab") as stream: stream.write(b"late mutation")
            return source
        with mock.patch.object(P, "source_snapshot", side_effect=source_observation), \
             mock.patch.object(P, "prepared_snapshot", return_value={"synthetic": True}), \
             mock.patch.object(P, "backend_snapshot", return_value={"synthetic": True}), \
             mock.patch.object(P, "run_native", side_effect=simulated_child), contextlib.redirect_stdout(io.StringIO()):
            result = P.main(["--project", str(project), "--godot", "/synthetic/no-engine", "--icd", "/synthetic/no-icd",
                             "--prepared-receipt", "/synthetic/receipt", "--prepared-sha256", "0" * 64,
                             "--source-commit", "a" * 40, "--source-tree", "b" * 40, "--output", str(output), "--run"])
        proof = json.loads((output / "proof.json").read_text())
        self.assertEqual(result, 1)
        self.assertFalse(proof["passed"])
        self.assertIn("PNG changed", proof["integrity_failure"])


class SourceAndInputs(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(); self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)

    def repo(self, directory):
        directory.mkdir()
        subprocess.run(["git", "init", "-q", str(directory)], check=True)
        for key, value in (("user.name", "Synthetic fixture"), ("user.email", "fixture@example.invalid")):
            subprocess.run(["git", "config", key, value], cwd=directory, check=True)

    def commit(self, directory):
        subprocess.run(["git", "add", "."], cwd=directory, check=True)
        subprocess.run(["git", "commit", "-qm", "Synthetic fixture, not engine evidence"], cwd=directory, check=True)
        return P.git(directory, "rev-parse", "HEAD").decode().strip(), P.git(directory, "rev-parse", "HEAD^{tree}").decode().strip()

    def prepared(self, dependencies=()):
        donor, view = self.root / "donor", self.root / "view"
        self.repo(donor); view.mkdir()
        raw = "assets/model.glb"; payload = ".godot/imported/model.glb-" + "a" * 32 + ".scn"
        md5 = payload[:-4] + ".md5"
        values = {raw: b"glTF synthetic input; never imported", payload: resource(dependencies),
                  ".godot/uid_cache.bin": struct.pack("<I", 0)}
        values[md5] = ('source_md5="' + hashlib.md5(values[raw]).hexdigest() + '"\ndest_md5="' + hashlib.md5(values[payload]).hexdigest() + '"\n').encode()
        values[raw + ".import"] = ('[remap]\nimporter="scene"\ntype="PackedScene"\npath="res://' + payload +
                                   '"\n[deps]\nsource_file="res://' + raw + '"\ndest_files=["res://' + payload + '"]\n[params]\n').encode()
        for name, data in values.items():
            for root in (donor, view):
                p = root / name; p.parent.mkdir(parents=True, exist_ok=True); p.write_bytes(data)
        commit, _ = self.commit(donor)
        receipt = {"source": str(donor), "destination": str(view), "source_commit": commit, "destination_commit": commit,
                   "entries": [{"path": name, "mode": "preserved_identical", **P.record(data)} for name, data in values.items()]}
        receipt_path = self.root / "prepared.json"; receipt_path.write_text(json.dumps(receipt))
        return donor, view, receipt, receipt_path, {"commit": commit, "files": {}}

    def inspect(self, item):
        _, view, _, receipt, source = item
        return P.prepared_snapshot(view, receipt, P.sha(receipt), source)

    def test_valid_prepared_binding_and_empty_dependencies(self):
        result = self.inspect(self.prepared())
        self.assertEqual(len(result["binary_headers_and_dependencies"]), 1)

    def test_prepared_receipt_hash_is_not_self_authorizing(self):
        _, view, _, receipt, source = self.prepared()
        with self.assertRaises(P.Refusal): P.prepared_snapshot(view, receipt, "0" * 64, source)

    def test_missing_input_inventory_row(self):
        item = self.prepared(); item[2]["entries"].pop(); item[3].write_text(json.dumps(item[2]))
        with self.assertRaises(P.Refusal): self.inspect(item)

    def test_duplicate_input_inventory_row(self):
        item = self.prepared(); item[2]["entries"].append(item[2]["entries"][0]); item[3].write_text(json.dumps(item[2]))
        with self.assertRaises(P.Refusal): self.inspect(item)

    def test_wrong_destination_commit(self):
        item = self.prepared(); item[2]["destination_commit"] = "0" * 40; item[3].write_text(json.dumps(item[2]))
        with self.assertRaises(P.Refusal): self.inspect(item)

    def test_donor_mutation_is_detected(self):
        item = self.prepared(); (item[0] / "assets/model.glb").write_bytes(b"changed donor")
        with self.assertRaises(P.Refusal): self.inspect(item)

    def test_consumer_mutation_is_detected(self):
        item = self.prepared(); (item[1] / "assets/model.glb").write_bytes(b"changed consumer")
        with self.assertRaises(P.Refusal): self.inspect(item)

    def test_rehashed_stale_raw_import_is_refused(self):
        item = self.prepared(); name = "assets/model.glb"; data = b"changed raw, old compiled resource"
        for root in item[:2]: (root / name).write_bytes(data)
        for row in item[2]["entries"]:
            if row["path"] == name: row.update(P.record(data))
        item[3].write_text(json.dumps(item[2]))
        with self.assertRaisesRegex(P.Refusal, "MD5"): self.inspect(item)

    def test_native_external_dependency_must_be_in_inventory(self):
        item = self.prepared([("res://assets/missing.png", 0xffffffffffffffff)])
        with self.assertRaisesRegex(P.Refusal, "Unbound imported dependency"): self.inspect(item)

    def test_native_uid_must_match_real_cache(self):
        item = self.prepared([("res://assets/model.glb", 1234)])
        with self.assertRaisesRegex(P.Refusal, "UID"): self.inspect(item)

    def test_wrong_binary_version_rejected(self):
        data = bytearray(resource()); struct.pack_into("<I", data, 16, 5)
        with self.assertRaises(P.Refusal): P.binary_info(bytes(data))

    def test_truncated_native_dependency_table(self):
        with self.assertRaises(P.Refusal): P.binary_info(resource([("res://assets/a.png", 123)])[:-6])

    def test_truncated_compressed_native_resource(self):
        with self.assertRaises(P.Refusal): P.binary_info(b"RSCC" + struct.pack("<III", 2, 65536, 100))

    def test_real_zstd_codec_preserves_complete_external_table(self):
        native = resource([("res://assets/example.png", 321)])[4:]
        library = P.ctypes.util.find_library("zstd")
        self.assertIsNotNone(library, "The production decoder requires the real platform libzstd")
        zstd = P.ctypes.CDLL(library)
        zstd.ZSTD_compressBound.argtypes = [P.ctypes.c_size_t]
        zstd.ZSTD_compressBound.restype = P.ctypes.c_size_t
        zstd.ZSTD_compress.argtypes = [P.ctypes.c_void_p, P.ctypes.c_size_t, P.ctypes.c_void_p, P.ctypes.c_size_t, P.ctypes.c_int]
        zstd.ZSTD_compress.restype = P.ctypes.c_size_t
        capacity = zstd.ZSTD_compressBound(len(native)); buffer = P.ctypes.create_string_buffer(capacity)
        source = P.ctypes.create_string_buffer(native)
        count = zstd.ZSTD_compress(buffer, capacity, source, len(native), 1)
        compressed = b"RSCC" + struct.pack("<IIII", 2, 65536, len(native), count) + buffer.raw[:count] + b"RSCC"
        parsed = P.binary_info(compressed)
        self.assertEqual(parsed["dependencies"], [{"path": "res://assets/example.png", "type": "Texture2D", "uid": 321}])
        with self.assertRaises(P.Refusal): P.binary_info(compressed + b"unexpected trailer")

    def test_multi_format_texture_md5_uses_declared_destination_order(self):
        item = self.prepared(); donor, view, receipt, receipt_path, _ = item
        raw = "assets/color.png"; prefix = ".godot/imported/color.png-" + "b" * 32
        s3tc, etc2 = prefix + ".s3tc.ctex", prefix + ".etc2.ctex"
        texture = b"GST2" + struct.pack("<III", 1, 32, 16) + bytes(48)
        values = {raw: b"synthetic raw pixels", s3tc: texture + b"first", etc2: texture + b"second"}
        values[prefix + ".md5"] = ('source_md5="' + hashlib.md5(values[raw]).hexdigest() + '"\ndest_md5="' +
                                    hashlib.md5(values[s3tc] + values[etc2]).hexdigest() + '"\n').encode()
        values[raw + ".import"] = ('[remap]\nimporter="texture"\ntype="CompressedTexture2D"\npath.s3tc="res://' + s3tc +
                                    '"\npath.etc2="res://' + etc2 + '"\nmetadata={\n"vram_texture": true\n}\n[deps]\nsource_file="res://' + raw +
                                    '"\ndest_files=["res://' + s3tc + '", "res://' + etc2 + '"]\n[params]\ncompress/mode=2\n').encode()
        for name, data in values.items():
            for root in (donor, view): (root / name).write_bytes(data)
            receipt["entries"].append({"path": name, "mode": "preserved_identical", **P.record(data)})
        receipt_path.write_text(json.dumps(receipt))
        result = self.inspect(item)
        self.assertEqual(result["import_bindings"][raw + ".import"]["destinations"], [s3tc, etc2])
        # Changing the order while retaining the original MD5 is not equivalent.
        sidecar = values[raw + ".import"].replace(('dest_files=["res://' + s3tc + '", "res://' + etc2 + '"]').encode(),
                                                       ('dest_files=["res://' + etc2 + '", "res://' + s3tc + '"]').encode())
        for root in (donor, view): (root / (raw + ".import")).write_bytes(sidecar)
        for row in receipt["entries"]:
            if row["path"] == raw + ".import": row.update(P.record(sidecar))
        receipt_path.write_text(json.dumps(receipt))
        with self.assertRaisesRegex(P.Refusal, "MD5"): self.inspect(item)

    def test_corrupt_gst2_header(self):
        with self.assertRaises(P.Refusal): P.binary_info(b"GST2" + bytes(60))

    def test_escaping_dependency_path(self):
        with self.assertRaises(P.Refusal): P.res_path("res://assets/../../private")

    def test_uid_cache_collision(self):
        a, b = b"res://a", b"res://b"
        data = struct.pack("<I", 2) + struct.pack("<QI", 1, len(a)) + a + struct.pack("<QI", 1, len(b)) + b
        with self.assertRaises(P.Refusal): P.uid_map(data)

    def test_tracked_git_bytes_and_unknown_runtime_rejected(self):
        root = self.root / "git-source"; self.repo(root)
        for name, data in {"game/main.gd": b"extends Node\n", P.QA: b"extends SceneTree\n",
                           "tools/render_budget_probe.py": MODULE_PATH.read_bytes()}.items():
            p = root / name; p.parent.mkdir(parents=True, exist_ok=True); p.write_bytes(data)
        commit, tree = self.commit(root)
        P.source_snapshot(root, commit, tree, base=commit)
        (root / "game/main.gd").write_text("extends Node3D\n")
        with self.assertRaises(P.Refusal): P.source_snapshot(root, commit, tree, base=commit)
        (root / "game/main.gd").write_text("extends Node\n")
        (root / "game/extra.gd").write_text("extends Node\n")
        with self.assertRaises(P.Refusal): P.source_snapshot(root, commit, tree, base=commit)


class LogsAndSchema(unittest.TestCase):
    def test_clean_marker_with_actual_banner(self):
        P.validate_log("Vulkan - Mobile - llvmpipe\nOROM_RENDER_BUDGET_RENDER_OK\n")

    def test_marker_alone_not_a_pass(self):
        with self.assertRaises(P.Refusal): P.validate_log("OROM_RENDER_BUDGET_RENDER_OK\n")

    def test_native_errors_after_success_are_refused(self):
        for error in ("ERROR: bad shader", "SCRIPT ERROR: invalid call", "ObjectDB instances leaked at exit", "6 resources still in use at exit", "FAIL photo"):
            with self.subTest(error=error), self.assertRaises(P.Refusal):
                P.validate_log("Vulkan - Mobile - llvmpipe\nOROM_RENDER_BUDGET_RENDER_OK\n" + error)

    def test_missing_success_marker(self):
        with self.assertRaises(P.Refusal): P.validate_log("Vulkan - Mobile - llvmpipe\n")

    def test_duplicate_json_and_nonfinite_rejected(self):
        for data in ('{"passed":true,"passed":false}', '{"time":NaN}', '{"time":Infinity}'):
            with self.assertRaises(P.Refusal): P.json_data(data)

    def test_declared_inventory_literal_is_required(self):
        self.assertEqual(P.declared_sources('const SOURCES=["game/main.gd"]\n'), ["game/main.gd"])
        with self.assertRaises(P.Refusal): P.declared_sources('const SOURCES=load("inventory")\n')

    def test_exact_new_display_configuration(self):
        self.assertIn('Modes "2340x1080"', P.XORG_CONFIG)
        self.assertIn('Virtual 2340 1080', P.XORG_CONFIG)
        self.assertNotIn("1280x720", P.XORG_CONFIG)
        self.assertEqual((P.NATIVE_SECONDS, P.OUTER_SECONDS), (600, 660))


if __name__ == "__main__":
    unittest.main()
