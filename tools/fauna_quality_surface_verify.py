#!/usr/bin/env python3
"""Draft: preserve evidence around one unchanged original Fauna fixture gate.

Install/commit under tools only after the source freeze is released. This
external draft permits preparation but refuses native execution. No editor,
import, render/profile/full-main support, or automatic coordination waiting.
"""
import argparse
import ast
from datetime import datetime, timezone
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time
from types import SimpleNamespace

sys.dont_write_bytecode = True
GATES = ('fauna', 'world', 'motion', 'flee', 'turn', 'recovery', 'behavior',
         'lifecycle', 'audio', 'session-save')
MAX_ARCHIVE_BYTES = 64 * 1024 * 1024
MAX_ARCHIVE_FILES = 512


def utc():
    return datetime.now(timezone.utc).isoformat()


def emit(label, payload):
    """Keep release/failure evidence visible even when the receipt disk fails."""
    line = label + ' ' + json.dumps(payload)
    for stream in (sys.stdout, sys.stderr):
        try:
            print(line, file=stream, flush=True)
            return True
        except (OSError, ValueError):
            pass
    return False


def module(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


def original_gate(path, repo, engine, gate):
    """Read the canonical literal table, including its exact native prefix."""
    main = next(n for n in ast.parse(path.read_text()).body
                if isinstance(n, ast.FunctionDef) and n.name == 'main')
    native = next(n.value for n in main.body if isinstance(n, ast.Assign)
                  and any(isinstance(t, ast.Name) and t.id == 'native' for t in n.targets))
    table = next(n.value for n in main.body if isinstance(n, ast.AnnAssign)
                 and isinstance(n.target, ast.Name) and n.target.id == 'gates')
    context = {'ROOT': repo, 'engine': engine, 'sys': SimpleNamespace(executable=sys.executable), 'str': str}
    allowed = (ast.Expression, ast.Dict, ast.List, ast.Tuple, ast.Constant, ast.Name,
               ast.Load, ast.BinOp, ast.Add, ast.Call, ast.Attribute)
    for expression in (native, table):
        for node in ast.walk(expression):
            if not isinstance(node, allowed):
                raise ValueError('Original gate table shape changed; review instead of guessing')
            if isinstance(node, ast.Call) and not (isinstance(node.func, ast.Name) and node.func.id == 'str'):
                raise ValueError('Unexpected callable in original gate table')
            if isinstance(node, ast.Attribute) and not (isinstance(node.value, ast.Name)
                                                        and node.value.id == 'sys' and node.attr == 'executable'):
                raise ValueError('Unexpected attribute in original gate table')
        value = eval(compile(ast.Expression(expression), str(path), 'eval'), {'__builtins__': {}}, context)
        if expression is native:
            context['native'] = value
    command, timeout, marker, outputs = value[gate]
    if command[0] != str(engine) or command[1] != '--headless' or '--script' not in command:
        raise ValueError('Only reviewed direct headless native fixture gates are supported')
    if not isinstance(timeout, int) or not 0 < timeout <= 180:
        raise ValueError('Original bound outside this draft scope; do not shorten it')
    if len(outputs) != 1:
        raise ValueError('Original output schema changed; review the report path before adoption')
    return command, timeout, marker, outputs


def check_slot(start, end, seconds, prepare):
    now = datetime.now(timezone.utc)
    if (end - start).total_seconds() < seconds or end <= now:
        raise ValueError(f'Fresh slot must cover the original native bound plus 35 seconds ({seconds}s)')
    if not prepare and (now < start or (end - now).total_seconds() < seconds):
        raise ValueError('Slot not open or insufficient time remains; no automatic wait')


def inventory(path, sha):
    if path.is_symlink():
        raise ValueError('Evidence symlink is outside the reviewed preservation scope: ' + str(path))
    if not path.exists():
        return {}
    candidates = sorted(path.rglob('*')) if path.is_dir() else [path]
    rows = {}
    total = 0
    for item in candidates:
        if item.is_symlink():
            raise ValueError('Evidence symlink is outside the reviewed preservation scope: ' + str(item))
        if not item.is_file():
            continue
        total += item.stat().st_size
        if len(rows) >= MAX_ARCHIVE_FILES or total > MAX_ARCHIVE_BYTES:
            raise ValueError('Evidence archive exceeds the declared file/byte budget; nothing may be cleared')
        key = str(item.relative_to(path)) if path.is_dir() else '.'
        rows[key] = {'bytes': item.stat().st_size, 'sha256': sha(item)}
    return rows


def copy_verified(source, target, sha, remove=False):
    before = inventory(source, sha)
    if target.exists() or target.is_symlink():
        raise ValueError('Archive destination already exists: ' + str(target))
    target.parent.mkdir(parents=True, exist_ok=True)
    if source.is_dir():
        shutil.copytree(source, target)
    else:
        shutil.copy2(source, target)
    if inventory(target, sha) != before or inventory(source, sha) != before:
        raise ValueError('Archive copy/source changed; original is not cleared: ' + str(source))
    if remove:
        if source.is_dir():
            shutil.rmtree(source)
        else:
            source.unlink()
    return before


def release(process, native_start, native_bound, inspect_group):
    """No borrowed fixed render deadline; selected original bound is intact."""
    began = time.monotonic()
    deadline = min(began + 5.0, native_start + native_bound + 35.0)
    result = {'group': process.pid, 'errors': [], 'signals': [], 'remaining_members': []}
    try:
        if inspect_group(process.pid) or process.poll() is None:
            try:
                os.killpg(process.pid, signal.SIGKILL)
                result['signals'].append('SIGKILL')
            except ProcessLookupError:
                pass
        try:
            process.wait(timeout=max(0.0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            result['errors'].append('Native child not reaped within the explicit cleanup deadline')
        result['remaining_members'] = inspect_group(process.pid)
        while result['remaining_members'] and time.monotonic() < deadline:
            time.sleep(max(0.0, min(.05, deadline - time.monotonic())))
            result['remaining_members'] = inspect_group(process.pid)
    except (OSError, ValueError) as error:
        result['errors'].append(str(error))
    released = process.poll() is not None and not result['remaining_members'] and not result['errors']
    result.update(released=released, state='RELEASED' if released else 'NOT RELEASED',
                  released_utc=utc() if released else None, native_reaped=process.poll() is not None,
                  wall_seconds=time.monotonic() - began, maximum_cleanup_seconds=5)
    return result


def report_proof(path, gate, digest):
    """Read the original aggregate and check rows, without redoing their math."""
    result = {'path': str(path), 'passed': False, 'parsed': False, 'errors': []}
    try:
        raw = path.read_bytes()
        result.update(bytes=len(raw), sha256=digest(raw))
        data = json.loads(raw)
        if not isinstance(data, dict):
            raise ValueError('Fresh original report is not a JSON object')
        result['parsed'] = True
        checks = data.get('checks')
        if not isinstance(checks, list) or not checks:
            raise ValueError('Fresh original report has no nonempty checks array')
        rows_ok = all(isinstance(row, dict) and row.get('passed') is True for row in checks)
        result.update(check_count=len(checks), all_original_check_rows_passed=rows_ok)
        field = 'passed' if gate in ('audio', 'session-save') else 'failed'
        aggregate = data.get(field)
        aggregate_ok = aggregate is True if field == 'passed' else type(aggregate) is int and aggregate == 0
        result.update(aggregate_field=field, aggregate_value=aggregate, aggregate_valid=aggregate_ok)
        if not rows_ok:
            result['errors'].append('At least one original check row is missing or does not have passed=true')
        if not aggregate_ok:
            result['errors'].append('Original aggregate is not ' + ('passed=true' if field == 'passed' else 'integer failed=0'))
        result['passed'] = rows_ok and aggregate_ok
    except (OSError, ValueError, TypeError) as error:
        result['errors'].append(str(error))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', required=True, type=Path)
    parser.add_argument('--godot', required=True, type=Path)
    parser.add_argument('--gate', choices=GATES, required=True)
    parser.add_argument('--output-dir', required=True, type=Path)
    parser.add_argument('--source', required=True)
    parser.add_argument('--coordination-slot', required=True)
    parser.add_argument('--not-before', required=True)
    parser.add_argument('--end-by', required=True)
    parser.add_argument('--prepare-only', action='store_true')
    args = parser.parse_args()
    if not re.fullmatch(r'[0-9a-f]{40}', args.source):
        parser.error('--source must be the exact full Git commit pinned by the coordination GO')
    repo = args.repo.resolve(); engine = args.godot.resolve(); output = args.output_dir
    if not output.is_absolute() or output.exists() or not re.fullmatch(r'[A-Za-z0-9_-]{1,64}', output.name):
        parser.error('Choose a fresh absolute evidence directory with an ASCII run tag')
    output = output.resolve()
    if output.is_relative_to(repo):
        parser.error('Use a fresh external evidence directory outside the checkout and fixed gate outputs')
    if not args.coordination_slot.strip() or any(c in args.coordination_slot for c in '\r\n'):
        parser.error('Explicit coordination slot is required on a single line')
    sys.path.insert(0, str(repo / 'tools'))
    controls = module(repo / 'tools/fauna_quality_surface_render.py', 'fauna_surface_controls')
    original_path = repo / 'tools/fauna_quality_verify.py'
    original = module(original_path, 'fauna_original_gate_definitions')
    cache_installed = repo / 'tools/fauna_quality_surface_cache.py'
    cache_path = cache_installed if cache_installed.is_file() else Path(__file__).with_name('fauna_quality_surface_cache.py')
    cache = module(cache_path, 'fauna_surface_cache_proof')
    command, bound, marker, outputs = original_gate(original_path, repo, engine, args.gate)
    start = controls.timestamp(args.not_before); end = controls.timestamp(args.end_by)
    check_slot(start, end, bound + 35, args.prepare_only)
    if controls.sha(engine) != original.ENGINE_SHA:
        parser.error('Acceptance engine bytes do not match the original pinned executable')
    cache_before = cache.goat_cache_proof(repo)
    if not args.prepare_only and not cache_before['passed']:
        parser.error('Goat imported cache is not current: ' + '; '.join(cache_before['errors']))
    owned = [repo / item for item in outputs]
    for path in owned:
        if path.is_symlink() or not path.resolve().is_relative_to(repo / 'build'):
            parser.error('Only the original gate\'s own regular build output paths can be preserved')
        inventory(path, controls.sha)
    installed = repo / 'tools/fauna_quality_surface_verify.py'
    fixture = repo / command[command.index('--script') + 1].removeprefix('res://')
    required = [installed, original_path, repo / 'tools/fauna_quality_surface_render.py',
                repo / 'tools/local_render.py', cache_installed, repo / 'project.godot', fixture]
    before = original.source_hashes()
    before.update({str(path.relative_to(repo)): controls.sha(path) for path in required if path.is_file()})
    head, dirty = controls.git_state()
    if head != args.source:
        parser.error('Current HEAD does not equal the exact --source pinned by the coordination GO')
    committed = True
    for path in required:
        found = subprocess.run(['git', 'show', head + ':' + str(path.relative_to(repo))], cwd=repo,
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        committed = committed and found.returncode == 0 and path.is_file() and controls.digest(found.stdout) == controls.sha(path)
    runnable = Path(__file__).resolve() == installed and committed and not dirty
    if not args.prepare_only and not runnable:
        parser.error('External draft cannot execute: install/commit after freeze and keep tracked source clean')
    plan = {'schema': 1, 'gate': args.gate, 'native_argv': command, 'native_timeout_seconds': bound,
            'cleanup_timeout_seconds': 5, 'required_slot_seconds': bound + 35,
            'original_success_marker': marker, 'original_outputs': outputs,
            'gate_definition_sha256': controls.sha(original_path), 'engine_sha256': original.ENGINE_SHA,
            'source_commit': head, 'requested_source': args.source, 'source_hashes': before, 'tracked_status': dirty,
            'installed_committed_ready': runnable, 'draft_sha256': controls.sha(Path(__file__)),
            'cache_helper_sha256': controls.sha(cache_path), 'goat_cache_before': cache_before,
            'coordination_slot': args.coordination_slot, 'not_before': start.isoformat(), 'end_by': end.isoformat(),
            'output_dir': str(output), 'prepare_only': args.prepare_only, 'engine_launched': False,
            'preservation': 'Verified prior copies, fresh fixed output paths, verified fresh archives, then byte-identical prior restoration only after confirmed process-group release.',
            'limits': 'One unchanged headless fixture. No editor/import execution, posed renderer, full-main, profile, LAN, cold-save, broad Python or asset suite. Read-only goat cache proof does not replace the separately coordinated import job or its geometry contract.'}
    if args.prepare_only:
        print(json.dumps(plan, indent=2)); return 0
    receipt = {'passed': False, 'plan': plan, 'prior': {}, 'fresh': {}, 'restore': {}, 'errors': [],
               'process_started_utc': None, 'engine_finished_utc': None, 'timed_out': False,
               'exit_code': None, 'engine_launched': False,
               'process_release': {'released': False, 'state': 'NOT STARTED', 'released_utc': None}}
    process = None
    native_start = 0.0
    cleared = set()
    output_created = False
    cancelled = []
    previous_handlers = {}

    def cancellation(received, _frame):
        name = signal.Signals(received).name
        if name not in cancelled:
            cancelled.append(name)

    for number in (signal.SIGTERM, signal.SIGINT):
        previous_handlers[number] = signal.getsignal(number)
        signal.signal(number, cancellation)
    try:
        try:
            output.mkdir(parents=True, exist_ok=False)
            output_created = True
            with (output / 'launch.json').open('x') as file:
                json.dump(plan, file, indent=2); file.write('\n')
            # Copy every prior artifact before clearing any fixed path.
            for path in owned:
                if cancelled:
                    raise ValueError('Cancelled before launch; prior artifacts are retained')
                if path.exists():
                    relative = path.relative_to(repo)
                    receipt['prior'][str(relative)] = copy_verified(path, output / 'prior' / relative, controls.sha)
            for path in owned:
                if cancelled:
                    raise ValueError('Cancelled before launch; verified prior artifacts will be restored')
                relative = str(path.relative_to(repo))
                if path.exists():
                    if relative not in receipt['prior'] or inventory(path, controls.sha) != receipt['prior'][relative]:
                        raise ValueError('Fixed output changed after verified preservation; it is not cleared')
                    cleared.add(relative)
                    if path.is_dir():shutil.rmtree(path)
                    else:path.unlink()
                else:
                    cleared.add(relative)
            current_head, current_dirty = controls.git_state()
            if current_head != args.source or current_dirty or any(controls.sha(repo / name) != digest for name, digest in before.items()):
                raise ValueError('Pinned HEAD/source changed before launch; no native process started')
            cache_now = cache.goat_cache_proof(repo)
            if not cache_now['passed'] or cache_now['files'] != cache_before['files']:
                raise ValueError('Goat source/imported cache changed before launch; do not auto-import')
            with (output / 'native.log').open('x') as log:
                # The complete original native bound still has to fit after all I/O.
                check_slot(start, end, bound + 35, False)
                if cancelled:
                    raise ValueError('Cancelled before launch; no native process started')
                process = subprocess.Popen(command, cwd=repo, stdout=log, stderr=subprocess.STDOUT,
                                           start_new_session=True)
                receipt['process_release'] = {'released': False, 'state': 'NOT RELEASED',
                                              'group': process.pid, 'released_utc': None}
                native_start = time.monotonic()
                receipt.update(process_started_utc=utc(), engine_launched=True, native_pid=process.pid)
                deadline = native_start + bound
                while process.poll() is None and not cancelled and time.monotonic() < deadline:
                    time.sleep(min(.1, max(0.0, deadline - time.monotonic())))
                receipt['timed_out'] = process.poll() is None and not cancelled
        except (Exception, KeyboardInterrupt) as error:
            receipt['errors'].append(type(error).__name__ + ': ' + str(error))
        finally:
            if process is not None:
                try:
                    receipt['process_release'] = release(process, native_start, bound, controls.group_members)
                    receipt['exit_code'] = process.poll()
                except (Exception, KeyboardInterrupt) as error:
                    receipt['process_release'] = {'released': False, 'state': 'NOT RELEASED',
                                                  'group': process.pid, 'released_utc': None,
                                                  'cleanup_error': type(error).__name__ + ': ' + str(error)}
                if receipt['process_release'].get('released') is True:
                    receipt['engine_finished_utc'] = receipt['process_release'].get('released_utc')
            receipt['process_group_released_utc'] = receipt['engine_finished_utc']
            try:
                receipt['release_within_slot'] = (receipt['engine_finished_utc'] is not None
                    and controls.timestamp(receipt['engine_finished_utc']) <= end)
            except Exception as error:
                receipt['release_within_slot'] = False
                receipt['errors'].append('Release timestamp: ' + str(error))
            # Publish the actual release before archival, Git, cache or receipt I/O.
            if not emit('OROM_FAUNA_GATE_PROCESS_RELEASE', {
                    'process_started_utc': receipt['process_started_utc'],
                    'engine_finished_utc': receipt['engine_finished_utc'],
                    'release_within_slot': receipt['release_within_slot'],
                    'exit_code': receipt['exit_code'], 'cancelled_signals': list(cancelled),
                    'process_release': receipt['process_release']}):
                receipt['errors'].append('Could not print the immediate process-release receipt')
        if process is None or receipt['process_release'].get('released') is True:
            for path in owned:
                relative = path.relative_to(repo)
                if str(relative) not in cleared:
                    continue
                try:
                    if path.exists():
                        receipt['fresh'][str(relative)] = copy_verified(path, output / 'fresh' / relative, controls.sha, remove=True)
                    backup = output / 'prior' / relative
                    if str(relative) in receipt['prior']:
                        restored = copy_verified(backup, path, controls.sha)
                        receipt['restore'][str(relative)] = restored == receipt['prior'][str(relative)]
                except Exception as error:
                    receipt['errors'].append('Preservation/restoration: ' + str(error))
        else:
            receipt['errors'].append('NOT RELEASED: prior evidence stays archived; live fixed paths are not restored or removed')
        receipt.update(marker_found=False, error_or_fail_log=True, source_unchanged=False,
                       head_unchanged=False, goat_cache_unchanged=False, engine_unchanged=False,
                       fresh_report={'passed': False, 'errors': ['No verified fresh report']})
        try:
            log_path = output / 'native.log'
            log = log_path.read_text(errors='replace') if output_created and log_path.exists() else ''
            receipt.update(log_sha256=controls.sha(log_path) if output_created and log_path.exists() else None,
                           marker_found=marker in log, error_or_fail_log=bool(original.BAD_LOG.search(log)))
            report_relative = Path(outputs[0]) / 'results.json' if args.gate == 'audio' else Path(outputs[0])
            receipt['fresh_report'] = report_proof(output / 'fresh' / report_relative, args.gate, controls.digest)
            report_key = 'results.json' if args.gate == 'audio' else '.'
            archived = receipt['fresh'].get(outputs[0], {}).get(report_key, {})
            receipt['fresh_report']['archive_hash_matches'] = bool(archived) and all(
                receipt['fresh_report'].get(key) == archived[key] for key in ('sha256', 'bytes'))
            receipt['fresh_report']['passed'] = (receipt['fresh_report']['passed']
                                                 and receipt['fresh_report']['archive_hash_matches'])
        except Exception as error:
            receipt['errors'].append('Fresh evidence/log proof: ' + str(error))
        try:
            after = original.source_hashes()
            after.update({str(path.relative_to(repo)): controls.sha(path) for path in required if path.is_file()})
            head_after, dirty_after = controls.git_state()
            receipt.update(source_after=after, source_unchanged=before == after, head_after=head_after,
                           tracked_status_after=dirty_after, head_unchanged=head_after == args.source and not dirty_after)
        except Exception as error:
            receipt['errors'].append('Source/Git proof: ' + str(error))
        try:
            cache_after = cache.goat_cache_proof(repo)
            receipt.update(goat_cache_after=cache_after,
                           goat_cache_unchanged=cache_after['passed'] and cache_after['files'] == cache_before['files'])
            engine_after = controls.sha(engine)
            receipt.update(engine_sha256_after=engine_after, engine_unchanged=engine_after == original.ENGINE_SHA)
        except Exception as error:
            receipt['errors'].append('Cache/engine proof: ' + str(error))
        receipt['elapsed_native_control_seconds'] = time.monotonic() - native_start if process is not None else None
        receipt['cancelled_signals'] = list(cancelled)
        receipt['passed'] = (process is not None and receipt['exit_code'] == 0 and not receipt['timed_out']
                             and receipt['marker_found'] and not receipt['error_or_fail_log']
                             and receipt['process_release'].get('released') is True and receipt['release_within_slot']
                             and receipt['fresh_report']['passed'] and all(receipt['restore'].values())
                             and not receipt['errors'] and not cancelled
                             and receipt['source_unchanged'] and receipt['head_unchanged']
                             and receipt['goat_cache_unchanged'] and receipt['engine_unchanged'])
        receipt_path = output / 'receipt.json'
        try:
            if not output_created:
                raise ValueError('Fresh output directory was not created; no existing directory is modified')
            with receipt_path.open('x') as file:
                json.dump(receipt, file, indent=2); file.write('\n')
            # A signal during the receipt write must not leave a PASS receipt.
            if cancelled and receipt['passed']:
                receipt.update(passed=False, cancelled_signals=list(cancelled))
                correction = output / 'receipt-cancelled.json'
                with correction.open('x') as file:
                    json.dump(receipt, file, indent=2); file.write('\n')
                correction.replace(receipt_path)
        except Exception as error:
            receipt['passed'] = False
            receipt['errors'].append('Receipt write: ' + str(error))
        if not receipt['passed']:
            emit('OROM_FAUNA_GATE_FAILED_RECEIPT', receipt)
        emit('OROM_FAUNA_GATE_RESULT', {'passed': receipt['passed'], 'gate': args.gate,
             'release': receipt['process_release']['state'], 'receipt': str(receipt_path)})
        return 0 if receipt['passed'] else 1
    finally:
        for number, handler in previous_handlers.items():
            signal.signal(number, handler)


if __name__ == '__main__':
    raise SystemExit(main())
