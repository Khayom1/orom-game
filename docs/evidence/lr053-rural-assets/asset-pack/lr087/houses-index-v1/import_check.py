"""Optional isolated Blender 4.3.2 headless import parity test. No game code."""
import json
from pathlib import Path
import sys
import bpy

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from optimize import ASSETS, load_sources, need, output_name, products


def inspect(path):
    # Only operate on factories in an explicitly empty background process.
    need(bpy.app.background,"headless replay only")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    result=bpy.ops.import_scene.gltf(filepath=str(path), merge_vertices=False)
    need(result=={"FINISHED"}, "Blender import")
    paths={}
    for o in bpy.data.objects:
        need(o.type=="MESH", "unexpected instance")
        mesh=o.data
        need(mesh.has_custom_normals and len(mesh.color_attributes)==1,
             "missing normal or tint")
        attr=mesh.color_attributes[0]
        need(attr.domain=="CORNER" and len(mesh.materials)==1, "attribute layout")
        need(all(p.loop_total==3 for p in mesh.polygons), "lost triangulation")
        normals=mesh.corner_normals
        paths[o.name]={
            "transform":tuple(tuple(x) for x in o.matrix_world),
            "mat":mesh.materials[0].name,
            "vertices":len(mesh.vertices),
            "polys":len(mesh.polygons),
            "positions":[tuple(mesh.vertices[loop.vertex_index].co) for loop in mesh.loops],
            "normals":[tuple(n.vector) for n in normals],
            "colors":[tuple(c.color) for c in attr.data]}
    return paths


def main():
    root=HERE.parent/"houses"
    files=load_sources(root)
    fresh=products(files)
    maximum = 0
    verts_before=verts_after=corners=meshes=0
    for name in ASSETS:
        target=HERE/output_name(name)
        need(target.read_bytes()==fresh[target.name], "unreviewed output")
        a,b=inspect(root/name),inspect(target)
        need(set(a)==set(b),"lost door or gate")
        for key, old in a.items():
            new=b[key]
            need(all(old[k]==new[k] for k in ("transform","mat","polys","colors","positions")),
                 "imported shape, scene or color mismatch")
            need(len(old["normals"])==len(new["normals"])==len(old["positions"]),
                 "missing corner normals")
            err=max(abs(c-d) for p,q in zip(old["normals"],new["normals"])
                    for c,d in zip(p,q))
            maximum=max(err,maximum)
            need(err<1e-4, "import-normal drift")
            meshes+=1
            corners+=len(old["positions"])
            verts_before+=old["vertices"]
            verts_after+=new["vertices"]
    print("IMPORT_PARITY",json.dumps({"blender":bpy.app.version_string,
          "files":2*len(ASSETS),"meshes_per_set":meshes,"corner_comparisons":corners,
          "max_normal_component_error":maximum,
          "input_vertices":verts_before,"output_vertices":verts_after},sort_keys=True))


if __name__=="__main__":
    main()
