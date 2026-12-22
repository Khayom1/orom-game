"""Replay a fixed street-level actual glazing shot in Blender Cycles."""
import math,sys
from pathlib import Path
import bpy
from mathutils import Vector
P=Vector((842.43090438,-1617.79794197,0))
Q=Vector((738.57284064,-1498.98633236,0))
V=Q-P
candidates=[]
for ob in bpy.context.scene.objects:
    if ob.type!='MESH' or not ob.name.startswith('Exteriors_'):continue
    for face in ob.data.polygons:
        name=ob.data.materials[face.material_index].name
        if 'shaded glazing' not in name:continue
        p=ob.matrix_world@face.center
        rel=p-P; t=V.dot(rel)/V.length_squared
        d=(P+t*V-p); d.z=0
        norm=(ob.matrix_world.to_3x3()@face.normal).normalized()
        if .20<=t<=.79 and 7.<d.length<=21. and norm.dot(d.normalized())>.65:
            candidates.append((abs(t-.42)+abs(d.length-12.)*.025,ob.name,face.index,p,norm,name))
if not candidates:raise RuntimeError('No tagged source glazing within frame bounds')
_,obj,idx,point,norm,material=min(candidates,key=lambda k:k[:3])
scene=bpy.context.scene
assert scene.world is not None and len([o for o in scene.objects if o.type=='LIGHT'])>=1
side=Vector((0.,0.,1.)).cross(norm).normalized()
pos=point+norm*4.25+side*1.90+Vector((0.,0.,.04))
cam=bpy.data.cameras.new('Panj street glass replay');cam.lens=45
view=bpy.data.objects.new(cam.name,cam);scene.collection.objects.link(view);view.location=pos
view.rotation_euler=(point-pos).to_track_quat('-Z','Y').to_euler()
scene.camera=view;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=16
scene.cycles.use_denoising=False;scene.cycles.max_bounces=4
scene.render.resolution_x=640;scene.render.resolution_y=400;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.view_settings.view_transform='AgX'
scene.render.filepath=str(Path(sys.argv[sys.argv.index('--')+1]).resolve())
print('ACTUAL_GLAZING_FRAME',obj,idx,material,list(point),flush=True)
bpy.ops.render.render(write_still=True)
