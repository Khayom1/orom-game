"""Run with the official Poly Haven Tree Small 02 1K Blend open.
blender -b tree_small_02_1k.blend --python extract_source.py -- /path/source
"""
import bpy,bmesh,sys,numpy as np
from pathlib import Path
D=Path(sys.argv[sys.argv.index('--')+1]);D.mkdir(parents=True,exist_ok=True)
obj=bpy.data.objects['tree_small_02_LOD1'];mesh=obj.data
v=np.empty((len(mesh.vertices),3),np.float32);mesh.vertices.foreach_get('co',v.ravel())
lv=np.empty(len(mesh.loops),np.int32);mesh.loops.foreach_get('vertex_index',lv)
uv=np.empty((len(mesh.loops),2),np.float32);mesh.uv_layers.active.data.foreach_get('uv',uv.ravel())
mesh.calc_loop_triangles()
ti=np.empty((len(mesh.loop_triangles),3),np.int32);mesh.loop_triangles.foreach_get('loops',ti.ravel())
tm=np.empty(len(mesh.loop_triangles),np.int32);mesh.loop_triangles.foreach_get('material_index',tm)
np.savez_compressed(D/'source_mesh.npz',verts=v,loops=lv,uv=uv,tri=ti,tri_mat=tm)
for label,mat,ratio in [('trunk',2,.095),('trunk_mid',2,.013),('trunk_mid_low',2,.009),('branches',0,.058)]:
 m=obj.data.copy();bm=bmesh.new();bm.from_mesh(m)
 bmesh.ops.delete(bm,geom=[p for p in bm.faces if p.material_index!=mat],context='FACES')
 bmesh.ops.delete(bm,geom=[p for p in bm.verts if not p.link_faces],context='VERTS')
 bm.to_mesh(m);bm.free()
 ob=bpy.data.objects.new(label,m);bpy.context.scene.collection.objects.link(ob);ob.hide_viewport=False;ob.hide_render=False;bpy.context.view_layer.objects.active=ob
 dec=ob.modifiers.new('Realtime reduction of source anatomy','DECIMATE');dec.ratio=ratio
 tmp=ob.evaluated_get(bpy.context.evaluated_depsgraph_get());data=tmp.to_mesh();data.calc_loop_triangles()
 v=np.array([p.co[:] for p in data.vertices],np.float32);tr=np.array([p.vertices[:] for p in data.loop_triangles],np.int32)
 uv=np.array([[data.uv_layers.active.data[l].uv[:] for l in p.loops] for p in data.loop_triangles],np.float32)
 np.savez_compressed(D/(label+'.npz'),verts=v,tri=tr,uv=uv)
 print(label,len(tr))
 tmp.to_mesh_clear();bpy.data.objects.remove(ob,do_unlink=True)
