#!/usr/bin/env python3
"""Read one staged detached workwear GLB; render demonstrative CPU evidence only."""
from hashlib import sha256
import json
from math import radians
from pathlib import Path
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parent
ASSET=ROOT/"asset/work_vest_on_exact_adult_review.glb"
OUT=ROOT/"evidence"
record=json.loads((ROOT/"asset/build-receipt.json").read_bytes())
expected=record["dressed_review_sha256"]
if sha256(ASSET.read_bytes()).hexdigest()!=expected or bpy.app.version[:3]!=(4,3,2):
    raise SystemExit("isolated exact dressed review/Blender 4.3.2 required")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(ASSET))
rigs=[o for o in bpy.context.scene.objects if o.type=="ARMATURE"]
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH" and any(m.type=="ARMATURE" for m in o.modifiers)]
for o in bpy.context.scene.objects:
    if o.type=="MESH" and o not in meshes:
        o.hide_render=True  # Blender's import-only armature marker, not authored garment geometry.
if len(rigs)!=1 or len(meshes)!=1 or len(rigs[0].data.bones)!=21 or not any(
    m.type=="ARMATURE" and m.object==rigs[0] for m in meshes[0].modifiers):
    raise SystemExit("exact review import has one skinned adult and original rig")
arm=rigs[0]
def aim(o,where):
    o.rotation_euler=(Vector(where)-o.location).to_track_quat("-Z","Y").to_euler()
def area(n,p,w,col,size):
    d=bpy.data.lights.new(n,"AREA");d.energy=w;d.shape="DISK";d.size=size;d.color=col
    o=bpy.data.objects.new(n,d);bpy.context.scene.collection.objects.link(o);o.location=p;aim(o,(0,0,1.14))
sc=bpy.context.scene
sc.world=bpy.data.worlds.new("Neutral daylight studio")
sc.world.use_nodes=True
n=sc.world.node_tree.nodes.get("Background")
n.inputs["Color"].default_value=(.28,.36,.42,1)
n.inputs["Strength"].default_value=.45
area("soft key",(-3.1,-4.4,4.7),550,(1.,.89,.74),4.2)
area("neutral fill",(3.8,-2.4,2.6),210,(.82,.91,1.),4.)
area("rim",(2.02,2.8,3.25),480,(1.,.91,.78),3.2)
cd=bpy.data.cameras.new("Wardrobe review orthographic");cd.type="ORTHO";cd.ortho_scale=1.25
co=bpy.data.objects.new("Wardrobe review camera",cd);sc.collection.objects.link(co);sc.camera=co
sc.render.engine="CYCLES";sc.cycles.device="CPU";sc.cycles.samples=56;sc.cycles.use_denoising=False
sc.cycles.seed=130;sc.render.threads_mode="FIXED";sc.render.threads=6
sc.render.image_settings.file_format="PNG";sc.render.image_settings.color_mode="RGB";sc.render.image_settings.color_depth="8"
sc.render.resolution_x=540;sc.render.resolution_y=640;sc.render.resolution_percentage=100
sc.view_settings.view_transform="AgX";sc.view_settings.look="AgX - Medium High Contrast"
out={}
def frame(label,look,at,size=1.30):
    co.location=look;aim(co,at);cd.ortho_scale=size
    p=OUT/(label+".png");sc.render.filepath=str(p)
    bpy.ops.render.render(write_still=True)
    b=p.read_bytes()
    if b[:8]!=bytes.fromhex("89504e470d0a1a0a"):raise SystemExit("actual rendered PNG missing")
    out[label]={"file":p.name,"sha256":sha256(b).hexdigest(),"bytes":len(b),"camera_location":look,"target":at}
frame("vest-front",(0,-6.0,1.44),(0,0,1.28))
frame("vest-three-quarter",(2.75,-6.0,1.79),(0,0,1.27))
for name,a in (("UpperArm.L",(-9,0,0)),("Forearm.L",(-14,0,0)),("UpperArm.R",(7,0,0)),("Spine",(0,0,3))):
    p=arm.pose.bones[name];p.rotation_mode="XYZ";p.rotation_euler=tuple(radians(x) for x in a)
bpy.context.view_layer.update()
frame("vest-modest-art-pose",(0.9,-5.5,1.61),(0,0,1.28))
proof={"schema":"orom.lr130.work-vest.clothed-blender-review/1","actual_software":"Blender "+bpy.app.version_string+" Cycles CPU",
       "dressed_input_sha256":expected,"rigs":len(rigs),"bones":len(arm.data.bones),"skinned_objects":len(meshes),
       "images":out,"posed_review_local_blender_euler_degrees":
           {"UpperArm.L":[-9,0,0],"Forearm.L":[-14,0,0],"UpperArm.R":[7,0,0],"Spine":[0,0,3]},
       "real_stock_collision_device_or_runtime":False,"no_cloth_simulation":True}
with (OUT/"blender-render.json").open("x") as f:json.dump(proof,f,sort_keys=True,indent=2);f.write("\n")
