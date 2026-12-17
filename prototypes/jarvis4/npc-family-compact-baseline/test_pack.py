import io, json, struct, unittest, zipfile, zlib, random
from pack import build, embedded_ranges, restore, append

def png(x):
    def chunk(k,b):
        return struct.pack(">I",len(b))+k+b+struct.pack(">I",zlib.crc32(k+b))
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",1,1,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(bytes([0,x,x,x])))+chunk(b"IEND",b"")

def glb(pixel=7, *, external=False, offset=False, wrong=False, geometry=False, overlap=False):
    img=png(pixel); data=b"\x00\x00\x00\x00"+img; data+=b"\x00"*((-len(data))%4)
    entry={"mimeType":"image/jpeg" if wrong else "image/png","bufferView":0}
    if external: entry={"uri":"image.png"}
    g={"asset":{"version":"2.0"},"buffers":[{"byteLength":len(data)}],
       "bufferViews":[{"buffer":0,"byteOffset":4 if not offset else len(data),"byteLength":len(img)}],
       "images":[entry]}
    if geometry:
        idx=len(data);patch=random.Random(781).randbytes(4096);data+=patch
        g["buffers"][0]["byteLength"]=len(data)
        g["bufferViews"].append({"buffer":0,"byteOffset":idx if not overlap else idx-4,"byteLength":len(patch)})
    j=json.dumps(g).encode();j+=b" " *((-len(j))%4)
    return struct.pack("<4sII",b"glTF",2,28+len(j)+len(data))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(data),b"BIN\x00")+data

class Tests(unittest.TestCase):
    def test_identical_embedded_dedup(self):
        x={"a.glb":glb(),"b.glb":glb()}
        raw, report=build(x)
        self.assertEqual(report["unique_image_payloads"],1)
        self.assertEqual(report["embedded_image_slots"],2)
        self.assertTrue(report["all_reconstructed_bytes_identical"])
        self.assertEqual(restore(raw),x)
    def test_nonidentical_never_alias(self):
        inp={"a.glb":glb(7),"b.glb":glb(8)}
        r,e=build(inp);self.assertEqual(e["unique_image_payloads"],2);self.assertEqual(restore(r),inp)
    def test_order_determinism(self):
        d={"z.glb":glb(),"ab.glb":glb(1)}
        self.assertEqual(build(d),build(dict(reversed(list(d.items())))))
    def test_exact_shared_views_resave_and_shrink(self):
        x={"a.glb":glb(4,geometry=True),"b.glb":glb(5,geometry=True)}
        plain,_=build(x)
        compressed, report=build(x,share_repeated_views=True)
        self.assertEqual(report["shared_geometry_view_slots"],2)
        self.assertEqual(report["unique_shared_geometry_views"],1)
        self.assertEqual(report["unique_image_payloads"],2)
        self.assertLess(len(compressed),len(plain))
        self.assertEqual(restore(compressed),x)
    def test_refuse_overlap_in_view_mode(self):
        with self.assertRaises(ValueError): build({"a.glb":glb(geometry=True,overlap=True)},share_repeated_views=True)
    def test_reject_bad_glb_regions(self):
        for raw in (glb(external=True), glb(offset=True), glb(wrong=True), glb()[:-1], b"bad"):
            with self.subTest(n=len(raw)),self.assertRaises(ValueError):embedded_ranges(raw)
    def test_reject_unsafe_name(self):
        with self.assertRaises(ValueError):build({"../a.glb":glb()})
    def test_reject_wrong_image_against_manifest(self):
        raw,_=build({"a.glb":glb()})
        bad=io.BytesIO()
        with zipfile.ZipFile(io.BytesIO(raw)) as z,zipfile.ZipFile(bad,"w") as dst:
            for item in z.namelist():
                original=z.read(item)
                append(dst,item,(original[:-1]+b"?" if item.startswith("images/") else original))
        with self.assertRaises(ValueError):restore(bad.getvalue())
    def test_reject_digest_mismatch(self):
        raw,_=build({"a.glb":glb()})
        bad=io.BytesIO()
        with zipfile.ZipFile(io.BytesIO(raw)) as z,zipfile.ZipFile(bad,"w") as dst:
            for item in z.namelist():
                original=z.read(item)
                if item=="manifest.json":
                    doc=json.loads(original);doc["objects"][0]["sha256"]="0"*64;original=json.dumps(doc).encode()
                append(dst,item,original)
        with self.assertRaises(ValueError):restore(bad.getvalue())

if __name__ == "__main__": unittest.main()
