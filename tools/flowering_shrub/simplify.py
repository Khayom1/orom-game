"""blender -b -P simplify.py -- BAKE_DIR: quadric-collapse the sourced floral mesh."""
import bpy,numpy as np,sys
from pathlib import Path
p=Path(sys.argv[-1]);D=np.load(p/'leaves.npz')
m=bpy.data.meshes.new('source'); m.from_pydata(D['p'].tolist(),[],D['i'].tolist());m.update()
u=m.uv_layers.new(name='photoUV'); loops=np.empty(len(m.loops),dtype='i4');m.loops.foreach_get('vertex_index',loops);u.data.foreach_set('uv',np.ascontiguousarray(D['uv'][loops].reshape(-1)))
ob=bpy.data.objects.new('Rico Cilliers shrub, source UVs',m);bpy.context.collection.objects.link(ob)
for k,goal in [('near',1800),('medium',600)]:
 mod=ob.modifiers.new('Offline QEM','DECIMATE');mod.ratio=goal/len(D['i']);mod.use_collapse_triangulate=True
 obj=ob.evaluated_get(bpy.context.evaluated_depsgraph_get());mesh=obj.to_mesh();mesh.calc_loop_triangles();mesh.update()
 v=[];norm=[];tex=[];idx=[];seen={}
 for tri in mesh.loop_triangles:
  for corner in reversed(tri.loops): # Godot clockwise
   a=mesh.loops[corner];vid=a.vertex_index;vertex=mesh.vertices[vid];uv=tuple(mesh.uv_layers.active.data[corner].uv);key=vid,uv
   if key not in seen:
    seen[key]=len(v);v.append(tuple(vertex.co));norm.append(tuple(vertex.normal));tex.append(uv)
   idx.append(seen[key])
 import json
 (p/(k+'.json')).write_text(json.dumps(dict(v=v,n=norm,uv=tex,i=idx),separators=(',',':')))
 print('SOURCE LOD',k,len(idx)//3,len(v));obj.to_mesh_clear();ob.modifiers.remove(mod)
