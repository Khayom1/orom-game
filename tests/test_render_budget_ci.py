"""Negative CI/backend fixtures; no native renderer is invoked by these tests."""
import copy
import contextlib
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import shlex
import signal
import subprocess
import sys
import tempfile
import textwrap
import time
import types
import unittest
from unittest import mock

import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import run_render_budget_ci as ci


class BackendTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.driver = self.root / 'libvulkan_lvp.so'
        header = bytearray(64)
        header[:6] = b'\x7fELF\x02\x01'
        header[18:20] = (62).to_bytes(2, 'little')
        self.driver.write_bytes(header)

    def test_architecture_and_endianness_are_real_header_constraints(self):
        ci.elf64_x86(self.driver)
        original = self.driver.read_bytes()
        for index, bad in ((4, 1), (5, 2), (18, 183)):
            value = bytearray(original); value[index] = bad
            self.driver.write_bytes(value)
            with self.subTest(index=index), self.assertRaises(ValueError):
                ci.elf64_x86(self.driver)
        self.driver.write_bytes(original[:20])
        with self.assertRaises(ValueError): ci.elf64_x86(self.driver)

    def test_ldconfig_resolution_refuses_wrong_arch_or_multiple_distinct_paths(self):
        original = self.root / 'icds' / 'lvp.json'
        value = {'ICD': {'library_path': 'libvulkan_lvp.so'}}
        valid = ' libvulkan_lvp.so (libc6,x86-64) => ' + str(self.driver)
        self.assertEqual(ci.resolve_library(original, value, valid), self.driver)
        for rows in (' libvulkan_lvp.so (libc6,ARM64) => ' + str(self.driver),
                     valid + '\n libvulkan_lvp.so (libc6,x86-64) => /another/libvulkan_lvp.so'):
            with self.assertRaises(ValueError): ci.resolve_library(original, value, rows)

    def selection(self):
        directory = self.root / 'icds'; directory.mkdir()
        original = directory / 'lvp_icd.x86_64.json'
        original.write_text(json.dumps({'file_format_version': '1.0.0', 'ICD': {
            'api_version': '1.3.0', 'library_path': str(self.driver)}}))
        with mock.patch.object(ci.subprocess, 'check_output', return_value=''):
            ci.select_backend(self.root / 'selected', directory)
        self.engine = self.root / 'godot'; self.engine.write_bytes(b'explicit synthetic engine')
        return self.root / 'selected' / 'selection.json'

    def test_backend_after_proof_rejects_actual_driver_change(self):
        selection = self.selection()
        with mock.patch.object(ci.probe, 'ENGINE', ci.probe.sha(self.engine)):
            first = ci.backend_snapshot(self.engine, selection)
            self.assertEqual(first['library']['sha256'], ci.probe.sha(self.driver))
            self.driver.write_bytes(self.driver.read_bytes() + b'changed')
            with self.assertRaisesRegex(ValueError, 'bytes changed'):
                ci.backend_snapshot(self.engine, selection)

    def test_even_rehashed_normalized_icd_cannot_change_an_unrelated_driver_field(self):
        selection = self.selection()
        record = json.loads(selection.read_text())
        icd = Path(record['icd']['path'])
        value = json.loads(icd.read_text()); value['ICD']['api_version'] = '9.9.9'
        ci.probe.write(icd, value)
        record['icd'].update(ci.probe.record(icd.read_bytes()))
        ci.probe.write(selection, record)
        with mock.patch.object(ci.probe, 'ENGINE', ci.probe.sha(self.engine)):
            with self.assertRaisesRegex(ValueError, 'more than library_path'):
                ci.backend_snapshot(self.engine, selection)


