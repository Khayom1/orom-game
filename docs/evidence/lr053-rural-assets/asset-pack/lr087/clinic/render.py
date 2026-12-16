"""Blender 4.3.2: render original GLBs with neutral QA lighting, no external files."""
from pathlib import Path
import bpy, sys, math, mathutils
source,out = [Path(s).resolve() for s in sys.argv[sys.argv.index('--')+1:]]
out.mkdir(exist_ok=True, parents=True)
def point(obj, p):
    obj.rotation_euler = (mathutils.Vector(p)-obj.location).to_track_quat('-Z','Y').to_euler()
for tier in ('near','far'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=16
    scene.cycles.seed=87
    scene.cycles.max_bounces=3
    scene.cycles.use_denoising=False
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='JPEG'
    scene.render.image_settings.quality=91
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    bpy.ops.import_scene.gltf(filepath=str(source/f'suman_{tier}.glb'))
    bpy.ops.mesh.primitive_plane_add(size=250,location=(0,0,-.003))
    mat=bpy.data.materials.new('QA ground')
    mat.diffuse_color=(.54,.43,.29,1)
    bpy.context.object.data.materials.append(mat)
    world=scene.world=bpy.data.worlds.new('Daylight')
    world.use_nodes=True
    bg=world.node_tree.nodes['Background']
    bg.inputs[0].default_value=(.68,.86,1,1)
    bg.inputs[1].default_value=1.12
    bpy.ops.object.light_add(type='SUN',location=(6,-11,14))
    sun=bpy.context.object
    sun.data.energy=3.5
    sun.data.angle=.09
    sun.data.color=(1,.89,.75)
    point(sun,(0,0,0))
    bpy.ops.object.camera_add(location=(8.7,-20,9))
    cam=scene.camera=bpy.context.object
    cam.data.type='ORTHO'
    cam.data.ortho_scale=16.65
    point(cam,(0,-1.65,1.51))
    def render(name,w,h):
        scene.render.resolution_x=w;scene.render.resolution_y=h
        scene.render.filepath=str(out/(name+'.jpg'))
        bpy.ops.render.render(write_still=True)
    bpy.ops.object.light_add(type='AREA',location=(0,-.33,3.06))
    bpy.context.object.data.energy=130
    bpy.context.object.data.shape='DISK'
    bpy.context.object.data.size=3.2
    render(tier,1060,740)
    if tier=='near':
        cam.location=(-.34,-9.3,1.59)
        cam.data.type='PERSP';cam.data.lens=23
        point(cam,(0,-4,1.89));render('entry',912,568)
        cam.location=(.8,-2.75,1.8)
        cam.data.lens=15
        point(cam,(-.78,1.24,1.54))
        scene.cycles.samples=64
        render('reception',912,568)
