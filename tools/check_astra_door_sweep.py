import sys
from math import radians
from mathutils import Matrix
from mathutils.bvhtree import BVHTree
import bpy
def triangles(name,angle=0):
    obj=bpy.data.objects[name];w=obj.matrix_world
    # Blender Y-up export imported into Z-up, local hinge axis is Z.
    move=w@Matrix.Rotation(radians(angle),4,'Z')@w.inverted()
    V=[];F=[]
    for ch in obj.children_recursive:
        if ch.type!='MESH':continue
        m=move@ch.matrix_world;base=len(V)
        V.extend(m@v.co for v in ch.data.vertices)
        F.extend(tuple(base+i for i in p.vertices) for p in ch.data.polygons)
    return BVHTree.FromPolygons(V,F)
for path in sys.argv[sys.argv.index('--')+1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=path);bpy.context.view_layer.update()
    hits=[];total=0
    for side,sign in [('L',-1),('R',1)]:
        doors={a:[triangles('Door'+a+side,sign*i*lim/10) for i in range(11)] for a,lim in [('F',58),('R',53)]}
        for axle in ('F','R'):
            wheel=triangles('Wheel'+axle+side)
            for i,d in enumerate(doors[axle]):
                total+=1
                if d.overlap(wheel):hits.append(f'{axle}{side}:wheel:{i}')
        for i,a in enumerate(doors['F']):
            for j,b in enumerate(doors['R']):
                total+=1
                if a.overlap(b):hits.append(f'{side}:doors:{i},{j}')
    print('BODY_SWEEP',path,total,len(hits),hits,flush=True)
    assert not hits, (path,hits)
