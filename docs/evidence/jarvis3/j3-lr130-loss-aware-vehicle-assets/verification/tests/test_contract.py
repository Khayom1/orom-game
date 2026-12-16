"""Small synthetic negative controls for exact transport and evidence promotion."""
import base64
from copy import deepcopy
from pathlib import Path
import struct
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from contract import Held, PROMOTION_FIELDS, canon, glb_bytes, gltf_bytes, promotion_gate

D={"asset":{"version":"2.0"},"buffers":[{"byteLength":5}],"bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":5}],
   "nodes":[{}],"scenes":[{"nodes":[0]}],"scene":0}
ORIGINAL=b"abcde"

def binary(d,blob):
    j=canon(d)
    j+=b" "*(-len(j)%4)
    b=blob+b"\x00"*(-len(blob)%4)
    return struct.pack("<4sII",b"glTF",2,28+len(j)+len(b))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(b),b"BIN\x00")+b

class Contract(unittest.TestCase):
    def test_independent_buffer_equivalence(self):
        v=deepcopy(D)
        v["buffers"][0]["uri"]="data:application/octet-stream;base64,"+base64.b64encode(ORIGINAL).decode()
        original=gltf_bytes(canon(v))
        full=glb_bytes(binary(D,ORIGINAL))
        altered=glb_bytes(binary(D,b"abcXe"))
        self.assertEqual(original["exact_semantic_sha256"],full["exact_semantic_sha256"])
        self.assertNotEqual(full["exact_semantic_sha256"],altered["exact_semantic_sha256"])
        v["buffers"][0]["uri"]="https://example.invalid/unknown.bin"
        with self.assertRaises(Held) as held:
            gltf_bytes(canon(v))
        self.assertEqual(held.exception.code,"NON_EMBEDDED_BASELINE")

    def test_binary_structure_and_required_extension(self):
        good=binary(D,ORIGINAL)
        tests=[(good[:-1],"GLB_HEADER"),(good[:-1]+b"x","GLB_PADDING")]
        with_external=deepcopy(D)
        with_external["buffers"][0]["uri"]="https://example.invalid/rogue.bin"
        tests.append((binary(with_external,ORIGINAL),"GLB_EXTERNAL_URI"))
        ext=deepcopy(D)
        ext["extensionsRequired"]=["KHR_mesh_quantization"]
        tests.append((binary(ext,ORIGINAL),"UNKNOWN_RUNTIME_COMPRESSION"))
        for data,code in tests:
            with self.subTest(code=code),self.assertRaises(Held) as held:
                glb_bytes(data)
            self.assertEqual(held.exception.code,code)

    def test_no_dishonest_promotion(self):
        claim=dict.fromkeys(PROMOTION_FIELDS,False)
        claim["compatibility_gate"]=True
        claim["semantic_geometry_lossless"]=True
        proof={"all_40_native_readbacks_equal":True,"all_40_semantic_equal":True}
        self.assertTrue(promotion_gate(claim,proof))
        for tag in PROMOTION_FIELDS-{"semantic_geometry_lossless","compatibility_gate"}:
            with self.subTest(tag=tag),self.assertRaises(Held) as held:
                promotion_gate(dict(claim,**{tag:True}),proof)
            self.assertEqual(held.exception.code,"UNSUPPORTED_SCOPE_PROMOTION")
        with self.assertRaises(Held) as held:
            promotion_gate(claim,dict(proof,all_40_native_readbacks_equal=False))
        self.assertEqual(held.exception.code,"UNSUPPORTED_SCOPE_PROMOTION")
        with self.assertRaises(Held):
            promotion_gate(dict(claim,pixel_readback=0),proof)

if __name__=="__main__":
    unittest.main()
