"""Offline adaptation of CC-BY UAZ452. Keep the author's body shape, adapt livery,
fit the original route envelope, preserve four separated circular pivots and the
source interior. No new roadside props, logos or engine geometry."""
import bpy,sys,numpy as np,math
from mathutils import Vector
from pathlib import Path
from collections import defaultdict
src,out=sys.argv[sys.argv.index('--')+1:];out=Path(out)
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=src)
bpy.context.view_layer.update()
pieces=[];wheelgr=defaultdict(list)
def parentnames(o):
 r=[]
 while o:r.append(o.name);o=o.parent
 return r
for o in bpy.context.scene.objects:
 if o.type!='MESH':continue
 mat=o.data.materials[0] if o.data.materials else None; name=mat.name.split('.')[0] if mat else 'unknown'
 pts=np.array([o.matrix_world@v.co for v in o.data.vertices]);lo=pts.min(0);hi=pts.max(0);ctr=(lo+hi)/2;dim=hi-lo
 if name in ['road','striponroad'] or lo[0]<-1.4 or hi[0]>1.4 or lo[1]<-2.9 or hi[1]>2.9:continue
 ancestors=parentnames(o)
 wg=next((n for n in ancestors if n.startswith(('F_wheel_','B_wheel_'))),None)
 # One rim is parented to the opposite rear wheel in original artwork; assign by actual centre.
 sector='Coachwork'
 if wg:
  sector='Wheel'+('F' if ctr[1]>0 else 'R')+('L' if ctr[0]<0 else 'R')
  wheelgr[sector].append(pts)
 # Explicit preserve authored cabin; engine internals not visible in fixed service skin.
 if any('motor' in x.lower() or 'engine' in x.lower() for x in ancestors):continue
 if name=='windows':cat='Glass';color=[.33,.48,.52,1.]
 elif name=='white_metal':cat='Enamel';color=[.64,.69,.65,1.]
 elif name=='blue_metal' and sector=='Coachwork':cat='Enamel';color=[.06,.26,.235,1.]
 elif name=='blue_metal':cat='Metal';color=[.18,.21,.20,1.]
 elif name in ('metal','metal2','mirror'):cat='Metal';color=[.43,.47,.48,1.] if name!='mirror' else [.32,.40,.43,1.]
 elif name in ('main_light','turns_light','red_turns'):cat='Lens';color={'main_light':[.76,.72,.61,1.], 'turns_light':[.69,.27,.045,1.], 'red_turns':[.49,.019,.024,1.]}[name]
 else:
  cat='Trim';node=next((n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None) if mat and mat.node_tree else None
  color=list(node.inputs['Base Color'].default_value) if node else [.11,.13,.12,1.]
  if name in ('rubber','black_metal','black_second','plastic_black'):color=[.022,.029,.025,1.]
  elif name in ('whitesign',):color=[.66,.68,.64,1.]
  elif name=='leather':color=[.095,.13,.119,1.]
 poly=[tuple(p.vertices) for p in o.data.polygons]
 normmat=o.matrix_world.to_3x3().inverted_safe().transposed()
 normals=np.array([normmat@v.vector for v in o.data.corner_normals]);smooth=[p.use_smooth for p in o.data.polygons]
 pieces.append((sector,cat,color,pts,poly,normals,smooth))
allpts=np.concatenate([p[3] for p in pieces]);lo=allpts.min(0);hi=allpts.max(0)
print('BODIES RAW X,Y,Z',lo,hi,'wheels',sorted(wheelgr.keys()),flush=True)
sc=np.array([1.82/(hi[0]-lo[0]),4.20/(hi[1]-lo[1]),2.02/(hi[2]-lo[2])]);offs=np.array([(lo[0]+hi[0])/2,(lo[1]+hi[1])/2,lo[2]])
centres={}
wheel_trans={}
for wg,ws in wheelgr.items():
 p=np.concatenate(ws);a,b=p.min(0),p.max(0);c=(a+b)*.5
 center=(c-offs)*sc;center[2]=.306
 centres[wg]=center
 # Keep circular tires with the runtime .306m rolling radius and same wheel axis.
 # Scale both radial axes by a single factor; preserve lateral width.
 radial=.612/max(b[1]-a[1],b[2]-a[2])
 wheel_trans[wg]=(c,np.array([sc[0],radial,radial]))
 print('PIVOT',wg,'old',c,'new Blender',center,'tire radius fit',radial,flush=True)
bags=defaultdict(lambda:[[],[],[],[],[]])
for sector,cat,color,p,f,no,sm in pieces:
 if sector=='Coachwork':vs=(p-offs)*sc;ns=no/sc
 else:
  cc,rs=wheel_trans[sector];vs=(p-cc)*rs;ns=no/rs
 b=bags[sector,cat];k=len(b[0]);b[0].extend(vs.tolist());b[1].extend([[k+i for i in x] for x in f]);b[2].extend([color]*len(vs));b[3].extend((ns/np.maximum(1e-8,np.linalg.norm(ns,axis=1,keepdims=True))).tolist());b[4].extend(sm)
# Cleanup imported display-staging objects; export only vehicle parts.
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
materials={}
for cat,(metal,rough) in {'Enamel':(.2,.31),'Trim':(.02,.62),'Lens':(.0,.2),'Metal':(.78,.31),'Glass':(.0,.12)}.items():
 m=bpy.data.materials.new(cat);m.use_nodes=True;tree=m.node_tree;ps=tree.nodes.get('Principled BSDF');ps.inputs['Metallic'].default_value=metal;ps.inputs['Roughness'].default_value=rough
 if cat=='Glass':ps.inputs['Base Color'].default_value=[.18,.29,.34,1];ps.inputs['Alpha'].default_value=.29
 else:
  vcol=tree.nodes.new('ShaderNodeVertexColor');vcol.layer_name='SurfaceTint';tree.links.new(vcol.outputs['Color'],ps.inputs['Base Color'])
 materials[cat]=m
parts=[]
for (sector,cat),(vs,fs,col,normals,smooth) in bags.items():
 m=bpy.data.meshes.new(sector+'_'+cat);m.from_pydata(vs,[],fs);m.update()
 c=m.color_attributes.new(name='SurfaceTint',type='FLOAT_COLOR',domain='POINT');c.data.foreach_set('color',np.array(col,dtype=np.float32).ravel())
 m.materials.append(materials[cat])
 for n,p in enumerate(m.polygons):p.use_smooth=smooth[n]
 m.normals_split_custom_set(normals)
 ob=bpy.data.objects.new(sector+'_'+cat,m);bpy.context.collection.objects.link(ob);parts.append((sector,cat,ob))
# Use exact world coordinate root, four named pivot empties.
for lod,ratio in [('far',.03),('near',.14)]:
 copies=[];pivots={}
 for label,centre in centres.items():
  o=bpy.data.objects.new(label,None);bpy.context.collection.objects.link(o);o.location=centre;pivots[label]=o
 for sector,cat,ob in parts:
  c=ob.copy();c.data=ob.data.copy();c.name=f'{sector}_{cat}_{lod}';bpy.context.collection.objects.link(c);copies.append(c)
  if sector in pivots:c.parent=pivots[sector]
  # Preserve slit glazing and small optical shapes more than invisible trim.
  n=len(c.data.polygons);bpy.context.view_layer.objects.active=c
  if n>90 and cat!='Glass':
   mod=c.modifiers.new('Mobile distance budget','DECIMATE');rr=(.24 if lod=='near' else .045) if sector.startswith('Wheel') and cat=='Trim' else ratio
   if lod=='near' and cat=='Enamel':rr=.32
   mod.ratio=min(1.,max(rr,60./n));mod.use_collapse_triangulate=True
   bpy.ops.object.modifier_apply(modifier=mod.name)
 # Far glass still has geometry but keeps high details from rendering through window.
 g=materials['Glass'].node_tree.nodes.get('Principled BSDF');g.inputs['Alpha'].default_value=1. if lod=='far' else .29
 if lod=='far':
  # The four pivots remain metadata; the distant silhouette is ONE static draw.
  m=bpy.data.materials.new('DistanceTint');m.use_nodes=True;t=m.node_tree;ps=t.nodes.get('Principled BSDF');ps.inputs['Roughness'].default_value=.48
  tint=t.nodes.new('ShaderNodeVertexColor');tint.layer_name='SurfaceTint';t.links.new(tint.outputs['Color'],ps.inputs['Base Color'])
  bpy.context.view_layer.update()
  for o in copies:
   w=o.matrix_world.copy();o.parent=None;o.matrix_world=w
   if 'Glass' in o.name:
    for vert in o.data.color_attributes['SurfaceTint'].data:vert.color=[.08,.14,.16,1.]
   o.data.materials.clear();o.data.materials.append(m)
  bpy.ops.object.select_all(action='DESELECT')
  for o in copies:o.select_set(True)
  bpy.context.view_layer.objects.active=next(o for o in copies if o.name.startswith('Coachwork'))
  bpy.ops.object.join();copies=[bpy.context.view_layer.objects.active]
  # Collapse may place a vertex outside the authored road envelope. Keep
  # the distant silhouette inside the exact same approved sweep.
  ob=copies[0];M=ob.matrix_world;Mi=M.inverted_safe()
  for vert in ob.data.vertices:
   w=M@vert.co;w.x=max(-.91,min(.91,w.x));w.y=max(-2.10,min(2.10,w.y));w.z=max(0.,min(2.02,w.z));vert.co=Mi@w
 bpy.ops.object.select_all(action='DESELECT')
 for o in copies+list(pivots.values()):o.select_set(True)
 fn=out/f'clinic_{lod}.glb';bpy.ops.export_scene.gltf(filepath=str(fn),export_format='GLB',use_selection=True,export_vertex_color='MATERIAL')
 print('LOD',lod,'tri',sum(len(x.data.polygons) for x in copies),'parts',len(copies),'bytes',fn.stat().st_size,flush=True)
 for o in copies+list(pivots.values()):bpy.data.objects.remove(o,do_unlink=True)
print('UAZ ADAPTED',flush=True)
