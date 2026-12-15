import importlib.util
from pathlib import Path
import tempfile
import unittest

spec=importlib.util.spec_from_file_location('texture_cache',Path(__file__).resolve().parents[1]/'tools/check_texture_cache.py')
cache=importlib.util.module_from_spec(spec);spec.loader.exec_module(cache)


class ImportedTextureHeaderTests(unittest.TestCase):
    def test_rejects_observed_zero_cache_and_truncated_stream(self):
        for size,header in [(699116,bytes(32)),(16,b'GST2'+bytes(12)),(699116,b'RSRC'+bytes(28))]:
            with self.subTest(size=size,header=header[:4]),self.assertRaises(ValueError):
                cache.check_header('head.ctex',size,header)

    def test_missing_or_empty_import_is_not_a_pass(self):
        with tempfile.TemporaryDirectory() as root:
            for directory in [Path(root)/'missing',Path(root)]:
                with self.subTest(directory=directory),self.assertRaises(ValueError):cache.inspect_cache(directory)

    def test_corrupt_member_fails_whole_existing_cache(self):
        with tempfile.TemporaryDirectory() as root:
            directory=Path(root)
            (directory/'a.ctex').write_bytes(b'GST2'+bytes(64))
            result=cache.inspect_cache(directory)
            self.assertEqual(result['count'],1)
            self.assertEqual(result['files'][0]['bytes'],68)
            (directory/'b.ctex').write_bytes(bytes(700))
            with self.assertRaises(ValueError):cache.inspect_cache(directory)


if __name__=='__main__':unittest.main()
