#!/usr/bin/env python3
"""Exact-candidate public Actions admission and retained Night gate receipts.

This helper never chooses an engine during planning/source checks. The two
explicit Night stages reuse the reviewed owned-display wrapper unchanged.
Weather and water stages continue to use their original independent tools.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import signal
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
CANDIDATE = 'f812ade55037ab8a8ceb66327cff3b39b5a0e374'
CANDIDATE_TREE = 'fcec99dc122ed9b472a4650f8257b90257ca7210'
DISPLAY_SHA = 'cff1377990e80717194ad4f70e25be5b8f2ec735571a7abe1b88bcd0d8b81f13'
RAW_RESTORE_SHA = 'ddddb48cd2b644af94756b99ea12638794b43d57041870f1128d10b9d42a25e9'
RAW_RESTORE_TEST_SHA = '134ce84bf65f46d7ecb8cb92d46dfa69a9d0d4c0056e4ee3db6482a11b2377cf'
RAW_MEMBERS_SHA = '84d0974c29eecd1f657d1121f73279cf3287a3348451a808b1b12a7c46b5962a'
RAW_COUNTS = {'raw': 94, 'tracked_identical': 136, 'skipped_import_sidecar': 218}
ADDITIONS = frozenset({
    '.github/workflows/water-air-verification.yml',
    'tools/run_water_air_verification.py', 'tools/recovery_owned_display.py',
    'tests/test_water_air_verification.py', 'docs/WATER_AIR_ACTIONS_17.md',
    'tools/restore_verified_raw_assets.py', 'tests/test_verified_raw_assets.py',
})
OUT = ROOT / 'build/water-air-verification'
ERRORS = re.compile(r'(?im)^\s*(?:(?:SCRIPT|SHADER) )?ERROR:|ObjectDB instances leaked|resources still in use at exit|PagedAllocator.*still in use|Segmentation fault|SIGABRT|SIGSEGV')
NIGHTS = {
    'night-stars': {'script': 'qa/night_sky_quality_capture.gd', 'report': 'build/night-sky-quality-render.json',
        'marker': 'OROM_NIGHT_SKY_QUALITY_RENDER_OK', 'checks': 42, 'images': 10,
        'reference': '1cefb799ad4b6519b02ead0aded31d546c5cdf31'},
    'night-deband': {'script': 'qa/night_sky_quality_deband_capture.gd', 'report': 'build/night-sky-deband-render.json',
        'marker': 'OROM_NIGHT_SKY_DEBAND_RENDER_OK', 'checks': 58, 'images': 36,
        'reference': '97e6a8d45e1b158a74c1a3f31739caa68dc847d5'},
}

spec = importlib.util.spec_from_file_location('water_actions_air', ROOT / 'tools/test_water_air_quality.py')
AIR = importlib.util.module_from_spec(spec)
spec.loader.exec_module(AIR)
FOG = AIR.FOG
require = FOG.require
sha = FOG.sha


def now():
    return datetime.now(timezone.utc).isoformat()


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + '.tmp')
    temporary.write_text(json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False) + '\n')
    temporary.replace(path)


def checked_source_delta(rows):
    require(bool(rows) and set(rows) == ADDITIONS, 'Verification commit must add exactly its seven reviewed support files')
    require(all(status == 'A' for status in rows.values()), 'Verification branch changed or deleted candidate source')


def source_inventory(source_commit, root=ROOT):
    require(re.fullmatch(r'[0-9a-f]{40}', source_commit) is not None, 'An exact verification commit is required')
    def git(*args):
        return subprocess.check_output(['git', *args], cwd=root)
    require(git('rev-parse', 'HEAD').decode().strip() == source_commit, 'Checkout HEAD differs from workflow source')
    require(git('rev-parse', CANDIDATE + '^{tree}').decode().strip() == CANDIDATE_TREE, 'Pinned candidate tree differs')
    require(subprocess.run(['git', 'merge-base', '--is-ancestor', CANDIDATE, source_commit], cwd=root).returncode == 0,
            'Verification source is not descended from the approved candidate')
    raw_delta = git('diff', '--name-status', '--no-renames', CANDIDATE, source_commit).decode().splitlines()
    checked_source_delta({line.split('\t', 1)[1]: line.split('\t', 1)[0] for line in raw_delta})
    require(not git('status', '--porcelain', '--untracked-files=no').strip(), 'Tracked source is not clean')
    result = {}
    for raw in filter(None, git('ls-tree', '-rz', '--full-tree', source_commit).split(b'\0')):
        left, name = raw.split(b'\t', 1)
        mode, kind, blob = left.decode().split(); name = name.decode()
        path = root / name
        require(kind == 'blob' and mode in ('100644', '100755') and path.is_file() and not path.is_symlink(),
                'Unexpected tracked source kind: ' + name)
        data = path.read_bytes()
        actual = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
        actual_mode = '100755' if path.stat().st_mode & 0o111 else '100644'
        require(actual == blob and actual_mode == mode, 'Source bytes/mode differ: ' + name)
        result[name] = {'bytes': len(data), 'git_blob': blob, 'mode': mode, 'sha256': hashlib.sha256(data).hexdigest()}
    require(result['tools/recovery_owned_display.py']['sha256'] == DISPLAY_SHA, 'Reviewed display helper differs')
    require(result['tools/restore_verified_raw_assets.py']['sha256'] == RAW_RESTORE_SHA
            and result['tests/test_verified_raw_assets.py']['sha256'] == RAW_RESTORE_TEST_SHA,
            'Reviewed raw-restoration helper/tests differ')
    return result


def raw_restoration_proof(source_commit, sources, prepared, root=ROOT):
    folder = root / 'build/water-air-verification/raw-assets'
    receipt = json.loads((folder / 'receipt.json').read_text())
    require(receipt.get('passed') is True and receipt.get('source_unchanged') is True
            and receipt.get('helper_unchanged') is True and receipt.get('checkout_commit') == source_commit
            and receipt.get('helper_sha256') == RAW_RESTORE_SHA and receipt.get('counts') == RAW_COUNTS
            and receipt.get('artifact_id') == 16884718147 and receipt.get('original_run_id') == 49544759209
            and receipt.get('original_source_commit') == '1cefb799ad4b6519b02ead0aded31d546c5cdf31',
            'Exact original raw-restoration receipt is not accepted')
    before = json.loads((folder / 'source-before.json').read_text())
    after = json.loads((folder / 'source-after.json').read_text())
    require(before == after == sources, 'Tracked source differs before/after raw restoration or current admission')
    members = json.loads((folder / 'original-members.json').read_text())
    canonical = json.dumps(members, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()
    require(hashlib.sha256(canonical).hexdigest() == RAW_MEMBERS_SHA, 'Original complete raw ZIP member inventory differs')
    raw = json.loads((folder / 'raw-inputs.json').read_text())
    expected = {'assets/' + name: row for name, row in members.items()
                if not name.endswith('.import') and 'assets/' + name not in sources}
    require(raw == expected and len(raw) == RAW_COUNTS['raw'], 'Restored raw inputs are not the exact missing original subset')
    for path, row in raw.items():
        actual = root / path
        require(actual.is_file() and not actual.is_symlink() and actual.stat().st_size == row['bytes']
                and prepared.get(path) == row['sha256'], 'Restored raw input changed before observation: ' + path)
    return {'receipt_sha256': sha(folder / 'receipt.json'), 'raw_inputs_sha256': sha(folder / 'raw-inputs.json'),
            'members_sha256': RAW_MEMBERS_SHA, 'counts': RAW_COUNTS}


def prepared_inputs(engine, source_commit):
    require(Path(engine).is_file() and sha(engine) == FOG.ENGINE_SHA, 'Official4.6.3 engine bytes required')
    sources = source_inventory(source_commit)
    prepared = FOG.inventory(prepared=True)
    return {'source': sources, 'prepared': prepared,
            'raw_restoration': raw_restoration_proof(source_commit, sources, prepared),
            'engine_sha256': sha(engine), 'vulkan': AIR.backend_inputs(os.environ)}


def declared_sources(script, root=ROOT):
    match = re.search(r'(?m)^const SOURCES\s*:?=\s*(\[[\s\S]*?\])', (root / script).read_text())
    require(match is not None, 'Native declared source inventory absent')
    rows = json.loads(match[1])
    require(isinstance(rows, list) and rows and all(isinstance(v, str) for v in rows) and len(rows) == len(set(rows)),
            'Native declared source inventory is malformed')
    return rows


def check_rows(report, expected, allow_additional=False):
    rows = report.get('checks')
    require(report.get('passed') is True and isinstance(rows, list)
            and (len(rows) >= expected if allow_additional else len(rows) == expected)
            and all(isinstance(row, dict) and row.get('passed') is True for row in rows),
            'Missing, failed or relabelled original native checks')


def output_path(relative, root=ROOT):
    require(isinstance(relative, str) and relative.startswith('res://build/') and '\\' not in relative,
            'Unexpected native output path')
    name = relative.removeprefix('res://'); parts = PurePosixPath(name)
    require('..' not in parts.parts and not parts.is_absolute(), 'Native output traversal')
    path = root / parts
    require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to((root / 'build').resolve()),
            'Native output is missing or escapes evidence')
    return path


def verify_night(report, stage, inputs, root=ROOT):
    from PIL import Image
    expected = NIGHTS[stage]
    # Exact source binding preserves the old42/58 assertions; the reviewed
    # common-weather composition also emits its additional checks unchanged.
    check_rows(report, expected['checks'], allow_additional=True)
    require(report.get('source_unchanged') is True and report.get('renderer') == 'mobile'
            and report.get('engine') == '4.6.3-stable (official)' and report.get('resolution') == [1280, 720],
            'Wrong actual renderer/engine/source/viewport')
    require(report.get('reference_commit') == expected['reference'], 'Immutable Night reference differs')
    sources = declared_sources(expected['script'], root)
    require(report.get('source_hashes') == {p: inputs['source'][p]['sha256'] for p in sources},
            'Native Night source hashes differ from exact checkout')
    hdr = 'assets/visual/lighting.hdr'
    require(report.get('asset_hashes') == {hdr: inputs['prepared'][hdr]}, 'Night actual HDR bytes differ')
    files = report.get('files', [])
    require(isinstance(files, list) and len(files) == expected['images'] and len(set(files)) == len(files),
            'Missing or duplicate original Night images')
    images = []
    for name in files:
        path = output_path(name, root)
        require(path.suffix == '.png', 'Night output is not an original PNG')
        with Image.open(path) as image:
            require(image.size == (1280, 720), 'Original Night image size differs')
            image.verify()
        images.append({'file': name, 'bytes': path.stat().st_size, 'sha256': sha(path)})
    pairs = report.get('image_pairs', [])
    require(len(pairs) == 5 and [r.get('stage') for r in pairs] ==
            ['coast-night', 'moon-night', 'cloud-night', 'day', 'water-night'], 'Original five Night pairs missing/reordered')
    for pair in pairs:
        for kind in ('before', 'after'):
            row = pair[kind]; path = output_path(row.get('path'), root)
            require(row['path'] in files and sha(path) == row.get('sha256'), 'Night pair image differs from its raw record')
            settling = row.get('settling', {}); observations = settling.get('observations', [])
            require(settling.get('ready') is True and settling.get('minimum_draws') == 24
                    and settling.get('required_stable') == 12 and settling.get('maximum_draws') == 60
                    and settling.get('maximum_wall_ms') == 90000
                    and 24 <= len(observations) <= 60 and len(observations) == settling.get('actual_draws')
                    and settling.get('stable_consecutive', 0) >= 12, 'Original Night settling contract differs')
            with Image.open(path) as image: pixel_sha = hashlib.sha256(image.tobytes()).hexdigest()
            require(all(r.get('pixel_sha256') == pixel_sha for r in observations[-13:]),
                    'Night original PNG differs from its actual stable draw tail')
    if stage == 'night-deband':
        motion = report.get('motion_frames', [])
        require(len(motion) == 24 and [r.get('frame') for r in motion] == list(range(24)), 'Original24 camera frames missing')
        for row in motion:
            require(row.get('path') in files and sha(output_path(row['path'], root)) == row.get('sha256'),
                    'Motion image hash differs from its raw record')
        measurements = report.get('measurements', [])
        require(len(measurements) == 2, 'Original two post-warm measurements missing')
        for row in measurements:
            intervals = row.get('raw_frame_intervals_ms', [])
            require(row.get('sample_frames') == 60 and len(intervals) == 60
                    and all(type(v) in (int, float) and math.isfinite(v) and v > 0 for v in intervals),
                    'Original60 actual intervals missing or invalid')
    return {'passed': True, 'checks': len(report['checks']), 'required_original_checks': expected['checks'],
            'images': images, 'source_files': len(sources),
            'visual_review': 'pending direct review of original images; native thresholds are retained'}


def process(command, log, timeout, env):
    started = now(); began = time.monotonic(); child = None; error = None; code = None
    def interrupted(_number, _frame):
        raise InterruptedError('Verification controller received termination')
    previous = signal.signal(signal.SIGTERM, interrupted)
    try:
        with log.open('xb') as stream:
            child = subprocess.Popen(command, cwd=ROOT, env=env, stdin=subprocess.DEVNULL,
                                     stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
            try:
                code = child.wait(timeout=timeout)
            except (subprocess.TimeoutExpired, InterruptedError, KeyboardInterrupt) as ex:
                error = type(ex).__name__ + ': ' + str(ex)
    finally:
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        if child is not None and child.poll() is None:
            os.killpg(child.pid, signal.SIGTERM)
            try: code = child.wait(timeout=25)
            except subprocess.TimeoutExpired:
                os.killpg(child.pid, signal.SIGKILL); code = child.wait(timeout=5)
        signal.signal(signal.SIGTERM, previous)
    return {'command': command, 'started_utc': started, 'finished_utc': now(),
            'elapsed_wall_seconds': time.monotonic() - began, 'returncode': code,
            'error': error, 'started': child is not None, 'log_sha256': sha(log), 'timeout_seconds': timeout,
            'termination_grace_seconds': 25, 'kill_grace_seconds': 5}


def check_display(receipt, argv):
    require(receipt.get('passed') is True and receipt.get('child_exit_code') == 0
            and receipt.get('wrapper_exit_code') == 0 and receipt.get('command') == argv,
            'Owned display/child did not complete the exact invocation')
    require(receipt.get('timeout_seconds') == 600 and receipt.get('startup_timeout_seconds') == 15
            and receipt.get('wrapper_sha256') == DISPLAY_SHA and receipt.get('authority_removed') is True,
            'Original display bounds/identity/cleanup differ')
    require(all(receipt.get(k, {}).get('reaped') is True for k in ('child_cleanup', 'server_cleanup')),
            'Owned display or child remains unreaped')


def night_command(stage, engine):
    common = [engine, '--path', str(ROOT), '--audio-driver', 'Dummy', '--rendering-method', 'mobile',
              '--rendering-driver', 'vulkan', '--resolution', '1280x720']
    if stage == 'night-stars':
        common = [engine, '--verbose', '--audio-driver', 'Dummy', '--display-driver', 'x11',
                  '--rendering-method', 'mobile', '--rendering-driver', 'vulkan',
                  '--resolution', '1280x720', '--path', str(ROOT)]
    return common + ['--script', 'res://' + NIGHTS[stage]['script']]


def native_stage(stage, engine, source_commit, result):
    before = prepared_inputs(engine, source_commit)
    result['inputs_before'] = before
    write(OUT / (stage + '-before.json'), result)
    env = os.environ.copy()
    for kind in ('DATA', 'CONFIG', 'CACHE'):
        path = OUT / stage / ('xdg-' + kind.lower()); path.mkdir(parents=True, exist_ok=True)
        env['XDG_' + kind + '_HOME'] = str(path)
    if stage == 'composition':
        script = 'qa/night_weather_composition_test.gd'
        report_path = ROOT / 'build/night-weather-composition.json'
        marker = 'OROM_NIGHT_WEATHER_COMPOSITION_OK'
        command = [engine, '--headless', '--audio-driver', 'Dummy', '--verbose', '--path', str(ROOT), '--script', 'res://' + script]
        limit = 15
    else:
        script = NIGHTS[stage]['script']; report_path = ROOT / NIGHTS[stage]['report']; marker = NIGHTS[stage]['marker']
        child_argv = night_command(stage, engine)
        command = [sys.executable, str(ROOT / 'tools/recovery_owned_display.py'),
            '--config-source', str(ROOT / 'tools/local_render.py'), '--output', str(OUT / stage / 'display'),
            '--cwd', str(ROOT), '--timeout', '600', '--startup-timeout', '15', '--', *child_argv]
        limit = 650
    require(not report_path.exists(), 'Refusing a stale native report: ' + str(report_path))
    log = OUT / (stage + '.log')
    try:
        run = process(command, log, limit, env); result['run'] = run
        if stage == 'composition': result['engine_launched'] = run['started']
        require(run['returncode'] == 0 and run['error'] is None, 'Native stage failed or timed out')
        raw = log.read_text(errors='replace')
        if stage != 'composition':
            display = OUT / stage / 'display'
            receipt = json.loads((display / 'display-receipt.json').read_text())
            check_display(receipt, child_argv)
            result['display_receipt_sha256'] = sha(display / 'display-receipt.json')
            raw += '\n' + (display / 'child.log').read_text(errors='replace')
        require(not ERRORS.search(raw) and marker in raw, 'Raw engine failure or missing exact marker')
        report = json.loads(report_path.read_text())
        if stage == 'composition':
            check_rows(report, 42)
            require(report.get('source_unchanged') is True and report.get('source_hashes') ==
                    {p: before['source'][p]['sha256'] for p in declared_sources(script)}, 'Composition source proof differs')
            result['native'] = {'passed': True, 'checks': 42}
        else:
            result['native'] = verify_night(report, stage, before)
        result['native_report_sha256'] = sha(report_path)
    finally:
        if stage != 'composition':
            receipt = OUT / stage / 'display/display-receipt.json'
            if receipt.is_file():
                partial = json.loads(receipt.read_text())
                result['engine_launched'] = partial.get('child_cleanup', {}).get('started') is True
        result['inputs_after'] = prepared_inputs(engine, source_commit)
        result['inputs_unchanged'] = before == result['inputs_after']
    require(result['inputs_unchanged'], 'Source/prepared/engine/backend changed during native observation')


def summary(source_commit, engine):
    source = json.loads((OUT / 'source.json').read_text())
    prepared = json.loads((OUT / 'prepared.json').read_text())
    require(source.get('passed') is True and prepared.get('passed') is True, 'Initial source/prepared admission failed')
    final_inputs = prepared_inputs(engine, source_commit)
    require(prepared['inputs'] == final_inputs, 'Final verification inputs differ from prepared baseline')
    result = {'source_proof': sha(OUT / 'source.json'), 'prepared_proof': sha(OUT / 'prepared.json'), 'stages': {}}
    for stage in ('composition', 'night-stars', 'night-deband'):
        path = OUT / (stage + '.json'); value = json.loads(path.read_text())
        require(value.get('passed') is True and value.get('verification_commit') == source_commit
                and value.get('inputs_unchanged') is True, 'Required own stage is not accepted: ' + stage)
        result['stages'][stage] = {'sha256': sha(path), 'native_checks': value['native']['checks']}
    for stage, path in (
        ('weather-native', ROOT / 'build/weather-fog/actions-native/proof.json'),
        ('weather-render', ROOT / 'build/weather-fog/actions-render/proof.json'),
        ('water-calibration', ROOT / 'build/water-air/actions-calibration/proof.json'),
        ('water-profile', ROOT / 'build/water-air/actions-profile/proof.json')):
        value = json.loads(path.read_text())
        require(value.get('passed') is True and value.get('engine_launched') is True
                and value.get('git_head') == source_commit and value.get('source_and_inputs_unchanged') is True,
                'Required original controller is not accepted: ' + stage)
        result['stages'][stage] = {'sha256': sha(path), 'relative_path': path.relative_to(ROOT).as_posix()}
    for name, count in (('native', 47), ('render', 131)):
        report_path = ROOT / ('build/weather-fog/actions-' + name) / (name + '.json')
        original = json.loads(report_path.read_text())
        check_rows(original, count)
        result['stages']['weather-' + name]['native_checks'] = count
        result['stages']['weather-' + name]['native_report_sha256'] = sha(report_path)
    result['inputs_unchanged'] = True
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('--stage', choices=('source', 'prepared', 'composition', 'night-stars', 'night-deband', 'summary'), required=True)
    parser.add_argument('--source-commit', required=True)
    parser.add_argument('--godot', default='godot')
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    destination = OUT / (args.stage + '.json')
    require(not destination.exists(), 'Refusing to overwrite a verification receipt')
    result = {'passed': False, 'stage': args.stage, 'candidate_commit': CANDIDATE,
        'verification_commit': args.source_commit, 'started_utc': now(), 'engine_launched': False,
        'scope': 'One exact-candidate Linux software Mobile verification. No APK/export/deployment or physical Galaxy A35 claim.'}
    try:
        result['source_checks'] = AIR.source_checks()
        if args.stage == 'source':
            result['source'] = source_inventory(args.source_commit)
        else:
            engine = shutil.which(args.godot)
            require(engine is not None, 'Explicit pinned engine is absent')
            engine = str(Path(engine).resolve())
            if args.stage == 'prepared': result['inputs'] = prepared_inputs(engine, args.source_commit)
            elif args.stage == 'summary': result['verification'] = summary(args.source_commit, engine)
            else:
                native_stage(args.stage, engine, args.source_commit, result)
        result['passed'] = True
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError, InterruptedError) as error:
        result['failure'] = type(error).__name__ + ': ' + str(error)
    result['finished_utc'] = now()
    write(destination, result)
    print('OROM_WATER_ACTIONS_' + ('OK' if result['passed'] else 'FAILED'))
    print(json.dumps({k: result[k] for k in ('stage', 'passed', 'candidate_commit', 'verification_commit', 'engine_launched')}))
    if not result['passed']: print(result.get('failure', 'unknown failure'))
    return 0 if result['passed'] else 1


if __name__ == '__main__': raise SystemExit(main())
