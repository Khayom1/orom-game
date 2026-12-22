"""Run inside Blender against the generated Panj scene; verify actual mesh, not UE/FPS."""
import json,math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import bpy

A=(842.43090438,-1617.79794197)
B=(738.57284064,-1498.98633236)
L=math.dist(A,B); U=((B[0]-A[0])/L,(B[1]-A[1])/L); N=(-U[1],U[0])
def tree_for(prefix):
    p,q=[],[]
    for o in bpy.context.scene.objects:
        if o.type!='MESH' or not o.name.startswith(prefix):continue
        base=len(p);p.extend(o.matrix_world@v.co for v in o.data.vertices)
        o.data.calc_loop_triangles()
        q.extend(tuple(base+i for i in t.vertices) for t in o.data.loop_triangles)
    if not q:raise RuntimeError(f'Empty mesh family: {prefix}')
    return BVHTree.FromPolygons(p,q,all_triangles=True)
def zhit(tree,x,y):
    q,_,_,_=tree.ray_cast(Vector((x,y,100)),Vector((0,0,-1)),200)
    return None if q is None else q.z
def main():
    terrain,road,paint=[tree_for(group) for group in ('Terrain_','Roads_','Markings_')]
    checked,paint_hits=0,0;liftmin=100.; liftmax=-100.
    for s in range(22,134):
        for offset in (-2.8,-1.4,0.,1.4,2.8):
            x,y=(A[i]+U[i]*s+N[i]*offset for i in range(2))
            ground,paving=zhit(terrain,x,y),zhit(road,x,y)
            if ground is None or paving is None:
                raise RuntimeError(f'No road or ground at Rudaki station {s} offset {offset}')
            delta=paving-ground
            liftmin=min(liftmin,delta);liftmax=max(liftmax,delta)
            if abs(delta-.055)>.001:
                raise RuntimeError(f'Paving clearance {delta:.6f} at station {s} offset {offset}')
            checked+=1
            if offset==0.:
                marking=zhit(paint,x,y)
                if marking is not None:
                    if abs(marking-paving-.002)>.001:
                        raise RuntimeError(f'Paint intersects pavement at station {s}')
                    paint_hits+=1
    if paint_hits<12:raise RuntimeError('Street markings missing')
    print('RUDAKI_ROAD_QA',json.dumps(dict(sample_count=checked,center_paint_hits=paint_hits,
        minimum_clearance_m=liftmin,maximum_clearance_m=liftmax,station_from_m=22,station_to_m=133)))
if __name__=='__main__': main()
