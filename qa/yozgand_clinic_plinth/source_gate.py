"""Independent single-asset invariants; compare the accepted clinic to the two-panel pass."""
import hashlib,io,json,pathlib,struct,sys
import numpy as np
from PIL import Image
def parse(p):
    d=pathlib.Path(p).read_bytes();n=struct.unpack_from('<I',d,12)[0];return (json.loads(d[20:20+n]),d[28+n:])
def views(pair):
    g,body=pair;return [body[b.get('byteOffset',0):b.get('byteOffset',0)+b['byteLength']] for b in g['bufferViews']]
def accessor(pair,idx):
    g,body=pair;a=g['accessors'][idx];v=g['bufferViews'][a['bufferView']]
    dtype=np.dtype({5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]);w={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
    return np.ndarray((a['count'],w),dtype=dtype,buffer=body,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',dtype.itemsize*w),dtype.itemsize))
def main(p,q):
    A,B=parse(p),parse(q);g,h=A[0],B[0];va,vb=views(A),views(B)
    assert len(va)==len(vb) and g['images']==h['images'] and g['materials']==h['materials'] and g['meshes']==h['meshes'] and g['nodes']==h['nodes']
    for im in g['images']: assert va[im['bufferView']]==vb[im['bufferView']]
    alltris=[0,0];surfs=0;verts=[0,0];changed_faces=[]
    for n in g['nodes']:
        for pr in g['meshes'][n['mesh']]['primitives']:
            surfs+=1;ia=accessor(A,pr['indices']).reshape(-1,3);ib=accessor(B,pr['indices']).reshape(-1,3)
            for i,T in enumerate((ia,ib)):alltris[i]+=len(T)
            pa=accessor(A,pr['attributes']['POSITION']);pb=accessor(B,pr['attributes']['POSITION'])
            for i,P in enumerate((pa,pb)):verts[i]+=len(P)
            assert np.array_equal(ia,ib[:len(ia)])
            if n['name']!='yard' or pr.get('material',0)!=0:
                assert np.array_equal(ia,ib)
                for idx in pr['attributes'].values(): assert np.array_equal(accessor(A,idx),accessor(B,idx))
                continue
            moved=np.nonzero((pa!=pb[:len(pa)]).any(axis=1))[0]
            assert len(moved)==4 and np.allclose(np.sort(pa[moved,0]),[-14.,-1.68,1.68,9.])
            assert np.allclose(pa[moved,1:],0.) and np.allclose(pb[moved,1],.24) and np.allclose(pb[moved,2],0)
            assert len(pb)-len(pa)==8 and len(ib)-len(ia)==4 and np.array_equal(ia,ib[:len(ia)])
            for name,idx in pr['attributes'].items():
                U,V=accessor(A,idx),accessor(B,idx);change=np.nonzero((U!=V[:len(U)]).any(axis=1))[0]
                if name=='NORMAL':assert len(change)==0
                else:assert np.array_equal(change,moved)
            affected=np.isin(ia,moved).any(axis=1);old=pa[ia[affected]];new=pb[np.concatenate((ib[:len(ia)][affected],ib[len(ia):]))]
            assert len(old)==4 and len(new)==8 and np.allclose(new[:,:,2],0.)
            def signed(x):return np.cross(x[:,1]-x[:,0],x[:,2]-x[:,0])[:,2]/2
            assert np.all(signed(old)>0.) and np.all(signed(new)>0.) and np.isclose(signed(old).sum(),signed(new).sum())
            for xx in ([-14.,-1.68],[1.68,9.]):
                keep=np.isclose(new[:,:,0].min(1),xx[0]) & np.isclose(new[:,:,0].max(1),xx[1])
                assert keep.sum()==4 and np.isclose(signed(new[keep]).sum(),(xx[1]-xx[0])*1.43)
                assert np.count_nonzero(np.isclose(new[keep,:,1].max(1),.24))==2
                assert np.count_nonzero(np.isclose(new[keep,:,1].min(1),.24))==2
    assert alltris==[6286,6290] and surfs==5
    print(json.dumps({'only_two_street_front_panels_changed':True,'both_images_byte_identical':True,'protected_gate_roof_signs_window_leaf_material':True,'surfaces':surfs,'triangle_counts':alltris,'vertex_records':verts,'panel_height_m':1.43,'joint_height_m':.24,'coplanar_face_overlap':False,'source_bytes':[pathlib.Path(v).stat().st_size for v in (p,q)]},indent=2))
if __name__=='__main__':main(*sys.argv[1:3])
