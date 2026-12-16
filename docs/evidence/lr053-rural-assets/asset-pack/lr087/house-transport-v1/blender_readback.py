"""Optional isolated Blender import replay of exact restored GLBs (4.3.2)."""
from hashlib import sha256
from pathlib import Path
import json
import struct
import sys
import zipfile
import bpy


def need(ok, why):
    if not ok:
        raise ValueError(why)


def snapshot(path):
    need(bpy.app.background, "isolated Blender background only")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    result = bpy.ops.import_scene.gltf(filepath=str(path),merge_vertices=False)
    need(result=={"FINISHED"},"could not import "+path.name)
    summary=[]
    for o in sorted(bpy.data.objects,key=lambda ob:ob.name):
        need(o.type=="MESH","unexpected scene object")
        m=o.data
        need(m.has_custom_normals and len(m.materials)==1,"lost material or normals")
        need(len(m.color_attributes)==1 and m.color_attributes[0].domain=="CORNER","missing corner colors")
        need(all(p.loop_total==3 for p in m.polygons),"lost triangle topology")
        arrays=[
            tuple(tuple(v.co) for v in m.vertices),
            tuple((loop.vertex_index,) for loop in m.loops),
            tuple(tuple(poly.vertices) for poly in m.polygons),
            tuple(tuple(normal.vector) for normal in m.corner_normals),
            tuple(tuple(r.color) for r in m.color_attributes[0].data),
            tuple(tuple(v) for v in o.matrix_world),
        ]
        data=sha256()
        for i,a in enumerate(arrays):
            for row in a:
                fmt="I" if i in (1,2) else "f"
                data.update(struct.pack("<"+fmt*len(row),*row))
        mn=m.materials[0].name
        summary.append({"name":o.name,"material":mn,"vertices":len(m.vertices),
                        "triangles":len(m.polygons),"corners":len(m.loops),"array_sha256":data.hexdigest()})
    need(summary,"no imported geometry")
    return summary


def main():
    root,threshold,archives,staging = map(Path,sys.argv[sys.argv.index("--")+1:])
    need(bpy.app.version >= (4,0,0),"unsupported Blender")
    reports={}
    total=0
    for variant,expected in (("stock-index-v1",6),("entry-index-v2",9)):
        with zipfile.ZipFile(archives/(variant+".zip")) as z:
            records=json.loads(z.read("transport.json"))["restore"]
        seen=set()
        report={}
        need(len(records)==expected,"wrong number of GLBs")
        for row in records:
            name=row["path"]
            kind,inner=name.split("/",1)
            need(kind in {"houses","houses-index-v1","houses-threshold-v1","houses-entry-index-v2"}
                 and name not in seen and not Path(inner).is_absolute() and ".." not in Path(inner).parts
                 and inner.endswith(".glb"),"unexpected output profile")
            seen.add(name)
            a=(threshold if kind=="houses-threshold-v1" else root/kind)/inner
            b=staging/variant/name
            p,q=a.read_bytes(),b.read_bytes()
            need(len(p)==row["bytes"] and p==q and sha256(p).hexdigest()==row["sha256"],
                 "restored GLB differs from exact published bytes")
            before,after=snapshot(a),snapshot(b)
            need(after==before,"Blender import changed: "+name)
            report[name]=after
            total+=2
        reports[variant]=report
    witness={"blender":bpy.app.version_string,"imports":total,"variant_sets":reports,
             "scope":"Independent desktop import only; not a game, Android or device verification."}
    print("READBACK_JSON",json.dumps(witness,sort_keys=True,separators=(",",":")))


if __name__=="__main__":
    main()
