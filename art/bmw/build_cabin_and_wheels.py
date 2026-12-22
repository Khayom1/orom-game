import bpy, json, math, hashlib, random, sys, argparse
from mathutils import Matrix, Vector
from pathlib import Path
cli=argparse.ArgumentParser(description='Rebuild the BMW cabin and mechanical visual splits from the licensed source.')
cli.add_argument('source_obj',type=Path)
cli.add_argument('output_directory',type=Path)
args=cli.parse_args(sys.argv[sys.argv.index('--')+1:])
source=args.source_obj.resolve(strict=True)
OUT=args.output_directory.resolve()
OUT.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.wm.obj_import(filepath=str(source),use_split_groups=True)
def material(name,rgb,metal,rough,*,coat=0,alpha=1):
    m=bpy.data.materials.new(name);m.use_nodes=True
    n=m.node_tree.nodes.get('Principled BSDF')
    for key,val in {'Base Color':(*rgb,1),'Metallic':metal,'Roughness':rough,'Coat Weight':coat,'Coat Roughness':.30,'Alpha':alpha}.items():
        n.inputs[key].default_value=val
    m.diffuse_color=(*rgb,alpha)
    return m
mats={
'paint':material('Frozen Deep Green metallic',(0.028,.072,.050),.53,.41,coat=.35),
'carbon':material('Satin carbon fibre',(.021,.025,.026),.25,.33,coat=.27),
'bronze':material('Gold Bronze',(.31,.173,.071),.77,.30,coat=.09),
'grille':material('Graphite trim',(.017,.019,.021),.09,.33,coat=.16),
'glass':material('Smoke glass',(.095,.119,.135),.05,.10,coat=.30,alpha=.27),
'lamp':material('Lamp lens',(.70,.76,.78),.21,.16,coat=.27),
'red':material('Red lamp lens',(.20,.007,.009),.10,.22,coat=.32),
'tire':material('Tyre rubber',(.019,.020,.022),.00,.76),
'metal':material('Machined steel',(.25,.27,.29),.72,.36),
'leather':material('Dark leather',(.038,.036,.040),.0,.54,coat=.07),
'redtrim':material('Crimson trim',(.23,.014,.019),.0,.54),
'plate':material('Neutral plate',(.66,.67,.65),.04,.44)
}
# Small original weave tile; packed into both the Blender and portable glTF.
s=128; im=bpy.data.images.new('OROM carbon 2x2 twill',width=s,height=s,alpha=False)
colors=[]
for y in range(s):
 for x in range(s):
    i,j=x//16,y//16; u=(x%16+.5)/16; v=(y%16+.5)/16
    a=.024+.024*(math.sin(math.pi*(u if (i+j)%4<2 else v))**2)
    if min(u,v,1-u,1-v)<.08:a*=.73
    colors.extend((a,a*1.035,a*1.07,1))
im.pixels.foreach_set(colors); im.update()
im.pack()
n=mats['carbon'].node_tree.nodes.new('ShaderNodeTexImage');n.image=im
mats['carbon'].node_tree.links.new(n.outputs['Color'],mats['carbon'].node_tree.nodes.get('Principled BSDF').inputs['Base Color'])

# Separate cabin hides and coated hard surfaces. Specular shine is intentional on
# screen cover, paddles and black chrome, not on the Alcantara wheel or leather.
cabin={
 'merino': material('Cabin | Black Merino leather',(.034,.033,.030),0,.45,coat=.09),
 'mugello': material('Cabin | Mugello red bolsters',(.23,.012,.020),0,.40,coat=.08),
 'alcantara': material('Cabin | M Alcantara textile',(.026,.025,.024),0,.79),
 'dash': material('Cabin | Padded dashboard / door shell',(.031,.032,.033),0,.55,coat=.05),
 'mcarb': material('Cabin | M Aluminium Carbon dark trim',(.039,.043,.046),.52,.23,coat=.34),
 'fiber': material('Cabin | Glossed CFRP',(.030,.032,.034),.29,.24,coat=.42),
 'screen': material('Cabin | Display cover / reflective black glass',(.012,.016,.020),.19,.13,coat=.53),
 'black_chrome': material('Cabin | Black chrome',(.061,.069,.078),.77,.16,coat=.36),
 'mechanical': material('Cabin | Seat mount satin steel',(.034,.037,.041),.62,.32,coat=.11),
 'mred': material('Cabin | Red contact/detail',(.28,.009,.015),0,.32,coat=.20),
 'twill': material('Cabin | Safety belt woven textile',(.027,.028,.030),0,.64),
}
mats.update(cabin)
for key in ['merino','mugello','alcantara']:
 bs=cabin[key].node_tree.nodes.get('Principled BSDF')
 bs.inputs['Sheen Weight'].default_value=.29 if key=='alcantara' else .12
 bs.inputs['Sheen Roughness'].default_value=.72
for key in ['black_chrome','screen','fiber','mcarb','mred']:
 bs=cabin[key].node_tree.nodes.get('Principled BSDF')
 bs.inputs['Coat Roughness'].default_value=.12 if key in ['black_chrome','screen'] else .21
 bs.inputs['Specular IOR Level'].default_value=.57

