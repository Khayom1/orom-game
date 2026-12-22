"""Quantization-bound/static guards; never substitutes for actual Mobile frames."""
import importlib.util
import math
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('deband_evidence', ROOT / 'tools/night_sky_quality_deband_probe.py')
Q = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(Q)


class NightDebandTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.distribution = Q.distribution()

    def test_source_guard_preserves_accepted_star_cloud_moon_and_water_helpers(self):
        self.assertEqual([c['test'] for c in Q.source_checks() if not c['passed']], [])

    def test_half_bin_is_the_actual_mobile_scene_linear_quantization_bound(self):
        self.assertEqual(Q.HALF_BIN * .5, .5 / 1023)
        self.assertGreaterEqual(self.distribution['minimum'], -Q.HALF_BIN)
        self.assertLessEqual(self.distribution['maximum'], Q.HALF_BIN)

    def test_dense_raster_noise_has_near_zero_mean_without_exposure_offset(self):
        self.assertLess(abs(self.distribution['mean']), 5e-6)
        ratio = self.distribution['variance'] / self.distribution['expected_uniform_variance']
        self.assertLess(abs(ratio - 1), .015)

    def test_stable_pixel_results_and_full_32bit_wrap_are_explicit(self):
        expected = {
            (0, 0): -0.0003490482613925639,
            (1279, 719): -0.0005190901476314097,
            (17, 13): 0.00032637600989405115,
        }
        # These literal vectors are regenerated only after independent integer
        # arithmetic review, never from rendering results to satisfy a gate.
        for point, value in expected.items():
            self.assertAlmostEqual(Q.pixel_noise(*point), value, places=15)

    def test_noninteger_or_invalid_raster_coordinates_are_not_fixture_evidence(self):
        for point in ((True, 0), (-1, 0), (1.5, 0), (0, float('nan'))):
            with self.assertRaises(ValueError):
                Q.pixel_noise(*point)

    def test_official_curve_predicts_the_observed_dark_quantization_steps(self):
        self.assertEqual([Q.filmic_srgb_level(n) for n in range(16)],
                         [0, 8, 15, 21, 26, 30, 34, 37, 40, 43, 46, 49, 52, 54, 57, 59])

    def test_dithered_quantization_recovers_fractional_constant_levels_without_mean_bias(self):
        noise = [Q.pixel_noise(x, y) for y in range(96) for x in range(192)]
        step = 2.0 / 1023.0
        for level in (.82, 2.25, 8.51, 16.88):
            true_value = level * step
            quantized = [math.floor((true_value + n) / step + .5) * step for n in noise]
            self.assertLess(abs(math.fsum(quantized) / len(quantized) - true_value), 1.5e-5)
            self.assertLessEqual(max(abs(v - true_value) for v in quantized), step)

    def test_legal_pixel_caller_is_the_only_permitted_panorama_change(self):
        source = (ROOT / 'shaders/panorama.gdshader').read_text()
        explicit = 'lit_sky(EYEDIR, vec3(FRAGCOORD.xy, 0.0), false)'
        original = 'lit_sky(EYEDIR, vec3(0.0), false)'
        self.assertEqual(source.count(explicit), 1)
        self.assertTrue(Q.STAR.panorama_contract(source))
        self.assertTrue(Q.STAR.panorama_contract(source.replace(explicit, original)))
        for altered in [source.replace('FRAGCOORD.xy', 'FRAGCOORD.yx'),
                        source.replace('* 0.45', '* 0.46'), source + explicit]:
            self.assertFalse(Q.STAR.panorama_contract(altered))
        helper = Q.STAR.body((ROOT / 'shaders/lake_sky.gdshaderinc').read_text(), 'lit_sky')
        self.assertNotIn('FRAGCOORD', helper)
        self.assertIn('night_quantization_dither(screen_pixel.xy)', helper)
        water = (ROOT / 'shaders/water.gdshader').read_text()
        normalized = Q.STAR.normalize_authorized_water_air(water)
        self.assertEqual(Q.STAR.hashlib.sha256(normalized.encode()).hexdigest(),
                         Q.STAR.UNCHANGED['shaders/water.gdshader'])
        self.assertFalse(Q.STAR.water_caller_contract(water + '\n// unreviewed\n'))

    def test_star_seed_source_remains_independent_of_screen_dither(self):
        source = (ROOT / 'shaders/lake_sky.gdshaderinc').read_text()
        self.assertNotIn('FRAGCOORD', Q.STAR.body(source, 'night_star_light'))
        self.assertNotIn('night_quantization_dither', Q.STAR.body(source, 'night_star_light'))


if __name__ == '__main__':
    unittest.main()
