import bpy,sys,math,json,numpy as np
from mathutils import Matrix
from pathlib import Path
p=Path(sys.argv[sys.argv.index('--')+1]);out=Path(sys.argv[sys.argv.index('--')+2]);out.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False);bpy.context.view_layer.update();scene=bpy.context.scene
roots=[bpy.data.objects[x] for x in ['WheelFL','WheelFR','WheelRL','WheelRR']]
for r in roots:
 print('WHEEL ROOT',r.name,tuple(r.location),tuple(r.matrix_world.translation),flush=True)
 for o in list(r.children):
  w=o.matrix_world.copy();c=np.array([tuple(w@v.co) for v in o.data.vertices]).mean(0);target=np.array(r.matrix_world.translation);shift=c-target
  # Directly authored parts made before parent update were translated twice; later Blender ops refreshed the parent.
  # Choose the nearest physically meaningful wheel-centred fit independently for every mesh.
  if np.linalg.norm(c-target)>np.linalg.norm(shift-target):w=r.matrix_world.inverted()@w
  o.matrix_parent_inverse=r.matrix_world.inverted();o.matrix_basis=w
for o in bpy.data.objects:
 if o.type=='FONT':o.data.extrude=0;o.data.bevel_depth=0;o.data.resolution_u=3
bpy.context.view_layer.update();DG=bpy.context.evaluated_depsgraph_get();bounds=[]
for r in roots:
 a=[]
 for o in r.children:
  if o.type!='MESH':continue
  ev=o.evaluated_get(DG);m=ev.to_mesh();a.extend([tuple(o.matrix_world@v.co) for v in m.vertices]);ev.to_mesh_clear()
 a=np.array(a);print(r.name,'bbox',a.min(0),a.max(0),'center',(a.min(0)+a.max(0))/2,flush=True)
# Re-save repaired editable source. No release/source lost.
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Toyota-Camry-XV40-source.blend'),compress=True)
# Batch meshes in disposable export scene by rigid wheel part or functional category; keep original source objects.
# Use direct combined geometry preserving material slots and normals; Blender join can retain separate surfaces.
def select(objs):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objs:o.select_set(True)
 bpy.context.view_layer.objects.active=objs[0]
# Convert text to actual flat mesh and apply bevel modifiers for export.
for o in list(bpy.data.objects):
 if o.type=='FONT'and not any(c.name.startswith('90') for c in o.users_collection):
  select([o]);bpy.ops.object.convert(target='MESH')
for r in roots:
 objects=[o for o in r.children if o.type=='MESH'];select(objects);bpy.ops.object.join();o=bpy.context.view_layer.objects.active;o.name='Rolling'+r.name[5:]
# Do not merge body door/hood/trunk moving panels. Merge only fixed same-feature detail groups.
for group in ['03 - optics and grille','05 - cabin','06 - chassis and trim']:
 c=bpy.data.collections[group];objs=[o for o in c.objects if o.type=='MESH' and o.parent not in roots]
 # Evaluate modifiers before join to keep fine detail.
 for o in objs:
  if len(o.modifiers):
   select([o]);bpy.ops.object.convert(target='MESH')
 # Keep clear glass separate for alpha sorting and dashboard needle/steering as standalone.
 moving=[o for o in objs if 'steering wheel rim' in o.name.lower() or 'needle' in o.name.lower() or 'lens' in o.name.lower() or 'pull handle' in o.name.lower()]
 keep=[o for o in objs if o not in moving]
 if keep:select(keep);bpy.ops.object.join();bpy.context.view_layer.objects.active.name=group[5:]+' batched fixed geometry'
# Actual scene render data only; no studio cameras/floor.
keep=[o for o in bpy.data.objects if not any(c.name.startswith('90') for c in o.users_collection) and o.type in ['MESH','EMPTY']];select(keep)
bpy.ops.export_scene.gltf(filepath=str(out/'Toyota-Camry-XV40-candidate.glb'),export_format='GLB',use_selection=True,export_cameras=False,export_lights=False,export_animations=False,export_extras=False)
DG=bpy.context.evaluated_depsgraph_get();a=[];tris=0
for o in keep:
 if o.type!='MESH':continue
 ev=o.evaluated_get(DG);m=ev.to_mesh();m.calc_loop_triangles();tris+=len(m.loop_triangles);a.extend([tuple(o.matrix_world@v.co) for v in m.vertices]);ev.to_mesh_clear()
a=np.array(a);r={'bounds_min':a.min(0).tolist(),'bounds_max':a.max(0).tolist(),'dimensions_xyz':(a.max(0)-a.min(0)).tolist(),'triangle_count':tris,'mesh_objects':sum(o.type=='MESH' for o in keep),'wheel_station_names':[o.name for o in roots]};(out/'metrics-fixed.json').write_text(json.dumps(r,indent=2));print('FIXED',r,flush=True)
