"""Exercise the pinned animation-source fallback without network or generated art."""
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tools import fetch_character as builder


class CharacterArchiveTests(unittest.TestCase):
    def setUp(self):
        self.work = tempfile.TemporaryDirectory()
        self.addCleanup(self.work.cleanup)
        self.cache = Path(self.work.name)
        self.names = sorted(builder.ANIMATION_FILES)
        self.bytes = {name: name.encode('ascii') for name in self.names}
        self.rows = [
            {'file': name, 'bytes': len(body), 'sha256': hashlib.sha256(body).hexdigest()}
            for name, body in self.bytes.items()
        ]
        self.pin = builder.SOURCES['animation_archive']

    def release(self, entries):
        path = self.cache / self.pin['file']
        with ZipFile(path,'w') as file:
            for name, body in entries.items():
                file.writestr(name, body)
        return path

    def test_exact_two_members_installed_and_no_other_member_extracted(self):
        archive = self.release({**self.bytes, 'readme.md': b'not a runtime asset'})
        with patch.object(builder, 'CACHE', self.cache), patch.object(builder, 'download', return_value=archive) as download:
            result = builder.animation_archive_members(self.rows)
        download.assert_called_once_with(self.pin['url'], self.pin['file'], self.pin['sha256'], self.pin['bytes'])
        self.assertEqual({file: out.read_bytes() for file,out in result.items()},self.bytes)
        self.assertFalse((self.cache/'readme.md').exists())

    def test_wrong_or_missing_member_never_installs_any_glb(self):
        for altered in ({self.names[0]: self.bytes[self.names[0]]},
                        {**self.bytes, self.names[1]: b'x'*len(self.bytes[self.names[1]])},
                        {**self.bytes, self.names[1]: b'too short'}):
            with self.subTest(files=altered):
                archive = self.release(altered)
                with patch.object(builder, 'CACHE', self.cache), patch.object(builder, 'download', return_value=archive):
                    with self.assertRaises(builder.AssetMismatch):
                        builder.animation_archive_members(self.rows)
                self.assertFalse(any(self.cache.glob('*.glb')))

    def test_hash_wrong_archive_never_reaches_member_extraction(self):
        with patch.object(builder,'download',side_effect=builder.AssetMismatch('archive pin')), patch.object(builder,'ZipFile') as unzip:
            with self.assertRaises(builder.AssetMismatch):
                builder.animation_archive_members(self.rows)
        unzip.assert_not_called()

    def test_valid_primary_does_not_fetch_archive(self):
        with patch.object(builder,'download',side_effect=lambda _url,n,*_args:self.cache/n), patch.object(builder,'animation_archive_members') as backup:
            files = builder.animation_inputs(self.rows)
        self.assertEqual(set(files),set(self.names));backup.assert_not_called()

    def test_primary_pin_mismatch_uses_pinned_archive(self):
        with patch.object(builder,'download',side_effect=builder.AssetMismatch('original pin')), patch.object(builder,'animation_archive_members') as backup:
            self.assertIs(builder.animation_inputs(self.rows),backup.return_value)
        backup.assert_called_once_with(self.rows)

    def test_microsoft_raw_mismatch_uses_same_commit_and_same_pins(self):
        for key in ('run', 'run_reference'):
            with self.subTest(input=key):
                entry = builder.SOURCES['build_inputs'][key]
                expected = self.cache / entry['file']
                with patch.object(builder, 'download', side_effect=[builder.AssetMismatch('short body'), expected]) as get:
                    self.assertEqual(builder.microsoft_fbx(key), expected)
                primary, alternate = [call.args for call in get.call_args_list]
                self.assertEqual(primary[0], builder.MICROSOFT + entry['path'])
                self.assertEqual(alternate[0], builder.MICROSOFT_API[key])
                self.assertTrue(alternate[0].endswith('?ref=' + builder.SOURCES['upstream']['commit']))
                self.assertEqual(primary[1:], alternate[1:])
                self.assertEqual(alternate[1:], (entry['file'], entry['sha256'], entry['bytes']))

    def test_microsoft_fallback_rejects_wrong_pin_and_unapproved_api_paths(self):
        with patch.object(builder, 'download', side_effect=[OSError('offline'), builder.AssetMismatch('wrong ABI')]):
            with self.assertRaises(builder.AssetMismatch):
                builder.microsoft_fbx('run')
        with self.assertRaises(ValueError):
            builder.download('https://api.github.com/repos/unrelated/contents/sample.fbx', 'sample.fbx', '0' * 64)

    def test_model_release_must_supply_every_exact_model_before_caching(self):
        fake_models = self.rows
        staged = self.release(self.bytes)
        with patch.dict(builder.SOURCES, models=fake_models), patch.object(builder, 'CACHE', self.cache), patch.object(builder, 'model_archive', return_value=staged):
            paths = builder.model_archive_members(fake_models)
            self.assertEqual({name: p.read_bytes() for name, p in paths.items()}, self.bytes)

    def test_rejected_model_release_writes_no_subset(self):
        staged = self.release({**self.bytes, self.names[1]: b'bogus'})
        with patch.dict(builder.SOURCES, models=self.rows), patch.object(builder, 'CACHE', self.cache), patch.object(builder, 'model_archive', return_value=staged):
            with self.assertRaises(builder.AssetMismatch):
                builder.model_archive_members(self.rows)
        self.assertFalse(any(self.cache.glob('*.glb')))

    def test_model_pages_mismatch_uses_original_release_members(self):
        with patch.object(builder, 'download', side_effect=builder.AssetMismatch('truncated')), patch.object(builder, 'model_archive_members') as fallback:
            self.assertIs(builder.model_inputs(self.rows), fallback.return_value)
        fallback.assert_called_once_with(self.rows)

    def test_catalog_is_explicit_in_selective_export(self):
        selection=(builder.ROOT/'export_presets.cfg').read_text().splitlines()
        roots=[line for line in selection if line.startswith('export_files=')]
        self.assertEqual(len(roots),1)
        self.assertEqual(roots[0].count('"res://game/yozgand/world_contact_catalog.gd"'),1)
