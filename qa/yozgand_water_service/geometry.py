from pathlib import Path
import hashlib,json,struct,sys,collections
import numpy as np
def glb(name):
 raw=Path(name).read_bytes();n=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+n]);blob=raw[28+n:]
 def view(i):
  v=j['bufferViews'][i];o=v.get('byteOffset',0);return blob[o:o+v['byteLength']]
 def acc(i):
  a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];t={5126:'<f4',5123:'<u2',5121:'u1'}[a['componentType']];return np.frombuffer(view(a['bufferView']),t).reshape(a['count'],-1)
 scopes=[];physics=collections.Counter()
 for pm in j['meshes'][0]['primitives']:
  a=pm['attributes'];v=acc(a['POSITION']);no=acc(a['NORMAL']);uv=acc(a['TEXCOORD_0']);col=acc(a['COLOR_0']);idx=acc(pm['indices']).reshape(-1,3)
  def digest(which):
   arr=np.column_stack([z.view('u1').reshape(len(z),-1) for z in which]);tris=arr[idx]
   out=collections.Counter()
   for vs in tris:
    t=tuple(map(bytes,vs));out[min(t[i:]+t[:i] for i in range(3))]+=1
   return out
  mesh=digest([v,no]);physics.update(mesh);scopes.append((int(pm['material']),len(idx),digest([v,no,uv,col])))
 return j,scopes,physics,[hashlib.sha256(view(im['bufferView'])).hexdigest() for im in j['images']],len(raw)
ja,sa,geo,images,ba=glb(sys.argv[1]);jb,sb,geo2,im2,bb=glb(sys.argv[2]);assert geo==geo2 and len(sa)==1 and len(sb)==2 and images[0]==im2[0] and ja['materials'][0]==jb['materials'][0] and ja['nodes']==jb['nodes']
untouched=sum((sa[0][2]&sb[0][2]).values())
assert untouched==sb[0][1]==4066
print(json.dumps({'physical_triangle_frames_identical':sum(geo.values()),'untouched_original_material_triangles':untouched,'service_finish_triangles':sb[1][1],'original_jpeg_sha':images[0],'original_material_identical':True,'geometry_primitives_counts':[len(sa),len(sb)],'source_bytes':[ba,bb],'source_delta':bb-ba},indent=2))
