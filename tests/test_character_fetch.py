"""Exercise the build-time animation fetch without network access."""
import hashlib
import io
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZIP_DEFLATED, ZipFile

from tools import fetch_character as fetch


class CharacterFetchTests(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.cache = Path(directory.name)
        self.enterContext(patch.object(fetch, 'CACHE', self.cache))
        self.urlopen = self.enterContext(patch.object(fetch, 'urlopen'))
        data = io.BytesIO()
        self.clips = [e for e in fetch.SOURCES['animations'] if e['file'].endswith('.glb')]
        with ZipFile(data, 'w', ZIP_DEFLATED) as archive:
            for entry in self.clips:
                archive.writestr(entry['file'], entry['skeleton'])
            archive.writestr('unused.txt', 'unused')
        self.payload = data.getvalue()
        self.urlopen.return_value = io.BytesIO(self.payload)
        url, name, _, _ = fetch.ANIMATION_ARCHIVE
        pin = (url, name, hashlib.sha256(self.payload).hexdigest(), len(self.payload))
        self.enterContext(patch.object(fetch, 'ANIMATION_ARCHIVE', pin))

    @staticmethod
    def entry(clip):
        data = clip['skeleton'].encode()
        return dict(clip, bytes=len(data), sha256=hashlib.sha256(data).hexdigest())

    def test_recovers_both_clips_and_reuses_existing_cache(self):
        first = self.entry(self.clips[0])
        target = self.cache / first['file']
        target.write_bytes(b'x' * first['bytes'])
        for clip in self.clips:
            path = fetch.animation_file(self.entry(clip))
            self.assertEqual(path.read_bytes(), clip['skeleton'].encode())
        self.assertFalse((self.cache / 'unused.txt').exists())
        (self.cache / fetch.ANIMATION_ARCHIVE[1]).unlink()
        self.assertEqual(fetch.animation_file(first), target)
        self.urlopen.assert_called_once()
        self.assertEqual(self.urlopen.call_args.args[0].full_url, fetch.ANIMATION_ARCHIVE[0])

    def test_rejects_drifted_archive_before_reading_members(self):
        for data in (self.payload + b'x', self.payload[:-1], b'x' + self.payload[1:]):
            with self.subTest(size=len(data)):
                self.urlopen.return_value = io.BytesIO(data)
                with self.assertRaisesRegex(ValueError, 'asset (size|SHA256) mismatch'):
                    fetch.animation_file(self.entry(self.clips[0]))
                self.assertEqual(list(self.cache.iterdir()), [])

    def test_rejects_member_mismatch_even_with_verified_archive(self):
        entry = self.entry(self.clips[0])
        for changes in ({'bytes': 1}, {'sha256': '0' * 64}):
            with self.subTest(changes=changes):
                with self.assertRaisesRegex(ValueError, 'asset (size|SHA256) mismatch'):
                    fetch.animation_file(dict(entry, **changes))
                self.assertFalse((self.cache / entry['file']).exists())

    def test_never_trusts_arbitrary_github_assets(self):
        url, name, digest, size = fetch.ANIMATION_ARCHIVE
        with self.assertRaisesRegex(ValueError, 'Unapproved'):
            fetch.download(url + '.other', name, digest, size)
        with self.assertRaisesRegex(ValueError, 'Unapproved'):
            fetch.download(url, name, '0' * 64, size)
        with self.assertRaisesRegex(ValueError, 'Invalid animation'):
            fetch.animation_file(dict(self.clips[0], file='../clip.glb'))
        self.urlopen.assert_not_called()
