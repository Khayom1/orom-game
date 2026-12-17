"""Shared, object-locked orange peel and road film for the painted panels."""
import bpy
import numpy as np


def texture(tree, name, channels):
    height, width = channels[0].shape
    img = bpy.data.images.new(name, width=width, height=height, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.stack([*channels, np.ones_like(channels[0])],
                                    axis=-1).astype(np.float32).ravel())
    img.update()
    img.pack()
    node = tree.nodes.new('ShaderNodeTexImage')
    node.image = img
    return node.outputs[0]


def apply(enamel):
    # Wrap along the perimeter in rest pose. Preserve door alignment after opening.
    for obj in bpy.context.scene.objects:
        if obj.type != 'MESH' or enamel.name not in obj.data.materials:
            continue
        mesh = obj.data
        layer = mesh.uv_layers.new(name="BodyUV")
        for loop in mesh.loops:
            x,y,z = obj.matrix_world @ mesh.vertices[loop.vertex_index].co
            layer.data[loop.index].uv = (.5 + .29*y + .17*x, .025 + .592*z + .026*x)
    rng = np.random.default_rng(2007)
    y,x = np.mgrid[0:192, 0:256]
    dust = np.exp(-np.maximum(0,y/192 - .12)*9.3)
    dust *= 1 + .22*np.sin(.09*x+.015*y) + .12*np.cos(.158*x-.072*y)
    rough = .287 + dust*.21 + rng.normal(0,.008,x.shape)
    tree = enamel.node_tree
    bsdf = tree.nodes['Principled BSDF']
    packed = texture(tree,"Road film", [np.ones_like(rough), np.round(rough*100)/100, .54-.21*dust])
    sep = tree.nodes.new('ShaderNodeSeparateColor')
    tree.links.new(packed, sep.inputs[0])
    tree.links.new(sep.outputs[1], bsdf.inputs['Roughness'])
    tree.links.new(sep.outputs[2], bsdf.inputs['Metallic'])
    slope = np.round(rng.normal(0,.022,(2,*x.shape))*110)/110
    normal = tree.nodes.new('ShaderNodeNormalMap')
    normal.inputs['Strength'].default_value = .24
    tree.links.new(texture(tree,"Lacquer", [.5+slope[0],.5+slope[1],np.ones_like(rough)]),
                   normal.inputs['Color'])
    tree.links.new(normal.outputs[0], bsdf.inputs['Normal'])
