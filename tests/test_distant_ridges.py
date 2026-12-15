"""Single bounded original skyline atlas, shared by lake and sky."""
from pathlib import Path
import hashlib,json,unittest
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
class DistantRidges(unittest.TestCase):
    def test_ridge_coverage_and_source_hash(self):
        directory=ROOT/'assets/surfaces'
        manifest=json.loads((directory/'distant_ridges.json').read_text())
        data=(directory/manifest['file']).read_bytes()
        self.assertEqual(hashlib.sha256(data).hexdigest(),manifest['sha256'])
        self.assertEqual(len(data),manifest['bytes'])
        self.assertEqual(manifest['license'],'CC0-1.0')
        with Image.open(directory/manifest['file']) as image:
            self.assertEqual(image.size,(4096,512))
            self.assertEqual(image.mode,'RGBA')
            alpha=image.getchannel('A')
            self.assertEqual(alpha.crop((0,0,4096,1)).getextrema(),(0,0))
            self.assertEqual(alpha.crop((0,511,4096,512)).getextrema(),(255,255))
            self.assertGreater(len(set(alpha.crop((0,260,4096,261)).getdata())),1)
