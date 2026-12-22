"""Source-only guards; these do not claim a Godot parse or rendered result."""
import hashlib
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


class SteeringGripCaptureScope(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.original = (ROOT / "qa/cabin_quality_pose_capture.gd").read_bytes()
        cls.oracle = (ROOT / "qa/steering_grip_quality_test.gd").read_text()
        cls.helper = (ROOT / "qa/steering_grip_surface_observer.gd").read_text()
        cls.capture = (ROOT / "qa/steering_grip_quality_capture.gd").read_text()

    def test_published_original_seven_view_observer_is_exact(self):
        self.assertEqual(hashlib.sha256(self.original).hexdigest(),
                         "ab1e67e045a67a56545e0e97987d7d5a5092886255978fc386b1e49ad04393b4")
        self.assertTrue(self.capture.startswith('extends "res://qa/cabin_quality_pose_capture.gd"'))
        self.assertIn("await super._run()", self.capture)
        self.assertIn("await super.photograph(label, require_full_body)", self.capture)

    def test_surface_math_is_exact_successful_native_oracle(self):
        self.assertEqual(hashlib.sha256(self.oracle.encode()).hexdigest(),
                         "78e92866ca0b6d687452074f46465f60417128ccecb9b8f186b97978fc94742e")
        expected = self.oracle[self.oracle.index("func closest_triangle("):self.oracle.index("func _run()->void:")]
        actual = self.helper[self.helper.index("func closest_triangle("):]
        self.assertEqual(actual, expected)
        self.assertTrue(self.helper.startswith("extends RefCounted"))
        self.assertNotIn("func _initialize", self.helper)

    def test_no_pose_target_mesh_or_visibility_mutation(self):
        combined = self.capture + self.helper
        for forbidden in ("set_bone_", "set_driving_pose(", "update_motion(", "steering_angle =",
                          "steering_wheel.rotation", "avatar.hide(", "mesh.hide(", "mesh.visible =",
                          "car.global_position =", "avatar.global_position =", "Image.new("):
            self.assertNotIn(forbidden, combined)

    def test_close_cameras_are_explicit_before_parent_fallback(self):
        body = self.capture.split("func position_observer()", 1)[1].split("func prepare_surface_observer", 1)[0]
        self.assertIn('view == "close-door" or view == "close-passenger"', body)
        self.assertIn("observer.look_at(car.steering_wheel.global_position", body)
        self.assertIn("super.position_observer()", body)
        self.assertNotIn("game.products.car_camera", body)

    def test_added_phase_requires_complete_successful_original_sequence(self):
        self.assertIn("labels == ORIGINAL_LABELS and original_ok and absf(car.steering_angle) < .01", self.capture)
        self.assertIn("if finished_original_phase:", self.capture)
        self.assertIn("if not await centre(): break", self.capture)
        self.assertIn("if not await turn(KEY_A", self.capture)
        self.assertIn("if not await turn(KEY_D", self.capture)
        self.assertLess(self.capture.index("if finished_original_phase:"), self.capture.index('for side_view: String'))

    def test_original_teardown_is_last_and_partial_reports_are_labelled(self):
        self.assertTrue(self.capture.rstrip().endswith("await super.finish()"))
        self.assertIn('"teardown_not_yet_run": true', self.capture)
        self.assertIn('"overall_result_in": "cabin-quality-pose.json"', self.capture)
        self.assertNotIn('"passed": true', self.capture)
        self.assertNotIn("quit(0)", self.capture)

    def test_actual_skin_thresholds_remain_native_thresholds(self):
        for required in ("metric.membership_ambiguous == 0", "metric.vertices > 100 and metric.inside_2mm == 0",
                         "metric.palm_vertices >= 3 and metric.palm_near_6mm >= 3 and metric.palm_minimum_m < .004",
                         "metric.palm_opposition > .5", "metric.digits.size() == 5",
                         "float(metric.digits[digit].distance_m) < .008",
                         'float(point[2]) > .005 if digit == "0" else float(point[2]) < -.005',
                         "length_error < .0001"):
            self.assertIn(required, self.capture)
        self.assertIn("surface_observer.contact_metrics(avatar, car, side, skin_points[side])", self.capture)

    def test_actual_mesh_and_source_inputs_are_bound(self):
        raw = re.search(r"const SOURCES := (\[[^\n]+\])", self.capture).group(1)
        sources = json.loads(raw)
        for path in ("qa/hand_skin.gd", "qa/steering_grip_quality_test.gd", "qa/steering_grip_surface_observer.gd",
                     "qa/cabin_quality_pose_capture.gd", "game/rural_driver.gd",
                     "assets/vehicles/sarband_4x4.glb", "assets/rural_vehicle/rural_pickup.glb",
                     "assets/vehicles/instruments/rim_patch.json"):
            self.assertIn(path, sources)
        self.assertIn("super.hashes()", self.capture)
        self.assertIn("mesh.mesh.surface_get_arrays(surface)", self.capture)
        self.assertNotIn("get_surface_arrays", self.capture)

    def test_thirteen_views_keep_dynamic_observed_frame_counts(self):
        self.assertIn("stills.size() == 13", self.capture)
        self.assertIn('"samples": samples.duplicate(true)', self.capture)
        self.assertIn('"frames_observed": frames_observed', self.capture)
        self.assertNotIn("219", self.capture)
        self.assertNotIn("222", self.capture)
        self.assertNotIn("--fixed-fps", self.capture)


if __name__ == "__main__":
    unittest.main()
