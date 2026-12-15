"""Synthetic admission/process fixtures; no Godot, display or renderer runs."""
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import shlex
import subprocess
import tempfile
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
        self.assertEqual(self.workflow['permissions'], {'contents': 'read', 'actions': 'read'})
        self.assertEqual(job['timeout-minutes'], 65)
        self.assertNotIn('self-hosted', self.source)
        self.assertNotIn('--export', self.source)
        self.assertNotIn('workflow_dispatch', self.workflow['on'])

    def test_normal_build_exclusion_precedes_import_and_original_asset_check_is_kept(self):
        self.assertLess(self.source.index('touch build/.gdignore'), self.source.index('--editor --import'))
        self.assertIn('python tools/rural_assets.py --check', self.source)
        self.assertNotIn('python tools/rural_assets.py\n', self.source)
        self.assertNotIn('cache/save', self.source)

    def test_raw_restore_has_scoped_read_token_and_bounded_https_download(self):
        steps = self.workflow['jobs']['verify-water-air']['steps']
        step = next(s for s in steps if 'restore_verified_raw_assets.py --repo' in s.get('run', ''))
        self.assertEqual(step['env'], {'GH_TOKEN': '${{ github.token }}'})
        self.assertNotIn('GH_TOKEN', self.workflow['jobs']['verify-water-air']['env'])
        line = next(row for row in step['run'].splitlines() if 'timeout --signal=TERM' in row)
        args = shlex.split(line)
        self.assertEqual(args[:5], ['timeout', '--signal=TERM', '--kill-after=5', '180', 'curl'])
        self.assertEqual(args[args.index('--proto') + 1], '=https')
        self.assertEqual(args[args.index('--proto-redir') + 1], '=https')
        self.assertEqual(args[args.index('--max-filesize') + 1], '100663296')
        self.assertNotIn('--location-trusted', self.source)
        self.assertNotIn('--insecure', self.source)
        self.assertNotIn('set -x', step['run'])
        self.assertIn('$api/actions/artifacts/16884718147/zip', line)
        self.assertIn('$api/actions/runs/49544759209', step['run'])
        for name in ('provider-artifact-before.json', 'provider-artifact-after.json', 'provider-run.json'):
            self.assertIn(name, step['run'])

    def test_raw_only_preparation_cannot_run_converters_or_restore_old_import_caches(self):
        for forbidden in ('actions/cache', 'python tools/fetch_', 'python tools/generate_audio.py',
                          'blender --', 'python3-numpy', 'numpy==', 'scipy=='):
            self.assertNotIn(forbidden, self.source)
        self.assertLess(self.source.index('restore_verified_raw_assets.py --repo'), self.source.index('--editor --import'))
        self.assertIn('OROM_VERIFIED_RAW_ASSETS_OK', self.source)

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
            pinned = {'tools/recovery_owned_display.py', 'tools/restore_verified_raw_assets.py', 'tests/test_verified_raw_assets.py'}
            path.write_bytes((ROOT / name).read_bytes() if name in pinned else b'synthetic support fixture\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic support additions')
        self.head = self.git('rev-parse', 'HEAD').strip()
        self.patch_candidate = mock.patch.object(V, 'CANDIDATE', self.base)
        self.patch_tree = mock.patch.object(V, 'CANDIDATE_TREE', self.tree)
        self.patch_candidate.start(); self.patch_tree.start()

    def tearDown(self):
        self.patch_candidate.stop(); self.patch_tree.stop(); self.tmp.cleanup()

    def git(self, *args):
        return subprocess.check_output(['git', *args], cwd=self.root, text=True, stderr=subprocess.PIPE)

    def test_exact_base_and_only_seven_support_files_pass(self):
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

    def test_changed_raw_restoration_helper_is_not_an_allowed_verification_delta(self):
        with (self.root / 'tools/restore_verified_raw_assets.py').open('a') as stream: stream.write('# unexpected\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic changed raw helper')
        with self.assertRaisesRegex(ValueError, 'raw-restoration helper/tests differ'):
            V.source_inventory(self.git('rev-parse', 'HEAD').strip(), self.root)

    def test_renamed_modified_or_missing_support_path_is_rejected(self):
        good = {name: 'A' for name in V.ADDITIONS}
        for kind in ('missing', 'changed', 'extra'):
            rows = good.copy()
            if kind == 'missing': rows.pop(next(iter(rows)))
            elif kind == 'changed': rows[next(iter(rows))] = 'M'
            else: rows['game/main.gd'] = 'M'
            with self.subTest(kind=kind), self.assertRaises(ValueError): V.checked_source_delta(rows)


