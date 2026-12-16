#!/usr/bin/env python3
"""Optional independent Blender import readback. Never saves scene or opens UI."""
import argparse
import hashlib
import json
from pathlib import Path
import sys
import bpy

HERE=Path(__file__).resolve().parent

def need(value,message):
    if not value:
        raise ValueError(message)

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("inputs",type=Path)
args=p.parse_args(sys.argv[sys.argv.index("--")+1:])
refs=json.loads((HERE/"reference.json").read_bytes())["source_pairs"]
done={}
for key,item in refs.items():
    path=args.inputs/Path(item["path"]).name
    raw=path.read_bytes()
    need(hashlib.sha256(raw).hexdigest()==item["sha256"],"wrong pinned source file")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path.resolve()),merge_vertices=False)
    objects=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    need(objects and len(objects)==len(bpy.context.scene.objects),"unexpected imported objects")
    vertices=[]
    faces=0
    names=set()
    for o in objects:
        o.data.calc_loop_triangles()
        faces+=len(o.data.loop_triangles)
        for v in o.data.vertices:
            x,y,z=o.matrix_world@v.co
            vertices.append((x,z,-y))
        names.update(m.name for m in o.data.materials if m is not None)
    lo,hi=list(map(min,zip(*vertices))),list(map(max,zip(*vertices)))
    budget=item["budget"]
    err=max(abs(x-y) for obs,expect in zip((lo,hi),budget["actual_bounds_m"])
            for x,y in zip(obs,expect))
    need(faces==budget["triangles"] and err<2e-5,"imported geometry count or world bounds drift")
    images=[list(im.size) for im in bpy.data.images if im.size[0] and im.size[1]]
    need(images==([[512,128]] if key.startswith("clinic.") else []),
         "actual embedded enamel import absent, replaced, or leaked across resets")
    done[key]={"mesh_objects":len(objects),"loop_triangles":faces,
               "source_coordinate_bounds_m":[[round(t,6) for t in lo],[round(t,6) for t in hi]],
               "max_reference_bounds_distance_m":round(err,8),
               "materials":len(names),"imported_images_wh":images}
print("CIVIC_IMPORT_RECEIPT "+json.dumps({"blender":bpy.app.version_string,"observed":done,
      "scope":"desktop importer geometry and embedded image only; no native solver, frame time or FPS run"},
      sort_keys=True,separators=(",",":")))
