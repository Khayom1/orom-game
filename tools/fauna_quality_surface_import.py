#!/usr/bin/env python3
"""One source-pinned original Godot import, with preserved goat-cache evidence.

Preparation reads files and hashes only. Execution requires publication as
tools/fauna_quality_surface_import.py and a separate explicit coordination GO;
external copies are limited to preparation.
No retry, configure_imports, asset rebuild, cache deletion or automatic wait.
"""
import argparse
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

sys.dont_write_bytecode = True
INSTALLED = 'tools/fauna_quality_surface_import.py'
CHILD_SECONDS = 180
CLEANUP_SECONDS = 30
SOURCES = (INSTALLED, 'tools/fauna_quality_generate.py',
           'tools/fauna_quality_surface_cache.py', 'tools/local_render.py',
           '.github/workflows/android.yml', 'project.godot',
           'assets/rural_fauna/goat.glb', 'assets/rural_fauna/manifest.json',
           'assets/rural_fauna/provenance.json', 'shaders/goat_coat.gdshader',
           'shaders/goat_details.gdshader')
WORKFLOW_COMMAND = 'godot --headless --path . --editor --import 2>&1 | tee build/import.log'
LOG_ERRORS = re.compile(r'SCRIPT ERROR|Parse Error|Shader compilation failed|Failed to load|ERROR:'
                        r'|ObjectDB instances leaked|resources still in use|RID allocations of type', re.I)
MAX_CACHE_COPY_BYTES = 64 * 1024 * 1024


def emit(label, value):
    text = label + ' ' + json.dumps(value, ensure_ascii=False, allow_nan=False)
    for stream in (sys.stdout, sys.stderr):
        try:
            print(text, file=stream, flush=True)
            return True
        except (OSError, ValueError):
            pass
    return False


def window(args, bounded, executing):
    now = bounded.utc_now()
    seconds = CHILD_SECONDS + CLEANUP_SECONDS
    if (args.end_by - args.not_before).total_seconds() < seconds or now >= args.end_by:
        raise ValueError('A fresh explicit window must contain 180 s import plus 30 s cleanup.')
    if executing and (now < args.not_before or (args.end_by - now).total_seconds() < seconds):
        raise ValueError('The complete 210 s bound must fit now; no automatic wait or rescheduling.')


def source_state(repo, bounded):
    return {'head': bounded.git('rev-parse', 'HEAD').strip(),
            'tree': bounded.git('rev-parse', 'HEAD^{tree}').strip(),
            'tracked_status': bounded.git('status', '--porcelain=v1', '--untracked-files=no'),
            'hashes': {name: bounded.sha(repo / name) if (repo / name).is_file() else None
                       for name in SOURCES}}


def cache_inventory(repo, bounded, cache):
    """Raw paths/hashes only. Stale MD5 content is allowed before import."""
    source = repo / 'assets/rural_fauna/goat.glb'
    remap = Path(str(source) + '.import')
    paths = {'source_glb': source, 'import_remap': remap,
             'imported_scene': None, 'import_md5': None}
    result = {'files': {}, 'errors': [], 'freshness_checked': False}
    try:
        if remap.is_symlink():
            raise ValueError('Goat remap is a symlink; no cache path is guessed.')
        if remap.is_file():
            text = remap.read_text(encoding='utf-8')
            mapping = cache.section(text, 'remap'); deps = cache.section(text, 'deps')
            location = cache.value(mapping, 'path')
            if (cache.value(mapping, 'importer') != 'scene'
                    or cache.value(mapping, 'type') != 'PackedScene'
                    or cache.value(deps, 'source_file') != cache.SOURCE
                    or not isinstance(location, str)
                    or not re.fullmatch(r'res://\.godot/imported/goat\.glb-[0-9a-f]{32}\.scn', location)
                    or cache.value(deps, 'dest_files') != [location]):
                raise ValueError('Expected exactly one scoped goat PackedScene remap.')
            scene = repo / location.removeprefix('res://')
            if not scene.resolve().is_relative_to((repo / '.godot/imported').resolve()):
                raise ValueError('Goat scene remap escapes the imported-cache directory.')
            paths.update(imported_scene=scene, import_md5=scene.with_suffix('.md5'))
        elif list((repo / '.godot/imported').glob('goat.glb-*')):
            raise ValueError('Remap missing but orphan goat-cache files exist; no file is guessed or deleted.')
    except Exception as error:
        result['errors'].append(type(error).__name__ + ': ' + str(error))
    for role, path in paths.items():
        try:
            if path is None:
                row = {'path': None, 'exists': False, 'bytes': None, 'sha256': None,
                       'missing_reason': 'No remap-derived path is available.'}
            else:
                if path.is_symlink() or (path.exists() and not path.is_file()):
                    raise ValueError('Cache preservation requires a regular file: ' + str(path))
                row = bounded.file_state(path)
                if not row['exists']:
                    row['missing_reason'] = 'The declared file does not exist before this observation.'
            result['files'][role] = row
        except Exception as error:
            result['files'][role] = {'path': str(path), 'exists': None, 'bytes': None, 'sha256': None}
            result['errors'].append(role + ': ' + str(error))
    return result


