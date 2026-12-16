"""Independent static pins, negative controls and scope for the frozen LR130 lane."""
import json
import unittest

from run import ART, BASE, CONTROLS, ENGINE_SHA, MODELS, MOUNT, OWNER, hashfile, sha
from synthetic_fixture import CASES, build


class Frozen(unittest.TestCase):
    def setUp(self):
        self.a=json.loads((BASE/"sequence_receipt.json").read_bytes())
        self.s=json.loads((BASE/"synthetic_receipt.json").read_bytes())

    def test_source_pin_and_scope(self):
        self.assertEqual(self.a["request_commit"],OWNER)
        self.assertEqual(self.a["published_mount_sha256"],MOUNT)
        self.assertEqual(self.a["published_gltf_manifest_sha256"],ART)
        self.assertEqual(self.a["engine_sha256"],self.s["engine_sha256"])
        self.assertEqual(self.a["engine_sha256"],ENGINE_SHA)
        self.assertIn("lab",self.a["candidate_loader_scope"])
        self.assertEqual(self.a["native_per_side_replays"],2)
        for member in ("native_probe_source_sha256","witness_sha256"):
            bank=self.a if member in self.a else self.s
            for name,h in bank[member].items():
                self.assertEqual(hashfile(BASE/name),h,name)

    def test_unchanged_dynamic_trace_and_cues(self):
        self.assertTrue(self.a["identical_entire_native_rows"])
        self.assertEqual(self.a["rigid_assets_losslessly_paired"],40)
        s=self.a["sequence"]
        self.assertEqual(s["checks"],171594)
        self.assertEqual(s["scheduled_frames"],610)
        self.assertEqual(set(s["models"]),MODELS)
        self.assertEqual(sum(o["lod_switches"] for o in s["models"].values()),280)
        self.assertEqual(sum(o["phase_wraps"] for o in s["models"].values()),211)
        for o in s["models"].values():
            self.assertGreater(o["near_moving_samples"],20)
            self.assertGreater(o["far_moving_samples"],20)
            self.assertGreater(o["positive_steer_samples"],20)
            self.assertGreater(o["negative_steer_samples"],20)
            self.assertGreater(o["positive_roll_samples"],20)
            self.assertGreater(o["negative_roll_samples"],20)
            self.assertEqual(o["samples"][-1][0],609)
            self.assertEqual([r["variant"] for r in o["rgb_damage_projection"]],["clean","light","moderate","severe"])

    def test_corruptions_are_not_parity_successes(self):
        self.assertEqual(set(self.a["negative_controls"]),set(CONTROLS))
        for c,reason in CONTROLS.items():
            self.assertEqual(self.a["negative_controls"][c]["detected"],reason)
            self.assertEqual(self.a["negative_controls"][c]["coincident_errors"],[reason])

    def test_rig_fixture_is_real_but_never_pack_accepted(self):
        s=self.s
        self.assertTrue(s["fixture_not_vehicle_art"])
        self.assertEqual(s["native_fixture_replays"],2)
        self.assertEqual(s["native"]["checks"],29)
        self.assertEqual(s["fixture_hashes"],{n:sha(build(n)) for n in CASES})
        n=s["native"]["cases"]["rig_morph_animation"]
        self.assertEqual((n["joints"],n["blend_shapes"],n["animation_track_count"]), (2,1,2))
        self.assertEqual((n["bone_half_delta_deg_milli"],n["morph_half_weight_milli"]),(15000,500))
        self.assertGreater(s["production_primitive"]["rigid"]["packed_bytes"],32)
        for c in sorted(set(CASES)-{"rigid"}):
            self.assertEqual(s["production_primitive"][c]["disposition"],"refused with no candidate bytes")


if __name__=="__main__":
    unittest.main()
