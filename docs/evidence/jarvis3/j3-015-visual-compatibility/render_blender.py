import bpy,sys,math
from pathlib import Path
from mathutils import Vector
root=Path(sys.argv[sys.argv.index('--')+1]); mode=sys.argv[sys.argv.index('--')+2]; output=sys.argv[sys.argv.index('--')+3]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
def aim(o,target): o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
def ingest(path,offset):
 ids={o.name for o in bpy.data.objects}
 bpy.ops.import_scene.gltf(filepath=str(path.resolve()))
 objs=[o for o in bpy.data.objects if o.name not in ids]
 for o in objs:
  if not o.parent: o.location += Vector(offset)
 return sum(len(o.data.polygons) for o in objs if o.type=='MESH')
picks=sorted(root.glob('*.gltf')); pts=[]; count=0
if mode in ('day','night','fog','ambient_fallback'):
 count+=ingest(picks[0],(0,0,0)); target=(0,-.5,.65); sc.camera=None
 cam=(8,-14,7); distance=16.0
elif mode=='animals':
 ls={'bird_body':(-1.2,0,.50),'bird_left_wing':(-.99,0,1.05),'bird_right_wing':(-1.41,0,1.05),'bird_tail':(-1.2,-.32,1.02),'sheep_body':(1,0,0),'sheep_head':(1,.52,.68)}
 for k,xyz in ls.items(): count+=ingest(root/(k+'.gltf'),xyz)
 for x in (.81,1.19):
  for y in (-.31,.30): count+=ingest(root/'sheep_leg.gltf',(x,y,.68))
 target=(0,0,.5); cam=(3.15,-6,3.28); distance=4.5
else:
 if mode=='house': picks=[root/(n+'.gltf') for n in ('courtyard_facade','blue_door_module','window_module','earthen_wall_sample')]
 if mode in ('plants','rocks'): picks=sorted(root.glob('*near.gltf'))+sorted(root.glob('*far.gltf'))
 spacing={'house':5.3,'farm':2.9,'plants':3.0,'rocks':5.7,'ground':2.85}[mode]
 cols=2 if mode=='house' else 3
 for i,p in enumerate(picks):
  x=(i%cols-(cols-1)/2)*spacing; y=-(i//cols)*spacing*.76
  count+=ingest(p,(x,y,0))
 target=(0,-((len(picks)-1)//cols)*spacing*.38,.62 if mode!='rocks' else 1.02)
 cam=(target[0]+(5 if mode in ('rocks','house') else 3),target[1]-11,8)
 distance={'house':12.8,'farm':10.5,'plants':10.7,'rocks':18.8,'ground':9.0}[mode]
if mode=='house': target=(-.757,-1.485,1.921); cam=(4.243,-12.485,9.301); distance=13.65
if count<=0: raise RuntimeError('Nothing imported')
if mode not in ('day','night','fog','ambient_fallback'):
 bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.005))
 mat=bpy.data.materials.new('Backdrop'); mat.diffuse_color=(.135,.155,.15,1); mat.use_nodes=True
 mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=mat.diffuse_color
 bpy.context.object.data.materials.append(mat)
bpy.ops.object.camera_add(location=cam); camera=bpy.context.object; aim(camera,target); sc.camera=camera
camera.data.type='ORTHO'; camera.data.ortho_scale=distance
sc.world=bpy.data.worlds.new('Backdrop world'); sc.world.use_nodes=True; bg=sc.world.node_tree.nodes.get('Background')
bg.inputs[0].default_value=(.24,.33,.40,1); bg.inputs[1].default_value=.5
if mode=='night': bg.inputs[0].default_value=(.035,.075,.20,1); bg.inputs[1].default_value=.3
if mode=='fog':
 # Blender artistic corroboration only, separate from actual Godot Environment.
 bpy.ops.mesh.primitive_cube_add(size=55)
 fog=bpy.data.materials.new('Low density reference haze'); fog.use_nodes=True
 nt=fog.node_tree; nt.nodes.clear(); out=nt.nodes.new('ShaderNodeOutputMaterial'); v=nt.nodes.new('ShaderNodeVolumeScatter')
 v.inputs['Density'].default_value=.022; nt.links.new(v.outputs[0],out.inputs['Volume']); bpy.context.object.data.materials.append(fog)
if mode!='ambient_fallback':
 bpy.ops.object.light_add(type='SUN',location=(-4,-5,8)); light=bpy.context.object; aim(light,(0,0,0)); light.data.energy=.58 if mode=='night' else 2.2
 light.data.color=(.54,.65,1) if mode=='night' else (1,.86,.68); light.data.angle=.21
sc.render.engine='CYCLES'; sc.cycles.device='CPU'; sc.cycles.samples=20; sc.cycles.use_denoising=False
sc.render.resolution_x=510; sc.render.resolution_y=320; sc.render.resolution_percentage=100
sc.render.threads_mode='FIXED'; sc.render.threads=2
sc.view_settings.view_transform='AgX'; sc.view_settings.exposure=.35; sc.render.filepath=output
bpy.ops.render.render(write_still=True)
print('RENDERED_IMPORTED_TRIANGLES',count,mode)