def add_original_tile(key, variant, period, base, amp):
 m=cabin[key];nt=m.node_tree;bs=nt.nodes.get('Principled BSDF')
 n=128;im=bpy.data.images.new('OROM | '+variant,width=n,height=n,alpha=False)
 im.colorspace_settings.name='sRGB'
 rng=random.Random(624)
 pix=[]
 for j in range(n):
  for i in range(n):
   u=(i+.5)/n;v=(j+.5)/n
   r=rng.random()-.5
   if key in ['fiber','mcarb']:
    a=int(u*8);b=int(v*8);su=(u*8)%1;sv=(v*8)%1
    along=su if (a+b)%4<2 else sv
    mul=.75+.25*math.sin(math.pi*along)**1.4 + .12*r
   else:
    mul=1.0+amp*(.48*r+.23*math.sin(math.tau*(u*11+v*9))+.20*math.cos(math.tau*(u*7-v*6+r*.26)))
   pix.extend([max(.002,min(.98,x*mul)) for x in base]+[1.0])
 im.pixels.foreach_set(pix);im.update();im.pack()
 t=nt.nodes.new('ShaderNodeTexImage');t.image=im;t.label=variant
 nt.links.new(t.outputs['Color'],bs.inputs['Base Color'])
 cabin_period[key]=period
cabin_period={}
add_original_tile('merino','black leather grain',.052,(.184,.177,.168),.32)
add_original_tile('mugello','Mugello red fine leather grain',.052,(.49,.100,.132),.27)
add_original_tile('alcantara','charcoal Alcantara texture',.038,(.158,.153,.147),.39)
add_original_tile('fiber','CFRP weave',.025,(.206,.213,.223),.23)
add_original_tile('mcarb','dark aluminium carbon effective texture',.031,(.240,.247,.255),.22)
add_original_tile('twill','belt webbing',.035,(.149,.152,.158),.35)
cabingroups={
 'interior0011':'dash','interior0021':'alcantara','interior0031':'merino',
 'interior0041':'mcarb','interior0051':'dash','interior0061':'mcarb',
 'interior0071':'dash','interior0081':'screen','interior1':'dash','miscdash1':'screen',
 'seats0011':'merino','seats0021':'merino','seats0031':'mugello','seats0041':'mechanical',
 'seats0051':'fiber','seats0061':'merino','seats1':'merino',
 'steeringwheel0011':'alcantara','steeringwheel0021':'black_chrome','steeringwheel0031':'fiber',
 'steeringwheel0041':'black_chrome','steeringwheel0051':'alcantara','steeringwheel1':'dash',
 'miscseatbelts0011':'twill','miscseatbelts0021':'twill','miscseatbelts1':'mred',
}
# Part groups belong to the outward door only if their shell is shared.
# Reassign only known interior panel sub-groups; paint and exterior trims stay intact.
for door in ('doordsidef','doorpsidef','doordsider','doorpsider'):
 for suffix,kind in [('0041','black_chrome'),('0051','mcarb'),('0061','merino')]:
  cabingroups[door+suffix]=kind

def classify(o):
 n=o.name.lower(); orig=o.data.materials[0]
 if n in cabingroups:return cabingroups[n]
 if n.startswith(('bodycolor','doorcolor','trunkcolor','hoodcolor')):return 'paint'
 if n.startswith(('window','windscreen')):return 'glass'
 if n.startswith(('meshestires','miscseatbelts')):return 'redtrim' if orig and '002' in orig.name and n.startswith('misc') else 'tire'
 if n.startswith(('meshesaurum',)) or n in {'meshesblack0041','meshesblack0101'}:return 'bronze'
 if n in {'bodyshell1','grill0021','bonnet0031','bonnet0041','bonnet0051','bonnet1','boot0031'}:return 'carbon'
 if n.startswith(('brakelight',)) or n in {'boot0051','boot0071'}:return 'red'
 if n.startswith(('indicator','mesheswhite')):return 'lamp'
 if n.startswith(('meshesrotor','mesgeschrome','meshescrimson','hubl','hubr','meshesblue')):return 'redtrim' if 'crimson' in n else 'metal'
 if n.startswith(('licenseplate',)):return 'plate' if n in {'licenseplate2','licenseplate4'} else 'grille'
 if n.startswith(('seats','interior','miscdash','steeringwheel')):return 'redtrim' if n=='seats0011' else 'leather'
 return 'grille'
removed=[]
for o in list(bpy.context.scene.objects):
 if o.name.lower().startswith(('minion','vehiclemobilephoneholder','60galfueltank','engineblock','starroof')):
  removed.append(o.name);bpy.data.objects.remove(o,do_unlink=True)
