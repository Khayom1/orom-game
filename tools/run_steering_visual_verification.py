#!/usr/bin/env python3
"""One-shot public-runner verification of the provenance-corrected630b steering candidate.

Only explicit stages run an engine. All original input routes, assertions and
wall limits remain in the immutable native observers. The verification commit
adds support files only; visual/artistic acceptance remains a separate review.
"""
from __future__ import annotations

import argparse
import contextlib
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import resource
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/steering-visual-verification'
CANDIDATE = '630b799db7b5f894a378be0904af00b847ecbcd5'
CANDIDATE_TREE = 'dd907a8f6200423f1621efd21f8974e2c09bd425'
CANDIDATE_FILES = 656
ENGINE_SHA = 'f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3'
DISPLAY_SHA = 'cff1377990e80717194ad4f70e25be5b8f2ec735571a7abe1b88bcd0d8b81f13'
CONFIG_SHA = '05b559705f4fc9004157e7cf94a5c505dca823b2b63f67968f7828afe84602ef'
ADDITIONS = frozenset({'.github/workflows/steering-visual-verification.yml',
    'tools/run_steering_visual_verification.py', 'tools/recovery_owned_display.py',
    'tools/restore_verified_raw_assets.py', 'tests/test_steering_visual_verification.py',
    'tests/test_verified_raw_assets.py', 'docs/STEERING_VISUAL_ACTIONS_17.md'})
OVERRIDE_BYTES = b'[editor]\nimport/use_multiple_threads=false\n'
OVERRIDE_SHA = 'b8faf8c176a1a56ff7f42a6e34f84e1c20bcc630cdb4142a9794ad549c3383a1'
ERRORS = re.compile(r'(?im)(?:^\s*(?:(?:SCRIPT|SHADER) )?ERROR:|SCRIPT ERROR|Parse Error|'
                    r'Shader compilation failed|Failed to load|ObjectDB instances leaked|'
                    r'resources still in use|RID allocations.*leaked|PagedAllocator.*still in use|'
                    r'Segmentation fault|SIGABRT|SIGSEGV)')
SIX_LABELS = ['day-idle', 'day-driving', 'day-steering-turned', 'night-lamps-off', 'night-lamps-on', 'pickup-day']
ORIGINAL_LABELS = ['ordinary-third-person', 'door-neutral', 'door-left', 'door-right',
                   'passenger-neutral', 'passenger-left', 'passenger-right']
CLOSE_LABELS = [side + '-' + turn for side in ('close-door', 'close-passenger') for turn in ('neutral', 'left', 'right')]
STAGES = ['source', 'assets', 'initial-import', 'configure-imports', 'configured-reimport',
          'textures', 'bake', 'prepared', 'skin', 'steering', 'six', 'thirteen', 'movie-audit', 'summary']
GATES = {
    'skin': ('qa/steering_grip_quality_test.gd', 'steering-grip-quality.json', 'OROM_STEERING_GRIP_QUALITY_OK', 120),
    'steering': ('qa/steering_quality_contacts.gd', 'steering-quality-contacts.json', 'OROM_STEERING_QUALITY_CONTACTS_OK', 90),
    'six': ('qa/cabin_quality_capture.gd', 'cabin-quality-render.json', 'OROM_CABIN_RENDER_OK', 23),
    'thirteen': ('qa/steering_grip_quality_capture.gd', 'cabin-quality-pose.json', 'OROM_CABIN_POSE_CAPTURE_OK', 48),
}
SIX_EXTRA = ['game/main.gd', 'game/product_world.gd', 'game/character_visual.gd',
             'game/atmosphere.gd', 'qa/cabin_quality_capture.gd']

spec = importlib.util.spec_from_file_location('steering_original_raw_assets', ROOT / 'tools/restore_verified_raw_assets.py')
RAW = importlib.util.module_from_spec(spec)
spec.loader.exec_module(RAW)
require, sha, write = RAW.require, RAW.sha, RAW.write_json


class StageInterrupted(InterruptedError):
    """An actual outer interruption; partial validation is never acceptance."""


def phase_write(path, value):
    """Retain an incomplete receipt even if a signal interrupts another write."""
    data = json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + '\n'
    descriptor, temporary = tempfile.mkstemp(prefix='.phase-', suffix='.tmp', dir=path.parent)
    try:
        with os.fdopen(descriptor, 'w', encoding='utf-8') as stream:
            stream.write(data)
            stream.flush()
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)


def now():
    return datetime.now(timezone.utc).isoformat()


def read(path):
    return json.loads(Path(path).read_text(), parse_constant=lambda x: (_ for _ in ()).throw(ValueError('Nonfinite JSON: ' + x)))


def action_identity(commit, env=os.environ):
    require(env.get('GITHUB_ACTIONS') == 'true' and env.get('GITHUB_REPOSITORY') == 'Khayom1/orom-game'
            and env.get('GITHUB_REF') == 'refs/heads/verification/orom-steering-visual-run'
            and env.get('GITHUB_SHA') == commit and env.get('GITHUB_RUN_ATTEMPT') == '1',
            'Only the reviewed public run ref, exact workflow SHA and first attempt are admitted')
    run_id = env.get('GITHUB_RUN_ID', '')
    require(run_id.isdigit() and int(run_id) > 0, 'Actual workflow run ID required')
    event = read(env['GITHUB_EVENT_PATH'])
    require(event.get('repository', {}).get('private') is False, 'The repository is not public')
    return {'verification_commit': commit, 'candidate_commit': CANDIDATE, 'candidate_tree': CANDIDATE_TREE,
            'workflow_run_id': int(run_id), 'run_attempt': 1, 'repository': env['GITHUB_REPOSITORY'],
            'ref': env['GITHUB_REF'], 'runner_os': env.get('RUNNER_OS'), 'runner_arch': env.get('RUNNER_ARCH')}


