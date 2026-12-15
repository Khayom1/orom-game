#!/usr/bin/env python3
"""Bound the unchanged complete Fauna movie and retain every partial output.

Preparation reads source/engine bytes only. The caller must obtain a fresh
explicit coordination GO and actual prior engine release before execution.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time

import fauna_quality_generate as bounded
import fauna_quality_render as original
import local_render
from fauna_quality_surface_cache import goat_cache_proof

ROOT = Path(__file__).resolve().parents[1]
OUTER_SECONDS = 360
INNER_SECONDS = 600
CLEANUP_SECONDS = 30


def source_state():
    return {'head': bounded.git('rev-parse', 'HEAD').strip(),
            'tracked_status': bounded.git('status', '--porcelain', '--untracked-files=no')}


def require_window(args, executing):
    now = datetime.now(timezone.utc)
    bound = OUTER_SECONDS + CLEANUP_SECONDS
    if (args.end_by - args.not_before).total_seconds() < bound or now >= args.end_by:
        raise ValueError('The slot must contain the original 360 s outer bound + 30 s cleanup.')
    if executing and (now < args.not_before or (args.end_by - now).total_seconds() < bound):
        raise ValueError('The full bound must fit now. No automatic wait, retry or shorter capture.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run', required=True)
    parser.add_argument('--output-dir', type=Path, required=True)
    parser.add_argument('--source', required=True)
    parser.add_argument('--coordination-slot', required=True)
    parser.add_argument('--not-before', type=bounded.parse_utc, required=True)
    parser.add_argument('--end-by', type=bounded.parse_utc, required=True)
    parser.add_argument('--prepare-only', action='store_true')
    args = parser.parse_args()
    if not re.fullmatch(r'[A-Za-z0-9_-]{1,48}', args.run):
        parser.error('Use a fresh ASCII --run tag of 1–48 characters.')
    if not re.fullmatch(r'[0-9a-f]{40}', args.source):
        parser.error('--source must be the exact full Git commit.')
    if not args.coordination_slot.strip() or any(c in args.coordination_slot for c in '\r\n'):
        parser.error('--coordination-slot must name the explicit GO in a single line.')
    if not args.output_dir.is_absolute() or args.output_dir.is_symlink():
        parser.error('--output-dir must be an absolute fresh directory, not a symlink.')
    output = args.output_dir.resolve()
    if output.exists():
        parser.error('Output already exists; preserve it and choose a new directory.')
    try:
        require_window(args, not args.prepare_only)
        engine, engine_sha = local_render.verify_engine(os.environ.get('OROM_GODOT', 'godot'))
        state = source_state()
        if state['head'] != args.source or state['tracked_status']:
            raise ValueError('Require exact requested source and clean tracked tree.')
        sources = original.launch_sources('capture') + [
            'tools/fauna_quality_surface_main.py', 'tools/fauna_quality_surface_cache.py',
            'tools/fauna_quality_generate.py',
            'assets/rural_fauna/goat.glb', 'assets/rural_fauna/manifest.json',
            'assets/rural_fauna/provenance.json']
        hashes = {name: bounded.sha(ROOT / name) for name in sources}
        committed = all(hashlib.sha256(subprocess.check_output(
            ['git', 'show', args.source + ':' + name], cwd=ROOT)).hexdigest() == value
            for name, value in hashes.items())
        if not committed:
            raise ValueError('Every controller, fixture and asset must match the committed source.')
        if bounded.CLEANUP_SECONDS != CLEANUP_SECONDS:
            raise ValueError('Shared bounded cleanup differs from the fixed 30 s budget.')
        cache = goat_cache_proof(ROOT)
        if not cache['passed']:
            raise ValueError('Current imported goat cache is not source-bound: ' + '; '.join(cache['errors']))
    except (ValueError, RuntimeError, OSError, subprocess.SubprocessError) as error:
        parser.error(str(error))
    argv = [sys.executable, str(ROOT / 'tools/fauna_quality_render.py'), 'capture',
            '--run', args.run, '--output-dir', str(output)]
    plan = {'schema': 1, 'kind': 'fauna03_original_full_main_capture', 'source': state,
            'source_hashes': hashes, 'goat_import_cache': cache,
            'engine': engine, 'engine_sha256': engine_sha,
            'argv': argv, 'output_dir': str(output), 'run': args.run,
            'outer_seconds': OUTER_SECONDS, 'inner_seconds': INNER_SECONDS,
            'cleanup_seconds': CLEANUP_SECONDS, 'coordination_slot': args.coordination_slot,
            'not_before': bounded.stamp(args.not_before), 'end_by': bounded.stamp(args.end_by),
            'prepare_only': args.prepare_only, 'engine_launched': False,
            'scope': 'Unchanged full-main anatomy/walk/slope/drink/80-frame refuge/streaming capture. Local software Mobile, not device FPS or subjective audio acceptance.'}
    if args.prepare_only:
        print(json.dumps(plan, indent=2)); return 0
    output.mkdir(parents=True, exist_ok=False)
    bounded.write_json(output / 'controller-launch.json', plan)
    environment = os.environ.copy()
    environment.update(OROM_GODOT=engine, OROM_RENDER_TIMEOUT=str(INNER_SECONDS))
    process = None
    result = None
    cleanup = {'process_group_still_exists': False, 'child_reaped': False}
    started = time.monotonic()
    receipt = {'process_started_utc': None, 'engine_finished_utc': None,
               'outer_timeout': False, 'engine_launched': False, 'launch_error': None}
    cancelled = []
    previous_handlers = {}
    for number in (signal.SIGTERM, signal.SIGINT):
        previous_handlers[number] = signal.getsignal(number)
        signal.signal(number, lambda received, _frame: cancelled.append(signal.Signals(received).name))
    try:
        require_window(args, True)
        if source_state() != state or any(bounded.sha(ROOT / name) != value for name, value in hashes.items()):
            raise ValueError('Source changed before launch; no process started.')
        if goat_cache_proof(ROOT) != cache:
            raise ValueError('Goat imported cache changed before launch; no process started.')
        with (output / 'controller.log').open('x') as log:
            require_window(args, True)
            if cancelled:
                raise ValueError('Cancelled before launch; no process started.')
            process = subprocess.Popen(argv, cwd=ROOT, env=environment, stdout=log,
                                       stderr=subprocess.STDOUT, start_new_session=True)
            receipt.update(process_started_utc=bounded.stamp(), wrapper_pid=process.pid,
                           engine_launched=None)
            bounded.write_json(output / 'controller-started.json', receipt)
            deadline = started + OUTER_SECONDS
            while result is None and not cancelled and time.monotonic() < deadline:
                result = bounded.reap(process)
                if result is None:
                    time.sleep(min(.1, max(0, deadline - time.monotonic())))
            receipt['outer_timeout'] = result is None and not cancelled
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        receipt['launch_error'] = str(error)
    finally:
        if process is not None:
            try:
                result, cleanup = bounded.cleanup(process, result)
            except (OSError, ValueError, subprocess.SubprocessError) as error:
                cleanup = {'process_group_still_exists': None, 'child_reaped': False,
                           'cleanup_error': str(error)}
            released = cleanup['child_reaped'] and not cleanup['process_group_still_exists']
            if released:
                receipt['engine_finished_utc'] = bounded.stamp()
            if result is not None:
                result['rusage_scope'] = 'wait4 for the direct capture wrapper and OS-reaped descendants. Not aggregate simultaneous host/GPU memory.'
    release = process is not None and cleanup['child_reaped'] and not cleanup['process_group_still_exists']
    print('OROM_FAUNA_MAIN_PROCESS_RELEASE ' + json.dumps({
        'released': release, 'engine_finished_utc': receipt['engine_finished_utc'],
        'cleanup': cleanup, 'result': result}), flush=True)
    within_slot = (receipt['engine_finished_utc'] is not None
                   and bounded.parse_utc(receipt['engine_finished_utc']) <= args.end_by)
    stem = output / ('fauna-quality-after-all-' + args.run)
    capture, capture_receipt = original.read_evidence_json(Path(str(stem) + '-launch-result.json'))
    log_path = Path(str(stem) + '-native.log')
    proof_errors = []
    cache_after = goat_cache_proof(ROOT)
    cache_unchanged = cache_after == cache and cache_after['passed']
    try:
        if log_path.is_file() and 'Godot Engine v' in log_path.read_text():
            receipt['engine_launched'] = True
    except (OSError, UnicodeError) as error:
        proof_errors.append(str(error))
    try:
        unchanged = source_state() == state and all(bounded.sha(ROOT / name) == value for name, value in hashes.items())
        engine_unchanged = bounded.sha(engine) == engine_sha
    except (OSError, subprocess.SubprocessError) as error:
        unchanged = False
        engine_unchanged = False
        proof_errors.append(str(error))
    passed = (release and result is not None and result['returncode'] == 0
              and within_slot and not cancelled and not receipt['outer_timeout'] and receipt['launch_error'] is None
              and capture.get('passed') is True and unchanged and engine_unchanged
              and cache_unchanged and not proof_errors)
    receipt.update(passed=passed, result=result, process_release=cleanup, released=release,
                   wall_seconds=time.monotonic() - started, source_unchanged=unchanged,
                   engine_unchanged=engine_unchanged, proof_errors=proof_errors,
                   goat_import_cache_after=cache_after, goat_import_cache_unchanged=cache_unchanged,
                   cancelled_signals=cancelled, release_within_slot=within_slot,
                   capture_result=capture_receipt, scope=plan['scope'])
    try:
        bounded.write_json(output / 'controller-result.json', receipt)
    except (OSError, ValueError) as error:
        passed = False
        receipt.update(passed=False, receipt_write_error=str(error))
        print('OROM_FAUNA_MAIN_RECEIPT_WRITE_FAILED ' + json.dumps(receipt), flush=True)
    for number, handler in previous_handlers.items():
        signal.signal(number, handler)
    print('OROM_FAUNA_FULL_MAIN_RESULT ' + str(output / 'controller-result.json'), flush=True)
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
