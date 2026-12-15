"""Shipping-asset contracts, not gameplay substitutes (see qa/vehicle_test.gd)."""
from pathlib import Path
import hashlib,json,struct,unittest
ROOT=Path(__file__).resolve().parents[1]
class VehicleAssets(unittest.TestCase):
    def test_authored_gltf_contains_every_moving_assembly_and_is_bounded(self):
        directory=ROOT/'assets/vehicles'
        manifest=json.loads((directory/'manifest.json').read_text())
        data=(directory/manifest['file']).read_bytes()
        self.assertEqual(hashlib.sha256(data).hexdigest(),manifest['sha256'])
        self.assertEqual(len(data),manifest['bytes'])
        self.assertEqual(data[:4],b'glTF')
        size=struct.unpack_from('<I',data,12)[0]
        doc=json.loads(data[20:20+size])
        names={node['name'] for node in doc['nodes']}
        self.assertTrue({'DoorFL','DoorFR','DoorRL','DoorRR','Hood','Tailgate','WheelFL','WheelFR','WheelRL','WheelRR','Steering','WiperL','WiperR','Cabin'}<=names)
        triangles=sum(doc['accessors'][primitive['indices']]['count']//3 for mesh in doc['meshes'] for primitive in mesh['primitives'])
        self.assertEqual(triangles,manifest['triangles'])
        self.assertLess(triangles,70000)
        self.assertLess(len(data),3500000)
        self.assertEqual(manifest['license'],'CC0-1.0')
        self.assertTrue(all('uri' not in image for image in doc.get('images',[])))
        self.assertFalse(any('uri' in buf for buf in doc['buffers']))
    def test_offline_sounds_have_hashes_and_original_provenance(self):
        directory=ROOT/'assets/vehicles/audio'
        manifest=json.loads((directory/'manifest.json').read_text())
        self.assertEqual({x['file'] for x in manifest['samples']},{'engine.ogg','tyres.ogg','open.ogg','latch.ogg','horn.ogg'})
        for item in manifest['samples']:
            data=(directory/item['file']).read_bytes()
            self.assertEqual(data[:4],b'OggS')
            self.assertEqual(hashlib.sha256(data).hexdigest(),item['sha256'])
            self.assertEqual(item['bytes'],len(data))
            self.assertEqual(item['license'],'CC0-1.0')
            self.assertGreater(item['duration_seconds'],.25)
