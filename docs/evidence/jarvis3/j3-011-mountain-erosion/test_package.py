import importlib.util, shutil, sys, tempfile, unittest
from pathlib import Path
path, root = map(Path,sys.argv[1:3]);sys.argv[1:3]=[]
spec=importlib.util.spec_from_file_location('producer',path)
mod=importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
class Tests(unittest.TestCase):
 def test_check(self): self.assertGreater(mod.validate(root),0)
 def test_repeat_and_damage(self):
  with tempfile.TemporaryDirectory() as tem:
   p=Path(tem); mod.build(p)
   self.assertEqual({x.name:x.read_bytes() for x in p.iterdir()},{x.name:x.read_bytes() for x in root.iterdir()})
   victim=next(p.glob('*.gltf')); data=victim.read_text()
   victim.write_text(data.replace(mod.PREFIX,'https://example.invalid/buffer/'))
   with self.assertRaises(ValueError): mod.validate(p)
   victim.write_text(data)
   victim.unlink()
   with self.assertRaises(ValueError): mod.validate(p)
 def test_stowaway(self):
  with tempfile.TemporaryDirectory() as tem:
   p=Path(tem); mod.build(p)
   (p/'unknown.txt').write_text('unexpected')
   with self.assertRaises(ValueError): mod.validate(p)
unittest.main()
