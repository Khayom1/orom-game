"""Actual original-skin regression; no new hands, fake render, or Godot launch."""
import hashlib
import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.append(str(ROOT / "tools"))
import hand_quality_analyze as hq


class HandMathFixtures(unittest.TestCase):
    def test_antiparallel_direction_keeps_orthonormal_handedness(self):
        for a, b in (([1, 0, 0], [-1, 0, 0]), ([0, 1, 0], [0, -1, 0]), ([0, 0, 1], [0, 0, -1])):
            matrix = hq.between(a, b)
            np.testing.assert_allclose(matrix @ a, b, atol=1e-12)
            np.testing.assert_allclose(matrix.T @ matrix, np.eye(3), atol=1e-12)
            self.assertAlmostEqual(np.linalg.det(matrix), 1.0)

    def test_parallel_direction_does_not_introduce_twist(self):
        np.testing.assert_array_equal(hq.between([1, 2, 3], [2, 4, 6]), np.eye(3))

    def test_zero_direction_is_rejected(self):
        with self.assertRaises(ValueError):
            hq.unit([0, 0, 0])

    def test_wrong_original_asset_is_refused_before_glb_parsing(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)/"wrong.glb"
            path.write_bytes(b"not the licensed original player")
            with self.assertRaisesRegex(ValueError, "exact source16"):
                hq.HandAsset(path)


