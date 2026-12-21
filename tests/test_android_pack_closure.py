import hashlib
import io
import struct
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from tools.android.verify_pack_closure import compare, packed_entries, resource_files


def fixtures(root, asset=b'art', content=b'art', omit=False):
    pck,apk=root/'game.pck',root/'game.apk'
    key=b'game/house.scn'
    head=struct.pack('<4sIIIIIQQ',b'GDPC',3,4,6,3,2,112,112+len(asset))
    table=(struct.pack('<II',1,len(key))+key+
           struct.pack('<QQ16sI',0,len(asset),hashlib.md5(asset).digest(),0))
    pck.write_bytes(head.ljust(112,b'\0')+asset+table)
    with ZipFile(apk,'w') as z:
        if not omit:z.writestr('assets/game/house.scn',content)
    return pck,apk,hashlib.sha256(pck.read_bytes()).hexdigest()


class ClosureTests(unittest.TestCase):
    def test_exact_and_changed_same_size(self):
        with tempfile.TemporaryDirectory() as t:
            root=Path(t)
            self.assertEqual(compare(*fixtures(root))['matching_pck_resources'],1)
            with self.assertRaisesRegex(ValueError,'bytes differ'):
                compare(*fixtures(root,content=b'Art'))
            with self.assertRaisesRegex(ValueError,'missing expected'):
                compare(*fixtures(root,omit=True))

    def test_wrong_recorded_pack(self):
        with tempfile.TemporaryDirectory() as t:
            p,a,_=fixtures(Path(t))
            with self.assertRaisesRegex(ValueError,'Wrong source'):
                compare(p,a,'0'*64)

    def test_invalid_or_unsupported_index(self):
        with self.assertRaises(ValueError):
            list(packed_entries(io.BytesIO(b'bad')))
        h=struct.pack('<4sIIIIIQQ',b'GDPC',3,4,6,3,3,112,112)
        with self.assertRaisesRegex(ValueError,'unencrypted'):
            list(packed_entries(io.BytesIO(h)))

    def test_resource_table_exact_missing_and_empty(self):
        dump='(hdpi) (file) res/img/icon.webp\n(anydpi) (file) res/mipmap/themed.xml type=XML'
        self.assertEqual(resource_files(dump,['res/img/icon.webp','res/mipmap/themed.xml']),2)
        with self.assertRaisesRegex(ValueError,'res/mipmap/themed.xml'):
            resource_files(dump,['res/img/icon.webp'])
        with self.assertRaisesRegex(ValueError,'Empty/unrecognized'):
            resource_files('',[])


if __name__=='__main__':
    unittest.main()
