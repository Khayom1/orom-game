"""Synthetic admission/math fixtures only; these tests never render a scene."""
import copy
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import tempfile
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('water_air_fixture', ROOT / 'tools/test_water_air_quality.py')
AIR = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AIR)


class WaterAirSourceTests(unittest.TestCase):
    def test_exact_five_line_replacement_recovers_every_original_water_byte(self):
        before = (ROOT / AIR.FOG.FIXTURES / 'water.gdshader').read_text()
        after = (ROOT / 'shaders/water.gdshader').read_text()
        self.assertEqual(AIR.STAR.normalize_authorized_water_air(after), before)
        self.assertEqual(AIR.STAR.normalize_authorized_water_air(before), before)
        self.assertEqual(len(AIR.source_checks()), 9)

    def test_unapproved_coefficient_color_enable_threshold_or_extra_exp_is_rejected(self):
        after = (ROOT / 'shaders/water.gdshader').read_text()
        for a, b in (('mist * 0.071', 'mist * 0.061'), ('rain * 0.012', 'rain * 0.011'),
                     ('weather_haze.a > 0.0', 'weather_haze.a > 0.01'),
                     ('weather_haze.rgb, weather_air', 'lake_horizon(), weather_air'),
                     ('float clear_air', 'float extra = exp(-1.0);\n    float clear_air'),
                     ('smoothstep(95.0, 205.0', 'smoothstep(90.0, 205.0'),
                     ('VERTEX.y += swell', 'VERTEX.y += 0.1 + swell')):
            value = after.replace(a, b)
            self.assertNotEqual(value, after)
            with self.subTest(a=a), self.assertRaises(ValueError): AIR.STAR.normalize_authorized_water_air(value)

    def test_clear_guard_cannot_be_widened_to_hide_thin_mist_or_rain(self):
        after = (ROOT / 'shaders/water.gdshader').read_text()
        for old, new in (('mist == 0.0', 'mist <= 0.01'),
                         ('rain == 0.0', 'rain <= 0.01'),
                         ('mist == 0.0 && rain == 0.0', 'weather_haze.a <= 0.0')):
            with self.subTest(condition=new), self.assertRaises(ValueError):
                AIR.STAR.normalize_authorized_water_air(after.replace(old, new))

    def test_active_thin_weather_is_never_relabelled_as_disabled_or_clear(self):
        for distance in (0.01, 25.0, 95.0, 150.0, 205.0, 850.0, 1200.0):
            clear = AIR.prediction(AIR.COLORS[0], distance, 0, 0, 0)
            for mist, rain in ((1e-7, 0), (0, 1e-7), (1e-7, 1e-7), (.37, .02)):
                with self.subTest(distance=distance, mist=mist, rain=rain):
                    self.assertNotEqual(clear, AIR.prediction(AIR.COLORS[0], distance, mist, rain, 1e-9))
                    self.assertEqual(clear, AIR.prediction(AIR.COLORS[0], distance, mist, rain, 0))

    def test_missing_duplicate_or_unknown_comment_cannot_hide_in_normalization(self):
        after = (ROOT / 'shaders/water.gdshader').read_text()
        for value in (after.replace(AIR.STAR.WATER_AIR_AFTER, ''),
                      after.replace(AIR.STAR.WATER_AIR_AFTER, AIR.STAR.WATER_AIR_AFTER * 2), after + '\n// unknown\n'):
            with self.assertRaises(ValueError): AIR.STAR.normalize_authorized_water_air(value)

    def test_no_new_uniform_texture_draw_or_geometry_is_part_of_the_patch(self):
        before = (ROOT / AIR.FOG.FIXTURES / 'water.gdshader').read_text()
        after = (ROOT / 'shaders/water.gdshader').read_text()
        for token in ('uniform ', 'texture(', 'textureLod(', 'dFdx(', 'dFdy(', 'fwidth(', 'discard'):
            self.assertEqual(after.count(token), before.count(token), token)
        self.assertEqual(AIR.STAR.body(after, 'vertex'), AIR.STAR.body(before, 'vertex'))
        self.assertEqual(AIR.FOG.uniform_buffer_contract()['sizes']['exact_delta'], 48)

    def test_weather_alpha_is_only_an_enabled_state(self):
        for distance in AIR.DISTANCES:
            values = [AIR.prediction(AIR.COLORS[0], distance, .002, 0, alpha) for alpha in (1e-9, .0001, .2, 1.)]
            self.assertTrue(all(v == values[0] for v in values))
            self.assertEqual(AIR.prediction(AIR.COLORS[0], distance, .37, .8, 0), AIR.prediction(AIR.COLORS[0], distance, 0, 0, 0))

    def test_weather_limit_is_continuous_at_zero_without_changing_clear_air(self):
        for distance in AIR.DISTANCES:
            clear = AIR.prediction(AIR.COLORS[0], distance, 0, 0, 0)
            self.assertEqual(clear, AIR.prediction(AIR.COLORS[0], distance, 0, 0, 0, False))
            errors = [max(abs(a - b) for a, b in zip(clear, AIR.prediction(AIR.COLORS[0], distance, mist, 0, 1)))
                      for mist in (1e-3, 1e-5, 1e-7, 1e-9)]
            self.assertTrue(all(a > b for a, b in zip(errors, errors[1:])))
            self.assertLess(errors[-1], 1e-8)

    def test_exact_current_and_original_water_callers_are_both_pinned_for_night(self):
        helper = (ROOT / 'qa/night_weather_composition.gd').read_text()
        self.assertIn(AIR.STAR.WATER_AIR_SHA256, helper)
        self.assertIn(AIR.STAR.UNCHANGED['shaders/water.gdshader'], helper)
        self.assertIn('caller.sha256_text() not in CALLER_SHAS', helper)


class WaterAirEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='water-air-fixture-')
        self.root = Path(self.tmp.name); self.output = self.root / 'build/water-air/fixture'; self.output.mkdir(parents=True)

    def tearDown(self): self.tmp.cleanup()

    def report_header(self):
        return {'passed': True, 'source_unchanged': True, 'checks': [{'test': 'synthetic admission fixture, not native proof', 'passed': True}],
                'renderer': 'mobile', 'display_server': 'X11'}

    def save(self, image, filename):
        path = self.output / filename; image.save(path)
        return {'file': 'res://' + path.relative_to(self.root).as_posix(), 'sha256': AIR.sha(path), 'image_size': list(image.size)}

    def calibration_fixture(self):
        report = self.report_header()
        report.update(camera={'fov': 45., 'keep_height': True, 'identity_transform': True},
            production_source_pair={'valid': True, 'before_sha256': AIR.STAR.UNCHANGED['shaders/water.gdshader'],
                'after_sha256': AIR.STAR.WATER_AIR_SHA256,
                'before_block_sha256': hashlib.sha256(AIR.STAR.WATER_AIR_BEFORE.encode()).hexdigest(),
                'after_block_sha256': hashlib.sha256(AIR.STAR.WATER_AIR_AFTER.encode()).hexdigest()}, rows=[])
        for distance in AIR.DISTANCES:
            for name, (candidate, mist, rain, alpha) in AIR.CASES.items():
                image = Image.new('RGB', (512, 256), (1, 2, 3)); samples = []
                for index, body in enumerate(AIR.COLORS):
                    sign = -1 if index == 0 else 1
                    origin = [sign * math.sin(math.radians(10)) * distance, 0., -math.cos(math.radians(10)) * distance]
                    x = round(256 + sign * math.tan(math.radians(10)) * 128 / math.tan(math.radians(45) / 2)); y = 128
                    pixels, distances = [], []
                    for dy in range(-1, 2):
                        for dx in range(-1, 2):
                            slope = math.tan(math.radians(45) / 2) / 128
                            ray_d = -origin[2] * math.sqrt(1 + ((x + dx + .5 - 256) * slope) ** 2 + ((y + dy + .5 - 128) * slope) ** 2)
                            value = AIR.prediction(body, ray_d, mist, rain, alpha, candidate)
                            encoded = tuple(round(AIR.FOG.linear_to_srgb(c) * 255) for c in value)
                            image.putpixel((x + dx, y + dy), encoded)
                            pixels.append([c / 255 for c in encoded]); distances.append(ray_d)
                    samples.append({'plate': index, 'pixel': [x, y], 'pixels_srgb': pixels,
                        'pixel_distances_m': distances, 'actual_distance_m': distance, 'plate_origin': origin,
                        'declared_linear_albedo': list(body)})
                label = f'{distance}-{name}'
                row = self.save(image, label + '.png')
                raw_sha = hashlib.sha256(image.tobytes()).hexdigest()
                row.update(id=label, distance_m=distance, weather={'id': name, 'candidate': candidate, 'mist': mist, 'rain': rain, 'alpha': alpha},
                    known_horizon_linear=list(AIR.HORIZON), known_haze_linear=list(AIR.HAZE), fog_enabled=False,
                    sky_resource=False, tonemap=0, exposure=1, settled=True,
                    production_block_sha256=hashlib.sha256((AIR.STAR.WATER_AIR_AFTER if candidate else AIR.STAR.WATER_AIR_BEFORE).encode()).hexdigest(),
                    samples=samples, draws=[{'draw': i + 1, 'wall_ms': i * 10, 'stable_streak': i, 'pixel_sha256': raw_sha} for i in range(8)])
                report['rows'].append(row)
        return report

    def rewrite_pixels(self, row, transform):
        path = self.root / row['file'][6:]
        with Image.open(path) as opened: image = opened.copy()
        for sample in row['samples']:
            x, y = sample['pixel']; values = []
            for dy in range(-1, 2):
                for dx in range(-1, 2):
                    old = image.getpixel((x + dx, y + dy)); value = tuple(transform(c) for c in old)
                    image.putpixel((x + dx, y + dy), value); values.append([c / 255 for c in value])
            sample['pixels_srgb'] = values
        image.save(path); row['sha256'] = AIR.sha(path)
        raw = hashlib.sha256(image.tobytes()).hexdigest()
        for draw in row['draws']: draw['pixel_sha256'] = raw

    def test_independent_actual_png_distance_and_color_fixture_passes(self):
        result = AIR.verify_calibration(self.calibration_fixture(), self.root, self.output)
        self.assertTrue(result['passed']); self.assertEqual(result['cases'], 32)

    def test_missing_duplicate_or_relabelled_case_is_rejected(self):
        report = self.calibration_fixture()
        for change in ('missing', 'duplicate', 'relabel'):
            row = copy.deepcopy(report)
            if change == 'missing': row['rows'].pop()
            elif change == 'duplicate': row['rows'].append(copy.deepcopy(row['rows'][0]))
            else: row['rows'][0]['id'] = 'unknown'
            with self.subTest(change=change), self.assertRaises(ValueError): AIR.verify_calibration(row, self.root, self.output)

    def test_gamma_or_wrong_weather_color_fails_even_with_consistent_png_hash_and_samples(self):
        report = self.calibration_fixture()
        row = next(r for r in report['rows'] if r['id'] == '95-mist-dense')
        self.rewrite_pixels(row, lambda c: round(c * .7))
        with self.assertRaisesRegex(ValueError, 'transmission/color'): AIR.verify_calibration(report, self.root, self.output)

    def test_changed_pixel_distance_cannot_substitute_for_known_projection(self):
        report = self.calibration_fixture(); report['rows'][0]['samples'][0]['pixel_distances_m'][4] += .1
        with self.assertRaisesRegex(ValueError, 'projection/plane'): AIR.verify_calibration(report, self.root, self.output)

    def test_changed_physical_plate_position_or_fov_is_rejected(self):
        report = self.calibration_fixture()
        for kind in ('origin', 'distance', 'fov'):
            bad = copy.deepcopy(report)
            if kind == 'origin': bad['rows'][0]['samples'][0]['plate_origin'][0] += .1
            elif kind == 'distance': bad['rows'][0]['samples'][0]['actual_distance_m'] += 1
            else: bad['camera']['fov'] = 55
            with self.subTest(kind=kind), self.assertRaises(ValueError): AIR.verify_calibration(bad, self.root, self.output)

    def test_summary_flags_cannot_replace_original_pixels_or_stable_tail(self):
        report = self.calibration_fixture()
        for kind in ('samples', 'hash', 'tail'):
            bad = copy.deepcopy(report)
            if kind == 'samples': bad['rows'][0]['samples'][0]['pixels_srgb'][0][0] = 1
            elif kind == 'hash': bad['rows'][0]['sha256'] = 'a' * 64
            else: bad['rows'][0]['draws'][-1]['pixel_sha256'] = 'b' * 64
            with self.subTest(kind=kind), self.assertRaises(ValueError): AIR.verify_calibration(bad, self.root, self.output)

    def test_disabled_or_alpha_scaled_weather_cannot_pass(self):
        report = self.calibration_fixture()
        row = next(r for r in report['rows'] if r['id'] == '205-disabled')
        self.rewrite_pixels(row, lambda c: max(0, c - 1))
        with self.assertRaises(ValueError): AIR.verify_calibration(report, self.root, self.output)

    def test_unmodelled_engine_fog_exposure_or_source_change_is_rejected(self):
        report = self.calibration_fixture()
        for field, value in (('fog_enabled', True), ('exposure', 1.04), ('sky_resource', True), ('tonemap', 2), ('production_block_sha256', 'a' * 64)):
            bad = copy.deepcopy(report); bad['rows'][0][field] = value
            with self.subTest(field=field), self.assertRaises(ValueError): AIR.verify_calibration(bad, self.root, self.output)

    def profile_fixture(self):
        report = self.report_header(); report.update(resolution=[1280, 720], engine_max_fps=0,
            before_water_sha256=AIR.STAR.UNCHANGED['shaders/water.gdshader'], after_water_sha256=AIR.STAR.WATER_AIR_SHA256, passes=[])
        start_us, start_draw = 100, 0
        for view in ('shore-fog', 'continuation-fog'):
            for i in range(4):
                candidate = i in (1, 2)
                photo = self.save(Image.new('RGB', (1280, 720), (30, 50, 70) if candidate else (20, 40, 60)), f'{view}-{i}.png')
                photo['settling'] = {'ready': True, 'actual_draws': 24, 'stable_consecutive': 12}
                intervals = [20000 + (j % 4) * 100 for j in range(60)]
                report['passes'].append({'view': view, 'pass': i, 'candidate': candidate, 'fixed_fps': False, 'movie_path': '',
                    'engine_max_fps_before': 0, 'engine_max_fps_after': 0, 'engine_max_fps_samples': [0] * 60,
                    'sample_frames': 60, 'frame_intervals_us': intervals, 'start_us': start_us, 'end_us': start_us + sum(intervals), 'elapsed_us': sum(intervals),
                    'draw_index_before': start_draw, 'draw_indices': list(range(start_draw + 1, start_draw + 61)),
                    'resources': [dict(zip(AIR.COUNTERS, (40, 10000, 1000, 2000))) for _ in range(60)],
                    'photo': photo, 'optical': {'fixture': 'same staged camera and weather'},
                    'material_id': -(1 << 62), 'common_haze': [.2, .25, .3, .99]})
                start_us += sum(intervals) + 1000000; start_draw += 84
        return report

    def test_measured_abba_reports_values_without_inventing_a_fps_threshold(self):
        result = AIR.verify_profile(self.profile_fixture(), self.root, self.output)
        self.assertTrue(result['passed']); self.assertEqual(len(result['observations']), 8)
        self.assertTrue(all(row['after_to_before_wall_ratio'] == 1 for row in result['ratios']))

    def test_nonzero_missing_or_boolean_actual_cap_cannot_pass_uncapped_experiment(self):
        report = self.profile_fixture()
        for kind in ('final', 'before', 'after', 'during', 'missing', 'boolean'):
            bad = copy.deepcopy(report)
            if kind == 'final': bad['engine_max_fps'] = 30
            elif kind == 'before': bad['passes'][0]['engine_max_fps_before'] = 30
            elif kind == 'after': bad['passes'][1]['engine_max_fps_after'] = 60
            elif kind == 'during': bad['passes'][2]['engine_max_fps_samples'][30] = 30
            elif kind == 'missing': bad['passes'][3].pop('engine_max_fps_samples')
            else: bad['engine_max_fps'] = False
            with self.subTest(kind=kind), self.assertRaisesRegex(ValueError, 'actual frame cap'):
                AIR.verify_profile(bad, self.root, self.output)

    def test_partial_reordered_fixed_or_duplicated_draws_fail(self):
        report = self.profile_fixture()
        for kind in ('partial', 'order', 'fixed', 'draw', 'time-reuse', 'draw-reuse'):
            bad = copy.deepcopy(report)
            if kind == 'partial': bad['passes'].pop()
            elif kind == 'order': bad['passes'][1]['candidate'] = False
            elif kind == 'fixed': bad['passes'][0]['fixed_fps'] = True
            elif kind == 'draw': bad['passes'][0]['draw_indices'][4] = bad['passes'][0]['draw_indices'][3]
            elif kind == 'time-reuse':
                for key in ('start_us', 'end_us', 'elapsed_us'): bad['passes'][1][key] = bad['passes'][0][key]
            else:
                for key in ('draw_index_before', 'draw_indices'): bad['passes'][1][key] = bad['passes'][0][key]
            with self.subTest(kind=kind), self.assertRaises(ValueError): AIR.verify_profile(bad, self.root, self.output)

    def test_wrong_interval_sum_negative_or_boolean_interval_fails(self):
        report = self.profile_fixture()
        for value in (0, -1, True, 1.5, 30000):
            bad = copy.deepcopy(report); bad['passes'][0]['frame_intervals_us'][0] = value
            with self.subTest(value=value), self.assertRaises(ValueError): AIR.verify_profile(bad, self.root, self.output)

    def test_any_added_texture_buffer_draw_or_primitive_is_rejected(self):
        report = self.profile_fixture()
        for key in AIR.COUNTERS:
            bad = copy.deepcopy(report); bad['passes'][1]['resources'][15][key] += 1
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, 'allocation'):
                AIR.verify_profile(bad, self.root, self.output)

    def test_material_identity_and_optical_parity_are_not_flags_only(self):
        report = self.profile_fixture()
        for kind in ('id', 'float-id', 'optics', 'haze'):
            bad = copy.deepcopy(report)
            if kind == 'id': bad['passes'][1]['material_id'] += 1
            elif kind == 'float-id': bad['passes'][1]['material_id'] = float(bad['passes'][1]['material_id'])
            elif kind == 'optics': bad['passes'][1]['optical']['changed'] = True
            else: bad['passes'][1]['common_haze'][0] += .1
            with self.subTest(kind=kind), self.assertRaises(ValueError): AIR.verify_profile(bad, self.root, self.output)

    def test_incomplete_declared_source_map_is_rejected(self):
        common = self.root / 'qa/water_air_quality_common.gd'; common.parent.mkdir()
        common.write_text('const SOURCES := ["one.gd", "two.gd"]\n')
        before = {'one.gd': 'a' * 64, 'two.gd': 'b' * 64}
        self.assertEqual(AIR.verify_native_sources({'source_hashes': before}, self.root, before)['files'], 2)
        for value in ({'one.gd': 'a' * 64}, dict(before, extra='c' * 64), dict(before, **{'two.gd': 'a' * 64})):
            with self.assertRaises(ValueError): AIR.verify_native_sources({'source_hashes': value}, self.root, before)

    def test_backend_manifest_and_actual_library_bytes_are_fingerprinted(self):
        library = self.root / 'implementation.so'; library.write_bytes(b'explicit synthetic backend fixture')
        path = self.root / 'icd.json'; path.write_text(json.dumps({'ICD': {'library_path': str(library)}}))
        first = AIR.backend_inputs({'VK_ICD_FILENAMES': str(path)})
        library.write_bytes(b'changed synthetic backend fixture')
        self.assertNotEqual(first, AIR.backend_inputs({'VK_ICD_FILENAMES': str(path)}))
        with self.assertRaises(ValueError): AIR.backend_inputs({})


if __name__ == '__main__': unittest.main()
