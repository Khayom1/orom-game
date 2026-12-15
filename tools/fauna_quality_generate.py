#!/usr/bin/env python3
"""Bounded, source-pinned Blender generation; never asset or native acceptance.

Preparation reads files and Git only. A real launch requires an explicit UTC
window and caller-supplied coordination reference; this tool grants no slot.
All before/after artifacts, partial output and isolated config are retained.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
BLENDER = Path('/usr/bin/blender')
BLENDER_SHA256 = '0dfe9af0f3e67643ecf15327fa5e14e7315f61d1a81afdcafe76a71b1918e2b4'
OUTPUT = Path('/home/agent/orom-fauna-03-evidence')
CHILD_SECONDS = 180
CLEANUP_SECONDS = 30
SOURCES = ('tools/fauna_quality_generate.py', 'tools/build_rural_goat.py',
           'tools/rural_fauna_assets.py', 'shaders/goat_coat.gdshader',
           'shaders/goat_details.gdshader', 'project.godot')
ASSETS = ('assets/rural_fauna/goat.glb', 'assets/rural_fauna/manifest.json',
          'assets/rural_fauna/provenance.json')


def utc_now():
    return datetime.now(timezone.utc)


def stamp(value=None):
    return (value or utc_now()).isoformat().replace('+00:00', 'Z')


def sha(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT, text=True,
                                   stderr=subprocess.PIPE, timeout=10)


def source_state():
    return {'head': git('rev-parse', 'HEAD').strip(),
            'tracked_status': git('status', '--porcelain=v1', '--untracked-files=no'),
            'changed_tracked_paths': [name for name in git('diff', '--name-only', '-z', 'HEAD').split('\0') if name],
            'hashes': {name: sha(ROOT / name) for name in SOURCES}}


def file_state(path):
    path = Path(path)
    if not path.is_file():
        return {'path': str(path), 'exists': False, 'bytes': None, 'sha256': None}
    return {'path': str(path), 'exists': True, 'bytes': path.stat().st_size,
            'sha256': sha(path)}


def write_json(path, value):
    # Each receipt is new; never overwrite a previous run or failed partial.
    path = Path(path)
    part = path.with_name(path.name + '.part')
    if path.exists():
        raise FileExistsError(str(path))
    with part.open('x', encoding='utf-8') as stream:
        json.dump(value, stream, ensure_ascii=False, indent=2, allow_nan=False)
        stream.write('\n'); stream.flush(); os.fsync(stream.fileno())
    os.replace(part, path)


def parse_utc(value):
    try:
        result = datetime.fromisoformat(value.replace('Z', '+00:00'))
    except ValueError as error:
        raise argparse.ArgumentTypeError('Use an explicit ISO UTC time ending Z or +00:00.') from error
    if result.tzinfo is None or result.utcoffset().total_seconds() != 0:
        raise argparse.ArgumentTypeError('Time must explicitly use UTC, ending Z or +00:00.')
    return result.astimezone(timezone.utc)


def require_window(args):
    now = utc_now()
    if now < args.not_before:
        raise ValueError('Window has not started; no automatic wait or launch.')
    if (args.end_by - now).total_seconds() < CHILD_SECONDS + CLEANUP_SECONDS:
        raise ValueError('Window must still contain the full 180 s child + 30 s cleanup budget.')
    return now


def prepare(args):
    if sys.platform != 'linux':
        raise ValueError('This pinned /usr/bin/blender launcher requires Linux.')
    if not re.fullmatch(r'[A-Za-z0-9_-]{1,48}', args.run):
        raise ValueError('--run requires 1-48 ASCII letters, digits, underscores or dashes.')
    if not re.fullmatch(r'[0-9a-f]{40}', args.source):
        raise ValueError('--source must be the full exact Git HEAD SHA.')
    if not args.coordination_slot.strip() or '\n' in args.coordination_slot or '\r' in args.coordination_slot:
        raise ValueError('--coordination-slot must be a nonempty single-line reference.')
    if not args.output_dir.is_absolute() or args.output_dir != OUTPUT or args.output_dir.is_symlink():
        raise ValueError('--output-dir must be the absolute directory ' + str(OUTPUT))
    if OUTPUT.exists() and not OUTPUT.is_dir():
        raise ValueError('Evidence output path is not a directory.')
    if (args.end_by - args.not_before).total_seconds() < CHILD_SECONDS + CLEANUP_SECONDS:
        raise ValueError('Requested window is shorter than 180 s + 30 s cleanup.')
    if utc_now() >= args.end_by:
        raise ValueError('Requested window has expired; no automatic rescheduling.')
    run_dir = OUTPUT / ('fauna03-generate-' + args.run)
    if OUTPUT.exists() and list(OUTPUT.glob(run_dir.name + '*')):
        raise ValueError('Run prefix already has evidence; use a fresh --run.')
    # This rejects invoking an untracked copy of the new launcher before its
    # publication, even though unrelated untracked QA work is not a dirty tree.
    git('ls-files', '--error-unmatch', '--', *SOURCES)
    source = source_state()
    if source['head'] != args.source or source['tracked_status']:
        raise ValueError('Exact requested HEAD and a clean tracked tree are required.')
    binary_sha = sha(BLENDER)
    if binary_sha != BLENDER_SHA256:
        raise ValueError('Pinned Blender file SHA256 mismatch: ' + binary_sha)
    if not os.access(BLENDER, os.X_OK):
        raise ValueError('Pinned Blender file is not executable.')
    assets = {name: file_state(ROOT / name) for name in ASSETS}
    if not all(row['exists'] for row in assets.values()):
        raise ValueError('All three original asset files must exist for preservation.')
    argv = [str(BLENDER), '--background', '--factory-startup', '--threads', '2',
            '--python-exit-code', '3', '--python', str(ROOT / 'tools/build_rural_goat.py')]
    return {'schema': 1, 'run': args.run, 'prepared_utc': stamp(),
            'coordination_slot': args.coordination_slot, 'not_before_utc': stamp(args.not_before),
            'end_by_utc': stamp(args.end_by), 'child_timeout_seconds': CHILD_SECONDS,
            'cleanup_budget_seconds': CLEANUP_SECONDS, 'run_directory': str(run_dir),
            'argv': argv, 'cwd': str(ROOT), 'binary_path': str(BLENDER),
            'binary_sha256': binary_sha, 'source_before': source, 'assets_before': assets,
            'environment_overrides': {'OMP_NUM_THREADS': '2', 'OPENBLAS_NUM_THREADS': '2',
                                      'BLENDER_USER_CONFIG': str(run_dir / 'blender-user-config')},
            'engine_launched': False, 'slot_authorization': 'Caller-supplied reference; no slot is granted by this tool.',
            'acceptance': {'export_contract': 'pending root validator/checker',
                           'native_rendering_and_runtime': 'pending authorized native validation',
                           'asset_accepted': False}}


def preserve_assets(run_dir, label):
    destination = run_dir / label
    destination.mkdir()
    result = {}
    for name in ASSETS:
        row = file_state(ROOT / name)
        if row['exists']:
            copy = destination / Path(name).name
            shutil.copyfile(ROOT / name, copy)
            row['preserved'] = file_state(copy)
            if row['sha256'] != row['preserved']['sha256']:
                raise RuntimeError('Asset changed during preservation: ' + name)
        result[name] = row
    return result


def group_alive(pgid):
    try:
        os.killpg(pgid, 0)
        return True
    except ProcessLookupError:
        return False


def reap(process):
    pid, status, usage = os.wait4(process.pid, os.WNOHANG)
    if not pid:
        return None
    process.returncode = os.waitstatus_to_exitcode(status)
    return {'returncode': process.returncode,
            'rusage': {'user_seconds': usage.ru_utime, 'system_seconds': usage.ru_stime,
                       'max_rss_kib': usage.ru_maxrss, 'major_faults': usage.ru_majflt,
                       'minor_faults': usage.ru_minflt, 'input_blocks': usage.ru_inblock,
                       'output_blocks': usage.ru_oublock},
            'rusage_scope': 'Linux wait4 for the direct Blender child; descendant accounting follows OS reaping. Not host-wide RSS or an independent whole-process-group peak.'}


def cleanup(process, result):
    began = time.monotonic(); deadline = began + CLEANUP_SECONDS; actions = []
    if group_alive(process.pid):
        try:
            os.killpg(process.pid, signal.SIGTERM); actions.append('TERM')
        except ProcessLookupError:
            pass
    while time.monotonic() < deadline:
        if result is None:
            result = reap(process)
        if result is not None and not group_alive(process.pid):
            break
        if time.monotonic() - began >= 5 and not any(action.startswith('KILL') for action in actions):
            try:
                os.killpg(process.pid, signal.SIGKILL); actions.append('KILL')
            except ProcessLookupError:
                actions.append('KILL-not-needed')
        time.sleep(min(.1, max(0, deadline - time.monotonic())))
    return result, {'actions': actions, 'wall_seconds': time.monotonic() - began,
                    'process_group_still_exists': group_alive(process.pid),
                    'child_reaped': result is not None}


def execute(args, plan):
    run_dir = Path(plan['run_directory'])
    try:
        require_window(args)
        OUTPUT.mkdir(parents=True, exist_ok=True); run_dir.mkdir()
    except (OSError, ValueError) as error:
        print(json.dumps({'engine_launched': False, 'error': str(error)}), file=sys.stderr, flush=True)
        return 2
    receipt = {'schema': 1, 'run': args.run, 'started_utc': stamp(), 'plan': plan,
               'engine_launched': False, 'errors': [], 'timed_out': False,
               'cancel_signal': None, 'asset_accepted': False}
    process = None; child = None; cancelled = [None]
    previous_handlers = {}
    try:
        receipt['preserved_before'] = preserve_assets(run_dir, 'before')
        (run_dir / 'blender-user-config').mkdir()
        if source_state() != plan['source_before'] or sha(BLENDER) != BLENDER_SHA256:
            raise ValueError('Source or Blender changed during preparation.')
        if {k: v['sha256'] for k, v in receipt['preserved_before'].items()} != {k: v['sha256'] for k, v in plan['assets_before'].items()}:
            raise ValueError('Original assets changed before launch.')
        require_window(args)
        write_json(run_dir / 'launch.json', plan)
        for sig in (signal.SIGINT, signal.SIGTERM):
            previous_handlers[sig] = signal.signal(sig, lambda number, _frame: cancelled.__setitem__(0, number))
        environment = os.environ.copy(); environment.update(plan['environment_overrides'])
        with (run_dir / 'blender.log').open('xb', buffering=0) as log:
            require_window(args)
            if cancelled[0] is not None:
                raise RuntimeError('Cancelled before native launch.')
            started = time.monotonic(); receipt['engine_started_utc'] = stamp()
            process = subprocess.Popen(plan['argv'], cwd=ROOT, env=environment,
                                       stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                       start_new_session=True)
            receipt['engine_launched'] = True; receipt['pid'] = process.pid
            write_json(run_dir / 'started.json', {'pid': process.pid, 'engine_launched': True,
                                                'utc': receipt['engine_started_utc']})
            while child is None:
                child = reap(process)
                if child is not None:
                    break
                if cancelled[0] is not None:
                    receipt['cancel_signal'] = cancelled[0]; break
                if time.monotonic() - started >= CHILD_SECONDS or (args.end_by - utc_now()).total_seconds() <= CLEANUP_SECONDS:
                    receipt['timed_out'] = True; break
                time.sleep(.1)
    except (Exception, KeyboardInterrupt) as error:
        receipt['errors'].append(type(error).__name__ + ': ' + str(error))
    finally:
        if process is not None:
            try:
                child, receipt['cleanup'] = cleanup(process, child)
            except Exception as error:
                receipt['errors'].append('cleanup: ' + repr(error))
        receipt['child'] = child; receipt['cleanup_finished_utc'] = stamp()
        cleanup_result = receipt.get('cleanup', {})
        stopped = (process is not None and cleanup_result.get('child_reaped')
                   and not cleanup_result.get('process_group_still_exists', True))
        receipt['engine_finished_utc'] = receipt['cleanup_finished_utc'] if stopped else None
        receipt['cancel_signal'] = cancelled[0]
        for sig, handler in previous_handlers.items():
            signal.signal(sig, handler)
        for name, action in [('preserved_after', lambda: preserve_assets(run_dir, 'after')),
                             ('source_after', source_state), ('binary_sha256_after', lambda: sha(BLENDER)),
                             ('native_log', lambda: file_state(run_dir / 'blender.log')),
                             ('launch_receipt', lambda: file_state(run_dir / 'launch.json'))]:
            try:
                receipt[name] = action()
            except Exception as error:
                receipt['errors'].append(name + ': ' + repr(error))
    after = receipt.get('source_after', {})
    receipt['source_unchanged'] = (after.get('head') == plan['source_before']['head']
        and after.get('hashes') == plan['source_before']['hashes']
        and set(after.get('changed_tracked_paths', [])) - {''} <= set(ASSETS))
    receipt['binary_unchanged'] = receipt.get('binary_sha256_after') == BLENDER_SHA256
    receipt['finished_utc'] = stamp()
    receipt['engine_finished_within_window'] = bool(receipt['engine_finished_utc']
        and parse_utc(receipt['engine_finished_utc']) <= args.end_by)
    artifacts = receipt.get('preserved_after', {})
    receipt['changed_assets'] = [name for name, row in artifacts.items()
                                if row['sha256'] != plan['assets_before'][name]['sha256']]
    try:
        manifest = json.loads((run_dir / 'after' / 'manifest.json').read_text(encoding='utf-8'))
        receipt['manifest_matches_export_hash'] = (isinstance(manifest, dict)
            and manifest.get('sha256') == artifacts.get(ASSETS[0], {}).get('sha256')
            and bool(artifacts.get(ASSETS[0], {}).get('bytes')))
    except (OSError, ValueError, UnicodeError) as error:
        receipt['manifest_matches_export_hash'] = False
        receipt['errors'].append('manifest: ' + str(error))
    receipt['generation_completed'] = bool(child and child['returncode'] == 0
        and not receipt['timed_out'] and receipt['cancel_signal'] is None and not receipt['errors']
        and receipt.get('cleanup', {}).get('child_reaped')
        and not receipt.get('cleanup', {}).get('process_group_still_exists', True)
        and receipt['source_unchanged'] and receipt['binary_unchanged']
        and receipt['engine_finished_within_window'] and receipt['manifest_matches_export_hash']
        and ASSETS[0] in receipt['changed_assets'] and ASSETS[1] in receipt['changed_assets'])
    receipt['status'] = 'generated_unvalidated' if receipt['generation_completed'] else 'failed_or_incomplete'
    receipt['pending'] = ['root export-contract/asset validators after engine release',
                          'authorized native import, posed rendering and runtime acceptance',
                          'root provenance/manifest publishing']
    receipt['retention'] = 'Before/after copies, partial outputs and config retained. No rollback, deletion or retry.'
    try:
        write_json(run_dir / 'receipt.json', receipt)
    except Exception as error:
        receipt['generation_completed'] = False; receipt['status'] = 'failed_or_incomplete'
        receipt['errors'].append('receipt: ' + repr(error))
    print(json.dumps(receipt, ensure_ascii=False, indent=2, allow_nan=False), flush=True)
    return 0 if receipt['generation_completed'] else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run', required=True)
    parser.add_argument('--output-dir', type=Path, default=OUTPUT)
    parser.add_argument('--coordination-slot', required=True)
    parser.add_argument('--not-before', type=parse_utc, required=True)
    parser.add_argument('--end-by', type=parse_utc, required=True)
    parser.add_argument('--source', required=True)
    parser.add_argument('--prepare-only', action='store_true')
    args = parser.parse_args()
    try:
        plan = prepare(args)
        if args.prepare_only:
            print(json.dumps(plan, ensure_ascii=False, indent=2), flush=True)
            return 0
        require_window(args)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(json.dumps({'engine_launched': False, 'error': str(error)}), file=sys.stderr, flush=True)
        return 2
    return execute(args, plan)


if __name__ == '__main__':
    raise SystemExit(main())
