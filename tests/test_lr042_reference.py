"""Negative and positive fixtures for the offline LR-042 source guard; no APK needed."""
import sys
from pathlib import Path
import unittest
from unittest.mock import patch

with patch.object(sys, "path", [str(Path(__file__).resolve().parents[1] / "tools"), *sys.path]):
    import check_lr042_reference as guard

OLD = """const BOUNDS := Rect2(-10,-10,20,20)
const BRIDGE_CENTER := Vector3(0,0,3)
const BRIDGES := [
    {"id":"north","center":BRIDGE_CENTER}
]
const VILLAGES := [
    {"id":"site","center":Vector2(2,2),"homes":[{"id":"one"}]}
]
const LANDMARKS := [
    {"id":"crossing","position":BRIDGE_CENTER}
]
const ROADS := [
    {"id":"valley","width":2.5,"points":[Vector3(0,0,0),Vector3(0,3,4)]}
]
"""
NEW = OLD.replace("20,20", "20,30").replace("const ROADS", "const BASE_ROADS") + """
const RIDGE_ROADS := [
    {"id":"ridge","width":2.5,"points":[Vector3(0,3,4),Vector3(0,3,15)]}
]
const ROADS := BASE_ROADS + RIDGE_ROADS
"""


class ReferenceTests(unittest.TestCase):
    def test_connected_route_in_extension_not_a_playability_claim(self):
        case = guard.compare(OLD, NEW, strict=True)
        self.assertEqual(case["reference"]["totals_xz_xyz_m"], [4, 5])
        self.assertEqual(case["candidate"]["totals_xz_xyz_m"], [15, 16])
        self.assertFalse(case["playable_area_verified"])

    def test_unchanged_bounds_not_expansion(self):
        self.assertFalse(guard.compare(OLD, OLD)["larger_envelope"])
        with self.assertRaises(guard.Refusal):
            guard.compare(OLD, OLD, strict=True)

    def test_larger_area_cannot_hide_lost_edge(self):
        with self.assertRaisesRegex(guard.Refusal, "edge"):
            guard.compare(OLD, NEW.replace("-10,-10", "-9,-10"))

    def test_unused_route_does_not_count(self):
        with self.assertRaisesRegex(guard.Refusal, "connected road"):
            guard.compare(OLD, NEW.replace(" + RIDGE_ROADS", ""), strict=True)

    def test_disconnected_route_at_different_height(self):
        with self.assertRaisesRegex(guard.Refusal, "Disconnected"):
            guard.compare(OLD, NEW.replace("0,3,4),Vector3", "0,4,4),Vector3"))

    def test_out_of_bounds_extension(self):
        with self.assertRaisesRegex(guard.Refusal, "outside district"):
            guard.compare(OLD, NEW.replace("0,3,15", "0,3,20"))

    def test_narrowed_road_moved_home_or_bridge(self):
        for before, after in (("width\":2.5", "width\":1.5"), ("2,2)", "2,4)"), ("0,0,3", "0,0,6")):
            with self.subTest(before=before), self.assertRaises(guard.Refusal):
                guard.compare(OLD, NEW.replace(before, after))

    def test_unpinned_file_refused_before_extraction(self):
        with self.assertRaisesRegex(guard.Refusal, "original GitHub"):
            guard.reference(Path(__file__), None)
