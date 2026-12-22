import itertools,math,unittest
from panj_axes import probe_axes,columns,landmark
class AxisContracts(unittest.TestCase):
    def test_all_signed_interchange_axis_conventions(self):
        accepted=0
        for perm in itertools.permutations(range(3)):
            for sign in itertools.product((-1,1),repeat=3):
                a=list(zip(perm,sign));bounds=[sorted([-100*(2**i)*s,300*(2**i)*s]) for i,s in a]
                self.assertEqual(probe_axes(*zip(*bounds)),a)
                try:matrix=columns(a,145.49063)
                except ValueError:continue
                accepted+=1
                for src,expected in [((1,0,0),(0,1,0)),((0,1,0),(0,0,1)),((0,0,-1),(1,0,0))]:
                    basis=columns(a,0);v=[src[i]*s for i,s in a]
                    self.assertEqual(tuple(round(sum(v[k]*basis[k][j] for k in range(3))) for j in range(3)),expected)
        self.assertEqual(accepted,24)
    def test_reject_wrong_scale(self):
        with self.assertRaises(ValueError):probe_axes([-1,-2,-4],[3,6,12])
    def test_panj_authored_entrance(self):
        out=landmark([-4346.777,2988.501,0],[0,0,8.5],145.49063)
        self.assertLess(math.dist(out,[-3646.338,2506.934,0]),.15)
if __name__=='__main__':unittest.main()
