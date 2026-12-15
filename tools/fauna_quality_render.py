#!/usr/bin/env python3
"""Strict native Fauna launcher: exact argv, source hashes and movie inspection.

Godot consumes --fixed-fps before OS.get_cmdline_args(). Keep that proof at
the process boundary; the GDScript harness also measures its actual deltas.
"""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import time
from fractions import Fraction

import local_render

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = {
    'capture': 'res://qa/fauna_quality_capture.gd',
    'profile': 'res://qa/fauna_quality_profile.gd',
}


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def launch_sources(mode):
    sources = ['tools/fauna_quality_render.py', 'tools/local_render.py',
               f'qa/fauna_quality_{mode}.gd', 'project.godot']
    helper = 'qa/fauna_quality_json.gd'
    if mode == 'capture' and (ROOT / helper).is_file():
        sources.append(helper)
    return sources


def read_evidence_json(path):
    """Return a failure receipt, including for an interrupted zero-byte write."""
    receipt = {'path': str(path), 'bytes': 0, 'sha256': None, 'parsed': False,
               'error': None}
    try:
        data = Path(path).read_bytes()
        receipt.update(bytes=len(data), sha256=hashlib.sha256(data).hexdigest())
        if not data.strip():
            raise ValueError('Empty JSON evidence file')
        payload = json.loads(data)
        if not isinstance(payload, dict):
            raise ValueError('JSON evidence must be an object')
        receipt['parsed'] = True
        return payload, receipt
    except (OSError, ValueError, UnicodeError) as error:
        receipt['error'] = str(error)
        return {}, receipt


def inspect_report(path, preflight, launch_sha256):
    report, receipt = read_evidence_json(path)
    receipt.update(passed=report.get('passed') is True,
                   complete=report.get('complete') is True,
                   preflight_only=report.get('preflight_only') is True,
                   launch_sha256_matches=report.get('launch_sha256') == launch_sha256)
    declared_mode = (report.get('preflight_only') is True if preflight
                     else report.get('preflight_only', False) is False)
    receipt['valid'] = (receipt['parsed'] and receipt['passed'] and declared_mode
                        and (preflight or receipt['complete'])
                        and receipt['launch_sha256_matches'])
    return receipt


def inspect_complete_progress(path, report_sha256):
    progress, receipt = read_evidence_json(path)
    receipt.update(passed=progress.get('passed') is True,
                   complete=progress.get('complete') is True,
                   report_sha256=progress.get('sha256'),
                   report_sha256_matches=bool(report_sha256)
                   and progress.get('sha256') == report_sha256)
    # Older completed captures have no writer receipt. The immutable report
    # digest is the required link; preflight and profile use other contracts.
    receipt['valid'] = (receipt['parsed'] and receipt['passed']
                        and receipt['complete'] and receipt['report_sha256_matches'])
    return receipt


def positive_frames(value):
    text = str(value)
    return int(text) if re.fullmatch(r'[1-9][0-9]*', text) else None


def positive_duration(value):
    try:
        number = float(value)
        return number if math.isfinite(number) and number > 0.0 else None
    except (TypeError, ValueError):
        return None


def inspect_movie(movie, probe, log):
    """Headers alone survive an interrupted AVI; require finalized metadata."""
    data = probe.get('data', {}) if isinstance(probe, dict) else {}
    streams = data.get('streams', []) if isinstance(data, dict) else []
    streams = [row for row in streams if isinstance(row, dict)] if isinstance(streams, list) else []
    videos = [row for row in streams if row.get('codec_type') == 'video']
    audios = [row for row in streams if row.get('codec_type') == 'audio']
    fps = None
    if len(videos) == 1:
        try:
            fps = Fraction(videos[0].get('r_frame_rate', '0/0'))
        except (ValueError, TypeError, ZeroDivisionError):
            pass
    header_ok = bool(probe and probe.get('returncode') == 0 and len(videos) == 1
                     and audios and fps == 15)
    video = videos[0] if len(videos) == 1 else {}
    frames = positive_frames(video.get('nb_frames'))
    duration = positive_duration(video.get('duration'))
    audio_frames = [positive_frames(row.get('nb_frames')) for row in audios]
    lines = log.splitlines()
    done_line = 'Done recording movie at path: ' + str(movie)
    done_indices = [index for index, line in enumerate(lines) if line == done_line]
    footer_rows = []
    for index, line in enumerate(lines):
        match = re.fullmatch(r'(\d+) frames at (\d+) FPS \(movie length: [^)]+\), recorded in .+\.', line)
        if match:
            footer_rows.append({'line': index, 'frames': int(match[1]), 'fps': int(match[2])})
    footer_ok = (len(done_indices) == 1 and len(footer_rows) == 1
                 and footer_rows[0]['line'] > done_indices[0]
                 and footer_rows[0]['frames'] > 0 and footer_rows[0]['fps'] == 15)
    count_matches = bool(footer_ok and frames == footer_rows[0]['frames'])
    reported_fps = [int(value) for value in re.findall(r'(?:@ |frames at )(\d+) FPS', log)]
    acknowledged_fps = bool(reported_fps) and all(value == 15 for value in reported_fps)
    finalized = (header_ok and frames is not None and duration is not None
                 and any(value is not None for value in audio_frames)
                 and footer_ok and count_matches and acknowledged_fps)
    return {'movie_header_15_fps_with_audio': header_ok,
            'movie_finalized': bool(finalized),
            'movie_completion': {'video_frames': frames, 'video_duration_seconds': duration,
                                 'audio_frames': audio_frames, 'footer_present': footer_ok,
                                 'footer_rows': footer_rows, 'footer_frame_count_matches': count_matches},
            'engine_reported_movie_fps': reported_fps}


