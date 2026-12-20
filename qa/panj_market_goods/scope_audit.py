"""Compare a candidate glTF to its published native authoring model.
Six corner attributes, not just bounds or face counts, prove unedited geometry outside enrolled food boxes.
"""
import struct, json, sys, hashlib, collections
from pathlib import Path
import numpy as np
def read(p):
 b=Path(p).read_bytes();ln=struct.unpack_from('<I',b,12)[0];j=json.loads(b[20:20+ln]);data=memoryview(b)[28+ln:]
 assert len(j['meshes'])==1 and len(j['meshes'][0]['primitives'])==1 and len(j['materials'])==1
 p=j['meshes'][0]['primitives'][0]
 def ac(a):
  acc=j['accessors'][a];v=j['bufferViews'][acc['bufferView']];dt={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[acc['componentType']];d={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[acc['type']];return np.frombuffer(data,dtype=dt,count=d*acc['count'],offset=v.get('byteOffset',0)+acc.get('byteOffset',0)).reshape(-1,d)
 v=ac(p['attributes']['POSITION']);ii=ac(p['indices']).ravel().reshape(-1,3); rec=np.concatenate([x.view('u1').reshape(len(x),-1) for x in [v,ac(p['attributes']['NORMAL']),ac(p['attributes']['TEXCOORD_0']),ac(p['attributes']['COLOR_0'])]],axis=1)
 hs=tuple(hashlib.sha256(data[v.get('byteOffset',0):v.get('byteOffset',0)+v['byteLength']]).hexdigest() for img in j['images'] for v in [j['bufferViews'][img['bufferView']]])
 mid=v[ii].mean(axis=1); xyz=v[ii];lo=xyz.min(1);hi=xyz.max(1)
 tags=[]
 for r in (lo,hi):
  x,y,z=r.T;greens=(x>=2.3)&(x<=9.7)&(y>=.925-.005)&(y<1.55)&(z>=5.100)&(z<5.930)
  bread=(x>=-9.7)&(x<=-2.3)&(y>=.90)&(y<1.89)&(z>2.08)&(z<2.86);tags.append(greens.astype('u1')+2*bread.astype('u1'))
 cats=np.where(tags[0]==tags[1],tags[0],0)
 # Rotate around each triangle for comparison but do not ignore winding.
 def digest(k):
  rows=rec[ii[cats==k]];out=[]
  for vs in rows:
   verts=tuple(map(bytes,vs));out.append(min(verts[i:]+verts[:i] for i in range(3)))
  return collections.Counter(out)
 regions=[digest(k) for k in (0,1,2)]
 return hs,j['materials'],regions,len(ii),len(v),v.min(0),v.max(0)
d0,m0,t0,c0,n0,l0,h0=read(sys.argv[1]);d1,m1,t1,c1,n1,l1,h1=read(sys.argv[2])
assert m0==m1 and d0==d1 and np.array_equal(l0,l1) and np.array_equal(h0,h1)
reg=[{'name':k,'unchanged':sum((t0[i]&t1[i]).values()),'removed':sum((t0[i]-t1[i]).values()),'added':sum((t1[i]-t0[i]).values())} for i,k in enumerate(['outside-counter-goods','veg-crates','bread-trays'])]
print(json.dumps(dict(materials='unchanged 1',embedded_texture_sha256=d1,triangles=[c0,c1],vertices=[n0,n1],regions=reg,model_extents=[l1.tolist(),h1.tolist()]),indent=2))
assert reg[0]['added']==reg[0]['removed']==0 and min(reg[1]['added'],reg[2]['added'])>0
