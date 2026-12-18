"""Build linked low-weight alternatives from the master. Run after build_wheels.py."""
import bpy,math,json,struct
import numpy as np
from pathlib import Path
from math import sin,cos,pi
D=Path(__file__).resolve().parent
def triangles(path):
 b=path.read_bytes();sz=struct.unpack('<I',b[12:16])[0];g=json.loads(b[20:20+sz]);return sum(sum(g['accessors'][p['indices']]['count']//3 for p in g['meshes'][n['mesh']]['primitives']) for n in g['nodes'] if 'mesh' in n)
for label,N,rate in [('Game',64,.2135),('Traffic',32,.075)]:
 bpy.ops.wm.open_mainfile(filepath=str(D/'OROM_CorollaS_Wheels_R2.blend'))
 sc=bpy.context.scene
 objs={o.data.name:o for o in sc.objects if o.type=='MESH'}
 old=bpy.data.meshes['Tire_205_55_R16']; rubber=bpy.data.materials['Sidewall | charcoal elastomer'];m=bpy.data.materials['Tread | fresh friction rubber'].copy();m.name='Patterned road tread, baked normal'
 A=192;B=96
 yy,xx=np.mgrid[:B,:A];u=(xx+.5)/A;v=(yy+.5)/B
 lane=np.minimum(5,(u*6).astype(int));uu=u*6-lane
 # two repeats per tile. Different timing/angle for each shoulder rib, with full-depth circumferential channels.
 angle=np.where(lane<3,1,-1)
 t=(2*v+(.42*(uu-.5)+.22*(uu-.5)**2)*angle+np.take([.18,.68,.35,.85,.02,.48],lane))%1
 dist=np.minimum(np.minimum(t,1-t),abs(t-.49))
 ramp=lambda a:np.clip(a,0,1)**2*(3-2*np.clip(a,0,1))
 h=ramp((dist-.018)/.060)*ramp((np.minimum(uu,1-uu)-.022)/.09)
 gx=(np.roll(h,-1,axis=1)-np.roll(h,1,axis=1));gy=(np.roll(h,-1,axis=0)-np.roll(h,1,axis=0));norm=np.stack([-gx*1.5,-gy*1.3,np.ones_like(gx)],axis=2);norm/=np.linalg.norm(norm,axis=2,keepdims=True)
 rgba=np.ones((B,A,4),np.float32);rgba[:,:,:3]=norm*.5+.5
 image=bpy.data.images.new('Touring tread sculpt 192x96',width=A,height=B,alpha=False);image.colorspace_settings.name='Non-Color';image.pixels.foreach_set(rgba.ravel());image.pack()
 nt=m.node_tree; tex=nt.nodes.new('ShaderNodeTexImage');tex.image=image;tex.extension='REPEAT';nm=nt.nodes.new('ShaderNodeNormalMap');nm.inputs['Strength'].default_value=.74;nt.links.new(tex.outputs['Color'],nm.inputs['Color']);nt.links.new(nm.outputs['Normal'],nt.nodes.get('Principled BSDF').inputs['Normal'])
 # Ring transitions preserved even in traffic version, smooth sidewall/baked tread. Closed profile.
 half=[(0,.31595),(.026,.31575),(.049,.3153),(.065,.3143),(.079,.3124),(.087,.309),(.095,.301),(.100,.289),(.1025,.268),(.100,.247),(.0955,.224),(.0952,.218),(.0948,.2165),(.0932,.2148),(.089,.2075),(.084,.2024)]
 if N<40:half=[half[k] for k in (0,3,5,6,7,8,9,10,14,15)]
 prof=[(-x,r) for x,r in half[:0:-1]]+half
 verts=[];faces=[];uvs=[];idx=[];K=len(prof)
 for i in range(N):
  a=i/N*2*pi
  for x,r in prof:verts.append((x,r*sin(a),r*cos(a)))
 for i in range(N):
  for j in range(K):
   # Order reversed for normal out from the tire; x advances from left to right across crown.
   i2=(i+1)%N;j2=(j+1)%K
   faces.append((i*K+j,i*K+j2,i2*K+j2,i2*K+j))
   us=[(prof[k][0]/.194+.5) for k in (j,j2)]
   uvs.extend([(us[0],i/N*29),(us[1],i/N*29),(us[1],(i+1)/N*29),(us[0],(i+1)/N*29)])
   idx.append(1 if j2>j and min(prof[j][1],prof[j2][1])>=.299 else 0)
 me=bpy.data.meshes.new('Tire_205_55_R16_'+label);me.from_pydata(verts,[],faces);me.materials.append(rubber);me.materials.append(m);me.update()
 # Cross section order above points inward; flip mesh and UV order together.
 uv=me.uv_layers.new(name='TreadTile')
 for j,p in enumerate(me.polygons):
  p.material_index=idx[j];p.use_smooth=True
  for q,l in enumerate(p.loop_indices):uv.data[l].uv=uvs[4*j+q]
  if j==len(me.polygons)//2:pass
 # Orient outward; the sidewall side test also holds on the crown radial normal.
 if me.polygons[K//2].normal.z<0:me.flip_normals()
 for o in sc.objects:
  if o.type=='MESH' and o.data==old:o.data=me
 for name,o in objs.items():
  if name=='Tire_205_55_R16':continue
  # Shared mesh evaluated once then reused by all four original-wheel stations.
  others=[a for a in sc.objects if a.type=='MESH' and a.data==o.data]
  dmesh=o.modifiers.new('Adaptive retention','DECIMATE');dmesh.ratio=(rate if name.startswith('FiveBlade') else (.235 if label=='Game' else rate)*.87);dmesh.use_collapse_triangulate=True
  dep=bpy.context.evaluated_depsgraph_get();e=o.evaluated_get(dep);new=bpy.data.meshes.new_from_object(e,preserve_all_data_layers=True,depsgraph=dep);new.name=name+'_'+label;new.validate(verbose=False,clean_customdata=False);new.update()
  o.modifiers.clear()
  for a in others:a.data=new
 sc.render.engine='CYCLES';sc.cycles.use_denoising=False
 path=D/('OROM_CorollaS_Wheels_'+label+'_R2.glb')
 bpy.context.preferences.filepaths.save_version=0
 if label=='Game':bpy.ops.wm.save_as_mainfile(filepath=str(path.with_suffix('.blend')),compress=True)
 bpy.ops.export_scene.gltf(filepath=str(path),export_extras=True,export_animations=False,export_yup=True,export_lights=False,export_cameras=False)
 print('asset',path.name,'bytes',path.stat().st_size,'total triangles',triangles(path))
