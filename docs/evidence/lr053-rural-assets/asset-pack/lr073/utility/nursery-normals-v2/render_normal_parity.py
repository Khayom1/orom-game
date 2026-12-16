"""Optional Blender 4.x CPU import/render probe; never writes or edits a source GLB."""
import bpy
import json
from mathutils import Vector
from pathlib import Path
import sys

source, variant, output = map(Path,sys.argv[sys.argv.index("--")+1:])
assert not output.exists()
output.mkdir(parents=True)


def import_pair(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    op=bpy.ops.import_scene.gltf(filepath=str(path),merge_vertices=False)
    assert op=={"FINISHED"}
    (obj,)=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    data=obj.data
    data.calc_loop_triangles()
    count=0; worst=1.0
    for tri in data.loop_triangles:
        gn=tri.normal
        for lid in tri.loops:
            dot=gn.dot(data.corner_normals[lid].vector)
            worst=min(worst,dot)
            count+=dot < -0.0001
    receipt={"imported":True,"triangles":len(data.loop_triangles),"vertices":len(data.vertices),
             "materials":[m.name for m in data.materials],"uv_layers":len(data.uv_layers),
             "reversed_corner_normals":count,"min_geometric_normal_dot":round(worst,8),
             "color_layers":[a.name for a in data.color_attributes]}
    return obj,receipt


def take(scene,where):
    scene.render.filepath=str(where)
    result=bpy.ops.render.render(write_still=True)
    assert result=={"FINISHED"}


def world_vector_at(camera,center):
    camera.rotation_euler=(Vector(center)-camera.location).to_track_quat("-Z","Y").to_euler()


def setup():
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.device="CPU"
    scene.cycles.samples=12
    scene.cycles.use_denoising=False
    scene.render.threads_mode="FIXED"
    scene.render.threads=2
    scene.render.resolution_x=224
    scene.render.resolution_y=192
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.image_settings.color_mode="RGBA"
    scene.render.film_transparent=True
    scene.view_settings.view_transform="Standard"
    camera_data=bpy.data.cameras.new("matched_artifact_camera")
    camera=bpy.data.objects.new("matched_artifact_camera",camera_data)
    scene.collection.objects.link(camera)
    camera.location=(.76,-1.08,.83)
    camera.data.type="ORTHO";camera.data.ortho_scale=.63
    world_vector_at(camera,(0,0,.065));scene.camera=camera
    world=bpy.data.worlds.new("neutral studio")
    world.use_nodes=True
    sky=world.node_tree.nodes["Background"]
    sky.inputs["Color"].default_value=(.55,.65,.8,1)
    sky.inputs["Strength"].default_value=.25
    scene.world=world
    for pos,power,area in [((-.36,-.66,.85),58,.70),((.30,.48,.50),20,.45)]:
        data=bpy.data.lights.new("matched broad studio","AREA")
        light=bpy.data.objects.new("matched broad studio",data)
        scene.collection.objects.link(light)
        light.location=pos;data.energy=power;data.shape="DISK";data.size=area
        world_vector_at(light,(0,0,.042))
    return scene


def diagnostic(obj):
    mat=bpy.data.materials.new("review-only negative normal")
    mat.use_nodes=True
    tr=mat.node_tree
    tr.nodes.clear()
    g=tr.nodes.new("ShaderNodeNewGeometry")
    vec=tr.nodes.new("ShaderNodeVectorMath");vec.operation="DOT_PRODUCT"
    lt=tr.nodes.new("ShaderNodeMath");lt.operation="LESS_THAN"
    lt.inputs[1].default_value=-.0001
    mix=tr.nodes.new("ShaderNodeMixRGB")
    mix.inputs[1].default_value=(.075,.155,.12,1)
    mix.inputs[2].default_value=(.97,.012,.024,1)
    em=tr.nodes.new("ShaderNodeEmission")
    dest=tr.nodes.new("ShaderNodeOutputMaterial")
    tr.links.new(g.outputs["Normal"],vec.inputs[0]);tr.links.new(g.outputs["True Normal"],vec.inputs[1])
    tr.links.new(vec.outputs["Value"],lt.inputs[0]);tr.links.new(lt.outputs[0],mix.inputs[0])
    tr.links.new(mix.outputs[0],em.inputs[0]);tr.links.new(em.outputs[0],dest.inputs["Surface"])
    obj.data.materials[0]=mat


receipts={}
for role,path in (("stock_near",source/"nursery_near.glb"),("normal_v2_near",variant),
                  ("stock_far",source/"nursery_far.glb")):
    obj,result=import_pair(path)
    receipts[role]=result
    if role!="stock_far":
        scene=setup()
        take(scene,output/(role+"_studio.png"))
        diagnostic(obj)
        take(scene,output/(role+"_facing.png"))
assert receipts["stock_near"]["reversed_corner_normals"]>0,receipts
assert receipts["normal_v2_near"]["reversed_corner_normals"]==0,receipts
assert receipts["stock_far"]["reversed_corner_normals"]==0,receipts
print("OROM_NURSERY_BLENDER",receipts,flush=True)
(output/"blender-import.json").write_text(json.dumps({"blender":bpy.app.version_string,"objects":receipts,
    "scope":"offline CPU import/render. No pixel counts are runtime or phone performance"},
    sort_keys=True,indent=2)+"\n")
