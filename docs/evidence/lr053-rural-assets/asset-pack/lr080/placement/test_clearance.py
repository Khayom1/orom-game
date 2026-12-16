"""Unit controls for geometry/thresholds. Full-scope replay: check_clearance.py."""
import json
import math
from pathlib import Path
import tempfile
import unittest

from check_clearance import (HERE, classify, clipped_points, digest, glb_geometry,
                             load_sources, position_margin, summary)


class StaticClearanceTests(unittest.TestCase):
    def test_edges_cross_full_band_without_vertices_inside(self):
        xyz = [(0., -1., 0.), (6., 2., 0.), (0., 2., 3.), (100., .5, 100.)]
        pts = clipped_points(xyz, [(0, 1, 2)], 0., 1.)
        # Detached vertex must not dominate. All face vertices are outside the band.
        self.assertEqual(set(pts), {(2.,0.,0.), (4.,1.,0.), (0.,0.,1.), (0.,1.,2.)})
        self.assertEqual(summary(pts, 0.), (0., 4., 4.))
        self.assertEqual(summary(clipped_points(xyz, [(0,1,2)], 4., 5.), 0.), None)

    def test_yaw_both_sides(self):
        data = [(-1., 0., 4.), (2., 1., 3.)]
        a,b,r = summary(data,90.)
        self.assertAlmostEqual(a,3.)
        self.assertAlmostEqual(b,4.)
        self.assertAlmostEqual(r,math.sqrt(17.))
        for margin, expected in ((position_margin(-5.,1.,(a,b,r)),0.),
                                  (position_margin(+5.,1.,(a,b,r)),7.)):
            self.assertAlmostEqual(margin[0], expected)
            self.assertAlmostEqual(margin[1],4.-r)

    def test_classification_and_boundaries(self):
        buff, eps = .10, .000001
        cases=[
            (0, -.01,"intersects_or_touches_at_shown_yaw"),
            (.15, -eps,"shown_clear_any_yaw_not_clear"),
            (.09, .03,"clear_but_below_reference_buffer"),
            (.18, .09,"reference_buffer_met_at_shown_yaw_only"),
            (.18, .10,"reference_buffer_met_at_all_yaws"),
        ]
        for shown, any_yaw, result in cases:
            with self.subTest(shown=shown, any_yaw=any_yaw):
                self.assertEqual(classify(shown,any_yaw,buff,eps),result)
        with self.assertRaisesRegex(ValueError,"pivot"):
            position_margin(.9,1.,(-.2,.2,.2))

    def test_source_mutation_and_missing_cannot_pass(self):
        raw=b"fixed source input"
        cfg={"sources":{"x":{"pr":64,"files":{"raw":digest(raw)}}}}
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"raw"
            with self.assertRaises(FileNotFoundError):
                load_sources(cfg,{"x":Path(tmp)})
            p.write_bytes(raw)
            self.assertEqual(load_sources(cfg,{"x":Path(tmp)})["x"]["raw"],raw)
            p.write_bytes(raw+b"!")
            with self.assertRaisesRegex(ValueError,"frozen source mismatch"):
                load_sources(cfg,{"x":Path(tmp)})

    def test_bad_container_rejected(self):
        with self.assertRaisesRegex(ValueError, "truncated"):
            glb_geometry(b"")
        with self.assertRaisesRegex(ValueError,"container"):
            glb_geometry(b"*"*28)

    def test_handoff_bounds_and_negatives(self):
        r=json.loads((HERE/"placement_report.json").read_text())
        self.assertEqual(r["scope"], "asset_evidence_only_no_runtime_collision")
        for key, layout in r["layouts"].items():
            union=layout["continuous_grade_union"]
            grades=layout["grades"]
            self.assertEqual(len(grades),5)
            self.assertGreaterEqual(union["max_radius_m"], max(g["max_radius_m"] for g in grades))
            self.assertLessEqual(union["any_yaw_margin_m"], min(g["any_yaw_margin_m"] for g in grades))
            self.assertLessEqual(union["shown_yaw_margin_m"], min(g["shown_yaw_margin_m"] for g in grades))
            datum=next(gr for gr in grades if gr["grade_range_m"] == [0.,0.])
            if key=="orchard_low":
                self.assertEqual(datum["shown_yaw_margin_m"],.180726)
                self.assertEqual(datum["any_yaw_margin_m"],.090269)
            elif key=="channel_small_willow":
                self.assertEqual(datum["shown_yaw_margin_m"],.366057)
                self.assertEqual(datum["any_yaw_margin_m"],.294552)
            else:
                self.assertEqual(datum["max_radius_m"],.119)
        c=r["negative_controls"]
        self.assertEqual(c["low_old_position"]["center_crossing_at_shown_yaw_m"],.139274)
        self.assertEqual(c["channel_wrong_variant"]["shown_yaw_margin_m"],-1.562718)
        self.assertEqual(c["raised_path"]["variants"]["training_apricot"]["far"]["radius_m"],.538831)
        self.assertFalse(c["raised_path"]["within_reference_stem_envelope"])
        self.assertGreater(c["raised_path"]["any_yaw_margin_m"],0)


if __name__ == "__main__":
    unittest.main()
