import bpy,sys,json,numpy as np,math
from collections import defaultdict
from pathlib import Path
from mathutils import Matrix,Vector
script_args=sys.argv[sys.argv.index('--')+1:];p=Path(script_args[0]);out=Path(script_args[1]);level=script_args[2] if len(script_args)>2 else 'near';out.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get()
roots={bpy.data.objects[n].name:bpy.data.objects[n] for n in ['WheelFL','WheelFR','WheelRL','WheelRR']}
groups=defaultdict(list)
for o in bpy.data.objects:
 if o.type not in ('MESH','FONT','CURVE'):continue
 gl=next((c.name[:2] for c in o.users_collection if c.name[:2].isdigit()),'90')
 if gl=='90':continue
 name=o.name.lower()
 if o.parent and o.parent.name in roots:k=('Rolling'+o.parent.name[5:],o.parent.name)
 elif gl=='01':k=(('Fixed exterior painted shell' if level=='far' else o.name),None) # structural, editable panels and true holes
 elif gl=='02' and ('window' in name or 'lens' in name or 'windshield glass' in name):k=((('Glazing and transparent lens' if any(z in name for z in ('glass centre','tempered window','outer headlamp lens')) else 'Fixed glass trim') if level=='far' else o.name),None)
 elif gl=='05' and ('needle' in name or 'steering wheel rim' in name) and level!='far':k=(o.name,None)
 else:k=({'02':'Fixed glass trim','03':'Lamps and exterior detail','05':'Cabin interior','06':'Exterior trim'}.get(gl,o.name),None)
 groups[k].append(o)
print('START GROUPS',len(groups),sum(map(len,groups.values())),flush=True)
coll=bpy.data.collections.new('EXPORT BATCH ONLY');bpy.context.scene.collection.children.link(coll);objs=[];tri=0;bounds=[]
for (name,root),members in groups.items():
 V=[];F=[];MI=[];SM=[];UV=[];NORM=[];mats=[];mapmat={}
 # Local vertices relative to parent root; preserving wheel centers and actual normals.
 T=roots[root].matrix_world.inverted() if root else Matrix.Identity(4)
 for o in members:
  ev=o.evaluated_get(dg);m=ev.to_mesh();m.calc_loop_triangles();base=len(V);w=T@o.matrix_world
  arr=[w@v.co for v in m.vertices];V.extend(arr);normal_mat=w.to_3x3().inverted().transposed()
  bounds.extend([tuple(o.matrix_world@v.co) for v in m.vertices])
  mm=[]
  for ma in m.materials:
   key=ma.name if ma else 'Missing'
   if key not in mapmat:mapmat[key]=len(mats);mats.append(ma)
   mm.append(mapmat[key])
  for f in m.loop_triangles:
   F.append(tuple(base+i for i in f.vertices));MI.append(mm[f.material_index] if mm else 0);SM.append(bool(m.polygons[f.polygon_index].use_smooth));UV.extend([tuple(m.uv_layers.active.data[i].uv) for i in f.loops] if m.uv_layers.active else [(0.,0.)]*3);NORM.extend([tuple((normal_mat@m.corner_normals[i].vector).normalized()) for i in f.loops])
  ev.to_mesh_clear()
 if not F:continue
 me=bpy.data.meshes.new(name+' export');me.from_pydata(V,[],F);me.update()
 for ma in mats:
  if ma:me.materials.append(ma)
 me.polygons.foreach_set('material_index',MI);me.polygons.foreach_set('use_smooth',SM);uv=me.uv_layers.new(name='UVMap');uv.data.foreach_set('uv',np.asarray(UV,dtype=np.float32).ravel());me.normals_split_custom_set(NORM)
 o=bpy.data.objects.new(name+' runtime',me);coll.objects.link(o);o.name=name+'Runtime'
 if root:o.parent=roots[root];o.matrix_parent_inverse=Matrix.Identity(4);o.matrix_basis=Matrix.Identity(4)
 objs.append(o);tri+=len(F)
 print('GROUP',name,len(F),len(mats),flush=True)
bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT')
for o in objs+list(roots.values()):o.select_set(True)
bpy.context.view_layer.objects.active=objs[0];bpy.ops.export_scene.gltf(filepath=str(out/'Toyota-Camry-XV40-candidate.glb'),export_format='GLB',use_selection=True,export_cameras=False,export_lights=False,export_animations=False,export_extras=False)
a=np.array(bounds);r={'bounds_min':a.min(0).tolist(),'bounds_max':a.max(0).tolist(),'dimensions_xyz':(a.max(0)-a.min(0)).tolist(),'triangles':tri,'mesh_objects':len(objs),'material_surfaces':sum(len(o.data.materials) for o in objs),'wheel_station_names':list(roots)};(out/'metrics-fixed.json').write_text(json.dumps(r,indent=2));print('FIXED',r,flush=True)
