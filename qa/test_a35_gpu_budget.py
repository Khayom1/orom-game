"""Check the actual CLI and the math; never certify modeled frame rates."""
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import unittest

TOOL = Path(__file__).resolve().parents[1] / "tools/a35_gpu_budget.py"
SPEC = importlib.util.spec_from_file_location("a35_gpu_budget", TOOL)
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)


class BudgetTest(unittest.TestCase):
    def test_field_sample(self):
        re = MOD.analyze(62.14, process_ms=44.27, physics_ms=41.61)
        self.assertAlmostEqual(re["pixel_ratio"], 3.282051282051282)
        self.assertEqual(re["target_output_pixels_per_second"], 497664000)
        self.assertAlmostEqual(re["observed_sample_to_budget_ratios"]["gpu_2340x1080"], 3.7284)
        self.assertAlmostEqual(re["observed_sample_to_budget_ratios"]["process"], 2.6562)
        self.assertAlmostEqual(re["observed_sample_to_budget_ratios"]["physics"], 2.4966)
        model = re["uhd_sensitivity"]
        for i, expect in [(0, 62.14), (2, 133.04333333333333), (4, 203.94666666666666)]:
            self.assertAlmostEqual(model[i]["modeled_gpu_ms"], expect)
        self.assertTrue(all(a["modeled_gpu_ms"] < b["modeled_gpu_ms"] for a, b in zip(model, model[1:])))
        self.assertAlmostEqual(model[4]["required_speedup"], 12.2368)
        self.assertNotIn("gpu_3840x2160", re["observed_samples_ms"])
        self.assertFalse(re["sustained_4k60_certified"])

    def test_observed_uhd_does_not_certify(self):
        re = MOD.analyze(62.14, uhd_gpu_ms=13.5)
        self.assertEqual(re["observed_samples_ms"]["gpu_3840x2160"], 13.5)
        self.assertEqual(re["uhd_sensitivity"], MOD.analyze(62.14)["uhd_sensitivity"])
        self.assertFalse(re["sustained_4k60_certified"])

    def test_cli_matches_function(self):
        proc = subprocess.run([sys.executable, "-B", str(TOOL), "--native-gpu-ms", "62.14",
                               "--process-ms", "44.27", "--physics-ms", "41.61"],
                              capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(proc.stdout), json.loads(json.dumps(MOD.analyze(62.14, process_ms=44.27, physics_ms=41.61))))

    def test_invalid_options_fail_closed(self):
        for opt in ("native-gpu-ms", "uhd-gpu-ms", "process-ms", "physics-ms"):
            for inval in ("NaN", "Inf", "-Inf", "0", "-0.1", "3600001", "word", "1e1000"):
                with self.subTest(opt=opt, inval=inval):
                    args = [sys.executable, "-B", str(TOOL)]
                    if opt != "native-gpu-ms":
                        args += ["--native-gpu-ms", "62.14"]
                    proc = subprocess.run(args+["--"+opt+"="+inval], capture_output=True)
                    self.assertNotEqual(proc.returncode, 0)
                    self.assertEqual(proc.stdout, b"")


if __name__ == "__main__":
    unittest.main()
