"""Synthetic Android binary XML exercises only the known quick-export defect."""
import struct
import tempfile
from pathlib import Path
from zipfile import ZipFile
import unittest

from tools.fix_sprint_preview_manifest import ANDROID, NO, PACKAGE, fix_axml, require_unsigned_layout

def doc(authority=None, exported=False, reverse=False, package=PACKAGE):
    string=[]
    def s(x):
        if x not in string: string.append(x)
        return string.index(x)
    def attr(ns, key, value, is_bool=False):
        ns=NO if ns is None else s(ns); key=s(key)
        xx=1 if value else 0
        idx=NO if is_bool else s(value)
        return struct.pack("<IIIHBBI",ns,key,idx,8,0,18 if is_bool else 3,xx if is_bool else idx)
    def node(name,kids=(),attrs=()):
        n=s(name)
        on=struct.pack("<HHIIIIIHHHHHH",0x102,16,36+len(attrs)*20,1,NO,NO,n,20,20,len(attrs),0,0,0)+b"".join(attrs)
        return on+b"".join(kids)+struct.pack("<HHIIIII",0x103,16,24,2,NO,NO,n)
    names=[("androidx.core.content.FileProvider",package+".fileprovider"),
           ("androidx.startup.InitializationProvider",authority or package+".fileprovider")]
    if reverse: names.reverse()
    nodes=[node("provider",attrs=[attr(ANDROID,"name",owner),attr(ANDROID,"authorities",a), attr(ANDROID,"exported",exported,True)])
           for owner,a in names]
    tree=node("manifest",kids=[node("application",kids=nodes)],attrs=[attr(None,"package",package)])
    offsets=[]; data=b""
    for x in string:
        offsets.append(len(data))
        data+=struct.pack("<H",len(x))+x.encode("utf-16-le")+b"\x00\x00"
    data+=b"\0"*(-len(data)%4)
    start=28+4*len(offsets)
    pool=struct.pack("<HHIIIIII",1,28,start+len(data),len(offsets),0,0,start,0)+b"".join(struct.pack("<I",o) for o in offsets)+data
    return struct.pack("<HHI",3,8,8+len(pool)+len(tree))+pool+tree

class ManifestCorrectionTests(unittest.TestCase):
    def test_collision_resolved_even_with_shared_index_and_reordered_providers(self):
        for reverse in (False,True):
            raw=doc(reverse=reverse)
            changed=fix_axml(raw)
            self.assertNotEqual(changed,raw)
            self.assertEqual(changed,fix_axml(changed))
            self.assertIn((PACKAGE+".androidx-startup").encode("utf-16-le"),changed)

    def test_correct_manifest_byte_identical(self):
        ok=doc(PACKAGE+".androidx-startup")
        self.assertEqual(fix_axml(ok),ok)

    def test_refuse_wrong_exported_foreign_authority_and_truncated_inputs(self):
        for data in [doc(package="org.example"),doc(exported=True),doc(authority="other.provider"),doc()[:-4]]:
            with self.subTest(prefix=data[:4]), self.assertRaises(ValueError):
                fix_axml(data)


class UnsignedLayoutTests(unittest.TestCase):
    def test_clean_export_and_reject_jar_signature_metadata(self):
        with tempfile.TemporaryDirectory() as tmp:
            apk=Path(tmp)/"fixture.apk"
            with ZipFile(apk,"w") as z: z.writestr("assets/_cl_",b"fixture")
            require_unsigned_layout(apk)
            with ZipFile(apk,"a") as z: z.writestr("META-INF/FIXTURE.SF",b"not a real signature")
            with self.assertRaisesRegex(ValueError,"signature metadata"):
                require_unsigned_layout(apk)

    def test_refuse_unrecognized_trailer_or_apk_signing_block(self):
        with tempfile.TemporaryDirectory() as tmp:
            apk=Path(tmp)/"fixture.apk"
            with ZipFile(apk,"w") as z: z.writestr("assets/_cl_",b"fixture")
            original=apk.read_bytes()
            for trailer,reason in [(b"synthetic padding", "Unexpected data"),(b"APK Sig Block 42","Signing Block")]:
                cd=original.index(b"PK\x01\x02")
                example=bytearray(original[:cd]+trailer+original[cd:])
                end=example.rfind(b"PK\x05\x06")
                struct.pack_into("<I",example,end+16,cd+len(trailer))
                apk.write_bytes(example)
                with self.assertRaisesRegex(ValueError,reason): require_unsigned_layout(apk)