def evaluate_result(mode, preflight, movie, probe, report_path, launch_sha256, log,
                    returncode, source_unchanged, engine_unchanged):
    report = inspect_report(report_path, preflight, launch_sha256)
    expected = ('OROM_FAUNA_QUALITY_PREFLIGHT_OK' if preflight
                else f'OROM_FAUNA_QUALITY_{mode.upper()}_OK')
    markers = [line for line in log.splitlines()
               if re.fullmatch(r'OROM_FAUNA_QUALITY_(?:CAPTURE|PROFILE|PREFLIGHT)_(?:OK|FAILED)', line)]
    marker_ok = markers == [expected]
    movie_proof = (inspect_movie(movie, probe, log) if mode == 'capture'
                   else {'movie_header_15_fps_with_audio': None, 'movie_finalized': None,
                         'movie_completion': None, 'engine_reported_movie_fps': []})
    progress = None
    if mode == 'capture' and not preflight:
        progress_path = Path(report_path).with_name(Path(report_path).stem + '-progress.json')
        progress = inspect_complete_progress(progress_path, report['sha256'])
    completion_ok = (report['valid'] and marker_ok
                     and (mode == 'profile' or movie_proof['movie_finalized'])
                     and (progress is None or progress['valid']))
    errors = [line for line in log.splitlines()
              if line.startswith(('ERROR:', 'SCRIPT ERROR:'))
              or 'ObjectDB instances leaked' in line or 'RID allocations of type' in line]
    return {'passed': returncode == 0 and completion_ok and source_unchanged
                      and engine_unchanged and not errors,
            'returncode': returncode, 'source_unchanged': source_unchanged,
            'engine_unchanged': engine_unchanged, 'engine_errors': errors,
            'final_report': report, 'complete_progress': progress,
            'expected_success_marker': expected, 'observed_result_markers': markers,
            'exact_success_marker': marker_ok, 'completion_proof_valid': bool(completion_ok),
            'preflight_only': preflight, **movie_proof}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=('capture', 'profile'))
    parser.add_argument('--run', required=True)
    parser.add_argument('--before', action='store_true')
    parser.add_argument('--segment', choices=('all', 'anatomy', 'flat', 'slope', 'drink', 'refuge', 'streaming'), default='all')
    parser.add_argument('--preflight', action='store_true', help='Only eight native timing frames; no gameplay or performance acceptance.')
    parser.add_argument('--existing-display', action='store_true',
                        help='Use the explicitly supplied DISPLAY (for bounded CI xvfb-run), preserving the exact native argv.')
    args = parser.parse_args()
    if args.existing_display and not os.environ.get('DISPLAY'):
        parser.error('--existing-display requires an explicitly supplied DISPLAY')
    run = args.run + ('-preflight' if args.preflight else '')
    if not re.fullmatch(r'[A-Za-z0-9_-]{1,48}', run):
        parser.error('Effective run tag must contain 1-48 ASCII letters, digits, dashes or underscores.')
    if args.mode == 'profile' and args.segment != 'all':
        parser.error('--segment only applies to capture.')
    label = 'before' if args.before else 'after'
    stem = f'fauna-quality-{label}-{args.segment}-{run}' if args.mode == 'capture' else f'fauna-quality-profile-{label}-{run}'
    prefix = ROOT / 'build' / stem
    prefix.parent.mkdir(exist_ok=True)
    if list(prefix.parent.glob(stem + '*')):
        parser.error('Run prefix already has evidence; choose a new --run tag.')
    engine, engine_hash = local_render.verify_engine(os.environ.get('OROM_GODOT', 'godot'))
    script = SCRIPTS[args.mode].removeprefix('res://')
    movie = str(prefix.with_suffix('.avi')) if args.mode == 'capture' else ''
    engine_args = ['--script', SCRIPTS[args.mode]]
    if args.mode == 'capture':
        engine_args += ['--fixed-fps', '15', '--write-movie', movie]
    engine_args += ['--', '--fauna-quality-run=' + run]
    if args.mode == 'capture':
        engine_args += ['--fauna-quality-segment=' + args.segment]
    if args.before:
        engine_args += ['--fauna-quality-before']
    if args.preflight:
        engine_args += ['--fauna-quality-preflight']
    native_argv = [engine, '--path', str(ROOT), '--rendering-method', 'mobile', '--rendering-driver', 'vulkan', '--audio-driver', 'Dummy', '--resolution', '1280x720', *engine_args]
    wrapper_argv = native_argv if args.existing_display else [sys.executable, str(ROOT / 'tools/local_render.py'), *engine_args]
    sources = launch_sources(args.mode)
    source_hashes = {name: sha(ROOT / name) for name in sources}
    head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    manifest = {'schema': 1, 'mode': args.mode, 'label': label, 'run': run, 'segment': args.segment,
                'preflight_only': args.preflight, 'fixed_fps': 15 if args.mode == 'capture' else None,
                'movie': movie, 'engine_sha256': engine_hash, 'native_argv': native_argv,
                'wrapper_argv': wrapper_argv, 'source_hashes': source_hashes, 'source_commit': head,
                'source_status': subprocess.check_output(['git', 'status', '--porcelain'], cwd=ROOT, text=True),
                'render_environment': {'OROM_RENDER_METHOD': 'mobile', 'OROM_GODOT': engine,
                                       'display_owner': 'existing caller-owned display' if args.existing_display else 'owned local_render Xorg',
                                       'DISPLAY': os.environ.get('DISPLAY', '') if args.existing_display else '',
                                       'VK_ICD_FILENAMES': os.environ.get('VK_ICD_FILENAMES', ''),
                                       'LIBGL_ALWAYS_SOFTWARE': '1'},
                'created_unix_seconds': time.time(), 'scope': 'Local software Mobile; no physical-device FPS claim.'}
    launch_path = Path(str(prefix) + '-launch.json')
    with launch_path.open('x') as file:
        json.dump(manifest, file, indent=2); file.write('\n')
    env = os.environ.copy()
    env.update(OROM_GODOT=engine, OROM_RENDER_METHOD='mobile', OROM_FAUNA_SOURCE_COMMIT=head,
               OROM_FAUNA_LAUNCH_MANIFEST=str(launch_path), OROM_FAUNA_LAUNCH_SHA256=sha(launch_path),
               LIBGL_ALWAYS_SOFTWARE='1')
    env.setdefault('OROM_RENDER_TIMEOUT', '600')
    log_path = Path(str(prefix) + '-native.log')
    print('OROM_FAUNA_LAUNCH ' + str(launch_path), flush=True)
    started = time.monotonic()
    with log_path.open('x') as log:
        process = subprocess.Popen(wrapper_argv, cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        for line in process.stdout:
            log.write(line); log.flush(); print(line, end='', flush=True)
        returncode = process.wait()
    probe = None
    if movie and Path(movie).is_file():
        try:
            result = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'stream=codec_type,codec_name,r_frame_rate,avg_frame_rate,nb_frames,duration', '-of', 'json', movie], capture_output=True, text=True)
            probe = {'returncode': result.returncode, 'stderr': result.stderr}
            if result.returncode == 0:
                try:
                    probe['data'] = json.loads(result.stdout)
                except (ValueError, UnicodeError) as error:
                    probe['error'] = str(error)
        except OSError as error:
            probe = {'returncode': None, 'error': str(error)}
    log = log_path.read_text()
    source_unchanged = all(sha(ROOT / name) == digest for name, digest in source_hashes.items())
    engine_unchanged = sha(engine) == engine_hash
    result = evaluate_result(args.mode, args.preflight, movie, probe, prefix.with_suffix('.json'),
                             sha(launch_path), log, returncode, source_unchanged, engine_unchanged)
    result.update(launch_sha256=sha(launch_path), log_sha256=sha(log_path), native_log=str(log_path),
                  wall_seconds=time.monotonic() - started, ffprobe=probe,
                  movie_sha256=sha(movie) if movie and Path(movie).is_file() else None)
    result_path = Path(str(prefix) + '-launch-result.json')
    with result_path.open('x') as file:
        json.dump(result, file, indent=2); file.write('\n')
    print('OROM_FAUNA_LAUNCH_RESULT ' + str(result_path), flush=True)
    return 0 if result['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
