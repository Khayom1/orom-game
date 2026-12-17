"""Run with Blender 4.3 --background --factory-startup --python build.py."""
import sys
import math
import os
from pathlib import Path
import bpy
from mathutils import Vector, Matrix
root=Path(__file__).resolve().parent
out=root/'out'
out.mkdir(exist_ok=True)
sys.path.insert(0,str(root))
bpy.ops.wm.read_factory_settings(use_empty=True)
import body, cockpit, seating, wheels
for script in [body,seating,cockpit,wheels]:
    script.build()
scene=bpy.context.scene
bpy.context.view_layer.update()
import finish
finish.apply(body.paint)
bpy.context.view_layer.update()
# Preserve the editable source before applying fillets and consolidating rigid parts.
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Astra.blend'),compress=True)
bpy.ops.object.select_all(action='SELECT')
bpy.context.view_layer.objects.active=next(o for o in scene.objects if o.type=='MESH')
bpy.ops.object.convert(target='MESH')
bpy.ops.object.select_all(action='DESELECT')
for parent in [o for o in scene.objects if o.type=='EMPTY']:
    if parent.type!='EMPTY' or parent.name.startswith('Wheel'):
        continue
    pieces=[o for o in parent.children if o.type=='MESH']
    if len(pieces)>1:
        for ob in pieces:
            ob.select_set(True)
        bpy.context.view_layer.objects.active=pieces[0]
        bpy.ops.object.join()
        bpy.context.object.name=parent.name+'Trim'
        bpy.ops.object.select_all(action='DESELECT')
for o in scene.objects:
    if not o.parent:
        o.matrix_world=Matrix.Rotation(math.pi,4,'Z') @ o.matrix_world
bpy.context.view_layer.update()
bpy.ops.export_scene.gltf(filepath=str(out/'Astra.glb'),export_format='GLB',export_animations=False,export_yup=True)
if 'preview' in sys.argv:
    import studio
    studio.render(out)
