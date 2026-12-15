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


class NightRenderCompositionContracts(unittest.TestCase):
    ORIGINAL_CHECK_LINES = {'qa/night_sky_quality_capture.gd': ['return check("actual terrain/content finishes before the frozen '
                                         'comparison",true,loading)',
                                         'return check("actual terrain/content finishes before the frozen '
                                         'comparison",false,game.world_stream.diagnostics())',
                                         'check(label+" reaches stable actual rendered pixels",ready,settling)',
                                         'if not check(label+" saves the actual '
                                         'framebuffer",image.save_png(path)==OK):return {}',
                                         'check(label+" retains identical camera climate lights and '
                                         'exposure",state==optical(),state)',
                                         'check(label+" retains geometry draw calls and texture/buffer '
                                         'allocations",before.row.draw_calls==after.row.draw_calls and '
                                         'before.row.primitives==after.row.primitives and '
                                         'before.row.texture_bytes==after.row.texture_bytes and '
                                         'before.row.buffer_bytes==after.row.buffer_bytes,{"before":before.row,"after":after.row})',
                                         'if label=="day":check("daylight render remains '
                                         'unchanged",bool(delta.valid) and delta.maximum_channel_delta<=1,delta)',
                                         'elif label in ["coast-night","moon-night"]:check(label+" has an actual '
                                         'visible star-field change",bool(delta.valid) and '
                                         'delta.changed_channels>0,delta)',
                                         'check("night lake reflection remains unchanged at actual clear water '
                                         'rays",water.unobstructed_lake_samples>100 and '
                                         'water.maximum_channel_delta<=1.01,water)',
                                         'if not check("actual Mobile rendering '
                                         'required",RenderingServer.get_current_rendering_method()=="mobile" and '
                                         'DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name()):quit(2);return',
                                         'if not check("before include is the exact source16 '
                                         'file",source_before["qa/night_sky_quality_before.gdshaderinc"]==BASELINE_INCLUDE_SHA):quit(2);return',
                                         'if not check("all declared shader/game/asset bytes are '
                                         'present",source_before.values().all(func(value):return '
                                         'str(value).length()==64) and '
                                         'asset_before.values().all(func(value):return '
                                         'str(value).length()==64)):quit(2);return',
                                         'check("frozen scene retains real static collision for the lake '
                                         'witness",static_bodies>100,static_bodies)',
                                         'check("native audio playbacks retire before scene '
                                         'shutdown",audio.playbacks_retired(),{"playbacks":retiring,"elapsed_ms":Time.get_ticks_msec()-retire_begin})',
                                         'check("all declared source/asset bytes are unchanged during '
                                         'comparison",source_unchanged)',
                                         'check("all five actual matched scenarios '
                                         'completed",pairs.size()==5,pairs.size())'],
     'qa/night_sky_quality_deband_capture.gd': ['return check("actual terrain/content finishes before the frozen '
                                                'comparison",true,loading)',
                                                'return check("actual terrain/content finishes before the frozen '
                                                'comparison",false,game.world_stream.diagnostics())',
                                                'check(label+" reaches stable actual rendered '
                                                'pixels",ready,settling)',
                                                'if not check(label+" saves the actual '
                                                'framebuffer",image.save_png(path)==OK):return {}',
                                                'check(phase+" clear-night sample keeps60 finite actual intervals '
                                                'and identical view",intervals.size()==60 and '
                                                'intervals.all(func(v):return is_finite(v) and v>0.0) and '
                                                'state==optical(),row)',
                                                'check(label+" retains identical camera climate lights and '
                                                'exposure",state==optical(),state)',
                                                'check(label+" retains geometry draw calls and texture/buffer '
                                                'allocations",before.row.draw_calls==after.row.draw_calls and '
                                                'before.row.primitives==after.row.primitives and '
                                                'before.row.texture_bytes==after.row.texture_bytes and '
                                                'before.row.buffer_bytes==after.row.buffer_bytes,{"before":before.row,"after":after.row})',
                                                'if label=="day":check("daylight render remains '
                                                'unchanged",bool(delta.valid) and '
                                                'delta.maximum_channel_delta<=1,delta)',
                                                'elif label in ["coast-night","moon-night"]:check(label+" has an '
                                                'actual visible quantization-dither change",bool(delta.valid) and '
                                                'delta.changed_channels>0,delta)',
                                                'check(label+" keeps bounded grain without a mean brightness '
                                                'shift",bool(delta.valid) and delta.maximum_channel_delta<=9 and '
                                                'delta.maximum_mean_rgb_delta<=1.0 and '
                                                'absf(delta.mean_luma_delta)<=1.0,delta)',
                                                'check("night lake reflection remains unchanged at actual clear '
                                                'water rays",water.unobstructed_lake_samples>100 and '
                                                'water.maximum_channel_delta<=1.01,water)',
                                                'if not check("actual Mobile rendering '
                                                'required",RenderingServer.get_current_rendering_method()=="mobile" '
                                                'and '
                                                'DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name()):quit(2);return',
                                                'if not check("before include is the exact accepted97e6 star-only '
                                                'file",source_before["qa/night_sky_quality_stars_only.gdshaderinc"]==BASELINE_INCLUDE_SHA):quit(2);return',
                                                'if not check("all declared shader/game/asset bytes are '
                                                'present",source_before.values().all(func(value):return '
                                                'str(value).length()==64) and '
                                                'asset_before.values().all(func(value):return '
                                                'str(value).length()==64)):quit(2);return',
                                                'if not check("only the legal sky entry point supplies explicit '
                                                'screen pixels",panorama_source.count(pixel_call)==1):await '
                                                'finish();return',
                                                'if not check("before panorama caller is byte-exact accepted97e6 '
                                                'source",baseline_panorama.sha256_text()==BASELINE_PANORAMA_SHA):await '
                                                'finish();return',
                                                'check("frozen scene retains real static collision for the lake '
                                                'witness",static_bodies>100,static_bodies)',
                                                'check("bounded real camera motion records all24 actual '
                                                'framebuffers",motion.size()==24,{"frames":motion.size(),"maximum_yaw_degrees":1.25,"scope":"Staged '
                                                'camera-only sweep, actual monotonic draw intervals; not physical '
                                                'player input or performance evidence."})',
                                                'check("motion keeps camera origin fixed and preserves both sweep '
                                                'directions",motion.size()==24 and motion.all(func(row):return '
                                                'Vector3(row.camera_origin[0],row.camera_origin[1],row.camera_origin[2]).distance_to(base.origin)<.00001 '
                                                'and absf(row.yaw_radians)<=deg_to_rad(1.25001)) and '
                                                'motion[5].yaw_radians>0.0 and motion[17].yaw_radians<0.0)',
                                                'check("same returned camera has no time-dependent dither '
                                                'flicker",delta.valid and delta.maximum_channel_delta==0,delta)',
                                                'check("native audio playbacks retire before scene '
                                                'shutdown",audio.playbacks_retired(),{"playbacks":retiring,"elapsed_ms":Time.get_ticks_msec()-retire_begin})',
                                                'check("all declared source/asset bytes are unchanged during '
                                                'comparison",source_unchanged)',
                                                'check("all five actual matched scenarios '
                                                'completed",pairs.size()==5,pairs.size())',
                                                'check("both bounded post-warm timing samples '
                                                'completed",measurements.size()==2,measurements.size())']}

    def test_every_original_night_and_deband_acceptance_check_is_retained_verbatim(self):
        for relative, lines in self.ORIGINAL_CHECK_LINES.items():
            current = (ROOT / relative).read_text()
            for line in lines:
                with self.subTest(path=relative, check=line): self.assertIn(line, current)

    def test_only_two_known_raw_references_reconstruct_the_complete_composed_digests(self):
        pairs = {
            'qa/night_sky_quality_before.gdshaderinc': '95b1ab7ec7b3fd1c045b7060bcf1d8f69fae30e0de6d16dbe5e7bf8ab68c07e5',
            'qa/night_sky_quality_stars_only.gdshaderinc': 'b1f79e5831a5b829f03283752764290bdb01aadde4bcae96631a80732019bf01',
        }
        helper = (ROOT / 'qa/night_weather_composition.gd').read_text()
        anchor = 'uniform float mist = 0.0;\n'
        for relative, expected in pairs.items():
            raw = (ROOT / relative).read_text()
            self.assertEqual(raw.count(anchor), 1)
            self.assertEqual(raw.count(STAR.WEATHER_OLD_RETURN), 1)
            composed = raw.replace(anchor, anchor + STAR.WEATHER_UNIFORM_BLOCK).replace(STAR.WEATHER_OLD_RETURN, STAR.WEATHER_NEW_RETURN)
            self.assertEqual(hashlib.sha256(composed.encode()).hexdigest(), expected)
            self.assertIn(expected, helper)
            self.assertIn(hashlib.sha256(raw.encode()).hexdigest(), helper)
            self.assertEqual(composed.replace(STAR.WEATHER_UNIFORM_BLOCK, '').replace(STAR.WEATHER_NEW_RETURN, STAR.WEATHER_OLD_RETURN), raw)

    def test_both_actual_render_observers_bind_shared_composition_and_material_parity(self):
        for relative in self.ORIGINAL_CHECK_LINES:
            source = (ROOT / relative).read_text()
            for required in ['res://qa/night_weather_composition.gd', 'qa/night_weather_composition_test.gd',
                             'Weather.compose(', 'Weather.restore(', 'Weather.observe(',
                             'before_weather==after_weather and bool(before_weather.valid)',
                             '"weather_composition":Weather.metadata(weather_composition)']:
                self.assertIn(required, source)
            self.assertNotIn('weather_haze", Vector4.ZERO', source)
            self.assertNotIn('weather_haze",Vector4.ZERO', source)
            self.assertIn('if not variant(false):return false', source)
            self.assertIn('if not variant(true):return false', source)


if __name__ == '__main__':
    unittest.main()
