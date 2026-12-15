"""Blender: preserve the artist's sparrow mesh, skin weights and 41-bone skeleton."""
from pathlib import Path
import math
import sys
import bpy
from mathutils import Matrix, Vector

source, texture, destination = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.fbx(filepath=source)
rigs = [obj for obj in bpy.context.scene.objects if obj.type == 'ARMATURE']
meshes = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
if len(rigs) != 1 or not meshes or len(rigs[0].data.bones) < 30:
    raise RuntimeError('Expected Microsoft skinned sparrow rig and authored mesh')

image = bpy.data.images.load(texture, check_existing=True)
image.name = 'Sparrow original feather albedo'
image.file_format = 'PNG'
image.filepath_raw = str(Path(destination).with_suffix('.png'))
image.save()
image.pack()
material = bpy.data.materials.new('Sparrow feathers')
material.use_nodes = True
principled = material.node_tree.nodes.get('Principled BSDF')
principled.inputs['Base Color'].default_value = (1, 1, 1, 1)
principled.inputs['Roughness'].default_value = 0.88
principled.inputs['Metallic'].default_value = 0.0
principled.inputs['Specular IOR Level'].default_value = 0.23
node = material.node_tree.nodes.new('ShaderNodeTexImage')
node.image = image
material.node_tree.links.new(node.outputs['Color'], principled.inputs['Base Color'])
for mesh in meshes:
    mesh.data.materials.clear()
    mesh.data.materials.append(material)
    for face in mesh.data.polygons:
        face.use_smooth = True

# Source points toward Blender -Y. Turn it toward +Y before the glTF Y-up
# conversion, so the runtime's heading convention is Godot -Z.
lowest = min((mesh.matrix_world @ Vector(corner)).z for mesh in meshes for corner in mesh.bound_box)
root = bpy.data.objects.new('Sparrow', None)
bpy.context.collection.objects.link(root)
for obj in list(bpy.context.scene.objects):
    if obj != root and obj.parent is None:
        transform = obj.matrix_world.copy()
        obj.parent = root
        obj.matrix_world = transform
root.matrix_world = Matrix.Translation(Vector((0.0, 0.0, -lowest))) @ Matrix.Rotation(math.pi, 4, 'Z')

Path(destination).parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=destination, export_format='GLB', export_yup=True,
    export_animations=False, export_skins=True, export_extras=False,
    export_image_format='AUTO', export_texcoords=True, export_normals=True,
)
Path(destination).with_suffix('.png').unlink(missing_ok=True)
print('OROM_SPARROW_MESH', sum(len(mesh.data.polygons) for mesh in meshes), 'polygons;', len(rigs[0].data.bones), 'bones')
