#!/usr/bin/env python3
"""Strict native Fauna launcher: exact argv, source hashes and movie inspection.

Godot consumes --fixed-fps before OS.get_cmdline_args(). Keep that proof at
the process boundary; the GDScript harness also measures its actual deltas.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
from fractions import Fraction

import local_render

ROOT = Path(__file__).resolve().parents[1]


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=('capture', 'profile'))
    parser.add_argument('--run', required=True)
    parser.add_argument('--before', action='store_true')
    parser.add_argument('--segment', choices=('all', 'anatomy', 'flat', 'slope', 'drink', 'refuge', 'streaming'), default='all')
    parser.add_argument('--preflight', action='store_true', help='Only eight native timing frames; no gameplay or performance acceptance.')
    args = parser.parse_args()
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
    script = f'qa/fauna_quality_{args.mode}.gd'
    movie = str(prefix.with_suffix('.avi')) if args.mode == 'capture' else ''
    engine_args = ['--script', 'res://' + script]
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
    wrapper_argv = [sys.executable, str(ROOT / 'tools/local_render.py'), *engine_args]
    sources = ['tools/fauna_quality_render.py', 'tools/local_render.py', script, 'project.godot']
    source_hashes = {name: sha(ROOT / name) for name in sources}
    head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    manifest = {'schema': 1, 'mode': args.mode, 'label': label, 'run': run, 'segment': args.segment,
                'preflight_only': args.preflight, 'fixed_fps': 15 if args.mode == 'capture' else None,
                'movie': movie, 'engine_sha256': engine_hash, 'native_argv': native_argv,
                'wrapper_argv': wrapper_argv, 'source_hashes': source_hashes, 'source_commit': head,
                'source_status': subprocess.check_output(['git', 'status', '--porcelain'], cwd=ROOT, text=True),
                'render_environment': {'OROM_RENDER_METHOD': 'mobile', 'OROM_GODOT': engine,
                                       'VK_ICD_FILENAMES': os.environ.get('VK_ICD_FILENAMES', ''),
                                       'LIBGL_ALWAYS_SOFTWARE': '1'},
                'created_unix_seconds': time.time(), 'scope': 'Local software Mobile; no physical-device FPS claim.'}
    launch_path = Path(str(prefix) + '-launch.json')
    with launch_path.open('x') as file:
        json.dump(manifest, file, indent=2); file.write('\n')
    env = os.environ.copy()
    env.update(OROM_GODOT=engine, OROM_RENDER_METHOD='mobile', OROM_FAUNA_SOURCE_COMMIT=head,
               OROM_FAUNA_LAUNCH_MANIFEST=str(launch_path), OROM_FAUNA_LAUNCH_SHA256=sha(launch_path))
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
    movie_ok = args.mode == 'profile'
    if movie and Path(movie).is_file():
        result = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'stream=codec_type,codec_name,r_frame_rate,avg_frame_rate,nb_frames,duration', '-of', 'json', movie], capture_output=True, text=True)
        probe = {'returncode': result.returncode, 'stderr': result.stderr}
        if result.returncode == 0:
            probe['data'] = json.loads(result.stdout)
            streams = probe['data'].get('streams', [])
            videos = [row for row in streams if row.get('codec_type') == 'video']
            audios = [row for row in streams if row.get('codec_type') == 'audio']
            movie_ok = len(videos) == 1 and bool(audios) and Fraction(videos[0]['r_frame_rate']) == 15
    log = log_path.read_text()
    reported_fps = [int(value) for value in re.findall(r'(?:@ |frames at )(\d+) FPS', log)]
    if movie:
        movie_ok = movie_ok and bool(reported_fps) and all(value == 15 for value in reported_fps)
    errors = [line for line in log.splitlines() if line.startswith(('ERROR:', 'SCRIPT ERROR:')) or 'ObjectDB instances leaked' in line or 'RID allocations of type' in line]
    source_unchanged = all(sha(ROOT / name) == digest for name, digest in source_hashes.items())
    engine_unchanged = sha(engine) == engine_hash
    result = {'passed': returncode == 0 and movie_ok and source_unchanged and engine_unchanged and not errors,
              'returncode': returncode, 'launch_sha256': sha(launch_path), 'log_sha256': sha(log_path),
              'native_log': str(log_path), 'wall_seconds': time.monotonic() - started,
              'source_unchanged': source_unchanged, 'engine_unchanged': engine_unchanged,
              'movie_header_15_fps_with_audio': movie_ok if movie else None, 'ffprobe': probe,
              'engine_reported_movie_fps': reported_fps,
              'movie_sha256': sha(movie) if movie and Path(movie).is_file() else None,
              'engine_errors': errors, 'preflight_only': args.preflight}
    result_path = Path(str(prefix) + '-launch-result.json')
    with result_path.open('x') as file:
        json.dump(result, file, indent=2); file.write('\n')
    print('OROM_FAUNA_LAUNCH_RESULT ' + str(result_path), flush=True)
    return 0 if result['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
