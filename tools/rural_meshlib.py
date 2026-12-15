"""Small original mesh authoring library for the rural pickup (Blender 4.3+).
The existing SUV generator and its shipped GLB are intentionally independent.
Geometry authored through this module is original OROM work, CC0-1.0.
"""
import math
from pathlib import Path
import bpy
from mathutils import Vector, Matrix


def point(v):
    return Vector((v[0], -v[2], v[1]))


class Author:
    def __init__(self, pivots):
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.object.delete(use_global=False)
        self.materials, self.groups, self.pivots = {}, {}, pivots

    def material(self, name, color, metal=0.0, rough=0.5, alpha=1.0):
        m = bpy.data.materials.new(name)
        m.diffuse_color = (*color, alpha)
        m.use_nodes = True
        shader = m.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = (*color, alpha)
        shader.inputs["Metallic"].default_value = metal
        shader.inputs["Roughness"].default_value = rough
        if alpha < 1:
            shader.inputs["Alpha"].default_value = alpha
            m.surface_render_method = "DITHERED"
            m.use_transparency_overlap = False
        self.materials[name] = m

    def mesh(self, name, vertices, faces, group, material, bevel=0.0, smooth=False):
        data = bpy.data.meshes.new(name)
        data.from_pydata([point(v) for v in vertices], [], faces)
        data.update()
        obj = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(obj)
        obj.data.materials.append(self.materials[material])
        self.groups.setdefault(group, []).append(obj)
        if smooth:
            for polygon in data.polygons:
                polygon.use_smooth = True
        if bevel:
            modifier = obj.modifiers.new("formed edge", "BEVEL")
            modifier.width, modifier.segments = bevel, 2
            modifier.limit_method, modifier.angle_limit = "ANGLE", 0.25
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=modifier.name)
            # Weighted corner normals must be exported on smooth polygons;
            # leaving these flat discarded them and striped broad panels.
            for polygon in obj.data.polygons:
                polygon.use_smooth = True
            normal = obj.modifiers.new("weighted normals", "WEIGHTED_NORMAL")
            normal.keep_sharp = True
            bpy.ops.object.modifier_apply(modifier=normal.name)
        return obj

    def box(self, name, at, size, group, material, bevel=.018, rotate=None):
        a, half = Vector(at), Vector(size)*.5
        vertices = [a+Vector((x*half.x,y*half.y,z*half.z)) for x,y,z in
                    [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
        if rotate:
            axis, angle = rotate
            rotation = Matrix.Rotation(angle,3,Vector(axis))
            vertices = [a+rotation@(v-a) for v in vertices]
        faces = [(0,3,2,1),(4,5,6,7),(0,4,7,3),(1,2,6,5),(0,1,5,4),(3,7,6,2)]
        return self.mesh(name,vertices,faces,group,material,bevel)

    def rod(self, name, a, b, radius, group, material, sides=10, tip=None):
        a,b=Vector(a),Vector(b)
        axis=(b-a).normalized()
        u=axis.cross(Vector((0,1,0)) if abs(axis.y)<.95 else Vector((1,0,0))).normalized()
        v=axis.cross(u)
        vertices=[]
        for c,r in [(a,radius),(b,radius if tip is None else tip)]:
            for i in range(sides):
                angle=i*math.tau/sides
                vertices.append(c+(u*math.cos(angle)+v*math.sin(angle))*r)
        faces=[tuple(range(sides-1,-1,-1)),tuple(range(sides,2*sides))]
        faces += [(i,(i+1)%sides,(i+1)%sides+sides,i+sides) for i in range(sides)]
        return self.mesh(name,vertices,faces,group,material,smooth=True)

    def tube(self, name, points, radius, group, material, sides=6, closed=False):
        points=list(map(Vector,points));vertices=[]
        for i,c in enumerate(points):
            axis=(points[(i+1)%len(points)]-points[(i-1)%len(points)]).normalized() if closed else (points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
            u=axis.cross(Vector((0,1,0)) if abs(axis.y)<.95 else Vector((1,0,0))).normalized();v=axis.cross(u)
            for j in range(sides):
                angle=j*math.tau/sides
                vertices.append(c+(u*math.cos(angle)+v*math.sin(angle))*radius)
        faces=[]
        for i in range(len(points) if closed else len(points)-1):
            k=(i+1)%len(points)
            for j in range(sides):faces.append((i*sides+j,i*sides+(j+1)%sides,k*sides+(j+1)%sides,k*sides+j))
        return self.mesh(name,vertices,faces,group,material,smooth=True)

    def panel(self, name, points, group, material, thickness=.035, bevel=.008):
        points=list(map(Vector,points));n=len(points)
        normal=(points[1]-points[0]).cross(points[2]-points[0]).normalized()
        vertices=points+[p-normal*thickness for p in points]
        # Front follows the supplied plane normal; thickness goes behind it.
        # Reversing all three families produced an inward closed shell whose
        # double-sided material hid the orientation error but shaded badly.
        faces=[tuple(range(n)),tuple(range(2*n-1,n-1,-1))]
        faces += [(i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n)]
        return self.mesh(name,vertices,faces,group,material,bevel)

    def export(self, output: Path):
        for group,objects in self.groups.items():
            bpy.ops.object.select_all(action="DESELECT")
            for obj in objects:obj.select_set(True)
            bpy.context.view_layer.objects.active=objects[0]
            bpy.ops.object.join()
            obj=bpy.context.object;obj.name=group
            bpy.context.scene.cursor.location=point(self.pivots[group])
            bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
            bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        triangles=surfaces=0
        for obj in bpy.context.scene.objects:
            if obj.type=="MESH":
                obj.data.calc_loop_triangles();triangles+=len(obj.data.loop_triangles)
                surfaces+=len({p.material_index for p in obj.data.polygons})
        output.parent.mkdir(parents=True,exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=str(output),export_format="GLB",export_animations=False,export_yup=True,export_normals=True,export_materials="EXPORT",export_texcoords=True)
        return {"triangles":triangles,"material_surfaces":surfaces,"mesh_groups":list(self.groups)}
