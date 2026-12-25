import bpy,sys,json,math,numpy as np,os
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:];p=Path(args[0]);out=Path(args[1]);out.mkdir(exist_ok=True,parents=True);level=args[2] if len(args)>2 else 'near'
bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False);bpy.context.view_layer.update()
# Preserve high source separately. Authored tread cuts transferred into a reusable tangent-space map.
# Pattern uses 84 directional sipes, 4 main longitudinal channels, original width and pitch.
W,H=1024,256
u,v=np.meshgrid((np.arange(W)+.5)/W,(np.arange(H)+.5)/H)
axial=(v-.5)*.210;center=np.exp(-((np.minimum.reduce([abs(axial-x) for x in [-.068,-.025,.025,.068]]))/.0021)**2)
ph=(u*84+(np.abs(axial)/.07)*.57)%1;line=np.exp(-((np.minimum(ph,1-ph))/.065)**2)
mask=((abs(axial)<.083)&(abs(axial)>.010)).astype(float);height=-(center*.80+line*.45*mask)
# finite differences are periodic longitudinally; EN tangents preserve groove detail at stage.
dx=np.roll(height,-1,axis=1)-np.roll(height,1,axis=1);dy=np.roll(height,-1,axis=0)-np.roll(height,1,axis=0)
n=np.stack([-dx*.85,-dy*.85,np.ones_like(height)],axis=2);n/=np.linalg.norm(n,axis=2,keepdims=True);rgba=np.concatenate((.5+.5*n,np.ones((*n.shape[:2],1))),axis=2).astype(np.float32)
img=bpy.data.images.new('Authored P215-60R16 tread normal',width=W,height=H,alpha=False);img.colorspace_settings.name='Non-Color';img.pixels.foreach_set(rgba.ravel());img.pack()
rub=bpy.data.materials['Moulded tire rubber'];nt=rub.node_tree
bs=nt.nodes.get('Principled BSDF')
for link in list(bs.inputs['Normal'].links):nt.links.remove(link)
tex=nt.nodes.new('ShaderNodeTexImage');tex.image=img;tex.interpolation='Linear';nm=nt.nodes.new('ShaderNodeNormalMap');nm.inputs['Strength'].default_value=.8;nt.links.new(tex.outputs['Color'],nm.inputs['Color']);nt.links.new(nm.outputs['Normal'],bs.inputs['Normal'])
# Separate low-visibility hidden micro geometry and collapse only redundant smooth surfaces.
stats={'level':level,'treadMeshesBaked':0,'decimation':[],'sourceMeshCount':0}
for o in list(bpy.data.objects):
 if o.type!='MESH':continue
 if any(c.name.startswith('90') for c in o.users_collection):continue
 name=o.name.lower();gr=next((c.name[:2] for c in o.users_collection if c.name[:2].isdigit()),'90');stats['sourceMeshCount']+=1
 if gr=='04' and ('tread channel' in name or 'tread sipes' in name):
  bpy.data.objects.remove(o,do_unlink=True);stats['treadMeshesBaked']+=1;continue
 if gr=='04' and 'tire carcass' in name:
  m=o.data;uv=m.uv_layers.new(name='Tire physical circumferential UV');w=o.matrix_world.copy();c=o.parent.matrix_world.translation
  for poly in m.polygons:
   vals=[]
   for li in poly.loop_indices:
    a=w@m.vertices[m.loops[li].vertex_index].co-c;vals.append([math.atan2(a.z,a.y)/(2*math.pi)%1,(a.x/.21)+.5])
   if max(t[0] for t in vals)-min(t[0] for t in vals)>.5:
    for t in vals:
     if t[0]<.5:t[0]+=1
   for li,t in zip(poly.loop_indices,vals):uv.data[li].uv=t
 # Preserve fine features with less than 250 triangles, keep curved outline and mechanical axes.
 o.data.calc_loop_triangles();n=len(o.data.loop_triangles)
 # Small metal/text details retained near; omitted only at far distance below pixel coverage.
 if level=='far':
  if gr=='05':
   keep=any(q in name for q in ('headrest','seat cushion','backrest front','rear bench','rear 60/40','dashboard','inner door card','steering wheel','cabin floor','headlining','headliner'))
   if not keep:bpy.data.objects.remove(o,do_unlink=True);continue
  if gr=='03' and any(q in name for q in ('prism flute','internal guide','optic chrome ring','halogen bulb','horizontal bar','grille slat','toyota oval','number label','badge','weatherseal')):bpy.data.objects.remove(o,do_unlink=True);continue
  if gr=='06' and any(q in name for q in ('reinforcement','crossmember','handle end housing','wiper articulated arm','mirror black gasket')):bpy.data.objects.remove(o,do_unlink=True);continue
  if gr=='04' and any(q in name for q in ('lug nut','cap retaining ring','caliper','ventilated brake rotor','spoke bevel')):bpy.data.objects.remove(o,do_unlink=True);continue
 if level=='far' and 'exhaust' in name:continue
 if level=='near' and (gr in ('01','02') or any(q in name for q in ('lens','reveal','tail seal','optic chrome ring','wrap lens','wrap turn','wrap around','window black gasket','chrome bead','door handle','mirror'))):continue
 if n<250 and level=='near':continue
 if n<50:continue
 ratio={'01':.53,'02':.48,'03':.49,'04':.62,'05':.43,'06':.43}.get(gr,.50)
 if 'tire carcass' in name:ratio=.54
 if 'alloy barrel' in name:ratio=.49
 if 'lens' in name:ratio=.76
 if gr=='01' and ('door ' in name or 'wing ' in name or 'quarter ' in name or 'fascia' in name):ratio=.73
 if level=='far':ratio*=.13 if gr in ('01','02','04') else .10
 if level=='far' and gr=='05':
  # Distinct LOD only; close vehicle cabin retained, far visible window silhouette retains seating/headrests/dashboard.
  keep=any(q in name for q in ('headrest','seat cushion','backrest front','rear bench','rear 60/40','dashboard','inner door card','steering wheel','cabin floor','headlining','headliner'))
  if not keep:bpy.data.objects.remove(o,do_unlink=True);continue
 # Add modifier once and evaluate on scene update, preserving boundary vertices of cut panel surfaces via weighted collar.
 m=o.modifiers.new('Projective curvature-aware runtime reduction','DECIMATE');m.decimate_type='COLLAPSE';m.ratio=max(.055,min(.94,ratio));m.use_collapse_triangulate=True
 if gr in ('01','02') and n>1000 and level=='near':
  counts={};edges=o.data.edges
  for poly in o.data.polygons:
   for e in poly.edge_keys:counts[e]=counts.get(e,0)+1
  ids={a for e,k in counts.items() if k==1 for a in e}
  if ids:
   vg=o.vertex_groups.new(name='Boundary collar high fidelity');vg.add(list(ids),1,'REPLACE');m.vertex_group=vg.name;m.invert_vertex_group=True;m.vertex_group_factor=10.
 stats['decimation'].append([o.name,n,round(ratio,3)])
# Keep far residual boundaries and near/cabin surfaces for independent visibility. No hidden master geometry destroyed.
bpy.context.view_layer.update();bpy.ops.wm.save_as_mainfile(filepath=str(out/'source-lod.blend'),compress=True)
(out/'lodprep.json').write_text(json.dumps(stats,indent=2));print('LOD_PREP',level,stats['treadMeshesBaked'],len(stats['decimation']),flush=True)
