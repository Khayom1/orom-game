"""Mutate detached evidence; reject overclaim or missing actual geometry."""
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path
import unittest
import xml.etree.ElementTree as xml

import replay


class GeometryEvidence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.result=json.loads((replay.DOCS/"receipt.json").read_bytes())

    def fresh(self):
        return deepcopy(self.result["native"])

    def test_exact_scope_and_fixture_sources(self):
        r=self.result
        self.assertEqual(r["integration"],"HOLD_NO_STOCK_OR_ACTOR_ROUTE_AUTHORITY")
        self.assertEqual(r["input_manifest_sha256"],replay.PIN_SHA256)
        self.assertEqual(r["runner_sha256"],sha256(Path(replay.__file__).read_bytes()).hexdigest())
        self.assertEqual(r["engine_sha256"],replay.ENGINE_SHA256)
        self.assertEqual(r["engine_cases"],24)
        self.assertEqual(r["fresh_runs"],4)
        self.assertEqual(r["source_sha256"],{k:sha256((replay.SRC/k).read_bytes()).hexdigest() for k in replay.FILES})
        self.assertEqual(replay.verify_native(self.fresh()),48)

    def test_diagram_comes_from_quantized_fixture(self):
        p=replay.DOCS/"geometry.svg"
        image=p.read_bytes()
        self.assertEqual(self.result["diagram_sha256"],sha256(image).hexdigest())
        self.assertEqual(replay.diagram(self.result).encode(),image)
        tag=xml.fromstring(image)
        self.assertTrue(tag.tag.endswith("}svg"))
        self.assertIn("0.209",image.decode())
        self.assertIn("0.344",image.decode())

    def test_not_route_authority(self):
        r=self.fresh()
        r["cases"]["short_supported_bypass"]["route_authorized"]=True
        with self.assertRaisesRegex(replay.Rejected,"scope escape"):
            replay.verify_native(r)

    def test_not_suffix_safety(self):
        r=self.fresh()
        r["cases"]["prefix_before_an_actually_blocked_suffix"]["suffix_certified"]=True
        with self.assertRaisesRegex(replay.Rejected,"scope escape"):
            replay.verify_native(r)

    def test_no_probe_motion(self):
        r=self.fresh()
        r["cases"]["short_supported_bypass"]["actor_moved"]=True
        with self.assertRaisesRegex(replay.Rejected,"scope escape"):
            replay.verify_native(r)

    def test_engine_physics_flag_not_enough(self):
        r=self.fresh()
        r["cases"]["outside_physics_phase"]["status"]="PREFIX_GEOMETRY_MEASURED_ONLY"
        with self.assertRaisesRegex(replay.Rejected,"outside_physics_phase"):
            replay.verify_native(r)

    def test_support_sample_not_optional(self):
        r=self.fresh()
        r["cases"]["short_supported_bypass"]["witness"]["support_hits"]=16
        with self.assertRaisesRegex(replay.Rejected,"positive local coverage"):
            replay.verify_native(r)

    def test_full_capsule_evidence_not_only_raised(self):
        r=self.fresh()
        r["cases"]["same_context_terminal_low_block"]["witness"]["sweeps"][2]["full_safe_fraction"]=1.0
        with self.assertRaisesRegex(replay.Rejected,"terminal physical blocker"):
            replay.verify_native(r)

    def test_parked_proxy_rid_is_distinct(self):
        r=self.fresh()
        r["cases"]["direct_body_hits_parked_identity"]["witness"]["hit"]="unswept_tail_block"
        with self.assertRaisesRegex(replay.Rejected,"parked proxy identity"):
            replay.verify_native(r)

    def test_same_frame_cannot_overrun_cap(self):
        r=self.fresh()
        r["cases"]["same_tick_shared_second"]["frame_queries_after"]=49
        with self.assertRaisesRegex(replay.Rejected,"budget"):
            replay.verify_native(r)

    def test_partial_attempt_not_continuation(self):
        r=self.fresh()
        r["cases"]["after_short_budget_new_terminal_block"]["queries"]["body"]-=1
        r["cases"]["after_short_budget_new_terminal_block"]["queries"]["raised"]+=1
        with self.assertRaisesRegex(replay.Rejected,"incomplete attempt"):
            replay.verify_native(r)


if __name__=="__main__":
    unittest.main()
