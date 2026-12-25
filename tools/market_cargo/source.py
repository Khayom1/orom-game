"""Read publisher glTF/first-party verified files, fit to existing physical props."""
import concurrent.futures,hashlib,json,pathlib,subprocess,sys
import numpy as np
from scipy.spatial.transform import Rotation
out=pathlib.Path(sys.argv[1]).resolve()
out.mkdir(parents=True,exist_ok=True)
for key,k,shape in [('crate','CheeseBox_01',[.65,.42,.49]),('can','metal_trash_can',[.45,.59,.45])]:
 root=out/k
 root.mkdir(exist_ok=True)
 d=json.loads(subprocess.check_output(['curl','-fsSL','-A','OROM source preparation','https://api.polyhaven.com/files/'+k]))['gltf']['1k']['gltf']
 def get(pair):
  f,e=pair
  p=root/f
  p.parent.mkdir(parents=True,exist_ok=True)
  if not p.exists() or hashlib.md5(p.read_bytes()).hexdigest()!=e['md5']:
   subprocess.run(['curl','--retry','3','-fsSL',e['url'],'-o',str(p)],check=True)
  assert hashlib.md5(p.read_bytes()).hexdigest()==e['md5']
 with concurrent.futures.ThreadPoolExecutor(4) as pool:
  list(pool.map(get,[(k+'.gltf',d)]+[(f,e) for f,e in d['include'].items() if 'rust_' not in f]))
 g=json.loads((root/(k+'.gltf')).read_text());bin=(root/(k+'.bin')).read_bytes()
 assert hashlib.sha256(bin).hexdigest()=={'crate':'a5bc913c3aee6f922a59723596994e4a69fe44be756d7198513cae797eaa9a7e','can':'a9b9f526b655bef865933335f2cfc8c8f0bd1a35fda05b290a93e3061f2b6c8a'}[key]
 def arr(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];dt=np.dtype({5126:'<f4',5123:'<u2',5121:'u1',5125:'<u4'}[a['componentType']]);width={'VEC2':2,'VEC3':3,'SCALAR':1}[a['type']]
  return np.ndarray((a['count'],width),dt,buffer=bin,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',width*dt.itemsize),dt.itemsize)).copy()
 P=[];N=[];T=[];I=[]
 for node in g['nodes']:
  name=node['name']
  if 'rust' in name or (key=='crate' and 'lid' in name):continue
  pr=g['meshes'][node['mesh']]['primitives'][0];att=pr['attributes'];rot=Rotation.from_quat(node.get('rotation',[0,0,0,1]));off=node.get('translation',[0,0,0])
  if key=='can' and name.endswith('_lid'):
   # Publisher displays lid leaning beside bin. Seat it level on the original rim.
   rot=Rotation.identity();off=[.5,.9,0]
  iv=arr(pr['indices']).reshape(-1,3).astype(int)[:,[0,2,1]].reshape(-1)+sum(len(x) for x in P)
  I.extend(iv.tolist());P.append(rot.apply(arr(att['POSITION']))+off);N.append(rot.apply(arr(att['NORMAL'])));T.append(arr(att['TEXCOORD_0']))
 p=np.concatenate(P);n=np.concatenate(N);uv=np.concatenate(T)
 extent=p.max(0)-p.min(0)
 sc=np.array(shape)/extent
 if key=='can':sc[[0,2]]=min(sc[0],sc[2])
 p=(p-(p.min(0)+p.max(0))*.5)*sc
 n=n/sc;n/=np.maximum(1e-9,np.linalg.norm(n,axis=1,keepdims=True))
 (out/(key+'.json')).write_text(json.dumps(dict(pos=p.round(7).flatten().tolist(),norm=n.round(6).flatten().tolist(),uv=uv.round(7).flatten().tolist(),idx=I,source=k)))
 print(key,len(p),len(I)//3,extent,p.min(0),p.max(0))
