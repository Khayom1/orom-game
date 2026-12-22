"""Synthetic tests: no private models, Blender or Unreal install needed."""
import json
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from avatar_display import prepare, place, validate
from panj_axes import landmark

LOW=(-.2,.18,-.3)
HIGH=(.7,1.98,.24)
AXES=((0,-1),(2,1),(1,1))
RAW=struct.pack("<9f",*(LOW+HIGH+(-.2,.18,.24)))


def fixture(edit=lambda x:None):
    doc={"asset":{"version":"2.0"},"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],
         "meshes":[{"primitives":[{"attributes":{"POSITION":0}}]}],
         "buffers":[{"byteLength":len(RAW)}],
         "bufferViews":[{"buffer":0,"byteLength":len(RAW)}],
         "accessors":[{"bufferView":0,"type":"VEC3","componentType":5126,"min":LOW,"max":HIGH,"count":3}]}
    edit(doc)
    p=json.dumps(doc).encode()
    p+=b" "*((-len(p))%4)
    return struct.pack("<4sIII4s",b"glTF",2,28+len(p)+len(RAW),len(p),b"JSON")+p+struct.pack("<I4s",len(RAW),b"BIN\x00")+RAW


def xyz(v):
    return SimpleNamespace(**dict(zip("xyz",v)))


class TestAvatar(unittest.TestCase):
    def test_absent_uses_no_local_file_no_spawn(self):
        self.assertIsNone(prepare("/unavailable/project",{}))
        self.assertIsNone(place(None, None, None, None, None, None))

    def test_local_prepare(self):
        with TemporaryDirectory() as d, patch.dict("os.environ",CI="",clear=False):
            src=Path(d)/"synthetic.glb"
            src.write_bytes(fixture())
            self.assertEqual(prepare(d,{"OROM_AVATAR_DISPLAY_GLB":str(src)}).triangles,1)

    def test_refuse_ci_and_git_checkout_even_with_local_input(self):
        with TemporaryDirectory() as d:
            src=Path(d)/"synthetic.glb"
            src.write_bytes(fixture())
            env={"OROM_AVATAR_DISPLAY_GLB":str(src)}
            with self.assertRaisesRegex(ValueError,"disabled in CI"):
                prepare(d,{**env,"CI":"1"})
            (Path(d)/".git").touch()  # git worktrees use a file, clones a directory
            project=Path(d)/"nested"/"unreal"
            with self.assertRaisesRegex(ValueError,"outside Git"):
                prepare(project,env)
            self.assertIsNone(prepare(project,{}))

    def test_reject_invalid_or_incompatible_formats(self):
        edits=(
            lambda d:d.update(animations=[{}]),
            lambda d:d.update(images=[{"uri":"some-other-file.png"}]),
            lambda d:d["nodes"][0].update(scale=[1.,1.1,1.]),
            lambda d:d["meshes"][0]["primitives"][0].update(mode=1),
            lambda d:d["accessors"][0].update(max=[.7,198.,.24]),
            lambda d:d["accessors"][0].update(count=500_001),
        )
        for i, edit in enumerate(edits):
            with self.subTest(i=i), self.assertRaises(ValueError):
                validate(fixture(edit))
        with self.assertRaises(ValueError):validate(fixture()[:-7])

    def test_stage_ephemeral_filename_grounding_and_no_collision(self):
        plan=validate(fixture())
        anchor=[700.,-200.,141.]
        yaw=36.
        mesh=SimpleNamespace(get_bounding_box=lambda:SimpleNamespace(
            min=xyz([-70.,-30.,18.]),max=xyz([20.,24.,198.])))
        seen={}
        def importer(path):
            self.assertEqual(path.name,"orom_avatar_local_display.glb")
            self.assertEqual(path.read_bytes(),plan.data)
            seen["path"]=path;return mesh
        def spawner(label, source, loc, heading, **opts):
            self.assertEqual(label,"OROM_Local_Avatar_Display")
            self.assertIs(source, mesh)
            self.assertEqual(heading,yaw)
            self.assertFalse(opts["collides"])
            foot=tuple(v+off for v,off in zip(loc,landmark([0,0,0],(.25,.18,-.03),yaw)))
            self.assertTrue(all(abs(a-b)<=.0002 for a,b in zip(foot,anchor)))
            return label
        self.assertEqual(place(plan,importer,spawner,anchor,yaw,AXES),"OROM_Local_Avatar_Display")
        self.assertFalse(seen["path"].exists())

    def test_import_mismatch_does_not_spawn(self):
        plan=validate(fixture())
        wrong=SimpleNamespace(get_bounding_box=lambda:SimpleNamespace(min=xyz(LOW),max=xyz(HIGH)))
        with self.assertRaisesRegex(RuntimeError,"pivot/scale"):
            place(plan,lambda p:wrong,None,[0.,0.,0.],0.,AXES)


if __name__=="__main__":
    unittest.main()