class SourceAndFailureTests(unittest.TestCase):
    def test_exact_reviewed_rural_metadata_is_admitted(self):
        fake = {'files': {name: {'sha256': sha} for name, sha in ci.PINS.items()}}
        fake['files']['tools/run_render_budget_ci.py'] = {'sha256': ci.probe.sha(Path(ci.__file__))}
        with mock.patch.object(ci.probe, 'source_snapshot', return_value=fake), \
             mock.patch.object(ci.probe, 'git', return_value=b'assets/rural/manifest.json\n'):
            self.assertIs(ci.source(ROOT, 'a' * 40, 'b' * 40), fake)

    def test_rural_metadata_admission_rejects_other_row_and_hash_drift(self):
        original = json.loads((ROOT / 'assets/rural/manifest.json').read_text())
        for target in ('game/rural_layout.gd', 'game/world_stream.gd'):
            with self.subTest(target=target):
                changed = json.loads(json.dumps(original))
                row = next(item for item in changed['files'] if item['file'] == target)
                row['sha256'] = '0' * 64
                with tempfile.TemporaryDirectory() as tmp:
                    path = Path(tmp) / 'manifest.json'
                    path.write_text(json.dumps(changed, ensure_ascii=False, indent=2) + '\n')
                    fake = {'files': {name: {'sha256': sha} for name, sha in ci.PINS.items()}}
                    fake['files']['assets/rural/manifest.json']['sha256'] = ci.probe.sha(path)
                    fake['files']['tools/run_render_budget_ci.py'] = {'sha256': ci.probe.sha(Path(ci.__file__))}
                    with mock.patch.object(ci.probe, 'source_snapshot', return_value=fake), \
                         mock.patch.object(ci.probe, 'git', return_value=b'assets/rural/manifest.json\n'):
                        with self.assertRaisesRegex(ValueError, 'Immutable observed input changed: assets/rural/manifest.json'):
                            ci.source(ROOT, 'a' * 40, 'b' * 40)

    def test_runtime_or_observer_changes_do_not_hide_in_the_adapter_commit(self):
        fake = {'files': {name: {'sha256': sha} for name, sha in ci.PINS.items()}}
        with mock.patch.object(ci.probe, 'source_snapshot', return_value=fake), \
             mock.patch.object(ci.probe, 'git', return_value=b'game/main.gd\n'):
            with self.assertRaisesRegex(ValueError, 'Unexpected runtime'):
                ci.source(ROOT, 'a' * 40, 'b' * 40)

    def test_current_core_is_the_exact_prior_controller_and_capture(self):
        for name, sha in ci.PINS.items():
            with self.subTest(name=name): self.assertEqual(ci.probe.sha(ROOT / name), sha)
        self.assertEqual((ci.probe.NATIVE_SECONDS, ci.probe.OUTER_SECONDS, ci.probe.SIZE), (600, 660, (2340, 1080)))
        self.assertEqual(len(ci.probe.LABELS), 8)

    def test_native_precondition_failure_is_retained_and_cannot_become_pass(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp); project = base / 'project'; project.mkdir()
            args = types.SimpleNamespace(project=project, output=base / 'evidence', source_commit='a' * 40,
                source_tree='b' * 40, godot=base / 'godot', backend_selection=base / 'selection', stage='run')
            before = {'files': {'qa/test.gd': {'sha256': 'c' * 64}}}
            backend = {'icd': {'path': str(base / 'icd.json')}}
            def failed_native(_args, output, _backend, _deadline):
                ci.probe.write(output / 'launch.json', {'native_started': True, 'returncode': 1,
                    'child_cleanup': {'reaped': True}, 'display_cleanup': {'reaped': True}, 'authority_removed': True})
                (output / 'engine.log').write_text('genuine fixture precondition failed\n')
                raise ValueError('Native child refused/failed/interrupted: 1')
            with mock.patch.object(ci.inputs, 'ci_identity', return_value={'source_commit': 'a' * 40}), \
                 mock.patch.object(ci, 'source', return_value=before), \
                 mock.patch.object(ci.inputs, 'snapshot', return_value={'files': {}}), \
                 mock.patch.object(ci, 'backend_snapshot', return_value=backend), \
                 mock.patch.object(ci.probe, 'read', wraps=ci.probe.read) as read_mock, \
                 mock.patch.object(ci.probe, 'declared_sources', return_value=['qa/test.gd']), \
                 mock.patch.object(ci.probe, 'run_native', side_effect=failed_native):
                (project / 'qa').mkdir(); (project / ci.probe.QA).write_text('explicit fixture')
                self.assertEqual(ci.run(args), 1)
            proof = json.loads((args.output / 'proof.json').read_text())
            self.assertFalse(proof['passed']); self.assertTrue(proof['engine_launched'])
            self.assertTrue(proof['source_unchanged']); self.assertTrue(proof['prepared_unchanged'])
            self.assertIn('Native child refused', proof['failure'])
            self.assertEqual(proof['launch']['returncode'], 1)
            self.assertIn('engine.log', proof['outputs'])


class WorkflowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = (ROOT / '.github/workflows/render-budget-verification.yml').read_text()
        cls.workflow = yaml.safe_load(cls.text)
        cls.steps = cls.workflow['jobs']['verify-render-budget']['steps']

    def test_review_branch_does_not_run_or_spend_on_a_private_or_large_runner(self):
        self.assertEqual(self.workflow['on'], {'push': {'branches': ['verification/orom-render-budget-run']}})
        self.assertEqual(self.workflow['permissions'], {'contents': 'read', 'actions': 'read'})
        job = self.workflow['jobs']['verify-render-budget']
        self.assertEqual(job['runs-on'], 'ubuntu-24.04')
        self.assertIn('github.event.repository.private == false', job['if'])
        upload = next(s for s in self.steps if s.get('uses', '').startswith('actions/upload-artifact@'))
        self.assertEqual(upload['if'], 'always()'); self.assertEqual(upload['with']['retention-days'], 1)
        self.assertIn('/authority', upload['with']['path'])
        for forbidden in ('--fixed-fps', '--write-movie', 'cache/save', 'fetch_wildlife.py', 'fetch_character.py', 'blender', 'export-debug'):
            self.assertNotIn(forbidden, self.text)

    def test_actual_gate_names_files_and_the_original_bounds_are_preserved(self):
        self.assertIn('timeout --signal=TERM --kill-after=5 660 python tools/run_render_budget_ci.py --stage run', self.text)
        self.assertIn('OROM_RENDER_BUDGET_NATIVE_OK', self.text)
        self.assertIn('build/render-budget-native.json', self.text)
        for source in ('qa/render_budget_test.gd', 'tools/configure_imports.py', 'tools/check_texture_cache.py', 'tools/bake_settlements.gd'):
            self.assertTrue((ROOT / source).is_file(), source)
        for step in self.steps:
            if 'run' in step:
                result = subprocess.run(['bash', '-n'], input=step['run'], text=True, capture_output=True)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_raw_artifact_auth_is_step_scoped_and_not_forwarded_trustfully(self):
        step = next(s for s in self.steps if s.get('name', '').startswith('Fetch the exact'))
        self.assertEqual(step['env'], {'GH_TOKEN': '${{ github.token }}'})
        self.assertNotIn('GH_TOKEN', self.workflow['jobs']['verify-render-budget'].get('env', {}))
        self.assertNotIn('--location-trusted', step['run'])
        self.assertIn("--proto '=https' --proto-redir '=https'", step['run'])
        for key in ('--artifact-before', '--artifact-after', '--run-proof', '--archive', '--checkout-commit'):
            self.assertIn(key, step['run'])

    def test_original_zip_transfer_has_its_exact_byte_limit(self):
        step = next(s for s in self.steps if s.get('name', '').startswith('Fetch the exact'))
        transfer = next(line for line in step['run'].splitlines() if '"$artifact_api/zip"' in line)
        argv = shlex.split(transfer)
        self.assertEqual(argv[argv.index('--max-filesize') + 1], '93677679')
        self.assertEqual(argv[argv.index('--max-time') + 1], '180')


