#!/usr/bin/env python3
"""Isolated Blender 4.3.2 review of original GLB, no whole game or external materials."""
import bpy
import json
from hashlib import sha256
from mathutils import Vector
from pathlib import Path

root=Path(__file__).resolve().parent.parent
profile=json.loads((root/"src/age-profile.json").read_text())
asset=root/"asset"/(profile["id"]+".glb")
out=root/"evidence"
want="3d9fc43437c357a00dc92d7cb6b34e7ccadb95bda9e67adfd18012bc04ee5e30"
def verify(ok,msg):
    if not ok:raise ValueError(msg)
verify(sha256(asset.read_bytes()).hexdigest()==want,"exact isolated author GLB")
bpy.ops.wm.read_factory_settings(use_empty=True)
verify(bpy.app.version[:3]==(4,3,2),"review recipe pinned Blender 4.3.2")
bpy.ops.import_scene.gltf(filepath=str(asset))
meshes=[x for x in bpy.context.scene.objects if x.type=="MESH" and any(m.type=="ARMATURE" for m in x.modifiers)]
rigs=[x for x in bpy.context.scene.objects if x.type=="ARMATURE"]
verify(len(meshes)==len(rigs)==1,"imported one skinned mesh and armature")
rig=rigs[0];mesh=meshes[0]
contract=json.loads((root/"src/rig-contract.json").read_text())
names=[j["name"] for j in contract["joints"]]
verify(set(names)=={b.name for b in rig.data.bones},"all exact named Blender bones")
verify(len(mesh.data.vertices)>5000 and any(x.type=="ARMATURE" and x.object==rig for x in mesh.modifiers),"real imported skin")
for slot in contract["slots"]:
    n=bpy.context.scene.objects.get(slot["name"])
    verify(n is not None and n.type=="EMPTY" and n.parent==rig and n.parent_type=="BONE" and
           n.parent_bone==slot["parent"],"original named attachment imports as bone-parented empty")
verify(not bpy.data.actions,"base GLB has no imported clips")
def material(name,color,roughness):
    m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
    n=m.node_tree.nodes.get("Principled BSDF")
    n.inputs["Base Color"].default_value=(*color,1);n.inputs["Roughness"].default_value=roughness
    return m
def target(obj,point):
    obj.rotation_euler=(Vector(point)-obj.location).to_track_quat("-Z","Y").to_euler()
def area(name,where,aim,amount,colour,spread=4):
    d=bpy.data.lights.new(name,"AREA");d.energy=amount;d.shape="DISK";d.size=spread;d.color=colour
    o=bpy.data.objects.new(name,d);bpy.context.scene.collection.objects.link(o);o.location=where;target(o,aim)
stage=material("Review stage linen",(.38,.326,.247),.88)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,.007))
bpy.context.object.name="Review floor, not GLB";bpy.context.object.data.materials.append(stage)
world=bpy.data.worlds.new("Review warm bounce");world.use_nodes=True
world.node_tree.nodes.get("Background").inputs[0].default_value=(.54,.62,.72,1)
world.node_tree.nodes.get("Background").inputs[1].default_value=.32
s=bpy.context.scene;s.world=world
area("Warm key",(-3.2,-4.3,5.2),(0,0,.9),470,(1,.841,.701),4)
area("Cool soft fill",(2.6,-2.2,2.7),(0,0,1.1),105,(.695,.841,1),3.8)
area("Rim",(1.75,2.1,3.2),(0,0,1.15),330,(1,.875,.739),2)
camera=bpy.data.cameras.new("Review orthographic camera")
camera.type="ORTHO"
c=bpy.data.objects.new("Review camera",camera);s.collection.objects.link(c);s.camera=c
s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=40;s.cycles.use_denoising=False
s.render.threads_mode="FIXED";s.render.threads=6
s.render.image_settings.file_format="PNG";s.render.image_settings.color_mode="RGB";s.render.image_settings.color_depth="8"
s.view_settings.view_transform="AgX";s.view_settings.look="AgX - Medium High Contrast"
s.render.resolution_percentage=100
outputs={}
def render(name,where,aim,ortho,dimensions):
    c.location=where;target(c,aim);c.data.ortho_scale=ortho
    s.render.resolution_x,s.render.resolution_y=dimensions;s.render.filepath=str(out/(name+".png"))
    bpy.ops.render.render(write_still=True)
    p=Path(s.render.filepath);contents=p.read_bytes()
    verify(contents[:8]==bytes.fromhex("89504e470d0a1a0a"),"real PNG")
    outputs[name]={"name":p.name,"bytes":len(contents),"sha256":sha256(contents).hexdigest(),
                   "dimensions":list(dimensions),"camera_from_blender_Z_up":list(where)}
h=profile["span_y_map"][-1][1]
render("front",(0,-6.2,1.55),(0,-.02,h/2),h*1.19,(660,840))
render("three-quarter",(2.5,-6.2,1.60),(0,-.02,h/2),h*1.19,(660,840))
render("portrait",(1.60,-4.65,h+.004),(0,-.04,h-.181),.59,(660,660))
proof={"schema":"orom.lr130.isolated-blender-review/1","renderer":"Blender "+bpy.app.version_string+" Cycles CPU",
       "actual_meshes_imported":len(meshes),"actual_armatures_imported":len(rigs),"actual_bones_imported":len(rig.data.bones),
       "art_category":profile["art_category"],"profile":profile["id"],"actual_imported_vertex_count":len(mesh.data.vertices),"actual_named_bone_attachments_imported":len(contract["slots"]),"input_glb_sha256":want,"outputs":outputs,
       "bounds":"Imported original GLB only, no stock, no Godot/project/native device, no external assets"}
(out/"blender-render.json").write_text(json.dumps(proof,indent=2,sort_keys=True)+"\n")
