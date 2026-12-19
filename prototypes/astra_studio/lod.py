"""Distance meshes for the Astra study. Run after build.py with
blender -b --factory-startup --python-exit-code 1 -P lod.py
"""
from pathlib import Path

import bmesh
import bpy

OUT = Path(__file__).resolve().parent / "out"
SOURCE = OUT / "Astra.glb"


def read(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path), merge_vertices=True)
    bpy.context.view_layer.update()
    return list(bpy.context.scene.objects)


def measurements(objects):
    meshes = [o for o in objects if o.type == "MESH"]
    coords = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    bounds = [fn(x) for x in zip(*coords) for fn in (min, max)]
    triangles = sum(len(o.data.loop_triangles) for o in meshes)
    draws = sum(len(o.data.materials) for o in meshes)
    print(f"{triangles:,} triangles, {len(meshes)} meshes, {draws} material slots, "
          f"Blender XYZ bounds {[round(x, 4) for x in bounds]}")
    return triangles, bounds


def palette(name, far):
    # Remove individually modelled tyre blocks and small interior hardware
    # before simplifying so short edges on them don't consume the budget.
    if not far and (name.startswith(("Trim_", "Cockpit ")) or
                    name in ("AstraWheelAlloy", "AstraWheelWall", "Headlining", "Shadow", "Graphite", "Reflex")):
        return name
    if name in ("AstraWheelTread", "AstraWheelWear", "PlateInk"):
        return None
    if name.startswith(("Trim_", "Cockpit ")) or name == "Headlining":
        return None
    if name in ("Graphite", "Shadow") or name.startswith("AstraWheel"):
        return "Brightwork" if name == "AstraWheelAlloy" else "EPDM"
    if far and name == "Lens":
        return None
    if name == "Reflex":
        return "Stop"
    if name == "Plate":
        return "Reverse"
    return name


def simplify(obj, far):
    # Never collapse glyphs, needles or the axis assemblies at driving distance.
    if not far and obj.name in ("InstrumentCluster", "SpeedPointer", "RPMPointer",
                                "TempPointer", "FuelPointer", "FiveSpeed", "ColumnStalks"):
        return
    data = obj.data.copy()
    obj.data = data
    bm = bmesh.new()
    bm.from_mesh(data)
    mapping = [palette(mat.name, far) for mat in data.materials]
    keep = list(dict.fromkeys(k for k in mapping if k))
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not mapping[f.material_index]],
                     context="FACES")
    for face in bm.faces:
        face.material_index = keep.index(mapping[face.material_index])
    if obj.name.startswith("Rubber195"):
        for vert in bm.verts:
            # Offset the bare carcass to recover the outer tread radius.
            v = vert.co
            if v.y**2 + v.z**2 > .275**2:
                v.y *= 300/294
                v.z *= 300/294
    data.materials.clear()
    for name in keep:
        data.materials.append(bpy.data.materials[name])
    bm.to_mesh(data)
    bm.free()
    data.update()
    modifier = obj.modifiers.new("Distance reduction", "DECIMATE")
    modifier.ratio = .038 if far else {
        "WheelAndHorn": .85, "CabinTrim": .35, "HatchTrim": .18,
        "BonnetTrim": .22, "MonocoqueTrim": .105,
    }.get(obj.name, .145)
    if not far and obj.name.startswith("Cast15"):
        modifier.ratio = .32
    modifier.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def reduce(objects, far):
    # LOD1 retains the glazed cabin silhouette, exterior pivots and wheel instances.
    # LOD2 is for closed, parked cars only and uses opaque smoked glass.
    # A distant projection cannot resolve the clearcoat microtexture.
    mat = bpy.data.materials["Enamel"]
    shader = mat.node_tree.nodes.get("Principled BSDF")
    for key in ("Roughness", "Metallic", "Normal"):
        for link in list(shader.inputs[key].links):
            mat.node_tree.links.remove(link)
    shader.inputs["Roughness"].default_value = .32
    shader.inputs["Metallic"].default_value = .5
    if far:
        mat = bpy.data.materials["Window"]
        node = mat.node_tree.nodes.get("Principled BSDF")
        node.inputs["Base Color"].default_value = (.032, .048, .054, 1)
        node.inputs["Alpha"].default_value = 1
    cache = {}
    cabin = set(bpy.data.objects["Cabin"].children_recursive)
    for obj in objects:
        if obj.name.startswith(("Brake", "Disc", "Drum")) or (
            obj.name.startswith("Wiper") and far
        ) or (obj in cabin
              and far):
            bpy.data.objects.remove(obj, do_unlink=True)
            continue
        if obj.type != "MESH":
            continue
        source = obj.data
        if source in cache:
            obj.data = cache[source]
        else:
            simplify(obj, far)
            cache[source] = obj.data

    bpy.ops.object.select_all(action="DESELECT")
    if far:
        scene = bpy.context.scene
        for obj in scene.objects:
            if obj.type == "MESH":
                obj.select_set(True)
        base = bpy.data.objects["MonocoqueTrim"]
        bpy.context.view_layer.objects.active = base
        bpy.ops.object.join()
        matrix = base.matrix_world.copy()
        base.parent = None
        base.matrix_world = matrix
        base.name = "AstraDistance"
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        for obj in list(scene.objects):
            if obj.type == "EMPTY":
                bpy.data.objects.remove(obj, do_unlink=True)


def run():
    previous = None
    for level in (1, 2):
        objects = read(SOURCE)
        if level == 1:
            previous, reference = measurements(objects)
        reduce(objects, level == 2)
        target = OUT / f"Astra_lod{level}.glb"
        bpy.ops.export_scene.gltf(filepath=str(target), export_format="GLB",
                                  export_animations=False, export_yup=True)
        # Verify the actual reimported files, not just in-memory modifiers.
        result = read(target)
        count, bounds = measurements(result)
        for key in ("Window", "Enamel", "Stop", "Dipped"):
            if key not in bpy.data.materials:
                raise RuntimeError(f"{target.name}: missing {key}")
        drift = max(abs(a - b) for a, b in zip(bounds, reference))
        if drift > .025 or count >= previous * .5:
            raise RuntimeError(f"{target.name}: bounds drift {drift}, triangles {count}")
        if level == 1:
            for key in ("DoorFL", "DoorFR", "DoorRL", "DoorRR", "WheelFL",
                        "WheelFR", "WheelRL", "WheelRR", "Bonnet", "Hatch",
                        "Steering", "NeedleSpeed", "InstrumentCluster", "GearLever"):
                if key not in bpy.data.objects:
                    raise RuntimeError(f"{target.name}: missing {key}")
        previous = count


if __name__ == "__main__":
    run()
