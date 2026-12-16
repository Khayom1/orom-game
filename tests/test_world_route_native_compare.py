"""Negative controls based on the stored real d5629e8 native route receipt."""
import copy
import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "qa"))
import compare_world_route_native as compare


class WorldRouteReceipt(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.original = json.loads((ROOT / "docs/evidence/native-world-route/d5629e8.json").read_text())

    def test_same_real_baseline_self_check_is_zero_not_an_improvement(self):
        report = compare.pair(self.original, self.original)
        self.assertEqual(report["process_frame_loop"]["p95_ms"]["delta"], 0)
        self.assertEqual(report["engine_and_stream_peaks"]["engine_static_bytes"]["delta"], 0)

    def test_reject_editor_or_different_device_setting(self):
        for fields in ({"display": "X11"}, {"settings": {**self.original["settings"], "frame_cap": 60}}):
            with self.assertRaises(ValueError):
                compare.pair(self.original, {**self.original, **fields})

    def test_reject_wrong_route_even_if_both_contain_frame_samples(self):
        shifted = copy.deepcopy(self.original)
        shifted["movement"]["target_xz"][1] += 6
        with self.assertRaises(ValueError):
            compare.pair(self.original, shifted)

    def test_reject_raw_interval_and_memory_mismatch(self):
        falsified = copy.deepcopy(self.original)
        falsified["process_frame_loop"]["p95_ms"] -= 15
        with self.assertRaises(ValueError):
            compare.valid(falsified)
        falsified = copy.deepcopy(self.original)
        falsified["engine_and_stream_memory_peaks"]["engine_static_bytes"] -= 1024
        with self.assertRaises(ValueError):
            compare.valid(falsified)

    def test_reject_missing_native_contact_or_source_change(self):
        incomplete = copy.deepcopy(self.original)
        incomplete["movement"]["contact_hits"] = 1
        with self.assertRaises(ValueError):
            compare.valid(incomplete)
        modified = copy.deepcopy(self.original)
        modified["source_after"]["game/player.gd"] = "0" * 64
        with self.assertRaises(ValueError):
            compare.commit_sources(ROOT, "d5629e836913caed12db935b06205746406b8134", modified,
                                   ROOT / compare.FIXTURE)


if __name__ == "__main__":
    unittest.main()
