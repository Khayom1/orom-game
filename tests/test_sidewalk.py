import struct,unittest,zlib
import numpy as np
from panj_sidewalk_material import bake,png,project_uv,TILE_METERS

class TestPanjSidewalk(unittest.TestCase):
    def test_material_payload_deterministic_and_compact(self):
        a,b=bake(256),bake(256)
        self.assertEqual(set(a),set(b));self.assertEqual(len(a),5)
        for k,v in a.items():
            self.assertEqual(v.shape,(256,256,3))
            self.assertTrue(np.array_equal(v,b[k]),k)
            p=png(v)
            self.assertEqual(p[:8],b'\x89PNG\r\n\x1a\n')
            self.assertEqual(struct.unpack_from('>II',p,16),(256,256))
        self.assertLess(sum(len(png(x)) for x in a.values()),600000)
    def test_contrast_and_roughness(self):
        a=bake(256);top=a['Panj_Walk_Concrete_basecolor'];curb=a['Panj_Walk_Precast_basecolor']
        seam=a['Panj_Walk_Seam_basecolor'];orm=a['Panj_Walk_aggregate_mr']
        self.assertGreater(np.mean(top),np.mean(curb));self.assertGreater(np.mean(curb),np.mean(seam))
        self.assertGreater(top[:,:,0].std(),1.0);self.assertLess(top[:,:,0].std(),13.0)
        self.assertTrue(np.all(orm[:,:,0]==255));self.assertTrue(np.all(orm[:,:,2]==0))
        self.assertGreater(orm[:,:,1].max(),orm[:,:,1].min()+20)
    def test_normal_is_unit_and_tileable(self):
        n=bake(512)['Panj_Walk_aggregate_normal'].astype(float)/127.5-1
        self.assertLess(np.abs(np.linalg.norm(n,axis=-1)-1.).max(),.013)
        for axis in (0,1):
            diff=np.abs(np.roll(n,1,axis=axis)-n).mean(axis=-1)
            seam=diff[0,:] if axis==0 else diff[:,0]
            self.assertLess(seam.mean(),1.3*diff.mean())
    def test_horizontal_and_vertical_keep_metric_scale(self):
        m=TILE_METERS
        self.assertEqual(project_uv((2*m,m,0),(0,0,1)),(2.,1.))
        self.assertEqual(project_uv((0,2*m,m),(1,0,0)),(2.,1.))
        self.assertEqual(project_uv((2*m,0,m),(0,1,0)),(-2.,1.))
        self.assertEqual(project_uv((2*m,0,m),(0,-1,0)),(2.,1.))
if __name__=='__main__':unittest.main()
