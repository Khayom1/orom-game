import hashlib
import importlib.util
import json
from pathlib import Path
import unittest
from unittest.mock import patch
import tempfile
import io
import subprocess

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('fetch_assets', ROOT / 'tools/fetch_assets.py')
assets = importlib.util.module_from_spec(spec)
spec.loader.exec_module(assets)

class AssetPreparationTests(unittest.TestCase):
    def test_reject_path_traversal(self):
        for path in ('../secret', '/etc/passwd', 'images/%2e%2e/token', 'a\\b'):
            with self.assertRaises(ValueError):
                assets.safe_path(path)

    def test_valid_relative_path(self):
        self.assertEqual(assets.safe_path('textures/rock%20diff.jpg'), Path('textures/rock diff.jpg'))

    def test_find_asset_format(self):
        entry = {'jpg': {'url':'https://dl.polyhaven.org/texture.jpg', 'md5':'abcd'}}
        self.assertEqual(assets.pick_format(entry, ['png','jpg']), entry['jpg'])
        with self.assertRaises(KeyError):
            assets.pick_format(entry, ['png'])

    def test_dependency_extraction(self):
        entry = {'url':'https://dl.polyhaven.org/rock.bin','md5':'abcd','size':100}
        self.assertEqual(list(assets.flatten_entries({'include': {'rock.bin': entry}})), [entry])

    def test_download_integrity(self):
        content = b'photographic-source'
        entry = {'url':'https://dl.polyhaven.org/test', 'md5':hashlib.md5(content).hexdigest(), 'size':len(content)}
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / 'asset'
            with patch.object(assets,'request',return_value=io.BytesIO(content)):
                self.assertEqual(assets.download('test', entry, target).read_bytes(), content)
            target.unlink()
            with patch.object(assets,'request',return_value=io.BytesIO(b'bad')):
                with self.assertRaises(RuntimeError):
                    assets.download('test', entry, target)
                self.assertFalse(target.exists())

    def test_audio_outputs(self):
        for name, channels, seconds in [('lake.ogg', 2, 64), ('ripple.ogg', 1, 1.45)]:
            output = subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',str(ROOT/'assets/audio'/name)])
            stream = json.loads(output)['streams'][0]
            self.assertEqual(stream['codec_name'], 'vorbis')
            self.assertEqual(stream['channels'], channels)
            self.assertAlmostEqual(float(stream['duration']), seconds, delta=0.05)

if __name__ == '__main__':
    unittest.main()
