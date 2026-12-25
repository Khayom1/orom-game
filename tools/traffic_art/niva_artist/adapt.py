"""Blender 4.x headless: preserve real source geometry, material UV and traffic wheel pivots."""
import bpy,bmesh,numpy as np,json,sys,math,os
from pathlib import Path
from mathutils import Vector
D=Path(sys.argv[-1]);P=np.load(D/'geometry.npz');parts=json.loads((D/'parts.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
def mat(name):
 m=bpy.data.materials.new(name);m.use_nodes=True
 return m,m.node_tree,m.node_tree.nodes.get('Principled BSDF')
def texture(t,name,color):
 n=t.nodes.new('ShaderNodeTexImage');n.image=bpy.data.images.load(str(D/name));n.image.colorspace_settings.name='sRGB' if color else 'Non-Color';n.interpolation='Linear';n.extension='EXTEND';return n
art,t,bs=mat('Niva_Artist_Atlas')
t.links.new(texture(t,'base.png',True).outputs['Color'],bs.inputs['Base Color'])
o=texture(t,'orm.png',False);sep=t.nodes.new('ShaderNodeSeparateColor');t.links.new(o.outputs[0],sep.inputs[0]);t.links.new(sep.outputs['Green'],bs.inputs['Roughness']);t.links.new(sep.outputs['Blue'],bs.inputs['Metallic'])
nm=t.nodes.new('ShaderNodeNormalMap');t.links.new(texture(t,'normal.png',False).outputs[0],nm.inputs['Color']);t.links.new(nm.outputs[0],bs.inputs['Normal'])
glass,t,bs=mat('Niva_Glazing');bs.inputs['Base Color'].default_value=(.115,.18,.21,.22);bs.inputs['Alpha'].default_value=.24;bs.inputs['Roughness'].default_value=.19;bs.inputs['Metallic'].default_value=0.
if hasattr(glass,'surface_render_method'):glass.surface_render_method='DITHERED'
else:glass.blend_method='BLEND'
far_glass,t,bs=mat('Niva_Far_Glazing');bs.inputs['Base Color'].default_value=(.065,.09,.10,1.);bs.inputs['Roughness'].default_value=.19
wheelpos={g:Vector((- .743 if g.endswith('L') else .743,1.1892 if g.startswith('WheelF') else -1.0531,.3488)) for g in ('WheelFL','WheelFR','WheelRL','WheelRR')}
def select(o):
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def make(row,detail):
 key,name,group,ratio,tri=row;p=P[key+'_p'];faces=P[key+'_f'];uv=P[key+'_uv']
 if name=='NurbsPath.017':return None # the detached showcase tube extends outside the physical underside
 # Strip unused opposing-side vertices before welding. No invisible data.
 used,inds=np.unique(faces,return_inverse=True);p=p[used];faces=inds.reshape(-1,3);uv=uv[used]
 if detail=='far' and group=='Coachwork':
  # hidden seat meshes don't affect the silhouette behind the far opaque glass.
  x,y,z=p.T
  if z.max()<1.18 and abs(x).max()<.65 and y.min()>-.86 and y.max()<.95:return None
 if group.startswith('Wheel'):p=p-np.asarray(wheelpos[group])
 mesh=bpy.data.meshes.new(name);mesh.from_pydata(p,[],faces);mesh.update()
 lay=mesh.uv_layers.new(name='Source UV');lay.data.foreach_set('uv',uv[faces.reshape(-1)].astype('f4').ravel())
 mesh.materials.append((glass if detail=='near' else far_glass) if group=='Glass' else art)
 obj=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(obj)
 # Weld source seams (loop UVs retained), remove tiny degenerates; collapse
 # only original topology. Panel orientations remain closed.
 bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000025);bm.to_mesh(mesh);bm.free()
 r=ratio*(.275 if detail=='near' else .092)
 if group=='Glass':r=min(1.,.095 if detail=='near' else .064)
 if tri<160:r=.90 if detail=='near' else .60
 if name.startswith(('tire','Circle.002','Circle.003')):r=.33 if detail=='near' else .10
 if tri>60 and r<.99:
  select(obj);dec=obj.modifiers.new('Source mesh collapse','DECIMATE');dec.ratio=max(.016,r);dec.use_collapse_triangulate=True
  bpy.ops.object.modifier_apply(modifier=dec.name)
 # Auto smooth by angle keeps real creases while avoiding flat facet lighting.
 for poly in obj.data.polygons:poly.use_smooth=True
 select(obj)
 # Blender 4.x native angle split. Avoid live modifiers in shipping file.
 try:bpy.ops.object.shade_smooth_by_angle(angle=math.radians(45),keep_sharp_edges=True)
 except Exception:pass
 return obj
def merge_group(items,name):
 bpy.ops.object.select_all(action='DESELECT')
 for ob in items:ob.select_set(True)
 bpy.context.view_layer.objects.active=items[0]
 if len(items)>1:bpy.ops.object.join()
 ob=bpy.context.object;ob.name=name;return ob
for detail in (['far'] if os.environ.get('NIVA_FAR_ONLY')=='1' else ['near','far']):
 groups={}
 for row in parts:
  ob=make(row,detail)
  if ob:groups.setdefault(row[2],[]).append(ob)
 allob=[];empties=[]
 for group,obs in groups.items():
  o=merge_group(obs,group+'_Mesh')
  if group.startswith('Wheel'):
   e=bpy.data.objects.new(group,None);bpy.context.collection.objects.link(e);e.location=wheelpos[group];empties.append(e)
   if detail=='near':o.parent=e
   else:o.location=e.location
  allob.append(o)
 if detail=='far':
  # Two actual far surfaces: combined source atlas and opaque glass.
  allob=[merge_group(allob,'NivaFarStatic')]
  ob=allob[0]
  if len(ob.data.polygons)>6250:
   select(ob);dec=ob.modifiers.new('Final far triangle budget','DECIMATE');dec.ratio=6250./len(ob.data.polygons);dec.use_collapse_triangulate=True
   bpy.ops.object.modifier_apply(modifier=dec.name)
 print('NIVA_BUDGET',detail,sum(len(o.data.polygons) for o in allob),[(o.name,len(o.data.polygons),len(o.data.materials)) for o in allob],flush=True)
 bpy.ops.object.select_all(action='DESELECT')
 for o in allob+empties:o.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(D/f'niva_{detail}.glb'),export_format='GLB',use_selection=True,export_tangents=detail=='near',export_image_format='AUTO')
 for o in allob+empties:bpy.data.objects.remove(o,do_unlink=True)
