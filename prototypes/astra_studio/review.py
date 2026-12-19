"""Render the actual reimported GLBs in one locked studio."""
import bpy, os, math
from mathutils import Vector
from pathlib import Path
out=Path(__file__).resolve().parent/'out'
folder=Path(os.getenv('REVIEW',out/'review'))
folder.mkdir(exist_ok=True,parents=True)
views={
    'front':((0,8,.74),(0,0,.74),82),
    'rear':((0,-8,.74),(0,0,.74),82),
    'left':((-9,0,.765),(0,0,.765),67),
    'right':((9,0,.765),(0,0,.765),67),
    'face':((2.53,8.1,1.30),(0,.24,.73),77),
    'quarter':((4.25,5.45,1.74),(0,.29,.73),53),
    'tail':((4.84,-5.25,1.81),(0,-.24,.75),53),
    'driver':((-.36,-.05,1.155),(-.36,.51,.957),14.2),
    'instruments':((-.345,.023,1.001),(-.228,.494,.796),22),
}
def render(mode):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(out/('Astra_lod1.glb' if mode=='lite' else 'Astra.glb')))
    scene=bpy.context.scene
    scene.world=bpy.data.worlds.new('Studio')
    w=scene.world
    w.use_nodes=True
    tree=w.node_tree
    env=tree.nodes.new('ShaderNodeTexEnvironment')
    env.image=bpy.data.images.load(os.environ['STUDIO_HDR'])
    bg=tree.nodes['Background']
    tree.links.new(env.outputs[0],bg.inputs[0])
    bg.inputs[1].default_value=1.12
    # Keep the HDRI for illumination and reflections. Neutral backdrop for camera rays.
    mix=tree.nodes.new('ShaderNodeMixRGB')
    path=tree.nodes.new('ShaderNodeLightPath')
    tree.links.new(path.outputs['Is Camera Ray'],mix.inputs[0])
    tree.links.new(env.outputs[0],mix.inputs[1])
    mix.inputs[2].default_value=(.26,.29,.33,1)
    tree.links.new(mix.outputs[0],bg.inputs[0])
    if mode=='matte':
        tree=bpy.data.materials['Enamel'].node_tree
        bs=tree.nodes['Principled BSDF']
        for k in ('Normal','Roughness','Metallic','Coat Weight','Base Color'):
            for link in list(bs.inputs[k].links):tree.links.remove(link)
        bs.inputs['Roughness'].default_value=.86
        bs.inputs['Base Color'].default_value=(.52,.53,.54,1)
        bs.inputs['Metallic'].default_value=0
        bs.inputs['Coat Weight'].default_value=0
    bpy.ops.mesh.primitive_plane_add(size=1000,location=(0,0,-.001))
    floor=bpy.context.object
    m=bpy.data.materials.new('Studio floor')
    m.diffuse_color=(.35,.37,.4,1)
    floor.data.materials.append(m)
    for pos,power,size in [((4,3,5),480,5),((-4,-1,3),430,4),((1,-4,4),360,3)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        obj=bpy.context.object
        obj.rotation_euler=(-Vector(pos)).to_track_quat('-Z','Y').to_euler()
        obj.data.energy=power
        obj.data.size=size
    bpy.ops.object.camera_add()
    scene.camera=cam=bpy.context.object
    cam.data.clip_start=.012
    scene.render.engine='CYCLES'
    scene.render.threads_mode='FIXED'
    scene.render.threads=4
    scene.cycles.samples=int(os.getenv('SAMPLES','5'))
    scene.cycles.use_denoising=os.getenv('DENOISE','0')=='1'
    scene.render.resolution_x=int(os.getenv('WIDTH','840'))
    scene.render.resolution_y=scene.render.resolution_x*5//8
    scene.render.resolution_percentage=100
    scene.view_settings.look='AgX - Medium High Contrast'
    bpy.ops.object.light_add(type='AREA',location=(0,-.18,1.29))
    fill=bpy.context.object
    fill.data.size=.55
    fill.data.energy=4
    for name in os.getenv('VIEWS',' '.join(views)).split():
        fill.hide_render=name not in ('driver','instruments')
        pt,aim,lens=views[name]
        cam.data.type='ORTHO' if name in ('front','rear','left','right') else 'PERSP'
        cam.data.ortho_scale=4.78 if name in ('left','right') else 3.1
        cam.data.lens=lens
        cam.location=pt
        cam.rotation_euler=(Vector(aim)-Vector(pt)).to_track_quat('-Z','Y').to_euler()
        scene.view_settings.exposure=1.28 if name in ('driver','instruments') else -.52
        scene.render.filepath=str(folder/f'{mode}-{name}.png')
        bpy.ops.render.render(write_still=True)
for mode in os.getenv('MODES','master lite matte').split():
    render(mode)