class InterruptionAndDeadlineTests(unittest.TestCase):
    """Real Python signals/processes; all native/input evidence below is synthetic."""

    @contextlib.contextmanager
    def prepared_plan(self, base):
        project = base / 'project'; (project / 'qa').mkdir(parents=True)
        (project / ci.probe.QA).write_text('explicit synthetic observer, never launched')
        args = types.SimpleNamespace(project=project, output=base / 'evidence', source_commit='a' * 40,
            source_tree='b' * 40, godot=base / 'godot', backend_selection=base / 'selection', stage='plan')
        source = {'files': {ci.probe.QA: {'sha256': 'c' * 64}}}
        with contextlib.ExitStack() as stack:
            stack.enter_context(mock.patch.object(ci.inputs, 'ci_identity', return_value={'source_commit': 'a' * 40}))
            source_mock = stack.enter_context(mock.patch.object(ci, 'source', return_value=source))
            stack.enter_context(mock.patch.object(ci.inputs, 'snapshot', return_value={'files': {}}))
            stack.enter_context(mock.patch.object(ci, 'backend_snapshot', return_value={'icd': {'path': str(base / 'icd')}}))
            stack.enter_context(mock.patch.object(ci.probe, 'declared_sources', return_value=[ci.probe.QA]))
            stack.enter_context(contextlib.redirect_stdout(io.StringIO()))
            yield args, source, source_mock

    def test_phase_receipt_precedes_expensive_after_check_and_never_claims_native_pass(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.prepared_plan(Path(tmp)) as (args, source, source_mock):
                observed = []
                def source_read(*_):
                    if source_mock.call_count == 2:
                        observed.append(json.loads((args.output / 'proof.json').read_text()))
                    return source
                source_mock.side_effect = source_read
                self.assertEqual(ci.run(args), 0)
            self.assertEqual(len(observed), 1)
            self.assertEqual(observed[0]['phase'], 'final_validation')
            self.assertFalse(observed[0]['passed'])
            self.assertFalse(observed[0]['final_checks_complete'])
            complete = json.loads((args.output / 'proof.json').read_text())
            self.assertTrue(complete['final_checks_complete'])
            self.assertFalse(complete['passed'])  # A successful plan is still no native observation.
            self.assertNotIn('proof.json', complete['outputs'])
            self.assertFalse(list(args.output.glob('.phase-*.tmp')))

    def test_plan_exceeding_original_outer_budget_cannot_return_plan_ok(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.prepared_plan(Path(tmp)) as (args, _, _), \
                 mock.patch.object(ci.time, 'monotonic', side_effect=[100.0, 760.001]):
                self.assertEqual(ci.run(args), 1)
            proof = json.loads((args.output / 'proof.json').read_text())
            self.assertTrue(proof['outer_deadline_exceeded'])
            self.assertFalse(proof['passed'])

    def signal_fixture(self, stage, signum):
        # The wrapper really receives TERM/INT. Only 'native' starts an additional
        # Python sleeper, whose real process group must be reaped by the old stop().
        program = textwrap.dedent('''
            import json, os, subprocess, sys, time, types
            from pathlib import Path
            sys.path.insert(0, sys.argv[1])
            import run_render_budget_ci as ci
            base, stage = Path(sys.argv[2]), sys.argv[3]
            project = base / 'project'; (project / 'qa').mkdir(parents=True)
            (project / ci.probe.QA).write_text('synthetic observer; never executed')
            args = types.SimpleNamespace(project=project, output=base / 'evidence', source_commit='a'*40,
                source_tree='b'*40, godot=base/'no-godot', backend_selection=base/'selection', stage='run')
            calls = {'source':0, 'prepared':0, 'backend':0}
            source = {'files': {ci.probe.QA: {'sha256':'c'*64}}}
            def blocked():
                (base/'ready').write_text(stage)
                time.sleep(20)
                raise RuntimeError('Signal did not interrupt the real Python wait')
            def source_read(*_):
                calls['source'] += 1
                if stage == 'source' and calls['source'] == 2: blocked()
                return source
            def prepared(*_):
                calls['prepared'] += 1
                return {'files':{}}
            def backend(*_):
                calls['backend'] += 1
                return {'icd':{'path':str(base/'icd')}}
            ci.source=source_read; ci.inputs.snapshot=prepared; ci.backend_snapshot=backend
            ci.inputs.ci_identity=lambda *_:{'source_commit':'a'*40}
            ci.probe.declared_sources=lambda _:[ci.probe.QA]
            ci.probe.validate_log=lambda _:None
            ci.probe.validate_report=lambda *_:{'images':[]}
            def simulated_native(_args, output, _backend, _deadline):
                row={'native_started':True,'returncode':0,'wall_seconds':1.0,
                     'child_cleanup':{'reaped':True},'display_cleanup':{'reaped':True},'authority_removed':True}
                if stage == 'native':
                    child=subprocess.Popen([sys.executable,'-c','import time; time.sleep(20)'],start_new_session=True)
                    row={'native_started':True,'pid':child.pid}
                    ci.probe.write(output/'launch.json',row)
                    try: blocked()
                    finally:
                        pending=json.loads((output/'proof.json').read_text())
                        ci.probe.write(base/'signal-pending.json',pending)
                        row.update(child_cleanup=ci.probe.stop(child),display_cleanup={'started':False,'reaped':True},authority_removed=True)
                        ci.probe.write(output/'launch.json',row)
                    return row
                (output/'native').mkdir()
                ci.probe.write(output/'launch.json',row)
                ci.probe.write(output/'native'/ci.probe.REPORT,{'elapsed_wall_seconds':1.0})
                (output/'engine.log').write_text('synthetic validated observation')
                return row
            ci.probe.run_native=simulated_native
            original_sha=ci.probe.sha
            def output_sha(path):
                if stage=='outputs' and Path(path).name=='engine.log': blocked()
                return original_sha(path)
            ci.probe.sha=output_sha
            try:
                result=ci.run(args)
            finally:
                ci.probe.write(base/'calls.json',calls)
            raise SystemExit(result)
        ''')
        with tempfile.TemporaryDirectory(prefix='render-ci-signal-') as tmp:
            base = Path(tmp)
            child = subprocess.Popen([sys.executable, '-c', program, str(ROOT / 'tools'), str(base), stage],
                                     stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, start_new_session=True)
            try:
                ready_deadline = time.monotonic() + 5
                while not (base / 'ready').exists() and child.poll() is None and time.monotonic() < ready_deadline:
                    time.sleep(.01)
                self.assertTrue((base / 'ready').exists(), 'Synthetic Python fixture never reached the selected phase')
                phase = json.loads((base / 'evidence/proof.json').read_text())
                self.assertFalse(phase['passed'])
                sent = time.monotonic()
                os.kill(child.pid, signum)
                stdout, stderr = child.communicate(timeout=4.5)
                self.assertLess(time.monotonic() - sent, 5.0)
                self.assertEqual(child.returncode, 1, stdout + stderr)
                proof = json.loads((base / 'evidence/proof.json').read_text())
                calls = json.loads((base / 'calls.json').read_text())
                self.assertFalse(proof['passed'])
                self.assertTrue(proof['interrupted'])
                self.assertEqual(proof['interruption_signal'], signum)
                self.assertTrue(proof['final_validation_incomplete'])
                self.assertFalse(proof['output_inventory_complete'])
                self.assertFalse(proof['cleanup_pending'])
                self.assertIn('OROM_RENDER_BUDGET_CI_FAILED', stdout)
                self.assertNotIn('OROM_RENDER_BUDGET_CI_OK', stdout)
                self.assertFalse(stderr, stderr)
                if stage == 'source':
                    self.assertEqual(calls, {'source': 2, 'prepared': 1, 'backend': 1})
                    self.assertFalse(proof['final_checks_complete'])
                    self.assertFalse((base / 'evidence/source-after.json').exists())
                elif stage == 'outputs':
                    self.assertTrue(proof['final_checks_complete'])
                    self.assertEqual(proof['interrupted_phase'], 'output_inventory')
                else:
                    pending = json.loads((base / 'signal-pending.json').read_text())
                    self.assertTrue(pending['cleanup_pending'])
                    self.assertFalse(pending['passed'])
                    self.assertEqual(calls, {'source': 1, 'prepared': 1, 'backend': 1})
                    self.assertTrue(proof['launch']['child_cleanup']['reaped'])
                    with self.assertRaises(ProcessLookupError): os.killpg(proof['launch']['pid'], 0)
            finally:
                if child.poll() is None:
                    os.killpg(child.pid, signal.SIGKILL)
                    child.communicate(timeout=2)
                # If a broken adapter failed to release the synthetic nested child,
                # clean only the PID explicitly owned in this fixture's launch file.
                launch = base / 'evidence/launch.json'
                if stage == 'native' and launch.exists():
                    pid = json.loads(launch.read_text()).get('pid')
                    if pid:
                        try: os.killpg(pid, signal.SIGKILL)
                        except ProcessLookupError: pass

    def test_real_sigterm_during_final_source_validation_returns_failed_receipt_before_kill_grace(self):
        self.signal_fixture('source', signal.SIGTERM)

    def test_real_sigint_during_final_source_validation_remains_failure(self):
        self.signal_fixture('source', signal.SIGINT)

    def test_real_sigterm_during_output_hashing_does_not_accept_incomplete_inventory(self):
        self.signal_fixture('outputs', signal.SIGTERM)

    def test_real_sigterm_records_pending_cleanup_then_reaped_python_child(self):
        self.signal_fixture('native', signal.SIGTERM)


class DisplayReadinessTests(unittest.TestCase):
    def display_case(self, run, start=0.0, server=None, connect=None):
        temporary = tempfile.TemporaryDirectory(); self.addCleanup(temporary.cleanup)
        output = Path(temporary.name)
        clock = {'now': start}
        server = server or mock.Mock()
        server.poll.return_value = None
        def sleep(seconds): clock['now'] += seconds
        calls = []
        def invoke(command, **kwargs):
            calls.append(kwargs['timeout'])
            return run(command, kwargs, clock, server)
        error = None
        with mock.patch.object(ci.probe.time, 'monotonic', side_effect=lambda: clock['now']), \
             mock.patch.object(ci.probe.time, 'sleep', side_effect=sleep), \
             mock.patch.object(ci.probe.socket, 'create_connection', side_effect=connect, return_value=mock.MagicMock()), \
             mock.patch.object(ci.probe.subprocess, 'run', side_effect=invoke):
            try: ci.probe.wait_owned_display(server, 1474, {'DISPLAY': '127.0.0.1:1474'}, output, 15.0)
            except ValueError as caught: error = caught
        return output, json.loads((output/'display-readiness.json').read_text()), error, calls

    def test_tcp_listener_alone_does_not_accept_pending_x11_startup(self):
        def probe(command, options, clock, _server):
            clock['now'] += options['timeout']
            if clock['now'] < 2.5:
                raise subprocess.TimeoutExpired(command, options['timeout'], output=b'partial X11 response')
            return subprocess.CompletedProcess(command, 0, b'dimensions: 2340x1080 pixels', b'')
        output, receipt, error, calls = self.display_case(probe)
        self.assertIsNone(error); self.assertTrue(receipt['ready'])
        self.assertEqual(receipt['deadline_monotonic'], 15.0)
        self.assertEqual(calls, [1.0, 1.0, 1.0])
        self.assertEqual([row['timed_out'] for row in receipt['attempts']], [True, True, False])
        self.assertEqual((output/receipt['attempts'][0]['log']).read_bytes(), b'partial X11 response')
        self.assertIn(b'2340x1080', (output/'display-info.log').read_bytes())

    def test_final_probe_is_clamped_to_remaining_original_deadline(self):
        def probe(command, options, clock, _server):
            clock['now'] += options['timeout']
            raise subprocess.TimeoutExpired(command, options['timeout'], stderr=b'not ready')
        output, receipt, error, calls = self.display_case(probe, start=14.75)
        self.assertIn('readiness timeout', str(error)); self.assertFalse(receipt['ready'])
        self.assertEqual(calls, [.25]); self.assertEqual(receipt['finished_monotonic'], 15.0)
        self.assertEqual(receipt['deadline_monotonic'], 15.0)
        self.assertEqual((output/receipt['attempts'][0]['log']).read_bytes(), b'not ready')
        self.assertFalse((output/'display-info.log').exists())

    def test_expired_startup_deadline_launches_no_protocol_probe(self):
        output, receipt, error, calls = self.display_case(lambda *_: self.fail('Probe after deadline'), start=15.0)
        self.assertIn('readiness timeout', str(error)); self.assertFalse(receipt['ready'])
        self.assertEqual(calls, []); self.assertEqual(receipt['attempts'], [])

    def test_dead_owned_server_cannot_pass_after_valid_probe_output(self):
        def probe(command, _options, clock, server):
            clock['now'] += .1; server.poll.return_value = 9
            return subprocess.CompletedProcess(command, 0, b'dimensions: 2340x1080 pixels', b'')
        output, receipt, error, calls = self.display_case(probe)
        self.assertIn('Owned Xorg exited', str(error)); self.assertFalse(receipt['ready'])
        self.assertEqual(len(calls), 1); self.assertFalse((output/'display-info.log').exists())
        self.assertEqual(receipt['attempts'][0]['returncode'], 0)

    def test_wrong_actual_resolution_is_rejected_without_retry(self):
        def probe(command, _options, clock, _server):
            clock['now'] += .1
            return subprocess.CompletedProcess(command, 0, b'dimensions: 1280x720 pixels', b'')
        output, receipt, error, calls = self.display_case(probe)
        self.assertIn('not2340x1080', str(error)); self.assertFalse(receipt['ready'])
        self.assertEqual(len(calls), 1); self.assertIn(b'1280x720', (output/'display-info.log').read_bytes())

    def test_authentication_failures_remain_failures_until_absolute_deadline(self):
        def probe(command, options, clock, _server):
            clock['now'] += options['timeout']
            return subprocess.CompletedProcess(command, 1, b'', b'Authorization required')
        output, receipt, error, calls = self.display_case(probe)
        self.assertIn('readiness timeout', str(error)); self.assertFalse(receipt['ready'])
        self.assertLessEqual(receipt['finished_monotonic'], 15.0)
        self.assertTrue(all(row['returncode'] == 1 for row in receipt['attempts']))
        self.assertTrue(all((output/row['log']).read_bytes() == b'Authorization required' for row in receipt['attempts']))
        self.assertFalse((output/'display-info.log').exists())

    def test_display_admission_failure_reaps_real_python_fixture_and_removes_auth(self):
        # The only executed child here is Python, not Xorg or Godot. It tests
        # actual ownership cleanup after the real run_native startup boundary.
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary); project = root/'project'; project.mkdir(); (project/'build').mkdir()
            output = root/'output'; output.mkdir()
            args = types.SimpleNamespace(project=project, godot=Path(sys.executable), icd=root/'fixture-icd.json')
            backend = {'library': {'path': sys.executable}}
            children = []; original_popen = subprocess.Popen
            def child(_command, **options):
                process = original_popen([sys.executable, '-c', 'import time; time.sleep(30)'], **options)
                children.append(process); return process
            try:
                with mock.patch.object(ci.probe.shutil, 'which', return_value=sys.executable), \
                     mock.patch.object(ci.probe, 'free_display', return_value=1474), \
                     mock.patch.object(ci.probe.subprocess, 'run', return_value=subprocess.CompletedProcess([], 0)), \
                     mock.patch.object(ci.probe.subprocess, 'Popen', side_effect=child), \
                     mock.patch.object(ci.probe, 'wait_owned_display', side_effect=ValueError('genuine fixture admission failure')):
                    with self.assertRaisesRegex(ValueError, 'genuine fixture admission failure'):
                        ci.probe.run_native(args, output, backend, ci.probe.time.monotonic()+660)
                self.assertEqual(len(children), 1)
                self.assertIsNotNone(children[0].poll())
                with self.assertRaises(ProcessLookupError): os.killpg(children[0].pid, 0)
                launch = json.loads((output/'launch.json').read_text())
                self.assertFalse(launch['native_started'])
                self.assertTrue(launch['display_cleanup']['reaped'])
                self.assertTrue(launch['authority_removed'])
                self.assertFalse((output/'authority').exists())
            finally:
                for process in children:
                    if process.poll() is None:
                        os.killpg(process.pid, signal.SIGKILL); process.wait(timeout=2)


if __name__ == '__main__': unittest.main()
