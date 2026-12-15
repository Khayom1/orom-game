"""Integrity and actual codec checks for the five committed field recordings."""
import contextlib
import io
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

import numpy as np

from tools import fetch_nature_audio as audio


class NatureAudioTests(unittest.TestCase):
    def fixture(self, folder):
        root = Path(folder)
        destination = root / 'assets/audio'
        destination.mkdir(parents=True)
        for name in ['sources.json', *audio.OUTPUTS]:
            shutil.copyfile(audio.OUT / name, destination / name)
        return root

    def change_manifest(self, root, change):
        path = root / 'assets/audio/sources.json'
        manifest = json.loads(path.read_text())
        change(manifest)
        path.write_text(json.dumps(manifest))

    def test_default_verifies_committed_bytes_without_network_or_rebuild(self):
        paths = [audio.OUT / name for name in ['sources.json', *audio.OUTPUTS]]
        before = {path.name: (path.stat().st_mtime_ns, audio.sha256(path)) for path in paths}
        with mock.patch.object(audio.urllib.request, 'urlopen', side_effect=AssertionError('default must be offline')), \
                mock.patch.object(audio, 'rebuild', side_effect=AssertionError('default must not rewrite audio')), \
                contextlib.redirect_stdout(io.StringIO()) as output:
            audio.main([])
        self.assertIn('OROM_RECORDED_AUDIO_VERIFIED', output.getvalue())
        self.assertEqual(before, {path.name: (path.stat().st_mtime_ns, audio.sha256(path)) for path in paths})

    def test_actual_ogg_decode_matches_duration_channels_and_safe_peak(self):
        manifest = audio.validate_committed()
        for item in manifest['outputs']:
            with self.subTest(recording=item['file']):
                path = audio.ROOT / item['file']
                probe = subprocess.run([
                    'ffprobe', '-v', 'error', '-show_streams', '-of', 'json', str(path),
                ], capture_output=True, check=True, timeout=30)
                streams = json.loads(probe.stdout)['streams']
                self.assertEqual(len(streams), 1)
                stream = streams[0]
                self.assertEqual(stream['codec_name'], 'vorbis')
                self.assertEqual(stream['channels'], item['channels'])
                self.assertEqual(int(stream['sample_rate']), audio.RATE)
                decoded = subprocess.run([
                    'ffmpeg', '-nostdin', '-v', 'error', '-i', str(path), '-map', '0:a:0',
                    '-c:a', 'pcm_f32le', '-f', 'f32le', '-',
                ], capture_output=True, check=True, timeout=30)
                self.assertEqual(decoded.stderr, b'')
                samples = np.frombuffer(decoded.stdout, dtype='<f4')
                self.assertGreater(samples.size, 0)
                self.assertEqual(samples.size % item['channels'], 0)
                self.assertTrue(np.isfinite(samples).all())
                seconds = samples.size / item['channels'] / audio.RATE
                self.assertAlmostEqual(seconds, item['seconds'], delta=0.02)
                peak = float(np.max(np.abs(samples)))
                self.assertGreater(peak, 0.05, 'recording must not be empty or silent')
                self.assertLess(peak, 0.98, 'Vorbis output must retain clipping headroom')

    def test_corrupt_or_missing_vendored_recording_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = self.fixture(folder)
            path = root / 'assets/audio/water_recorded.ogg'
            path.write_bytes(path.read_bytes()[:-64])
            with self.assertRaisesRegex(ValueError, 'Missing or changed committed'):
                audio.validate_committed(root)
            path.unlink()
            with self.assertRaisesRegex(ValueError, 'Missing or changed committed'):
                audio.validate_committed(root)

    def test_unrelated_generated_audio_is_not_required(self):
        with tempfile.TemporaryDirectory() as folder:
            root = self.fixture(folder)
            manifest = audio.validate_committed(root)
            self.assertEqual(len(manifest['outputs']), 5)

    def test_changed_source_provenance_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = self.fixture(folder)
            self.change_manifest(root, lambda manifest: manifest['sources']['wind'].update(author='unknown'))
            with self.assertRaisesRegex(ValueError, 'source identity/license'):
                audio.validate_committed(root)

    def test_missing_or_duplicate_recording_manifest_entry_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = self.fixture(folder)
            self.change_manifest(root, lambda manifest: manifest['outputs'].__setitem__(4, manifest['outputs'][0]))
            with self.assertRaisesRegex(ValueError, 'exactly the five'):
                audio.validate_committed(root)

    def test_decode_contract_and_modifications_are_required(self):
        with tempfile.TemporaryDirectory() as folder:
            root = self.fixture(folder)
            self.change_manifest(root, lambda manifest: manifest['outputs'][0].update(channels=1))
            with self.assertRaisesRegex(ValueError, 'format/provenance'):
                audio.validate_committed(root)
            self.change_manifest(root, lambda manifest: manifest['outputs'][0].update(channels=2, modifications=''))
            with self.assertRaisesRegex(ValueError, 'modifications must be documented'):
                audio.validate_committed(root)

    def test_explicit_rebuild_rate_limit_wait_is_bounded_and_respectful(self):
        self.assertEqual(audio.retry_delay('12', 0), 12)
        self.assertEqual(audio.retry_delay(None, 1), 10)
        with self.assertRaisesRegex(RuntimeError, 'rerun --rebuild later'):
            audio.retry_delay('120', 0)


if __name__ == '__main__':
    unittest.main()
