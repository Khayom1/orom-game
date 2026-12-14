"""Retain scanned texture detail while reducing triangles."""
import sys
import bpy
source, output = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.gltf(filepath=source)
meshes = [ob for ob in bpy.context.scene.objects if ob.type == 'MESH']
if not meshes:
    raise RuntimeError('No scanned mesh found')
for obj in meshes:
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    obj.data.calc_loop_triangles()
    triangles = len(obj.data.loop_triangles)
    if triangles > 4200:
        mod = obj.modifiers.new('Mobile decimation', 'DECIMATE')
        mod.ratio = 4200 / triangles
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)
bpy.ops.export_scene.gltf(filepath=output, export_format='GLB', export_apply=True)
print('Mobile scan exported')
