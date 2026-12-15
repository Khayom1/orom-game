#!/usr/bin/env python3
"""Bounded source and analytic star checks; no renderer or visual acceptance."""
import importlib.util
import math
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('night_quality', ROOT / 'tools/night_sky_quality_probe.py')
Q = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(Q)


class NightSkyQualityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.field = Q.field_evidence()
        cls.new = (ROOT / 'shaders/lake_sky.gdshaderinc').read_text()

    def test_original_field_and_protected_lighting_functions_unchanged(self):
        failures = [row['test'] for row in Q.source_checks() if not row['passed']]
        self.assertEqual(failures, [])

    def test_static_fixture_is_exact_source16(self):
        self.assertEqual(Q.digest(ROOT / 'qa/night_sky_quality_before.gdshaderinc'), Q.BASELINE_SHADER_SHA256)

    def test_prepared_reflection_call_graph_has_no_derivatives_or_implicit_texture(self):
        import re
        for name in ('night_star_light', 'lit_sky_filtered', 'lit_sky_prepared'):
            value = re.sub(r'//[^\n]*', '', Q.body(self.new, name))
            self.assertIsNone(re.search(r'\b(dFdx|dFdy|fwidth|texture)\s*\(', value), name)

    def test_original_texture_has_actual_uniform_grain_not_authored_star_shapes(self):
        histogram = self.field['blue_histogram']
        self.assertEqual(len(histogram), 256)
        self.assertEqual(sum(histogram), 512*512)
        self.assertEqual(self.field['old_above_0_898_texels'], 27307)

    def test_sparse_nonempty_upper_hemisphere_with_visible_magnitude_range(self):
        self.assertGreater(self.field['new_seed_candidates_upper_hemisphere'], 700)
        self.assertLess(self.field['new_seed_candidates_upper_hemisphere'], 1800)
        self.assertLess(self.field['magnitude_median_linear'], .16)
        self.assertGreater(self.field['magnitude_max_linear'], .5)

    def test_directions_are_finite_unit_vectors_without_pole_division(self):
        for row in self.field['selected']:
            self.assertTrue(all(math.isfinite(v) for v in row['direction']))
            self.assertAlmostEqual(sum(v*v for v in row['direction']), 1.0, places=12)

    def test_centres_stay_inside_their_own_face_and_away_from_hard_cell_edges(self):
        for row in self.field['selected']:
            x, y, face = row['cell']
            values = Q.mixed_values(x, y, face)
            self.assertTrue(all(.22 <= .22 + .56*v <= .78 for v in values[:2]))
            axis = face // 2
            self.assertEqual(max(range(3), key=lambda i: abs(row['direction'][i])), axis)

    def test_seed_is_independent_of_time_camera_and_resolution(self):
        star = Q.body(self.new, 'night_star_light')
        for token in ('TIME', 'CAMERA_POSITION_WORLD', 'SCREEN_UV', 'drift'):
            self.assertNotIn(token, star)

    def test_pixel_footprint_softens_peaks_without_changing_integrated_light(self):
        radius = .0005
        previous = 2.0
        expected_energy = math.pi * radius * radius / 1.8
        for footprint in (0, .0005, .001, .002, .004):
            peak = Q.analytic_profile(radius, footprint, 0)
            self.assertLess(peak, previous)
            previous = peak
            variance = radius*radius + max(footprint*footprint, 1e-10)*.22
            integral = peak * math.pi * variance / 1.8
            self.assertAlmostEqual(integral/expected_energy, 1.0, places=12)

    def test_profile_is_round_nonnegative_and_decreases_with_angular_distance(self):
        radius, footprint = .0006, .0012
        previous = 2.0
        for distance in (0, .0002, .0005, .001, .002, .004):
            value = Q.analytic_profile(radius, footprint, distance)
            self.assertGreaterEqual(value, 0)
            self.assertLessEqual(value, 1)
            self.assertLess(value, previous)
            previous = value
        self.assertEqual(Q.analytic_profile(radius, footprint, math.hypot(.0003, .0004)),
                         Q.analytic_profile(radius, footprint, math.hypot(-.0004, .0003)))

    def test_invalid_angular_values_are_not_accepted_as_quality_evidence(self):
        for values in ((0, .001, 0), (-1, 0, 0), (.0005, -1, 0), (.0005, 0, -1), (.0005, float('nan'), 0)):
            with self.assertRaises(ValueError):
                Q.analytic_profile(*values)

    def test_one_existing_texture_fetch_and_bounded_subdegree_point_radii(self):
        self.assertEqual(Q.body(self.new, 'night_star_light').count('textureLod('), 1)
        for row in self.field['selected']:
            self.assertGreaterEqual(row['radius_radians'], .00032)
            self.assertLessEqual(row['radius_radians'], .00070)
            self.assertLessEqual(row['magnitude_linear'], .56)


if __name__ == '__main__':
    unittest.main()
