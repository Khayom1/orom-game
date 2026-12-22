"""Pure layout tests plus optional source-match test in Blender --stage."""
import math
import unittest
from street_plan import *

class MapPlacement(unittest.TestCase):
    def test_local_basis(self):
        self.assertAlmostEqual(U[0]*N[0]+U[1]*N[1],0.)
        self.assertAlmostEqual(math.hypot(*N),1.)
        self.assertAlmostEqual(math.dist(position(L,0.),B),0.)
    def test_extent_and_density(self):
        lo,hi=DESIGN_STATION
        self.assertEqual(hi-lo,111.)
        self.assertGreaterEqual(lo,20.)
        self.assertGreaterEqual(L-hi,20.)
        self.assertEqual([q-p for p,q in zip(POLES,POLES[1:])],[27.]*4)
        for s in (*POLES,*TREES,*(s for p in DRAINS for s in p)):
            self.assertLessEqual(lo,s)
            self.assertLessEqual(s,hi)
        self.assertTrue(all(b-a==11. for a,b in DRAINS))
    def test_offset_and_inverse(self):
        self.assertGreater(abs(POLE_OFFSET)-.74,WALK_OUTER)
        self.assertGreater(abs(DRAIN_OFFSET)-.29,WALK_OUTER)
        self.assertGreater(TREE_OFFSET-2.6,WALK_OUTER)
        for s in POLES:
            self.assertLess(math.dist(station_and_offset(*position(s,POLE_OFFSET)),(s,POLE_OFFSET)),1e-9)

if __name__=='__main__':unittest.main()
