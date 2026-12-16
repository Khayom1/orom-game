"""Independent inexpensive custody and evidence boundary checks."""
import copy
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parent))
import replay


class Receipt(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.receipt = json.loads((replay.EVIDENCE/"receipt.json").read_text(encoding="utf-8"))
        cls.svg = (replay.EVIDENCE/"poses.svg").read_bytes()

    def test_baseline(self):
        replay.validate(self.receipt,self.svg)

    def test_interface(self):
        replay.verify_interface()

    def test_custody(self):
        for key, bad in [("engine","current"),("producer_commit","0"*40),("producer_tree","0"*40),
                         ("producer_receipt_sha256","0"*64),("native_repeat_count",1),
                         ("rejected_controls",[]),("producer_runtime_sha256",{}),("scope","integrated mount")]:
            with self.subTest(key=key):
                with self.assertRaises(ValueError):
                    replay.validate(dict(self.receipt,**{key:bad}),self.svg)

    def test_metrics(self):
        for key, bad in [("seat_left_reverse_error_um",21),("seat_right_support_samples",137),
                         ("seat_left_sill_touch_um",2021),("water_head_clearance_um",54000),
                         ("water_flutter_peak_um",False),("water_crossings",[0,0]),
                         ("water_wraps",0),("trace_sha256","0"*64)]:
            patch = copy.deepcopy(self.receipt)
            patch["stats"][key] = bad
            with self.subTest(key=key):
                with self.assertRaises(ValueError):
                    replay.validate(patch,self.svg)

    def test_projection(self):
        with self.assertRaises(ValueError):
            replay.validate(self.receipt,self.svg+b" ")
        bad = copy.deepcopy(self.receipt)
        minimal = b'<svg xmlns="http://www.w3.org/2000/svg"/>'
        bad["stats"]["sheet_sha256"] = replay.sha(minimal)
        with self.assertRaises(ValueError):
            replay.validate(bad,minimal)


if __name__ == "__main__":
    unittest.main()