def checked_source_delta(rows):
    require(set(rows) == ADDITIONS and all(value == 'A' for value in rows.values()),
            'Verification delta must contain exactly seven support additions and no candidate changes')


def sources(commit, root=ROOT):
    def git(*args):
        return subprocess.check_output(['git', *args], cwd=root, stderr=subprocess.PIPE)
    require(git('rev-parse', CANDIDATE + '^{tree}').decode().strip() == CANDIDATE_TREE,
            'Pinned candidate tree differs')
    base = list(filter(None, git('ls-tree', '-rz', '--name-only', CANDIDATE).split(b'\0')))
    require(len(base) == CANDIDATE_FILES, 'Candidate656 tracked files differ')
    require(subprocess.run(['git', 'merge-base', '--is-ancestor', CANDIDATE, commit], cwd=root).returncode == 0,
            'Verification commit is not a descendant of the selected candidate')
    rows = git('diff', '--name-status', '--no-renames', CANDIDATE, commit).decode().splitlines()
    require(all(len(row.split('\t')) == 2 for row in rows), 'Unexpected source delta encoding')
    checked_source_delta({row.split('\t')[1]: row.split('\t')[0] for row in rows})
    result = RAW.source_inventory(root, commit)
    require(len(result) == CANDIDATE_FILES + len(ADDITIONS), 'Verification inventory is incomplete')
    require(result['tools/recovery_owned_display.py']['sha256'] == DISPLAY_SHA, 'Reviewed owned display helper differs')
    require(result['tools/local_render.py']['sha256'] == CONFIG_SHA, 'Original dummy-display CONFIG source differs')
    return result


def inventory(paths, root=ROOT):
    result = {}
    for path in sorted(paths):
        if path.is_dir():
            require(not path.is_symlink(), 'Symlinked input directory')
            continue
        RAW.private_path(path, root)
        require(path.is_file(), 'Nonregular prepared input')
        result[str(path.relative_to(root))] = {'bytes': path.stat().st_size, 'sha256': sha(path)}
    return result


def backend_inputs(env=os.environ):
    name = env.get('VK_ICD_FILENAMES', '')
    require(name and ':' not in name, 'One explicit Vulkan ICD is required')
    icd = Path(name)
    require(icd.is_file() and not icd.is_symlink(), 'Explicit ICD must be a real file')
    data = read(icd)
    library = Path(data['ICD']['library_path'])
    require(library.is_absolute() and library.is_file() and library.name.startswith('libvulkan_lvp.so'),
            'ICD must name the resolved installed lavapipe library')
    with library.open('rb') as stream: header = stream.read(20)
    require(header[:5] == b'\x7fELF\x02' and int.from_bytes(header[18:20], 'little') == 62,
            'Expected64-bit x86 Vulkan implementation')
    linked = subprocess.check_output(['ldd', str(library)], text=True, stderr=subprocess.STDOUT)
    require('not found' not in linked, 'A native Vulkan dependency is missing')
    paths = {library.resolve()}
    for match in re.finditer(r'(?:=>\s+)?(/[^\s()]+)', linked):
        path = Path(match.group(1)).resolve()
        if path.is_file(): paths.add(path)
    return {'icd_path': str(icd), 'icd_sha256': sha(icd), 'library_path': str(library),
            'libraries': {str(p): {'bytes': p.stat().st_size, 'sha256': sha(p)} for p in sorted(paths)},
            'ldd': linked, 'LIBGL_ALWAYS_SOFTWARE': env.get('LIBGL_ALWAYS_SOFTWARE')}


def inputs(commit, engine, with_backend=False, root=ROOT):
    require(engine.is_file() and sha(engine) == ENGINE_SHA, 'Official4.6.3 executable bytes are required')
    raw_paths = [p for p in (root / 'assets').rglob('*') if not p.name.endswith('.import')
                 and not p.is_relative_to(root / 'assets/rural/baked')]
    value = {'source': sources(commit, root), 'raw_assets': inventory(raw_paths, root),
             'asset_sidecars': inventory((root / 'assets').rglob('*.import'), root),
             'imported': inventory((root / '.godot/imported').rglob('*'), root),
             'baked': inventory((root / 'assets/rural/baked').rglob('*'), root), 'engine_sha256': sha(engine)}
    if with_backend: value['backend'] = backend_inputs()
    return value


def immutable_core(before, after):
    for key in ('source', 'raw_assets', 'engine_sha256'):
        require(before[key] == after[key], 'Source/raw/engine changed during preparation: ' + key)


def comparable_inputs(value):
    # Raw ldd output remains in each original before/after receipt. Its final
    # hexadecimal load address belongs to that ldd process, not the input file.
    # Normalize only that terminal token; retain every dependency name/path,
    # library byte/hash, ICD, environment and all other input fields verbatim.
    result = dict(value)
    if 'backend' in result:
        backend = dict(result['backend'])
        backend['ldd'] = re.sub(r'(?m)(?<=[ \t])\(0x[0-9a-fA-F]{1,16}\)(?=[ \t]*$)',
                                '(process-address)', backend['ldd'])
        result['backend'] = backend
    return result


