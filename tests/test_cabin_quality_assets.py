"""Original artwork/provenance contracts; native car behaviour has separate QA."""
import base64
import copy
import hashlib
import json
import math
import unittest
import xml.etree.ElementTree as ET
from tools import cabin_quality_assets as assets
from tools import cabin_quality_model_patch as models
from tools import steering_quality_rim_patch as rim


class CabinArtwork(unittest.TestCase):
    def test_generated_atlas_matches_actual_source_and_provenance(self):
        actual=(assets.OUT/'dial_faces.svg').read_bytes()
        manifest=json.loads((assets.OUT/'manifest.json').read_text())
        self.assertEqual(actual,assets.artwork().encode())
        self.assertEqual(manifest,assets.manifest())
        self.assertEqual(hashlib.sha256(actual).hexdigest(),manifest['sha256'])
        self.assertEqual(manifest['license'],'CC0-1.0')

    def test_atlas_is_small_original_vector_content_without_external_font_or_images(self):
        raw=(assets.OUT/'dial_faces.svg').read_text()
        tree=ET.fromstring(raw)
        self.assertEqual((tree.get('width'),tree.get('height')),('512','256'))
        self.assertLess(len(raw.encode()),24000)
        self.assertLess(assets.manifest()['uncompressed_rgba_mip_budget_bytes'],700000)
        self.assertFalse(any(n.tag.rsplit('}',1)[-1] in ('image','text','script','foreignObject') for n in tree.iter()))
        self.assertFalse(any(k.rsplit('}',1)[-1]=='href' for n in tree.iter() for k in n.attrib))

    def test_calibration_has_real_units_and_monotonic_endpoint_markings(self):
        self.assertEqual(assets.SPEED_MAX_KPH,120)
        self.assertEqual(assets.RPM_MAX,6000)
        for maximum in [assets.SPEED_MAX_KPH,assets.RPM_MAX]:
            self.assertAlmostEqual(math.degrees(assets.angle(0,maximum)),215)
            self.assertAlmostEqual(math.degrees(assets.angle(maximum/2,maximum)),90)
            self.assertAlmostEqual(math.degrees(assets.angle(maximum,maximum)),-35)
            angles=[assets.angle(maximum*i/100,maximum) for i in range(101)]
            self.assertTrue(all(a>b for a,b in zip(angles,angles[1:])))
            self.assertEqual(assets.angle(-1,maximum),assets.angle(0,maximum))
            self.assertEqual(assets.angle(maximum*2,maximum),assets.angle(maximum,maximum))

    def test_every_displayed_unit_glyph_is_explicit_original_path(self):
        for c in '0123456789km/hRPM×':
            self.assertTrue(assets.GLYPHS[c].startswith('M'))
        tree=ET.fromstring((assets.OUT/'dial_faces.svg').read_text())
        labels={node.get('aria-label') for node in tree.iter() if node.get('aria-label')}
        self.assertTrue({'km/h','RPM','×1000','0','20','40','60','80','100','120','1','2','3','4','5','6'}<=labels)


class CabinModelScope(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.records=json.loads(models.PROOF.read_text())['models']

    def test_both_source16_models_reconstruct_exactly_and_only_dial_indices_change(self):
        self.assertEqual({r['path'] for r in self.records},set(models.MODELS))
        successors = {row['path']: row for row in rim.check_all()}
        for r in self.records:
            with self.subTest(path=r['path']):
                raw=(models.ROOT/r['path']).read_bytes()
                # Compare each phase against its own input. The current GLB
                # must first reproduce the exact, independently pinned rim patch.
                current,_,_=models.unpack(raw)
                prior = rim.restore_prior(successors[r['path']], raw)
                doc,blob,_=models.unpack(prior)
                original=models.pack(base64.b64decode(r['original_json_base64']),blob[:r['original_binary_prefix_bytes']])
                source,old_blob,_=models.unpack(original)
                self.assertEqual(models.sha(original),models.MODELS[r['path']][0])
                self.assertEqual(models.validate(r,raw),sum(models.MODELS[r['path']][1].values()))
                self.assertEqual(blob[:len(old_blob)],old_blob)
                self.assertEqual(doc['nodes'],source['nodes'])
                self.assertEqual(doc['materials'],source['materials'])
                self.assertEqual(doc.get('skins'),source.get('skins'))
                self.assertEqual(doc.get('animations'),source.get('animations'))
                self.assertEqual(doc['accessors'][:len(source['accessors'])],source['accessors'])
                cabin=next(n['mesh'] for n in source['nodes'] if n.get('name')=='Cabin')
                changed={c['primitive'] for c in r['changed_cabin_primitives']}
                for mesh_id,mesh in enumerate(source['meshes']):
                    for primitive_id,p in enumerate(mesh['primitives']):
                        if mesh_id!=cabin or primitive_id not in changed:
                            self.assertEqual(doc['meshes'][mesh_id]['primitives'][primitive_id],p)
                manifest=json.loads((models.ROOT/r['path']).with_name('manifest.json').read_text())
                self.assertEqual((manifest['bytes'],manifest['sha256'],manifest['triangles']),
                                 (len(raw),models.sha(raw),models.triangles(current)))

    def test_model_scope_rejects_unrelated_hinge_material_or_position_change(self):
        r=self.records[0]
        raw=(models.ROOT/r['path']).read_bytes()
        doc,blob,_=models.unpack(raw)
        for kind in ('hinge','material','position'):
            with self.subTest(kind=kind):
                changed=copy.deepcopy(doc);data=bytearray(blob)
                if kind=='hinge':
                    next(n for n in changed['nodes'] if n.get('name')=='DoorFL')['translation'][0]+=.01
                elif kind=='material':
                    changed['materials'][0]['name']='Out of scope alteration'
                else:
                    p=changed['meshes'][0]['primitives'][0]
                    a=changed['accessors'][p['attributes']['POSITION']]
                    offset=changed['bufferViews'][a['bufferView']].get('byteOffset',0)+a.get('byteOffset',0)
                    data[offset]^=1
                bad=models.pack(json.dumps(changed,separators=(',',':')).encode(),bytes(data))
                with self.assertRaises(ValueError):models.validate(r,bad)

    def test_model_scope_rejects_changed_new_indices_and_forged_proof(self):
        r=self.records[1]
        doc,blob,_=models.unpack((models.ROOT/r['path']).read_bytes())
        data=bytearray(blob)
        a=doc['accessors'][r['changed_cabin_primitives'][0]['new_accessor']]
        offset=doc['bufferViews'][a['bufferView']]['byteOffset']
        data[offset]^=1
        bad=models.pack(json.dumps(doc,separators=(',',':')).encode(),bytes(data))
        with self.assertRaises(ValueError):models.validate(r,bad)
        forged=copy.deepcopy(r);forged['removed_triangles']+=1
        with self.assertRaises(ValueError):models.validate(forged)


if __name__=='__main__':unittest.main()
