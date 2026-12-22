#!/usr/bin/env python3
"""Source-bound weather-fog observer; engines run only for an explicit stage.

Static guards are not rendering proof. Native collection is not optical proof.
The render stage requires unchanged actual PNGs and independent color-distance
verification, while artistic/water-seam acceptance remains a separate review.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
_STAR_SPEC = importlib.util.spec_from_file_location('water_air_night_contract', ROOT / 'tools/night_sky_quality_probe.py')
STAR = importlib.util.module_from_spec(_STAR_SPEC)
_STAR_SPEC.loader.exec_module(STAR)
REFERENCE = 'c670d0ac1ce588bbc58f3b82781f8aa2d5dd8158'
ENGINE_SHA = 'f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3'
FIXTURES = Path('qa/fixtures/weather_fog_c670')
REFERENCES = {
    'game/atmosphere.gd': '5d332a4e50e63fc53422f202e315941b37c64802fa89d2673e4c5c1d7a6b4089',
    'shaders/lake_sky.gdshaderinc': '28c6ce09eef6c934b888df9a6ad7e5668dcc112f295873d889e0b0960901055c',
    'shaders/panorama.gdshader': '340a569627bf5bfb63c9be8d2d06a0a5700c6253a43375187952b38a50f4e09c',
    'shaders/water.gdshader': '920863e89024aca4b34e1d30e51307053036f5c3849d84540a71889d06149c3b',
}
WEATHER_INCLUDE_SHA = '50fea1d714e28db26fbfda02896e3aa24ad3e105a55fd49280bf1cdaafabd422'
UNIFORM_BUFFER_BYTES = {'panorama_before': 48, 'panorama_after': 64,
                        'water_before': 192, 'water_after': 224, 'exact_delta': 48}
PAIR_IDS = {
    'village-fog', 'village-fog-turn', 'village-clear-day', 'village-clear-dusk',
    'village-clear-night', 'village-rain', 'shore-fog', 'shore-clear-day',
    'water-continuation-fog', 'water-continuation-clear',
}
CLEAR_PAIR_IDS = frozenset({
    'village-clear-day', 'village-clear-dusk', 'village-clear-night',
    'shore-clear-day', 'water-continuation-clear',
})
HELPER_CASES = {
    'helper-reference-clear': (False, 0.0, 0.0), 'helper-clear': (True, 0.0, 0.0),
    'helper-mist-0005': (True, .0005, 0.0), 'helper-mist-002': (True, .002, 0.0),
    'helper-mist-01': (True, .01, 0.0), 'helper-mist-37': (True, .37, 0.0),
    'helper-rain': (True, 0.0, .02), 'helper-clear-return': (True, 0.0, 0.0),
}
# One full Mobile scene-linear storage quantum (10-bit UNORM at multiplier0.5).
# PNG rounding adds its own half8-bit-bin separately. Never tuned to a capture.
MOBILE_QUANTUM = 2.0 / 1023.0
ERRORS = re.compile(r'(?im)^\s*(?:SCRIPT ERROR:|ERROR:)|ObjectDB instances leaked|resources still in use at exit|Segmentation fault|SIGABRT|SIGSEGV')
PATCH_CONSTANT = '''# Effective distance of the authored background, beyond the tested 850 m view.
# Its existing clear-air depth is retained; only additional weather is applied.
const WEATHER_HORIZON_PATH_M := 1200.0
'''
PATCH_APPLY = '''\t# Match Godot 4.6 Mobile exponential extinction and its linear fog color.
\t# Keep engine sky fog off: the shared sky/water path handles this once.
\tvar weather_extinction := maxf(0.0, mist * 0.071 + strength * 0.012)
\tvar weather_opacity := 1.0 - exp(-weather_extinction * WEATHER_HORIZON_PATH_M) if env.fog_enabled else 0.0
\tvar fog_linear := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
\tvar weather_haze := Vector4(fog_linear.r, fog_linear.g, fog_linear.b, weather_opacity)
'''
PATCH_WRITE = '\t\tmat.set_shader_parameter("weather_haze", weather_haze)\n'
PATCH_UNIFORM = '''// Already linear: RGB matches Environment fog scattering; A is weather-only
// exponential opacity at the authored horizon. Zero preserves every clear ray.
uniform vec4 weather_haze = vec4(0.0);
'''
OLD_RETURN = 'return mix(color, horizon * 0.8, mist * (1.0 - smoothstep(0.0, 0.63, y)));'
NEW_RETURN = 'return mix(color, weather_haze.rgb, weather_haze.a);'


def sha(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def require(value, message):
    if not value:
        raise ValueError(message)


def source_checks(root=ROOT):
    manifest = json.loads((root / FIXTURES / 'source.json').read_text())
    require(manifest['reference_commit'] == REFERENCE, 'Wrong immutable reference commit')
    require(set(manifest['source_files']) == set(REFERENCES), 'Incomplete immutable reference inventory')
    checks = []
    for original, expected in REFERENCES.items():
        fixture = root / FIXTURES / Path(original).name
        row = manifest['source_files'][original]
        require(row['fixture'] == str(FIXTURES / Path(original).name), 'Reference path mismatch')
        raw = fixture.read_bytes()
        blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        require(sha(fixture) == expected == row['sha256'] and blob == row['git_blob'], 'Changed immutable c670 file: ' + original)
        checks.append({'test': 'byte-exact c670 ' + original, 'passed': True, 'sha256': expected, 'git_blob': blob})
    original = (root / FIXTURES / 'atmosphere.gd').read_text()
    current = (root / 'game/atmosphere.gd').read_text()
    require(all(current.count(block) == 1 for block in (PATCH_CONSTANT, PATCH_APPLY, PATCH_WRITE)), 'Unexpected weather calculation/declaration')
    stripped = current.replace(PATCH_CONSTANT, '').replace(PATCH_APPLY, '').replace(PATCH_WRITE, '')
    require(stripped == original, 'Atmosphere changed outside the approved weather-only addition')
    checks.append({'test': 'all original Atmosphere fog/light/weather/resource code remains byte-identical', 'passed': True})
    original = (root / FIXTURES / 'lake_sky.gdshaderinc').read_text()
    current = (root / 'shaders/lake_sky.gdshaderinc').read_text()
    require(current.count(PATCH_UNIFORM) == 1 and current.count(NEW_RETURN) == 1, 'Unexpected shared weather shader declaration')
    require(current.replace(PATCH_UNIFORM, '').replace(NEW_RETURN, OLD_RETURN) == original, 'Stars, dither, water-safe helpers or other sky code changed')
    checks.append({'test': 'only the shared weather return/uniform changes; no added texture/draw path', 'passed': True})
    for original in ('shaders/panorama.gdshader', 'shaders/water.gdshader'):
        valid = STAR.water_caller_contract((root / original).read_text()) if original == 'shaders/water.gdshader' else sha(root / original) == REFERENCES[original]
        require(valid, 'Original shader caller changed outside its exact authorized patch: ' + original)
        checks.append({'test': 'exact original real caller or approved water-air delta ' + original, 'passed': True})
    uniform_buffer_contract(root)
    return checks


def uniform_layout(code):
    """Godot4.6.3 compiler's scalar/vector alignment and final16B rounding.

    Primary source: servers/rendering/shader_compiler.cpp lines623–674 and
    ShaderLanguage::get_datatype_size. Samplers are separate texture bindings.
    Reject unsupported declarations instead of estimating their allocation.
    """
    code = re.sub(r'/\*.*?\*/|//[^\n]*', '', code, flags=re.S)
    declarations = re.findall(r'\buniform\s+(\w+)\s+(\w+)\b', code)
    require(not re.search(r'\buniform\s+\w+\s+\w+\s*\[', code), 'Unmodelled uniform array')
    sizes = {'float': (4, 4), 'vec2': (8, 8), 'vec3': (12, 16), 'vec4': (16, 16)}
    offset, rows, samplers = 0, [], []
    for kind, name in declarations:
        if kind.startswith('sampler'):
            samplers.append(name)
            continue
        require(kind in sizes, 'Unmodelled uniform type: ' + kind)
        size, alignment = sizes[kind]
        aligned = ((offset + alignment - 1) // alignment) * alignment
        rows.append({'name': name, 'type': kind, 'offset_bytes': aligned,
                     'size_bytes': size, 'alignment_bytes': alignment,
                     'leading_padding_bytes': aligned - offset})
        offset = aligned + size
    return {'uniforms': rows, 'samplers_outside_ubo': samplers,
            'unrounded_bytes': offset, 'ubo_bytes': ((offset + 15) // 16) * 16}


def uniform_buffer_contract(root=ROOT):
    require(STAR.water_caller_contract((root / 'shaders/water.gdshader').read_text()), 'Pinned UBO shader source changed')
    pins = {'shaders/lake_sky.gdshaderinc': WEATHER_INCLUDE_SHA,
            'shaders/panorama.gdshader': REFERENCES['shaders/panorama.gdshader'],
            'shaders/water.gdshader': sha(root / 'shaders/water.gdshader'),
            **{str(FIXTURES / Path(p).name): value for p, value in REFERENCES.items() if p.startswith('shaders/')}}
    require(all(sha(root / p) == value for p, value in pins.items()), 'Pinned UBO shader source changed')
    def expand(path, reference, stack=()):
        require(path not in stack and len(stack) < 8, 'Recursive/unbounded shader include')
        source = (root / path).read_text()
        def include(match):
            target = match.group(1)[6:]
            require((root / target).resolve().is_relative_to(root.resolve()), 'Shader include escaped source root')
            if reference and target == 'shaders/lake_sky.gdshaderinc':
                target = str(FIXTURES / 'lake_sky.gdshaderinc')
            return expand(target, reference, stack + (path,))
        return re.sub(r'#include\s+"(res://[^"]+)"', include, source)
    layouts = {}
    common = [('vec3', 'dir_to_sun'), ('vec4', 'sky_state'), ('vec2', 'drift'), ('float', 'mist')]
    water = [('float', 'rain')] + [('vec4', 'impulse_' + str(i)) for i in range(8)] + [('float', 'clock_seconds'), ('float', 'breeze')]
    for kind in ('panorama', 'water'):
        for variant in ('before', 'after'):
            old = variant == 'before'
            path = str(FIXTURES / (kind + '.gdshader')) if old else 'shaders/' + kind + '.gdshader'
            layout = uniform_layout(expand(path, old))
            expected = common + ([] if old else [('vec4', 'weather_haze')]) + (water if kind == 'water' else [])
            require([(r['type'], r['name']) for r in layout['uniforms']] == expected, 'Changed UBO declaration order or unexpected uniform')
            require(layout['samplers_outside_ubo'] == ['field', 'ridges', 'bed' if kind == 'water' else 'light_probe'],
                    'Changed texture binding order or unexpected sampler uniform')
            name = kind + '_' + variant
            require(layout['ubo_bytes'] == UNIFORM_BUFFER_BYTES[name], 'Compiler-derived exact UBO size changed')
            layouts[name] = layout
    delta = layouts['panorama_after']['ubo_bytes'] - layouts['panorama_before']['ubo_bytes'] + layouts['water_after']['ubo_bytes'] - layouts['water_before']['ubo_bytes']
    require(delta == UNIFORM_BUFFER_BYTES['exact_delta'], 'Wrong derived material allocation delta')
    return {'source_sha256': pins, 'layouts': layouts, 'sizes': dict(UNIFORM_BUFFER_BYTES),
            'scope': 'Exactly two material UBOs, not a generic buffer tolerance. Source hashes, uniform order and every offset are bound to the official4.6.3 alignment rules.'}


def verify_resource_pair(row, contract):
    require(row.get('uniform_buffer_bytes') == contract['sizes'], 'Native UBO layout declaration disagrees with pinned source')
    first, second = row['before'], row['after']
    for data in (first, second):
        require(all(type(data.get(key)) in (int, float) and math.isfinite(data[key]) and data[key] >= 0 and int(data[key]) == data[key]
                    for key in ('texture_bytes', 'buffer_bytes', 'draw_calls', 'primitives')), 'Invalid raw resource counters')
    require(second['buffer_bytes'] - first['buffer_bytes'] == contract['sizes']['exact_delta'], 'Actual UBO delta is not exactly48 bytes')
    require(first['texture_bytes'] == second['texture_bytes'], 'Texture allocation changed')
    require(first['draw_calls'] == second['draw_calls'] and first['primitives'] == second['primitives'], 'Added scene geometry/draws')
    ids, after_ids = row.get('material_ids_before'), row.get('material_ids_after')
    # ObjectID reserves bit63 for RefCounted objects and casts to Variant's
    # int64; JSON.stringify writes that signed integer exactly. Never accept
    # a float/bool lookalike, even when Python equality would consider it equal.
    def valid_ids(values):
        return (isinstance(values, list) and len(values) == 2
                and all(type(v) is int and -(1 << 63) <= v < (1 << 63) and v != 0 for v in values)
                and len(set(values)) == 2)
    require(valid_ids(ids) and valid_ids(after_ids) and ids == after_ids,
            'The two original material identities changed or are missing')
    return {'stage': row['stage'], 'buffer_delta_bytes': second['buffer_bytes'] - first['buffer_bytes'], 'material_ids': ids,
            'textures_draws_primitives_unchanged': True}


def inventory(root=ROOT, prepared=False):
    paths = set()
    for directory in ('game', 'shaders'):
        for path in (root / directory).rglob('*'):
            if path.is_file() and path.suffix not in {'.uid'}:
                paths.add(path)
    paths.update(root / name for name in ('project.godot', 'export_presets.cfg'))
    paths.update(path for path in (root / 'qa').glob('weather_fog_quality_*') if path.is_file())
    paths.update(path for path in (root / 'qa').glob('water_air_quality_*') if path.is_file())
    paths.update(path for path in (root / 'tools').glob('*water_air_quality*') if path.is_file())
    paths.update(path for path in (root / 'tests').glob('*water_air_quality*') if path.is_file())
    paths.update(path for path in (root / FIXTURES).rglob('*') if path.is_file())
    paths.update(root / name for name in (
        'tools/test_weather_fog_quality.py', 'tools/night_sky_quality_probe.py',
        'tools/night_sky_quality_deband_probe.py', 'tests/test_weather_fog_quality.py',
        'tests/test_night_weather_compatibility.py',
        'qa/fixtures/weather_fog_object_identity.json'))
    if prepared:
        paths.update(path for path in (root / 'assets').rglob('*') if path.is_file())
        paths.update(path for path in (root / '.godot/imported').glob('*') if path.is_file() and path.suffix != '.md5')
    return {path.relative_to(root).as_posix(): sha(path) for path in sorted(paths)}


def srgb_to_linear(value):
    require(math.isfinite(value) and 0 <= value <= 1, 'Invalid encoded color')
    return value / 12.92 if value <= .04045 else ((value + .055) / 1.055) ** 2.4


def linear_to_srgb(value):
    value = min(1.0, max(0.0, value))
    return value * 12.92 if value <= .0031308 else 1.055 * value ** (1 / 2.4) - .055


def color_interval(value):
    return (max(0.0, srgb_to_linear(max(0.0, value - .5 / 255)) - MOBILE_QUANTUM),
            srgb_to_linear(min(1.0, value + .5 / 255)) + MOBILE_QUANTUM)


def within_optical_prediction(actual_srgb, lower, upper):
    low = linear_to_srgb(max(0.0, lower - MOBILE_QUANTUM)) - .5 / 255
    high = linear_to_srgb(upper + MOBILE_QUANTUM) + .5 / 255
    return low - 1e-7 <= actual_srgb <= high + 1e-7, [low, high]


def recorded_image(row, root, output):
    from PIL import Image
    name = row.get('file', row.get('path', ''))
    require(isinstance(name, str) and name.startswith('res://'), 'Non-project evidence image')
    path = (root / name[6:]).resolve()
    require(path.is_relative_to(output.resolve()), 'Evidence image escaped its attempt directory')
    require(path.is_file() and sha(path) == row['sha256'], 'Missing/changed original evidence PNG')
    with Image.open(path) as original:
        require(original.format == 'PNG' and list(original.size) == row['image_size'], 'Wrong original framebuffer dimensions/format')
        return original.convert('RGB').copy()


def calibration_samples(row, root, output):
    image = recorded_image(row, root, output)
    require(row['settled'] is True and len(row['samples']) == 2, 'Incomplete calibration stage')
    require(row['tonemap'] == 0 and row['exposure'] == 1 and row['background_sky_resource'] is False,
            'Calibration is not isolated linear-output rendering')
    require(row['fog_aerial_perspective'] == 0 and row['fog_sun_scatter'] == 0 and row['fog_height_density'] == 0,
            'Unmodelled extra scattering in the calibration')
    samples = []
    for index, sample in enumerate(row['samples']):
        require(sample['plate'] == index, 'Duplicate/missing calibration plate')
        x, y = sample['pixel']
        require(1 <= x < image.width - 1 and 1 <= y < image.height - 1, 'Calibration sample outside frame')
        actual = [[c / 255 for c in image.getpixel((x + dx, y + dy))]
                  for dy in range(-1, 2) for dx in range(-1, 2)]
        require(len(sample['pixels_srgb']) == 9 and all(abs(a - b) <= 1e-7
                    for pa, pb in zip(actual, sample['pixels_srgb']) for a, b in zip(pa, pb)),
                'Recorded calibration samples disagree with original PNG bytes')
        require(len(sample.get('pixel_distances_m', [])) == 9 and all(math.isfinite(d) and d > 0 for d in sample['pixel_distances_m']), 'Missing actual pixel-to-plate distances')
        samples.append(actual)
    return samples


def verify_calibration(report, root, output):
    require(report.get('complete') is True, 'Native calibration collection incomplete')
    expected = {f'geometry-{distance}-{mode}' for distance in (25, 100, 300) for mode in ('clear', 'fog')} | set(HELPER_CASES)
    rows = {row['id']: row for row in report['rows']}
    require(len(rows) == len(report['rows']) and set(rows) == expected, 'Missing/duplicate calibration case')
    samples = {key: calibration_samples(row, root, output) for key, row in rows.items()}
    checks = []
    observed = []
    for distance in (25, 100, 300):
        for mode in ('clear', 'fog'):
            key = f'geometry-{distance}-{mode}'; row = rows[key]
            require(row['kind'] == 'geometry' and row['candidate'] is True, 'Wrong physical calibration kind')
            require(row['fog_enabled'] is (mode == 'fog'), 'Physical fog state mismatch')
            require(abs(row['fog_density'] - (.0018 + .37 * .071)) < 1e-6, 'Physical calibration changed the original shore density')
            fog = [srgb_to_linear(c) * row['fog_energy'] for c in row['fog_color_srgb']]
            for index, sample in enumerate(row['samples']):
                require(abs(sample['actual_distance_m'] - distance) < .001, 'Calibration plate is not at its claimed physical distance')
                declared = [.04, .08, .12] if index == 0 else [.40, .50, .65]
                require(len(sample['declared_linear_albedo']) == 3 and all(abs(a - b) < 1e-7 for a, b in zip(sample['declared_linear_albedo'], declared)), 'Unknown calibration albedo')
                for pixel_index, pixel in enumerate(samples[key][index]):
                    ray_distance = sample['pixel_distances_m'][pixel_index]
                    require(abs(ray_distance - distance) < max(.15, distance * .006), 'Pixel ray escaped its known plate patch')
                    transmission = math.exp(-ray_distance * row['fog_density']) if mode == 'fog' else 1.0
                    expected_color = [c * transmission + f * (1 - transmission) for c, f in zip(declared, fog)]
                    for channel, value in enumerate(pixel):
                        okay, bounds = within_optical_prediction(value, expected_color[channel], expected_color[channel])
                        require(okay, f'{key} plate{index} pixel{pixel_index} channel{channel}: independent physical extinction/color prediction failed: {value}, interval{bounds}')
            contrast = [(srgb_to_linear(samples[key][1][4][c]) - srgb_to_linear(samples[key][0][4][c])) / ([.36, .42, .53][c]) for c in range(3)]
            observed.append({'id': key, 'predicted_transmission': transmission, 'observed_contrast_transmission_rgb': contrast,
                             'scope': 'Original PNG values, independently decoded. Very low transmission is below8-bit quantization; not a precise recovered optical density.'})
            checks.append({'test': key + ' agrees with known-distance engine extinction and linear fog color', 'passed': True})
    baseline = samples['helper-clear']
    require(samples['helper-reference-clear'] == baseline == samples['helper-clear-return'], 'Clear reference/candidate/returned helper pixels changed')
    checks.append({'test': 'actual shared helper clear reference and return are pixel-identical', 'passed': True})
    for key, (candidate, mist, rain) in HELPER_CASES.items():
        row = rows[key]
        require(row['kind'] == 'shared-helper' and row['candidate'] is candidate, 'Wrong helper source variant')
        require(row['climate']['fog'] == mist and row['climate']['rain'] == rain, 'Helper weather input was not the declared case')
        transmission = math.exp(-(mist * .071 + rain * .012) * 1200.0)
        fog = [srgb_to_linear(c) * row['fog_energy'] for c in row['fog_color_srgb']]
        if candidate:
            for index in range(2):
                for pixel_index, pixel in enumerate(samples[key][index]):
                    for channel, value in enumerate(pixel):
                        low, high = color_interval(baseline[index][pixel_index][channel])
                        low = low * transmission + fog[channel] * (1 - transmission)
                        high = high * transmission + fog[channel] * (1 - transmission)
                        okay, bounds = within_optical_prediction(value, low, high)
                        require(okay, f'{key} plate{index} pixel{pixel_index} channel{channel}: independent shared-horizon extinction/color prediction failed: {value}, interval{bounds}')
        observed.append({'id': key, 'predicted_transmission': transmission,
                         'actual_srgb_samples': samples[key], 'weather_uniform_used_as_evidence': False})
        checks.append({'test': key + ' agrees with independent1200m weather-only transmission and engine fog target', 'passed': True})
    return {'passed': True, 'checks': checks, 'observations': observed,
            'linear_storage_quantum': MOBILE_QUANTUM, 'png_rounding_half_bin': .5 / 255,
            'scope': 'Independent arithmetic against original rendered PNG samples, not a re-read of the application weather_haze uniform. This validates the declared1200m optical approximation, not a surveyed mountain distance.'}


def verify_clear_scene_pairs(report, root, output):
    """Independently bind clear parity to known cases and original PNG bytes.

    Native booleans/difference summaries cannot relabel a changed clear frame as
    a weather case. Synthetic unit fixtures exercise rejection only; the actual
    controller must supply source-bound Mobile photos at the declared size.
    """
    pairs = {row['stage']: row for row in report['image_pairs']}
    require(len(pairs) == len(report['image_pairs']) and set(pairs) == PAIR_IDS,
            'Incomplete/duplicate actual scene pairs for independent clear parity')
    checks = []
    for name, row in pairs.items():
        clear = name in CLEAR_PAIR_IDS
        require(row['clear_guard'] is clear, 'Native flag relabelled a declared clear/weather stage: ' + name)
        climate = row['climate']
        fog, rain = climate['fog'], climate['rain']
        require(all(type(v) in (int, float) and math.isfinite(v) and 0 <= v <= 1 for v in (fog, rain)),
                'Invalid actual clear/weather inputs: ' + name)
        require((fog == 0 and rain == 0) is clear, 'Declared clear/weather input contradicted stage: ' + name)
        if not clear:
            continue
        require(row['before']['image_size'] == [1280, 720] == row['after']['image_size'],
                'Clear parity must use the original full-resolution Mobile frames: ' + name)
        before = recorded_image(row['before'], root, output)
        after = recorded_image(row['after'], root, output)
        require(before.tobytes() == after.tobytes(), 'Independent clear original PNG parity failed: ' + name)
        require(row['before']['optical'] == row['after']['optical'] == row['optical'],
                'Clear camera/light/fog/exposure identity changed: ' + name)
        checks.append({'test': name + ' independently preserves original full-resolution clear pixels and optical settings', 'passed': True,
                       'before_sha256': row['before']['sha256'], 'after_sha256': row['after']['sha256']})
    require(len(checks) == len(CLEAR_PAIR_IDS), 'Missing independent clear view')
    return {'passed': True, 'checks': checks, 'clear_stages': sorted(CLEAR_PAIR_IDS),
            'scope': 'Actual byte-preserved PNG comparison, independent of native summary flags. Artistic adverse-weather/water-seam inspection remains separate.'}


def verify_render(report, root, output):
    require(report.get('passed') is True and report['checks'] and all(row.get('passed') is True for row in report['checks']), 'Native actual-scene checks failed')
    require(report.get('source_unchanged') is True and report['reference_commit'] == REFERENCE, 'Render source identity failed')
    require(report['renderer'] == 'mobile' and report['display_server'] != 'headless', 'Actual Mobile rendering absent')
    require(report['visual_review_required'] is True and report['visual_acceptance'] is None, 'Do not replace independent visual review with flags')
    independent_clear = verify_clear_scene_pairs(report, root, output)
    resource_contract = uniform_buffer_contract(root)
    resource_pairs = []
    pairs = {row['stage']: row for row in report['image_pairs']}
    require(len(pairs) == len(report['image_pairs']) and set(pairs) == PAIR_IDS, 'Incomplete actual scene pair set')
    for name, row in pairs.items():
        for kind in ('before', 'after'):
            photo = row[kind]; settling = photo['settling']
            require(settling['ready'] is True and settling['actual_draws'] >= 24 and settling['stable_consecutive'] >= 12,
                    'Unsettled real-scene photo: ' + name)
            image = recorded_image(photo, root, output)
            if kind == 'before': before = image
            else:
                raw_changed = before.tobytes() != image.tobytes()
                require(raw_changed is (not row['clear_guard']), 'Original PNGs contradict clear/weather comparison: ' + name)
        resource_pairs.append(verify_resource_pair(row, resource_contract))
    result = verify_calibration(report['calibration'], root, output)
    result['independent_clear_scene_parity'] = independent_clear
    result['exact_material_uniform_allocation'] = {'contract': resource_contract, 'pairs': resource_pairs}
    return result


def run_process(command, log_path, timeout, env):
    started = time.monotonic()
    timed_out = False
    with log_path.open('xb') as stream:
        process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            code = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(process.pid, signal.SIGTERM)
            try: code = process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL); code = process.wait(timeout=5)
    text = log_path.read_text(errors='replace')
    return {'command': command, 'returncode': code, 'timed_out': timed_out,
            'elapsed_wall_seconds': time.monotonic() - started, 'log': str(log_path.relative_to(ROOT)),
            'log_sha256': sha(log_path), 'unexpected_runtime_error': bool(ERRORS.search(text))}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage', choices=('static', 'native', 'render', 'all'), required=True)
    parser.add_argument('--attempt', required=True)
    parser.add_argument('--godot', default=os.environ.get('OROM_GODOT', 'godot'))
    parser.add_argument('--local-render', action='store_true', help='Use the existing Xorg wrapper; otherwise DISPLAY must already exist')
    args = parser.parse_args()
    require(re.fullmatch(r'[a-z0-9][a-z0-9_-]{0,47}', args.attempt), 'Invalid attempt name')
    output = ROOT / 'build/weather-fog' / args.attempt
    require(not output.exists(), 'Attempt evidence already exists; choose a fresh name, never overwrite failures')
    output.mkdir(parents=True)
    report = {'passed': False, 'stage': args.stage, 'reference_commit': REFERENCE, 'runs': [],
              'visual_acceptance': None, 'engine_launched': False, 'source_checks': [],
              'scope': 'Automated evidence only; actual full-resolution village/shore/water-continuation inspection remains required.'}
    before = {}
    engine = None
    try:
        report['source_checks'] = source_checks()
        before = inventory(prepared=args.stage != 'static')
        report['source_and_input_hashes'] = before
        report['git_head'] = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
        report['git_status'] = subprocess.check_output(['git', 'status', '--porcelain'], cwd=ROOT, text=True)
        if args.stage != 'static':
            location = shutil.which(args.godot)
            require(location is not None and sha(location) == ENGINE_SHA, 'Official pinned4.6.3 executable is required')
            engine = str(Path(location).resolve()); report['engine_sha256_before'] = sha(engine)
            env = os.environ.copy(); env['XDG_DATA_HOME'] = str(output / 'user-data')
            env['OROM_GODOT'] = engine; env['OROM_RENDER_METHOD'] = 'mobile'; env['OROM_RENDER_TIMEOUT'] = '570'
            extra = ['--', '--weather-fog-attempt=' + args.attempt]
            if args.stage in ('native', 'all'):
                command = [engine, '--headless', '--audio-driver', 'Dummy', '--path', str(ROOT), '--verbose', '--script', 'res://qa/weather_fog_quality_test.gd', *extra]
                report['engine_launched'] = True
                run = run_process(command, output / 'native.log', 60, env); report['runs'].append(run)
                require(run['returncode'] == 0 and not run['timed_out'] and not run['unexpected_runtime_error'], 'Native process/log failed')
                native = json.loads((output / 'native.json').read_text())
                require(native.get('passed') is True and native['checks'] and all(row.get('passed') is True for row in native['checks']), 'Native parity assertion failed')
            if args.stage in ('render', 'all'):
                if args.local_render:
                    command = [sys.executable, 'tools/local_render.py', '--verbose', '--script', 'res://qa/weather_fog_quality_capture.gd', *extra]
                else:
                    require(env.get('DISPLAY'), 'An actual display is required; use --local-render or provision Xvfb externally')
                    command = [engine, '--path', str(ROOT), '--rendering-method', 'mobile', '--rendering-driver', 'vulkan', '--audio-driver', 'Dummy', '--resolution', '1280x720', '--verbose', '--script', 'res://qa/weather_fog_quality_capture.gd', *extra]
                report['engine_launched'] = True
                run = run_process(command, output / 'render.log', 600, env); report['runs'].append(run)
                require(run['returncode'] == 0 and not run['timed_out'] and not run['unexpected_runtime_error'], 'Actual render process/log failed')
                report['optical_verification'] = verify_render(json.loads((output / 'render.json').read_text()), ROOT, output)
            report['engine_sha256_after'] = sha(engine)
            require(report['engine_sha256_after'] == ENGINE_SHA, 'Engine bytes changed during observation')
        after = inventory(prepared=args.stage != 'static')
        report['source_and_inputs_unchanged'] = before == after
        require(report['source_and_inputs_unchanged'], 'Source/prepared inputs changed during observation')
        report['passed'] = True
    except Exception as error:
        report['failure'] = str(error)
        if before:
            try: report['source_and_inputs_unchanged'] = before == inventory(prepared=args.stage != 'static')
            except Exception as inventory_error: report['integrity_failure'] = str(inventory_error)
    if engine is not None:
        try:
            report['engine_sha256_after'] = sha(engine)
            if report['engine_sha256_after'] != ENGINE_SHA:
                report['passed'] = False
                report['engine_integrity_failure'] = 'Engine bytes changed during the attempt'
        except Exception as error:
            report['passed'] = False
            report['engine_integrity_failure'] = str(error)
    (output / 'proof.json').write_text(json.dumps(report, indent=2, ensure_ascii=False, allow_nan=False) + '\n')
    marker = {'static': 'OROM_WEATHER_FOG_STATIC', 'native': 'OROM_WEATHER_FOG_NATIVE_PROOF',
              'render': 'OROM_WEATHER_FOG_RENDER_PROOF', 'all': 'OROM_WEATHER_FOG_QUALITY'}[args.stage]
    print(marker + ('_OK' if report['passed'] else '_FAILED'))
    print(json.dumps({'passed': report['passed'], 'stage': args.stage, 'proof': str(output / 'proof.json'), 'engine_launched': report['engine_launched'], 'failure': report.get('failure')}))
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
