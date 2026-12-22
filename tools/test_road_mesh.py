import math,unittest
from collections import Counter
from dataclasses import replace
from road_mesh import RoadSpec,build,local_points

S=RoadSpec("synthetic-fixture",6.4,"design-assumption","asphalt","design-assumption",
           "design-assumption","synthetic only; no real geography","local synthetic datum")
def area(m):
    v=m.vertices
    return .5*sum((v[b][0]-v[a][0])*(v[c][1]-v[a][1])-(v[b][1]-v[a][1])*(v[c][0]-v[a][0]) for a,b,c in m.triangles)

class Roads(unittest.TestCase):
    def assert_strip(self,m):
        self.assertGreater(area(m),0.)
        edges=Counter(tuple(sorted(e)) for a,b,c in m.triangles for e in ((a,b),(b,c),(c,a)))
        self.assertLessEqual(max(edges.values()),2)
        counts=Counter(k for e,n in edges.items() if n==1 for k in e)
        self.assertTrue(all(n==2 for n in counts.values()))
        self.assertEqual(len(m.vertices)-len(edges)+len(m.triangles),1)
    def test_flat_ends_exact_lane_width_and_height(self):
        m=build([(0,0,2),(20,0,3)],S)
        self.assertEqual(m.vertices,[(0.,3.2,2.),(0.,-3.2,2.),(20.,3.2,3.),(20.,-3.2,3.)])
        self.assertAlmostEqual(area(m),128)
        self.assert_strip(m)
    def test_left_and_right_90(self):
        for sign in (-1,1):
            with self.subTest(sign=sign):
                m=build([(0,0,0),(20,0,1),(20,20*sign,2)],S)
                self.assertEqual(m.metadata["bevel_count"],0);self.assertAlmostEqual(area(m),256)
                self.assert_strip(m)
    def test_deep_corner_bevel_both_hands(self):
        for sign in (-1,1):
            with self.subTest(sign=sign):
                m=build([(0,0,0),(45,0,0),(9,sign*28,0)],S,miter_limit=1.2)
                self.assertEqual(m.metadata["bevel_count"],1);self.assertEqual(len(m.triangles),5)
                self.assert_strip(m)
    def test_reversed_and_projected_rebased(self):
        p=[(250,800,300),(265,798,301),(278,798,299)]
        f=build(p,S,origin=(250,800,294));r=build(p[::-1],S,origin=(250,800,294))
        self.assertEqual(f.centerline_m[0],(0.,0.,6.))
        self.assertEqual(set(f.vertices),set(r.vertices))
        self.assertAlmostEqual(area(f),area(r))
    def test_coordinate_input_wgs84(self):
        origin=(69.,37.25,350.);points=[origin,(69.001,37.25,355.),(69.002,37.251,356.)]
        p=local_points(points,"wgs84-lonlat",origin)
        self.assertEqual(p[0],(0.,0.,0.));self.assertTrue(88<p[1][0]<90)
        self.assertTrue(110<p[2][1]<112); self.assertEqual(p[2][2],6.)
        self.assert_strip(build(points,S,origin=origin,frame="wgs84-lonlat"))
    def test_duplicate_points_preserve_grade(self):
        m=build([(0,0,0),(0,0,0),(20,0,1)],S)
        self.assertEqual(m.metadata["collapsed_duplicate_samples"],1)
        with self.assertRaisesRegex(ValueError,"vertical discontinuity"):
            build([(0,0,0),(0,0,1),(20,0,2)],S)
    def test_tight_uturn_refused(self):
        with self.assertRaisesRegex(ValueError,"U-turn"):
            build([(0,0,0),(20,0,0),(0,.0001,0)],S)
    def test_crossing_road_refused(self):
        with self.assertRaisesRegex(ValueError,"cross"):
            build([(0,0,0),(20,14,1),(0,14,2),(20,0,3)],S)
    def test_dense_simple_arc(self):
        p=[(22*math.sin(i*.022),22*(1-math.cos(i*.022)),i*.01) for i in range(121)]
        m=build(p,S);self.assert_strip(m)
        self.assertAlmostEqual(area(m),S.paved_width_m*m.metadata["len_xy_m"],places=5)
    def test_unknown_is_not_asphalt(self):
        with self.assertRaisesRegex(ValueError,"remain unknown"):
            build([(0,0,0),(20,0,0)],replace(S,surface_basis="unknown"))
        m=build([(0,0,0),(20,0,0)],replace(S,surface_basis="unknown",surface="unknown"))
        self.assertEqual(m.metadata["surface"],"unknown")
    def test_antipode_cannot_alias_to_local_tangent_origin(self):
        with self.assertRaisesRegex(ValueError,"unsupported|extent"):
            local_points([(-111.,-37.25,0.)],"wgs84-lonlat",(69.,37.25,0.))
    def test_no_fake_geo_origin(self):
        with self.assertRaisesRegex(ValueError,"explicit shared origin"):
            build([(0,0,0),(.001,0,0)],S,frame="wgs84-lonlat")

if __name__=="__main__":unittest.main()
