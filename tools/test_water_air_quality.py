#!/usr/bin/env python3
"""Independent water-path optics and measured full-water ABBA evidence.

Static checks do not launch an engine. Explicit actual-render stages preserve
every failed attempt and never substitute for the original weather/night gates.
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
import statistics
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('water_air_weather_proof', ROOT / 'tools/test_weather_fog_quality.py')
FOG = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(FOG)
STAR = FOG.STAR
require, sha = FOG.require, FOG.sha
DISTANCES = (25, 95, 150, 205)
COLORS = ((.04, .08, .12), (.40, .50, .65))
HORIZON, HAZE = (.30, .45, .60), (.20, .25, .30)
CASES = {
    'reference-clear': (False, 0., 0., 0.), 'candidate-clear': (True, 0., 0., 0.),
    'mist-thin': (True, .002, 0., 1.), 'mist-dense': (True, .37, 0., 1.),
    'rain': (True, 0., .02, 1.), 'disabled': (True, .37, .02, 0.),
    'alpha-tiny': (True, .002, 0., .0001), 'clear-return': (True, 0., 0., 0.),
}
COUNTERS = ('draw_calls', 'primitives', 'texture_bytes', 'buffer_bytes')


def source_checks(root=ROOT):
    original = (root / FOG.FIXTURES / 'water.gdshader').read_text()
    current = (root / 'shaders/water.gdshader').read_text()
    require(sha(root / 'shaders/water.gdshader') == STAR.WATER_AIR_SHA256,
            'Candidate is not the exact authorized water-air source')
    require(STAR.normalize_authorized_water_air(current) == original,
            'Water changed outside the authorized surface-air term')
    checks = FOG.source_checks(root)
    helper = (root / 'qa/water_air_quality_common.gd').read_text()
    for name, expected in (('BEFORE_BLOCK', STAR.WATER_AIR_BEFORE), ('AFTER_BLOCK', STAR.WATER_AIR_AFTER)):
        match = re.search(r'^const ' + name + r' := ("(?:\\.|[^"\\])*")$', helper, re.M)
        require(match is not None and json.loads(match[1]) == expected,
                'Native calibration does not insert the exact production block')
    # The exact authorized block has mutually exclusive uniform paths:
    # original clear=1 exp/mix, disabled weather=1, active weather=2.
    # Static source contains three; no fragment executes all three.
    require(current.count('exp(') == original.count('exp(') + 2
            and current.count('mix(') == original.count('mix(') + 2
            and STAR.WATER_AIR_AFTER.count('if (mist == 0.0 && rain == 0.0) {') == 1
            and STAR.WATER_AIR_AFTER.count('if (weather_haze.a > 0.0) {') == 1,
            'Water air adds an unaccounted operation or changes a uniform branch')
    checks.append({'test': 'exact clear path and bounded weather-only exponential/mix work', 'passed': True})
    return checks


def finite_number(value):
    return type(value) in (int, float) and math.isfinite(value)


def close_vector(value, expected, tolerance=1e-7):
    return isinstance(value, list) and len(value) == len(expected) and all(
        finite_number(a) and abs(a - b) <= tolerance for a, b in zip(value, expected))


def prediction(color, distance, mist, rain, alpha, candidate=True):
    """Independent radiative transmission arithmetic, never read shader results."""
    if not candidate:
        clear_t = math.exp(-distance * (.0018 + mist * .061 + rain * .011))
        return [c * clear_t + h * .79 * (1 - clear_t) for c, h in zip(color, HORIZON)]
    clear_t = math.exp(-distance * .0018)
    clear = [c * clear_t + h * .79 * (1 - clear_t) for c, h in zip(color, HORIZON)]
    weather_t = math.exp(-distance * max(0., mist * .071 + rain * .012)) if alpha > 0 else 1.
    return [c * weather_t + f * (1 - weather_t) for c, f in zip(clear, HAZE)]


def native_report(report, label):
    require(report.get('passed') is True and report.get('source_unchanged') is True,
            label + ' native/source checks failed')
    require(isinstance(report.get('checks'), list) and report['checks']
            and all(row.get('passed') is True for row in report['checks']),
            label + ' has a false/missing native check')
    require(report.get('renderer') == 'mobile' and report.get('display_server') not in (None, '', 'headless'),
            label + ' is not actual Mobile rendering')


def verify_native_sources(report, root, before):
    common = (root / 'qa/water_air_quality_common.gd').read_text()
    match = re.search(r'const SOURCES := (\[.*?\])', common, re.S)
    require(match is not None, 'Declared water observer inventory absent')
    declared = json.loads(match[1])
    recorded = report.get('source_hashes', {})
    require(isinstance(recorded, dict) and len(declared) == len(set(declared))
            and set(recorded) == set(declared), 'Water source inventory is incomplete or augmented')
    require(all(before.get(name) == digest and re.fullmatch(r'[a-f0-9]{64}', str(digest))
                for name, digest in recorded.items()), 'Native water source snapshot differs')
    return {'files': len(recorded), 'matches_original_controller_inventory': True}


def backend_inputs(env):
    values = env.get('VK_ICD_FILENAMES', '').split(os.pathsep)
    require(values and all(values), 'Explicit Vulkan ICD paths required for reproducible water timing')
    result = {}
    for value in values:
        path = Path(value).resolve()
        manifest = json.loads(path.read_text())
        library = Path(manifest['ICD']['library_path'])
        if not library.is_absolute(): library = path.parent / library
        library = library.resolve()
        require(library.is_file(), 'Vulkan implementation path cannot be resolved exactly')
        for item in (path, library): result[str(item)] = {'bytes': item.stat().st_size, 'sha256': sha(item)}
    return result


def verify_calibration(report, root, output):
    from PIL import Image
    native_report(report, 'water calibration')
    require(report.get('camera') == {'fov': 45., 'keep_height': True, 'identity_transform': True}
            and report['camera']['keep_height'] is True and report['camera']['identity_transform'] is True,
            'Calibration projection changed')
    pair = report.get('production_source_pair', {})
    require(pair.get('valid') is True and pair.get('before_sha256') == STAR.UNCHANGED['shaders/water.gdshader']
            and pair.get('after_sha256') == STAR.WATER_AIR_SHA256
            and pair.get('before_block_sha256') == hashlib.sha256(STAR.WATER_AIR_BEFORE.encode()).hexdigest()
            and pair.get('after_block_sha256') == hashlib.sha256(STAR.WATER_AIR_AFTER.encode()).hexdigest(),
            'Calibration source pair or extracted production block changed')
    rows = report.get('rows', [])
    expected = {f'{distance}-{case}' for distance in DISTANCES for case in CASES}
    by_id = {row['id']: row for row in rows}
    require(len(rows) == len(by_id) and set(by_id) == expected, 'Missing/duplicate water calibration case')
    images, observations = {}, []
    for distance in DISTANCES:
        for name, (candidate, mist, rain, alpha) in CASES.items():
            key = f'{distance}-{name}'; row = by_id[key]
            require(row.get('distance_m') == distance and row.get('weather') == {
                'id': name, 'candidate': candidate, 'mist': mist, 'rain': rain, 'alpha': alpha}
                and type(row['weather']['candidate']) is bool, 'Water calibration weather/distance changed')
            require(close_vector(row.get('known_horizon_linear'), HORIZON)
                    and close_vector(row.get('known_haze_linear'), HAZE), 'Unknown calibration radiance')
            require(row.get('fog_enabled') is False and row.get('sky_resource') is False
                    and row.get('tonemap') == 0 and row.get('exposure') == 1,
                    'Calibration adds unmodelled engine fog, sky or nonlinear output')
            block = STAR.WATER_AIR_AFTER if candidate else STAR.WATER_AIR_BEFORE
            require(row.get('production_block_sha256') == hashlib.sha256(block.encode()).hexdigest(),
                    'Calibration row used another air term')
            image = FOG.recorded_image(row, root, output)
            require(image.size == (512, 256), 'Wrong water calibration dimensions')
            images[key] = image.tobytes()
            draws = row.get('draws', [])
            require(row.get('settled') is True and 8 <= len(draws) <= 40
                    and draws[-1].get('stable_streak', -1) >= 6
                    and len({d.get('pixel_sha256') for d in draws[-7:]}) == 1,
                    'Water calibration has no stable actual-draw tail')
            for i, draw in enumerate(draws):
                require(draw.get('draw') == i + 1 and finite_number(draw.get('wall_ms'))
                        and draw['wall_ms'] >= 0 and (i == 0 or draw['wall_ms'] >= draws[i - 1]['wall_ms'])
                        and re.fullmatch(r'[a-f0-9]{64}', str(draw.get('pixel_sha256', ''))) is not None,
                        'Invalid calibration draw sequence')
            path = root / row['file'][6:]
            with Image.open(path) as raw:
                require(raw.mode in ('RGB', 'RGBA') and hashlib.sha256(raw.tobytes()).hexdigest() == draws[-1]['pixel_sha256'],
                        'Last stable draw differs from actual PNG pixels')
            samples = row.get('samples', [])
            require(len(samples) == 2, 'Missing known-color calibration plate')
            for index, sample in enumerate(samples):
                require(sample.get('plate') == index and close_vector(sample.get('declared_linear_albedo'), COLORS[index]),
                        'Calibration plate identity/radiance changed')
                origin = [(-1 if index == 0 else 1) * math.sin(math.radians(10)) * distance,
                          0., -math.cos(math.radians(10)) * distance]
                require(close_vector(sample.get('plate_origin'), origin, distance * 1e-6)
                        and finite_number(sample.get('actual_distance_m')) and abs(sample['actual_distance_m'] - distance) < .001,
                        'Calibration plate is not at its known physical position')
                pixel = sample.get('pixel', [])
                require(len(pixel) == 2 and all(type(v) is int for v in pixel), 'Invalid plate pixel coordinate')
                x, y = pixel
                require(1 <= x < 511 and 1 <= y < 255, 'Plate sample is outside the actual framebuffer')
                actual = [[c / 255 for c in image.getpixel((x + dx, y + dy))]
                          for dy in range(-1, 2) for dx in range(-1, 2)]
                require(len(sample.get('pixels_srgb', [])) == 9
                        and all(close_vector(recorded, value) for recorded, value in zip(sample['pixels_srgb'], actual)),
                        'Recorded water pixels differ from original PNG bytes')
                distances = sample.get('pixel_distances_m', [])
                require(len(distances) == 9, 'Missing physical water-path distances')
                for j, (dx, dy) in enumerate(( (dx, dy) for dy in range(-1, 2) for dx in range(-1, 2) )):
                    slope = math.tan(math.radians(45) / 2) / 128
                    ray_d = -origin[2] * math.sqrt(1 + ((x + dx + .5 - 256) * slope) ** 2
                                                   + ((y + dy + .5 - 128) * slope) ** 2)
                    require(finite_number(distances[j]) and abs(distances[j] - ray_d) < max(.0001, ray_d * 1e-6),
                            'Actual pixel distance disagrees with the known projection/plane')
                    predicted = prediction(COLORS[index], ray_d, mist, rain, alpha, candidate)
                    for channel, value in enumerate(actual[j]):
                        okay, bounds = FOG.within_optical_prediction(value, predicted[channel], predicted[channel])
                        require(okay, f'{key} plate{index} pixel{j} channel{channel}: independent water transmission/color failed: {value}, {bounds}')
            observations.append({'case': key, 'weather_transmission_at_centre': math.exp(-distance * (mist * .071 + rain * .012)) if alpha > 0 else 1.,
                                 'png_sha256': row['sha256']})
        clear = images[f'{distance}-reference-clear']
        require(all(images[f'{distance}-{name}'] == clear for name in ('candidate-clear', 'clear-return', 'disabled')),
                'Clear/returned/disabled water must retain the actual original pixels')
        require(images[f'{distance}-mist-thin'] == images[f'{distance}-alpha-tiny'],
                'Weather alpha was used as density rather than enabled state')
    return {'passed': True, 'cases': len(rows), 'observations': observations,
            'linear_storage_quantum': FOG.MOBILE_QUANTUM,
            'scope': 'Independent arithmetic and original PNG verification of exact production water-air block; synthetic incident radiance, real projection/distances. Original full-scene visual and weather/night gates remain separate.'}


def verify_profile(report, root, output):
    native_report(report, 'water ABBA')
    require(type(report.get('engine_max_fps')) is int and report['engine_max_fps'] == 0,
            'Water shader experiment final actual frame cap is not zero')
    require(report.get('resolution') == [1280, 720] and report.get('before_water_sha256') == STAR.UNCHANGED['shaders/water.gdshader']
            and report.get('after_water_sha256') == STAR.WATER_AIR_SHA256, 'ABBA shader/viewport identity changed')
    rows = report.get('passes', [])
    require(len(rows) == 8, 'Incomplete water ABBA')
    views, all_ids, observations = {}, set(), []
    prior_end_us, prior_draw = -1, -1
    for row, (view, index) in zip(rows, ((view, i) for view in ('shore-fog', 'continuation-fog') for i in range(4))):
        require(row.get('view') == view and row.get('pass') == index and row.get('candidate') is (index in (1, 2)),
                'Water pass order is not the complete ABBA')
        require(row.get('fixed_fps') is False and row.get('movie_path') == '' and row.get('sample_frames') == 60,
                'Water timing uses an artificial cadence or incomplete sampling')
        require(all(type(row.get(k)) is int and row[k] == 0 for k in ('engine_max_fps_before', 'engine_max_fps_after'))
                and len(row.get('engine_max_fps_samples', [])) == 60
                and all(type(value) is int and value == 0 for value in row['engine_max_fps_samples']),
                'Water shader experiment sampled actual frame cap is not zero')
        intervals = row.get('frame_intervals_us', [])
        require(len(intervals) == 60 and all(type(v) is int and v > 0 for v in intervals), 'Invalid actual water frame intervals')
        require(all(type(row.get(k)) is int for k in ('start_us', 'end_us', 'elapsed_us'))
                and sum(intervals) == row['elapsed_us'] == row['end_us'] - row['start_us'], 'Water interval sum/monotonic range differs')
        require(row['start_us'] > prior_end_us, 'Water ABBA reuses or reverses an earlier sampled time range')
        prior_end_us = row['end_us']
        draws = [row.get('draw_index_before')] + row.get('draw_indices', [])
        require(len(draws) == 61 and all(type(v) is int and v >= 0 for v in draws)
                and all(a < b for a, b in zip(draws, draws[1:])), 'Water timing did not observe distinct actual draws')
        require(draws[0] > prior_draw, 'Water ABBA reuses earlier engine draws')
        prior_draw = draws[-1]
        counters = row.get('resources', [])
        require(len(counters) == 60 and all(all(finite_number(r.get(k)) and r[k] >= 0 and int(r[k]) == r[k] for k in COUNTERS) for r in counters),
                'Missing/invalid actual water resource counters')
        identity = row.get('material_id')
        require(type(identity) is int and -(1 << 63) <= identity < (1 << 63) and identity != 0, 'Invalid exact material identity')
        all_ids.add(identity)
        image = FOG.recorded_image(row['photo'], root, output)
        settling = row['photo'].get('settling', {})
        require(settling.get('ready') is True and settling.get('actual_draws', 0) >= 24
                and settling.get('stable_consecutive', 0) >= 12, 'Water timing starts from an unsettled actual frame')
        views.setdefault(view, []).append((row, image.tobytes()))
        observations.append({'view': view, 'pass': index, 'candidate': row['candidate'], 'sample_frames': 60,
            'elapsed_seconds': sum(intervals) / 1e6, 'mean_fps': 60e6 / sum(intervals),
            'median_frame_ms': statistics.median(intervals) / 1000,
            'maximum_frame_ms': max(intervals) / 1000, 'png_sha256': row['photo']['sha256']})
    require(len(all_ids) == 1, 'The physical water material was replaced during ABBA')
    ratios = []
    for view, passes in views.items():
        first = passes[0][0]
        require(all(row['optical'] == first['optical'] and row.get('common_haze') == first.get('common_haze') for row, _ in passes),
                'Water ABBA changes camera or weather/lighting inputs')
        require(len(first.get('common_haze', [])) == 4 and first['common_haze'][3] > 0
                and all(finite_number(v) for v in first['common_haze']), 'Water ABBA omits the actual enabled weather input')
        counters = [r for row, _ in passes for r in row['resources']]
        require(all(tuple(r[k] for k in COUNTERS) == tuple(counters[0][k] for k in COUNTERS) for r in counters),
                'Water air changed draws, geometry, texture or buffer allocation')
        require(passes[0][1] == passes[3][1] and passes[1][1] == passes[2][1], 'Repeated same-variant water frames changed')
        require(passes[0][1] != passes[1][1], 'Actual water-air view did not change under fog')
        old_us = sum(sum(passes[i][0]['frame_intervals_us']) for i in (0, 3))
        new_us = sum(sum(passes[i][0]['frame_intervals_us']) for i in (1, 2))
        ratios.append({'view': view, 'before_120_frames_seconds': old_us / 1e6,
                       'after_120_frames_seconds': new_us / 1e6, 'after_to_before_wall_ratio': new_us / old_us})
    return {'passed': True, 'observations': observations, 'ratios': ratios,
            'scope': 'Measured same-host full-water shader ABBA; no timing performance threshold or physical-device inference. Source/resource/camera/readiness assertions are separate from the actual timing values.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage', choices=('static', 'calibration', 'profile', 'all'), required=True)
    parser.add_argument('--attempt', required=True)
    parser.add_argument('--godot', default=os.environ.get('OROM_GODOT', 'godot'))
    parser.add_argument('--local-render', action='store_true')
    args = parser.parse_args()
    require(re.fullmatch(r'[a-z0-9][a-z0-9_-]{0,47}', args.attempt), 'Invalid attempt identifier')
    output = ROOT / 'build/water-air' / args.attempt
    require(not output.exists(), 'Refusing to overwrite previous water evidence')
    output.mkdir(parents=True)
    report = {'passed': False, 'stage': args.stage, 'engine_launched': False, 'runs': [],
              'visual_acceptance': None, 'original_weather_and_night_gates_required': True}
    before, engine, env, backend = {}, None, None, {}
    try:
        report['source_checks'] = source_checks()
        before = FOG.inventory(prepared=args.stage != 'static'); report['source_and_input_hashes'] = before
        report['git_head'] = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
        report['git_status'] = subprocess.check_output(['git', 'status', '--porcelain'], cwd=ROOT, text=True)
        if args.stage != 'static':
            found = shutil.which(args.godot)
            require(found is not None and sha(found) == FOG.ENGINE_SHA, 'Pinned official4.6.3 executable required')
            engine = str(Path(found).resolve()); report['engine_sha256_before'] = sha(engine)
            env = os.environ.copy(); env.update(OROM_GODOT=engine, OROM_RENDER_METHOD='mobile', XDG_DATA_HOME=str(output / 'user-data'))
            backend = backend_inputs(env); report['vulkan_inputs_before'] = backend
            for stage, inner, outer, script, filename, marker, verify in (
                ('calibration', 120, 140, 'qa/water_air_quality_calibration.gd', 'water-calibration.json', 'OROM_WATER_AIR_CALIBRATION_OK', verify_calibration),
                ('profile', 320, 340, 'qa/water_air_quality_profile.gd', 'water-profile.json', 'OROM_WATER_AIR_PROFILE_OK', verify_profile)):
                if args.stage not in (stage, 'all'): continue
                env['OROM_RENDER_TIMEOUT'] = str(inner)
                extra = ['--', '--water-air-attempt=' + args.attempt]
                if args.local_render:
                    command = [sys.executable, 'tools/local_render.py', '--verbose', '--script', 'res://' + script, *extra]
                else:
                    require(env.get('DISPLAY'), 'Actual display required; provision it or choose --local-render')
                    command = [engine, '--path', str(ROOT), '--rendering-method', 'mobile', '--rendering-driver', 'vulkan',
                               '--audio-driver', 'Dummy', '--resolution', '1280x720', '--verbose', '--script', 'res://' + script, *extra]
                report['engine_launched'] = True
                run = FOG.run_process(command, output / (stage + '.log'), outer, env); report['runs'].append(run)
                require(run['returncode'] == 0 and not run['timed_out'] and not run['unexpected_runtime_error'], 'Water ' + stage + ' process/runtime failed')
                require(marker in (output / (stage + '.log')).read_text(), 'Actual water completion marker absent')
                value = json.loads((output / filename).read_text())
                report[stage + '_source_proof'] = verify_native_sources(value, ROOT, before)
                report[stage + '_verification'] = verify(value, ROOT, output)
            report['engine_sha256_after'] = sha(engine)
            require(report['engine_sha256_after'] == FOG.ENGINE_SHA, 'Water observer engine changed')
            report['vulkan_inputs_after'] = backend_inputs(env)
            require(backend == report['vulkan_inputs_after'], 'Vulkan implementation changed during water observation')
        report['source_and_inputs_unchanged'] = before == FOG.inventory(prepared=args.stage != 'static')
        require(report['source_and_inputs_unchanged'], 'Water observer source/prepared inputs changed')
        report['passed'] = True
    except Exception as error:
        report['failure'] = str(error)
        if before:
            try: report['source_and_inputs_unchanged'] = before == FOG.inventory(prepared=args.stage != 'static')
            except Exception as changed: report['integrity_failure'] = str(changed)
    if engine is not None:
        report['engine_sha256_after'] = sha(engine)
        if report['engine_sha256_after'] != FOG.ENGINE_SHA: report['passed'] = False
    if backend:
        try:
            report['vulkan_inputs_after'] = backend_inputs(env)
            if backend != report['vulkan_inputs_after']:
                report['passed'] = False; report['vulkan_integrity_failure'] = 'Vulkan input bytes changed'
        except Exception as error:
            report['passed'] = False; report['vulkan_integrity_failure'] = str(error)
    (output / 'proof.json').write_text(json.dumps(report, indent=2, ensure_ascii=False, allow_nan=False) + '\n')
    print('OROM_WATER_AIR_PROOF_' + ('OK' if report['passed'] else 'FAILED'))
    print(json.dumps({'passed': report['passed'], 'stage': args.stage, 'engine_launched': report['engine_launched'], 'failure': report.get('failure')}))
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
