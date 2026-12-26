"""Original compact VAZ-style steering assembly for the missing cabin wheel.
Run with Blender in background; no downloaded geometry or textures.
"""
import bpy, math
from mathutils import Vector, Matrix
from pathlib import Path
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
OUT=Path(__file__).resolve().parents[2]/'assets/traffic_fleet/vaz_2107_steering.glb'
def mat(name,color,rough,metal=0):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
 return m
rubber=mat('Original wheel • grained black grip',(0.030,0.032,0.035),.76)
pad=mat('Original wheel • molded horn pad',(0.048,0.052,0.058),.64)
trim=mat('Original wheel • satin inset',(0.09,0.095,0.10),.48,.15)
def torus(name,radius,tube,z,material,major=52,minor=10):
 bpy.ops.mesh.primitive_torus_add(major_segments=major,minor_segments=minor,location=(0,0,z),major_radius=radius,minor_radius=tube)
 o=bpy.context.object;o.name=name;o.data.materials.append(material)
 for p in o.data.polygons:p.use_smooth=True
 return o
def box(name,loc,size,material,bevel=.005,rotation=0):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc,rotation=(0,0,rotation))
 o=bpy.context.object;o.name=name;o.dimensions=size
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 b=o.modifiers.new('Rounded original molding','BEVEL');b.width=bevel;b.segments=3
 bpy.ops.object.modifier_apply(modifier=b.name)
 n=o.modifiers.new('Weighted shading','WEIGHTED_NORMAL');bpy.ops.object.modifier_apply(modifier=n.name)
 o.data.materials.append(material);return o
torus('Continuous 370 mm leather grip',.181,.019,0,rubber,64,12)
torus('Fine inner rim molding',.165,.003,0,trim,64,6)
for angle in [math.radians(32),math.radians(148),math.radians(212),math.radians(328)]:
 radial=Vector((math.cos(angle),math.sin(angle),0))
 midpoint=radial*.125
 box('Rounded molded spoke',(midpoint.x,midpoint.y,-.002),(.119,.038,.034),rubber,.008,angle)
box('Recessed central hub',(0,0,-.012),(.122,.09,.047),rubber,.013)
box('Sculpted horn pad',(0,0,.015),(.143,.095,.028),pad,.013)
box('Satin horn inset',(0,.002,.031),(.052,.022,.003),trim,.003)
# Export directly in Godot's local XY wheel plane, +Z toward driver.
for o in list(bpy.context.scene.objects):
 o.matrix_world=Matrix.Rotation(math.pi/2,4,'X') @ o.matrix_world
bpy.ops.export_scene.gltf(filepath=str(OUT),export_format='GLB',export_apply=True)
print('OROM_VAZ_ORIGINAL_STEERING',OUT)
