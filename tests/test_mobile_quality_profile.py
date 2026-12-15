import copy
import importlib.util
from pathlib import Path
import unittest

SPEC = importlib.util.spec_from_file_location("mobile_quality_profile", Path(__file__).parents[1] / "tools/mobile_quality_profile.py")
PROFILE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PROFILE)


def fixture():
    report = {"schema": "orom-mobile-quality-profile-v2", "complete": True, "passed": True,
              "checks": [], "renderer": "mobile", "driver": "vulkan", "display": "X11",
              "resolution": [1280, 720], "window_size": [1280, 720], "engine": {"hash": "7d41c59c4"},
              "inspection": False, "world_save_enabled": True, "soundscape_enabled": False,
              "time_scale": 1, "physics_ticks_per_second": 60, "settings": {"quality": 1, "adaptive": False},
              "preparation": {"wall_ms": 1234.5, "render_loop_disabled": True, "stable_turns": 6, "stream": {"backdrop_ready": True, "queued_cells": 0, "worker_active": False, "finalizing": False}, "world": {"decor_pending": False, "sites_building": []}},
              "max_fps": 30, "case": {"mode": "static", "place": "village"}, "blocks": []}
    for n, enabled in enumerate((False, True, True, False)):
        rows = []
        start = 1_000_000 + n * 3_000_000
        for i in range(60):
            root = {"id": "root", "active": True, "cpu_raw_ms": 4.0, "gpu_raw_ms": 25.0,
                    "cpu_ms": 4.0, "gpu_ms": 25.0,
                    "passes": {p: {"draw_calls": 10, "primitives": 2000, "objects": 8} for p in ("visible", "shadow", "canvas")}}
            off = {"active": False, "cpu_raw_ms": 0, "gpu_raw_ms": 0, "cpu_ms": None, "gpu_ms": None}
            row = {"at_usec": start + (i + 1) * 40_000, "interval_ms": 40.0, "frame": i + 1, "frame_delta": 1,
                   "render_scale": .85, "viewports": [root, dict(off), dict(off)]}
            for field in ("process_monitor_ms", "physics_monitor_ms", "render_setup_cpu_ms", "draw_calls", "primitives", "nodes", "static_memory_bytes", "video_memory_bytes", "texture_memory_bytes", "buffer_memory_bytes", "sampling_cost_us"):
                row[field] = 1
            rows.append(row)
        report["blocks"].append({"label": str(n), "raw": rows, "fog_enabled": enabled, "fog_density": .03,
                                 "camera_position": [4, 8, 114], "camera_basis": "fixed", "shadow_distance": 42,
                                 "warmup_draws": 24, "started_usec": start, "last_draw_usec": start + 2_400_000,
                                 "post_sampling_usec": start + 2_401_000,
                                 "first_frame": 0, "last_frame": 60, "observed_fps": 25})
    live = {"inspection": False, "world_save_enabled": True, "soundscape_enabled": True,
            "time_scale": 1, "physics_ticks_per_second": 60}
    before = dict(live, at_usec=900_000)
    final = dict(live, at_usec=13_000_000)
    after = dict(live, at_usec=13_010_001, soundscape_enabled=False)
    report["system_snapshots"] = {"before_sample": before, "before_teardown": final, "after_teardown": after}
    report["audio_retirement"] = {"started_usec": 13_000_001, "finished_usec": 13_010_000,
                                  "requested_native_playbacks": 3, "retired": True}
    report["checks"] = [{"test": "ordinary source16 systems active", "passed": True, "detail": before},
                        {"test": "ambient native playback retirement", "passed": True, "detail": 3}]
    return report


