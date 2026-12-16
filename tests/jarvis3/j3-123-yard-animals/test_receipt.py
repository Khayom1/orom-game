"""Portable checks on exact native evidence, scope and manifest integrity."""
from copy import deepcopy
import json
import unittest
import replay as r


class Archived(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.receipt=json.loads((r.EVIDENCE/"receipt.json").read_text())
        cls.svg=(r.EVIDENCE/"poses.svg").read_bytes()
        cls.data=r.inputs()
        cls.c=json.loads(cls.data["contract.json"])
        cls.n=cls.receipt["native"]

    def test_engine_baseline_and_source_hashes(self):
        self.assertEqual((self.receipt["engine_version"],self.receipt["engine_sha256"],self.receipt["baseline"]),
                         (r.ENGINE,r.BINARY,r.BASELINE))
        self.assertEqual(self.receipt["source_sha256"],{k:r.sha(v) for k,v in self.data.items()})
        self.assertEqual(self.receipt["runner_sha256"],r.file_sha(r.TEST/"replay.py"))

    def test_real_projected_geometry_receipt(self):
        self.assertEqual(self.receipt["svg_sha256"],r.sha(self.svg))
        self.assertGreaterEqual(self.n["camera_projections"],13000)
        r.validate_projection(self.svg,self.n["svg_facets"])

    def test_projection_is_nonexecutable_and_external_ref_free(self):
        for sample in (b'<script>1</script>',b'<text href="#foreign">id</text>'):
            with self.assertRaises(ValueError):
                r.validate_projection(self.svg.replace(b"</svg>",sample+b"</svg>"),self.n["svg_facets"])

    def test_exact_separate_species_contract(self):
        r.validate(self.c,self.n)
        self.assertEqual(self.c["species"]["chicken"]["metric"],"dorsal_body_m_not_head_height")
        self.assertIn("peck",self.c["species"]["chicken"]["clips_us"])
        self.assertIn("feed",self.c["species"]["horse"]["clips_us"])
        self.assertNotIn("bird",self.c["species"])

    def test_underreported_budget_is_rejected(self):
        m=deepcopy(self.c)
        m["species"]["horse"]["lod_triangles"][1]-=1
        with self.assertRaisesRegex(ValueError,"receipt vs contract"):
            r.validate(m,self.n)

    def test_precise_induced_controls(self):
        self.assertEqual(self.receipt["negative_controls"],[entry[-1] for entry in r.BROKEN])
        self.assertEqual(self.receipt["native_repetitions"],2)

    def test_solved_chains_and_ground_contacts(self):
        self.assertEqual(self.n["species"]["horse"]["tested_pose_samples"],379)
        self.assertEqual(self.n["species"]["chicken"]["tested_pose_samples"],191)
        for animal,stats in self.n["species"].items():
            self.assertLess(stats["max_bone_join_error_m"],.00002)
            self.assertGreaterEqual(stats["lowest_supports"],2 if animal=="horse" else 1)
            self.assertGreater(min(stats["peak_lift_m"]),.08 if animal=="horse" else .039)

    def test_peck_and_feed_remain_visually_distinct_from_idle(self):
        for animal,act in (("horse","feed"),("chicken","peck")):
            tip=self.n["species"][animal]["tip_y_ranges_m"]
            self.assertGreater(tip[act][0],0.0)
            self.assertLess(tip[act][1],tip["idle"][0])


if __name__=="__main__":
    unittest.main()
