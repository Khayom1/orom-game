"""Completion regressions for the native launcher; no engine or decoder runs.

AVI probe shapes and footer text preserve the relevant candidate03/candidate04
observations. Reports are small temporary fixtures, never historical evidence.
"""
from copy import deepcopy
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import fauna_quality_render as launcher


FINAL_PROBE = {
    'returncode': 0, 'stderr': '', 'data': {'streams': [
        {'codec_type': 'video', 'codec_name': 'mjpeg', 'r_frame_rate': '15/1',
         'avg_frame_rate': '15/1', 'duration': '26.800000', 'nb_frames': '402'},
        {'codec_type': 'audio', 'codec_name': 'pcm_s16le', 'r_frame_rate': '0/0',
         'avg_frame_rate': '0/0', 'nb_frames': '1286400'},
    ]},
}
INTERRUPTED_PROBE = {
    'returncode': 0, 'stderr': '', 'data': {'streams': [
        {'codec_type': 'video', 'codec_name': 'mjpeg', 'r_frame_rate': '15/1',
         'avg_frame_rate': '15/1', 'duration': '0.000000'},
        {'codec_type': 'audio', 'codec_name': 'pcm_s16le', 'r_frame_rate': '0/0',
         'avg_frame_rate': '0/0'},
    ]},
}
START = 'Movie Maker mode enabled, recording movie in 1280×720 @ 15 FPS...'
FOOTER = '402 frames at 15 FPS (movie length: 00:00:26:12), recorded in 00:03:35 (12% of real-time speed).'
LAUNCH_SHA = 'a' * 64


class FaunaQualityLauncherTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.report = self.root / 'capture.json'
        self.progress = self.root / 'capture-progress.json'
        self.movie = str(self.root / 'capture.avi')
        self.report_data = {'passed': True, 'complete': True, 'launch_sha256': LAUNCH_SHA}
        self.write_report(self.report_data)
        self.log = '\n'.join([START, 'OROM_FAUNA_QUALITY_CAPTURE_OK',
                              'Done recording movie at path: ' + self.movie, FOOTER])

    def write_report(self, payload):
        self.report.write_text(json.dumps(payload) + '\n')
        # The original completed checkpoint contract has no writer receipt.
        self.progress.write_text(json.dumps({'complete': True, 'passed': True,
                                              'sha256': launcher.sha(self.report)}))

    def evaluate(self, **changes):
        args = dict(mode='capture', preflight=False, movie=self.movie,
                    probe=deepcopy(FINAL_PROBE), report_path=self.report,
                    launch_sha256=LAUNCH_SHA, log=self.log, returncode=0,
                    source_unchanged=True, engine_unchanged=True)
        args.update(changes)
        return launcher.evaluate_result(**args)

    def test_finalized_capture_with_legacy_completed_checkpoint_passes(self):
        result = self.evaluate()
        self.assertTrue(result['passed'])
        self.assertTrue(result['movie_header_15_fps_with_audio'])
        self.assertTrue(result['movie_finalized'])
        self.assertTrue(result['complete_progress']['valid'])

    def test_interrupted_candidate04_shape_never_passes_from_headers(self):
        self.report.write_bytes(b'')
        for returncode in (247, 0):
            with self.subTest(returncode=returncode):
                result = self.evaluate(probe=deepcopy(INTERRUPTED_PROBE),
                                       log=START, returncode=returncode)
                self.assertTrue(result['movie_header_15_fps_with_audio'])
                self.assertFalse(result['movie_finalized'])
                self.assertFalse(result['final_report']['parsed'])
                self.assertFalse(result['exact_success_marker'])
                self.assertFalse(result['passed'])

    def test_finalized_failed_capture_report_is_not_success(self):
        self.write_report({**self.report_data, 'passed': False})
        result = self.evaluate(log=self.log.replace('CAPTURE_OK', 'CAPTURE_FAILED'))
        self.assertTrue(result['movie_finalized'])
        self.assertFalse(result['final_report']['valid'])
        self.assertFalse(result['passed'])

    def test_missing_empty_malformed_nonobject_reports_fail_closed(self):
        for content in (None, b'', b'{"passed": true,', b'[]', b'null'):
            with self.subTest(content=content):
                if content is None:
                    self.report.unlink(missing_ok=True)
                else:
                    self.report.write_bytes(content)
                result = self.evaluate()
                self.assertFalse(result['final_report']['parsed'])
                self.assertFalse(result['passed'])

    def test_report_requires_literal_true_completion_and_launch_binding(self):
        for changed in ({'passed': 1}, {'passed': 'true'}, {'complete': False},
                        {'complete': 1}, {'launch_sha256': 'b' * 64},
                        {'preflight_only': True}):
            with self.subTest(changed=changed):
                self.write_report({**self.report_data, **changed})
                result = self.evaluate()
                self.assertFalse(result['final_report']['valid'])
                self.assertFalse(result['passed'])

    def test_exact_mode_marker_required_and_conflicting_markers_rejected(self):
        for replacement in ('', 'prefix OROM_FAUNA_QUALITY_CAPTURE_OK',
                            'OROM_FAUNA_QUALITY_CAPTURE_OK suffix',
                            'OROM_FAUNA_QUALITY_PROFILE_OK',
                            'OROM_FAUNA_QUALITY_PREFLIGHT_OK',
                            'OROM_FAUNA_QUALITY_CAPTURE_OK\nOROM_FAUNA_QUALITY_CAPTURE_OK',
                            'OROM_FAUNA_QUALITY_CAPTURE_OK\nOROM_FAUNA_QUALITY_CAPTURE_FAILED'):
            with self.subTest(replacement=replacement):
                result = self.evaluate(log=self.log.replace('OROM_FAUNA_QUALITY_CAPTURE_OK', replacement))
                self.assertFalse(result['exact_success_marker'])
                self.assertFalse(result['passed'])

    def test_completed_progress_must_bind_the_actual_report_bytes(self):
        original = json.loads(self.progress.read_text())
        for changed in ({'complete': False}, {'passed': False}, {'complete': 1},
                        {'sha256': '0' * 64}):
            with self.subTest(changed=changed):
                self.progress.write_text(json.dumps({**original, **changed}))
                self.assertFalse(self.evaluate()['passed'])
        self.progress.unlink()
        self.assertFalse(self.evaluate()['passed'])
        self.progress.write_text('{')
        self.assertFalse(self.evaluate()['passed'])
        self.progress.write_text(json.dumps({**original, 'writer_receipt': {'okay': True}}))
        self.assertTrue(self.evaluate()['passed'])

    def test_positive_finalized_video_and_audio_counts_required(self):
        for stream, key, value in ((0, 'nb_frames', None), (0, 'nb_frames', '0'),
                                   (0, 'nb_frames', 'N/A'), (0, 'duration', '0.000000'),
                                   (0, 'duration', 'nan'), (0, 'duration', 'inf'),
                                   (0, 'duration', '-1'), (1, 'nb_frames', None)):
            with self.subTest(stream=stream, key=key, value=value):
                probe = deepcopy(FINAL_PROBE)
                probe['data']['streams'][stream][key] = value
                result = self.evaluate(probe=probe)
                self.assertTrue(result['movie_header_15_fps_with_audio'])
                self.assertFalse(result['movie_finalized'])
                self.assertFalse(result['passed'])

    def test_movie_footer_must_finish_the_same_movie_with_matching_count(self):
        for log in (self.log.replace(FOOTER, ''),
                    self.log.replace(self.movie, '/wrong/movie.avi'),
                    self.log.replace('402 frames at', '401 frames at'),
                    self.log.replace('402 frames at 15 FPS', '402 frames at 30 FPS'),
                    '\n'.join([START, FOOTER, 'OROM_FAUNA_QUALITY_CAPTURE_OK',
                               'Done recording movie at path: ' + self.movie])):
            with self.subTest(log=log):
                result = self.evaluate(log=log)
                self.assertTrue(result['movie_header_15_fps_with_audio'])
                self.assertFalse(result['movie_finalized'])
                self.assertFalse(result['passed'])

    def test_bad_probe_shapes_and_rates_fail_closed(self):
        for probe in (None, {'returncode': 1}, {'returncode': 0, 'data': None},
                      {'returncode': 0, 'data': {'streams': None}},
                      {'returncode': 0, 'data': {'streams': [None, 1]}}):
            with self.subTest(probe=probe):
                self.assertFalse(self.evaluate(probe=probe)['passed'])
        for rate in ('0/0', 'N/A', '30/1', None):
            with self.subTest(rate=rate):
                probe = deepcopy(FINAL_PROBE)
                probe['data']['streams'][0]['r_frame_rate'] = rate
                self.assertFalse(self.evaluate(probe=probe)['passed'])

    def test_actual_profile_contract_needs_report_marker_without_movie_progress(self):
        self.progress.unlink()
        args = dict(mode='profile', movie='', probe=None, log='OROM_FAUNA_QUALITY_PROFILE_OK')
        result = self.evaluate(**args)
        self.assertTrue(result['passed'])
        self.assertIsNone(result['movie_finalized'])
        self.assertIsNone(result['complete_progress'])
        self.write_report({**self.report_data, 'complete': False})
        self.assertFalse(self.evaluate(**args)['passed'])
        self.write_report(self.report_data)
        self.assertFalse(self.evaluate(**{**args, 'log': ''})['passed'])

    def test_declared_preflight_retains_its_own_contract_for_both_modes(self):
        self.write_report({'passed': True, 'preflight_only': True, 'launch_sha256': LAUNCH_SHA})
        self.progress.unlink()
        for mode in ('capture', 'profile'):
            with self.subTest(mode=mode):
                log = (self.log.replace('CAPTURE_OK', 'PREFLIGHT_OK') if mode == 'capture'
                       else 'OROM_FAUNA_QUALITY_PREFLIGHT_OK')
                args = dict(mode=mode, preflight=True, log=log)
                result = self.evaluate(**args)
                self.assertTrue(result['passed'])
                self.assertIsNone(result['complete_progress'])
                self.assertFalse(self.evaluate(**{**args, 'preflight': False})['passed'])
        self.assertFalse(self.evaluate(preflight=True, probe=INTERRUPTED_PROBE,
                                       log=self.log.replace('CAPTURE_OK', 'PREFLIGHT_OK'))['passed'])

    def test_original_exit_source_engine_and_native_error_gates_are_retained(self):
        for changed in ({'returncode': 1}, {'source_unchanged': False}, {'engine_unchanged': False}):
            with self.subTest(changed=changed):
                self.assertTrue(self.evaluate(**changed)['completion_proof_valid'])
                self.assertFalse(self.evaluate(**changed)['passed'])
        for error in ('ERROR: failure', 'SCRIPT ERROR: failure',
                      'WARNING: ObjectDB instances leaked at exit',
                      'ERROR: 1 RID allocations of type X'):
            with self.subTest(error=error):
                result = self.evaluate(log=self.log + '\n' + error)
                self.assertTrue(result['completion_proof_valid'])
                self.assertFalse(result['passed'])

    def test_json_helper_is_hashed_only_for_capture_when_present(self):
        with patch.object(launcher, 'ROOT', self.root):
            self.assertNotIn('qa/fauna_quality_json.gd', launcher.launch_sources('capture'))
            (self.root / 'qa').mkdir()
            (self.root / 'qa/fauna_quality_json.gd').write_text('extends RefCounted\n')
            self.assertIn('qa/fauna_quality_json.gd', launcher.launch_sources('capture'))
            self.assertNotIn('qa/fauna_quality_json.gd', launcher.launch_sources('profile'))


if __name__ == '__main__':
    unittest.main()
