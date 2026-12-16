"""Render the exact staged Godot meshes/initial transforms in Blender Cycles CPU.

Usage: blender -b --factory-startup -t 4 -P render_blender.py -- STAGING_DIR OUTPUT_JPG [yard]
This is corroborative visual evidence, not a Godot framebuffer, hardware or FPS claim.
"""
from __future__ import annotations
import json,math,sys
from pathlib import Path
import bpy
from mathutils import Vector

args=sys.argv[sys.argv.index("--")+1:]
staging,output=Path(args[0]).resolve(),Path(args[1]).resolve()
yard=len(args)>2 and args[2]=="yard"
loaded=json.loads((staging/"fixture.json").read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene

def position(v):
    return (v[0], -v[2], v[1])

def linear(c):
    return c/12.92 if c<.04045 else ((c+.055)/1.055)**2.4

def material(name,rgba,rough=.93):
    m=bpy.data.materials.new(name)
    m.diffuse_color=rgba;m.use_nodes=True
    b=m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value=rgba
    b.inputs["Roughness"].default_value=rough
    return m

ground=material("Unity of two original grade tiles",(0.25,0.22,.12,1))
nt=ground.node_tree
attr=nt.nodes.new("ShaderNodeVertexColor");attr.layer_name="TerrainColor"
nt.links.new(attr.outputs["Color"],nt.nodes.get("Principled BSDF").inputs["Base Color"])
exact_faces=0
for i,t in enumerate(loaded["tiles"]):
    # Godot documents clockwise front winding; cross products in Blender
    # use counterclockwise. The orientation-preserving axis map alone does not
    # change winding so reverse each exact triangle explicitly.
    ix=t["indices"]
    faces=[(ix[k],ix[k+2],ix[k+1]) for k in range(0,len(ix),3)]
    mesh=bpy.data.meshes.new(f"Exact Godot terrain tile {i+1}")
    mesh.from_pydata([position(v) for v in t["verts"]],[],faces)
    mesh.update()
    an=mesh.color_attributes.new(name="TerrainColor",type="FLOAT_COLOR",domain="POINT")
    for k,c in enumerate(t["colors"]): an.data[k].color=(*[linear(x) for x in c[:3]],c[3])
    for face in mesh.polygons: face.use_smooth=True
    obj=bpy.data.objects.new(f"Terrain {i+1}",mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(ground)
    exact_faces+=len(faces)

# Cache imported geometry in place but make each assembly transform from the
# exact native fixture dump. All J3-008/009/011 payloads in this slice have a
# single identity mesh root; verify instead of dropping unintended transforms.
cache={}
for row in loaded["placements"]:
    key=row["path"].removeprefix("res://")
    if key not in cache:
        before={x.name for x in bpy.data.objects}
        bpy.ops.import_scene.gltf(filepath=str(staging/key))
        added=[x for x in bpy.data.objects if x.name not in before]
        if len(added)!=1 or added[0].type!="MESH" or not added[0].matrix_world.is_identity:
            raise ValueError("nonidentity imported asset "+key)
        cache[key]=added[0].data
        bpy.data.objects.remove(added[0],do_unlink=True)
    obj=bpy.data.objects.new(row["id"],cache[key])
    bpy.context.collection.objects.link(obj)
    obj.location=position(row["p"])
    obj.rotation_euler.z=math.radians(row["yaw"])
    obj.scale=(row["scale"],)*3
    exact_faces+=len(obj.data.polygons)

# Backdrop and lighting are only presentation, outside the fixture's terrain
# and vehicle/actor interfaces. No substitute housing or rock meshes.
bpy.ops.mesh.primitive_plane_add(size=250,location=(0,0,-2.18))
bpy.context.object.name="Neutral render-only underlying background"
bpy.context.object.data.materials.append(material("Underlay",(.16,.135,.097,1)))
s.world=bpy.data.worlds.new("Pale clear half-day")
s.world.use_nodes=True
sky=s.world.node_tree.nodes.new("ShaderNodeTexSky")
sky.sky_type="NISHITA";sky.sun_elevation=math.radians(35);sky.sun_rotation=math.radians(218)
sky.sun_disc=False;sky.air_density=1.0;sky.dust_density=.3
bg=s.world.node_tree.nodes.get("Background")
s.world.node_tree.links.new(sky.outputs["Color"],bg.inputs["Color"]);bg.inputs["Strength"].default_value=.23
bpy.ops.object.light_add(type="SUN",location=(-12,-18,35))
sun=bpy.context.object;sun.rotation_euler=Vector((.47,.34,-.85)).to_track_quat("-Z","Y").to_euler()
sun.data.energy=1.65;sun.data.angle=.10;sun.data.color=(1.,.88,.68)
if yard:
    camera_at=(12.0,-19.2,8.4)
    aim=(-8.0,-1.2,1.35)
    framing=24.9
else:
    camera_at=(22.,-37.,21.)
    aim=(0.0,6.0,1.4)
    framing=88.5
bpy.ops.object.camera_add(location=camera_at)
camera=bpy.context.object
camera.rotation_euler=(Vector(aim)-camera.location).to_track_quat("-Z","Y").to_euler()
camera.data.type="ORTHO";camera.data.ortho_scale=framing
s.camera=camera
s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=36;s.cycles.use_denoising=False
s.cycles.max_bounces=4;s.cycles.diffuse_bounces=3;s.cycles.glossy_bounces=2
s.render.resolution_x=1100;s.render.resolution_y=690;s.render.resolution_percentage=100
s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=90
s.render.threads_mode="FIXED";s.render.threads=4
s.view_settings.view_transform="AgX";s.view_settings.exposure=.24
s.render.filepath=str(output)
bpy.ops.render.render(write_still=True)
print("EXACT_MESH_FACES_RENDERED",exact_faces,"PLACEMENTS",len(loaded["placements"]),"VIEW","yard" if yard else "survey")