class OriginalHandSkinRegression(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.player = hq.HandAsset(hq.SOURCE16_PLAYER)
        cls.arms = hq.HandAsset(ROOT/"assets/characters/player_arms.glb", hq.ARMS_SHA256)
        cls.before = cls.player.phone_pose()
        cls.after = cls.player.phone_pose(minimal_thumb=True)
        cls.old_metrics = cls.player.metrics(cls.before)
        cls.new_metrics = cls.player.metrics(cls.after)

    def test_mathematical_reference_reproduces_original_mobile_ci_contacts(self):
        # Original source16 CI phone-close-after-camera.png/json. These are
        # observations, not a new capture; its four views vary by <0.03mm.
        expected = [.00517178513109684, .00146898115053773, .00202401960268617,
                    .000313127879053354, .00122770154848695]
        self.assertEqual(self.old_metrics["selected_vertices"], 459)
        for digit, value in enumerate(expected):
            self.assertLess(abs(self.old_metrics["digits_m"][f"Bip01 R Finger{digit}"]-value), .00003)
        self.assertLess(abs(self.old_metrics["thumb_middle_bend_degrees"]-89.9477062501851), .5)

    def test_reference_exposes_large_root_rotation_and_thenar_compression(self):
        self.assertGreater(self.old_metrics["thumb_root_rest_change_degrees"], 110)
        self.assertEqual(self.old_metrics["thenar_blended_vertices"], 22)
        self.assertLess(self.old_metrics["thenar_minimum_linear_scale"], .57)
        self.assertLess(self.old_metrics["thenar_mean_volume_ratio"], .50)

    def test_candidate_preserves_thumb_tip_target_and_distal_direction(self):
        tip = self.player.by_name["Bip01 R Finger02"]
        np.testing.assert_allclose(self.after[tip][:3, 3], [.044, -.018, -.012], atol=1e-12)
        np.testing.assert_allclose(self.after[tip][:3, 0], [0, -1, 0], atol=1e-12)
        np.testing.assert_allclose(self.after[tip][:3, 3], self.before[tip][:3, 3], atol=1e-12)

    def test_only_the_three_thumb_joint_transforms_change(self):
        allowed = {self.player.by_name["Bip01 R Finger0"+suffix] for suffix in ("", "1", "2")}
        changed = {index for index, (a, b) in enumerate(zip(self.before, self.after))
                   if not np.allclose(a, b, atol=1e-12, rtol=0)}
        self.assertEqual(changed, allowed)
        for digit in range(1, 5):
            self.assertEqual(self.old_metrics["digits_m"][f"Bip01 R Finger{digit}"],
                             self.new_metrics["digits_m"][f"Bip01 R Finger{digit}"])

    def test_candidate_does_not_stretch_either_authored_thumb_segment(self):
        ids = [self.player.by_name["Bip01 R Finger0"+suffix] for suffix in ("", "1", "2")]
        for previous, current in zip(ids, ids[1:]):
            rest = np.linalg.norm(self.player.rest_global[current][:3, 3]-self.player.rest_global[previous][:3, 3])
            posed = np.linalg.norm(self.after[current][:3, 3]-self.after[previous][:3, 3])
            self.assertAlmostEqual(posed, rest, places=12)
        self.assertAlmostEqual(self.new_metrics["thumb_middle_bend_degrees"],
                               self.old_metrics["thumb_middle_bend_degrees"], places=10)

    def test_candidate_keeps_all_five_real_contact_surfaces_and_no_intrusion(self):
        self.assertEqual(len(self.new_metrics["digits_m"]), 5)
        self.assertLess(max(self.new_metrics["digits_m"].values()), .008)
        self.assertEqual(self.new_metrics["screen_intrusions"], 0)
        self.assertEqual(self.new_metrics["deep_case_intrusions"], 0)
        self.assertEqual(self.new_metrics["maximum_case_penetration_m"], 0)

    def test_root_relaxes_and_actual_linear_blend_volume_is_preserved_better(self):
        self.assertLess(self.new_metrics["thumb_root_rest_change_degrees"], 25)
        self.assertGreater(self.new_metrics["thenar_minimum_linear_scale"]-self.old_metrics["thenar_minimum_linear_scale"], .15)
        self.assertGreater(self.new_metrics["thenar_mean_volume_ratio"], .90)
        self.assertGreater(self.new_metrics["thenar_minimum_volume_ratio"], .50)
        self.assertLess(self.new_metrics["thenar_faces_against_blended_normal"],
                        self.old_metrics["thenar_faces_against_blended_normal"])

    def test_existing_joint_clearance_probe_remains_behind_glass(self):
        for digit in range(5):
            for suffix in ("", "1", "2"):
                pose = self.after[self.player.by_name[f"Bip01 R Finger{digit}{suffix}"]]
                self.assertLess((pose[:3, 3]+pose[:3, 0]*.010)[2], -.006)

    def test_full_body_and_first_person_have_the_same_original_hand_skin(self):
        arms_pose = self.arms.phone_pose(minimal_thumb=True)
        arms_metrics = self.arms.metrics(arms_pose)
        self.assertEqual(arms_metrics, self.new_metrics)
        player = self.player.evaluate(self.after)
        arms = self.arms.evaluate(arms_pose)
        self.assertEqual(len(player), len(arms))
        for a, b in zip(player, arms):
            np.testing.assert_array_equal(a["posed"][a["selected"]], b["posed"][b["selected"]])

    def test_pose_does_not_add_scale_or_reflection_to_any_bone(self):
        for index, matrix in enumerate(self.after):
            original = self.before[index][:3, :3]
            change = matrix[:3, :3] @ np.linalg.inv(original)
            np.testing.assert_allclose(change.T @ change, np.eye(3), atol=1e-10)
            self.assertAlmostEqual(np.linalg.det(change), 1.0, places=10)

    def test_current_player_preserves_source16_mesh_and_skin(self):
        current, binary = hq.load_glb(ROOT/"assets/characters/player.glb")
        original = self.player.doc
        for key in ("nodes", "meshes", "skins", "materials"):
            self.assertEqual(current[key], original[key])
        # Compare all referenced streams, including morphs and inverse binds.
        streams = {skin["inverseBindMatrices"] for skin in original["skins"]}
        for mesh in original["meshes"]:
            for primitive in mesh["primitives"]:
                streams.add(primitive["indices"])
                streams.update(primitive["attributes"].values())
                for target in primitive.get("targets", []):
                    streams.update(target.values())
        for index in sorted(streams):
            with self.subTest(accessor=index):
                np.testing.assert_array_equal(hq.read_accessor(current, binary, index),
                                              hq.read_accessor(original, self.player.binary, index))

    def test_asset_and_original_license_are_unmodified(self):
        self.assertEqual(hashlib.sha256(self.player.path.read_bytes()).hexdigest(), hq.PLAYER_SHA256)
        self.assertEqual(hashlib.sha256(self.arms.path.read_bytes()).hexdigest(), hq.ARMS_SHA256)
        self.assertIn("Copyright (c) 2020 Microsoft", self.player.doc["asset"]["copyright"])
        self.assertIn("MIT", self.player.doc["asset"]["copyright"])


if __name__ == "__main__":
    unittest.main()
