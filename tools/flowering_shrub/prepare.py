"""Prepare source plants from Poly Haven Shrub 01 (CC0), without the library display offsets.
Usage: python prepare.py SOURCE_DIR BAKE_DIR. Input digests are checked."""
import json,hashlib,sys,math
import numpy as np
from PIL import Image
from pathlib import Path
P=Path(sys.argv[1]); O=Path(sys.argv[2]); O.mkdir(exist_ok=True,parents=True)
d=json.loads((P/'plant.gltf').read_text())
srcbin=P/'shrub_01.bin'; diffuse=P/'shrub_01_diff_2k.jpg'; alpha=P/'alpha.png'
files=json.load(open(P/'files.json')); gltf=files['gltf']['2k']['gltf']
for f,md in ((P/'plant.gltf',gltf),(srcbin,gltf['include']['shrub_01.bin']),(diffuse,gltf['include']['textures/shrub_01_diff_2k.jpg']),(alpha,files['Alpha']['2k']['png'])):
 assert hashlib.md5(f.read_bytes()).hexdigest()==md['md5'],f
buf=srcbin.read_bytes()
def read(i):
 a=d['accessors'][i]; b=d['bufferViews'][a['bufferView']]; n={'VEC3':3,'VEC2':2,'SCALAR':1}[a['type']]
 return np.frombuffer(buf,dtype='<f4' if a['componentType']==5126 else '<u4',count=a['count']*n,offset=b['byteOffset']).copy().reshape(-1,n)
p,n,uv,ix=(read(i) for i in range(4));ix=ix.reshape(-1,3)
vgroup=np.digitize(p[:,0],[-2.2,-1.75,-1.45,-1.2,-1,-.74,-.44,-.14])
assert np.all(vgroup[ix]==vgroup[ix[:,:1]])
rgba=Image.open(diffuse).convert('RGBA'); rgba.putalpha(Image.fromarray(np.asarray(Image.open(alpha)).astype(np.float32).__truediv__(257).round().astype('uint8')))
rgba.save(O/'leaf.webp',lossless=True,method=6)
# Nine distinct specimen meshes were arranged in a row by the artist. Retain
# actual 3D floral heads, stems and foliage from six specimen placements.
plants=[(1,0,0,1.03,.16),(0,-.325,.16,.77,-.6),(8,.32,.12,.73,1.3),(6,.16,-.25,.69,2.8),(2,-.17,-.30,.77,2.1),(7,-.06,.30,.63,-1.45)]
out=[[] for _ in range(4)];offset=0
for s,x,z,height,ang in plants:
 ids=np.flatnonzero(vgroup==s); pp=p[ids].copy();lo=pp.min(0);hi=pp.max(0);pp-=np.array([(hi[0]+lo[0])/2,lo[1],(lo[2]+hi[2])/2]);pp*=height/(hi[1]-lo[1]);c=math.cos(ang);sn=math.sin(ang);R=np.array([[c,0,sn],[0,1,0],[-sn,0,c]])
 pp=pp@R.T+np.array([x,0,z]);ii=ix[vgroup[ix[:,0]]==s]; ii=np.searchsorted(ids,ii)
 for arr,lst in zip([pp,n[ids]@R.T,uv[ids],ii+offset],out):lst.append(arr)
 offset+=len(pp)
p,n,uv,i=[np.concatenate(zs) for zs in out]
np.savez(O/'specimen.npz',p=p.astype('f4'),n=n.astype('f4'),uv=uv.astype('f4'),i=i.astype('i4'))
print('original cluster tris',len(i),'bounds',p.min(0),p.max(0))