def preserve_cache(repo, destination, bounded, cache):
    observed = cache_inventory(repo, bounded, cache)
    result = {'snapshot': observed, 'copies': {}, 'errors': list(observed['errors'])}
    if sum(row['bytes'] or 0 for row in observed['files'].values()) > MAX_CACHE_COPY_BYTES:
        result['errors'].append('Scoped goat-cache copy exceeds the declared 64 MiB preservation budget.')
        return result
    destination.mkdir()
    for role, row in observed['files'].items():
        if row['exists'] is not True:
            continue
        original = Path(row['path']); copy = destination / original.name
        try:
            shutil.copyfile(original, copy)
            saved = bounded.file_state(copy)
            result['copies'][role] = saved
            if any(saved[key] != row[key] for key in ('bytes', 'sha256')):
                raise ValueError('Preserved raw bytes do not match the observed file.')
        except Exception as error:
            result['errors'].append(role + ': ' + str(error))
    if cache_inventory(repo, bounded, cache) != observed:
        result['errors'].append('Canonical goat/cache files changed during raw preservation.')
    return result


def execute(args, plan, repo, engine, bounded, cache):
    output = args.output_dir.resolve()
    receipt = {'passed': False, 'plan': plan, 'errors': [], 'engine_launched': False,
               'engine_started_utc': None, 'process_started_utc': None, 'engine_finished_utc': None,
               'child_reaped_observed_utc': None, 'process_group_released_utc': None,
               'timed_out': False, 'cancel_signal': None,
               'process_release': {'released': False, 'state': 'NOT STARTED',
                                   'child_reaped': False, 'process_group_still_exists': False}}
    process = None; child = None; cancelled = [None]; created = False
    previous = {}
    for number in (signal.SIGTERM, signal.SIGINT):
        previous[number] = signal.signal(number, lambda received, _frame: cancelled.__setitem__(0, received))
    try:
        try:
            window(args, bounded, True)
            output.mkdir(parents=True, exist_ok=False); created = True
            bounded.write_json(output / 'launch.json', plan)
            before = preserve_cache(repo, output / 'before', bounded, cache)
            receipt['preserved_before'] = before
            bounded.write_json(output / 'before.json', before)
            if before['errors'] or before['snapshot'] != plan['cache_before']:
                raise ValueError('Before-import raw cache preservation is incomplete or changed.')
            if source_state(repo, bounded) != plan['source_before'] or bounded.sha(engine) != plan['engine_sha256']:
                raise ValueError('Pinned source or Godot bytes changed before import.')
            if cache_inventory(repo, bounded, cache) != before['snapshot']:
                raise ValueError('Goat cache changed after preservation; no import launched.')
            with (output / 'import.log').open('xb', buffering=0) as log:
                window(args, bounded, True)
                if cancelled[0] is not None:
                    raise ValueError('Cancelled before import; no native process launched.')
                process = subprocess.Popen(plan['argv'], cwd=repo, stdin=subprocess.DEVNULL,
                                           stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
                receipt['process_release'] = {'released': False, 'state': 'NOT RELEASED', 'group': process.pid,
                                              'child_reaped': False, 'process_group_still_exists': None}
                started = time.monotonic()
                receipt.update(engine_launched=True, engine_started_utc=bounded.stamp(), pid=process.pid)
                receipt['process_started_utc'] = receipt['engine_started_utc']
                bounded.write_json(output / 'started.json', {
                    'pid': process.pid, 'group': process.pid, 'engine_launched': True,
                    'utc': receipt['engine_started_utc'], 'process_release': receipt['process_release']})
                deadline = started + CHILD_SECONDS
                while child is None:
                    child = bounded.reap(process)
                    if child is not None:
                        receipt['child_reaped_observed_utc'] = bounded.stamp()
                        break
                    if cancelled[0] is not None:
                        break
                    if time.monotonic() >= deadline or (args.end_by - bounded.utc_now()).total_seconds() <= CLEANUP_SECONDS:
                        receipt['timed_out'] = True; break
                    time.sleep(min(.1, max(0.0, deadline - time.monotonic())))
        except (Exception, KeyboardInterrupt) as error:
            receipt['errors'].append(type(error).__name__ + ': ' + str(error))
        finally:
            if process is not None:
                try:
                    child, cleanup = bounded.cleanup(process, child)
                    released = cleanup.get('child_reaped') is True and cleanup.get('process_group_still_exists') is False
                    receipt['process_release'] = dict(cleanup, released=released,
                        state='RELEASED' if released else 'NOT RELEASED', group=process.pid)
                except Exception as error:
                    receipt['process_release'] = {'released': False, 'state': 'NOT RELEASED',
                                                  'group': process.pid, 'child_reaped': None,
                                                  'process_group_still_exists': None, 'cleanup_error': str(error)}
                if receipt['process_release']['released']:
                    receipt['engine_finished_utc'] = bounded.stamp()
                    receipt['process_group_released_utc'] = receipt['engine_finished_utc']
            if child is not None:
                if receipt['child_reaped_observed_utc'] is None:
                    receipt['child_reaped_observed_utc'] = bounded.stamp()
                child['rusage_scope'] = 'Linux wait4 for the direct Godot editor/import child; descendant accounting follows OS reaping. Not simultaneous group/host/GPU peak memory.'
            receipt.update(child=child, cancel_signal=cancelled[0],
                           release_within_slot=bool(receipt['engine_finished_utc']
                               and bounded.parse_utc(receipt['engine_finished_utc']) <= args.end_by))
            release_record = {key: receipt[key] for key in (
                'engine_launched', 'engine_started_utc', 'engine_finished_utc', 'process_release',
                'process_started_utc', 'child_reaped_observed_utc', 'process_group_released_utc',
                'release_within_slot', 'cancel_signal', 'timed_out', 'child')}
            if not emit('OROM_FAUNA_IMPORT_PROCESS_RELEASE', release_record):
                receipt['errors'].append('Immediate process-release receipt could not be printed.')
        if created:
            try:
                bounded.write_json(output / 'released.json', release_record)
            except Exception as error:
                receipt['errors'].append('release receipt: ' + str(error))
        stopped = receipt['process_release'].get('released') is True
        receipt.update(source_unchanged=False, engine_unchanged=False, cache_current=False,
                       native_log_valid=False, preservation_complete=False)
        if stopped:
            try:
                after = preserve_cache(repo, output / 'after', bounded, cache)
                receipt['preserved_after'] = after
                bounded.write_json(output / 'after.json', after)
                proof = cache.goat_cache_proof(repo)  # Freshness is tested AFTER import/release only.
                receipt['goat_cache_after'] = proof
                bounded.write_json(output / 'cache-proof-after.json', proof)
                receipt['cache_current'] = proof['passed'] and not after['errors'] and all(
                    all(row[key] == after['snapshot']['files'][role][key] for key in ('path', 'bytes', 'sha256'))
                    for role, row in proof['files'].items())
                receipt['preservation_complete'] = not receipt['preserved_before']['errors'] and not after['errors']
            except Exception as error:
                receipt['errors'].append('after-import cache proof/preservation: ' + str(error))
            for name, action in (
                    ('source_after', lambda: source_state(repo, bounded)),
                    ('engine_sha256_after', lambda: bounded.sha(engine)),
                    ('native_log', lambda: bounded.file_state(output / 'import.log')),
                    ('launch_receipt', lambda: bounded.file_state(output / 'launch.json'))):
                try:
                    receipt[name] = action()
                except Exception as error:
                    receipt['errors'].append(name + ': ' + str(error))
            receipt['source_unchanged'] = receipt.get('source_after') == plan['source_before']
            receipt['engine_unchanged'] = receipt.get('engine_sha256_after') == plan['engine_sha256']
            try:
                log = (output / 'import.log').read_text(errors='replace')
                receipt['log_errors'] = [line for line in log.splitlines() if LOG_ERRORS.search(line)]
                receipt['engine_banner_observed'] = bool(re.search(r'^Godot Engine v4\.6\.3\.stable\.', log, re.M))
                receipt['native_log_valid'] = receipt['engine_banner_observed'] and not receipt['log_errors']
            except Exception as error:
                receipt['errors'].append('after-import log proof: ' + str(error))
        else:
            receipt['after_import_status'] = 'No stable after-proof: import did not start or the owned process group is NOT RELEASED. Raw log and prior copies remain in this attempt.'
        receipt['cancel_signal'] = cancelled[0]
        receipt['passed'] = bool(child and child['returncode'] == 0 and stopped
            and receipt['release_within_slot'] and not receipt['timed_out'] and cancelled[0] is None
            and not receipt['errors'] and receipt['source_unchanged'] and receipt['engine_unchanged']
            and receipt['cache_current'] and receipt['native_log_valid'] and receipt['preservation_complete'])
        receipt['status'] = 'original_import_complete_cache_current' if receipt['passed'] else 'failed_or_incomplete'
        receipt['scope'] = 'One original editor/import command. Cache consistency only; posed art, runtime gates, device FPS and subjective quality remain separate.'
        receipt['timing_scope'] = 'UTC observations after Popen, wait4 result or cleanup return, and confirmed own-group release. The cleanup helper does not expose a separate timestamp for its internal wait4 call.'
        try:
            if not created:
                raise ValueError('Fresh attempt directory was not created; no existing evidence is modified.')
            bounded.write_json(output / 'receipt.json', receipt)
            if cancelled[0] is not None and receipt['passed']:
                receipt.update(passed=False, status='failed_or_incomplete', cancel_signal=cancelled[0])
                bounded.write_json(output / 'receipt-cancelled.json', receipt)
                os.replace(output / 'receipt-cancelled.json', output / 'receipt.json')
        except Exception as error:
            receipt.update(passed=False, status='failed_or_incomplete')
            receipt['errors'].append('final receipt: ' + str(error))
        emit('OROM_FAUNA_IMPORT_RESULT', receipt)
        return 0 if receipt['passed'] else 1
    finally:
        for number, handler in previous.items():
            signal.signal(number, handler)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, required=True)
    parser.add_argument('--godot', required=True)
    parser.add_argument('--output-dir', type=Path, required=True)
    parser.add_argument('--source', required=True)
    parser.add_argument('--coordination-slot', required=True)
    parser.add_argument('--not-before', required=True)
    parser.add_argument('--end-by', required=True)
    parser.add_argument('--prepare-only', action='store_true')
    args = parser.parse_args()
    repo = args.repo.resolve()
    sys.path.insert(0, str(repo / 'tools'))
    import fauna_quality_generate as bounded
    import fauna_quality_surface_cache as cache
    import local_render
    try:
        if sys.platform != 'linux' or bounded.ROOT != repo or bounded.CLEANUP_SECONDS != CLEANUP_SECONDS:
            raise ValueError('Require this Linux checkout and the reviewed fixed 30 s cleanup helper.')
        if not re.fullmatch(r'[0-9a-f]{40}', args.source):
            raise ValueError('--source must be the exact full Git commit pinned by the GO.')
        if not args.coordination_slot.strip() or any(c in args.coordination_slot for c in '\r\n'):
            raise ValueError('--coordination-slot must name the separate explicit GO on one line.')
        output = args.output_dir
        if (not output.is_absolute() or output.exists() or output.is_symlink()
                or not re.fullmatch(r'[A-Za-z0-9_-]{1,64}', output.name)
                or output.resolve().is_relative_to(repo)):
            raise ValueError('--output-dir must be a fresh absolute evidence directory outside the checkout.')
        args.not_before = bounded.parse_utc(args.not_before); args.end_by = bounded.parse_utc(args.end_by)
        window(args, bounded, not args.prepare_only)
        engine, engine_sha = local_render.verify_engine(args.godot)  # Hash only; no version/native call.
        source = source_state(repo, bounded)
        if source['head'] != args.source or source['tracked_status']:
            raise ValueError('Require the exact pinned HEAD and a clean tracked tree.')
        workflow = (repo / '.github/workflows/android.yml').read_text()
        if WORKFLOW_COMMAND not in [line.strip() for line in workflow.splitlines()]:
            raise ValueError('Original workflow import command changed; review instead of guessing.')
        committed = True
        for name, digest in source['hashes'].items():
            found = subprocess.run(['git', 'show', args.source + ':' + name], cwd=repo,
                                   stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=10)
            committed = committed and digest is not None and found.returncode == 0 and hashlib.sha256(found.stdout).hexdigest() == digest
        ready = Path(__file__).resolve() == repo / INSTALLED and committed
        if not args.prepare_only and not ready:
            raise ValueError('External draft cannot execute: publish the installed controller and valid asset first.')
        before = cache_inventory(repo, bounded, cache)
        plan = {'schema': 1, 'kind': 'fauna03_original_project_import', 'prepared_utc': bounded.stamp(),
                'source_before': source, 'requested_source': args.source, 'installed_committed_ready': ready,
                'controller_sha256': bounded.sha(Path(__file__)), 'engine': engine, 'engine_sha256': engine_sha,
                'argv': [engine, '--headless', '--path', '.', '--editor', '--import'], 'cwd': str(repo),
                'workflow_command': WORKFLOW_COMMAND, 'child_timeout_seconds': CHILD_SECONDS,
                'cleanup_budget_seconds': CLEANUP_SECONDS, 'required_remaining_slot_seconds': 210,
                'maximum_raw_cache_copy_bytes': MAX_CACHE_COPY_BYTES,
                'coordination_slot': args.coordination_slot, 'not_before': bounded.stamp(args.not_before),
                'end_by': bounded.stamp(args.end_by), 'output_dir': str(output.resolve()), 'cache_before': before,
                'prepare_only': args.prepare_only, 'engine_launched': False,
                'preservation': 'Raw before/after goat, remap, sole SCN and MD5 copies with missing files explicit. Canonical caches are never manually removed/restored; normal Godot import may replace them. No asset reconfiguration or retry.',
                'scope': 'First original workflow import only; separate explicit GO required. This controller grants no slot or geometry/runtime acceptance.'}
    except (OSError, ValueError, RuntimeError, argparse.ArgumentTypeError, subprocess.SubprocessError) as error:
        emit('OROM_FAUNA_IMPORT_REFUSED', {'engine_launched': False, 'error': str(error)})
        return 2
    if args.prepare_only:
        print(json.dumps(plan, ensure_ascii=False, indent=2)); return 0
    return execute(args, plan, repo, engine, bounded, cache)


if __name__ == '__main__':
    raise SystemExit(main())