def original_raw_proof(commit, source):
    folder = OUT / 'raw-assets'
    proof = read(folder / 'receipt.json')
    require(proof.get('passed') is True and proof.get('source_unchanged') is True
            and proof.get('checkout_commit') == commit and proof.get('original_source_commit') == RAW.SOURCE
            and proof.get('artifact_id') == RAW.ARTIFACT_ID and proof.get('zip_sha256') == RAW.ZIP_SHA256
            and proof.get('counts') == RAW.COUNTS and proof.get('members_sha256') == RAW.MEMBERS_SHA256
            and proof.get('helper_sha256') == sha(ROOT / 'tools/restore_verified_raw_assets.py')
            and proof.get('helper_unchanged') is True,
            'Raw inputs were not restored from the selected original artifact')
    members = read(folder / 'original-members.json')
    require(RAW.canonical_hash(members) == RAW.MEMBERS_SHA256, 'Original448 member inventory was changed')
    expected = {'assets/' + name: row for name, row in members.items()
                if not name.endswith('.import') and 'assets/' + name not in source}
    rows = read(folder / 'raw-inputs.json')
    require(len(rows) == 94 and rows == expected, 'Original94 raw input subset missing or changed')
    require(read(folder / 'source-before.json') == source and read(folder / 'source-after.json') == source,
            'Restoration source inventories differ from this exact checkout')
    artifact_before = read(OUT / 'provider-artifact-before.json')
    artifact_after = read(OUT / 'provider-artifact-after.json')
    run = read(OUT / 'provider-run.json')
    RAW.validate_provider(artifact_before, run); RAW.validate_provider(artifact_after, run)
    require(artifact_before == artifact_after, 'Original provider identity changed')
    for name, row in rows.items():
        path = RAW.private_path(ROOT / name, ROOT)
        require(path.is_file() and path.stat().st_size == row['bytes'] and sha(path) == row['sha256'],
                'Restored original raw input changed: ' + name)
    return {'receipt_sha256': sha(folder / 'receipt.json'), 'raw_inputs_sha256': sha(folder / 'raw-inputs.json'),
            'original_artifact_id': RAW.ARTIFACT_ID, 'raw_count': len(rows)}


def declared(script, constant='SOURCES', root=ROOT):
    match = re.search(r'(?m)^const ' + re.escape(constant) + r'\s*:?=\s*(\[[\s\S]*?\])', (root / script).read_text())
    require(match is not None, 'Declared native source inventory absent: ' + script)
    values = json.loads(match[1])
    require(isinstance(values, list) and values and len(set(values)) == len(values)
            and all(isinstance(v, str) and not v.startswith('/') and '..' not in PurePosixPath(v).parts for v in values),
            'Malformed native source inventory')
    return values


def expected_native_sources(stage, source, root=ROOT):
    if stage == 'skin':
        paths = declared(GATES[stage][0], root=root)
    else:
        paths = declared('qa/cabin_quality_test.gd', root=root)
        paths += SIX_EXTRA if stage == 'six' else declared('qa/cabin_quality_pose_capture.gd', 'EXTRA_SOURCES', root)
        if stage == 'thirteen': paths += declared(GATES[stage][0], root=root)
    require(set(paths) <= set(source), 'Native proof references an unbound input')
    return {p: source[p]['sha256'] for p in set(paths)}


def check_rows(report, expected, extra=False):
    rows = report.get('checks')
    require(report.get('passed') is True and isinstance(rows, list)
            and (len(rows) >= expected if extra else len(rows) == expected)
            and all(isinstance(r, dict) and r.get('passed') is True for r in rows),
            'Original native checks are missing, failed or relabelled')


def image_path(name, root=ROOT):
    require(isinstance(name, str) and name == Path(name).name and '\\' not in name
            and name.endswith('.png'), 'Unsafe native image filename')
    path = RAW.private_path(root / 'build' / name, root)
    require(path.is_file(), 'Original PNG is absent')
    return path


def check_images(rows, labels, label_key, root=ROOT):
    from PIL import Image
    require(isinstance(rows, list) and [r.get(label_key) for r in rows] == labels,
            'Original image labels/order/count differ')
    require(len({r.get('file') for r in rows}) == len(rows), 'Duplicate native image')
    result = []
    for row in rows:
        path = image_path(row.get('file'), root)
        require(sha(path) == row.get('sha256'), 'Original image hash differs')
        with Image.open(path) as image:
            require(image.size == (1280, 720) and image.format == 'PNG', 'Original image dimensions/format differ')
            image.verify()
        result.append({'file': str(path.relative_to(root)), 'bytes': path.stat().st_size,
                       'sha256': sha(path), 'label': row[label_key]})
    return result


def verify_report(stage, report, before, root=ROOT):
    check_rows(report, GATES[stage][3], extra=stage == 'thirteen')
    if stage == 'steering':
        return {'checks': 90, 'source_binding': 'Complete external Git/raw/import before-after proof; retained report has no source map.'}
    require(report.get('engine') == '4.6.3-stable (official)', 'Native engine version differs')
    # The native skin oracle also hashes four original ignored character GLBs.
    # Bind those to the restored archive, not only to tracked source entries.
    expected = expected_native_sources(stage, {**before['raw_assets'], **before['source']}, root)
    if stage == 'skin':
        require(report.get('source_unchanged') is True and report.get('source_hashes') == expected,
                'Native skin/oracle source map differs')
        return {'checks': 120, 'source_files': len(expected)}
    require(report.get('renderer') == 'mobile' and report.get('source_stable') is True,
            'Actual Mobile/source stability required')
    if stage == 'six':
        require(report.get('sources') == expected, 'Original-six source map differs')
        images = check_images(report.get('views'), SIX_LABELS, 'view', root)
    else:
        require(report.get('source_before') == expected and report.get('source_after') == expected
                and report.get('vehicle_surface_visibility_unchanged') is True,
                'Additive source/visible geometry proof differs')
        images = check_images(report.get('stills'), ORIGINAL_LABELS + CLOSE_LABELS, 'label', root)
        original = read(root / 'build/steering-grip-close-original-seven.json')
        close = read(root / 'build/steering-grip-close.json')
        for phase in (original, close):
            require(phase.get('passed_so_far') is True and phase.get('source_stable') is True
                    and phase.get('source_before') == expected and phase.get('source_after') == expected
                    and all(r.get('passed') is True for r in phase.get('checks', [])), 'An additive phase failed')
        require(original.get('phase') == 'original-seven-before-added-closeups'
                and [r.get('label') for r in original.get('stills', [])] == ORIGINAL_LABELS,
                'Original seven did not finish before added closeups')
        require(close.get('original_seven_complete') is True and close.get('phase') == 'before-original-teardown'
                and [r.get('label') for r in close.get('stills', [])] == CLOSE_LABELS
                and close.get('rim_geometry', {}).get('asset_sha256') == expected['assets/vehicles/sarband_4x4.glb'],
                'Actual close view/rim evidence is incomplete')
    return {'checks': len(report['checks']), 'images': images, 'source_files': len(expected),
            'visual_acceptance': None, 'visual_review': 'Pending direct review of original images.'}


