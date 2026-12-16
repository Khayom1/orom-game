"""Mutate readiness evidence and require fail-closed admission boundaries."""
from copy import deepcopy
import json
from pathlib import Path
import sys
import unittest

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parents[2]/"prototypes"/"jarvis3"/HERE.name))
import replay


class ReadinessReceiptTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rec=json.loads((replay.DOCS/"receipt.json").read_bytes())

    def record(self):
        return deepcopy(self.rec["native"])

    def test_exact_sources_and_holds(self):
        r=self.rec
        manifest=replay.verify_manifest((replay.DOCS/"contracts.json").read_bytes())
        self.assertFalse(manifest["approved_stock_runtime"])
        self.assertEqual(r["integration"],"HOLD_NO_NATIVE_MOUNT_OR_SHARED_CUSTODY")
        self.assertEqual(r["dependency_manifest_sha256"],replay.MANIFEST_SHA256)
        self.assertEqual(r["engine_binary_sha256"],replay.ENGINE_SHA256)
        self.assertEqual(r["source_runner_sha256"],replay.sha(Path(replay.__file__).read_bytes()))
        for n in replay.SOURCES:
            self.assertEqual(r["source_sha256"][n],replay.sha((replay.SRC/n).read_bytes()))
        replay.verify_native(r["native"])
        c=r["consumers"]
        self.assertEqual(c["joint_identity_admission"],"HOLD_NO_CUSTODIAN_MAPPING")
        self.assertEqual(c["envelope_cross_lane_identity_refused"],"NON_SYNTHETIC_VEHICLE_ID")
        self.assertEqual(c["workshop_cross_lane_identity_refused"],"INVALID_FIXTURE_ID")
        self.assertFalse(c["condition_sample_from_new_native_gate"])
        self.assertFalse(c["real_retitling_or_durable_save_writes"])

    def test_unapproved_manifest_edit(self):
        raw=(replay.DOCS/"contracts.json").read_bytes()
        x=json.loads(raw)
        x["approved_stock_runtime"]=True
        with self.assertRaisesRegex(replay.Rejected,"pinned contract manifest"):
            replay.verify_manifest(replay.encoded(x))

    def test_no_authority_field_can_be_asserted(self):
        r=self.record()
        r["samples"][9]["authorized"]=True
        with self.assertRaisesRegex(replay.Rejected,"scope escape"):
            replay.verify_native(r)

    def test_no_additional_authority_fields(self):
        r=self.record()
        r["real_authority"]=True
        with self.assertRaisesRegex(replay.Rejected,"native fields"):
            replay.verify_native(r)

    def test_no_traces_can_jump_ticks(self):
        r=self.record()
        r["samples"][7]["frame"]-=1
        with self.assertRaisesRegex(replay.Rejected,"clock"):
            replay.verify_native(r)

    def test_no_ready_on_two_clean_frames(self):
        r=self.record()
        r["samples"][6]["status"]="SYNTHETIC_READY"
        with self.assertRaisesRegex(replay.Rejected,"nonconsecutive"):
            replay.verify_native(r)

    def test_same_endpoints_must_not_erase_taint(self):
        r=self.record()
        r["samples"][28].update(status="SYNTHETIC_READY",reason="MATCH",clean=3)
        with self.assertRaisesRegex(replay.Rejected,"hold control 28"):
            replay.verify_native(r)

    def test_stale_corner_set_keeps_hold(self):
        r=self.record()
        r["samples"][82].update(status="SYNTHETIC_READY",reason="MATCH",clean=3)
        with self.assertRaisesRegex(replay.Rejected,"hold control 82"):
            replay.verify_native(r)

    def test_post_provider_ray_must_be_current(self):
        r=self.record()
        r["controls"]["surviving_unjournaled_final_hits"]=4
        with self.assertRaisesRegex(replay.Rejected,"provisional/replay"):
            replay.verify_native(r)

    def test_hidden_support_loss_cannot_be_discarded(self):
        r=self.record()
        r["samples"][41]["toy_rid_hits"]=4
        with self.assertRaisesRegex(replay.Rejected,"support removal"):
            replay.verify_native(r)

    def test_candidate_requires_real_toy_rays(self):
        r=self.record()
        r["samples"][2]["toy_rid_hits"]=3
        with self.assertRaisesRegex(replay.Rejected,"without support"):
            replay.verify_native(r)


if __name__=="__main__":
    unittest.main()
