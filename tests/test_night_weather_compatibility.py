"""Strict authorized night/weather composition tests, never native art proof."""
import hashlib
import importlib.util
from pathlib import Path
import shutil
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('night_weather_star', ROOT / 'tools/night_sky_quality_probe.py')
STAR = importlib.util.module_from_spec(SPEC); SPEC.loader.exec_module(STAR)
SPEC = importlib.util.spec_from_file_location('night_weather_deband', ROOT / 'tools/night_sky_quality_deband_probe.py')
DEBAND = importlib.util.module_from_spec(SPEC); SPEC.loader.exec_module(DEBAND)


class ExactNightWeatherCompatibility(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.current = (ROOT / 'shaders/lake_sky.gdshaderinc').read_text()
        cls.c670 = (ROOT / 'qa/fixtures/weather_fog_c670/lake_sky.gdshaderinc').read_text()

    def rejected(self, value):
        self.assertNotEqual(value, self.current)
        with self.assertRaisesRegex(ValueError, 'Weather'):
            STAR.normalize_authorized_weather(value)

    def test_original_source16_stars_only_and_c670_are_not_rewritten(self):
        for path in ('qa/night_sky_quality_before.gdshaderinc', 'qa/night_sky_quality_stars_only.gdshaderinc',
                     'qa/fixtures/weather_fog_c670/lake_sky.gdshaderinc'):
            source = (ROOT / path).read_text()
            self.assertEqual(STAR.normalize_authorized_weather(source), source)

    def test_exact_two_literal_reversals_reproduce_the_complete_c670_bytes(self):
        self.assertEqual(STAR.normalize_authorized_weather(self.current), self.c670)
        self.assertEqual(hashlib.sha256(self.c670.encode()).hexdigest(), STAR.WEATHER_NORMALIZED_C670_SHA256)

    def test_both_existing_original_source_guards_accept_only_reviewed_composition(self):
        for module in (STAR, DEBAND):
            self.assertEqual([c['test'] for c in module.source_checks() if not c['passed']], [])

    def test_uniform_default_type_name_and_component_changes_fail(self):
        for old, new in [('weather_haze = vec4(0.0)', 'weather_haze = vec4(0.01)'),
                         ('uniform vec4 weather_haze', 'uniform vec3 weather_haze'),
                         ('weather_haze.rgb', 'weather_haze.gbr'),
                         ('weather_haze.a', 'weather_haze.r'),
                         ('weather_haze', 'weather_hazex')]:
            with self.subTest(change=new): self.rejected(self.current.replace(old, new))

    def test_missing_or_duplicate_uniform_and_return_fail(self):
        for value in [self.current.replace(STAR.WEATHER_UNIFORM_BLOCK, ''),
                      self.current.replace(STAR.WEATHER_NEW_RETURN, STAR.WEATHER_OLD_RETURN),
                      self.current.replace(STAR.WEATHER_UNIFORM_BLOCK, STAR.WEATHER_UNIFORM_BLOCK * 2),
                      self.current.replace(STAR.WEATHER_NEW_RETURN, STAR.WEATHER_NEW_RETURN * 2)]:
            self.rejected(value)

    def test_unchanged_token_counts_cannot_mask_a_moon_cloud_star_change(self):
        for old, new in [('NIGHT_STAR_GRID = 128.0', 'NIGHT_STAR_GRID = 64.0'),
                         ('0.76, 0.84, 1.0', '0.75, 0.84, 1.0'),
                         ('(2.0 / 1023.0)', '(2.1 / 1023.0)')]:
            with self.subTest(change=old): self.rejected(self.current.replace(old, new))

    def test_new_uniform_helper_or_lookup_is_not_generically_stripped(self):
        for extra in ['\nuniform float extra = 0.0;\n',
                      '\nvec3 extra_helper(vec3 ray) { return vec3(1.0); }\n',
                      '\nvec3 extra_helper(vec3 ray) { return textureLod(field, vec2(0.0), 0.0).rgb; }\n']:
            self.rejected(self.current + extra)

    def test_even_an_unreviewed_comment_or_spacing_change_requires_new_exact_identity(self):
        self.rejected(self.current + '\n// unreviewed follow-up\n')
        self.rejected(self.current.replace('weather_haze.rgb, weather_haze.a', 'weather_haze.rgb,  weather_haze.a'))

    def test_normalization_does_not_change_the_raw_prepared_reflection_safety_checks(self):
        for name in ('night_star_light', 'lit_sky_filtered', 'lit_sky_prepared'):
            self.assertNotIn('dFdx(', STAR.body(self.current, name))
            self.assertNotIn('night_quantization_dither(', STAR.body(self.current, name))
        altered = self.current.replace('    return mix(color, weather_haze.rgb, weather_haze.a);',
                                       '    return mix(color + dFdx(ray), weather_haze.rgb, weather_haze.a);')
        self.rejected(altered)

    def test_immutable_before_fixture_tampering_still_fails_original_guard(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            names = set(STAR.UNCHANGED) | {'shaders/lake_sky.gdshaderinc',
                'qa/night_sky_quality_before.gdshaderinc', 'qa/night_sky_quality_stars_only.gdshaderinc'}
            for name in names:
                target = root / name; target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(ROOT / name, target)
            for module, name, label in [(STAR, 'qa/night_sky_quality_before.gdshaderinc', 'before include is exact source16'),
                                      (DEBAND, 'qa/night_sky_quality_stars_only.gdshaderinc', 'star-only before is exact accepted97e6 source')]:
                path = root / name; path.write_text(path.read_text() + '\n')
                checks = module.source_checks(root)
                self.assertTrue(any(row['test'] == label and not row['passed'] for row in checks))


if __name__ == '__main__':
    unittest.main()