def check_display(receipt, argv):
    require(receipt.get('passed') is True and receipt.get('command') == argv
            and receipt.get('child_exit_code') == 0 and receipt.get('wrapper_exit_code') == 0,
            'Owned native/display invocation failed or differs')
    require(receipt.get('timeout_seconds') == 285 and receipt.get('startup_timeout_seconds') == 15
            and receipt.get('wrapper_sha256') == DISPLAY_SHA and receipt.get('config_source_sha256') == CONFIG_SHA
            and receipt.get('authority_removed') is True
            and all(receipt.get(k, {}).get('reaped') is True for k in ('child_cleanup', 'server_cleanup')),
            'Original display bounds/identity/cleanup differ')


def gate_argv(stage, engine, root=ROOT, movie=None):
    if stage in ('skin', 'steering'):
        return [str(engine), '--headless', '--verbose', '--audio-driver', 'Dummy', '--fixed-fps', '60',
                '--path', str(root), '--script', 'res://' + GATES[stage][0]]
    args = [str(engine), '--verbose', '--audio-driver', 'Dummy', '--rendering-method', 'mobile',
            '--rendering-driver', 'vulkan', '--resolution', '1280x720', '--path', str(root),
            '--script', 'res://' + GATES[stage][0]]
    if stage == 'thirteen':
        require(movie is not None, 'Explicit fresh MovieMaker destination required')
        args += ['--fixed-fps', '20', '--write-movie', str(movie)]
    return args


def memory_sample(pid):
    result = {'utc': now()}
    try:
        status = Path('/proc/%d/status' % pid).read_text()
        for key in ('VmRSS', 'VmHWM', 'Threads'):
            match = re.search(r'^' + key + r':\s*(\d+)', status, re.M)
            if match: result[key] = int(match[1])
        result['process_stat'] = Path('/proc/%d/stat' % pid).read_text().strip()
    except FileNotFoundError: result['process_exited_before_sample'] = True
    for line in Path('/proc/meminfo').read_text().splitlines():
        key = line.split(':')[0]
        if key in ('MemTotal', 'MemAvailable', 'Shmem'): result[key + '_KiB'] = int(line.split()[1])
    return result


def process_identity(pid):
    try:
        fields = Path('/proc/%d/stat' % pid).read_text().rsplit(')', 1)[1].split()
        return {'pid': pid, 'state': fields[0], 'ppid': int(fields[1]), 'pgid': int(fields[2]),
                'session': int(fields[3]), 'start_ticks': int(fields[19])}
    except FileNotFoundError:
        return None


def discover_owned_descendants(pid, owned):
    """Read only a proven owned parent's children; never accept unrelated PIDs."""
    queue = [pid]; seen = set()
    while queue:
        current = queue.pop()
        if current in seen: continue
        seen.add(current)
        require(len(seen) <= 64, 'Owned descendant inventory exceeded its bounded limit')
        identity = process_identity(current)
        if identity is None: continue
        previous = owned.get(current)
        require(previous is None or previous['start_ticks'] == identity['start_ticks'], 'Owned PID identity changed')
        owned[current] = identity
        try: children = Path('/proc/%d/task/%d/children' % (current, current)).read_text().split()
        except FileNotFoundError:
            if process_identity(current) is None: continue
            # Some constrained executors omit proc/task/children. The fallback
            # returns only immediate children of this exact owned PID, with
            # every result independently rechecked against PPid/start time.
            try:
                children = subprocess.check_output(['ps', '-o', 'pid=', '--ppid', str(current)],
                                                   text=True, stderr=subprocess.PIPE, timeout=.2).split()
            except subprocess.CalledProcessError as error:
                if error.returncode == 1 and not error.output.strip(): children = []
                else: raise
        for child in children:
            child_id = int(child); child_identity = process_identity(child_id)
            if child_identity is not None and child_identity['ppid'] == current:
                queue.append(child_id)


def same_owned(identity):
    current = process_identity(identity['pid'])
    return current if current is not None and current['start_ticks'] == identity['start_ticks'] else None


