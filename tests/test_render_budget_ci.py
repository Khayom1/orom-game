"""Negative CI/backend fixtures; no native renderer is invoked by these tests."""
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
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


if __name__ == '__main__': unittest.main()
