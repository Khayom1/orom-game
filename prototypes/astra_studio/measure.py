"""Read saved authoring dimensions and test the actual GLB driver clearance."""
from pathlib import Path
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

out=Path(__file__).resolve().parent/'out'
bpy.ops.wm.open_mainfile(filepath=str(out/'Astra.blend'))
scene=bpy.context.scene
body=[obj.matrix_world @ v.co for obj in scene.objects if obj.type=='MESH'
      and obj.active_material and obj.active_material.name=='Enamel'
      and not obj.name.startswith('Mirror') for v in obj.data.vertices]
bounds=[(min(axis),max(axis)) for axis in zip(*body)]
print('Painted body bounds',bounds)
print('L W H mm',[(bounds[1][1]-bounds[1][0])*1000,(bounds[0][1]-bounds[0][0])*1000,bounds[2][1]*1000])
assert abs(bounds[0][1]-bounds[0][0]-1.709)<.0001
assert abs(bounds[1][1]-bounds[1][0]-4.110)<.0001
assert abs(bounds[2][1]-1.425)<.0001
fl,fr,rl,rr=[bpy.data.objects['Wheel'+x].location for x in ('FL','FR','RL','RR')]
print('Axle spacing, front and rear track mm',[(rl.y-fl.y)*1000,(fl.x-fr.x)*1000,(rl.x-rr.x)*1000])
assert abs(rl.y-fl.y-2.606)<.0001 and abs(fl.x-fr.x-1.484)<.0001 and abs(rl.x-rr.x-1.46)<.0001
for model in ('Astra','Astra_lod1'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(out/(model+'.glb')))
    bpy.context.view_layer.update()
    eye=Vector((-.36,-.05,1.155))
    verts,faces=[],[]
    for o in bpy.context.scene.objects:
        if o.type!='MESH':continue
        base=len(verts)
        verts.extend(o.matrix_world @ v.co for v in o.data.vertices)
        faces.extend(tuple(base+j for j in f.vertices) for f in o.data.polygons)
    bvh=BVHTree.FromPolygons(verts,faces)
    distance=bvh.find_nearest(eye)[-1]
    print(model,'eye to nearest surface, mm',distance*1000)
    target=bpy.data.objects['NeedleSpeed'].matrix_world.translation
    hit=bvh.ray_cast(eye,(target-eye).normalized(),(target-eye).length-.01)
    print(model,'obstruction before dial hub',hit[0])
    assert distance>.095 and hit[0] is None