def register_child(children, argv, stream, env, callback):
    # Reuse the tested deferred-Python-signal pattern from the host-focus
    # controller. Blocking the OS mask would incorrectly propagate to exec.
    pending = []
    def deferred(signum, _frame): pending.append(signum)
    old = {sig: signal.signal(sig, deferred) for sig in (signal.SIGTERM, signal.SIGINT)}
    try:
        child = subprocess.Popen(argv, cwd=ROOT, env=env, stdin=subprocess.DEVNULL,
                                 stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
        children.append(child)
        callback(child)
        return child
    finally:
        for sig, handler in old.items(): signal.signal(sig, handler)
        if pending: signal.raise_signal(pending[0])


def cleanup_owned(child, owned, term_seconds, kill_seconds):
    """Stop only registered ancestry/identity groups, within one shared budget.

    A live wrapper is briefly stopped before the final descendant read so it
    cannot create a new separately-sessioned engine between inventory and TERM.
    It is continued immediately after TERM to execute its normal finally path.
    """
    began = time.monotonic(); result = {'term_seconds': term_seconds, 'kill_seconds': kill_seconds,
                                      'groups': [], 'inventory_complete': True}
    if child is None:
        return {**result, 'reaped': True, 'remaining_running': [], 'elapsed_seconds': 0.0}
    if child.poll() is None:
        identity = owned.get(child.pid)
        if identity is not None and same_owned(identity) is not None:
            try: os.killpg(child.pid, signal.SIGSTOP)
            except ProcessLookupError: pass
            stop_by = min(began + .2, began + term_seconds)
            while time.monotonic() < stop_by:
                state = process_identity(child.pid)
                if state is None or state['state'] in ('T', 't', 'Z'): break
                time.sleep(.005)
            try:
                discover_owned_descendants(child.pid, owned)
            except Exception as error:
                # A failed inventory cannot skip the release of already proved
                # groups or leave the stopped wrapper frozen indefinitely.
                result.update(inventory_complete=False, inventory_failure=type(error).__name__ + ': ' + str(error))
    groups = {}
    for identity in owned.values():
        current = same_owned(identity)
        if current is not None and current['pgid'] == current['pid']:
            groups[current['pid']] = identity
    for pid, identity in groups.items():
        row = {'pid': pid, 'start_ticks': identity['start_ticks'], 'term_sent': False, 'kill_sent': False}
        result['groups'].append(row)
        try: os.killpg(pid, signal.SIGTERM); row['term_sent'] = True
        except ProcessLookupError: pass
        try: os.killpg(pid, signal.SIGCONT)
        except ProcessLookupError: pass
    def running():
        child.poll()
        return [identity['pid'] for identity in owned.values()
                if (current := same_owned(identity)) is not None and current['state'] not in ('Z', 'X')]
    while running() and time.monotonic() < began + term_seconds: time.sleep(.01)
    for row in result['groups']:
        identity = groups[row['pid']]
        if same_owned(identity) is not None:
            try: os.killpg(row['pid'], signal.SIGKILL); row['kill_sent'] = True
            except ProcessLookupError: pass
    while running() and time.monotonic() < began + term_seconds + kill_seconds: time.sleep(.01)
    child.poll()
    result.update(reaped=child.returncode is not None, remaining_running=running(), elapsed_seconds=time.monotonic() - began)
    return result


def process(argv, log, limit, env, terminate_seconds=5, kill_seconds=5):
    receipt = {'command': argv, 'started_utc': now(), 'child_limit_seconds': limit,
               'terminate_grace_seconds': terminate_seconds, 'kill_grace_seconds': kill_seconds,
               'passed': False, 'phase': 'before_launch', 'cleanup_pending': False,
               'memory_scope': 'Own child and guest-visible counters; no host-wide kill attribution.'}
    evidence = log.with_suffix('.process.json')
    require(not evidence.exists(), 'Preserve the earlier process receipt; no automatic retry')
    child = None; began = time.monotonic(); samples = []; children = []; owned = {}
    cleanup_started = False
    def terminated(signum, _frame):
        receipt.setdefault('interruption_signals', []).append(int(signum))
        receipt.update(passed=False, failure='InterruptedError: Controller termination received',
                       interrupted_utc=now(), interrupted_phase=receipt['phase'], cleanup_pending=bool(children))
        # Further signals must not break the bounded owned release already
        # unwinding. The immediate failed receipt remains truthful throughout.
        phase_write(evidence, receipt)
        if not cleanup_started:
            raise InterruptedError(receipt['failure'])
    previous = {sig: signal.signal(sig, terminated) for sig in (signal.SIGTERM, signal.SIGINT)}
    before_usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    try:
        phase_write(evidence, receipt)
        with log.open('xb') as stream:
            def registered(process):
                receipt.update(pid=process.pid, phase='running', cleanup_pending=True)
                discover_owned_descendants(process.pid, owned)
                write(log.with_suffix('.launch.json'), {'command': argv, 'pid': process.pid, 'registered_utc': now(),
                                                       'owned': owned, 'signal_mask_blocked': False})
                phase_write(evidence, receipt)
            child = register_child(children, argv, stream, env, registered)
            receipt['pid'] = child.pid
            next_sample = began
            while child.poll() is None:
                discover_owned_descendants(child.pid, owned)
                current = time.monotonic()
                if current >= next_sample:
                    samples.append(memory_sample(child.pid)); next_sample = current + 1.0
                if current - began >= limit: raise TimeoutError('Original stage wall bound reached')
                time.sleep(.05)
            receipt['returncode'] = child.returncode
            receipt['child_completed_successfully'] = child.returncode == 0
    except (Exception, KeyboardInterrupt) as error:
        receipt['failure'] = type(error).__name__ + ': ' + str(error)
    finally:
        cleanup_started = True
        receipt.update(phase='cleanup', cleanup_pending=bool(children))
        if children: child = children[0]  # Also covers interruption before the caller's assignment.
        try:
            phase_write(evidence, receipt)
            receipt['cleanup'] = cleanup_owned(child, owned, terminate_seconds, kill_seconds)
            receipt['reaped'] = receipt['cleanup']['reaped'] and not receipt['cleanup']['remaining_running']
            receipt['cleanup_pending'] = not receipt['reaped']
        except Exception as error:
            receipt['cleanup_failure'] = type(error).__name__ + ': ' + str(error); receipt['reaped'] = False
        if child is not None: receipt['returncode'] = child.returncode
        receipt['owned_processes'] = owned
        try:
            receipt.update(phase='process_evidence', ended_utc=now(), elapsed_seconds=time.monotonic() - began,
                           samples=samples, rusage_children_maxrss_before_KiB=before_usage.ru_maxrss,
                           rusage_children_maxrss_after_KiB=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss)
            phase_write(evidence, receipt)
            receipt['log_sha256'] = sha(log) if log.exists() else None
            receipt['passed'] = (receipt.get('child_completed_successfully') is True and receipt['reaped']
                                 and receipt.get('cleanup', {}).get('inventory_complete') is True
                                 and not receipt.get('failure') and not receipt.get('interruption_signals'))
            receipt['phase'] = 'complete'
            phase_write(evidence, receipt)
            if receipt.get('interruption_signals'):
                # A deferred cleanup signal may arrive during the final write.
                # Never let its earlier serialized success replace the failure.
                receipt['passed'] = False
                phase_write(evidence, receipt)
        finally:
            for sig, handler in previous.items(): signal.signal(sig, handler)
    return receipt


@contextlib.contextmanager
def serial_override(root, record):
    path = root / 'override.cfg'
    require(not path.exists() and not path.is_symlink(), 'Refuse preexisting override.cfg')
    require(hashlib.sha256(OVERRIDE_BYTES).hexdigest() == OVERRIDE_SHA, 'Serial override bytes changed')
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, 'O_NOFOLLOW', 0), 0o600)
    with os.fdopen(descriptor, 'wb') as stream:
        stream.write(OVERRIDE_BYTES); identity = os.fstat(stream.fileno())
    record.update(path='override.cfg', bytes=len(OVERRIDE_BYTES), sha256=OVERRIDE_SHA,
                  policy='Only editor/import/use_multiple_threads=false; shared runtime files unchanged.',
                  runtime_value_directly_queried=False, removed=False)
    try: yield
    finally:
        current = path.lstat()
        require(not path.is_symlink() and (current.st_dev, current.st_ino) == (identity.st_dev, identity.st_ino)
                and path.read_bytes() == OVERRIDE_BYTES, 'Created override identity/bytes changed; not deleting another file')
        path.unlink(); record['removed'] = not path.exists()


