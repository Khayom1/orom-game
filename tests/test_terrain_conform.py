import sys,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from terrain_conform import TerrainConform

class TerrainConformTest(unittest.TestCase):
    def setUp(self):
        self.t=TerrainConform([0,30,60],[0,30,60],[[0,1,4],[1,14,2],[7,6,1]])

    def test_preserves_area_and_clearance_across_grid_and_diagonals(self):
        v,faces=self.t.project([(4,6),(58,6),(58,47),(4,47)],[(0,1,2,3)],.055)
        self.assertGreater(len(faces),8)
        area=0
        for ia,ib,ic in faces:
            a,b,c=(v[i] for i in (ia,ib,ic))
            area+=((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))*.5
            for weights in [(1/3,1/3,1/3),(.1,.7,.2),(.8,.1,.1)]:
                x,y,z=[sum(w*p[k] for w,p in zip(weights,(a,b,c))) for k in range(3)]
                self.assertAlmostEqual(z-self.t.height(x,y),.055,places=8)
        self.assertAlmostEqual(area,54*41,places=8)

    def test_paint_gives_2mm_at_diagonal(self):
        xy=[(2,1),(5,4),(7,8),(4,5)]
        road=self.t.project(xy,[(0,1,2,3)],.055)
        paint=self.t.project(xy,[(0,1,2,3)],.057)
        self.assertEqual(road[1],paint[1])
        for a,b in zip(road[0],paint[0]):
            self.assertEqual(a[:2],b[:2])
            self.assertAlmostEqual(b[2]-a[2],.002)

    def test_grid_boundary_and_outside(self):
        v,f=self.t.project([(-3,0),(30,0),(30,30),(-3,30)],[(0,1,2,3)],.055)
        self.assertEqual({(x,y) for x,y,z in v},{(0.,0.),(30.,0.),(30.,30.),(0.,30.)})
        self.assertEqual(len(f),2)
