#!/usr/bin/env python3
"""Bounded FAUNA-03 posed art pairs; no gameplay or performance acceptance.

--prepare-only reads source/Git/engine bytes and prints the exact proposed
launch. It does not create output, call --version, import, or start Godot.
Native execution requires an explicit current coordination window; never waits.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import struct
import subprocess
import sys
import time

import local_render

ROOT = Path(__file__).resolve().parents[1]
REFERENCE_COMMIT = '9128dede07eb8beb06a2b84cb4275b5b8950de0b'
REFERENCE_GLB_SHA256 = 'eed1400677f998e3be4dda299238a5b7a954d821000594583df707cc60a7c2c3'
ASSETS = ('assets/rural_fauna/goat.glb', 'shaders/goat_coat.gdshader',
          'shaders/goat_details.gdshader')
SOURCES = ('tools/fauna_quality_surface_render.py', 'tools/local_render.py',
           'qa/fauna_quality_surface_capture.gd', 'qa/fauna_quality_json.gd', 'project.godot')
VIEWS = ('front', 'side', 'rear', 'face', 'hoof')
NATIVE_SECONDS = 180
WRAPPER_SECONDS = NATIVE_SECONDS + 30
SLOT_SECONDS = NATIVE_SECONDS + 35
MARKER = 'OROM_FAUNA_SURFACE_CAPTURE_OK'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def sha(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def timestamp(value):
    try:
        parsed = datetime.fromisoformat(value.replace('Z', '+00:00'))
    except ValueError as error:
        raise argparse.ArgumentTypeError('Use an ISO-8601 timestamp with explicit timezone.') from error
    if parsed.tzinfo is None:
        raise argparse.ArgumentTypeError('The coordination timestamp needs an explicit timezone.')
    return parsed.astimezone(timezone.utc)


def check_window(start, end, prepare_only, now=None):
    now = now or datetime.now(timezone.utc)
    if (end - start).total_seconds() < SLOT_SECONDS:
        raise ValueError(f'Coordination window must cover at least {SLOT_SECONDS} seconds.')
    if end <= now:
        raise ValueError('Coordination window has expired; obtain a fresh explicit slot.')
    if not prepare_only and now < start:
        raise ValueError('Coordination window has not opened. No automatic wait or launch.')
    if not prepare_only and (end - now).total_seconds() < SLOT_SECONDS:
        raise ValueError(f'At least {SLOT_SECONDS} seconds must remain before --end-by.')


def read_json(path):
    try:
        raw = Path(path).read_bytes()
        data = json.loads(raw)
        if not isinstance(data, dict):
            raise ValueError('Evidence JSON is not an object')
        return data, {'path': str(path), 'bytes': len(raw), 'sha256': digest(raw), 'error': None}
    except (OSError, ValueError, UnicodeError) as error:
        return {}, {'path': str(path), 'error': str(error)}


def inspect_png(path):
    raw = Path(path).read_bytes()
    valid = (32 <= len(raw) <= 12 * 1024 * 1024 and raw[:8] == b'\x89PNG\r\n\x1a\n'
             and raw[12:16] == b'IHDR')
    size = list(struct.unpack('>II', raw[16:24])) if valid else None
    return {'path': str(path), 'sha256': digest(raw), 'bytes': len(raw),
            'size': size, 'valid_header': valid and size == [1280, 720]}


def git_state():
    head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    dirty = subprocess.check_output(['git', 'status', '--porcelain', '--untracked-files=no'],
                                    cwd=ROOT, text=True)
    return head, dirty


def group_members(group):
    members = []
    for path in Path('/proc').iterdir():
        if not path.name.isdigit():
            continue
        try:
            raw = (path / 'stat').read_text()
        except (FileNotFoundError, ProcessLookupError):
            continue
        fields = raw[raw.rfind(')') + 2:].split()
        if len(fields) > 2 and int(fields[2]) == group:
            members.append({'pid': int(path.name), 'state': fields[0],
                            'name': raw[raw.find('(') + 1:raw.rfind(')')]})
    return members


def release_group(process, started, force):
    """Own group only; count zombies/unreaped children as not released."""
    began = time.monotonic()
    deadline = min(began + 5.0, started + SLOT_SECONDS)
    receipt = {'group': process.pid, 'signals': [], 'errors': []}
    members = []
    try:
        members = group_members(process.pid)
        receipt['initial_members'] = members
        if members or process.poll() is None:
            requested = signal.SIGKILL if force else signal.SIGTERM
            try:
                os.killpg(process.pid, requested)
                receipt['signals'].append(requested.name)
            except ProcessLookupError:
                pass
            if not force and time.monotonic() < deadline:
                time.sleep(min(.25, deadline - time.monotonic()))
            if group_members(process.pid):
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                    receipt['signals'].append('SIGKILL')
                except ProcessLookupError:
                    pass
        try:
            process.wait(timeout=max(0.0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            receipt['errors'].append('Own wrapper could not be reaped within the fixed cleanup bound')
        members = group_members(process.pid)
        while members and time.monotonic() < deadline:
            time.sleep(min(.05, deadline - time.monotonic()))
            members = group_members(process.pid)
    except (OSError, ValueError) as error:
        receipt['errors'].append(str(error))
    released = process.poll() is not None and not members and not receipt['errors']
    receipt.update(remaining_members=members, wrapper_reaped=process.poll() is not None,
                   released=released, state='RELEASED' if released else 'NOT RELEASED',
                   released_utc=datetime.now(timezone.utc).isoformat() if released else None,
                   wall_seconds=time.monotonic() - began, maximum_wait_seconds=5.0)
    return receipt


def emit(label, payload):
    line = label + ' ' + (payload if isinstance(payload, str) else json.dumps(payload))
    for stream in (sys.stdout, sys.stderr):
        try:
            print(line, file=stream, flush=True)
            return True
        except (OSError, ValueError):
            pass
    return False


def cancellable(function):
    """Keep cancellation flags active through cleanup, proof and receipt writes."""
    def run():
        cancelled = []
        previous = {}
        def receive(number, _frame):
            name = signal.Signals(number).name
            if name not in cancelled:
                cancelled.append(name)
        for number in (signal.SIGTERM, signal.SIGINT):
            previous[number] = signal.getsignal(number)
            signal.signal(number, receive)
        try:
            return function(cancelled)
        finally:
            for number, handler in previous.items():
                signal.signal(number, handler)
    return run


@cancellable
def main(cancelled):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-dir', required=True, type=Path)
    parser.add_argument('--coordination-slot', required=True)
    parser.add_argument('--source', required=True)
    parser.add_argument('--not-before', required=True, type=timestamp)
    parser.add_argument('--end-by', required=True, type=timestamp)
    parser.add_argument('--engine', default=os.environ.get('OROM_GODOT', 'godot'))
    parser.add_argument('--prepare-only', action='store_true')
    args = parser.parse_args()
    if not re.fullmatch(r'[0-9a-f]{40}', args.source):
        parser.error('--source must be the exact full commit pinned by the coordination GO.')
    output = args.output_dir
    if not output.is_absolute() or not re.fullmatch(r'[A-Za-z0-9_-]{1,64}', output.name):
        parser.error('--output-dir must be an absolute path ending in a new ASCII run tag.')
    output = output.resolve()
    if output.exists():
        parser.error('Output already exists; use a fresh directory. Evidence is never overwritten.')
    if not args.coordination_slot.strip() or len(args.coordination_slot) > 240:
        parser.error('--coordination-slot must identify the explicitly authorized slot.')
    try:
        check_window(args.not_before, args.end_by, args.prepare_only)
        engine, engine_sha = local_render.verify_engine(args.engine)  # Hash only; no process.
    except (ValueError, RuntimeError) as error:
        parser.error(str(error))
    reference = {name: subprocess.check_output(['git', 'show', REFERENCE_COMMIT + ':' + name], cwd=ROOT)
                 for name in ASSETS}
    if digest(reference[ASSETS[0]]) != REFERENCE_GLB_SHA256:
        parser.error('Frozen reference goat does not match the approved 9128 asset hash.')
    candidate = {name: (ROOT / name).read_bytes() for name in ASSETS}
    source_hashes = {str(ROOT / name): sha(ROOT / name) for name in (*SOURCES, *ASSETS)}
    head, tracked_dirty = git_state()
    if head != args.source:
        parser.error('HEAD does not equal the exact --source pinned by the coordination GO.')
    head_hashes = {}
    missing_tracked = []
    for name in (*SOURCES, *ASSETS):
        found = subprocess.run(['git', 'show', head + ':' + name], cwd=ROOT,
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if found.returncode:
            missing_tracked.append(name)
        else:
            head_hashes[str(ROOT / name)] = digest(found.stdout)
    committed_sources = not missing_tracked and head_hashes == source_hashes
    if not args.prepare_only and (tracked_dirty or not committed_sources):
        parser.error('Native launch requires clean tracked source and all observer/input files committed in HEAD. Unrelated untracked QA may remain.')
    if any(source_hashes[str(ROOT / name)] != digest(raw) for name, raw in candidate.items()):
        parser.error('Candidate bytes changed during preparation; retry with a fresh stable snapshot.')
    shader_features = {}
    for label, values in [('reference', reference), ('candidate', candidate)]:
        shader_features[label] = {}
        for name in ASSETS[1:]:
            code = re.sub(r'/\*.*?\*/|//[^\n]*', '', values[name].decode('utf-8'), flags=re.S)
            alpha_output = bool(re.search(r'\b(?:ALPHA|ALPHA_SCISSOR_THRESHOLD|ALPHA_HASH_SCALE|ALPHA_ANTIALIASING_EDGE)\b', code))
            shader_features[label][name] = {'alpha_output_token': alpha_output,
                                           'vertex_stage': bool(re.search(r'\bvoid\s+vertex\s*\(', code))}
            if alpha_output:
                parser.error('Posed pair contract requires opaque shaders: ' + label + ' ' + name)
    inputs = {}
    for label, values in [('reference', reference), ('candidate', candidate)]:
        inputs[label] = {name: {'path': str(output / label / Path(name).name), 'sha256': digest(raw)}
                         for name, raw in values.items()}
    manifest_path = output / 'launch.json'
    engine_args = ['--script', 'res://qa/fauna_quality_surface_capture.gd', '--fixed-fps', '15',
                   '--', '--fauna-surface-launch=' + str(manifest_path)]
    native_argv = [engine, '--path', str(ROOT), '--rendering-method', 'mobile',
                   '--rendering-driver', 'vulkan', '--audio-driver', 'Dummy',
                   '--resolution', '1280x720', *engine_args]
    wrapper_argv = [sys.executable, str(ROOT / 'tools/local_render.py'), *engine_args]
    manifest = {
        'schema': 1, 'kind': 'fauna03_posed_surface_pairs', 'output_dir': str(output),
        'reference_commit': REFERENCE_COMMIT, 'reference_glb_sha256': REFERENCE_GLB_SHA256,
        'source_commit': head, 'requested_source': args.source, 'tracked_status': tracked_dirty,
        'required_files_missing_from_head': missing_tracked, 'sources_match_head': committed_sources,
        'source_status': subprocess.check_output(['git', 'status', '--porcelain'], cwd=ROOT, text=True),
        'engine_sha256': engine_sha, 'source_hashes': source_hashes, 'inputs': inputs,
        'shader_features': shader_features,
        'native_argv': native_argv, 'wrapper_argv': wrapper_argv,
        'native_timeout_seconds': NATIVE_SECONDS, 'wrapper_timeout_seconds': WRAPPER_SECONDS,
        'required_remaining_slot_seconds': SLOT_SECONDS,
        'coordination_slot': args.coordination_slot, 'not_before': args.not_before.isoformat(),
        'end_by': args.end_by.isoformat(), 'resolution': [1280, 720], 'fixed_fps': 15,
        'views': list(VIEWS), 'palettes': 4, 'expected_pairs': 20, 'expected_pngs': 40,
        'render_environment': {'OROM_GODOT': engine, 'OROM_RENDER_METHOD': 'mobile',
                               'OROM_RENDER_TIMEOUT': str(NATIVE_SECONDS),
                               'LIBGL_ALWAYS_SOFTWARE': '1',
                               'VK_ICD_FILENAMES': os.environ.get('VK_ICD_FILENAMES', '')},
        'scope': 'Static posed art pairs through the same runtime GLTFDocument import. No gameplay, physical grounding, animation, performance or subjective quality acceptance.',
        'prepare_only': args.prepare_only, 'engine_launched': False if args.prepare_only else None,
    }
    if args.prepare_only:
        print(json.dumps(manifest, indent=2))
        return 0
    output.mkdir(parents=True, exist_ok=False)
    for label, values in [('reference', reference), ('candidate', candidate)]:
        (output / label).mkdir()
        for name, raw in values.items():
            with (output / label / Path(name).name).open('xb') as file:
                file.write(raw)
    with manifest_path.open('x') as file:
        json.dump(manifest, file, indent=2); file.write('\n')
    manifest_sha = sha(manifest_path)
    env = os.environ.copy()
    env.update(OROM_GODOT=engine, OROM_RENDER_METHOD='mobile', OROM_RENDER_TIMEOUT=str(NATIVE_SECONDS),
               OROM_FAUNA_SURFACE_LAUNCH_SHA256=manifest_sha)
    log_path = output / 'native.log'
    timed_out = False
    process = None
    process_started_utc = None
    returncode = None
    launch_error = None
    proof_errors = []
    cleanup = {'released': False, 'state': 'NOT STARTED', 'remaining_members': [], 'released_utc': None}
    started = time.monotonic()
    emit('OROM_FAUNA_SURFACE_LAUNCH', str(manifest_path))
    try:
        current_head, current_dirty = git_state()
        if current_head != args.source or current_dirty or any(sha(path) != value for path, value in source_hashes.items()):
            raise ValueError('Pinned HEAD or tracked source changed before launch; no native process started.')
        with log_path.open('x') as log:
            check_window(args.not_before, args.end_by, False)
            if cancelled:
                raise ValueError('Cancelled before launch; no native process started.')
            process = subprocess.Popen(wrapper_argv, cwd=ROOT, env=env, stdout=log,
                                       stderr=subprocess.STDOUT, start_new_session=True)
            cleanup = {'released': False, 'state': 'NOT RELEASED', 'group': process.pid, 'released_utc': None}
            started = time.monotonic()
            process_started_utc = datetime.now(timezone.utc).isoformat()
            deadline = started + WRAPPER_SECONDS
            while process.poll() is None and not cancelled and time.monotonic() < deadline:
                time.sleep(min(.1, max(0.0, deadline - time.monotonic())))
            timed_out = process.poll() is None and not cancelled
    except (Exception, KeyboardInterrupt) as error:
        launch_error = type(error).__name__ + ': ' + str(error)
    finally:
        if process is not None:
            try:
                cleanup = release_group(process, started, timed_out or bool(cancelled))
                returncode = process.poll()
            except (Exception, KeyboardInterrupt) as error:
                cleanup = {'released': False, 'state': 'NOT RELEASED', 'group': process.pid,
                           'released_utc': None, 'cleanup_error': type(error).__name__ + ': ' + str(error)}
        try:
            release_within_slot = (cleanup.get('released') is True and cleanup.get('released_utc') is not None
                                   and timestamp(cleanup['released_utc']) <= args.end_by)
        except Exception as error:
            release_within_slot = False
            proof_errors.append('Release timestamp: ' + str(error))
        if not emit('OROM_FAUNA_SURFACE_PROCESS_RELEASE', {
                'process_started_utc': process_started_utc, 'process_group_released_utc': cleanup.get('released_utc'),
                'returncode': returncode, 'launch_error': launch_error, 'cancelled_signals': list(cancelled),
                'release_within_slot': release_within_slot, 'process_release': cleanup}):
            proof_errors.append('Could not print the immediate process-release receipt')
    receipt = {'passed': False, 'returncode': returncode, 'outer_timeout': timed_out,
               'process_started_utc': process_started_utc, 'engine_finished_utc': None,
               'process_group_released_utc': cleanup.get('released_utc'), 'process_release': cleanup,
               'release_within_slot': release_within_slot, 'launch_sha256': manifest_sha,
               'source_commit': head, 'engine_launched': None if process is not None else False,
               'launch_error': launch_error, 'proof_errors': proof_errors,
               'cancelled_signals': list(cancelled), 'scope': manifest['scope']}
    try:
        log = log_path.read_text()
        report_path = output / 'report.json'
        report, report_receipt = read_json(report_path)
        complete, complete_receipt = read_json(output / 'complete.json')
        report_valid = (report.get('passed') is True and report.get('complete') is True
                        and report.get('launch_sha256') == manifest_sha)
        checkpoint_valid = (complete.get('passed') is True and complete.get('complete') is True
                            and complete.get('report_sha256') == report_receipt.get('sha256'))
        expected = {f'palette{palette:02d}-{view}-{label}.png'
                    for palette in range(1, 5) for view in VIEWS for label in ['reference', 'candidate']}
        pngs = []
        png_errors = []
        seen = set()
        for row in report.get('pictures', []):
            try:
                path = Path(row['path']).resolve()
                if path.parent != output or path.name not in expected or path.name in seen:
                    raise ValueError('Unexpected or duplicate PNG path: ' + str(path))
                seen.add(path.name)
                png_receipt = inspect_png(path)
                png_receipt['report_sha256_matches'] = png_receipt['sha256'] == row.get('sha256')
                if not png_receipt['valid_header'] or not png_receipt['report_sha256_matches']:
                    raise ValueError('PNG header/hash mismatch: ' + str(path))
                pngs.append(png_receipt)
            except (OSError, ValueError, TypeError, KeyError) as error:
                png_errors.append(str(error))
        pngs_valid = seen == expected and len(pngs) == 40 and not png_errors
        all_input_hashes = dict(source_hashes)
        for assets in inputs.values():
            all_input_hashes.update({item['path']: item['sha256'] for item in assets.values()})
        unchanged = {}
        for name, value in all_input_hashes.items():
            try:
                unchanged[name] = sha(name) == value
            except OSError:
                unchanged[name] = False
        engine_unchanged = sha(engine) == engine_sha
        head_after, tracked_after = git_state()
        head_unchanged = head_after == head and not tracked_after
        errors = [line for line in log.splitlines() if line.startswith(('ERROR:', 'SCRIPT ERROR:'))
                  or 'ObjectDB instances leaked' in line or 'RID allocations of type' in line]
        markers = [line for line in log.splitlines() if line.startswith('OROM_FAUNA_SURFACE_CAPTURE_')]
        passed = (returncode == 0 and not timed_out and report_valid and checkpoint_valid and pngs_valid
                  and markers == [MARKER] and all(unchanged.values()) and engine_unchanged
                  and head_unchanged and cleanup['released'] and sha(manifest_path) == manifest_sha and not errors
                  and not cancelled and launch_error is None and release_within_slot and not proof_errors)
        receipt = {'passed': passed, 'returncode': returncode, 'outer_timeout': timed_out,
                   'cancelled_signals': list(cancelled), 'launch_error': launch_error, 'proof_errors': proof_errors,
                   'release_within_slot': release_within_slot,
                   'process_started_utc': process_started_utc,
                   'engine_finished_utc': cleanup.get('released_utc') if cleanup['released'] and 'Godot Engine v' in log else None,
                   'process_group_released_utc': cleanup.get('released_utc'),
                   'timing_scope': 'UTC observations after controlled wrapper Popen and confirmed own-group release. Engine-finished is a release bound; individual Godot PID exit is not separately timestamped.',
                   'wall_seconds': time.monotonic() - started, 'launch_sha256': manifest_sha,
                   'log_sha256': sha(log_path), 'report': report_receipt, 'complete_checkpoint': complete_receipt,
                   'report_valid': report_valid, 'checkpoint_valid': checkpoint_valid,
                   'pngs_valid': pngs_valid, 'pngs': pngs, 'png_errors': png_errors,
                   'source_and_inputs_unchanged': unchanged, 'engine_unchanged': engine_unchanged,
                   'head_before': head, 'head_after': head_after, 'head_unchanged': head_unchanged,
                   'tracked_status_after': tracked_after, 'process_release': cleanup,
                   'engine_launched': True if 'Godot Engine v' in log else (None if process is not None else False),
                   'engine_errors': errors, 'result_markers': markers,
                   'baked_bearing_complete': report.get('baked_bearing_complete', False),
                   'scope': manifest['scope']}
    except Exception as error:
        receipt['passed'] = False
        proof_errors.append('Post-release evidence/source proof: ' + type(error).__name__ + ': ' + str(error))
    receipt['cancelled_signals'] = list(cancelled)
    receipt['passed'] = receipt.get('passed') is True and not cancelled and not proof_errors
    receipt_path = output / 'launch-result.json'
    try:
        with receipt_path.open('x') as file:
            json.dump(receipt, file, indent=2); file.write('\n')
        if cancelled and receipt['passed']:
            receipt.update(passed=False, cancelled_signals=list(cancelled))
            correction = output / 'launch-result-cancelled.json'
            with correction.open('x') as file:
                json.dump(receipt, file, indent=2); file.write('\n')
            correction.replace(receipt_path)
    except Exception as error:
        receipt['passed'] = False
        proof_errors.append('Receipt write: ' + type(error).__name__ + ': ' + str(error))
    if not receipt['passed']:
        emit('OROM_FAUNA_SURFACE_FAILED_RECEIPT', receipt)
    emit('OROM_FAUNA_SURFACE_RESULT', str(receipt_path))
    return 0 if receipt['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