def verify_bake(source, root=ROOT):
    manifest = read(root / 'assets/rural/baked/manifest.json')
    require(manifest.get('engine') == '4.6.3-stable (official)' and manifest.get('generators') ==
            {p: source[p]['sha256'] for p in ('game/settlement.gd', 'game/model.gd', 'game/rural_layout.gd')},
            'Bake engine/generator bytes differ')
    rows = manifest.get('files', [])
    require(len(rows) == 48 and len({row.get('file') for row in rows}) == 48, 'Original48 baked meshes missing/duplicated')
    for row in rows:
        name = row.get('file', '')
        require(re.fullmatch(r'assets/rural/baked/[a-z0-9_]+\.res', name) is not None, 'Unexpected bake output')
        path = RAW.private_path(root / name, root)
        require(path.is_file() and path.stat().st_size == row.get('bytes') and sha(path) == row.get('sha256'),
                'Actual baked mesh differs')
    return {'count': 48, 'bytes': sum(row['bytes'] for row in rows), 'manifest_sha256': sha(root / 'assets/rural/baked/manifest.json')}


def verify_movie_metrics(report, probe, movie, argv):
    require(report.get('encoding_fps') == 20 and report.get('native_movie_path') == str(movie)
            and report.get('engine_arguments') == ['--script', 'res://' + GATES['thirteen'][0]],
            'Actual MovieMaker path/rate/script differs')
    require(argv == gate_argv('thirteen', Path(argv[0]), movie=movie), 'External complete MovieMaker argv differs')
    streams = [s for s in probe.get('streams', []) if s.get('codec_type') == 'video']
    require(len(streams) == 1, 'Expected exactly one decoded video stream')
    video = streams[0]
    require(video.get('codec_name') == 'mjpeg' and video.get('width') == 1280 and video.get('height') == 720
            and video.get('avg_frame_rate') == '20/1' and video.get('r_frame_rate') == '20/1', 'Original native AVI format differs')
    count = int(video['nb_read_frames'])
    samples = report.get('samples', [])
    require(len(samples) == report.get('frames_observed') and len(samples) > 0, 'Observed native frame samples missing')
    require([s.get('frame') for s in samples] == list(range(1, len(samples) + 1)), 'Observed frame ordering differs')
    drawn = [s.get('engine_drawn_frame') for s in samples]
    require(all(type(n) in (int, float) and math.isfinite(n) and int(n) == n for n in drawn)
            and all(b > a for a, b in zip(drawn, drawn[1:]))
            and report.get('first_engine_drawn_frame') == drawn[0]
            and report.get('last_engine_drawn_frame') == drawn[-1], 'Actual engine drawn-frame order differs')
    # The unchanged inherited observer writes after its last frame sample and
    # awaits exactly three process frames before quit. MovieMaker is frame0-based.
    require(count == int(drawn[-1]) + 1 + 3, 'Decoded frame count differs from actual draw index plus original three-frame teardown')
    cumulative = 0.0; errors = []
    for index, sample in enumerate(samples, 1):
        value = sample.get('process_delta_seconds')
        require(type(value) in (int, float) and math.isfinite(value) and value > 0, 'Invalid actual process interval')
        cumulative += value; error = cumulative - index / 20.0; errors.append(error)
        require(-.5 / 60.0 - 1e-12 <= error <= 1e-12, 'Actual cumulative fixed-MovieMaker cadence exceeds retained jitter bound')
    duration = float(probe['format']['duration'])
    require(math.isfinite(duration) and abs(duration - count / 20.0) <= .05, 'Native AVI duration differs from decoded frames')
    return {'decoded_frames': count, 'duration_seconds': duration, 'encoded_fps': 20,
            'observed_frames': len(samples), 'teardown_frames_after_last_index': 3,
            'minimum_cumulative_error_seconds': min(errors), 'maximum_cumulative_error_seconds': max(errors),
            'measured_gameplay_FPS': None, 'audio_quality_claim': False}


def verify_movie_banner(text, movie):
    banner = 'Movie Maker mode enabled, recording movie in 1280×720 @ 20 FPS...'
    require(text.count(banner) == 1 and text.count('Done recording movie at path: ' + str(movie)) == 1,
            'Positive original native MovieMaker start/completion banner missing or altered')
    matches = re.findall(r'(?m)^(\d+) frames at 20 FPS \(movie length:', text)
    require(len(matches) == 1 and int(matches[0]) > 0, 'Original native recorded-frame summary missing')
    return int(matches[0])


