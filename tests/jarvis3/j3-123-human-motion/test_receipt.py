"""Fast offline ABI, custody and reported-bound checks."""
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
        cls.receipt = json.loads((replay.DOCS / "receipt.json").read_text(encoding="utf-8"))
        cls.sheet = (replay.DOCS / "poses.svg").read_bytes()

    def test_receipt(self):
        replay.validate(self.receipt, self.sheet)

    def test_interface(self):
        replay.validate_interface()

    def test_custody_and_scope(self):
        for field, value in [
            ("engine", "6.0"), ("engine_sha256", "0" * 64), ("native_runs", 1),
            ("rejected_controls", []), ("scope", "mobile certified"), ("unsupported", []),
        ]:
            with self.subTest(field=field):
                bad = dict(self.receipt, **{field: value})
                with self.assertRaises(ValueError):
                    replay.validate(bad, self.sheet)

    def test_numeric_bounds(self):
        for metric, value in [
            ("frames", 0), ("bones", 20), ("min_floor_um", -21), ("lap_max_error_um", 22001),
            ("phone_error_um", 21), ("walk_double_support", 39), ("run_flight_samples", 5),
            ("max_step_um", 60_001), ("max_socket_error_um", False), ("trace_sha256", "0" * 64),
        ]:
            with self.subTest(metric=metric):
                bad = copy.deepcopy(self.receipt)
                bad["stats"][metric] = value
                with self.assertRaises(ValueError):
                    replay.validate(bad, self.sheet)

    def test_sheet(self):
        with self.assertRaises(ValueError):
            replay.validate(self.receipt, self.sheet + b" ")
        bad = copy.deepcopy(self.receipt)
        empty = b'<svg xmlns="http://www.w3.org/2000/svg"/>'
        bad["stats"]["sheet_sha256"] = replay.digest(empty)
        with self.assertRaises(ValueError):
            replay.validate(bad, empty)


if __name__ == "__main__":
    unittest.main()
