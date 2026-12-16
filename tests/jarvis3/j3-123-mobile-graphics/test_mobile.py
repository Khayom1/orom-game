"""Independent source and planning checks for the detached render surrogate."""
import json
import os
from pathlib import Path
import unittest

import native_prepare
import render_ab
import sources
import village

REPO=Path(os.environ["OROM_PRODUCER_GIT_DIR"])


class MobileReference(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pins=sources.load_pins(REPO)
        cls.placed=village.village()
        cls.full=village.plan(cls.placed,True)
        cls.lod=village.plan(cls.placed,False)

    def test_repeatable_fixed_seed(self):
        self.assertEqual(self.placed,village.village(village.SEED))
        self.assertNotEqual(self.placed,village.village(village.SEED+1))

    def test_all_producer_sha_bound(self):
        self.assertEqual(sum(map(len,self.pins.values())),21)

    def test_all_pinned_asset_roots_separate(self):
        self.assertEqual(len(self.pins),6)
        self.assertTrue(all("references" not in n or "fog.tscn" in payload
                            for n,payload in self.pins.items()))

    def test_moved_blob_refuses_before_execution(self):
        known=json.loads(sources.PINS.read_text())["j3-008-tajik-house-exterior"]["files"]["courtyard_facade.gltf"]
        original=self.pins["j3-008-tajik-house-exterior"]["courtyard_facade.gltf"]
        with self.assertRaisesRegex(ValueError,"producer payload mismatch"):
            sources.verify_digest("house",known,original[:-1]+b"?")

    def test_wind_profile_negative(self):
        actual=self.pins["j3-122-vegetation-wind-preview"]["phase.gd"]
        with self.assertRaisesRegex(ValueError,"profile mismatch"):
            sources.verify_wind(actual.replace(b"0.15",b"0.17",1))

    def test_fog_profile_negative(self):
        original=self.pins["j3-013-lighting-references"]
        with self.assertRaisesRegex(ValueError,"fog variant mismatch"):
            sources.verify_light(original|{"fog.tscn":original["fog.tscn"].replace(b"fog_enabled = true",
                                                                                 b"fog_enabled = false")})

    def test_instance_count_and_exclusive_ids(self):
        self.assertEqual(len(self.placed),399)
        self.assertEqual(len({p.token for p in self.placed}),399)
        self.assertEqual(sum(p.kind=="courtyard_facade" for p in self.placed),30)
        for p in self.full,self.lod:
            self.assertEqual({x.token for rows in p.values() for x in rows},set(range(399)))
            self.assertEqual(sum(map(len,p.values())),399)

    def test_lod_does_not_change_transforms_or_classes(self):
        a={x.token:x.transform() for g in self.full.values() for x in g}
        b={x.token:x.transform() for g in self.lod.values() for x in g}
        self.assertEqual(a,b)
        for key,rows in self.lod.items():
            for x in rows:
                if x.kind in village.FAR_METRES:
                    self.assertEqual(key[0].endswith("_far"),x.metres()>=village.FAR_METRES[x.kind])
                else:
                    self.assertEqual(key[0],x.kind)

    def test_chunk_sizes_and_partitioning(self):
        self.assertEqual((len(self.full),len(self.lod)),(79,83))
        self.assertLessEqual(max(map(len,self.lod.values())),64)
        self.assertTrue(all(x.cell()==key[1:] for key,rows in self.lod.items() for x in rows))

    def test_mask_has_no_ground_and_same_nonterrain_ids(self):
        o=village.plan(self.placed,False,True)
        self.assertEqual(sum(map(len,o.values())),398)
        self.assertNotIn("ground",[k[0] for k in o])

    def test_native_plan_preserves_solo_and_chunk_layout(self):
        wire=native_prepare.wire_plan(self.placed)
        for lev,expected in (("full",79),("mixed",83)):
            self.assertEqual(len(wire[lev]),expected)
            out={i["id"]:(*i["origin"],i["scale"]) for g in wire[lev] for i in g["entries"]}
            self.assertEqual(out,{x.token:x.transform() for x in self.placed})

    def test_render_parity_rejects_omission(self):
        a=bytes.fromhex("102030ff201030ff000000ff")
        b=bytes.fromhex("102030ff102030ff000000ff")
        d=render_ab.diff(a,b)
        self.assertEqual(d["pixels_changed"],1)
        self.assertGreater(d["rgb_mae_normalized"],0)
        self.assertEqual(render_ab.diff(a,a)["pixels_changed"],0)

    def test_mask_change_and_empty_mask_refusal(self):
        a=bytes.fromhex("000000ff111111ff333333ff")
        b=bytes.fromhex("000000ff000000ff333333ff")
        self.assertEqual(render_ab.occupancy(a,b)["iou"],.5)
        with self.assertRaisesRegex(ValueError,"empty foreground"):
            render_ab.occupancy(bytes.fromhex("000000ff"),bytes.fromhex("000000ff"))

    def test_camera_matrix_has_positive_clip_depth_for_focus(self):
        m=render_ab.projection(784,450)
        v=(*village.CENTRE,1.)
        result=[sum(m[j*4+i]*v[j] for j in range(4)) for i in range(4)]
        self.assertAlmostEqual(result[0],0.,places=6)
        self.assertAlmostEqual(result[1],0.,places=6)
        self.assertGreater(result[3],0)
        self.assertLess(abs(result[2]),result[3])

    def test_sample_statistics_are_robust_over_sorted_labels(self):
        o=render_ab.stats([10.,1.,2.,3.,4.,5.])
        self.assertEqual(o["median_ms"],3.5)
        self.assertEqual(o["p90_ms"],10.)
        self.assertEqual(o["min_ms"],1.)
        self.assertEqual(o["max_ms"],10.)

    def test_authored_floor_normals_face_up(self):
        rows=village.ground_rows()
        for i in (0,3):
            a,b,c=(r[:3] for r in rows[i:i+3])
            u=tuple(y-x for x,y in zip(a,b))
            v=tuple(y-x for x,y in zip(a,c))
            self.assertGreater(render_ab.cross(u,v)[1],0.0)


if __name__=="__main__":
    unittest.main()