objs=list(bpy.context.scene.objects)
rot=Matrix.Rotation(math.pi/2,4,'Z')
points=[rot @ o.matrix_world @ Vector(p) for o in objs for p in o.bound_box]
lo=Vector(tuple(min(p[i] for p in points) for i in range(3)));hi=Vector(tuple(max(p[i] for p in points) for i in range(3)))
pivot=Vector(((lo.x+hi.x)/2,(lo.y+hi.y)/2,lo.z))
scale=5.001/(hi.y-lo.y)
assert 1.85 < (hi.x-lo.x)*scale < 2.23 and 1.35 < (hi.z-lo.z)*scale < 1.60
bpy.ops.object.select_all(action='DESELECT')
for o in objs:
 k=classify(o); o.data.materials.clear();o.data.materials.append(mats[k])
 if o.name.lower() in {'steeringwheel0011','steeringwheel0051'}:
  o.data.materials.append(mats['mred'])
  for face in o.data.polygons:
   v=o.matrix_world @ face.center
   if abs(v.y-51.12)<.074 and v.z>3.69:
    face.material_index=1
 if k=='carbon' or k in cabin_period:
  uv=o.data.uv_layers.active
  period=cabin_period.get(k,.025)
  for p in o.data.polygons:
   a=max(range(3),key=lambda i:abs(p.normal[i])); uv_axes=[i for i in range(3) if i!=a]
   for l in p.loop_indices:
    v=o.matrix_world @ o.data.vertices[o.data.loops[l].vertex_index].co
    uv.data[l].uv=[v[i]*scale/period for i in uv_axes]
 o.matrix_world=Matrix.Scale(scale,4) @ Matrix.Translation(-pivot) @ rot @ o.matrix_world
 o.select_set(True)

groups={
 'FL': 'Meshestires0031 Meshesaurum0041 Meshesblack0021 Meshesblack0121 Meshesblue0051 Mesheschrome0011 Meshescrimson0021 Mesheswhite0051 Meshesrotor0021',
 'FR': 'Meshestires0011 Meshesaurum0011 Meshesblack0101 Meshesblack0131 Meshesblue0021 Mesheschrome0071 Meshescrimson1 Mesheswhite0031 Meshesrotor0031',
 'RL': 'Meshestires1 Meshesaurum1 Meshesblack0041 Meshesblack0241 Meshesblue1 Mesheschrome0041 Meshescrimson0061 Mesheswhite0021 Meshesrotor1',
 'RR': 'Meshestires0021 Meshesaurum0031 Meshesblack0061 Meshesblack0141 Meshesblue0041 Mesheschrome0091 Meshescrimson0071 Mesheswhite0011 Meshesrotor0011',
}
d={o.name:o for o in objs}
excluded_wheels=set()
parts=[]
sdir=OUT/'split';sdir.mkdir(exist_ok=True)

def active_join(sequence,name):
 bpy.ops.object.select_all(action='DESELECT')
 for z in sequence:z.select_set(True)
 bpy.context.view_layer.objects.active=sequence[0]
 bpy.ops.object.join()
 o=bpy.context.object;o.name=name
 bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 o.data.calc_loop_triangles()
 return o

def export(root,filename):
 bpy.ops.object.select_all(action='DESELECT')
 root.select_set(True)
 p=sdir/filename
 bpy.ops.export_scene.gltf(filepath=str(p),export_format='GLB',use_selection=True,export_animations=False,export_cameras=False,export_lights=False)
 return {"file":filename,"size":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"triangles":len(root.data.loop_triangles)}

for key,value in groups.items():
 names=value.split()
 excluded_wheels.update(names)
 nodes=[d[n] for n in names]
 tire=nodes[0]
 tire_pts=[tire.matrix_world@v.co for v in tire.data.vertices]
 bounds=[(min(v[i] for v in tire_pts),max(v[i] for v in tire_pts)) for i in range(3)]
 center=Vector([.5*(mn+mx) for mn,mx in bounds])
 wheel=active_join(nodes,'BMW_Wheel_'+key)
 for v in wheel.data.vertices:v.co-=center
 wheel.data.update()
 parts.append({'corner':key,'blender_center_m':list(center),'ue_center_cm':[100*center.y,100*center.x,100*center.z],"radius_m":.5*(bounds[2][1]-bounds[2][0]),"names":names,**export(wheel,'BMW-Wheel-'+key+'.glb')})
 wheel.location=center
frame=active_join([o for n,o in d.items() if n not in excluded_wheels],'BMW_Chassis')
body=export(frame,'BMW-Chassis.glb')
assert sum(p['triangles'] for p in parts)+body['triangles']==257217
data={"axes":"Blender +Y front, +X right, +Z up. Wheel origin is actual axle center, roll axis local X. UE +X front/+Y right mapping shown for metres to cm expected by pawn; importer must preserve transforms or apply axis conversion per project.","body":body,"wheels":parts,"note":"Brake calipers/hubs remain on chassis; brake rotors roll with wheels. Original approved chassis datum is lowest front-tire plane; rear tire lowest offset 1.57 cm.","credit":"BMW M5 CS (F90) by fvrenbld, via Sketchfab (CC Attribution; archive supplied by project owner)"}
(sdir/'BMW-Wheel-Axles.json').write_text(json.dumps(data,indent=2)+'\n')
bpy.ops.wm.save_as_mainfile(filepath=str(sdir/'OROM-BMW-M5-CS-Rigged-Parts.blend'),compress=True)
print('SPLIT_VERIFIED',data)
