"""Blender 4.x. Retain artist silhouettes, texture coordinates and smooth normals."""
import bpy, pathlib, sys, json, math, os
from mathutils import Vector
base=pathlib.Path(os.environ["OROM_STREET_SOURCE_BUILD"])
src=base/'source'
kinds=[('bench','painted_wooden_bench',630,0),('pot','planter_pot_clay',560,0),('crate','plastic_crate_01',2900,90),('box','planter_box_01',1200,0)]
receipt={}
for slot,(key,slug,budget,ang) in enumerate(kinds):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 bpy.ops.import_scene.gltf(filepath=str(src/slug/(slug+'_1k.gltf')))
 obs=[o for o in bpy.context.scene.objects if o.type=='MESH']
 assert len(obs)==1,slug
 o=obs[0];bpy.context.view_layer.objects.active=o;o.select_set(True)
 o.rotation_euler.rotate_axis('Z',math.radians(ang))
 bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 m=o.data;m.calc_loop_triangles();original=len(m.loop_triangles)
 # Collapse with source corner/UV geometry, don't bake or flatten the grate silhouette.
 if original>budget:
  mod=o.modifiers.new('Artist-mesh-L0','DECIMATE');mod.ratio=min(1,budget/original);mod.use_collapse_triangulate=True
  bpy.ops.object.modifier_apply(modifier=mod.name)
 m=o.data;m.calc_loop_triangles()
 uv=m.uv_layers.active.data
 # Normalized by true measured bounds in Godot's right-handed Y-up coordinates.
 def g(v):return [v.x,v.z,-v.y]
 verts=[g(v.co) for v in m.vertices]
 lo=[min(v[i] for v in verts) for i in range(3)]
 hi=[max(v[i] for v in verts) for i in range(3)]
 extent=[hi[i]-lo[i] for i in range(3)]
 center=[(hi[0]+lo[0])*.5,lo[1],(hi[2]+lo[2])*.5]
 v=[];n=[];tex=[];indices=[];seen={}
 slot_x=slot%2;slot_y=slot//2
 for tri in m.loop_triangles:
  for i in [tri.loops[0],tri.loops[2],tri.loops[1]]:
   lp=m.loops[i]
   p=[(verts[lp.vertex_index][a]-center[a])/extent[a] for a in range(3)]
   normal=g(lp.normal);u,vv=uv[i].uv[:]
   # Padded 992x992 atlas slots; Godot UV y goes down.
   assert -0.01<=u<=1.01 and -0.01<=vv<=1.01, (slug,u,vv)
   t=[(slot_x*1024+16+992*u)/2048.,(slot_y*1024+16+992*(1-vv))/2048.]
   # Normals after normalizing extent. Runtime inverse scale restores artist normals.
   normal=Vector([normal[a]*extent[a] for a in range(3)]).normalized()
   item=tuple(round(x,6) for x in (*p,*normal,*t))
   if item not in seen:
    seen[item]=len(v)//3;v.extend(item[:3]);n.extend(item[3:6]);tex.extend(item[6:])
   indices.append(seen[item])
 assert len(indices)==3*len(m.loop_triangles)
 receipt[key]={'id':slug,'source_triangles':original,'triangles':len(indices)//3,'source_dims_xyz_m':extent,'positions':v,'normals':n,'uv':tex,'indices':indices}
 print(key,original,len(indices)//3,len(v)//3,extent,flush=True)
(base/'source_mesh.json').write_text(json.dumps(receipt,separators=(',',':')))
