"""Input and acceptance guard tests. Run from this tool's directory."""
import json
from pathlib import Path
import struct
import tempfile
import unittest

import review


def header(**overrides):
    # JSON-only parser fixture, *not* an asset or an engine test.
    meta = {"asset": {"version": "2.0"}, "meshes": [{}], "scenes": [{}]}
    meta.update(overrides)
    body = json.dumps(meta).encode()
    body += b" " * (-len(body) % 4)
    return struct.pack("<4sIII4s", b"glTF", 2, 20 + len(body), len(body), b"JSON") + body


def observed(left=30, right=30):
    return {"walk_deforms_skin": True, "stock": {
        "expected_states_observed": True,
        "walk_support_ticks": {"L_only": left, "R_only": right,
                               "both": 90-left-right, "none": 0},
        "idle_feet_ticks_11_30": {s: {"supported_ticks": 20} for s in "LR"}}}


class ReviewTests(unittest.TestCase):
    def test_header_check_is_not_an_asset_pass(self):
        self.assertIsNone(review.check_model(header()))

    def test_reject_demonstrably_invalid_files(self):
        for data in [b"not a GLB", header()[:-1], header(meshes=[]), header(scenes=[])]:
            with self.assertRaises(ValueError):
                review.check_model(data)

    def test_no_linked_resources(self):
        for key in ("images", "buffers"):
            with self.assertRaisesRegex(ValueError, "external URIs"):
                review.check_model(header(**{key: [{"uri": "other.png"}]}))

    def test_comparable_stage_lighting_and_camera(self):
        for opts in [{"cameras": [{}]}, {"extensionsUsed": ["KHR_lights_punctual"]}]:
            with self.assertRaisesRegex(ValueError, "lights or cameras"):
                review.check_model(header(**opts))

    def test_stock_pin_failure_and_source_preservation(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / "game" / "character_visual.gd"
            path.parent.mkdir()
            path.write_bytes(b"not the pinned controller")
            with self.assertRaisesRegex(ValueError, "wrong revision"):
                review.prepare_stock(Path(root), Path(root) / "stage")
            self.assertEqual(path.read_bytes(), b"not the pinned controller")

    def test_contact_must_alternate(self):
        self.assertTrue(review.foot_probe_ok(observed()))
        for left, right in [(0, 0), (30, 0), (0, 30), (4, 15)]:
            self.assertFalse(review.foot_probe_ok(observed(left, right)))

    def test_skin_and_actual_states_required(self):
        data = observed()
        data["walk_deforms_skin"] = False
        self.assertFalse(review.foot_probe_ok(data))
        data = observed()
        data["stock"]["expected_states_observed"] = False
        self.assertFalse(review.foot_probe_ok(data))
        self.assertFalse(review.foot_probe_ok({"walk_deforms_skin": True, "stock": "not requested"}))

    def test_idle_support_not_optional(self):
        data = observed()
        data["stock"]["idle_feet_ticks_11_30"]["R"]["supported_ticks"] = 0
        self.assertFalse(review.foot_probe_ok(data))


if __name__ == "__main__":
    unittest.main()
