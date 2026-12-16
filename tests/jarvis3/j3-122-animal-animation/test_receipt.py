"""Fast offline checks for the recorded native replay. No engine launch here."""
import copy
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import replay


class ReceiptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.good = json.loads((replay.EVIDENCE / "receipt.json").read_text(encoding="utf-8"))
        cls.svg = (replay.EVIDENCE / "poses.svg").read_bytes()

    def invalid(self, path, value):
        edited = copy.deepcopy(self.good)
        item = edited
        for key in path[:-1]:
            item = item[key]
        item[path[-1]] = value
        with self.assertRaises(ValueError):
            replay.validate(edited, self.svg)

    def test_receipt(self):
        replay.validate(self.good, self.svg)

    def test_producer_and_engine(self):
        for key in ("engine", "engine_sha256", "producer", "producer_parent",
                    "producer_tree", "manifest_sha256"):
            with self.subTest(key=key):
                self.invalid((key,), "0" * 64)

    def test_source(self):
        for filename in self.good["source_sha256"]:
            with self.subTest(file=filename):
                self.invalid(("source_sha256", filename), "a" * 64)

    def test_claims_and_controls(self):
        for key, value in [("main_scene_exit", False), ("positive_runs", 1),
                           ("rejected_controls", []), ("scope", "GPU verified")]:
            self.invalid((key,), value)
        self.invalid(("device_tested",), True)

    def test_bounds_and_trace(self):
        for key, value in [
            ("live_process", 1), ("ground_min_um", -11), ("wing_range_um", 0),
            ("seam_step_um", self.good["stats"]["step_max_um"] + 1),
            ("step_max_um", 24001), ("mirror_max_um", 20), ("samples", 3200),
            ("flaps", 15), ("support_min", 1), ("hoof_lift_um", [67000] * 3 + [0]),
            ("swing_peaks_us", [62500, 312500, 562500, 812500]),
            ("trace_sha256", "0" * 64), ("stance_checks", 0), ("swing_checks", False),
        ]:
            with self.subTest(metric=key):
                self.invalid(("stats", key), value)

    def test_sheet(self):
        with self.assertRaises(ValueError):
            replay.validate(self.good, self.svg + b" ")
        trimmed = b'<svg xmlns="http://www.w3.org/2000/svg"/>'
        edited = copy.deepcopy(self.good)
        edited["stats"]["sheet_sha256"] = replay.sha(trimmed)
        with self.assertRaises(ValueError):
            replay.validate(edited, trimmed)


if __name__ == "__main__":
    unittest.main()
