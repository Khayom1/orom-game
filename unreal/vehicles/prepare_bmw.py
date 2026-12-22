"""Blender bridge for the licensed BMW M5 CS download; never downloads or substitutes a mesh."""
from pathlib import Path
import argparse, hashlib, json, math, sys
import bpy
from mathutils import Matrix, Vector

MODEL_ID = "8f74fb3420e24213aaeea33dc99450a3"
MODEL_URL = "https://sketchfab.com/3d-models/bmw-m5-cs-f90-" + MODEL_ID
REFERENCE = "https://www.press.bmwgroup.com/asia/article/detail/T0325152EN/the-new-bmw-m5-cs"
LENGTH, WIDTH, HEIGHT = 5.001, 1.903, 1.468 # m, width without mirrors
YAW = {"+Y":0.0, "-Y":math.pi, "+X":math.pi/2, "-X":-math.pi/2}

def positions(meshes):
    return [obj.matrix_world @ Vector(v) for obj in meshes for v in obj.bound_box]

def span(points):
    z=list(zip(*(tuple(p) for p in points)))
    return tuple(max(axis)-min(axis) for axis in z)

def asset(config, source, dest):
    if config["model_id"] != MODEL_ID or not config.get("confirmed_license"):
        raise ValueError("A verified download and explicit license acknowledgement are required")
    source=source.resolve(strict=True)
    if source.suffix.lower() not in {".gltf",".glb"}:
        raise ValueError("Select the actual extracted Sketchfab scene.gltf or scene.glb")
    if any(p.exists() for p in [dest,dest.with_suffix(".json")]):
        raise ValueError("Output already exists")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    if not meshes:
        raise ValueError("No car meshes in source")
    before=sum(len(o.data.polygons) for o in meshes)
    materials={m.name:m for o in meshes for m in o.data.materials if m is not None}
    paint=config["paint_materials"]
    carbon=config.get("carbon_materials",[])
    if (not isinstance(paint,list) or not paint or set(paint)&set(carbon) or
        not (set(paint)|set(carbon)).issubset(materials)):
        raise ValueError("Review the imported material inventory and identify paint/carbon slots exactly")
    for names,finish in [(paint,"paint"),(carbon,"carbon")]:
        for key in names:
            m=materials[key]
            m.use_nodes=True
            bs=next((x for x in m.node_tree.nodes if x.type=="BSDF_PRINCIPLED"),None)
            if bs is None:
                raise ValueError(f"Unrecognized shader: {key}")
            def set_value(name,value):
                socket=bs.inputs.get(name)
                if socket is None:
                    raise ValueError(f"Expected principled socket {name}")
                for link in list(socket.links):
                    m.node_tree.links.remove(link)
                socket.default_value=value
            if finish=="paint":
                set_value("Base Color",(.046,.102,.077,1.0))
                set_value("Roughness",.41)
                set_value("Metallic",.54)
                set_value("Coat Weight",.24)
                set_value("Coat Roughness",.34)
            else: # Preserve any supplied carbon weave/normal artwork.
                set_value("Roughness",.33)
                set_value("Coat Weight",.30)
                set_value("Coat Roughness",.26)
    rotation=Matrix.Rotation(YAW[config["front"]],4,"Z")
    for obj in meshes:
        world=obj.matrix_world.copy()
        obj.parent=None
        obj.matrix_world=rotation@world
    bpy.context.view_layer.update()
    measured=span(positions(meshes))
    # Rotate with known source front; preserve aspect ratios rather than stretching the body.
    if measured[1]<=0 or measured[1]<measured[0]:
        raise ValueError("Front-axis review is required: vehicle is not aligned lengthwise")
    scale=LENGTH/measured[1]
    bounds=positions(meshes)
    widths=span(bounds)
    if not (.86*WIDTH <= widths[0]*scale <= 1.18*WIDTH and .86*HEIGHT <= widths[2]*scale <= 1.14*HEIGHT):
        raise ValueError("A source object or offset may not belong to the actual car")
    low=[min(v[i] for v in bounds) for i in range(3)]
    high=[max(v[i] for v in bounds) for i in range(3)]
    pivot=Vector(((low[0]+high[0])/2,(low[1]+high[1])/2,low[2]))
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.matrix_world=Matrix.Scale(scale,4)@Matrix.Translation(-pivot)@obj.matrix_world
        obj.select_set(True)
    bpy.context.view_layer.objects.active=meshes[0]
    bpy.ops.object.join()
    car=bpy.context.object
    car.name="OROM_BMW_M5_CS"
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    assert len(car.data.polygons)==before
    car.data.calc_loop_triangles()
    bbox=span(positions([car]))
    if abs(bbox[1]-LENGTH)>.007:
        raise ValueError("Vehicle dimension check failed")
    bpy.ops.export_scene.gltf(filepath=str(dest),export_format="GLB",use_selection=True,
                             export_yup=True,export_animations=False,export_cameras=False,export_lights=False)
    info={"file":dest.name,"sha256":hashlib.sha256(dest.read_bytes()).hexdigest(),"model_id":MODEL_ID,
          "source":MODEL_URL,"credit":"BMW M5 CS (F90) by fvrenbld, via Sketchfab",
          "license":config["confirmed_license"],"reference":REFERENCE,
          "changes":"Paint to Frozen Deep Green metallic, measured size/axis, existing carbon texture preserved",
          "blender_metres":[round(x,5) for x in bbox],"triangles":len(car.data.loop_triangles),
          "mobile_review_required":True}
    dest.with_suffix(".json").write_text(json.dumps(info,indent=2)+"\n")
    print(f"OROM_BMW_EXPORTED triangles={info['triangles']} bounds={info['blender_metres']}")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    p.add_argument("config",type=Path,nargs="?")
    p.add_argument("destination",type=Path,nargs="?")
    p.add_argument("--inspect",action="store_true")
    a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
    if a.inspect:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(a.source.resolve(strict=True)))
        for obj in bpy.context.scene.objects:
            if obj.type=="MESH":
                print(obj.name,[(m.name if m else None) for m in obj.data.materials])
    elif a.config and a.destination:
        asset(json.loads(a.config.read_text()),a.source,a.destination.resolve())
    else:
        p.error("provide a reviewed config and destination, or use --inspect")
