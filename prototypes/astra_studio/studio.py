from mathutils import Vector
import bpy
import os
def render(out):
    world=bpy.data.worlds.new('Studio')
    world.use_nodes=True
    scene=bpy.context.scene
    scene.world=world
    node=world.node_tree.nodes.new('ShaderNodeTexEnvironment')
    node.image=bpy.data.images.load(os.environ['STUDIO_HDR'])
    world.node_tree.links.new(node.outputs[0],world.node_tree.nodes['Background'].inputs[0])
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.004))
    floor=bpy.context.object
    m=bpy.data.materials.new('Stone')
    m.diffuse_color=(.183,.196,.211,1)
    floor.data.materials.append(m)
    bpy.ops.object.camera_add()
    scene.camera=bpy.context.object
    scene.camera.data.lens=54
    scene.render.engine='CYCLES'
    scene.cycles.samples=int(os.environ.get('SAMPLES','4'))
    scene.cycles.use_denoising=False
    scene.render.resolution_x=int(os.environ.get('WIDTH','960'))
    scene.render.resolution_y=scene.render.resolution_x*5//8
    scene.render.resolution_percentage=100
    scene.view_settings.look='AgX - Medium High Contrast'
    for label,point in [('front',(-4.7,5.95,2.02)),('rear',(4.77,-5.98,1.72)),('side',(-7.8,0,1.28))]:
        scene.camera.location=point
        scene.camera.rotation_euler=(Vector((0,0,.71))-Vector(point)).to_track_quat('-Z','Y').to_euler()
        scene.render.filepath=str(out/(label+'.png'))
        bpy.ops.render.render(write_still=True)
