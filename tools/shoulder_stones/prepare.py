"""Blender -b -P prepare.py -- SOURCE_DIR OUTPUT_DIR. Geometry and photographer UVs; three truly 3D index sets."""
import bpy,numpy as np,sys,json,hashlib,math
from pathlib import Path
src=Path(sys.argv[-2]);out=Path(sys.argv[-1]);o=json.loads((src/'rocks.gltf').read_text());fl=json.loads((src/'files.json').read_text())['gltf']['1k']['gltf']
for fn,z in [('rocks.gltf',fl),*[(Path(k).name,v) for k,v in fl['include'].items()]]:assert hashlib.md5((src/fn).read_bytes()).hexdigest()==z['md5'],fn
raw=(src/'namaqualand_stones_01.bin').read_bytes()
def read(ix):
 a=o['accessors'][ix];b=o['bufferViews'][a['bufferView']];n={'SCALAR':1,'VEC3':3,'VEC2':2}[a['type']];dt={5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']];return np.frombuffer(raw,dtype=dt,offset=a.get('byteOffset',0)+b.get('byteOffset',0),count=n*a['count']).copy().reshape(-1,n)
# Native original deterministic centers and radii. Preserve all nine pieces.
poses=[(-.23207563,-.47783557,.13347898),(-.08553135,-.30044806,.18957837),(.01147723,.19410002,.13782068),(.09384501,.54563040,.15592040),(-.07045755,-.44474542,.03233848),(.33904505,-.54702091,.04439806),(-.46567738,.51740974,.07318374),(-.12336215,-.28402853,.08021419),(-.20594710,-.46281585,.04291346)]
states=[dict(v=[],n=[],t=[],uv=[],i=[]) for _ in range(3)]
for num,(cx,cz,rad) in enumerate(poses):
 prim=o['meshes'][[2,1,4,0,3,2,0,3,1][num]]['primitives'][0];atr=prim['attributes'];p=read(atr['POSITION']);uv=read(atr['TEXCOORD_0']);ii=read(prim['indices']).reshape(-1,3);lo=p.min(0);hi=p.max(0);pp=p-np.array([(lo[0]+hi[0])/2,lo[1],(lo[2]+hi[2])/2]);pp*=2*rad/max((hi-lo)[[0,2]]);w=num*2.137;R=np.array([[math.cos(w),0,math.sin(w)],[0,1,0],[-math.sin(w),0,math.cos(w)]]);pp=pp@R.T+np.array([cx,-.012,cz])
 m=bpy.data.meshes.new('scan');m.from_pydata(pp.tolist(),[],ii.tolist());m.update();lay=m.uv_layers.new(name='source');loops=np.empty(len(m.loops),'i4');m.loops.foreach_get('vertex_index',loops);lay.data.foreach_set('uv',np.ascontiguousarray(uv[loops].reshape(-1)));ob=bpy.data.objects.new('scanned quartz',m);bpy.context.collection.objects.link(ob)
 for i,face in enumerate(m.polygons):face.use_smooth=True
 for k,goal in enumerate(([280,64,18] if num<4 else [128,36,12])):
  mod=ob.modifiers.new('LOD','DECIMATE');mod.ratio=goal/len(ii);mod.use_collapse_triangulate=True;ev=ob.evaluated_get(bpy.context.evaluated_depsgraph_get());mesh=ev.to_mesh();mesh.calc_loop_triangles();mesh.calc_tangents();d=states[k];seen={}
  for tri in mesh.loop_triangles:
   for corner in reversed(tri.loops):
    a=mesh.loops[corner];vertex=mesh.vertices[a.vertex_index];u=tuple(mesh.uv_layers.active.data[corner].uv);norm=tuple(a.normal);tang=tuple(a.tangent)+(float(a.bitangent_sign),);key=(a.vertex_index,u,tuple(round(x,4) for x in norm+tang))
    if key not in seen:
     seen[key]=len(d['v']);d['v'].append(list(vertex.co));d['n'].append(norm);d['uv'].append(u);d['t'].extend(tang)
    d['i'].append(seen[key])
  ev.to_mesh_clear();ob.modifiers.remove(mod)
 bpy.data.objects.remove(ob,do_unlink=True);bpy.data.meshes.remove(m)
for j,d in enumerate(states):(out/f'{j}.json').write_text(json.dumps(d,separators=(',',':')));print('GRAVEL_LOD',j,len(d['i'])//3)
