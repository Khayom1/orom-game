"""Blender CPU rendering of the exact isolated Godot posed vertex dump."""
import bpy
import json
import math
from mathutils import Vector
from pathlib import Path
import sys

input_path,output=map(Path,sys.argv[sys.argv.index("--")+1:sys.argv.index("--")+3])
data=json.loads(input_path.read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene

def pos(v):
    return (v[0],-v[2],v[1])

def linear(c):
    return c/12.92 if c<.04045 else ((c+.055)/1.055)**2.4

def matte(name, base, rough=.89):
    m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=base
    bs=m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value=base;bs.inputs["Roughness"].default_value=rough
    return m

fur=matte("Exact original OROM face colors",(.3,.23,.19,1))
nodes=fur.node_tree
attrs=nodes.nodes.new("ShaderNodeVertexColor"); attrs.layer_name="FurColor"
nodes.links.new(attrs.outputs["Color"],nodes.nodes.get("Principled BSDF").inputs["Base Color"])

def animal(row,id,at,angle):
    ix=row["indices"]
    faces=[(ix[i],ix[i+2],ix[i+1]) for i in range(0,len(ix),3)]
    mesh=bpy.data.meshes.new(id)
    mesh.from_pydata([pos(v) for v in row["verts"]],[],faces);mesh.update()
    attr=mesh.color_attributes.new(name="FurColor",type="FLOAT_COLOR",domain="POINT")
    for i,r in enumerate(row["colors"]):
        attr.data[i].color=(*[linear(t) for t in r[:3]],1)
    for poly in mesh.polygons: poly.use_smooth=True
    mesh.normals_split_custom_set_from_vertices([pos(v) for v in row["normals"]])
    obj=bpy.data.objects.new(id,mesh);bpy.context.collection.objects.link(obj)
    obj.data.materials.append(fur)
    obj.location=at;obj.rotation_euler.z=math.radians(angle)
    return len(faces)

n=animal(data["dog_walk"],"Dog · original field-yard metric fixture",(-.49,-.03,0),-17)
n+=animal(data["cat_walk"],"Cat · original field-yard metric fixture",(.54,.18,0),19)
bpy.ops.mesh.primitive_plane_add(size=150,location=(0,0,-.002))
bpy.context.object.data.materials.append(matte("Render-only earthen backdrop",(.32,.24,.15,1)))
sc.world=bpy.data.worlds.new("Soft pale daylight");sc.world.use_nodes=True
bg=sc.world.node_tree.nodes.get("Background");bg.inputs[0].default_value=(.51,.64,.73,1)
bg.inputs[1].default_value=.46
def aim(ob,to):
    ob.rotation_euler=(Vector(to)-ob.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.light_add(type="AREA",location=(-2.4,2.25,3.4))
light=bpy.context.object;light.data.energy=290;light.data.shape="DISK";light.data.size=2.15
light.data.color=(1.,.90,.73);aim(light,(0,0,.24))
bpy.ops.object.light_add(type="AREA",location=(2.2,-1.8,2.25))
light=bpy.context.object;light.data.energy=82;light.data.size=2.9
light.data.color=(.73,.82,1.);aim(light,(0.,0.,.2))
bpy.ops.object.camera_add(location=(-1.9,2.7,1.46))
cam=bpy.context.object;aim(cam,(-.03,.12,.33))
cam.data.type="ORTHO";cam.data.ortho_scale=2.78;sc.camera=cam
sc.render.engine="CYCLES";sc.cycles.device="CPU";sc.cycles.samples=32;sc.cycles.use_denoising=False
sc.cycles.max_bounces=4;sc.cycles.diffuse_bounces=3
sc.render.resolution_x=1100;sc.render.resolution_y=670;sc.render.resolution_percentage=100
sc.render.image_settings.file_format="JPEG";sc.render.image_settings.quality=90
sc.render.threads_mode="FIXED";sc.render.threads=4
sc.view_settings.view_transform="AgX";sc.view_settings.exposure=.25
sc.render.filepath=str(output.resolve())
bpy.ops.render.render(write_still=True)
print("EXACT_CPU_MESH_FACES",n)
