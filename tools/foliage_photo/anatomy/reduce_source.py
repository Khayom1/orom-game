"""Reproducible close tree asset from real Poly Haven Tree Small 02 source (CC0).
Original leaf polygons selected at source positions, with species silhouette
adaptation. Only medium uses original branch-spray photographic cutouts. No
opaque crown ball or complete-tree card in the near mesh.
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import distance_transform_edt
from scipy.cluster.vq import kmeans2
from PIL import Image
import json,struct,math,sys
P=Path(sys.argv[1]).resolve();SRC=P;PROJECT=Path(sys.argv[2]).resolve();DEST=PROJECT/'assets/yozgand_real/anatomical_trees'
DEST.mkdir(exist_ok=True)
x=np.load(P/'source_mesh.npz');v=x['verts'];tri=x['loops'][x['tri']];uv=x['uv'][x['tri']];mat=x['tri_mat']
leafTri=tri[mat==1];leafUV=uv[mat==1];leafV=v[leafTri]
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
used=np.unique(leafTri);compact=np.searchsorted(used,leafTri)
edges=np.vstack((compact[:,[0,1]],compact[:,[0,2]],compact[:,[1,2]]))
graph=coo_matrix((np.ones(len(edges)),(edges[:,0],edges[:,1])),shape=(len(used),len(used))).tocsr()
_,components=connected_components(graph,directed=False)
labs=components[compact[:,0]];counts=np.bincount(labs)
areas=np.bincount(labs,weights=np.linalg.norm(np.cross(leafV[:,1]-leafV[:,0],leafV[:,2]-leafV[:,0]),axis=-1)*.5)
centers=np.column_stack([np.bincount(labs,weights=leafV[:,:,ax].mean(axis=1))/counts for ax in range(3)])
leafOrder=np.argsort(labs,kind='stable');leafStarts=np.r_[0,np.cumsum(counts)]
# atlas quadrants: original bark & tree diffuse, true leaves/alpha, twig/cutout
def bleeding(im):
 a=np.asarray(im.convert('RGBA')).copy();m=a[:,:,3]<5
 if m.any() and (~m).any():
  inds=distance_transform_edt(m,return_distances=False,return_indices=True)
  a[:,:,:3][m]=a[inds[0][m],inds[1][m],:3]
 return Image.fromarray(a,'RGBA')
atlas=Image.new('RGBA',(2048,2048),(0,0,0,0))
trtex=Image.open(SRC/'textures/tree_small_02_diff_1k.jpg').convert('RGBA');atlas.paste(trtex,(0,0))
leaftex=Image.open(SRC/'textures/tree_small_02_leaves_diff_1k.png').convert('RGBA')
alpha=np.asarray(Image.open(SRC/'textures/tree_small_02_leaves_alpha_1k.png'))
leaftex.putalpha(Image.fromarray((alpha.astype(np.uint32)//257).astype(np.uint8)))
atlas.paste(bleeding(leaftex),(1024,0))
# bark photo strip (existing CC0 OROM photograph). Repeated in the UV domain.
bark=Image.open(PROJECT/'assets/yozgand_real/bark_photo_strip.webp').convert('RGBA').resize((1024,1024))
atlas.paste(bark.resize((1024,512)),(0,1536))
atlas.paste(Image.open(SRC/"textures/tree_small_02_branch_diff_1k.png").convert("RGBA").resize((1024,512)),(0,1024))
for i in range(4):
 im=Image.open(SRC/f'cluster_{i}.png').convert('RGBA')
 atlas.paste(bleeding(im),(1024+(i%2)*512,1024+(i//2)*512))
atlas.save(DEST/'tree_texture.png',compress_level=7)
# species local envelope, approximate botanically distinct silhouettes, not claimed scans of Tajik trees
species=[
 {'id':'poplar','H':10.10,'X':.84,'Z':.65,'r0':.20,'r1':.12,'colors':(.82,.96,.73),'leaves':7400,'ncl':45,'long':1.05,'droop':.03},
 {'id':'willow','H':6.80,'X':2.00,'Z':1.16,'r0':.31,'r1':.22,'colors':(.76,.93,.80),'leaves':8500,'ncl':64,'long':1.65,'droop':.92},
 {'id':'fruit','H':4.50,'X':1.57,'Z':1.07,'r0':.22,'r1':.17,'colors':(.92,1.,.78),'leaves':8100,'ncl':84,'long':.97,'droop':.05},
]
# exact old stem contract. Source centre at fork blends smoothly into its natural upper curvature.
zs=np.array([0,.2,.4,.6,.8,1.,1.2,1.4,1.6,1.8,2.])
cs=np.array([[.001,.003],[.015,.022],[.033,.031],[.059,.018],[.089,-.02],[.099,-.05],[.142,-.107],[.18,-.176],[.221,-.205],[.166,-.341],[.143,-.415]])
def unit(a):
 return a/max(np.linalg.norm(a),1e-9)
def normrows(a):
 return a/np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-8)
def warp(p,d):
 p=np.asarray(p);z=p[...,2];cx=np.interp(z,zs,cs[:,0]);cz=np.interp(z,zs,cs[:,1])
 y=z*d['H']/4.539843
 # lower graft attaches at the exact stock contact fork radius and centre
 q=np.clip(y/(d['H']*.32),0,1);centerx=.07+.04*q;centerz=.08-.13*q
 k=np.clip((z-1.24)/.73,0,1);k=k*k*(3-2*k)
 rr=(d['r0']+(d['r1']-d['r0'])*q)/.094
 lowx=centerx+(p[...,0]-cx)*rr
 lowz=centerz-(p[...,1]-cz)*rr
 hx=p[...,0]*d['X'];hz=-p[...,1]*d['Z']-.12
 # willow outer branch tips naturally droop, keeping the exact inherited extent
 dy=d['droop']*np.clip(np.sqrt(hx*hx+hz*hz)/3.,0.,1.)**1.5*np.clip((z-1.6)/2.,0,1.)
 return np.stack([(1-k)*lowx+k*hx,y-k*dy,(1-k)*lowz+k*hz],axis=-1)
def tile(uv,xy,scale=.5,flip=True):
 a=np.asarray(uv,dtype=np.float32).copy()
 if flip:a[...,1]=1-a[...,1]
 # prevent texture tile bleed at base mip
 a=np.clip(a,.0015,.9985)
 return a*scale+xy
class Mesh:
 def __init__(self):
  self.vertices=[];self.normal=[];self.uv=[];self.uv2=[];self.color=[]
 def add(self,pts,tex,tag,col=(1.,1.,1.),normal=None):
  pts=np.asarray(pts,dtype=np.float32).reshape(-1,3,3);tex=np.asarray(tex,dtype=np.float32).reshape(-1,3,2)
  n=normrows(np.cross(pts[:,1]-pts[:,0],pts[:,2]-pts[:,0]))
  valid=np.linalg.norm(n,axis=-1)>.1;pts=pts[valid];tex=tex[valid];n=n[valid]
  # winding converted to Godot clockwise. Normals still point outwards.
  if normal is None:n=np.repeat(n[:,None,:],3,axis=1)
  else:n=np.broadcast_to(np.asarray(normal,dtype=np.float32),pts.shape)
  self.vertices.append(pts[:,[0,2,1],:].reshape(-1,3))
  self.normal.append(n[:,[0,2,1],:].reshape(-1,3))
  self.uv.append(tex[:,[0,2,1],:].reshape(-1,2))
  self.uv2.append(np.repeat(np.array([[tag,0.]],np.float32),len(pts)*3,axis=0))
  self.color.append(np.repeat(np.array([[*col,1.]],np.float32),len(pts)*3,axis=0))
 def tube(self,points,radii,sides,tag=0.,col=(1.,1.,1.),uv_repeat=1.):
  points=np.asarray(points);radii=np.asarray(radii)
  rings=[];rns=[]
  for j,p in enumerate(points):
   axis=unit(points[min(j+1,len(points)-1)]-points[max(0,j-1)])
   right=unit(np.cross(axis,[0,0,1] if abs(axis[2])<.85 else [1,0,0]));up=np.cross(axis,right)
   d=np.array([math.cos(i*2*math.pi/sides)*right+math.sin(i*2*math.pi/sides)*up for i in range(sides)])
   rns.append(d)
   rings.append(p+radii[j]*d)
  idx=[];tex=[];mnorm=[]
  dist=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(points,axis=0),axis=1))]
  for a in range(len(points)-1):
   for j in range(sides):
    k=(j+1)%sides
    # triangle ordering corrected by normal test, before Godot winding inversion
    p=[rings[a][j],rings[a][k],rings[a+1][k],rings[a+1][j]]
    n=[rns[a][j],rns[a][k],rns[a+1][k],rns[a+1][j]]
    t=[(j/sides,dist[a]*uv_repeat),(j/sides+1/sides,dist[a]*uv_repeat),(j/sides+1/sides,dist[a+1]*uv_repeat),(j/sides,dist[a+1]*uv_repeat)]
    # use photo strip repeated horizontally, vertical tiling by shape section
    t=np.array(t);t[:,1]=t[:,1]%1.
    for q in ([0,1,2],[0,2,3]):
     pp=np.array(p)[q];nn=np.array(n)[q];tt=t[q]
     if np.dot(np.cross(pp[1]-pp[0],pp[2]-pp[0]),nn.mean(0))<0:pp=pp[[0,2,1]];nn=nn[[0,2,1]];tt=tt[[0,2,1]]
     uvb=np.clip(tt,.0015,.9985)*np.array([.5,.25])+np.array([0.,.75])
     self.add(pp[None],uvb[None],tag,col,nn[None])
 def arrays(self):
  return np.concatenate([np.concatenate(self.vertices),np.concatenate(self.normal),np.concatenate(self.uv),np.concatenate(self.uv2),np.concatenate(self.color)],axis=1).astype('<f4')
def stem(m,d,sides,levels):
 H=d['H']*.32
 rs=np.linspace(0,1,levels)
 points=np.column_stack([.07+.04*rs,-.02+(H+.02)*rs,.08-.13*rs])
 r=d['r0']+(d['r1']-d['r0'])*rs
 # inherited trunk collision core (minimum radii .12/.22/.17 at top) wholly enclosed by rind.
 zz=(H+.29)*4.539843/d['H'];cc=np.array([np.interp(zz,zs,cs[:,0]),np.interp(zz,zs,cs[:,1]),zz])
 joint=warp(cc,d)
 points=np.concatenate([points,[joint]]);r=np.r_[r,d['r1']*.61]
 m.tube(points,r,sides,col=(.86,.84,.80),uv_repeat=.42)
def trunk(m,d,path):
 src=np.load(path);p=src['verts'][src['tri']];q=src['uv']
 keep=np.mean(p[:,:,2],axis=1)>=1.34
 m.add(warp(p[keep],d),tile(q[keep],(0,0)),0.,(.94,.91,.88))
def highleaves(m,d,rng,sel):
 n=0
 for c in sel:
  ti=leafOrder[leafStarts[c]:leafStarts[c+1]];p=leafV[ti];co=centers[c]
  # Preserve the original individual leaf geometry; transform anatomical
  # attachment locations, not the triangle shape into large cards.
  off=p-co;off=np.stack([off[...,0],off[...,2],-off[...,1]],axis=-1)
  a=off.reshape(-1,3);cov=np.cov(a.T);major=np.linalg.eigh(cov)[1][:,-1]
  if d['id']=='willow':
   proj=np.einsum('...i,i->...',off,major)[...,None]*major
   off=proj*d['long']+(off-proj)*.62
  # scaling leaves from compound leaflet size into typical local broadleaf
  # blade sizes, capped to avoid artificial giant leaves.
  r=np.linalg.norm(off.reshape(-1,3),axis=-1).max();base=3.65 if d['id']=='fruit' else 3.6
  if d['id']=='willow':base=3.7
  off*=min(base,.168/max(.0001,r))
  # avoid degenerate full-tree warped leaf normals; identity true 3D folded blade
  q=warp(co,d)+off
  col=np.array(d['colors'])*rng.uniform(.88,1.07)
  m.add(q,tile(leafUV[ti],(.5,0)),1.,tuple(col))
  n+=len(ti)
 return n
def midleaves(m,d,rng,clusters,lab):
 # local 3D source branch sprays, distributed into source spatial crown bins.
 # Branch-level photographic plates only at reduced LOD, not LOD0.
 pts=warp(centers,d)
 for j,center in enumerate(clusters):
  a=pts[lab==j]
  if len(a)<20:continue
  c=a.mean(0);dev=np.sqrt(np.diag(np.cov(a.T)))
  # bounded dimensions derive from the actual source points in this local cluster.
  width=max(.46,min(1.65,3.95*max(dev[0],dev[2])+(.21 if d['id']=='poplar' else .15)))
  height=max(.52,min(2.1,3.90*dev[1]+.20))
  theta=rng.uniform(0,2*np.pi);tilt=rng.uniform(-.7,.7)
  if d['id']=='willow':height*=1.12;width*=.82
  axes=1 if j%3!=0 else 2
  for aidx in range(axes):
   theta2=theta+aidx*1.45
   across=np.array([np.cos(theta2),0.,np.sin(theta2)])
   up=unit(np.array([-np.sin(theta2)*tilt,1.,np.cos(theta2)*tilt]))
   n=unit(np.cross(across,up)+np.array([0.,.35,0.]))
   # plate has actual photographic branch / individual leaf coverage,
   # not a flat solid canopy. Scale relative to source cluster image crop.
   variant=int(rng.integers(4));tile_xy=(.5+(variant%2)*.25,.5+(variant//2)*.25)
   p=np.array([c-across*width*.65-up*height*.57,c+across*width*.65-up*height*.57,c+across*width*.65+up*height*.57,c-across*width*.65+up*height*.57])
   idx=np.array([[0,1,2],[0,2,3]]);uv2=np.array([[0,1],[1,1],[1,0],[0,0]])
   co=np.array(d['colors'])*rng.uniform(.88,1.04)
   q=p[idx];tx=tile(uv2[idx],tile_xy,.25,flip=False)
   m.add(q,tx,1.,tuple(co),np.broadcast_to(n,q.shape))
# genuine source local foliage positions sample with original connected shape
rng=np.random.default_rng(20261224)
eligible=(counts<=12)&(areas>.00012)
pool=np.where(eligible)[0]
p=areas[pool]**.8/counts[pool]**.25;p=p/p.sum()
manifest=[]
for i,d in enumerate(species):
 print('START',d['id'],flush=True)
 sel=rng.choice(pool,size=d['leaves'],replace=False,p=p)
 near=Mesh();stem(near,d,14,6);trunk(near,d,P/'trunk.npz')
 src=np.load(P/'branches.npz');q=src['verts'][src['tri']]
 branch_uv=np.clip(src['uv']*np.array([1.,-1.])+[0.,1.],.0015,.9985)*[.5,.25]+[0.,.5]
 near.add(warp(q,d),branch_uv,.25,(.95,.95,.92))
 n=highleaves(near,d,rng,sel);a=near.arrays()
 # weighted source clusters use full source leaf component cloud for the
 # same crown topology even when some tiny leaves are replaced with photos.
 points=warp(centers,d);sample=rng.choice(len(points),size=8500,replace=False)
 cl,_=kmeans2(points[sample],d['ncl'],minit='++',iter=14,seed=i+15)
 from scipy.spatial import cKDTree
 lab=cKDTree(cl).query(points)[1]
 mid=Mesh();stem(mid,d,7,2);trunk(mid,d,P/('trunk_mid_low.npz' if i==0 else 'trunk_mid.npz'))
 midleaves(mid,d,rng,cl,lab);b=mid.arrays()
 # common buffer and explicit artist-authored index LOD. LOD0 contains
 # no cross cards; LOD1 consists of the exact lower stem, simplified actual
 # trunk and same-source local branch plates.
 data=np.concatenate([a,b]);idx0=np.arange(len(a),dtype='<i4');idx1=np.arange(len(a),len(data),dtype='<i4')
 out=DEST/(d['id']+'.bin')
 with out.open('wb') as w:
  w.write(struct.pack('<III',len(data),len(idx0),len(idx1)));w.write(data.tobytes());w.write(idx0.tobytes());w.write(idx1.tobytes())
 rec={'id':d['id'],'geometry_leaf_components':len(sel),'geometry_leaf_triangles':n,'near_triangles':len(a)//3,'medium_triangles':len(b)//3,'near_vertices':len(a),'medium_vertices':len(b),'near_min':a[:,:3].min(0).tolist(),'near_max':a[:,:3].max(0).tolist(),'medium_min':b[:,:3].min(0).tolist(),'medium_max':b[:,:3].max(0).tolist(),'bytes':out.stat().st_size}
 manifest.append(rec);print(rec,flush=True)
(DEST/'manifest.json').write_text(json.dumps(manifest,indent=2))
