"""Offline Blender audit only, not Godot gameplay. Use through review.py."""
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector


def aim(o, target):
    o.rotation_euler = (target - o.location).to_track_quat("-Z", "Y").to_euler()


def new_object(name, data):
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    return obj


def softbox(name, size, pos, color, strength):
    lamp = bpy.data.lights.new(name, "AREA")
    lamp.energy = strength
    lamp.shape, lamp.size = "DISK", size
    lamp.color = color
    obj = new_object(name, lamp)
    obj.location = center + Vector(pos)
    aim(obj, center)
    return lamp


def set_lighting(night):
    if night:
        world.inputs["Color"].default_value = (0.105, 0.14, 0.24, 1)
        world.inputs["Strength"].default_value = 0.25
        key.color, key.energy = (0.46, 0.67, 1), 46
        fill.color, fill.energy = (1.0, 0.57, 0.35), 18
        rim.color, rim.energy = (0.48, 0.62, 1.0), 60
    else:
        world.inputs["Color"].default_value = (0.76, 0.80, 0.87, 1)
        world.inputs["Strength"].default_value = 0.5
        key.color, key.energy = (1.0, 0.905, 0.83), 148
        fill.color, fill.energy = (0.84, 0.90, 1.0), 54
        rim.color, rim.energy = (1.0, 0.94, 0.86), 100


def set_pose(name, fraction):
    # Only use native imported strips, never invent walk or pan a static mesh.
    chosen = []
    for obj in imported:
        ad = obj.animation_data
        if ad is None:
            continue
        tracks = [t for t in ad.nla_tracks if t.name == name and t.strips]
        if tracks:
            ad.use_nla = False
            ad.action = tracks[0].strips[0].action
            chosen.append(ad.action)
        elif ad.action and (ad.action.name == name or ad.action.name.startswith(name + "_")):
            chosen.append(ad.action)
    if not chosen:
        return False
    a, b = chosen[0].frame_range
    t = a + fraction * (b - a)
    scene.frame_set(math.floor(t), subframe=t - math.floor(t))
    return True


def capture(label, yaw, portrait, night=False):
    set_lighting(night)
    angle = math.radians(yaw + config["yaw"])
    direction = Vector((math.sin(angle), -math.cos(angle), 0))
    focal = 64 if portrait else 48
    target = face if portrait else center
    span = (config["portrait_span"] if portrait else 1.18) * height
    camera.data.lens = focal
    camera.location = target + direction * (span * focal / 24)
    aim(camera, target)
    scene.render.filepath = str(out / ("cycles_" + label + ".png"))
    bpy.ops.render.render(write_still=True)
    captures.append({"file": Path(scene.render.filepath).name, "yaw": yaw + config["yaw"],
                     "lens_mm": focal, "portrait": portrait, "night": night,
                     "diagnostic_override": label.startswith("identity_"), "frame": scene.frame_current_final})


config = json.loads(Path(sys.argv[sys.argv.index("--") + 1]).read_text())
out = Path(config["out"])
quick = config["quick"]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = config.get("samples") or (6 if quick else 20)
scene.cycles.seed = 517
scene.cycles.max_bounces = 4
scene.cycles.diffuse_bounces = 2
scene.cycles.glossy_bounces = 2
scene.cycles.transparent_max_bounces = 10
scene.cycles.use_denoising = bool(getattr(bpy.app.build_options, "openimagedenoise", False))
scene.render.resolution_x, scene.render.resolution_y = ((512, 640) if quick else (768, 960))
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGB"
scene.render.film_transparent = False
scene.view_settings.view_transform = "AgX"
scene.render.threads_mode = "FIXED"
scene.render.threads = config.get("threads", 3)

if "FINISHED" not in bpy.ops.import_scene.gltf(filepath=config["input"]):
    raise RuntimeError("GLB import did not finish")
imported = list(scene.objects)
if any(0 in image.size[:] for image in bpy.data.images):
    raise ValueError("Blender did not decode one or more source textures")
# Cameras and lights must be comparable across candidates.
for item in imported:
    if item.type in ("CAMERA", "LIGHT"):
        item.hide_render = True
idle = set_pose("idle", 0.0)
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
bounds = []
for obj in imported:
    if obj.type == "MESH" and not obj.hide_render and obj.visible_get():
        mesh = obj.evaluated_get(dg)
        bounds.extend(mesh.matrix_world @ Vector(corner) for corner in mesh.bound_box)
if not bounds:
    raise ValueError("No visible mesh")
lo = Vector(min(x[i] for x in bounds) for i in range(3))
hi = Vector(max(x[i] for x in bounds) for i in range(3))
height = hi.z - lo.z
if height <= 0:
    raise ValueError("Character must be upright")
center = (lo + hi) * 0.5
face = Vector((center.x, center.y, lo.z + config["face_height"] * height))
scene.world = bpy.data.worlds.new("Neutral")
scene.world.use_nodes = True
world = scene.world.node_tree.nodes.get("Background")
key = softbox("Key", 1.55, (-1.25, -1.7, 1.65), (1, 1, 1), 100)
fill = softbox("Fill", 2.45, (1.70, -1.5, 0.68), (1, 1, 1), 50)
rim = softbox("Rim", 1.10, (0.8, 1.25, 1.55), (1, 1, 1), 90)
camera = new_object("Review", bpy.data.cameras.new("Review"))
camera.data.sensor_fit = "VERTICAL"
camera.data.sensor_height = 24
scene.camera = camera
captures = []
capture("front", 0, True)
capture("three_quarter", 35, True)
if not quick:
    capture("profile", -90, True)
    capture("full", 0, False)
    capture("night", 30, True, True)
    capture("back", 180, False)
    for index, fraction in enumerate((0.0, 0.25, 0.5, 0.75)):
        if set_pose("walk", fraction):
            capture("walk_%d" % index, 40, False)
if config.get("identity"):
    # A geometry-only diagnostic after ALL intact views, never beauty evidence.
    plain = bpy.data.materials.new("Review clay")
    plain.diffuse_color = (0.48, 0.42, 0.37, 1.0)
    plain.roughness = 0.78
    # Delete only the named hair polygons in a disposable copy. Simply using
    # transparent shaders fails on dense overlapping cards at finite ray depth.
    import bmesh

    found = set()
    for obj in imported:
        if obj.type != "MESH" or not obj.visible_get():
            continue
        obj.data = obj.data.copy()
        hide = set()
        for index, slot in enumerate(obj.material_slots):
            if slot.material is None:
                continue
            name = slot.material.name
            if name in {"Hairstyle", "Brows", "Lashes"}:
                found.add(name)
                hide.add(index)
            elif name == "Face Neck Hands":
                found.add(name)
                slot.material = plain
        if hide:
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            doomed = [face for face in bm.faces if face.material_index in hide]
            bmesh.ops.delete(bm, geom=doomed, context="FACES")
            bm.to_mesh(obj.data)
            bm.free()
            obj.data.update()
    if not {"Face Neck Hands", "Hairstyle"} <= found:
        raise ValueError("Identity inspection requires named face and hair materials")
    set_pose("idle", 0.0)
    capture("identity_front", 0, True)
    capture("identity_three_quarter", 35, True)
record = {"render": "Blender Cycles CPU, not game footage or Android evidence",
          "version": bpy.app.version_string, "samples": scene.cycles.samples,
          "denoise": scene.cycles.use_denoising, "idle_selected": idle,
          "bounds_m": [list(lo), list(hi)], "captures": captures}
(out / "cycles.json").write_text(json.dumps(record, indent=2) + "\n")
