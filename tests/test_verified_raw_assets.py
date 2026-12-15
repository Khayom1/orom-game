"""Adversarial small ZIP/Git fixtures. No network, Blender or Godot invocation."""
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import stat
import subprocess
import tempfile
import unittest
from unittest import mock
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('verified_raw_fixture', ROOT / 'tools/restore_verified_raw_assets.py')
V = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(V)


def provider():
    artifact = {'id': V.ARTIFACT_ID, 'name': V.ARTIFACT_NAME, 'size_in_bytes': V.ZIP_BYTES,
                'expired': False, 'digest': 'sha256:' + V.ZIP_SHA256,
                'workflow_run': {'id': V.RUN_ID, 'repository_id': V.REPOSITORY_ID,
                                 'head_repository_id': V.REPOSITORY_ID, 'head_sha': V.SOURCE}}
    run = {'id': V.RUN_ID, 'head_sha': V.SOURCE, 'status': 'completed', 'conclusion': 'success',
           'run_attempt': 1, 'repository': {'id': V.REPOSITORY_ID}}
    return artifact, run


class ProviderTests(unittest.TestCase):
    def test_original_successful_run_and_exact_provider_are_required(self):
        artifact, run = provider()
        V.validate_provider(artifact, run)
        mutations = [('id', V.ARTIFACT_ID + 1), ('expired', True), ('digest', 'sha256:' + '0' * 64),
                     ('size_in_bytes', V.ZIP_BYTES - 1), ('name', 'another artifact')]
        for field, value in mutations:
            bad = copy.deepcopy(artifact); bad[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError): V.validate_provider(bad, run)
        for field, value in [('head_sha', '0' * 40), ('conclusion', 'failure'), ('status', 'in_progress'), ('run_attempt', 2)]:
            bad = copy.deepcopy(run); bad[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError): V.validate_provider(artifact, bad)

    def test_another_repository_or_artifact_run_cannot_reuse_the_bytes(self):
        artifact, run = provider()
        for key in ('id', 'repository_id', 'head_repository_id', 'head_sha'):
            bad = copy.deepcopy(artifact); bad['workflow_run'][key] = 0
            with self.subTest(key=key), self.assertRaises(ValueError): V.validate_provider(bad, run)


class RawRestoreTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='raw-assets-fixture-')
        self.root = Path(self.tmp.name) / 'checkout'; self.root.mkdir()
        self.git('init', '-q'); self.git('config', 'user.name', 'Synthetic ZIP fixture')
        self.git('config', 'user.email', 'fixture@example.invalid')
        (self.root / 'assets').mkdir()
        (self.root / 'assets/manifest.json').write_bytes(b'{"fixture":true}\n')
        (self.root / 'project.godot').write_text('; synthetic, never launched\n')
        self.git('add', '.'); self.git('commit', '-qm', 'synthetic immutable source')
        self.head = self.git('rev-parse', 'HEAD').strip()
        self.source = V.source_inventory(self.root, self.head)
        self.archive = Path(self.tmp.name) / 'prepared.zip'
        self.rows = [('manifest.json', b'{"fixture":true}\n'), ('raw.bin', b'original fixture input'),
                     ('raw.bin.import', b'old generated import that must not be copied')]
        self.patches = []
        self.write_zip(self.rows)

    def tearDown(self):
        for patch in reversed(self.patches): patch.stop()
        self.tmp.cleanup()

    def git(self, *args):
        return subprocess.check_output(['git', *args], cwd=self.root, text=True, stderr=subprocess.PIPE)

    def pin(self, key, value):
        patch = mock.patch.object(V, key, value); patch.start(); self.patches.append(patch)

    def write_zip(self, rows):
        with zipfile.ZipFile(self.archive, 'w', zipfile.ZIP_DEFLATED) as archive:
            for name, data in rows: archive.writestr(name, data)
        members = {name.filename if isinstance(name, zipfile.ZipInfo) else name:
                   {'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()} for name, data in rows}
        self.pin('ZIP_BYTES', self.archive.stat().st_size)
        self.pin('ZIP_SHA256', V.sha(self.archive))
        self.pin('MEMBERS_SHA256', V.canonical_hash(members))
        self.pin('MEMBERS', len(rows))
        self.pin('EXPANDED_BYTES', sum(len(data) for _, data in rows))
        self.pin('COUNTS', {'raw': 1, 'tracked_identical': 1, 'skipped_import_sidecar': 1})

    def plan(self):
        return V.archive_plan(self.archive, self.root, self.source)

    def test_complete_plan_is_readonly_and_separates_raw_tracked_and_imported(self):
        plan = self.plan()
        self.assertEqual(plan['counts'], V.COUNTS)
        self.assertTrue(plan['crc_verified'])
        self.assertFalse((self.root / 'assets/raw.bin').exists())
        self.assertFalse((self.root / 'assets/raw.bin.import').exists())

    def test_actual_restore_writes_only_the_absent_raw_bytes(self):
        artifact, run = provider()
        result = V.restore(self.archive, self.root, self.head, self.root / 'build/proof', artifact, artifact, run)
        self.assertTrue(result['passed'], result)
        self.assertEqual((self.root / 'assets/raw.bin').read_bytes(), b'original fixture input')
        self.assertFalse((self.root / 'assets/raw.bin.import').exists())
        self.assertEqual(V.source_inventory(self.root, self.head), self.source)
        raw = json.loads((self.root / 'build/proof/raw-inputs.json').read_text())
        self.assertEqual(raw['assets/raw.bin']['sha256'], hashlib.sha256(b'original fixture input').hexdigest())

    def test_existing_raw_even_with_identical_bytes_is_not_overwritten(self):
        (self.root / 'assets/raw.bin').write_bytes(b'original fixture input')
        with self.assertRaisesRegex(ValueError, 'already exists'): self.plan()

    def test_changed_tracked_manifest_is_rejected_before_any_raw_write(self):
        self.write_zip([('manifest.json', b'another tracked value'), *self.rows[1:]])
        with self.assertRaisesRegex(ValueError, 'tracked candidate'): self.plan()
        self.assertFalse((self.root / 'assets/raw.bin').exists())

    def test_archive_digest_and_member_inventory_are_independent_pins(self):
        self.pin('ZIP_SHA256', '0' * 64)
        with self.assertRaisesRegex(ValueError, 'ZIP size/SHA256'): self.plan()
        self.pin('ZIP_SHA256', V.sha(self.archive)); self.pin('MEMBERS_SHA256', '0' * 64)
        with self.assertRaisesRegex(ValueError, 'canonical member'): self.plan()

    def test_traversal_absolute_windows_and_noncanonical_names_fail(self):
        for name in ('../escape.bin', '/escape.bin', 'nested/../raw.bin', './raw.bin',
                     'nested//raw.bin', 'C:/raw.bin', 'nested\\raw.bin', 'assets/raw.bin', '.godot/imported/raw.bin'):
            self.write_zip([self.rows[0], (name, b'x'), self.rows[2]])
            with self.subTest(name=name), self.assertRaises(ValueError): self.plan()

    def test_zip_duplicate_and_symbolic_links_fail(self):
        with self.assertWarns(UserWarning): self.write_zip([self.rows[0], self.rows[1], self.rows[1]])
        with self.assertRaisesRegex(ValueError, 'Duplicate'): self.plan()
        info = zipfile.ZipInfo('raw.bin'); info.create_system = 3
        info.external_attr = (stat.S_IFLNK | 0o777) << 16
        self.write_zip([self.rows[0], (info, b'/etc/passwd'), self.rows[2]])
        with self.assertRaisesRegex(ValueError, 'special'): self.plan()

    def test_parent_symlink_is_not_hidden_by_resolve(self):
        outside = Path(self.tmp.name) / 'external'; outside.mkdir()
        (self.root / 'assets/linked').symlink_to(outside, target_is_directory=True)
        self.write_zip([self.rows[0], ('linked/raw.bin', b'x'), self.rows[2]])
        with self.assertRaisesRegex(ValueError, 'symlink'): self.plan()
        self.assertFalse((outside / 'raw.bin').exists())

    def test_size_and_ratio_limits_precede_decompression(self):
        self.pin('MAX_MEMBER_BYTES', 3)
        with self.assertRaisesRegex(ValueError, 'expansion'): self.plan()
        self.pin('MAX_MEMBER_BYTES', 100000); self.pin('MAX_RATIO', 1)
        self.write_zip([self.rows[0], ('raw.bin', b'a' * 10000), self.rows[2]])
        with self.assertRaisesRegex(ValueError, 'expansion'): self.plan()

    def test_crc_failure_is_not_replaced_by_zip_sha_success(self):
        with zipfile.ZipFile(self.archive, 'r') as archive:
            offset = archive.getinfo('raw.bin').header_offset
        raw = bytearray(self.archive.read_bytes())
        raw[offset + 14] ^= 1  # Local header CRC is ignored by zipfile; corrupt the central CRC too.
        central = raw.find(b'PK\x01\x02', offset)
        while central >= 0:
            size = int.from_bytes(raw[central + 28:central + 30], 'little')
            if bytes(raw[central + 46:central + 46 + size]) == b'raw.bin':
                raw[central + 16] ^= 1
                break
            central = raw.find(b'PK\x01\x02', central + 4)
        self.archive.write_bytes(raw); self.pin('ZIP_SHA256', V.sha(self.archive))
        with self.assertRaises(zipfile.BadZipFile): self.plan()

    def test_wrong_count_or_total_is_not_a_partial_success(self):
        self.pin('COUNTS', {'raw': 2, 'tracked_identical': 0, 'skipped_import_sidecar': 1})
        with self.assertRaisesRegex(ValueError, '94 raw'): self.plan()
        self.pin('COUNTS', {'raw': 1, 'tracked_identical': 1, 'skipped_import_sidecar': 1})
        self.pin('EXPANDED_BYTES', 1)
        with self.assertRaisesRegex(ValueError, 'total expansion'): self.plan()

    def test_provider_change_leaves_failed_receipt_and_zero_raw_writes(self):
        artifact, run = provider(); changed = copy.deepcopy(artifact); changed['updated_at'] = 'changed'
        result = V.restore(self.archive, self.root, self.head, self.root / 'build/proof', artifact, changed, run)
        self.assertFalse(result['passed'])
        self.assertIn('changed during download', result['failure'])
        self.assertFalse((self.root / 'assets/raw.bin').exists())
        self.assertFalse(json.loads((self.root / 'build/proof/receipt.json').read_text())['passed'])

    def test_dirty_or_wrong_checkout_is_not_repaired_by_the_archive(self):
        with self.assertRaisesRegex(ValueError, 'HEAD differs'): V.source_inventory(self.root, '0' * 40)
        (self.root / 'assets/manifest.json').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'not clean'): V.source_inventory(self.root, self.head)

    def test_repeat_output_cannot_replace_an_original_failure(self):
        artifact, run = provider(); output = self.root / 'build/proof'; output.mkdir(parents=True)
        with self.assertRaisesRegex(ValueError, 'fresh'):
            V.restore(self.archive, self.root, self.head, output, artifact, artifact, run)


if __name__ == '__main__':
    unittest.main()
