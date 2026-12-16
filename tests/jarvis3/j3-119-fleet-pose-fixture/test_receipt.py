"""Falsify the receipt decoder; the standalone target engine replay is a separate command."""
from copy import deepcopy
import json
from pathlib import Path
import unittest

from replay import ENGINE_SHA256, PACKET, PACKET_TREE, Rejected, ROOT, SLUG, SRC, VERSION, sha, verify

EVIDENCE=ROOT/"docs"/"evidence"/"jarvis3"/SLUG/"receipt.json"


class FleetPoseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.report=json.loads(EVIDENCE.read_text())
        cls.evidence=cls.report["result"]

    def test_exact_pins_and_live_receipt(self):
        verify(self.evidence)
        self.assertEqual(self.report["engine_version"],VERSION)
        self.assertEqual(self.report["engine_sha256"],ENGINE_SHA256)
        self.assertEqual(self.report["packet_reference_check"]["commit"],PACKET)
        self.assertEqual(self.report["packet_reference_check"]["tree"],PACKET_TREE)
        self.assertEqual(self.report["packet_reference_check"]["native_authority_granted"],False)
        self.assertEqual(self.report["replay_sha256"],sha(Path(__file__).with_name("replay.py")))
        self.assertEqual({n:sha(SRC/n) for n in ("project.godot","fixture.gd")},self.report["source_sha256"])

    def test_refuse_real_authority(self):
        x=deepcopy(self.evidence)
        x["j2_phase_or_seat_attested"]=True
        with self.assertRaisesRegex(Rejected,"scope field j2_phase"):
            verify(x)

    def test_compare_actual_world_pose_not_just_scene(self):
        x=deepcopy(self.evidence)
        x["results"]["queued_next_frame_sample"]["position_error_m"]=0.0
        with self.assertRaisesRegex(Rejected,"queued_next_frame_sample"):
            verify(x)

    def test_only_current_phase(self):
        x=deepcopy(self.evidence)
        x["results"]["late_node_gate"]="MATCH"
        with self.assertRaisesRegex(Rejected,"late_node_gate"):
            verify(x)

    def test_hidden_bit_evidence_cannot_be_omitted(self):
        x=deepcopy(self.evidence)
        del x["results"]["hidden_bit_toy_ray_missing"]
        with self.assertRaisesRegex(Rejected,"case fields"):
            verify(x)

    def test_real_rid_world_mutation_cannot_report_match(self):
        x=deepcopy(self.evidence)
        x["results"]["callback_world_gate"]="MATCH"
        with self.assertRaisesRegex(Rejected,"callback_world_gate"):
            verify(x)

    def test_pending_target_claim_refused(self):
        x=deepcopy(self.evidence)
        x["pending_target_observable_from_applied_readback"]=True
        with self.assertRaisesRegex(Rejected,"pending_target"):
            verify(x)

    def test_no_integer_alias_for_boolean(self):
        x=deepcopy(self.evidence)
        x["results"]["hidden_bit_toy_ray_missing"]=1
        with self.assertRaisesRegex(Rejected,"hidden_bit_toy_ray_missing"):
            verify(x)


if __name__=="__main__":
    unittest.main()
