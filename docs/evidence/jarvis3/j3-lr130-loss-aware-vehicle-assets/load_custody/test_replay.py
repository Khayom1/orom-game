"""Mutation and exact-input checks for the detached LR-130 loader."""
import base64
from copy import deepcopy
import json
from pathlib import Path
import shutil
import struct
import tempfile
import unittest

import replay

HERE = Path(__file__).resolve().parent
WORK = HERE.parent.parent
GIT = WORK/"lr114.git"
SRC = WORK/"lr127/integration_public/candidate02"
PACK = HERE.parent/"packed_art/first_pack"


class Contract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source=Path(SRC)
        cls.pack=Path(PACK)

    def test_gltf_uri_must_be_embedded(self):
        name="generated/opel_astra_g/body_far.gltf"
        b=replay.read(self.source,name)
        doc,payload=replay.gltf(b)
        self.assertEqual(doc["buffers"][0]["byteLength"],len(payload))
        doc["buffers"][0]["uri"]="https://example.com/not-allowed.bin"
        with self.assertRaisesRegex(replay.Reject,"embedded"):
            replay.gltf(replay.serialized(doc))
        doc["buffers"][0]["uri"]="data:application/octet-stream;base64,"+base64.b64encode(payload+b"1").decode("ascii")
        with self.assertRaisesRegex(replay.Reject,"byte length"):
            replay.gltf(replay.serialized(doc))

    def test_malformed_glb_and_unknown_extra_chunks_refused(self):
        raw=replay.read(self.pack,"generated/opel_astra_g/body_far.glb")
        self.assertTrue(replay.glb(raw))
        for bad in (raw[:-1],b"XXXX"+raw[4:],raw[:16]+b"XXXX"+raw[20:]):
            with self.assertRaises(replay.Reject):
                replay.glb(bad)
        extra=raw+struct.pack("<I4s",0,b"EXTR")
        extra=extra[:8]+struct.pack("<I",len(extra))+extra[12:]
        with self.assertRaisesRegex(replay.Reject,"chunk"):
            replay.glb(extra)

    def test_sanitized_id_and_namespace_distinct_from_stock(self):
        x=replay.registry(replay.git(GIT)["public-registry.json"])
        self.assertEqual(len(x["instances"]),24)
        for field,value in (("instance_id","beach"),("fictional_plate","OROM-YARD-000"),("scope","stock"),("owner_id","user")):
            y=deepcopy(x)
            y["instances"][0][field]=value
            with self.assertRaisesRegex(replay.Reject,"forbidden"):
                replay.registry(replay.serialized(y))

    def test_released_visual_baseline_and_transported_art_pins(self):
        a,b=replay.preflight(GIT,self.source,self.pack)
        self.assertEqual(set(a),{"gltf","glb"})
        self.assertEqual([len(a[k]) for k in ("gltf","glb")],[41,41])
        self.assertEqual(len(b["ids"]),24)
        self.assertEqual(replay.sha(b["visual"]),replay.VIS_HASH)

    def test_duplicate_manifest_key_and_non_finite_values(self):
        for raw in (b'{"models": {}, "models": []}',b'{"x": NaN}', b'{"x": -Infinity}'):
            with self.assertRaises(replay.Reject):
                replay.js(raw)

    def test_self_rehashed_glb_geometry_drift_refused(self):
        with tempfile.TemporaryDirectory(prefix=".test-",dir=HERE) as d:
            project=Path(d)
            shutil.copytree(self.pack/"generated",project/"generated")
            rel="generated/opel_astra_g/body_far.glb"
            p=project/rel
            b=p.read_bytes()
            json_len=struct.unpack_from("<I",b,12)[0]
            idx=28+json_len
            p.write_bytes(b[:idx]+bytes([b[idx]^1])+b[idx+1:])
            meta=project/"generated/manifest.json"
            doc=replay.js(meta.read_bytes())
            doc["models"]["opel_astra_g"]["files"]["body_far"]["sha256"]=replay.sha(p.read_bytes())
            meta.write_bytes(replay.serialized(doc))
            with self.assertRaisesRegex(replay.Reject,"GLB payload changed"):
                replay.preflight(GIT,self.source,project)

    def test_ignored_stage_symlink_refused(self):
        with tempfile.TemporaryDirectory(prefix=".test-",dir=HERE) as d:
            p=Path(d)
            (p/"link").symlink_to(self.source/"generated/manifest.json")
            with self.assertRaisesRegex(replay.Reject,"symlink"):
                replay.read(p,"link")
            with self.assertRaisesRegex(replay.Reject,"relative path"):
                replay.read(p,"../manifest.json")


if __name__=="__main__":
    unittest.main()
