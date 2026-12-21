import tempfile
import unittest
from pathlib import Path
from tools.android.verify_script_preloads import binding_path, inspect, remap_targets, source_bindings


class PreloadTests(unittest.TestCase):
    def test_lexer_honors_strings_comments_and_relative_multiline_paths(self):
        src=('# preload("res://not-real.gd")\n'
             'extends "res://base.gd"\n'
             'var t = """preload(\'not-live.gd\')"""\n'
             '# more\nconst R=preload( # before path\n "../art.scn"\n)\n'
             'var dynamic=load("deferred.scn")\n')
        self.assertEqual(list(source_bindings(src)),[('extends','res://base.gd',2),('preload','../art.scn',5)])
        self.assertEqual(binding_path('game/town/civic.gd','../art.scn'),'game/art.scn')

    def test_two_callers_missing_one_file_and_actual_fix(self):
        with tempfile.TemporaryDirectory() as t:
            root=Path(t)
            for s in ('streets.gd','map.gd'):
                (root/s).write_text('const W = preload("res://drain.gd")\n')
            broken={'streets.gd.remap','map.gd.remap'}
            bad=inspect(root,broken)
            self.assertEqual(len(bad['missing']),2)
            self.assertEqual(bad['distinct_targets'],1)
            (root/'drain.gd').write_text('extends RefCounted\n')
            fixed=inspect(root,broken|{'drain.gd.remap'})
            self.assertFalse(fixed['missing'])
            self.assertEqual(fixed['scripts_scanned'],3)

    def test_only_real_remap_targets_count(self):
        raw=b'[remap]\npath="res://game/drain.gdc"\n'
        self.assertEqual(remap_targets('game/drain.gd.remap',raw,{'game/drain.gdc'}),1)
        with self.assertRaisesRegex(ValueError,'Missing compiled'):
            remap_targets('game/drain.gd.remap',raw,{'game/drain.gd.remap'})
        with self.assertRaisesRegex(ValueError,'No file'):
            remap_targets('game/drain.gd.remap',b'',set())


if __name__=='__main__':unittest.main()
