"""Focused FAUNA-05 launch/evidence regressions; no Godot or asset decoding.

Small temporary JSON/remap fixtures are deliberately synthetic. The one actual
child process is this Python interpreter sleeping in its own process group,
used only to exercise bounded reap/release. Historical evidence is never read
or modified, and no engine/native fixture is started by these tests.
"""
from copy import deepcopy
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import fauna_quality_surface_verify as controller
import fauna_quality_surface_cache as cache
import fauna_quality_surface_render as controls

ROOT = Path(__file__).resolve().parents[1]
SOURCE = '1' * 40
ENGINE_SHA = '2' * 64


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def sha(path):
    return digest(Path(path).read_bytes())


class HerdControllerTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='orom-herd-controller-test-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.repo = self.root / 'repo'
        self.repo.mkdir()
        self.engine = self.root / 'unused-engine-path'
        self.output = self.root / 'synthetic-run'
        self.output.mkdir()
        self.launch = self.output / 'launch.json'
        self.report = self.output / 'report.json'
        self.progress = self.output / 'progress.json'

    def evidence(self, gate='herd-spacing'):
        command, bound, marker, outputs = controller.herd_gate(
            self.repo, self.engine, gate, self.output.name, SOURCE, self.launch)
        item = controller.HERD_GATES[gate]
        sources = {name: digest(name.encode()) for name in (item['script'], *item['sources'])}
        self.plan = {'gate': gate, 'run_tag': self.output.name, 'source_commit': SOURCE,
                     'fixture_script': 'res://' + item['script'], 'timing_mode': item['timing'],
                     'report_path': 'res://' + outputs[0], 'progress_path': 'res://' + outputs[1],
                     'native_argv': command, 'native_timeout_seconds': bound,
                     'engine_sha256': ENGINE_SHA, 'source_hashes': sources,
                     'output_dir': str(self.output)}
        self.launch.write_text(json.dumps(self.plan) + '\n')
        self.launch_sha = sha(self.launch)
        identity = {key: self.plan[key] for key in ('gate', 'run_tag', 'source_commit', 'fixture_script')}
        identity.update(launch_manifest_path=str(self.launch), launch_manifest_sha256=self.launch_sha)
        self.data = {**identity, 'complete': True, 'passed': True, 'failed': 0,
                     'checks': [{'test': 'synthetic completed row', 'passed': True}],
                     'engine_sha256': ENGINE_SHA, 'source_before': sources, 'source_after': sources.copy()}
        self.checkpoint = {**identity, 'complete': True, 'passed': True, 'failed': 0}
        self.write()
        return command, bound, marker, outputs

    def write(self):
        self.report.write_text(json.dumps(self.data) + '\n')
        self.progress.write_text(json.dumps({**self.checkpoint, 'sha256': sha(self.report)}) + '\n')

    def proof(self):
        return controller.herd_report_proof(self.report, self.progress, self.plan,
                                            self.launch, self.launch_sha, digest)

    def test_original_ten_gate_commands_bounds_and_aggregates_are_retained(self):
        expected = {'fauna': (150, None), 'world': (150, None), 'motion': (90, '60'),
                    'flee': (90, '24'), 'turn': (90, '15'), 'recovery': (90, '60'),
                    'behavior': (90, '60'), 'lifecycle': (90, '60'),
                    'audio': (120, None), 'session-save': (150, None)}
        self.assertEqual(tuple(expected), controller.GATES)
        for gate, (seconds, fixed) in expected.items():
            with self.subTest(gate=gate):
                command, bound, marker, outputs = controller.original_gate(
                    ROOT / 'tools/fauna_quality_verify.py', self.repo, self.engine, gate)
                self.assertEqual(bound, seconds)
                self.assertEqual(command[:5], [str(self.engine), '--headless', '--path', str(self.repo), '--script'])
                self.assertEqual(len(outputs), 1)
                self.assertNotIn('--fauna-quality-launch', ' '.join(command))
                if fixed is None:
                    self.assertNotIn('--fixed-fps', command)
                else:
                    self.assertEqual(command[-2:], ['--fixed-fps', fixed])
                self.report.write_text(json.dumps({'checks': [{'passed': True}],
                                                   'failed': 0, 'passed': True}))
                self.assertTrue(controller.report_proof(self.report, gate, digest)['passed'])
                self.report.write_text(json.dumps({'checks': [{'passed': False}],
                                                   'failed': 0, 'passed': True}))
                self.assertFalse(controller.report_proof(self.report, gate, digest)['passed'])
                self.assertTrue(marker.startswith('OROM_'))

    def test_two_modes_have_exact_distinct_flags_bounds_and_tagged_outputs(self):
        for gate, timing, seconds in [('herd-spacing', '--fixed-fps', 125),
                                     ('herd-vehicle', '--max-fps', 150)]:
            with self.subTest(gate=gate):
                command, bound, _marker, outputs = self.evidence(gate)
                self.assertEqual(bound, seconds)
                self.assertEqual(command[:8], [str(self.engine), '--headless', '--path', str(self.repo),
                    '--script', self.plan['fixture_script'], timing, '60'])
                self.assertEqual(command[8:], ['--', '--fauna-quality-run=synthetic-run',
                    '--fauna-quality-source=' + SOURCE, '--fauna-quality-launch=' + str(self.launch)])
                self.assertEqual(len(set(outputs)), 4)
                self.assertTrue(all('synthetic-run' in name and name.startswith('build/') for name in outputs))
                self.assertNotIn('--write-movie', command)
                self.assertNotIn('--rendering-method', command)
                self.assertNotIn('--max-fps' if timing == '--fixed-fps' else '--fixed-fps', command)
                self.assertTrue(self.proof()['passed'])
        for gate, run, source in [('fauna', 'new', SOURCE), ('herd-spacing', '../old', SOURCE),
                                  ('herd-vehicle', 'new --fixed-fps=60', SOURCE),
                                  ('herd-vehicle', 'new', SOURCE[:-1])]:
            with self.subTest(gate=gate, run=run, source=source), self.assertRaises(ValueError):
                controller.herd_gate(self.repo, self.engine, gate, run, source, self.launch)

    def test_slot_must_cover_full_child_bound_and_existing_margin_without_waiting(self):
        now = datetime.now(timezone.utc)
        for seconds in (160, 185):
            with self.subTest(seconds=seconds):
                controller.check_slot(now, now + timedelta(seconds=seconds + 1), seconds, True)
                with self.assertRaises(ValueError):
                    controller.check_slot(now, now + timedelta(seconds=seconds - 1), seconds, True)
                with self.assertRaises(ValueError):
                    controller.check_slot(now + timedelta(seconds=10), now + timedelta(seconds=seconds + 11), seconds, False)

    def test_fresh_paths_refuse_reports_partial_files_directories_and_dangling_links(self):
        paths = [self.root / name for name in ('result.json', 'progress.json', 'result.json.part', 'progress.json.part')]
        controller.fresh_herd_outputs(paths)
        for path in paths:
            with self.subTest(path=path.name):
                path.write_bytes(b'previous evidence must survive')
                with self.assertRaises(ValueError):
                    controller.fresh_herd_outputs(paths)
                self.assertEqual(path.read_bytes(), b'previous evidence must survive')
                path.unlink()
        paths[0].mkdir()
        with self.assertRaises(ValueError):
            controller.fresh_herd_outputs(paths)
        paths[0].rmdir()
        paths[1].symlink_to(self.root / 'absent')
        with self.assertRaises(ValueError):
            controller.fresh_herd_outputs(paths)

    def test_literal_completion_checks_failure_count_and_identity_are_required(self):
        self.evidence()
        valid = deepcopy(self.data)
        changes = ({'complete': False}, {'complete': 1}, {'passed': 1}, {'failed': False},
                   {'failed': 1}, {'checks': []}, {'checks': [None]},
                   {'checks': [{'passed': 1}]}, {'checks': [{'passed': False}]},
                   {'run_tag': 'old'}, {'source_commit': '3' * 40}, {'gate': 'herd-vehicle'},
                   {'fixture_script': 'res://qa/rural_fauna_test.gd'},
                   {'launch_manifest_path': '/other/launch.json'},
                   {'launch_manifest_sha256': '0' * 64}, {'engine_sha256': '0' * 64})
        for changed in changes:
            with self.subTest(changed=changed):
                self.data = {**deepcopy(valid), **changed}; self.write()
                self.assertFalse(self.proof()['passed'])

    def test_source_maps_must_be_complete_equal_and_bound_to_actual_launch_inputs(self):
        self.evidence('herd-vehicle')
        valid = deepcopy(self.data)
        self.data['source_before'] = {'res://' + name: value for name, value in valid['source_before'].items()}
        self.write()
        self.assertTrue(self.proof()['passed'])
        mutations = []
        for mandatory in ('qa/fauna_quality_herd_launch.gd', 'qa/fauna_quality_herd_decision_probe.gd'):
            omitted = deepcopy(valid); omitted['source_before'].pop(mandatory)
            omitted['source_after'] = omitted['source_before'].copy(); mutations.append(omitted)
        changed = deepcopy(valid); changed['source_after']['game/rural_goat.gd'] = 'a' * 64; mutations.append(changed)
        changed_both = deepcopy(valid)
        for key in ('source_before', 'source_after'):
            changed_both[key]['game/rural_goat.gd'] = 'a' * 64
        mutations.append(changed_both)
        alias = deepcopy(valid); alias['source_before']['res://game/rural_goat.gd'] = alias['source_before']['game/rural_goat.gd']; mutations.append(alias)
        outside = deepcopy(valid); outside['source_before']['../outside'] = 'a' * 64; mutations.append(outside)
        for index, document in enumerate(mutations):
            with self.subTest(index=index):
                self.data = document; self.write()
                self.assertFalse(self.proof()['passed'])

    def test_progress_and_exact_launch_bytes_must_bind_the_final_report(self):
        self.evidence()
        valid_progress = json.loads(self.progress.read_text())
        for changed in ({'complete': False}, {'passed': False}, {'failed': False},
                        {'sha256': '0' * 64}, {'run_tag': 'old'}, {'launch_manifest_sha256': '0' * 64}):
            with self.subTest(changed=changed):
                self.progress.write_text(json.dumps({**valid_progress, **changed}))
                self.assertFalse(self.proof()['passed'])
        self.write()
        self.launch.write_text(json.dumps(self.plan) + '\n\n')
        self.assertFalse(self.proof()['passed'])
        self.evidence()
        self.plan['native_argv'].insert(1, '--write-movie')
        self.assertFalse(self.proof()['passed'])

    def test_empty_malformed_truncated_and_symlink_evidence_fail_closed(self):
        self.evidence()
        for raw in (b'', b'null', b'[]', b'{"passed": true,', b'\xff'):
            with self.subTest(raw=raw):
                self.report.write_bytes(raw)
                self.assertFalse(self.proof()['passed'])
        self.write()
        self.progress.unlink()
        self.assertFalse(self.proof()['passed'])
        self.progress.symlink_to(self.report)
        self.assertFalse(self.proof()['passed'])

    def test_status_marker_is_unique_exact_and_matches_report_check_count(self):
        _command, _bound, marker, _outputs = self.evidence()
        expected = marker + ' checks=74 failures=0 report=' + self.plan['report_path']
        self.assertTrue(controller.herd_marker('PASS ordinary check\n' + expected + '\n', marker, self.plan['report_path'], 74))
        for log in ('', 'prefix ' + expected, expected + ' suffix', expected + '\n' + expected,
                    expected.replace('checks=74', 'checks=73'),
                    expected + '\nOROM_FAUNA_QUALITY_HERD_SPACING_FAILED',
                    expected + '\nOROM_FAUNA_QUALITY_HERD_VEHICLE_OK'):
            with self.subTest(log=log):
                self.assertFalse(controller.herd_marker(log, marker, self.plan['report_path'], 74))

    def test_suv_cache_input_paths_are_scoped_existing_read_only_files(self):
        source = self.repo / 'assets/vehicles/sarband_4x4.glb'
        source.parent.mkdir(parents=True)
        source.write_bytes(b'synthetic raw source, not a GLB')
        remap = Path(str(source) + '.import')
        scene = self.repo / ('.godot/imported/sarband_4x4.glb-' + 'a' * 32 + '.scn')
        scene.parent.mkdir(parents=True)
        scene.write_bytes(b'synthetic, not a Godot resource')
        metadata = ('source_md5="' + hashlib.md5(source.read_bytes()).hexdigest()
                    + '"\ndest_md5="' + hashlib.md5(scene.read_bytes()).hexdigest() + '"\n')
        scene.with_suffix('.md5').write_text(metadata)
        relative = 'res://' + str(scene.relative_to(self.repo))
        text = ('[remap]\nimporter="scene"\ntype="PackedScene"\npath=' + json.dumps(relative)
                + '\n[deps]\nsource_file="res://assets/vehicles/sarband_4x4.glb"\ndest_files=[' + json.dumps(relative) + ']\n')
        remap.write_text(text)
        before = {path: path.read_bytes() for path in (remap, scene, scene.with_suffix('.md5'))}
        self.assertEqual(controller.vehicle_cache_inputs(self.repo, cache), list(before))
        self.assertEqual(before, {path: path.read_bytes() for path in before})
        for filename in (source, scene):
            original = filename.read_bytes()
            filename.write_bytes(original + b'stale')
            with self.subTest(stale=filename.name), self.assertRaises(ValueError):
                controller.vehicle_cache_inputs(self.repo, cache)
            filename.write_bytes(original)
        for invalid in ('synthetic metadata', metadata.replace('source_md5=', 'unrecognized='),
                        metadata.replace(hashlib.md5(source.read_bytes()).hexdigest(), '0' * 32),
                        metadata.replace(hashlib.md5(scene.read_bytes()).hexdigest(), 'f' * 32)):
            scene.with_suffix('.md5').write_text(invalid)
            with self.subTest(metadata=invalid), self.assertRaises(ValueError):
                controller.vehicle_cache_inputs(self.repo, cache)
        scene.with_suffix('.md5').write_text(metadata)
        remap.write_text(text.replace(relative, 'res://.godot/imported/../outside.scn'))
        with self.assertRaises(ValueError):
            controller.vehicle_cache_inputs(self.repo, cache)

    def test_empty_partial_directory_and_dangling_link_are_not_absence(self):
        outputs = ['result.json', 'progress.json', 'result.json.part', 'progress.json.part']
        self.assertTrue(controller.herd_partials_absent(self.repo, outputs, {}))
        partial = self.repo / outputs[2]
        partial.mkdir()
        self.assertFalse(controller.herd_partials_absent(self.repo, outputs, {}))
        partial.rmdir()
        partial.symlink_to(self.repo / 'absent-target')
        self.assertFalse(controller.herd_partials_absent(self.repo, outputs, {}))
        partial.unlink()
        self.assertFalse(controller.herd_partials_absent(self.repo, outputs, {outputs[2]: {}}))
        self.assertTrue(controller.herd_partials_absent(self.repo, outputs, {outputs[0]: {'some': 'report'}}))

    def test_verified_archive_keeps_new_tagged_evidence_and_refuses_prior_replacement(self):
        self.report.write_bytes(b'raw new evidence')
        target = self.root / 'archive/report.json'
        proof = controller.copy_verified(self.report, target, sha, remove=False)
        self.assertEqual(proof['.']['sha256'], sha(self.report))
        self.assertEqual(self.report.read_bytes(), target.read_bytes())
        with self.assertRaises(ValueError):
            controller.copy_verified(self.report, target, sha, remove=True)
        self.assertEqual(self.report.read_bytes(), b'raw new evidence')

    @unittest.skipUnless(os.name == 'posix' and Path('/proc').is_dir(), 'Linux process-group receipt check')
    def test_real_python_child_is_reaped_and_its_own_process_group_released(self):
        process = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'],
                                   start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            result = controller.release(process, time.monotonic(), 125, controls.group_members)
            self.assertTrue(result['released'], result)
            self.assertEqual(result['state'], 'RELEASED')
            self.assertIsNotNone(process.poll())
            self.assertFalse(controls.group_members(process.pid))
            self.assertLessEqual(result['wall_seconds'], 5.5)
        finally:
            if process.poll() is None:
                os.killpg(process.pid, signal.SIGKILL)
            process.wait(timeout=2)


if __name__ == '__main__':
    unittest.main()
