"""Source/contract/archived-evidence regressions; live replay uses replay.py."""
from copy import deepcopy
import json
import unittest
import replay as r


class Evidence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.receipt=json.loads((r.EVIDENCE/"receipt.json").read_text())
        cls.sheet=(r.EVIDENCE/"poses.svg").read_bytes()
        cls.sources=r.local_sources()
        cls.contract=json.loads(cls.sources["contract.json"])

    def test_archived_engine_is_target_and_scope(self):
        self.assertEqual(self.receipt["godot_version"],r.VERSION)
        self.assertEqual(self.receipt["godot_binary_sha256"],r.PIN)
        self.assertEqual(self.receipt["baseline"],r.BASELINE)
        self.assertIn("headless",self.receipt["scope"])

    def test_exact_fixture_and_runner_hashes(self):
        self.assertEqual(self.receipt["source_sha256"],{k:r.sha(v) for k,v in self.sources.items()})
        self.assertEqual(self.receipt["replay_sha256"],r.sha_file(r.TEST/"replay.py"))

    def test_svg_digest_safe_form_faces_and_size(self):
        self.assertEqual(self.receipt["projection_sha256"],r.sha(self.sheet))
        r.validate_sheet(self.sheet,self.receipt["measurement"]["diagram_faces"])

    def test_svg_script_and_urls_rejected(self):
        for element in (b'<script>stale</script>',b'<text href="#foreign">link</text>'):
            tampered=self.sheet.replace(b"</svg>",element+b"</svg>")
            with self.assertRaises(ValueError):
                r.validate_sheet(tampered,self.receipt["measurement"]["diagram_faces"])

    def test_native_measurement_contract(self):
        r.validate_contract(self.contract,self.receipt["measurement"])

    def test_underreported_triangles_fail(self):
        j=deepcopy(self.contract)
        j["lod"]["1"]["goat_triangles"]-=1
        with self.assertRaisesRegex(ValueError,"mesh/motion metadata"):
            r.validate_contract(j,self.receipt["measurement"])

    def test_new_species_are_distinct_not_existing_kit(self):
        self.assertEqual(set(self.contract["identity"]),{"cattle","goat"})
        self.assertNotEqual(self.contract["identity"]["cattle"],self.contract["identity"]["goat"])
        self.assertEqual(self.contract["reuse_no_source_copies"]["original_bird_sheep_geometry"],
                         "2ef22cd0b9fc7843c207ddf705ee0c94f5574318")
        self.assertEqual(self.contract["reuse_no_source_copies"]["existing_bird_sheep_motion"],
                         "264c35647a05261055d39e76447516677fc0a1d7")

    def test_fresh_repeat_and_real_reject_count(self):
        self.assertEqual(self.receipt["fresh_native_repetitions"],2)
        self.assertEqual(self.receipt["negative_controls"],[step[-1] for step in r.MUTANTS])
        self.assertEqual(len(set(self.receipt["negative_controls"])),6)

    def test_contact_and_nose_invariants(self):
        m=self.receipt["measurement"]
        self.assertGreater(m["camera_projection_checks"],10000)
        for s,v in m["animals"].items():
            self.assertEqual(v["strict_pose_samples"],412)
            self.assertGreaterEqual(v["min_supporting_hooves"],2)
            self.assertGreater(min(v["peak_hoof_clearance_m"]),.028)
            self.assertLess(v["nose_m"]["feed"][1],v["nose_m"]["drink"][0])
            self.assertLess(v["nose_m"]["drink"][1],v["nose_m"]["idle"][0])


if __name__=="__main__":
    unittest.main()
