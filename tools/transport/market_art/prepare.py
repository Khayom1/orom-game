import numpy as np, struct,json,io,sys
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from pathlib import Path
import hashlib
src,out=Path(sys.argv[1]),Path(sys.argv[2]);out.mkdir(exist_ok=True,parents=True)
b=src.read_bytes()
assert hashlib.sha256(b).hexdigest()=='d34c78c6358fb90cb9b43ffb10fe0582212b8a3e3785063c167719e29e3ca888'
l=int.from_bytes(b[12:16],'little');g=json.loads(b[20:20+l]);data=b[28+l:]
def bv(i):
 v=g['bufferViews'][i];return data[v.get('byteOffset',0):v.get('byteOffset',0)+v['byteLength']]
def acc(i):
 a=g['accessors'][i];d={5126:'<f4',5123:'<u2',5125:'<u4'}[a['componentType']]; n={'VEC3':3,'VEC2':2,'VEC4':4,'SCALAR':1}[a['type']];return np.frombuffer(bv(a['bufferView']),d,offset=a.get('byteOffset',0),count=n*a['count']).reshape(-1,n)
p=acc(0)*.3904043138027191;f=acc(4).reshape(-1,3);uv=acc(3)
alb=np.asarray(Image.open(io.BytesIO(bv(4))).convert('RGBA'))
u,iv=np.unique(np.round(p,5),axis=0,return_inverse=True)
iv=iv.reshape(-1);faces=iv[f];n,labels=connected_components(coo_matrix((np.ones(3*len(f)),(faces.ravel(),np.roll(faces,1,axis=1).ravel())),shape=(len(u),len(u))),directed=False)
facec=labels[faces[:,0]];scores=np.bincount(facec,minlength=n)
# Source is Z-up, facing -Y with +X the driver's side. Blender is used
# facing +Y for a -Z-forward Godot chassis. Reflect both X/Y, not normals.
assert len(scores)==146
wheels={'WheelFL':[97,118,131,109],'WheelFR':[0,3,6,29],'WheelRL':[108,127,141,117],'WheelRR':[15,21,13,49]}
glass=[33,36,125,86,32,110] # Single outer layer. No unnecessary inner transparent windshield.
skip=[34,87]
body_scale=np.array([1.025,1.18,.978]);body_center=np.array([.09731,1.1095,-.022355])
def fit(q):return (q-body_center)*body_scale*[-1,-1,1]+[0,0,.306]
colors,orm,normal=[Image.open(io.BytesIO(bv(i))) for i in [4,5,7]]
colors.convert('RGB').save(out/'paint.jpg',quality=93,subsampling=0)
orm.resize((512,512),Image.Resampling.LANCZOS).convert('RGB').save(out/'surface.png',optimize=True)
normal.resize((512,512),Image.Resampling.LANCZOS).convert('RGB').save(out/'normal.png',optimize=True)
npz={};norm=acc(1);points=fit(p);normals=norm/body_scale*[-1,-1,1];groups=np.zeros(len(f),np.int32);groups[np.isin(facec,glass)]=1;groups[np.isin(facec,skip)]=-1
for i,(label,cs) in enumerate(wheels.items(),2):
 selected_wheel=np.isin(facec,cs);groups[selected_wheel]=i;idx=np.unique(f[selected_wheel]);ts=u[labels==cs[0]];cc=(ts.min(0)+ts.max(0))/2;pivot=fit(cc)
 # Undo the artist's 30-degree display steering of both front tires before actual game steering.
 rad=.612/(np.ptp(ts[:,2]))
 a=np.pi/6 if label[5]=='F' else 0.;rot=np.array([[np.cos(a),-np.sin(a),0],[np.sin(a),np.cos(a),0],[0,0,1]]);scl=np.array([.67,rad,rad])
 points[idx]=(p[idx]-cc)@rot.T*scl*[-1,-1,1];normals[idx]=norm[idx]@rot.T/scl*[-1,-1,1];npz[label]=pivot
normals/=np.maximum(np.linalg.norm(normals,axis=1)[:,None],1e-9)
rgba=alb[np.minimum((uv[:,1]%1*1024).astype(int),1023),np.minimum((uv[:,0]%1*1024).astype(int),1023),:3]/255
rgb=np.where(rgba<=.04045,rgba/12.92,((rgba+.055)/1.055)**2.4)
# Far leaves sub-pixel knobs, pedals and internal cab behind opaque glazing.
far=np.isin(facec,[5,14,27,73,20,7,119,1,104,2,139,4,111,35,32,110,18,137,24,129,62,64]+glass+sum(wheels.values(),[]))
np.savez_compressed(out/'parts.npz',pos=points.astype('f4'),norm=normals.astype('f4'),uv=uv,faces=f,color=rgb.astype('f4'),group=groups,far=far,**npz)
