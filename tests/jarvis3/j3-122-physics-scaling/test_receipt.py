"""Mutation tests guard the generated native scaling evidence."""
from copy import deepcopy
import json
from pathlib import Path
import unittest

from replay import ENGINE, ENGINE_SHA256, FILES, PAIRS, REFERENCE, ROOT, SLUG, SRC, Rejected, digest, verify_controls, verify_pair

RECEIPT=ROOT/"docs"/"evidence"/"jarvis3"/SLUG/"receipt.json"


class BudgetReceiptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data=json.loads(RECEIPT.read_text(encoding="utf-8"))

    def pair(self):
        return deepcopy(self.data["pairs"][0]["result"])

    def control(self):
        return deepcopy(self.data["controls"])

    def test_reference_and_live_inputs(self):
        self.assertEqual(self.data["engine_version"],ENGINE)
        self.assertEqual(self.data["engine_sha256"],ENGINE_SHA256)
        self.assertTrue(self.data["reference"]["verified_from_local_git"])
        self.assertEqual({k:self.data["reference"][k] for k in REFERENCE},REFERENCE)
        self.assertEqual({p:digest(SRC/p) for p in FILES},self.data["source_sha256"])
        self.assertEqual(digest(Path(__file__).with_name("replay.py")),self.data["replay_sha256"])
        self.assertEqual(len(self.data["pairs"]),PAIRS)
        self.assertTrue(self.data["no_required_physics_workload_removed"])
        verify_controls(self.data["controls"])
        for p in self.data["pairs"]:
            verify_pair(p["result"])

    def test_active_vehicle_never_deferred(self):
        v=self.pair()
        v["bounded"]["no_mandatory_full_skip"]=False
        with self.assertRaisesRegex(Rejected,"full-path safeguard"):
            verify_pair(v)

    def test_sleep_transition_not_a_teleport(self):
        v=self.control()
        v["checks"]["unforced_transition_drift_m"]=.02
        with self.assertRaisesRegex(Rejected,"motion/drift"):
            verify_controls(v)

    def test_native_impulse_has_actual_response(self):
        v=self.control()
        v["checks"]["native_impulse_displacement_m"]=0.0
        with self.assertRaisesRegex(Rejected,"motion/drift"):
            verify_controls(v)

    def test_overcapacity_must_keep_mandatory_work(self):
        v=self.control()
        v["checks"]["overcapacity_expiry_promotes_to_full"]=False
        with self.assertRaisesRegex(Rejected,"overcapacity"):
            verify_controls(v)

    def test_hidden_support_has_a_bound(self):
        v=self.control()
        v["checks"]["support_loss_forced_full_in_ticks"]=50
        with self.assertRaisesRegex(Rejected,"support expiry"):
            verify_controls(v)

    def test_reject_large_fairness_gap(self):
        v=self.pair()
        v["bounded"]["max_audit_gap_ticks"]=80
        with self.assertRaisesRegex(Rejected,"fairness"):
            verify_pair(v)

    def test_same_moving_body_must_retain_same_motion(self):
        v=self.pair()
        v["bounded"]["moving_slot_final_speed_m_s"]+=.09
        with self.assertRaisesRegex(Rejected,"physical or policy drift"):
            verify_pair(v)

    def test_count_measured_rays(self):
        v=self.pair()
        v["bounded"]["total_probing_rays"]-=8
        with self.assertRaisesRegex(Rejected,"bounded actual work count"):
            verify_pair(v)


if __name__=="__main__":
    unittest.main()
