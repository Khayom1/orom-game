"""Run blender -b -P extract.py -- SOURCE.gltf SOURCE.bin door_mesh.json. CC0 geometry only."""
import bpy,json,numpy as np,sys,hashlib
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
src,binpath,out=map(Path,sys.argv[sys.argv.index('--')+1:]);g=json.loads(src.read_text());buf=binpath.read_bytes()
assert hashlib.sha256(buf).hexdigest()=='f041e71b6bd31864f20dd64d3a82519454a603c300686161e0349ff44f838bf2'
assert hashlib.sha256(src.read_bytes()).hexdigest()=='1a5a17dffd27fb9e1236dea7e51c4e0393a9d88ed0885a0621e67a37f80b27eb'
def access(k):
 a=g['accessors'][k];v=g['bufferViews'][a['bufferView']]
 tp={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']]
 return np.frombuffer(buf,tp,count=a['count']*{'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']],offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],-1)
p=g['meshes'][next(k for k in g['nodes'] if k['name']=='door_centered_small_02')['mesh']]['primitives'][0];a=p['attributes']
pos,norm,uv,tri=access(a['POSITION']),access(a['NORMAL']),access(a['TEXCOORD_0']),access(p['indices']).reshape(-1,3)
# Existing stone jamb and sill already occupy the opening. Remove only the
# two separate outer casings, identified by connected component, not a depth crop.
parent=list(range(len(pos)))
def find(i):
 while parent[i]!=i:parent[i]=parent[parent[i]];i=parent[i]
 return i
def union(a,b):parent[find(a)]=find(b)
coords={}
for i,v in enumerate(pos):union(i,coords.setdefault(tuple(v.round(5)),i))
for i,j,k in tri:union(i,j);union(j,k)
groups={}
for f in tri:groups.setdefault(find(f[0]),[]).append(f)
assert sorted(map(len,groups.values()))==[16,32,44,48,50,56,112,132,300]
groups=[np.array(fs) for fs in groups.values() if len(fs) not in (44,16)]
P=pos[np.concatenate(groups).flatten()];lo,hi=P.min(axis=0),P.max(axis=0);sz=hi-lo;cen=.5*(hi+lo)
def lod(ratio):
 verts=[];idx=[];ds=[];surface_max=[]
 for faces in groups:
  weld,ii=np.unique(np.round(pos[faces],6).reshape(-1,3),axis=0,return_inverse=True)
  m=bpy.data.meshes.new("door");m.from_pydata(weld.tolist(),[],ii.reshape(-1,3).tolist());m.update()
  u=m.uv_layers.new()
  for loop,oi in zip(m.loops,faces.ravel()):u.data[loop.index].uv=uv[oi]
  for poly in m.polygons:poly.use_smooth=True
  m.normals_split_custom_set(norm[faces.ravel()].tolist())
  obj=bpy.data.objects.new('part',m);bpy.context.collection.objects.link(obj)
  mod=obj.modifiers.new("compact",'DECIMATE');mod.ratio=ratio;mod.use_collapse_triangulate=True
  ev=obj.evaluated_get(bpy.context.evaluated_depsgraph_get());mesh=ev.to_mesh();mesh.calc_loop_triangles()
  table={};start=len(verts)
  for tri in mesh.loop_triangles:
   for l in tri.loops:
    v=np.asarray(mesh.vertices[mesh.loops[l].vertex_index].co);n=np.asarray(mesh.corner_normals[l].vector)*sz;n/=np.linalg.norm(n)+1e-20
    record=tuple(np.round(np.r_[(v-cen)/sz,n,np.asarray(mesh.uv_layers.active.data[l].uv)],6).tolist())
    if record not in table:table[record]=len(verts);verts.append(record)
    idx.append(table[record])
  mesh_pts=[v.co.copy() for v in mesh.vertices];mesh_tri=[t.vertices[:] for t in mesh.loop_triangles]
  if mesh_tri:
   tree=BVHTree.FromPolygons(mesh_pts,mesh_tri,all_triangles=True)
   for f in faces:
    for pp in [pos[f].mean(axis=0),*pos[f]]:
     nearest=tree.find_nearest(Vector(pp));ds.append(nearest[3])
  ev.to_mesh_clear();bpy.data.objects.remove(obj,do_unlink=True);bpy.data.meshes.remove(m)
 print('DOOR_SOURCE_LOD',len(idx)//3,len(verts),'max sampled deviation m',max(ds))
 return {'vertices':verts,'indices':idx,'triangles':len(idx)//3,'source_sample_deviation_m':round(max(ds),6)}
out.write_text(json.dumps({k:lod(r) for k,r in [('near',.51),('far',.17)]},separators=(',',':'))+'\n')