def prior(stage, commit):
    index = STAGES.index(stage)
    if index == 0: return
    name = STAGES[index - 1]
    receipt = read(OUT / (name + '.json'))
    require(receipt.get('passed') is True and receipt.get('identity', {}).get('verification_commit') == commit,
            'Previous required stage has not passed: ' + name)


def stage_run(stage, commit, engine):
    OUT.mkdir(parents=True, exist_ok=True)
    target = OUT / (stage + '.json')
    require(not target.exists(), 'Preserve the earlier stage receipt; no automatic retry')
    result = {'stage': stage, 'started_utc': now(), 'passed': False, 'visual_acceptance': None,
              'phase': 'admission', 'final_validation_complete': False, 'controller_sha256': sha(__file__)}
    def interrupted(signum, _frame):
        if result.get('interrupted'):
            return
        result.update(passed=False, interrupted=True, interruption_signal=int(signum),
                      interrupted_utc=now(), interrupted_phase=result['phase'],
                      failure='Stage interrupted by signal ' + str(signum))
        phase_write(target, result)
        raise StageInterrupted(result['failure'])
    previous = {sig: signal.signal(sig, interrupted) for sig in (signal.SIGTERM, signal.SIGINT)}
    try:
        phase_write(target, result)
        return stage_body(stage, commit, engine, target, result)
    except StageInterrupted:
        result.update(passed=False, phase='interrupted', ended_utc=now(),
                      final_validation_complete=False,
                      final_validation_skipped='Outer interruption; incomplete input checks cannot establish acceptance')
        phase_write(target, result)
        print('OROM_STEERING_ACTIONS_FAILED ' + json.dumps({'stage': stage, 'passed': False,
               'failure': result['failure'], 'receipt': str(target)}), flush=True)
        return 1
    finally:
        for sig, handler in previous.items():
            signal.signal(sig, handler)


