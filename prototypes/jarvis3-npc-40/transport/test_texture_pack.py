"""Defensive tests for the texture-only GLB transfer tool; stdlib, no downloads."""
import io
import json
from pathlib import Path
import random
import stat
import struct
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
import zlib

import texture_pack as t

CLI = Path(t.__file__).resolve()


def png(seed):
    w, h = 64, 32
    rnd = random.Random(seed)
    def chunk(tag, value):
        return struct.pack(">I", len(value)) + tag + value + struct.pack(">I", zlib.crc32(tag+value))
    raw = b"".join(b"\0" + bytes(rnd.randrange(256) for _ in range(w*3)) for _ in range(h))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w,h,8,2,0,0,0))
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


def make_glb(seed, footer, mutate=None):
    image = png(seed)
    fd = (4-len(image)%4)%4
    buffer = image + b"\0"*fd + footer
    scene = {"asset": {"version":"2.0"}, "buffers": [{"byteLength": len(buffer)}],
             "bufferViews": [{"buffer":0, "byteLength":len(image)},
                             {"buffer":0, "byteOffset":len(image)+fd, "byteLength":len(footer)}],
             "images": [{"mimeType":"image/png", "bufferView":0}]}
    if mutate:
        mutate(scene)
    buffer += b"\0" * ((4-len(buffer)%4)%4)
    js = json.dumps(scene,separators=(",",":")).encode("ascii")
    js += b" " * ((4 - len(js)%4)%4)
    return (struct.pack("<4sII", b"glTF", 2, len(js)+len(buffer)+28)
            +struct.pack("<I4s",len(js),b"JSON")+js
            +struct.pack("<I4s",len(buffer),b"BIN\0")+buffer)


def read_zip(z):
    with zipfile.ZipFile(io.BytesIO(z)) as f:
        return {i.filename: f.read(i) for i in f.infolist()}


def encode_zip(members):
    f = io.BytesIO()
    with zipfile.ZipFile(f,"w") as out:
        for key, value in members:
            t.put(out,key,value)
    return f.getvalue()


