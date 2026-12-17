"""Sample door-to-door and door-to-static-wheel intersections in the exported GLB."""
from math import radians
from pathlib import Path

import bpy
from mathutils import Matrix
from mathutils.bvhtree import BVHTree


def triangles(name, angle=0):
    pivot = bpy.data.objects[name]
    world = pivot.matrix_world
    rotation = world @ Matrix.Rotation(radians(angle), 4, 'Z') @ world.inverted()
    vertices, polygons = [], []
    for child in pivot.children_recursive:
        if child.type != 'MESH':
            continue
        matrix = rotation @ child.matrix_world
        base = len(vertices)
        vertices.extend(matrix @ v.co for v in child.data.vertices)
        polygons.extend(tuple(base+i for i in face.vertices) for face in child.data.polygons)
    if not polygons:
        raise ValueError(f'{name} has no triangles')
    return BVHTree.FromPolygons(vertices, polygons)


def check():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path = Path(__file__).resolve().parent / 'out' / 'Astra.glb'
    bpy.ops.import_scene.gltf(filepath=str(path))
    bpy.context.view_layer.update()
    for side, sign in [('L', -1), ('R', 1)]:
        front = [triangles('DoorF'+side, sign*i*58/10) for i in range(11)]
        rear = [triangles('DoorR'+side, sign*i*53/10) for i in range(11)]
        for axle, doors in [('F', front), ('R', rear)]:
            wheel = triangles('Wheel'+axle+side)
            for i, door in enumerate(doors):
                if door.overlap(wheel):
                    raise ValueError(f'{axle}{side} wheel at step {i}')
        for i, a in enumerate(front):
            for j, b in enumerate(rear):
                if a.overlap(b):
                    raise ValueError(f'{side} doors at steps {i} and {j}')
    print('242 door pairs and 44 static wheel pairs clear')


if __name__ == "__main__":
    check()
