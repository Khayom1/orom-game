"""Exact transport invariants, scoped failure controls, no scene or gameplay changes."""
from copy import deepcopy
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase,main
import os
import shutil
import struct
from repack import (ART_SHA, REVISION, canonical, decode_glb, encode_glb, h, lossless,
                    parse, repack, unpack_gltf)

HERE=Path(__file__).resolve().parent
SOURCE=Path(os.environ.get("LR130_APPROVED_TEST_SOURCE",str(HERE.parents[1]/"lr127/integration_public/candidate02"))).resolve()
LEAF=SOURCE/"generated/lada_niva_4x4/wheel_near.gltf"
class RepackTests(TestCase):
 def bad(self,f):
  d=parse(LEAF.read_bytes());f(d)
  with self.assertRaises((ValueError,KeyError,TypeError)): lossless(canonical(d))
 def badbin(self,f,role=LEAF):
  glb=bytearray(lossless(role.read_bytes())[0]);f(glb)
  with self.assertRaises((ValueError,KeyError,TypeError,struct.error)): decode_glb(bytes(glb))
 def test_decoded_native_blueprint(self):
  raw=LEAF.read_bytes()
  packed,a,b,budget=lossless(raw)
  doc,blob,bs=unpack_gltf(raw)
  d2,b2,bb=decode_glb(packed)
  self.assertEqual(doc,d2);self.assertEqual(blob,b2);self.assertEqual(bs,bb)
  self.assertEqual((h(b2),h(canonical(d2)),bb),(a,b,budget))
 def test_semantic_change_detected_by_asset_pin(self):
  glb,_,_,_=lossless(LEAF.read_bytes())
  d,b,_=decode_glb(glb)
  # A valid resource can still be the wrong exact geometry; raw pin detects this.
  b=bytearray(b);b[0]^=1
  self.assertNotEqual(h(encode_glb(d,bytes(b))),h(glb))
 def test_duplicate_json(self):
  with self.assertRaises(ValueError): parse(b'{"asset":1,"asset":2}')
 def test_json_nan(self):
  with self.assertRaises(ValueError): parse(b'{"n":NaN}')
 def test_foreign_buffer_uri(self):
  self.bad(lambda d:d["buffers"][0].update(uri="wheel.bin"))
 def test_multi_buffer(self):
  self.bad(lambda d:d["buffers"].append(deepcopy(d["buffers"][0])))
 def test_bad_base64(self):
  self.bad(lambda d:d["buffers"][0].update(uri=d["buffers"][0]["uri"]+"*"))
 def test_buffer_count_mismatch(self):
  self.bad(lambda d:d["buffers"][0].update(byteLength=16))
 def test_unexpected_textures(self):
  self.bad(lambda d:d.update(images=[{"uri":"paint.png"}]))
 def test_unsupported_required_codec(self):
  self.bad(lambda d:d.update(extensionsRequired=["EXT_meshopt_compression"]))
 def test_unsupported_skin(self):
  self.bad(lambda d:d.update(skins=[{"joints":[0]}]))
 def test_unsupported_morph(self):
  self.bad(lambda d:d["meshes"][0]["primitives"][0].update(targets=[{"POSITION":0}]))
 def test_unexpected_animation(self):
  self.bad(lambda d:d.update(animations=[{"channels":[]}]))
 def test_wrong_gltf_view(self):
  self.bad(lambda d:d["bufferViews"][0].update(byteLength=1))
 def test_wrong_indexed_draw_mode(self):
  self.bad(lambda d:d["meshes"][0]["primitives"][0].update(mode=5))
 def test_wrong_glb_magic(self):
  self.badbin(lambda b:b.__setitem__(0,0))
 def test_wrong_glb_version(self):
  self.badbin(lambda b:struct.pack_into("<I",b,4,1))
 def test_wrong_header_bytes(self):
  self.badbin(lambda b:struct.pack_into("<I",b,8,99))
 def test_unwanted_chunk_type(self):
  self.badbin(lambda b:struct.pack_into("<I",b,16,0xCAFE))
 def test_malformed_padding(self):
  d,b,_=unpack_gltf(LEAF.read_bytes())
  # Released buffers happen to align. An extra authorized unused tail byte
  # in this synthetic control specifically forces >0 GLB BIN pad bytes.
  b+=b"\0"
  d["buffers"][0]["byteLength"]=len(b)
  raw=bytearray(encode_glb(d,b))
  self.assertEqual(decode_glb(bytes(raw))[1],b)
  raw[-1]=255
  with self.assertRaises(ValueError): decode_glb(bytes(raw))
 def test_existing_destination_and_alias_of_source_unchanged(self):
  with TemporaryDirectory(dir=HERE,prefix=".test_stage_") as d:
   x=Path(d)
   with self.assertRaises(ValueError): repack(SOURCE,x)
   with self.assertRaises(ValueError): repack(SOURCE,SOURCE.parent/".."/SOURCE.parent.name/SOURCE.name/"new")
 def test_stage_transaction_and_every_role(self):
  with TemporaryDirectory(dir=HERE,prefix=".test_stage_") as d:
   x=Path(d)
   y=x/"out"
   stats=repack(SOURCE,y)
   self.assertEqual(len(stats["assets"]),40)
   m=parse((y/"generated/manifest.json").read_bytes())
   self.assertEqual(m["transport_revision"],REVISION)
   self.assertEqual(m["source_art_manifest_sha256"],ART_SHA)
   self.assertEqual(len(list(y.glob("generated/*/*.glb"))),40)
   self.assertFalse(list(y.glob("generated/*/*.gltf")))
 def test_manifest_perturbation_produces_no_pack(self):
  with TemporaryDirectory(dir=HERE,prefix=".test_stage_") as d:
   x=Path(d)
   source=x/"source";source.mkdir()
   for p in ("integration-manifest.json","generated/manifest.json"):
    f=source/p;f.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(SOURCE/p,f)
   q=source/"generated/manifest.json";q.write_bytes(q.read_bytes()+b" ")
   dest=x/"no_output"
   with self.assertRaises(ValueError): repack(source,dest)
   self.assertFalse(dest.exists())
 def test_symlink_lock_is_not_master(self):
  with TemporaryDirectory(dir=HERE,prefix=".test_stage_") as d:
   x=Path(d);source=x/"source";source.mkdir()
   (source/"integration-manifest.json").symlink_to(SOURCE/"integration-manifest.json")
   out=x/"packed"
   with self.assertRaises(ValueError): repack(source,out)
   self.assertFalse(out.exists())
if __name__=="__main__": main()
