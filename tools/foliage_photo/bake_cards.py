"""Render true original Poly Haven geometry + leaf photo material to cutout cards; no generative imagery."""
import bpy, math, sys
from pathlib import Path
from mathutils import Vector
D=Path(sys.argv[sys.argv.index('--')+1]).resolve() if '--' in sys.argv else Path(bpy.data.filepath).resolve().parent
sources=[bpy.data.objects[f'tree_small_02_leaves_{x}_LOD1'] for x in 'abcd']
scene=bpy.context.scene
for o in list(scene.objects):
 o.hide_render=True
# Use exact 1k leaf photography and alpha from official source.
dif=bpy.data.images.load(str(D/'textures/tree_small_02_leaves_diff_1k.png'),check_existing=True)
alpha=bpy.data.images.load(str(D/'textures/tree_small_02_leaves_alpha_1k.png'),check_existing=True);alpha.colorspace_settings.name='Non-Color'
mat=bpy.data.materials.new('CC0 photograph / emission with true alpha');mat.use_nodes=True
n=mat.node_tree.nodes;n.clear();l=mat.node_tree.links
out=n.new('ShaderNodeOutputMaterial');mix=n.new('ShaderNodeMixShader');tr=n.new('ShaderNodeBsdfTransparent');em=n.new('ShaderNodeEmission');tx=n.new('ShaderNodeTexImage');tx.image=dif;ta=n.new('ShaderNodeTexImage');ta.image=alpha
l.new(ta.outputs['Color'],mix.inputs[0]);l.new(tr.outputs[0],mix.inputs[1]);l.new(em.outputs[0],mix.inputs[2]);l.new(tx.outputs['Color'],em.inputs['Color']);l.new(mix.outputs[0],out.inputs[0])
cd=bpy.data.cameras.new('Leaf bake');cam=bpy.data.objects.new('Leaf bake',cd);scene.collection.objects.link(cam);scene.camera=cam;cd.type='ORTHO'
scene.render.engine='CYCLES';scene.cycles.samples=12;scene.cycles.use_denoising=False;scene.cycles.max_bounces=2;scene.cycles.transparent_max_bounces=8
scene.render.film_transparent=True;scene.render.resolution_x=512;scene.render.resolution_y=512;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA'
scene.view_settings.view_transform='Standard';scene.view_settings.look='None';scene.view_settings.exposure=0.;scene.view_settings.gamma=1.
for i,base in enumerate(sources):
 obj=base.copy();obj.data=base.data.copy();obj.animation_data_clear();obj.location=(0,0,0);obj.rotation_euler=(0,0,0);obj.scale=(1,1,1);scene.collection.objects.link(obj);obj.hide_render=False;obj.data.materials.clear();obj.data.materials.append(mat)
 lo=Vector(tuple(min(v.co[a] for v in obj.data.vertices) for a in range(3)));hi=Vector(tuple(max(v.co[a] for v in obj.data.vertices) for a in range(3)));center=(lo+hi)*.5
 cam.location=center+Vector((0,0,2));cam.rotation_euler=Vector((0,0,-1)).to_track_quat('-Z','Y').to_euler();cd.ortho_scale=max(hi.x-lo.x,hi.y-lo.y)*1.16
 scene.render.filepath=str(D/f'cluster_{i}.png');bpy.ops.render.render(write_still=True);bpy.data.objects.remove(obj,do_unlink=True)
