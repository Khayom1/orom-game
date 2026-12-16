"""Desktop import witness for exactly two sealed anonymous byte images; no asset save or renderer."""
from hashlib import sha256
import json
from pathlib import Path
import sys
import time

import bpy

PINS={
 "source":"5947fb4afee1e1613d9be377a5b0b5bcb7f74aeca3d5e82e5f2d575badc0af0e",
 "candidate":"fc69c2e2ddbdb3585bdb427195883af60687e300548306a77ff0cf949970e483",
}
def check(v,k):
    if not v:raise RuntimeError(k)
def v(x):return tuple(float(a) for a in x)
def m(x):return tuple(v(y) for y in x)
def h(obj):return sha256(json.dumps(obj,ensure_ascii=True,allow_nan=False,sort_keys=True,separators=(",",":")).encode()).hexdigest()
def rss():
    for line in Path("/proc/self/smaps_rollup").read_text().splitlines():
        if line.startswith("Rss:"):return int(line.split()[1])*1024
    raise RuntimeError("no actual smaps rollup RSS")
def default(x):
    if type(x) in (float,int,bool,str):return x
    try:return v(x)
    except (TypeError,ValueError):return None

def witness(scene):
    mesh=scene.objects["VillagerMesh"]
    arm=scene.objects["Rig"]
    check(mesh.type=="MESH" and arm.type=="ARMATURE" and len(arm.data.bones)==21,"not the expected rig")
    check(mesh.rigid_body is None and arm.rigid_body is None and len(mesh.modifiers)==1
         and mesh.modifiers[0].type=="ARMATURE" and mesh.modifiers[0].object is arm,
         "lost exact attached rig or unexpected native physics")
    physical=mesh.data
    physical.calc_loop_triangles()
    check(len(physical.vertices)==6956 and len(physical.loop_triangles)==11407 and len(mesh.material_slots)==23,
          "actual importer geometry mismatch")
    weights=[tuple((mesh.vertex_groups[g.group].name,g.weight) for g in vert.groups) for vert in physical.vertices]
    check(all(abs(sum(q for _,q in w)-1)<1e-6 for w in weights),"imported skin weights not normalized")
    geometry={"verts":[v(a.co) for a in physical.vertices],"faces":[tuple(f.vertices) for f in physical.loop_triangles],
              "normals":[v(n.vector) for n in physical.corner_normals],
              "indices":[p.material_index for p in physical.polygons],"world":m(mesh.matrix_world)}
    joints=[(x.name,x.parent.name if x.parent else None,v(x.head_local),v(x.tail_local),m(x.matrix_local)) for x in arm.data.bones]
    bound_slots={x.name:{"matrix":m(x.matrix_world),"parent":x.parent.name if x.parent else None,"bone":x.parent_bone}
                 for x in scene.objects if x.name.startswith("Anchor_")}
    check(len(bound_slots)==8 and len(bpy.data.actions)==0 and len(bpy.data.images)==0,
          "expected eight authored anchor references and no imported clips or images")
    mats={}
    for slot in mesh.material_slots:
        a=slot.material
        mats[a.name]=[v(a.diffuse_color),
            [(x.type,x.name,[(i.name,default(i.default_value)) for i in x.inputs if hasattr(i,"default_value")]) for x in a.node_tree.nodes],
            sorted((q.from_node.name,q.from_socket.name,q.to_node.name,q.to_socket.name) for q in a.node_tree.links)]
    check(len(mats)==23,"material palette identity collapsed")
    def evaluated():
        bpy.context.view_layer.update()
        deps=bpy.context.evaluated_depsgraph_get()
        o=mesh.evaluated_get(deps)
        md=o.to_mesh()
        try:return h([v(x.co) for x in md.vertices])
        finally:o.to_mesh_clear()
    pose_neutral=evaluated()
    elbow=arm.pose.bones["Forearm.L"]
    elbow.rotation_mode="XYZ";elbow.rotation_euler[0]=.21
    manual=evaluated()
    check(manual!=pose_neutral,"manual synthetic elbow perturbation did not exercise skin evaluation")
    return {"departments":{"asset_rest_geometry":h(geometry),"imported_weights":h(weights),"bone_rest":h(joints),
               "named_anchors":h(bound_slots),"principled_palette":h(mats),"neutral_mesh":pose_neutral,
               "single_manual_elbow_skin_control":manual},
            "actual_imported_vertices":len(physical.vertices),"actual_imported_triangles":len(physical.loop_triangles),
            "materials":len(mats),"rig_joints":len(joints),"anchor_slot_references":len(bound_slots),
            "authored_animation_clips":0,"decoded_images":0,"manual_pose_is_not_a_shipped_clip":True,
            "actual_physics_or_gameplay_observed":False}

def main():
    a=sys.argv[sys.argv.index("--")+1:]
    check(len(a)==3 and a[0] in PINS and a[1].isdigit() and a[2] in ("measure","witness"),"unexpected import inputs")
    place=Path("/proc/self/fd")/a[1]
    check(sha256(place.read_bytes()).hexdigest()==PINS[a[0]],"anonymous asset hash mismatch")
    check(bpy.app.version==(4,3,2),"wrong desktop importer version")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    before=rss(); now=time.perf_counter_ns()
    ans=bpy.ops.import_scene.gltf(filepath=str(place))
    elapsed=time.perf_counter_ns()-now
    after=rss()
    check(ans=={"FINISHED"},"desktop importer operator failed")
    row={"blender_version":bpy.app.version_string,"operator_ns":elapsed,"process_rss_before_bytes":before,
         "process_rss_after_bytes":after,"process_rss_delta_bytes":after-before}
    if a[2]=="witness":row["actual_blender_import_shape"]=witness(bpy.context.scene)
    print("LR130_FLEET_IMPORT "+json.dumps(row,sort_keys=True,separators=(",",":"),allow_nan=False))
if __name__=="__main__":main()