class RawRestorationAdmissionTests(unittest.TestCase):
    """Small explicit synthetic source/ZIP inventory, never the real94 assets."""
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='water-raw-admission-')
        self.root = Path(self.tmp.name); self.folder = self.root / 'build/water-air-verification/raw-assets'
        self.folder.mkdir(parents=True); (self.root / 'assets').mkdir()
        (self.root / 'assets/raw.bin').write_bytes(b'x')
        self.row = {'bytes': 1, 'sha256': hashlib.sha256(b'x').hexdigest()}
        self.sources = {'assets/tracked.txt': dict(self.row, git_blob='explicit synthetic blob', mode='100644')}
        self.prepared = {'assets/raw.bin': self.row['sha256']}
        self.commit = 'a' * 40
        self.members = {'raw.bin': self.row, 'tracked.txt': self.row, 'raw.bin.import': self.row}
        self.counts = {'raw': 1, 'tracked_identical': 1, 'skipped_import_sidecar': 1}
        self.receipt = {'passed': True, 'source_unchanged': True, 'helper_unchanged': True,
            'checkout_commit': self.commit, 'helper_sha256': V.RAW_RESTORE_SHA, 'counts': self.counts,
            'artifact_id': 16884718147, 'original_run_id': 49544759209,
            'original_source_commit': '1cefb799ad4b6519b02ead0aded31d546c5cdf31'}
        for name, value in {'receipt.json': self.receipt, 'source-before.json': self.sources,
                            'source-after.json': self.sources, 'original-members.json': self.members,
                            'raw-inputs.json': {'assets/raw.bin': self.row}}.items(): self.write(name, value)
        digest = hashlib.sha256(json.dumps(self.members, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
        self.patches = [mock.patch.object(V, 'RAW_MEMBERS_SHA', digest), mock.patch.object(V, 'RAW_COUNTS', self.counts)]
        for patch in self.patches: patch.start()

    def tearDown(self):
        for patch in self.patches: patch.stop()
        self.tmp.cleanup()

    def write(self, name, value):
        (self.folder / name).write_text(json.dumps(value))

    def check(self):
        return V.raw_restoration_proof(self.commit, self.sources, self.prepared, self.root)

    def test_exact_source_member_subset_and_current_raw_bytes_are_required(self):
        self.assertEqual(self.check()['counts'], self.counts)
        (self.root / 'assets/raw.bin').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'raw input changed'): self.check()

    def test_failed_wrong_source_and_changed_helper_receipts_cannot_be_admitted(self):
        for key, value in (('passed', False), ('helper_unchanged', False), ('source_unchanged', False),
                           ('checkout_commit', 'b' * 40), ('original_run_id', 1), ('helper_sha256', '0' * 64)):
            with self.subTest(key=key):
                self.write('receipt.json', dict(self.receipt, **{key: value}))
                with self.assertRaisesRegex(ValueError, 'receipt is not accepted'): self.check()
        self.write('receipt.json', self.receipt)

    def test_tracked_source_cannot_change_between_restore_and_admission(self):
        self.write('source-after.json', {})
        with self.assertRaisesRegex(ValueError, 'Tracked source differs'): self.check()

    def test_rewritten_member_hash_or_raw_map_is_not_an_original_input(self):
        self.write('original-members.json', dict(self.members, extra=self.row))
        with self.assertRaisesRegex(ValueError, 'member inventory differs'): self.check()
        self.write('original-members.json', self.members)
        self.write('raw-inputs.json', {})
        with self.assertRaisesRegex(ValueError, 'exact missing original subset'): self.check()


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
