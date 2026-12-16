import copy
import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[3]
TOOL = ROOT / "tools/jarvis4/lr121-a-input-instrumentation/instrument.py"
EVIDENCE = ROOT / "docs/evidence/jarvis4/lr121-a-input-instrumentation"
SPEC = importlib.util.spec_from_file_location("instrument", TOOL)
assert SPEC and SPEC.loader
instrument = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(instrument)


def receipt(seed=instrument.DEFAULT_SEED):
    fixture = dict(instrument.FIXTURE)
    samples = list(range(2300, 2312))
    return {
        "schema": instrument.SCHEMA, "scope": instrument.SCOPE,
        "engine": {"version": "4.8.stable.official.6b1d9928d", "sha256": "a" * 64},
        "host_class": "Linux/x86_64", "driver_sha256": "b" * 64,
        "fixture": {"files": fixture, "sha256": instrument.sha(instrument.canonical(fixture))},
        "workload": {**instrument.PROFILE, "seed": seed}, "controls": instrument.expected_counts(seed),
        "block_usec": samples, "summary_usec": instrument.timings(samples),
    }


class ReceiptTests(unittest.TestCase):
    def test_default_workload_controls(self):
        counts = instrument.expected_counts(1214103)
        self.assertEqual(counts["rounds"], 288)
        self.assertEqual(counts["touch_down"] + counts["touch_end"] + counts["drags"], 9792)
        self.assertEqual((counts["context_taps"], counts["jump_taps"], counts["run_samples"]), (144, 139, 864))
        with self.assertRaisesRegex(instrument.ReceiptError, "seed"):
            instrument.expected_counts(True)

    def test_different_timings_never_form_a_performance_gate(self):
        baseline = receipt()
        candidate = copy.deepcopy(baseline)
        candidate["block_usec"] = [x * 5 for x in baseline["block_usec"]]
        candidate["summary_usec"] = instrument.timings(candidate["block_usec"])
        result = instrument.compare(baseline, candidate)
        self.assertEqual(result["status"], "MATCHING_DECLARED_INPUTS")
        self.assertFalse(result["performance_gate"])
        self.assertGreater(result["candidate_minus_baseline_usec"]["p95"], 0)

    def test_different_engine_version_or_build_is_noncomparable(self):
        for key, value in [("version", "4.6.3.stable.official"), ("sha256", "9" * 64)]:
            baseline = receipt()
            candidate = copy.deepcopy(baseline)
            candidate["engine"][key] = value
            result = instrument.compare(baseline, candidate)
            self.assertEqual(result["status"], "NONCOMPARABLE")
            self.assertEqual(result["different_inputs"], ["engine"])
            self.assertNotIn("candidate_minus_baseline_usec", result)

    def test_different_seed_is_noncomparable_even_with_correct_controls(self):
        result = instrument.compare(receipt(), receipt(8675309))
        self.assertEqual(result["status"], "NONCOMPARABLE")
        self.assertEqual(result["different_inputs"], ["workload"])

    def test_different_consistent_fixture_is_noncomparable(self):
        baseline = receipt()
        candidate = copy.deepcopy(baseline)
        candidate["fixture"]["files"]["touch_router.gd"] = "c" * 64
        candidate["fixture"]["sha256"] = instrument.sha(instrument.canonical(candidate["fixture"]["files"]))
        result = instrument.compare(baseline, candidate)
        self.assertEqual(result["status"], "NONCOMPARABLE")
        self.assertEqual(result["different_inputs"], ["fixture"])

    def test_driver_and_coarse_host_change_is_noncomparable(self):
        baseline = receipt()
        candidate = copy.deepcopy(baseline)
        candidate["driver_sha256"] = "0" * 64
        candidate["host_class"] = "Linux/aarch64"
        self.assertEqual(instrument.compare(baseline, candidate)["different_inputs"], ["host_class", "driver_sha256"])

    def test_fabricated_controls_and_unpinned_receipt_fields_rejected(self):
        wrong = receipt()
        wrong["controls"]["jump_taps"] = 12
        with self.assertRaisesRegex(instrument.ReceiptError, "expected count"):
            instrument.validate(wrong)
        wrong = receipt()
        wrong["fixture"]["files"]["touch_router.gd"] = "d" * 64
        with self.assertRaisesRegex(instrument.ReceiptError, "digest"):
            instrument.validate(wrong)
        wrong = receipt()
        wrong["a35_fps"] = 60
        with self.assertRaisesRegex(instrument.ReceiptError, "receipt keys"):
            instrument.validate(wrong)

    def test_malformed_samples_and_summary_rejected(self):
        for value in [float("nan"), True, -1, 1.0]:
            wrong = receipt()
            wrong["block_usec"][0] = value
            with self.assertRaisesRegex(instrument.ReceiptError, "elapsed sample"):
                instrument.validate(wrong)
        wrong = receipt()
        wrong["summary_usec"]["p50"] -= 1
        with self.assertRaisesRegex(instrument.ReceiptError, "summary does not match"):
            instrument.validate(wrong)

    def test_duplicate_keys_and_nonfinite_json_rejected(self):
        with self.assertRaisesRegex(instrument.ReceiptError, "duplicate key"):
            instrument.decode('{"mode": 1, "mode": 2}')
        with self.assertRaisesRegex(instrument.ReceiptError, "invalid constant"):
            instrument.decode('{"frames": Infinity}')

    def test_actual_observed_receipt_validates(self):
        observed = instrument.validate(instrument.read_receipt(EVIDENCE / "observed-receipt.json"))
        self.assertEqual(observed["driver_sha256"], instrument.checksum(TOOL.with_name("input_workload.gd")))
        self.assertEqual(observed["fixture"]["files"], instrument.FIXTURE)
        self.assertEqual(observed["controls"], instrument.expected_counts(instrument.DEFAULT_SEED))


if __name__ == "__main__":
    unittest.main()
