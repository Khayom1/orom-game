"""Optional Blender import and shared-image identity check; never open or save user scenes."""
import argparse
from array import array
import json
from pathlib import Path
import struct
import sys
import bpy

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from share_atlas import KIND,checked_existing,create,load_source,name,need,sha


def frac(r):
    return [list(v) if isinstance(v,(tuple,list)) else v for v in r]


def image_metadata(im):
    w,h=im.size
    n=len(im.pixels)
    need((w,h)==(512,128) and n==512*128*4 and not im.is_float,"wrong decoded image role")
    data=array("f",[0])*n
    im.pixels.foreach_get(data)
    return [w,h,im.colorspace_settings.name,im.alpha_mode,sha(data.tobytes())]


def piece(o):
    g=o.data
    g.calc_loop_triangles()
    n=len(g.vertices)
    cv=[(a.name,a.data_type,a.domain,[[*q.color] for q in a.data]) for a in g.color_attributes]
    uv=[(a.name,[[*q.uv] for q in a.data]) for a in g.uv_layers]
    pos=[tuple(v.co) for v in g.vertices]
    norm=[tuple(v.vector) for v in g.corner_normals]
    topology=[(tuple(t.vertices),tuple(t.loops),t.material_index) for t in g.loop_triangles]
    mat=[]
    refs=[]
    for q in g.materials:
        nd=q.node_tree.nodes
        imgs=[(x.interpolation,x.extension,x.projection) for x in nd if x.type=="TEX_IMAGE"]
        refs.extend(x.image for x in nd if x.type=="TEX_IMAGE")
        t,=[x for x in nd if x.type=="BSDF_PRINCIPLED"]
        knobs={s:(list(t.inputs[s].default_value) if s=="Base Color" else t.inputs[s].default_value)
               for s in ("Base Color","Metallic","Roughness","Alpha")}
        mat.append({"name":q.name.split(".00")[0],"image_nodes":imgs,"pbr_constants":knobs})
    need(len(refs)==1,"texture reference count")
    blob=lambda rows:sha(json.dumps(rows,sort_keys=True,separators=(",",":")).encode())
    return ({"triangles":len(topology),"vertices":n,"pose":frac(tuple(tuple(r) for r in o.matrix_world)),
             "geometry_attributes_sha256":blob([pos,norm,topology,cv,uv]),"materials":mat,
             "image_metadata":image_metadata(refs[0])},refs[0])


def importing(root,extension,order,pack):
    need(bpy.app.background,"background only")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    observed={}
    images={}
    for t in order:
        result=bpy.ops.import_scene.gltf(filepath=str(root/name(t,extension)),
                 import_pack_images=pack,merge_vertices=False)
        need(result=={"FINISHED"},"failed Blender import")
        o=bpy.context.scene.objects.get("Suman_"+t)
        need(o is not None and o.type=="MESH","lost tier")
        observed[t],images[t]=piece(o)
        need(sum(v.type=="MESH" for v in bpy.context.scene.objects)==len(observed),"extra mesh loaded")
    need(len(bpy.data.images)==len({im.as_pointer() for im in images.values()}),"unexpected image")
    return {"tier_observations":observed,"image_objects":len(bpy.data.images),
            "shared_identity":images["near"].as_pointer()==images["far"].as_pointer()}


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--source",type=Path,required=True)
    cli.add_argument("--candidate",type=Path,required=True)
    cli.add_argument("--duplicate-path-control",type=Path)
    args=cli.parse_args(sys.argv[sys.argv.index("--")+1:])
    old=load_source(args.source)
    checked_existing(args.candidate,create(old))
    evidence={}
    for order in (KIND,KIND[::-1]):
        for pack in (False,True):
            source=importing(args.source,"glb",order,pack)
            candidate=importing(args.candidate,"gltf",order,pack)
            need(source["image_objects"]==2 and not source["shared_identity"] and
                 candidate["image_objects"]==1 and candidate["shared_identity"],"expected one shared image")
            need(source["tier_observations"]==candidate["tier_observations"],"geometry/image/import drift")
            label="-".join(order)+":pack_images="+str(pack).lower()
            evidence[label]={"source_distinct_images":source["image_objects"],
                             "candidate_distinct_images":candidate["image_objects"],
                             "parity":candidate["tier_observations"]}
    control=None
    if args.duplicate_path_control:
        actual=importing(args.duplicate_path_control,"gltf",KIND,True)
        need(actual["image_objects"]==2 and not actual["shared_identity"]
             and actual["tier_observations"]==candidate["tier_observations"],
             "duplicate path control must lose sharing without changing pixels")
        control={"image_objects":actual["image_objects"],"geometry_and_pixels_unchanged":True}
    print("BLENDER_SHARED_ATLAS",json.dumps({"version":bpy.app.version_string,"cases":evidence,
          "different_png_path_control":control,
          "scope":"Desktop Blender import comparison, not engine or Android memory."},separators=(",",":"),sort_keys=True))


if __name__=="__main__":
    main()
