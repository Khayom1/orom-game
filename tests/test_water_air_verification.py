"""Synthetic admission/process fixtures; no Godot, display or renderer runs."""
import copy
import contextlib
import builtins
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import shlex
import subprocess
import tempfile
import types
import unittest
from unittest import mock

import yaml
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('water_actions_fixture', ROOT / 'tools/run_water_air_verification.py')
V = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(V)


class WorkflowContractTests(unittest.TestCase):
    def setUp(self):
        self.source = (ROOT / '.github/workflows/water-air-verification.yml').read_text()
        self.workflow = yaml.safe_load(self.source)

    def test_staging_branch_cannot_trigger_and_no_default_branch_mutation_is_needed(self):
        self.assertEqual(self.workflow['on'], {'push': {'branches': ['verification/orom-water-air-run']}})
        self.assertNotIn('quality/orom-water-air-verification', self.workflow['on']['push']['branches'])
        self.assertNotIn('pull_request', self.workflow['on'])

    def test_only_public_standard_runner_and_readonly_permission_are_admitted(self):
        job = self.workflow['jobs']['verify-water-air']
        self.assertEqual(job['runs-on'], 'ubuntu-latest')
        self.assertIn("github.event.repository.private == false", job['if'])
        self.assertEqual(self.workflow['permissions'], {'contents': 'read'})
        self.assertEqual(job['timeout-minutes'], 65)
        self.assertNotIn('self-hosted', self.source)
        self.assertNotIn('--export', self.source)
        self.assertNotIn('workflow_dispatch', self.workflow['on'])

    def test_normal_build_exclusion_precedes_import_and_original_asset_check_is_kept(self):
        self.assertLess(self.source.index('touch build/.gdignore'), self.source.index('--editor --import'))
        self.assertIn('python tools/rural_assets.py --check', self.source)
        self.assertNotIn('python tools/rural_assets.py\n', self.source)
        self.assertNotIn('cache/save', self.source)

    def blender_preflight(self):
        setup = self.workflow['jobs']['verify-water-air']['steps'][2]['run']
        line = next(row for row in setup.splitlines() if 'blender --background' in row)
        args = shlex.split(line)
        self.assertEqual(args[:7], ['timeout', '30', 'blender', '--background', '--factory-startup', '--python-exit-code', '1'])
        return args[args.index('--python-expr') + 1]

    def test_blender_has_its_own_distro_numpy_before_original_asset_preparation(self):
        setup = self.workflow['jobs']['verify-water-air']['steps'][2]['run']
        install = next(row for row in setup.splitlines() if 'apt-get install' in row)
        self.assertIn('python3-numpy', shlex.split(install))
        self.assertLess(setup.index('apt-get install'), setup.index('blender --background'))
        self.assertLess(self.source.index('blender --background'), self.source.index('python tools/fetch_assets.py'))
        self.assertIn("grep -F 'OROM_BLENDER_NUMPY_OK '", setup)
        self.blender_preflight()

    def test_missing_numpy_in_the_actual_blender_expression_cannot_print_success(self):
        expression = self.blender_preflight()
        real_import = builtins.__import__
        fake_bpy = types.SimpleNamespace(app=types.SimpleNamespace(version_string='explicit synthetic Blender'))
        def import_without_numpy(name, *args, **kwargs):
            if name == 'bpy': return fake_bpy
            if name == 'numpy': raise ModuleNotFoundError("No module named 'numpy'")
            return real_import(name, *args, **kwargs)
        output = io.StringIO()
        with mock.patch('builtins.__import__', side_effect=import_without_numpy), contextlib.redirect_stdout(output):
            with self.assertRaises(ModuleNotFoundError): exec(compile(expression, '<workflow Blender preflight>', 'exec'), {})
        self.assertNotIn('OROM_BLENDER_NUMPY_OK', output.getvalue())

    def test_successful_blender_expression_reports_the_imported_interpreter_and_module(self):
        expression = self.blender_preflight()
        fake_bpy = types.SimpleNamespace(app=types.SimpleNamespace(version_string='synthetic Blender version'))
        fake_numpy = types.SimpleNamespace(__version__='synthetic numpy version', __file__='/synthetic/distro/numpy/__init__.py')
        output = io.StringIO()
        with mock.patch.dict('sys.modules', {'bpy': fake_bpy, 'numpy': fake_numpy}), contextlib.redirect_stdout(output):
            exec(compile(expression, '<workflow Blender preflight>', 'exec'), {})
        row = json.loads(output.getvalue().removeprefix('OROM_BLENDER_NUMPY_OK '))
        self.assertEqual(row['blender'], fake_bpy.app.version_string)
        self.assertEqual(row['numpy'], fake_numpy.__version__)
        self.assertEqual(row['numpy_file'], fake_numpy.__file__)
        self.assertTrue(row['python'])

    def test_every_stage_and_always_failure_artifact_are_present_without_fixedfps(self):
        for command in ('--stage composition', '--stage native --attempt actions-native',
                        '--stage calibration --attempt actions-calibration', '--stage render --attempt actions-render',
                        '--stage night-stars', '--stage night-deband', '--stage profile --attempt actions-profile', '--stage summary'):
            self.assertEqual(self.source.count(command), 1, command)
        self.assertNotIn('--fixed-fps', self.source)
        upload = self.workflow['jobs']['verify-water-air']['steps'][-1]
        self.assertEqual(upload['if'], 'always()')
        self.assertEqual(upload['with']['name'], 'orom-water-air-verification')
        self.assertEqual(upload['with']['compression-level'], 0)
        self.assertEqual(upload['with']['retention-days'], 1)


class SourceAdmissionTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='water-actions-git-')
        self.root = Path(self.tmp.name)
        self.git('init', '-q'); self.git('config', 'user.name', 'Synthetic verification fixture')
        self.git('config', 'user.email', 'fixture@example.invalid')
        (self.root / 'project.godot').write_text('; explicit fixture, not a runnable project\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic base')
        self.base = self.git('rev-parse', 'HEAD').strip()
        self.tree = self.git('rev-parse', 'HEAD^{tree}').strip()
        for name in V.ADDITIONS:
            path = self.root / name; path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((ROOT / name).read_bytes() if name == 'tools/recovery_owned_display.py' else b'synthetic support fixture\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic support additions')
        self.head = self.git('rev-parse', 'HEAD').strip()
        self.patch_candidate = mock.patch.object(V, 'CANDIDATE', self.base)
        self.patch_tree = mock.patch.object(V, 'CANDIDATE_TREE', self.tree)
        self.patch_candidate.start(); self.patch_tree.start()

    def tearDown(self):
        self.patch_candidate.stop(); self.patch_tree.stop(); self.tmp.cleanup()

    def git(self, *args):
        return subprocess.check_output(['git', *args], cwd=self.root, text=True, stderr=subprocess.PIPE)

    def test_exact_base_and_only_five_support_files_pass(self):
        rows = V.source_inventory(self.head, self.root)
        self.assertEqual(set(rows), set(V.ADDITIONS) | {'project.godot'})

    def test_wrong_workflow_commit_and_dirty_runtime_are_rejected(self):
        with self.assertRaisesRegex(ValueError, 'HEAD differs'): V.source_inventory(self.base, self.root)
        (self.root / 'project.godot').write_text('changed runtime\n')
        with self.assertRaisesRegex(ValueError, 'not clean'): V.source_inventory(self.head, self.root)

    def test_committed_runtime_change_is_not_a_verification_exception(self):
        (self.root / 'project.godot').write_text('changed runtime\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic forbidden runtime delta')
        with self.assertRaisesRegex(ValueError, 'exactly'): V.source_inventory(self.git('rev-parse', 'HEAD').strip(), self.root)

    def test_changed_display_helper_bytes_are_rejected(self):
        with (self.root / 'tools/recovery_owned_display.py').open('a') as stream: stream.write('# unexpected\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic bad wrapper')
        with self.assertRaisesRegex(ValueError, 'display helper differs'): V.source_inventory(self.git('rev-parse', 'HEAD').strip(), self.root)

    def test_renamed_modified_or_missing_support_path_is_rejected(self):
        good = {name: 'A' for name in V.ADDITIONS}
        for kind in ('missing', 'changed', 'extra'):
            rows = good.copy()
            if kind == 'missing': rows.pop(next(iter(rows)))
            elif kind == 'changed': rows[next(iter(rows))] = 'M'
            else: rows['game/main.gd'] = 'M'
            with self.subTest(kind=kind), self.assertRaises(ValueError): V.checked_source_delta(rows)


