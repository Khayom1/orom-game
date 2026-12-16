"""Mutation regressions for positive/negative receipt checks; no duplicate engine replay."""
from copy import deepcopy
import json
from pathlib import Path
import unittest

from run_benchmark import Rejected, SLUG, digest, same_record, verify_fixtures, PROTOTYPE, VERSION, ENGINE_SHA256

RECEIPT = Path(__file__).resolve().parents[3]/"docs"/"evidence"/"jarvis3"/SLUG/"receipt.json"


class VerifiedReceiptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = json.loads(RECEIPT.read_text(encoding="utf-8"))

    def test_committed_sources_and_engine(self):
        self.assertEqual(self.data["engine_version"],VERSION)
        self.assertEqual(self.data["engine_sha256"],ENGINE_SHA256)
        for asset, expected in self.data["source_sha256"].items():
            self.assertEqual(digest(PROTOTYPE/asset),expected)
        self.assertEqual(digest(Path(__file__).with_name("run_benchmark.py")),self.data["runner_sha256"])
        verify_fixtures(self.data["results"])

    def test_missing_case(self):
        rows = deepcopy(self.data["results"])
        del rows["wet_sand"]
        with self.assertRaisesRegex(Rejected,"missing or foreign"):
            verify_fixtures(rows)

    def test_guard_against_fake_entry(self):
        rows = deepcopy(self.data["results"])
        rows["wet_brake"]["measurement"]["entry_contact_count"] = 0
        with self.assertRaisesRegex(Rejected,"brake entry"):
            verify_fixtures(rows)

    def test_no_accepting_scenario_without_startup(self):
        rows = deepcopy(self.data["results"])
        rows["wet_sand"]["measurement"]["startup_contacts"] = 0
        with self.assertRaisesRegex(Rejected,"startup contacts"):
            verify_fixtures(rows)

    def test_surface_response_not_just_plausible_number(self):
        rows = deepcopy(self.data["results"])
        rows["wet_brake"]["measurement"]["brake_distance_m"] = rows["dry_brake"]["measurement"]["brake_distance_m"]
        with self.assertRaisesRegex(Rejected,"material/wetness"):
            verify_fixtures(rows)

    def test_disqualify_grip_violation(self):
        rows = deepcopy(self.data["results"])
        rows["uphill"]["measurement"]["friction_cap_violations"] = 1
        with self.assertRaisesRegex(Rejected,"friction/load"):
            verify_fixtures(rows)

    def test_floor_slope_rolling_guard(self):
        rows = deepcopy(self.data["results"])
        rows["unparked"]["measurement"]["finish_speed_m_s"] = 0.0
        with self.assertRaisesRegex(Rejected,"genuine downhill roll"):
            verify_fixtures(rows)

    def test_detect_wrong_negative_reason(self):
        rows = deepcopy(self.data["results"])
        rows["no_drive"]["measurement"]["failure"] = rows["no_contact"]["measurement"]["failure"]
        with self.assertRaisesRegex(Rejected,"negative fixture"):
            verify_fixtures(rows)

    def test_repeat_does_not_accept_large_drift(self):
        record = self.data["results"]["uphill"]
        altered = deepcopy(record)
        altered["measurement"]["brake_distance_m"] += .021
        with self.assertRaisesRegex(Rejected,"repeat tolerance"):
            same_record(record,altered)


if __name__ == "__main__":
    unittest.main()
