import bpy,bmesh,numpy as np,sys
from pathlib import Path
from mathutils import Vector
out=Path(sys.argv[-1]).resolve();a=np.load(out/'parts.npz');groups=['Coachwork','Glass','WheelFL','WheelFR','WheelRL','WheelRR'];bpy.ops.wm.read_factory_settings(use_empty=True)
def material(name):
 m=bpy.data.materials.new(name);m.use_nodes=True;t=m.node_tree;p=t.nodes.get('Principled BSDF');return m,t,p
art,t,pp=material('IZH_Coachwork_PBR')
def tex(t,name,srgb):
 n=t.nodes.new('ShaderNodeTexImage');n.image=bpy.data.images.load(str(out/name));n.image.colorspace_settings.name='sRGB' if srgb else 'Non-Color';return n
t.links.new(tex(t,'paint.jpg',True).outputs['Color'],pp.inputs['Base Color']);orm=tex(t,'surface.png',False);sep=t.nodes.new('ShaderNodeSeparateColor');t.links.new(orm.outputs['Color'],sep.inputs[0]);t.links.new(sep.outputs['Green'],pp.inputs['Roughness']);t.links.new(sep.outputs['Blue'],pp.inputs['Metallic'])
nm=t.nodes.new('ShaderNodeNormalMap');t.links.new(tex(t,'normal.png',False).outputs[0],nm.inputs['Color']);t.links.new(nm.outputs['Normal'],pp.inputs['Normal'])
glass,t,p=material('Glass_IZH');p.inputs['Base Color'].default_value=(.27,.39,.43,1);p.inputs['Roughness'].default_value=.13;p.inputs['Alpha'].default_value=.20
far,t,p=material('IZH_DistanceTint');p.inputs['Roughness'].default_value=.48;n=t.nodes.new('ShaderNodeVertexColor');n.layer_name='Tint';t.links.new(n.outputs['Color'],p.inputs['Base Color'])
def object_for(g,lod):
 group=groups.index(g);sel=(a['group']==group)
 if lod=='far':sel&=a['far']
 src=a['faces'][sel]; idx,fac=np.unique(src,return_inverse=True);fac=fac.reshape(-1,3)
 # Use real connected geometry, retaining per-corner UVs/normals at the source seams.
 vert,ix=np.unique(np.round(a['pos'][idx],6),axis=0,return_inverse=True);ix=ix.reshape(-1)
 m=bpy.data.meshes.new(g);m.from_pydata(vert.tolist(),[],ix[fac].tolist());m.update()
 m.polygons.foreach_set('use_smooth', [True]*len(fac));m.normals_split_custom_set(a['norm'][src.ravel()].tolist())
 if lod=='near' and g!='Glass':
  uv=a['uv'][src.ravel()].copy();uv[:,1]=1-uv[:,1];layer=m.uv_layers.new(name='Atlas');layer.data.foreach_set('uv',uv.astype('f4').ravel())
 if lod=='far':
  col=a['color'][src.ravel()].copy()
  if g=='Glass':col[:]=[.08,.145,.17]
  layer=m.color_attributes.new(name='Tint',type='FLOAT_COLOR',domain='CORNER');layer.data.foreach_set('color',np.column_stack((col,np.ones(len(col)))).astype('f4').ravel())
 m.materials.append(far if lod=='far' else (glass if g=='Glass' else art))
 o=bpy.data.objects.new(g+'_mesh',m);bpy.context.collection.objects.link(o);bpy.context.view_layer.objects.active=o
 # Keep shaped windows; distant mesh includes exterior outline and rubber/steel wheels only.
 ratio=(.24 if g.startswith('Wheel') else .31) if lod=='near' else (.025 if g.startswith('Wheel') else .101)
 if g=='Glass':ratio=1 if lod=='near' else .30
 mod=o.modifiers.new('Geometric distance budget','DECIMATE');mod.ratio=ratio;mod.use_collapse_triangulate=True;bpy.ops.object.modifier_apply(modifier=mod.name)
 return o
for lod in ['near','far']:
 os=[];ps=[]
 for g in groups:
  o=object_for(g,lod);os.append(o)
  if g.startswith('Wheel'):
   p=bpy.data.objects.new(g,None);bpy.context.collection.objects.link(p);p.location=a[g].tolist();ps.append(p)
   if lod=='near':o.parent=p
   else:o.location=p.location
 if lod=='far':
  bpy.ops.object.select_all(action='DESELECT')
  for ob in os:ob.select_set(True)
  bpy.context.view_layer.objects.active=os[0];bpy.ops.object.join();os=[bpy.context.view_layer.objects.active]
 bpy.ops.object.select_all(action='DESELECT')
 for ob in os+ps:ob.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(out/f'market_{lod}.glb'),export_format='GLB',use_selection=True,export_vertex_color='MATERIAL',export_image_format='AUTO',export_tangents=(lod=='near'))
 print('NATIVE_SOURCE',lod,'triangles',sum(len(x.data.polygons) for x in os))
 for o in os+ps:bpy.data.objects.remove(o,do_unlink=True)
