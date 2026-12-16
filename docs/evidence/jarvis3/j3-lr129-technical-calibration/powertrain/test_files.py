"""Static receipt/anti-corruption controls; no fresh native simulation."""
import json
import shutil
import tempfile
import unittest
from pathlib import Path

from compare import analyze
from partition import reconstruct
from run import BASE, PLAN_SHA, TRIMS, digest


class CheckEvidence(unittest.TestCase):
    def test_scope_and_predeclared_plan(self):
        self.assertEqual(digest(BASE/"plan.json"),PLAN_SHA)
        a=analyze()
        self.assertEqual(set(a["models"]),set(TRIMS))
        self.assertFalse(a["road_performance_accepted"])
        self.assertFalse(a["physical_correction_applied"])
        self.assertTrue(all(r["road_claim"]=="HOLD_MISSING_MATCHED_FACTORY_TEST_CONDITIONS" for r in a["models"].values()))

    def test_repeatability_failures_are_retained(self):
        m=analyze()["models"]
        self.assertEqual({k for k,x in m.items() if not x["between_hz"]["0–100_within_repeatability_band"]},
                         {"opel_astra_g","vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"})
        self.assertFalse(m["toyota_prado_120"]["between_hz"]["terminal_speed_within_repeatability_band"])
        self.assertIsNone(m["toyota_prado_120"]["at_60_hz"]["top_kmh"]["native_value"])

    def test_all_traces_match_and_prado_hunts(self):
        r=json.loads(reconstruct())
        self.assertEqual(r["same_result_native_replays"],2)
        self.assertEqual(len(r["negative_controls"]),2)
        by_hz=r["observations"]["toyota_prado_120"]["at_hz"]
        for b in by_hz.values():
            gear=[x["gear"] for x in b["shifts"] if x["time_s"]>220]
            self.assertEqual(len(gear),23)
            self.assertEqual(sum(int(a!=z) for a,z in zip(gear,gear[1:])),22)
            self.assertGreater(b["top_window_delta_kmh"],0.5)
            self.assertGreater(b["max_observed_kmh"],195)

    def test_fixed_clock_retains_manual_transient_failures(self):
        c=json.loads((BASE/"clock_receipt.json").read_bytes())
        self.assertEqual(c["same_result_native_replays"],2)
        self.assertTrue(c["control_with_common_60hz_command_schedule"])
        self.assertTrue(c["control_with_common_120hz_command_schedule"])
        persisted={k for k,r in c["statistics"].items()
                   if r["fixed_60"]["abs_delta_s"]>0.3 and r["fixed_120"]["abs_delta_s"]>0.3}
        self.assertEqual(persisted,{"opel_astra_g","vaz_2107","vaz_2106","daewoo_nexia"})
        for name,sha in c["source_sha256"].items():
            self.assertEqual(digest(BASE/name),sha)

    def test_tampered_trace_fails_before_metrics(self):
        with tempfile.TemporaryDirectory() as tmp:
            d=Path(tmp)
            files=["native_receipt.json","native_trace_60.json","native_trace_120.json","native_trace_diagnostics.json"]
            for n in files:
                shutil.copyfile(BASE/n,d/n)
            victim=d/"native_trace_120.json"
            victim.write_bytes(victim.read_bytes()+b" ")
            with self.assertRaisesRegex(RuntimeError,"trace blob changed"):
                reconstruct(d)


if __name__=="__main__":
    unittest.main()