class EvidenceAdmissionTests(unittest.TestCase):
    def test_original_check_floor_requires_every_additional_check_true(self):
        good = {'passed': True, 'checks': [{'passed': True}] * 49}
        V.check_rows(good, 42, allow_additional=True)
        for value in ({'passed': True, 'checks': [{'passed': True}] * 41},
                      {'passed': True, 'checks': [{'passed': True}] * 48 + [{'passed': False}]},
                      {'passed': True, 'checks': [{'passed': 1}] * 49}):
            with self.assertRaises(ValueError): V.check_rows(value, 42, allow_additional=True)

    def test_original_display_bounds_real_command_and_reaped_processes_are_required(self):
        argv = ['synthetic engine', '--script', 'synthetic.gd']
        good = {'passed': True, 'child_exit_code': 0, 'wrapper_exit_code': 0, 'command': argv,
                'timeout_seconds': 600, 'startup_timeout_seconds': 15, 'wrapper_sha256': V.DISPLAY_SHA,
                'authority_removed': True, 'child_cleanup': {'reaped': True}, 'server_cleanup': {'reaped': True}}
        V.check_display(good, argv)
        for field, value in (('timeout_seconds', 601), ('startup_timeout_seconds', 30), ('child_exit_code', 139),
                             ('command', argv + ['--fixed-fps', '60']), ('authority_removed', False),
                             ('child_cleanup', {'reaped': False}), ('server_cleanup', {'reaped': False})):
            bad = copy.deepcopy(good); bad[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError): V.check_display(bad, argv)

    def test_exact_historical_night_engine_arguments_have_no_artificial_cadence(self):
        for stage in V.NIGHTS:
            args = V.night_command(stage, '/explicit/pinned/godot')
            self.assertNotIn('--fixed-fps', args); self.assertNotIn('--write-movie', args)
            self.assertEqual(args[args.index('--resolution') + 1], '1280x720')
            self.assertEqual('--verbose' in args, stage == 'night-stars')
            self.assertEqual('--display-driver' in args, stage == 'night-stars')

    def test_native_output_traversal_symlink_and_missing_file_fail(self):
        with tempfile.TemporaryDirectory(prefix='water-actions-output-') as temp:
            root = Path(temp); (root / 'build').mkdir()
            (root / 'outside.png').write_bytes(b'fixture'); (root / 'build/link.png').symlink_to(root / 'outside.png')
            for name in ('res://build/../outside.png', 'res://build/link.png', 'res://build/missing.png', '/etc/passwd'):
                with self.subTest(name=name), self.assertRaises(ValueError): V.output_path(name, root)

    def test_native_report_declared_inventory_cannot_be_empty_or_duplicated(self):
        with tempfile.TemporaryDirectory(prefix='water-actions-sources-') as temp:
            root = Path(temp); path = root / 'qa.gd'
            for value in ('const SOURCES := []\n', 'const SOURCES := ["a", "a"]\n', 'no inventory\n'):
                path.write_text(value)
                with self.assertRaises(ValueError): V.declared_sources('qa.gd', root)

    def test_raw_engine_and_resource_failures_are_not_summary_booleans(self):
        for line in ('ERROR: native failed', 'SCRIPT ERROR: invalid type', 'SHADER ERROR: undeclared identifier',
                     'WARNING: ObjectDB instances leaked at exit', 'ERROR: 6 resources still in use at exit', 'Segmentation fault'):
            self.assertIsNotNone(V.ERRORS.search(line), line)


if __name__ == '__main__': unittest.main()
