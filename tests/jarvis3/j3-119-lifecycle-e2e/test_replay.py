"""Regression for exact-code measurement bridging and offline negative controls."""
from __future__ import annotations

from copy import deepcopy
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest

SLUG="j3-119-lifecycle-e2e"
ROOT=Path(__file__).resolve().parents[3]
SOURCE=ROOT/"prototypes"/"jarvis3"/SLUG
RECEIPT=ROOT/"docs"/"evidence"/"jarvis3"/SLUG/"receipt.json"
sys.path.insert(0,str(SOURCE))
import replay as r


class Lifecycle(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        git=os.environ.get("OROM_LR119_GIT_DIR")
        if not git:
            raise RuntimeError("Set OROM_LR119_GIT_DIR to the local Git repo with exact producer objects")
        cls.git=Path(git).resolve()
        cls.inputs=r.git_blobset(cls.git)
        cls.evidence=json.loads(RECEIPT.read_bytes())

    def setUp(self):
        self.report=deepcopy(self.evidence)
        self.rows=self.report["native_capture_repetitions"]
        self.row=self.rows[0]["measurement"]

    def verify(self):
        return r.verify(r.canonical(self.report),self.inputs)

    def reject(self,why):
        with self.assertRaisesRegex(r.Rejected,why):
            self.verify()

    def test_stored_evidence_replays_byte_exact(self):
        result=self.verify()
        self.assertEqual(r.canonical(result),r.canonical(self.evidence))

    def test_current_measurement_and_conditions(self):
        result=self.verify()["lifecycle"]
        self.assertEqual(result["sample"],{
            "sample_id":1,"duration_s":3,"distance_m":16,"powered_distance_m":16,
            "engine_on_s":3,"impact_delta_v_mm_s":11500,"impact_zone":"front"})
        self.assertFalse(result["severe_impact"])
        self.assertEqual(result["healthy_control"],{
            "initial_body":10000,"post_impact_body":7180,"repair_body_available":False})
        repair=result["fictional_repair"]
        self.assertEqual((repair["initial_body"],repair["post_impact_body"],repair["post_service_body"]),
                         (7500,4680,8500))
        self.assertEqual(repair["parts_used"],{"panel_kit":1,"panel_fasteners":1})
        self.assertEqual(repair["fuel_ml_after_sample"],repair["fuel_ml_after_repair"])
        self.assertEqual(repair["same_order_live_replay_rejection"],"STALE_CONDITION")
        self.assertTrue(repair["non_body_components_unchanged_by_service"])
        self.assertTrue(repair["unrelated_vehicle_fields_unchanged_by_service"])
        self.assertLess(result["projected_factors_after_collision_and_body_service"]["engine"],1)

    def test_stale_input_commit(self):
        self.report["binding"]["commit_pins"]["physics"]="0"*40
        self.reject("stale")

    def test_stale_condition_and_workshop_blobs(self):
        self.report["binding"]["condition_module_sha256"]="1"*64
        self.report["binding"]["workshop_module_sha256"]="2"*64
        self.reject("stale")

    def test_stale_upstream_receipt(self):
        self.report["binding"]["physics_receipt_sha256"]="a"*64
        self.reject("stale")

    def test_stale_engine(self):
        self.report["binding"]["engine_version"]="4.8.stable.official.6b1d9928d"
        self.reject("unpinned")

    def test_mixed_vehicle(self):
        self.row["vehicle"]="small_utility"
        self.reject("identity")

    def test_mixed_grip_fixture(self):
        self.row["fixture"]="dry_brake"
        self.reject("identity")

    def test_mixed_conditions_same_fixture_label(self):
        self.row["wetness"]=1.0
        self.reject("fixture controls")

    def test_failed_native_record_never_maps(self):
        self.rows[0]["exit_code"]=2
        self.reject("fixture did not pass")

    def test_wrong_ticks(self):
        self.row["tick_count"]+=1
        self.reject("collision time")

    def test_out_of_range_impact(self):
        self.row["pre_impact_peak_speed_m_s"]=60.0
        self.reject("out-of-range")

    def test_below_severe_gate_checks_delayed_exit_too(self):
        self.row.update(pre_impact_peak_speed_m_s=11.8,impact_exit_speed_m_s=-.3)
        self.reject("severe threshold")

    def test_subtle_altered_measurement_away_from_published(self):
        self.row["finish_displacement_m"]+=.01
        self.reject("published fixture mismatch")

    def test_duplicate_keys_and_nonfinite_are_rejected(self):
        with self.assertRaisesRegex(r.Rejected,"duplicate"):
            r.verify(b'{"schema":"fixture","schema":"mixed"}',self.inputs)
        with self.assertRaisesRegex(r.Rejected,"nonfinite"):
            r.verify(b'{"schema":NaN}',self.inputs)

    def test_bool_fails_even_as_py_integer(self):
        self.row["schema"]=True
        self.reject("identity")

    def test_missing_critical_measurement(self):
        del self.row["hit_tick"]
        self.reject("collision time")

    def test_only_one_capture_is_not_a_two_process_replay(self):
        self.rows.pop()
        self.reject("two separate captures")

    def test_repetitions_must_quantize_to_same_condition_sample(self):
        # Both rows remain within upstream numerical tolerance, but a signed
        # millimeter-per-second difference at rounding boundary is not accepted.
        self.row["pre_impact_peak_speed_m_s"]-=.001
        self.reject("quantize")

    def test_forged_lifecycle_outputs_fail(self):
        self.report["lifecycle"]["fictional_repair"]["post_service_body"]=10000
        self.reject("mismatched lifecycle")

    def test_cli_offline_verification(self):
        p=subprocess.run((sys.executable,str(SOURCE/"replay.py"),"verify",
                          "--git-dir",str(self.git),"--receipt",str(RECEIPT)),
                         check=True,capture_output=True)
        self.assertEqual(p.stdout,RECEIPT.read_bytes())

    def test_wrong_binary_is_rejected_before_execution(self):
        with self.assertRaisesRegex(r.Rejected,"binary SHA-256"):
            r.run_native(Path(sys.executable).resolve(),self.inputs[0])


if __name__=="__main__":
    unittest.main()
