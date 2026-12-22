"""Prepare the project owner’s reviewed BMW archive without executable importer add-ons."""
import bpy, json, math, hashlib, argparse, sys, io, zipfile, tempfile, os
from mathutils import Matrix, Vector
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument("archive",type=Path)
p.add_argument("interchange",type=Path)
a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
P=a.interchange.resolve(strict=True)
if any((P/f"orr_bmw_m5_cs.{ext}").exists() for ext in ("glb","json")):
    raise SystemExit("Refusing to overwrite an existing BMW asset")
archive=a.archive.read_bytes()
if hashlib.sha256(archive).hexdigest()!="af0d053d53d67d018ec704658f6057cb7196627964d7f8c9b1ae773c2d089557":
    raise SystemExit("This archive is not the exact reviewed BMW source")
def read_member(z,name,limit):
    if [e.filename for e in z.infolist()].count(name)!=1:
        raise ValueError(f"Missing or duplicate archive member: {name}")
    if z.getinfo(name).file_size>limit:
        raise ValueError(f"Too large: {name}")
    return z.read(name)
with zipfile.ZipFile(io.BytesIO(archive)) as outer:
    nested=read_member(outer,"source/m5 f90.zip",60_000_000)
with zipfile.ZipFile(io.BytesIO(nested)) as inner:
    obj_data=read_member(inner,"m5 f90.obj",60_000_000)
    mtl_data=read_member(inner,"m5 f90.mtl",100_000)
temp=tempfile.TemporaryDirectory(prefix="orom-bmw-source-")
src=Path(temp.name)
# Remove external image references; the archive does not include those textures.
(src/"m5 f90.obj").write_bytes(obj_data)
(src/"m5 f90.mtl").write_bytes(b"".join(line for line in mtl_data.splitlines(keepends=True)
     if not line.lstrip().lower().startswith((b"map_",b"bump"))))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.wm.obj_import(filepath=str(src/'m5 f90.obj'),use_split_groups=True)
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
def classify(o):
 n=o.name.lower(); orig=o.data.materials[0]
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
 if k=='carbon':
  uv=o.data.uv_layers.active
  for p in o.data.polygons:
   a=max(range(3),key=lambda i:abs(p.normal[i])); uv_axes=[i for i in range(3) if i!=a]
   for l in p.loop_indices:
    v=o.matrix_world @ o.data.vertices[o.data.loops[l].vertex_index].co
    uv.data[l].uv=[v[i]*scale/.025 for i in uv_axes]
 o.matrix_world=Matrix.Scale(scale,4) @ Matrix.Translation(-pivot) @ rot @ o.matrix_world
 o.select_set(True)
bpy.context.view_layer.objects.active=objs[0];bpy.ops.object.join()
o=bpy.context.object;o.name='OROM_BMW_M5_CS';bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
o.data.calc_loop_triangles()
f=P/'orr_bmw_m5_cs.glb'
bpy.ops.export_scene.gltf(filepath=str(f),export_format='GLB',use_selection=True,export_animations=False,export_cameras=False,export_lights=False)
meta={'file':f.name,'sha256':hashlib.sha256(f.read_bytes()).hexdigest(),'model_id':'8f74fb3420e24213aaeea33dc99450a3','license':'CC Attribution (Sketchfab listing); source archive supplied by project owner','source':'https://sketchfab.com/3d-models/bmw-m5-cs-f90-8f74fb3420e24213aaeea33dc99450a3','credit':'BMW M5 CS (F90) by fvrenbld, via Sketchfab','source_triangles':305983,'triangles':len(o.data.loop_triangles),'blender_metres':list(o.dimensions),'materials':len(o.data.materials),'changes':'Rebuilt absent textures with original Blender materials; Frozen Deep Green metallic, bronze, carbon weave, glass; omitted aftermarket props and hidden engine; parked preview only.'}
f.with_suffix('.json').write_text(json.dumps(meta,indent=2)+'\n')
print('OROM BMW',meta)
temp.cleanup()
