"""Negative acceptance fixtures, not native/render evidence."""
from __future__ import annotations

import copy
import importlib.util
import json
import math
from pathlib import Path
import shutil
import tempfile
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('weather_fog_evidence', ROOT / 'tools/test_weather_fog_quality.py')
FOG = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(FOG)


class WeatherFogEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.output = self.root / 'build/weather-fog/synthetic'
        self.output.mkdir(parents=True)

    def tearDown(self):
        self.temp.cleanup()

    def sources(self):
        for original in FOG.REFERENCES:
            path = self.root / original
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / original, path)
        shutil.copytree(ROOT / FOG.FIXTURES, self.root / FOG.FIXTURES)
        for name in ('shaders/shore.gdshaderinc', 'shaders/lake_motion.gdshaderinc'):
            shutil.copyfile(ROOT / name, self.root / name)

    def resource_pair(self):
        return {'stage': 'synthetic-resource-acceptance-only',
            'before': {'texture_bytes': 1000, 'buffer_bytes': 2000, 'draw_calls': 3, 'primitives': 90},
            'after': {'texture_bytes': 1000, 'buffer_bytes': 2048, 'draw_calls': 3, 'primitives': 90},
            'uniform_buffer_bytes': dict(FOG.UNIFORM_BUFFER_BYTES),
            'material_ids_before': [17, 29], 'material_ids_after': [17, 29]}

    def test_exact_source_uniform_layout_accounts_for_sky16_and_water32(self):
        contract = FOG.uniform_buffer_contract()
        self.assertEqual(contract['sizes'], {'panorama_before': 48, 'panorama_after': 64,
            'water_before': 192, 'water_after': 224, 'exact_delta': 48})
        water_before = {row['name']: row['offset_bytes'] for row in contract['layouts']['water_before']['uniforms']}
        water_after = {row['name']: row['offset_bytes'] for row in contract['layouts']['water_after']['uniforms']}
        self.assertEqual([water_before['rain'], water_before['impulse_0']], [44, 48])
        self.assertEqual([water_after['weather_haze'], water_after['rain'], water_after['impulse_0']], [48, 64, 80])
        self.assertEqual(FOG.verify_resource_pair(self.resource_pair(), contract)['buffer_delta_bytes'], 48)

    def test_47_byte_delta_is_not_a_tolerated_approximation(self):
        row = self.resource_pair(); row['after']['buffer_bytes'] = 2047
        with self.assertRaisesRegex(ValueError, 'not exactly48'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_49_byte_delta_cannot_hide_additional_allocation(self):
        row = self.resource_pair(); row['after']['buffer_bytes'] = 2049
        with self.assertRaisesRegex(ValueError, 'not exactly48'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_extra_uniform_in_other_real_include_is_rejected(self):
        self.sources()
        path = self.root / 'shaders/shore.gdshaderinc'
        path.write_text('uniform float unauthorized_allocation = 0.0;\n' + path.read_text())
        with self.assertRaisesRegex(ValueError, 'declaration order or unexpected uniform'):
            FOG.uniform_buffer_contract(self.root)

    def test_reordered_pinned_shader_cannot_reinterpret_layout(self):
        self.sources()
        path = self.root / 'shaders/lake_sky.gdshaderinc'
        text = path.read_text()
        path.write_text(text.replace('uniform float mist = 0.0;', '').replace('uniform vec2 drift = vec2(0.0);', 'uniform float mist = 0.0;\nuniform vec2 drift = vec2(0.0);'))
        with self.assertRaisesRegex(ValueError, 'Pinned UBO shader source changed'):
            FOG.uniform_buffer_contract(self.root)

    def test_extra_sampler_cannot_escape_by_living_outside_the_ubo(self):
        self.sources()
        path = self.root / 'shaders/shore.gdshaderinc'
        path.write_text('uniform sampler2D unauthorized_texture;\n' + path.read_text())
        with self.assertRaisesRegex(ValueError, 'unexpected sampler uniform'):
            FOG.uniform_buffer_contract(self.root)

    def test_texture_drift_is_not_paid_for_by_the_uniform_delta(self):
        row = self.resource_pair(); row['after']['texture_bytes'] += 1
        with self.assertRaisesRegex(ValueError, 'Texture allocation changed'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_draw_drift_is_rejected_with_correct_uniform_delta(self):
        row = self.resource_pair(); row['after']['draw_calls'] += 1
        with self.assertRaisesRegex(ValueError, 'geometry/draws'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_primitive_drift_is_rejected_with_correct_uniform_delta(self):
        row = self.resource_pair(); row['after']['primitives'] += 1
        with self.assertRaisesRegex(ValueError, 'geometry/draws'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_original_two_material_objects_must_survive_the_pair(self):
        row = self.resource_pair(); row['material_ids_after'] = [17, 31]
        with self.assertRaisesRegex(ValueError, 'identities changed'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())
        row = self.resource_pair(); row['material_ids_before'] = row['material_ids_after'] = [17, 17]
        with self.assertRaisesRegex(ValueError, 'identities changed'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_actual_mobile03_refcounted_signed_ids_are_preserved_exactly(self):
        values = json.loads('[-9223371965283170773, -9223371964779854295]')
        self.assertTrue(all(type(value) is int for value in values))
        self.assertEqual([value & ((1 << 64) - 1) for value in values],
                         [9223372108426380843, 9223372108929697321])
        row = self.resource_pair()
        row['material_ids_before'] = values
        row['material_ids_after'] = list(values)
        self.assertEqual(FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())['material_ids'], values)

    def test_nonzero_signed64_boundary_ids_are_not_narrowed_to_53_bits(self):
        row = self.resource_pair()
        row['material_ids_before'] = row['material_ids_after'] = [-(1 << 63), (1 << 63) - 1]
        self.assertEqual(FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())['material_ids'],
                         [-(1 << 63), (1 << 63) - 1])

    def reject_material_ids(self, values, field='material_ids_before'):
        row = self.resource_pair()
        row[field] = values
        with self.assertRaisesRegex(ValueError, 'identities changed'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_null_object_id_is_rejected_on_either_side(self):
        for field in ('material_ids_before', 'material_ids_after'):
            self.reject_material_ids([0, 29], field)

    def test_boolean_ids_cannot_masquerade_as_integer_identity(self):
        for field in ('material_ids_before', 'material_ids_after'):
            for values in ([True, 29], [False, 29]):
                self.reject_material_ids(values, field)

    def test_integral_float_before_is_rejected_despite_python_equality(self):
        self.reject_material_ids(json.loads('[17.0,29]'))

    def test_integral_float_after_is_rejected_despite_python_equality(self):
        self.reject_material_ids(json.loads('[17,2.9e1]'), 'material_ids_after')

    def test_fractional_and_nonfinite_ids_are_rejected(self):
        for value in (17.5, float('nan'), float('inf'), -float('inf')):
            for field in ('material_ids_before', 'material_ids_after'):
                self.reject_material_ids([value, 29], field)

    def test_rounded_large_json_number_is_not_an_exact_identity(self):
        values = json.loads('[-9.223371965283170773e18,-9.223371964779854295e18]')
        row = self.resource_pair()
        row['material_ids_before'] = row['material_ids_after'] = values
        with self.assertRaisesRegex(ValueError, 'identities changed'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_unsigned64_and_below_signed64_ids_are_rejected(self):
        for value in ((1 << 63), (1 << 64) - 1, -(1 << 63) - 1):
            for field in ('material_ids_before', 'material_ids_after'):
                self.reject_material_ids([value, 29], field)

    def test_identity_list_shape_and_strings_are_rejected(self):
        for values in (None, [], [17], [17, 29, 31], '17,29', {'0': 17, '1': 29}, ['17', 29]):
            for field in ('material_ids_before', 'material_ids_after'):
                self.reject_material_ids(values, field)

    def test_missing_material_ids_are_rejected(self):
        for field in ('material_ids_before', 'material_ids_after'):
            row = self.resource_pair(); del row[field]
            with self.assertRaisesRegex(ValueError, 'identities changed'):
                FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_same_pair_in_reversed_roles_is_rejected(self):
        self.reject_material_ids([29, 17], 'material_ids_after')

    def test_changed_negative_id_is_rejected_without_float_conversion(self):
        row = self.resource_pair()
        row['material_ids_before'] = [-9223371965283170773, -9223371964779854295]
        row['material_ids_after'] = [-9223371965283170772, -9223371964779854295]
        with self.assertRaisesRegex(ValueError, 'identities changed'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_native_layout_cannot_self_declare_a_larger_budget(self):
        row = self.resource_pair(); row['uniform_buffer_bytes']['exact_delta'] = 64
        row['after']['buffer_bytes'] = 2064
        with self.assertRaisesRegex(ValueError, 'layout declaration disagrees'):
            FOG.verify_resource_pair(row, FOG.uniform_buffer_contract())

    def test_unsupported_uniform_array_and_type_fail_closed(self):
        for code in ('uniform vec4 values[4];', 'uniform mat4 unexpected;'):
            with self.assertRaisesRegex(ValueError, 'Unmodelled'):
                FOG.uniform_layout(code)

    def png(self, row, colors):
        image = Image.new('RGB', (512, 256), (0, 0, 0))
        for index, color in enumerate(colors):
            encoded = tuple(round(FOG.linear_to_srgb(c) * 255) for c in color)
            x, y = row['samples'][index]['pixel']
            for dy in range(-1, 2):
                for dx in range(-1, 2):
                    image.putpixel((x + dx, y + dy), encoded)
            row['samples'][index]['pixels_srgb'] = [[c / 255 for c in encoded] for _ in range(9)]
        path = self.output / (row['id'] + '.png')
        image.save(path)
        row['file'] = 'res://' + path.relative_to(self.root).as_posix()
        row['sha256'] = FOG.sha(path)
        return row

    def row(self, key, kind, candidate, fog, rain, distance=1, fog_enabled=True):
        return {
            'id': key, 'kind': kind, 'candidate': candidate,
            'climate': {'fog': fog, 'rain': rain},
            'settled': True, 'image_size': [512, 256], 'tonemap': 0,
            'exposure': 1, 'background_sky_resource': False,
            'fog_aerial_perspective': 0, 'fog_sun_scatter': 0, 'fog_height_density': 0,
            'fog_enabled': fog_enabled, 'fog_density': .0018 + .37 * .071,
            'fog_color_srgb': [.77, .82, .87], 'fog_energy': .54,
            'samples': [
                {'plate': i, 'pixel': [180 + i * 150, 128],
                 'actual_distance_m': distance, 'pixel_distances_m': [distance] * 9,
                 'declared_linear_albedo': [.04, .08, .12] if i == 0 else [.40, .50, .65]}
                for i in range(2)],
        }

    def calibration(self):
        rows = []
        fog_color = [FOG.srgb_to_linear(c) * .54 for c in [.77, .82, .87]]
        colors = [[.04, .08, .12], [.40, .50, .65]]
        for distance in (25, 100, 300):
            for mode in ('clear', 'fog'):
                row = self.row(f'geometry-{distance}-{mode}', 'geometry', True, .37, 0, distance, mode == 'fog')
                t = math.exp(-distance * row['fog_density']) if mode == 'fog' else 1
                actual = [[c * t + f * (1 - t) for c, f in zip(color, fog_color)] for color in colors]
                rows.append(self.png(row, actual))
        helper_base = [[.035, .065, .09], [.22, .29, .35]]
        for key, (candidate, fog, rain) in FOG.HELPER_CASES.items():
            row = self.row(key, 'shared-helper', candidate, fog, rain)
            t = math.exp(-(fog * .071 + rain * .012) * 1200)
            actual = [[c * t + f * (1 - t) for c, f in zip(color, fog_color)] for color in helper_base]
            rows.append(self.png(row, actual))
        return {'complete': True, 'rows': rows}

    def scene_pairs(self):
        photos = {}
        for variant in ('before', 'after'):
            path = self.output / ('clear-scene-' + variant + '.png')
            Image.new('RGB', (1280, 720), (91, 124, 155)).save(path)
            photos[variant] = {'path': 'res://' + path.relative_to(self.root).as_posix(),
                'sha256': FOG.sha(path), 'image_size': [1280, 720],
                'optical': {'exposure': 1.04, 'camera': [1, 2, 3], 'fog_density': .00072}}
        rows = []
        for name in sorted(FOG.PAIR_IDS):
            clear = name in FOG.CLEAR_PAIR_IDS
            rows.append({'stage': name, 'clear_guard': clear,
                'climate': {'fog': 0 if clear else .37, 'rain': 0},
                'before': copy.deepcopy(photos['before']), 'after': copy.deepcopy(photos['after']),
                'optical': copy.deepcopy(photos['before']['optical'])})
        return {'image_pairs': rows}

    def test_independent_declared_clear_views_use_original_full_resolution_pixels(self):
        result = FOG.verify_clear_scene_pairs(self.scene_pairs(), self.root, self.output)
        self.assertTrue(result['passed'])
        self.assertEqual(len(result['checks']), 5)

    def test_clear_frame_cannot_be_relabelled_as_weather_to_allow_pixel_changes(self):
        report = self.scene_pairs()
        row = next(row for row in report['image_pairs'] if row['stage'] == 'village-clear-night')
        row['clear_guard'] = False
        with self.assertRaisesRegex(ValueError, 'relabelled'):
            FOG.verify_clear_scene_pairs(report, self.root, self.output)

    def test_independent_clear_parity_rejects_one_changed_pixel_with_updated_hash(self):
        report = self.scene_pairs()
        row = next(row for row in report['image_pairs'] if row['stage'] == 'village-clear-day')
        path = self.root / row['after']['path'][6:]
        with Image.open(path) as source: image = source.copy()
        image.putpixel((640, 360), (92, 124, 155)); image.save(path)
        for pair in report['image_pairs']: pair['after']['sha256'] = FOG.sha(path)
        with self.assertRaisesRegex(ValueError, 'Independent clear original PNG parity'):
            FOG.verify_clear_scene_pairs(report, self.root, self.output)

    def test_clear_input_cannot_use_a_different_actual_weather_sample(self):
        report = self.scene_pairs()
        row = next(row for row in report['image_pairs'] if row['stage'] == 'village-clear-dusk')
        row['climate']['fog'] = .0001
        with self.assertRaisesRegex(ValueError, 'input contradicted'):
            FOG.verify_clear_scene_pairs(report, self.root, self.output)

    def test_clear_original_optical_and_camera_settings_must_still_match(self):
        report = self.scene_pairs()
        row = next(row for row in report['image_pairs'] if row['stage'] == 'shore-clear-day')
        row['after']['optical']['exposure'] = 1.03
        with self.assertRaisesRegex(ValueError, 'identity changed'):
            FOG.verify_clear_scene_pairs(report, self.root, self.output)

    def test_missing_or_duplicate_clear_stage_is_rejected_independently(self):
        report = self.scene_pairs()
        report['image_pairs'].pop()
        with self.assertRaisesRegex(ValueError, 'Incomplete/duplicate'):
            FOG.verify_clear_scene_pairs(report, self.root, self.output)
        report = self.scene_pairs(); report['image_pairs'].append(copy.deepcopy(report['image_pairs'][0]))
        with self.assertRaisesRegex(ValueError, 'Incomplete/duplicate'):
            FOG.verify_clear_scene_pairs(report, self.root, self.output)

    def test_current_source_budget_matches_exact_reference(self):
        self.assertEqual(len(FOG.source_checks()), 8)

    def test_changed_reference_is_rejected(self):
        self.sources()
        path = self.root / FOG.FIXTURES / 'water.gdshader'
        path.write_text(path.read_text() + '\n')
        with self.assertRaisesRegex(ValueError, 'Changed immutable'):
            FOG.source_checks(self.root)

    def test_geometry_fog_density_change_is_rejected(self):
        self.sources()
        path = self.root / 'game/atmosphere.gd'
        path.write_text(path.read_text().replace('env.fog_density = (0.00072', 'env.fog_density = (0.00036'))
        with self.assertRaisesRegex(ValueError, 'outside the approved'):
            FOG.source_checks(self.root)

    def test_new_shared_texture_or_star_change_is_rejected(self):
        self.sources()
        path = self.root / 'shaders/lake_sky.gdshaderinc'
        path.write_text(path.read_text().replace('NIGHT_STAR_GRID = 128.0', 'NIGHT_STAR_GRID = 64.0'))
        with self.assertRaisesRegex(ValueError, 'Stars, dither'):
            FOG.source_checks(self.root)

    def test_changed_real_water_caller_is_rejected(self):
        self.sources()
        path = self.root / 'shaders/water.gdshader'
        original = path.read_text()
        changed = original.replace('mist * 0.071', 'mist * 0.0355')
        self.assertNotEqual(original, changed)
        path.write_text(changed)
        with self.assertRaisesRegex(ValueError, 'caller changed'):
            FOG.source_checks(self.root)

    def test_synthetic_known_distance_and_shared_path_fixture(self):
        result = FOG.verify_calibration(self.calibration(), self.root, self.output)
        self.assertTrue(result['passed'])
        self.assertEqual(len(result['checks']), 15)

    def test_wrong_physical_distance_is_rejected(self):
        report = self.calibration()
        report['rows'][0]['samples'][0]['actual_distance_m'] = 12.5
        with self.assertRaisesRegex(ValueError, 'physical distance'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_gamma_error_with_valid_png_and_summary_is_rejected(self):
        report = self.calibration()
        row = next(row for row in report['rows'] if row['id'] == 'helper-mist-37')
        self.png(row, [[.77 * .54, .82 * .54, .87 * .54]] * 2)
        with self.assertRaisesRegex(ValueError, 'independent shared-horizon'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_missing_calibration_stage_is_rejected(self):
        report = self.calibration()
        report['rows'].pop()
        with self.assertRaisesRegex(ValueError, 'Missing/duplicate'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_duplicate_calibration_stage_is_rejected(self):
        report = self.calibration()
        report['rows'].append(copy.deepcopy(report['rows'][0]))
        with self.assertRaisesRegex(ValueError, 'Missing/duplicate'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_snapshot_pixel_lie_is_rejected(self):
        report = self.calibration()
        report['rows'][0]['samples'][0]['pixels_srgb'][0][0] += .1
        with self.assertRaisesRegex(ValueError, 'disagree with original'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_png_byte_change_is_rejected(self):
        report = self.calibration()
        path = self.root / report['rows'][0]['file'][6:]
        path.write_bytes(path.read_bytes() + b'changed')
        with self.assertRaisesRegex(ValueError, 'Missing/changed'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_nonuniform_obstructed_plate_is_rejected(self):
        report = self.calibration()
        row = report['rows'][0]
        path = self.root / row['file'][6:]
        with Image.open(path) as source:
            image = source.copy()
        x, y = row['samples'][0]['pixel']
        image.putpixel((x - 1, y - 1), (5, 6, 7))
        image.save(path)
        row['sha256'] = FOG.sha(path)
        row['samples'][0]['pixels_srgb'][0] = [5 / 255, 6 / 255, 7 / 255]
        with self.assertRaisesRegex(ValueError, 'independent physical extinction'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_clear_return_drift_is_rejected_even_within_optical_quantization(self):
        report = self.calibration()
        row = next(row for row in report['rows'] if row['id'] == 'helper-clear-return')
        path = self.root / row['file'][6:]
        with Image.open(path) as source:
            image = source.copy()
        x, y = row['samples'][0]['pixel']
        old = image.getpixel((x, y))
        changed = (old[0] + 1, old[1], old[2])
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                image.putpixel((x + dx, y + dy), changed)
        image.save(path)
        row['sha256'] = FOG.sha(path)
        row['samples'][0]['pixels_srgb'] = [[c / 255 for c in changed] for _ in range(9)]
        with self.assertRaisesRegex(ValueError, 'reference/candidate/returned'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_non_linear_calibration_output_is_rejected(self):
        report = self.calibration()
        report['rows'][0]['tonemap'] = 2
        with self.assertRaisesRegex(ValueError, 'linear-output'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_extra_scattering_is_rejected(self):
        report = self.calibration()
        report['rows'][0]['fog_aerial_perspective'] = .1
        with self.assertRaisesRegex(ValueError, 'Unmodelled'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_unsettled_readback_is_rejected(self):
        report = self.calibration()
        report['rows'][0]['settled'] = False
        with self.assertRaisesRegex(ValueError, 'Incomplete calibration'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_image_cannot_escape_its_attempt(self):
        report = self.calibration()
        row = report['rows'][0]
        other = self.root / 'elsewhere.png'
        shutil.copyfile(self.root / row['file'][6:], other)
        row['file'] = 'res://elsewhere.png'
        with self.assertRaisesRegex(ValueError, 'escaped'):
            FOG.verify_calibration(report, self.root, self.output)

    def test_runtime_errors_and_native_resource_leaks_are_rejected(self):
        for text in ('ERROR: shader compilation failed', 'SCRIPT ERROR: Invalid call',
                     'WARNING: ObjectDB instances leaked at exit.',
                     'ERROR: 2 resources still in use at exit.', 'SIGABRT'):
            self.assertIsNotNone(FOG.ERRORS.search(text))


if __name__ == '__main__':
    unittest.main()
