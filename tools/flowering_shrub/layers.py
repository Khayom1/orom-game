"""Retain source stem centerlines and bake real flower clusters into localized 3-D crossed caps.
Deps: numpy, Pillow, scipy and the tiny source-triangle projection in portraits.c."""
import numpy as np,json,sys,ctypes as ct,math
from pathlib import Path
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
from scipy.ndimage import distance_transform_edt
from PIL import Image
o=Path(sys.argv[1]);D=np.load(o/'specimen.npz');p=D['p'];n=D['n'];uv=D['uv'];i=D['i'];src=np.array(Image.open(o/'leaf.webp').convert('RGBA'));lib=ct.CDLL(str(o.resolve()/'portraits.so'))
def components(edges,n):return connected_components(coo_matrix((np.ones(len(edges)),edges.T),shape=(n,n)),directed=False)[1]
v,rem=np.unique(p.round(5),axis=0,return_inverse=True);E=rem[i[:,[0,1,1,2,2,0]]].reshape(-1,2);lab=components(E,len(v))[rem[i[:,0]]];groups=np.split(np.argsort(lab),np.cumsum(np.bincount(lab))[:-1])
bud=[];stem=[];leaf=[]
for g in groups:
 if len(g) in [36,12,232,72,54]:bud.append(i[g])
 elif uv[i[g],1].mean()>.84:stem.append(i[g])
 else:leaf.extend(g)
leafi=i[leaf]; np.savez(o/'leaves.npz',p=p,n=n,uv=uv,i=leafi)
def fresh():return dict(v=[],n=[],uv=[],i=[],pict=[])
def vert(d,v,normal,u,portrait=0):
 d['v'].append(list(map(float,v)));d['n'].append(list(map(float,normal)));d['uv'].append(list(map(float,u)));d['pict'].append(portrait)
def triangle(d,a,b,c): d['i'].extend((a,c,b))
S=fresh()
for ids in stem:
 ids=np.unique(ids); U=uv[ids,0];ix=np.argsort(U);rings=np.split(ix,np.flatnonzero(np.diff(U[ix])>.003)+1);rings=[q for q in rings if len(q)>=3]
 if len(rings)<2: # fallback: source islands where no ring symmetry exists
  continue
 R=[]
 for q in rings:
  pts=ids[q];ang=uv[pts,1];center=(p[pts].min(0)+p[pts].max(0))*.5;angmin=ang.min();ar=ang.max()-angmin
  R.append([pts[np.argmin(abs(ang-(angmin+t*ar)))] for t in [0,1/3,2/3,1.]])
 base=len(S['v']);keep=np.unique(np.r_[np.arange(0,len(R),2),len(R)-1])
 for jj,j in enumerate(keep):
  for idx in R[j]:vert(S,p[idx],n[idx],uv[idx])
  if jj:
   a=base+(jj-1)*4
   for k in range(3):triangle(S,a+k,a+k+4,a+k+1);triangle(S,a+k+1,a+k+4,a+k+5)
cent=np.array([p[x].reshape(-1,3).mean(0) for x in bud]);lab=components(cKDTree(cent).query_pairs(.03,output_type='ndarray'),len(cent));B=fresh()
full=np.array(Image.open(o/'far.webp').convert('RGBA'));atlas=np.zeros((768,512,4),dtype='u1');atlas[:256]=full
for s in range(int(lab.max()+1)):
 ids=np.concatenate([bud[j] for j in np.flatnonzero(lab==s)]);verts=p[ids].reshape(-1,3);lo=verts.min(0);hi=verts.max(0);center=(lo+hi)*.5;center[1]=lo[1]-.001
 pp=np.ascontiguousarray(p-center);r=max(abs((verts-center)[:,[0,2]]).max()+.002,.02);H=hi[1]-center[1]+.002;N=256
 for axis in [0,1]:
  img=np.zeros((N,N,4),'u1');dep=np.zeros((N,N),'f4')
  buf=[pp,n,uv,np.ascontiguousarray(ids)]
  lib.bake(*[ct.c_void_p(x.ctypes.data) for x in buf],ct.c_int(len(ids)),ct.c_void_p(src.ctypes.data),ct.c_int(src.shape[1]),ct.c_int(src.shape[0]),ct.c_void_p(img.ctypes.data),ct.c_void_p(dep.ctypes.data),ct.c_int(N),ct.c_int(axis),ct.c_float(r),ct.c_float(H))
  im=np.array(Image.fromarray(img).resize((60,60),Image.Resampling.LANCZOS));yy,xx=distance_transform_edt(im[:,:,3]<12,return_distances=False,return_indices=True);im[:,:,:3]=im[yy,xx,:3]
  cell=s*2+axis;x=cell%8*64+2;y=256+cell//8*64+2;atlas[y:y+60,x:x+60]=im
  base=len(B['v']);right=np.array([0,0,1]) if axis else np.array([1,0,0])
  for dx,dy in [(0,1),(0,0),(1,0),(1,1)]:vert(B,center+right*((dx*2-1)*r)+np.array([0,H*(1-dy),0]),([.42,.88,0] if axis else [0,.88,.42]),[(x+60*dx)/512,(y+60*dy)/768],1)
  triangle(B,base,base+1,base+2); triangle(B,base,base+2,base+3)
def save(d,name):(o/(name+'.json')).write_text(json.dumps(d,separators=(',',':')))
save(S,'stems');save(B,'flowers');Image.fromarray(atlas).save(o/'views.webp',lossless=True)
print('stem triangles',len(S['i'])//3,'flower head clusters',len(B['i'])//12,'leaf faces',len(leafi),'stem islands',len(stem))