class TexturePack(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.folder = Path(self.tmp.name)
        self.a, self.b = self.folder/"near.glb", self.folder/"walk.glb"
        self.a.write_bytes(make_glb(20, b"rig A"))
        self.b.write_bytes(make_glb(20, b"rig B"))
        self.source = {p.name:p.read_bytes() for p in (self.a,self.b)}
        self.raw = self.generate([self.a,self.b])
        self.entries = read_zip(self.raw)

    def generate(self, paths):
        f = io.BytesIO()
        t.make_archive(paths,f)
        return f.getvalue()

    def manifest_edit(self, func):
        ent = self.entries.copy()
        m = json.loads(ent["manifest.json"])
        func(m)
        ent["manifest.json"] = json.dumps(m).encode("ascii")
        return encode_zip(ent.items())

    def rejects(self, raw, message):
        with self.assertRaisesRegex(ValueError, message):
            t.recover(io.BytesIO(raw))

    def cli(self, *args):
        cmd = [sys.executable]
        if sys.flags.optimize:
            cmd.append("-O")
        return subprocess.run([*cmd, "-B", str(CLI), *(str(a) for a in args)],
                              capture_output=True, cwd=self.folder, timeout=30)

    def test_exact_recovery(self):
        found={}
        result=t.recover(io.BytesIO(self.raw), lambda n,b: found.__setitem__(n,bytes(b)))
        self.assertEqual(found,self.source)
        self.assertEqual(result["models"],2)
        self.assertEqual(len([k for k in self.entries if k.startswith("tex/")]),1)

    def test_determinism(self):
        self.assertEqual(self.raw,self.generate([self.b,self.a]))

    def test_unique_textures_keep_raw(self):
        self.b.write_bytes(make_glb(21,b"rig B"))
        z=read_zip(self.generate([self.a,self.b]))
        self.assertFalse(any(k.startswith("tex/") for k in z))
        self.assertEqual(z["glb/near.glb"],self.a.read_bytes())
        self.assertEqual(z["glb/walk.glb"],self.b.read_bytes())

    def test_clis_and_expected_archive_digest(self):
        dest=self.folder/"review"
        arch=self.folder/"shared.glbz"
        result=self.cli("pack","--compare-zip",arch,self.b,self.a)
        self.assertEqual(result.returncode,0,result.stderr)
        report=json.loads(result.stdout)
        self.assertGreater(report["zip_savings_bytes"],0)
        self.assertEqual(report["archive_sha256"],t.sha(arch.read_bytes()))
        self.assertEqual(self.cli("verify","--sha256",report["archive_sha256"],arch).returncode,0)
        fail=self.cli("unpack","--sha256","0"*64,arch,dest)
        self.assertEqual(fail.returncode,2)
        self.assertFalse(dest.exists())
        expected=self.cli("unpack","--sha256",report["archive_sha256"],arch,dest)
        self.assertEqual(expected.returncode,0,expected.stderr)
        self.assertEqual({p.name:p.read_bytes() for p in dest.iterdir()},self.source)
        again=self.cli("unpack",arch,dest)
        self.assertEqual(again.returncode,2)
        self.assertEqual({p.name:p.read_bytes() for p in dest.iterdir()},self.source)

    def test_existing_output_untouched(self):
        prior=self.folder/"existing.glbz"
        prior.write_bytes(b"placeholder")
        try_write=self.cli("pack",prior,self.b,self.a)
        self.assertEqual(try_write.returncode,2)
        self.assertEqual(prior.read_bytes(),b"placeholder")

    def test_corrupted_texture_with_valid_zip_crc(self):
        ent=self.entries.copy()
        key=next(k for k in ent if k.startswith("tex/"))
        ent[key]=ent[key][:-1] + bytes([ent[key][-1] ^ 1])
        self.rejects(encode_zip(ent.items()),"texture checksum mismatch")

    def test_corrupted_literal_with_valid_zip_crc(self):
        ent=self.entries.copy()
        raw=ent["glb/near.glb"]
        ent["glb/near.glb"]=raw[:-1]+bytes([raw[-1]^1])
        self.rejects(encode_zip(ent.items()),"GLB checksum")

    def test_mismatched_image_offset(self):
        self.rejects(self.manifest_edit(lambda m:m["models"][0]["textures"][0].__setitem__(0,0)),
                     "GLB checksum")

    def test_non_texture_pool_rejected_even_with_exact_model_hash(self):
        # Forge a structurally consistent archive by pooling the common GLB
        # magic bytes, not a texture. Decoded GLBs and their digests are exact.
        common=b"glTF"
        digest=t.sha(common)
        entries={}
        models=[]
        for n,x in self.source.items():
            entries["glb/"+n]=x[4:]
            models.append({"name":n,"bytes":len(x),"sha256":t.sha(x),"textures":[[0,digest]]})
        entries["tex/"+digest]=common
        entries["manifest.json"]=json.dumps({"schema":t.SCHEMA,"models":models}).encode()
        self.rejects(encode_zip(entries.items()),"pooled non-texture")

    def test_path_syntax_on_all_platforms(self):
        for name in ("../unit.glb","nested/unit.glb","nested\\unit.glb","NUL.glb","COM1.glb",
                     ".unit.glb","unit.gLb","C:unit.glb","unit.glb\0"):
            with self.subTest(name=name):
                def replace(m):
                    m["models"][0]["name"]=name
                self.rejects(self.manifest_edit(replace),"unsafe or malformed GLB output")

    def test_case_alias(self):
        f=self.folder/"Near.glb"
        f.write_bytes(self.a.read_bytes())
        with self.assertRaisesRegex(ValueError,"duplicate GLB names"):
            self.generate([self.a,f])

    def test_extra_member(self):
        extra=dict(self.entries, unrelated=b"metadata")
        self.rejects(encode_zip(extra.items()),"unexpected archive member")

    def test_duplicate_entry(self):
        with warnings.catch_warnings():
            warnings.simplefilter("ignore",UserWarning)
            data=encode_zip([*self.entries.items(),("manifest.json",b"x")])
        self.rejects(data,"duplicate")

    def test_duplicate_manifest_key(self):
        entries=self.entries.copy()
        entries["manifest.json"]=entries["manifest.json"][:-1]+b',"schema":"x"}'
        self.rejects(encode_zip(entries.items()),"duplicate JSON key")

    def test_truncated_archive(self):
        self.rejects(self.raw[:-4],"central directory")

    def test_symlink_member(self):
        f=io.BytesIO()
        with zipfile.ZipFile(f,"w") as z:
            for k,v in self.entries.items():
                if k == "glb/near.glb":
                    slot=zipfile.ZipInfo(k)
                    slot.create_system=3
                    slot.external_attr=(stat.S_IFLNK|0o777)<<16
                    z.writestr(slot,v)
                else:
                    t.put(z,k,v)
        self.rejects(f.getvalue(),"unsafe")

    def test_no_output_when_any_model_invalid(self):
        raw=self.manifest_edit(lambda m:m["models"][1].__setitem__("sha256","0"*64))
        source=self.folder/"invalid.glbz"
        source.write_bytes(raw)
        dest=self.folder/"invalid-review"
        self.assertEqual(self.cli("unpack",source,dest).returncode,2)
        self.assertFalse(dest.exists())
        self.assertFalse(list(self.folder.glob(".glb-staging-*")))

    def test_invalid_glb_subset(self):
        def use_uri(doc): doc["images"][0]["uri"]="image.png"
        def use_mime(doc): doc["images"][0]["mimeType"]="image/jpeg"
        def move_offset(doc): doc["bufferViews"][0]["byteOffset"]=2**31
        def overlap(doc):
            doc["bufferViews"].append({"buffer":0,"byteOffset":0,"byteLength":30})
            doc["images"].append({"mimeType":"image/png","bufferView":2})
        for mut,why in ((use_uri,"embedded image"),(use_mime,"image type"),
                        (move_offset,"out of bounds"),(overlap,"intersecting")):
            with self.subTest(why=why), self.assertRaisesRegex(ValueError,why):
                t.image_ranges(make_glb(5,b"",mut))
        with self.assertRaisesRegex(ValueError,"GLB header"):
            t.image_ranges(self.a.read_bytes() + b"x")


if __name__ == "__main__":
    unittest.main()