class MobileQualityProfileTest(unittest.TestCase):
    def validate(self, report):
        return PROFILE.validate_report(report, "static-village", 60, (1280, 720))

    def test_actual_wall_distribution(self):
        out = self.validate(fixture())
        self.assertEqual(out[0]["wall_frame_ms"]["p99"], 40)
        self.assertEqual(out[0]["observed_fps"], 25)

    def test_native_observation_cannot_extend_readiness_deadline(self):
        report = fixture()
        report["preparation"]["wall_ms"] = 90000.001
        with self.assertRaises(PROFILE.Refusal): self.validate(report)

    def test_tail_spike_is_retained(self):
        values = [16] * 99 + [250]
        self.assertEqual(PROFILE.percentile(values, .99), 16)
        self.assertEqual(PROFILE.percentile(values, 1), 250)
        self.assertGreater(PROFILE.distribution(values)["mean"], 16)

    def test_missing_frame_refused(self):
        r = fixture(); r["blocks"][0]["raw"][5]["frame_delta"] = 2
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_sorted_or_forged_raw_clock_refused(self):
        r = fixture(); r["blocks"][0]["raw"][3]["at_usec"] += 500
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_fps_from_cap_is_refused(self):
        r = fixture(); r["blocks"][0]["observed_fps"] = 30
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_gpu_unavailable_is_null_not_cpu_substitute(self):
        r = fixture()
        for b in r["blocks"]:
            for row in b["raw"]: row["viewports"][0].update(gpu_ms=None, gpu_raw_ms=0)
        self.assertIsNone(self.validate(r)[0]["renderer_timing"]["gpu_ms"])
        r["blocks"][0]["raw"][0]["viewports"][0]["gpu_ms"] = 40
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_gpu_nan_refused(self):
        r = fixture(); r["blocks"][0]["raw"][0]["viewports"][0]["gpu_raw_ms"] = float("nan")
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_inactive_phone_stale_timing_refused(self):
        r = fixture(); r["blocks"][0]["raw"][0]["viewports"][1]["cpu_ms"] = 4
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_unexpected_phone_render_refused(self):
        r = fixture(); r["blocks"][0]["raw"][0]["viewports"][1]["active"] = True
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_changed_camera_refused(self):
        r = fixture(); r["blocks"][2]["camera_position"][0] = 9
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_changed_lighting_and_fog_refused(self):
        r = fixture(); r["blocks"][1]["fog_density"] = .05
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_different_order_refused(self):
        r = fixture(); r["blocks"][3]["fog_enabled"] = True
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_adaptive_scale_refused(self):
        r = fixture(); r["blocks"][0]["raw"][4]["render_scale"] = .6
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_resolution_budget_mismatch_refused(self):
        r = fixture(); r["window_size"] = [2340, 1080]
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_inspection_is_not_shipping_mode(self):
        r = fixture(); r["inspection"] = True
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_headless_is_not_renderer_evidence(self):
        r = fixture(); r["display"] = "headless"
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_failed_readiness_stays_failure(self):
        r = fixture(); r["checks"].append({"passed": False})
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_pending_terrain_cannot_be_called_steady(self):
        r = fixture(); r["preparation"]["stream"]["queued_cells"] = 36
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_explicit_shutdown_false_is_distinct_from_live_sample(self):
        r = fixture()
        self.assertFalse(r["soundscape_enabled"])
        self.assertTrue(r["system_snapshots"]["before_sample"]["soundscape_enabled"])
        self.assertEqual(len(self.validate(r)), 4)

    def test_legacy_final_false_without_snapshots_is_not_live_audio_proof(self):
        r = fixture(); del r["system_snapshots"]; del r["audio_retirement"]
        r["checks"][0]["detail"] = None
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_audio_disabled_during_sample_refused(self):
        r = fixture(); r["system_snapshots"]["before_sample"]["soundscape_enabled"] = False
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_audio_disabled_before_teardown_refused(self):
        r = fixture(); r["system_snapshots"]["before_teardown"]["soundscape_enabled"] = False
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_post_shutdown_live_audio_claim_refused(self):
        r = fixture(); r["system_snapshots"]["after_teardown"]["soundscape_enabled"] = True
        r["soundscape_enabled"] = True
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_unretired_native_audio_refused(self):
        r = fixture(); r["audio_retirement"]["retired"] = False
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_retirement_before_sampling_finished_refused(self):
        r = fixture(); r["system_snapshots"]["before_teardown"]["at_usec"] = 1_000_000
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_after_snapshot_before_retirement_finished_refused(self):
        r = fixture(); r["system_snapshots"]["after_teardown"]["at_usec"] = 13_000_002
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_missing_original_live_system_assertion_refused(self):
        r = fixture(); r["checks"] = r["checks"][1:]
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_unbound_original_live_system_assertion_refused(self):
        r = fixture(); r["checks"][0]["detail"] = dict(r["system_snapshots"]["before_sample"], at_usec=1)
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_retirement_count_must_match_native_assertion(self):
        r = fixture(); r["audio_retirement"]["requested_native_playbacks"] = 2
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_fractional_retirement_count_refused(self):
        r = fixture(); r["audio_retirement"]["requested_native_playbacks"] = 2.5
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_disabled_persistence_cannot_be_hidden_by_final_state(self):
        r = fixture(); r["system_snapshots"]["before_sample"]["world_save_enabled"] = False
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_changed_pre_sample_simulation_cannot_be_hidden_by_final_state(self):
        r = fixture(); r["system_snapshots"]["before_sample"]["time_scale"] = 2
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_missing_sample_boundary_refused(self):
        r = fixture(); del r["blocks"][-1]["post_sampling_usec"]
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_nonfinite_lifecycle_timestamp_refused(self):
        r = fixture(); r["system_snapshots"]["before_sample"]["at_usec"] = float("nan")
        with self.assertRaises(PROFILE.Refusal): self.validate(r)

    def test_native_compilation_counts_remain_counts_not_durations(self):
        r = fixture();r["pipeline_compilation_observations"] = [
            {"at_usec":400_000,"finished_usec":400_020,"query_cost_us":20,"frame":2,
             "canvas":2,"mesh":120,"surface":80,"draw":6,"specialization":10}]
        self.assertEqual(len(self.validate(r)),4)
        self.assertEqual(r["pipeline_compilation_observations"][0]["mesh"],120)

    def test_compilation_getter_overhead_must_be_honest(self):
        r = fixture();r["pipeline_compilation_observations"] = [
            {"at_usec":400_000,"finished_usec":400_020,"query_cost_us":0,"frame":2,
             "canvas":2,"mesh":120,"surface":80,"draw":6,"specialization":10}]
        with self.assertRaises(PROFILE.Refusal):self.validate(r)

    def test_compilation_counts_cannot_be_forged_durations(self):
        r = fixture();r["pipeline_compilation_observations"] = [
            {"at_usec":400_000,"finished_usec":400_020,"query_cost_us":20,"frame":2,
             "canvas":2,"mesh":120.5,"surface":80,"draw":6,"specialization":10}]
        with self.assertRaises(PROFILE.Refusal):self.validate(r)

    def test_compilation_queries_are_outside_measured_blocks(self):
        r = fixture();r["pipeline_compilation_observations"] = [
            {"at_usec":1_000_000,"finished_usec":1_000_020,"query_cost_us":20,"frame":2,
             "canvas":2,"mesh":120,"surface":80,"draw":6,"specialization":10}]
        with self.assertRaises(PROFILE.Refusal):self.validate(r)


if __name__ == "__main__": unittest.main()
