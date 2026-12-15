#!/usr/bin/env python3
"""One source-pinned bird gate; preparation never starts an engine or imports.

Reuse the existing bounded verifier's process release and verified artifact
preservation. Original living-world/residents argv and deadlines come from the
frozen workflow. Shared-peer execution remains explicitly outside this launcher.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

sys.dont_write_bytecode = True
import fauna_quality_surface_cache as cache
import fauna_quality_surface_render as controls
import fauna_quality_surface_verify as evidence

ROOT = Path(__file__).resolve().parents[1]
INSTALLED = 'tools/fauna_quality_bird_validate.py'
ENGINE_SHA = 'f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3'
SPARROW_SHA = '7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947'
# Byte-identical embedded PNG in the pinned GLB; no image decoding is needed.
TEXTURE_SHA = 'c0c4abdc042362259369f89d2616cbae5ee3ec4c56a06529a4ed5f81f54636c5'
RESERVE_SECONDS = 35
BAD_LOG = re.compile(r'SCRIPT ERROR|Parse Error|Shader compilation failed|ERROR:|ObjectDB instances leaked|resources still in use|RID allocations of type|\bFAIL\b', re.I)
GATES = {
    'living-world': ('qa/living_world_test.gd', 'OROM_LIVING_WORLD_OK', 'build/living-world.json', 90, 'passed'),
    'residents': ('qa/residents_test.gd', 'OROM_RESIDENTS_OK', 'build/residents.json', 150, 'passed'),
    'flight': ('qa/fauna_quality_bird_flight_test.gd', 'OROM_FAUNA_QUALITY_BIRD_FLIGHT_OK', 'build/fauna-quality-bird-flight.json', 90, 'failed'),
    'contact': ('qa/fauna_quality_bird_contact_test.gd', 'FAUNA_BIRD_CONTACT_COMPLETE true', 'build/fauna-quality-bird-contact.json', 90, 'passed'),
    'senses': ('qa/fauna_quality_bird_senses_test.gd', 'OROM_FAUNA_QUALITY_BIRD_SENSES_OK', 'build/fauna-quality-bird-senses.json', 90, 'passed'),
    'feeding': ('qa/fauna_quality_bird_feeding_test.gd', 'OROM_FAUNA_QUALITY_BIRD_FEEDING_OK', 'build/fauna-quality-bird-feeding.json', 90, 'passed'),
    'shared-objects': ('qa/shared_objects_peer.gd', 'OROM_SHARED_OBJECTS_OK', 'build/shared-objects/results.json', 120, 'passed'),
}
CONTROLS = (INSTALLED, 'tools/fauna_quality_surface_cache.py', 'tools/fauna_quality_surface_render.py',
            'tools/fauna_quality_surface_verify.py', 'tools/local_render.py', 'tools/test_shared_objects.py')


def git(*arguments):
    return subprocess.check_output(['git', *arguments], cwd=ROOT, timeout=15)


def source_state(fixture):
    head = git('rev-parse', 'HEAD').decode().strip()
    entries = {}
    for row in git('ls-tree', '-r', '-z', 'HEAD').split(b'\0'):
        if row:
            meta, name = row.split(b'\t', 1)
            entries[name.decode()] = meta.split()[2].decode()
    required = set(CONTROLS) | {fixture, 'qa/fauna_quality_json.gd', 'project.godot', 'assets/wildlife/source_manifest.json'}
    required.update(name for name in entries if name.startswith(('game/', 'shaders/', 'scenes/')) and name.endswith(('.gd', '.gdshader', '.tscn', '.tres')))
    required.update('game/fauna_quality_bird_' + name + '.gd' for name in ('flight', 'contact', 'senses'))
    hashes, errors = {}, []
    for name in sorted(required):
        path = ROOT / name
        if not path.is_file() or path.is_symlink():
            errors.append('Missing/nonregular source: ' + name); continue
        raw = path.read_bytes()
        hashes[name] = hashlib.sha256(raw).hexdigest()
        blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        if entries.get(name) != blob:
            errors.append('Source bytes are not committed at HEAD: ' + name)
    workflow = git('show', 'HEAD:.github/workflows/android.yml')
    hashes['.github/workflows/android.yml@HEAD'] = hashlib.sha256(workflow).hexdigest()
    return {'head': head, 'tree': git('rev-parse', 'HEAD^{tree}').decode().strip(),
            'tracked_status': git('status', '--porcelain=v1', '--untracked-files=no').decode(),
            'hashes': hashes, 'errors': errors}, workflow.decode()


def private_bytes(path, maximum=16 * 1024 * 1024):
    if not path.is_relative_to(ROOT) or any(p.is_symlink() for p in (path, *path.parents) if p.is_relative_to(ROOT)):
        raise ValueError('Expected private nonsymlink cache path: ' + str(path))
    stat = path.stat()
    if not path.is_file() or stat.st_nlink != 1 or not 0 < stat.st_size <= maximum:
        raise ValueError('Expected a bounded private regular file, with no shared hard link: ' + str(path))
    return path.read_bytes()


def sparrow_cache():
    proof = {'passed': False, 'files': {}, 'errors': [],
             'scope': 'Private pinned GLB and its exact embedded PNG; both remaps, imported destinations and source/destination MD5. Current-content proof only, not an import-job receipt or full-world dependency certification.'}
    def read(path):
        raw = private_bytes(path)
        digest = hashlib.sha256(raw).hexdigest()
        if controls.sha(path) != digest:
            raise ValueError('Import evidence changed during read: ' + str(path))
        proof['files'][str(path.relative_to(ROOT))] = {'bytes': len(raw), 'sha256': digest}
        return raw
    try:
        for source, expected, importer, kind in (
            ('assets/wildlife/sparrow.glb', SPARROW_SHA, 'scene', 'PackedScene'),
            ('assets/wildlife/sparrow_sparrow.png', TEXTURE_SHA, 'texture', 'CompressedTexture2D')):
            raw = read(ROOT / source)
            if hashlib.sha256(raw).hexdigest() != expected:
                raise ValueError('Pinned sparrow input changed: ' + source)
            text = read(ROOT / (source + '.import')).decode()
            remap = cache.section(text, 'remap'); deps = cache.section(text, 'deps')
            if cache.value(remap, 'importer') != importer or cache.value(remap, 'type') != kind or cache.value(deps, 'source_file') != 'res://' + source:
                raise ValueError('Unexpected sparrow importer/type/source: ' + source)
            destinations = cache.value(deps, 'dest_files')
            if importer == 'scene':
                location = cache.value(remap, 'path')
                if not re.fullmatch(r'res://\.godot/imported/sparrow\.glb-[0-9a-f]{32}\.scn', location) or destinations != [location]:
                    raise ValueError('Unexpected sparrow scene destination')
                params = cache.section(text, 'params')
                for key, value in {'nodes/root_scale': 1.0, 'nodes/apply_root_scale': True, 'skins/use_named_skins': True,
                                   'nodes/import_as_skeleton_bones': False, 'import_script/path': '', 'gltf/embedded_image_handling': 1}.items():
                    if cache.value(params, key) != value: raise ValueError('Unexpected sparrow import parameter: ' + key)
                metadata = (ROOT / location.removeprefix('res://')).with_suffix('.md5')
            else:
                if not isinstance(destinations, list) or not 1 <= len(destinations) <= 2 or len(set(destinations)) != len(destinations):
                    raise ValueError('Unexpected sparrow texture destination count')
                bases = set()
                for location in destinations:
                    found = re.fullmatch(r'res://\.godot/imported/(sparrow_sparrow\.png-[0-9a-f]{32})\.(s3tc|etc2)\.ctex', location)
                    if not found or cache.value(remap, 'path.' + found[2]) != location:
                        raise ValueError('Unexpected sparrow texture remap')
                    bases.add(found[1])
                if len(bases) != 1: raise ValueError('Texture destinations do not share one import identity')
                metadata = ROOT / '.godot/imported' / (next(iter(bases)) + '.md5')
            combined = hashlib.md5()
            for location in destinations: combined.update(read(ROOT / location.removeprefix('res://')))
            metadata_text = read(metadata).decode()
            if cache.value(metadata_text, 'source_md5') != hashlib.md5(raw).hexdigest() or cache.value(metadata_text, 'dest_md5') != combined.hexdigest():
                raise ValueError('Stale sparrow source or destination MD5: ' + source)
        proof['passed'] = True
    except (OSError, ValueError, TypeError, UnicodeError) as error:
        proof['errors'].append(str(error))
    return proof


def gate_definition(name, engine, workflow):
    fixture, marker, output, seconds, aggregate = GATES[name]
    command = [str(engine), '--headless', '--path', '.', '--script', 'res://' + fixture]
    lines = [line.strip() for line in workflow.splitlines()]
    if name in ('living-world', 'residents'):
        expected = ['run_gate() {', 'local script=$1 marker=$2 log=$3 limit=${4:-90}',
                    'timeout "$limit" godot --headless --path . --script "$script" 2>&1 | tee "$log"',
                    'grep -F "$marker" "$log"', "if grep -Ei 'SCRIPT ERROR|Parse Error|Shader compilation failed|ERROR:' \"$log\"; then exit 1; fi", '}']
        index = lines.index('run_gate() {')
        if lines[index:index + len(expected)] != expected: raise ValueError('Original run_gate body changed; review it instead of guessing')
        invocation = 'run_gate res://' + fixture + ' ' + marker + ' ' + output.replace('.json', '.log')
        if name == 'residents': invocation += ' 150'
        if lines.count(invocation) != 1: raise ValueError('Original gate invocation changed')
    elif name == 'shared-objects':
        if 'timeout 120 python tools/test_shared_objects.py --godot godot 2>&1 | tee build/shared-objects.log' not in lines:
            raise ValueError('Original shared wrapper command changed')
        wrapper = (ROOT / 'tools/test_shared_objects.py').read_text()
        if 'deadline = time.monotonic() + 110' not in wrapper or 'time.sleep(0.8)' not in wrapper:
            raise ValueError('Original shared wrapper deadline/stagger changed')
        command = [sys.executable, 'tools/test_shared_objects.py', '--godot', str(engine)]
    return fixture, command, seconds, marker, output, aggregate


def window_errors(args, seconds):
    if not args.coordination_slot or not args.not_before or not args.end_by:
        return ['A fresh explicit coordination slot, --not-before and --end-by are required for execution']
    if any(c in args.coordination_slot for c in '\r\n'): return ['Coordination identifier must be one line']
    now = datetime.now(timezone.utc)
    if now < args.not_before: return ['Coordination window has not opened; no automatic wait']
    if (args.end_by - args.not_before).total_seconds() < seconds or (args.end_by - now).total_seconds() < seconds:
        return ['Full original child deadline plus 35 seconds must still fit; the deadline is never shortened']
    return []


def report_proof(path, aggregate, gate):
    raw = private_bytes(path) if path.is_relative_to(ROOT) else path.read_bytes()
    data = json.loads(raw)
    rows = data.get('checks', [])
    rows_ok = isinstance(rows, list) and bool(rows) and all(isinstance(row, dict) and row.get('passed') is True for row in rows)
    value = data.get(aggregate)
    aggregate_ok = value is True if aggregate == 'passed' else type(value) is int and value == 0
    complete = data.get('complete') is True if gate in ('senses', 'feeding') else True
    return {'passed': rows_ok and aggregate_ok and complete, 'check_count': len(rows) if isinstance(rows, list) else 0,
            'aggregate_field': aggregate, 'aggregate_value': value, 'complete_requirement_met': complete,
            'bytes': len(raw), 'sha256': hashlib.sha256(raw).hexdigest()}


@controls.cancellable
def main(cancelled):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--gate', required=True, choices=GATES)
    parser.add_argument('--godot', required=True, type=Path)
    parser.add_argument('--source', required=True)
    parser.add_argument('--output-dir', required=True, type=Path)
    parser.add_argument('--coordination-slot')
    parser.add_argument('--not-before', type=controls.timestamp)
    parser.add_argument('--end-by', type=controls.timestamp)
    parser.add_argument('--prepare-only', action='store_true')
    args = parser.parse_args()
    if not re.fullmatch(r'[0-9a-f]{40}', args.source): parser.error('--source must be the full frozen Git commit')
    output = args.output_dir
    if not output.is_absolute() or output.exists() or output.is_symlink() or not re.fullmatch(r'[A-Za-z0-9_-]{1,64}', output.name):
        parser.error('Choose a fresh absolute external evidence directory with an ASCII run name')
    output = output.resolve()
    if output.is_relative_to(ROOT): parser.error('Evidence directory must be outside the checkout')
    engine = args.godot.resolve()
    before, workflow = source_state(GATES[args.gate][0])
    fixture, command, bound, marker, report, aggregate = gate_definition(args.gate, engine, workflow)
    if args.gate in ('senses', 'feeding'):
        command += ['--', '--fauna-quality-run=' + output.name]
        report = 'build/fauna-quality-bird-' + args.gate + '-' + output.name + '.json'
    imported = sparrow_cache()
    try: engine_sha = controls.sha(engine)
    except OSError: engine_sha = None
    blockers = list(before['errors'])
    if before['head'] != args.source: blockers.append('Current HEAD differs from the explicit frozen source')
    if before['tracked_status']: blockers.append('Tracked source is dirty')
    if engine_sha != ENGINE_SHA or not os.access(engine, os.X_OK): blockers.append('Exact executable Godot4.6.3 bytes are unavailable')
    if not imported['passed']: blockers.append('Private sparrow source/texture/import provenance is incomplete or stale')
    blockers.extend(window_errors(args, bound + RESERVE_SECONDS))
    if args.gate == 'shared-objects': blockers.append('Shared two-peer execution is unsupported here; lead must coordinate the original wrapper with its120s outer/110s inner bound and0.8s stagger')
    owned = [ROOT / report, ROOT / (report + '.part')]
    for path in owned:
        evidence.inventory(path, controls.sha)
        if args.gate in ('senses', 'feeding') and path.exists(): blockers.append('Tagged bird run already has evidence; select a new output directory name: ' + str(path))
    plan = {'gate': args.gate, 'native_argv': command, 'cwd': str(ROOT), 'native_timeout_seconds': bound,
            'cleanup_timeout_seconds': 5, 'required_slot_seconds': bound + RESERVE_SECONDS, 'success_marker': marker,
            'report': report, 'aggregate_field': aggregate, 'source_before': before, 'requested_source': args.source,
            'qa_run_tag': output.name if args.gate in ('senses', 'feeding') else None,
            'engine_sha256': engine_sha, 'expected_engine_sha256': ENGINE_SHA, 'sparrow_cache_before': imported,
            'coordination_slot': args.coordination_slot, 'not_before': args.not_before.isoformat() if args.not_before else None,
            'end_by': args.end_by.isoformat() if args.end_by else None, 'output_dir': str(output),
            'native_environment_overrides': {'XDG_DATA_HOME': str(output / 'userdata')},
            'prepare_only': args.prepare_only, 'engine_launched': False, 'ready_for_native_launch': not blockers, 'launch_blockers': blockers,
            'scope': 'One native fixture, original argv/deadline preserved. No import/bake/editor/render/media, retries, full CI or shared-peer substitute. Sparrow cache proof is not complete production-world dependency certification.'}
    if args.prepare_only:
        print(json.dumps(plan, indent=2)); return 0
    if blockers:
        controls.emit('FAUNA_BIRD_VALIDATE_REFUSED', plan); return 2
    receipt = {'passed': False, 'plan': plan, 'errors': [], 'prior': {}, 'fresh': {}, 'restored': {}, 'engine_launched': False,
               'exit_code': None, 'timed_out': False, 'process_release': {'released': False, 'state': 'NOT STARTED'},
               'sampled_native_vm_hwm_kib': 0}
    process = None; started = 0.0; cleared = []
    try:
        output.mkdir(parents=True, exist_ok=False)
        (output / 'launch.json').write_text(json.dumps(plan, indent=2) + '\n')
    except OSError as error:
        controls.emit('FAUNA_BIRD_VALIDATE_REFUSED', {'engine_launched': False, 'error': str(error)}); return 2
    try:
        for path in owned:
            if cancelled: raise ValueError('Cancelled before native launch')
            if args.gate in ('senses', 'feeding') and path.exists(): raise ValueError('Tagged bird report appeared before launch; it is never precleared')
            name = str(path.relative_to(ROOT))
            if path.exists(): receipt['prior'][name] = evidence.copy_verified(path, output / 'prior' / name, controls.sha, remove=True)
            cleared.append(path)
        now_source, _ = source_state(fixture)
        if now_source != before or sparrow_cache() != imported or controls.sha(engine) != ENGINE_SHA:
            raise ValueError('Frozen source, engine or sparrow import changed before launch')
        if cancelled or window_errors(args, bound + RESERVE_SECONDS): raise ValueError('No complete authorized launch window remains')
        with (output / 'native.log').open('x') as log:
            environment = os.environ.copy(); environment.update(plan['native_environment_overrides'])
            process = subprocess.Popen(command, cwd=ROOT, env=environment, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
            started = time.monotonic()
            receipt.update(engine_launched=True, native_pid=process.pid, process_started_utc=evidence.utc())
            while process.poll() is None and not cancelled and time.monotonic() - started < bound:
                try:
                    status = Path('/proc') / str(process.pid) / 'status'
                    peak = re.search(r'^VmHWM:\s+(\d+) kB$', status.read_text(), re.M)
                    if peak: receipt['sampled_native_vm_hwm_kib'] = max(receipt['sampled_native_vm_hwm_kib'], int(peak[1]))
                except (OSError, ValueError): pass
                time.sleep(min(0.1, max(0.0, bound - (time.monotonic() - started))))
            receipt['timed_out'] = process.poll() is None and not cancelled
    except (Exception, KeyboardInterrupt) as error:
        receipt['errors'].append(type(error).__name__ + ': ' + str(error))
    finally:
        if process is not None:
            try:
                receipt['process_release'] = evidence.release(process, started, bound, controls.group_members)
            except (Exception, KeyboardInterrupt) as error:
                receipt['process_release'] = {'released': False, 'state': 'NOT RELEASED', 'group': process.pid, 'error': str(error)}
            receipt['exit_code'] = process.poll()
        receipt['cancelled_signals'] = list(cancelled)
        if not controls.emit('OROM_FAUNA_BIRD_PROCESS_RELEASE', {key: receipt[key] for key in ('engine_launched', 'exit_code', 'timed_out', 'process_release', 'cancelled_signals')}):
            receipt['errors'].append('Could not print the immediate process-release receipt')
    try:
        if process is not None and not receipt['process_release']['released']:
            raise ValueError('Process group NOT RELEASED; fixed outputs are left alone and prior evidence stays archived')
        for path in cleared:
            name = str(path.relative_to(ROOT))
            if path.exists(): receipt['fresh'][name] = evidence.copy_verified(path, output / 'fresh' / name, controls.sha, remove=True)
            if name in receipt['prior']:
                receipt['restored'][name] = evidence.copy_verified(output / 'prior' / name, path, controls.sha) == receipt['prior'][name]
        receipt['fresh_report'] = report_proof(output / 'fresh' / report, aggregate, args.gate)
        log = (output / 'native.log').read_text(errors='replace')
        receipt.update(marker_found=marker in log, bad_log=bool(BAD_LOG.search(log)), log_sha256=controls.sha(output / 'native.log'))
        after, _ = source_state(fixture)
        receipt.update(source_after=after, source_unchanged=after == before, sparrow_cache_after=sparrow_cache(), engine_sha256_after=controls.sha(engine))
        released = receipt['process_release'].get('released_utc')
        receipt['release_within_slot'] = bool(released) and controls.timestamp(released) <= args.end_by
        receipt['passed'] = (receipt['engine_launched'] and receipt['exit_code'] == 0 and not receipt['timed_out'] and not cancelled
            and receipt['process_release']['released'] and receipt['release_within_slot'] and receipt['fresh_report']['passed']
            and receipt['marker_found'] and not receipt['bad_log'] and receipt['source_unchanged']
            and receipt['sparrow_cache_after'] == imported and receipt['engine_sha256_after'] == ENGINE_SHA
            and all(receipt['restored'].values()) and not receipt['errors'])
    except (Exception, KeyboardInterrupt) as error:
        receipt['errors'].append(type(error).__name__ + ': ' + str(error)); receipt['passed'] = False
    receipt['cancelled_signals'] = list(cancelled)
    if cancelled: receipt['passed'] = False
    try:
        (output / 'receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
        if cancelled and receipt['passed']:
            receipt.update(passed=False, cancelled_signals=list(cancelled))
            correction = output / 'receipt-cancelled.json'
            correction.write_text(json.dumps(receipt, indent=2) + '\n'); correction.replace(output / 'receipt.json')
    except OSError as error:
        receipt['passed'] = False; receipt['errors'].append('Receipt write: ' + str(error))
        controls.emit('OROM_FAUNA_BIRD_FAILED_RECEIPT', receipt)
    controls.emit('OROM_FAUNA_BIRD_VALIDATE_RESULT', {'passed': receipt['passed'], 'gate': args.gate, 'receipt': str(output / 'receipt.json')})
    return 0 if receipt['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