def stage_body(stage, commit, engine, target, result):
    before = None; with_backend = stage in ('prepared', 'skin', 'steering', 'six', 'thirteen', 'movie-audit', 'summary')
    try:
        result['identity'] = action_identity(commit)
        prior(stage, commit)
        if stage == 'source':
            result['source'] = sources(commit)
            result['candidate_files'] = CANDIDATE_FILES
        else:
            require(engine is not None, 'Pinned engine path required')
            before = inputs(commit, engine, with_backend)
            write(OUT / (stage + '-before.json'), before)
            result['original_raw'] = original_raw_proof(commit, before['source'])
            env = os.environ.copy()
            base = Path(env['RUNNER_TEMP']) / ('steering-userdata-' + env['GITHUB_RUN_ID']) / stage
            require(not base.exists(), 'Per-stage userdata must be fresh')
            for kind in ('DATA', 'CONFIG', 'CACHE'):
                path = base / kind.lower(); path.mkdir(parents=True)
                env['XDG_' + kind + '_HOME'] = str(path)
            commands = []
            if stage in ('initial-import', 'configured-reimport'):
                if stage == 'initial-import':
                    require(not before['imported'] and not before['asset_sidecars'] and not before['baked'],
                            'First import requires a fresh owned cache, sidecars and bake directory')
                commands = [[str(engine), '--headless', '--audio-driver', 'Dummy', '--path', str(ROOT),
                             '--editor', '--import', '--rendering-method', 'mobile']]
            elif stage == 'configure-imports':
                commands = [[sys.executable, str(ROOT / 'tools/configure_imports.py')],
                            [sys.executable, str(ROOT / 'tools/cabin_quality_assets.py'), '--configure-import']]
            elif stage == 'textures':
                commands = [[sys.executable, str(ROOT / 'tools/check_texture_cache.py'), '--report', str(OUT / 'texture-cache.json')]]
            elif stage == 'bake':
                require(not (ROOT / 'assets/rural/baked/manifest.json').exists(), 'Bake output must be fresh')
                commands = [[str(engine), '--headless', '--audio-driver', 'Dummy', '--path', str(ROOT), '--script', 'res://tools/bake_settlements.gd']]
            elif stage in GATES:
                require(not (ROOT / 'build' / GATES[stage][1]).exists(), 'Refuse a stale native report')
                movie = OUT / 'steering-grip-close.avi' if stage == 'thirteen' else None
                if stage == 'thirteen':
                    require(not movie.exists() and all(not (ROOT / 'build' / p).exists() for p in
                            ('steering-grip-close.json', 'steering-grip-close-original-seven.json')), 'Refuse stale additive evidence')
                argv = gate_argv(stage, engine, movie=movie)
                if stage in ('six', 'thirteen'):
                    commands = [[sys.executable, str(ROOT / 'tools/recovery_owned_display.py'), '--config-source',
                                 str(ROOT / 'tools/local_render.py'), '--output', str(OUT / (stage + '-display')),
                                 '--cwd', str(ROOT), '--timeout', '285', '--startup-timeout', '15', '--', *argv]]
                else: commands = [argv]
            result['processes'] = []
            require(not (ROOT / 'override.cfg').exists() and not (ROOT / 'override.cfg').is_symlink(),
                    'Unexpected project override outside the owned serial-import scope')
            override = result.setdefault('serial_override', {})
            manager = serial_override(ROOT, override) if stage == 'configured-reimport' else contextlib.nullcontext()
            with manager:
                for index, command in enumerate(commands):
                    result['phase'] = 'process_running'
                    phase_write(target, result)
                    log = OUT / (stage + ('-' + str(index) if len(commands) > 1 else '') + '.log')
                    limit = 120 if stage in ('skin', 'steering') else 300 if stage in ('initial-import', 'configured-reimport', 'bake', 'six', 'thirteen') else 30
                    grace = 30 if stage in ('initial-import', 'configured-reimport', 'bake') else 12 if stage in ('six', 'thirteen') else 5
                    child = process(command, log, limit, env, grace, 1 if stage in ('six', 'thirteen') else 5)
                    result['processes'].append(child)
                    result['phase'] = 'native_evidence'
                    phase_write(target, result)
                    require(child['passed'] is True, 'Native/preparation process did not finish cleanly')
                    raw_log = OUT / (stage + '-display/child.log') if stage in ('six', 'thirteen') else log
                    text = raw_log.read_text(errors='replace')
                    require(ERRORS.search(text) is None, 'Actual engine/preparation log contains an error or resource leak')
            if stage in GATES:
                report_path = ROOT / 'build' / GATES[stage][1]
                log = OUT / (stage + '-display/child.log') if stage in ('six', 'thirteen') else OUT / (stage + '.log')
                require(GATES[stage][2] in log.read_text(errors='replace'), 'Original native completion marker missing')
                result['native_report_sha256'] = sha(report_path)
                result['validation'] = verify_report(stage, read(report_path), before)
                if stage in ('six', 'thirteen'):
                    display = OUT / (stage + '-display/display-receipt.json')
                    check_display(read(display), argv)
                    result['owned_display_receipt_sha256'] = sha(display)
                if stage == 'thirteen':
                    result['native_movie_frames'] = verify_movie_banner(log.read_text(errors='replace'), movie)
            if stage == 'textures':
                receipt = read(OUT / 'texture-cache.json')
                require(receipt.get('passed') is True and receipt.get('count', 0) > 0, 'Original texture checker failed')
                result['texture_count'] = receipt['count']
            if stage in ('bake', 'prepared'):
                result['bake'] = verify_bake(before['source'])
            if stage == 'bake':
                require('OROM_SETTLEMENT_BAKE_OK 48' in (OUT / 'bake.log').read_text(), 'Original48 bake marker missing')
                shutil.copyfile(ROOT / 'assets/rural/baked/manifest.json', OUT / 'original-baked-manifest.json')
            if stage == 'movie-audit':
                report = read(ROOT / 'build/cabin-quality-pose.json'); movie = OUT / 'steering-grip-close.avi'
                require(movie.is_file() and not movie.is_symlink(), 'Original MovieMaker AVI absent')
                digest = sha(movie)
                command = ['ffprobe', '-v', 'error', '-count_frames', '-show_streams', '-show_format', '-of', 'json', str(movie)]
                probe = process(command, OUT / 'movie-probe.json', 60, env)
                result['processes'].append(probe); require(probe['passed'], 'Actual original AVI could not be decoded')
                result['movie'] = verify_movie_metrics(report, read(OUT / 'movie-probe.json'), movie,
                                                       gate_argv('thirteen', engine, movie=movie))
                require(result['movie']['decoded_frames'] == verify_movie_banner(
                    (OUT / 'thirteen-display/child.log').read_text(errors='replace'), movie),
                    'Decoded movie frames differ from the native completion summary')
                require(sha(movie) == digest, 'Original AVI changed during decode')
                result['movie'].update(sha256=digest, bytes=movie.stat().st_size)
            if stage == 'summary':
                records = {p: read(OUT / (p + '.json')) for p in STAGES[:-1]}
                require(all(r.get('passed') is True and r.get('identity') == result['identity'] for r in records.values()),
                        'A required phase is absent, failed or from another run')
                result['required_stage_receipts'] = {p: sha(OUT / (p + '.json')) for p in records}
                result['scope'] = 'Exact frozen steering candidate and original imported raw assets. Technical gates only; original images/movie need direct review. No APK, physical-device performance or auditory certification.'
        result['body_validated'] = True
    except StageInterrupted:
        raise
    except Exception as error:
        result['failure'] = type(error).__name__ + ': ' + str(error)
        result['passed'] = False
    finally:
        result['phase'] = 'final_validation'
        phase_write(target, result)
        if result.get('interrupted'):
            result['final_validation_skipped'] = 'Outer interruption; no acceptance without complete final input checks'
        elif before is not None:
            try:
                after = inputs(commit, engine, with_backend)
                write(OUT / (stage + '-after.json'), after)
                immutable_core(before, after)
                if stage not in ('initial-import', 'configure-imports', 'configured-reimport', 'bake'):
                    require(comparable_inputs(before) == comparable_inputs(after), 'Prepared input or backend changed during observation')
                if stage == 'configure-imports':
                    require(before['imported'] == after['imported'], 'Configure step changed imported resources')
                result['inputs_unchanged_within_declared_stage'] = True
                result['final_validation_complete'] = True
            except StageInterrupted:
                raise
            except Exception as error:
                result['input_failure'] = str(error); result['passed'] = False
        else:
            result['final_validation_complete'] = stage == 'source' and result.get('body_validated') is True
        result['controller_unchanged'] = sha(__file__) == result['controller_sha256']
        result['passed'] = (result.get('body_validated') is True and result['controller_unchanged']
                            and result['final_validation_complete'] and not result.get('interrupted')
                            and not result.get('failure') and not result.get('input_failure'))
        result['ended_utc'] = now()
        result['phase'] = 'complete'
        phase_write(target, result)
    print(('OROM_STEERING_ACTIONS_OK ' if result['passed'] else 'OROM_STEERING_ACTIONS_FAILED ')
          + json.dumps({'stage': stage, 'passed': result['passed'], 'failure': result.get('failure'),
                        'input_failure': result.get('input_failure'), 'receipt': str(target)}), flush=True)
    return 0 if result['passed'] else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument('--stage', choices=STAGES, required=True)
    parser.add_argument('--verification-commit', required=True)
    parser.add_argument('--godot')
    args = parser.parse_args()
    engine = Path(shutil.which(args.godot) or args.godot).resolve() if args.godot else None
    return stage_run(args.stage, args.verification_commit, engine)


if __name__ == '__main__':
    raise SystemExit(main())
