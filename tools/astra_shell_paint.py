"""Optional offline authoring step, Blender 4.3.2.
Reconstruct the curved painted panels from the repository's pinned 501k-triangle
Astra master, not a generated replacement vehicle. All other GLB material and
moving-node data stays in the stock game bank. This script does not build APKs.
Usage: blender -b --factory-startup -P tools/astra_shell_paint.py -- <output.glb>
"""
import bpy
import bmesh
import hashlib
from pathlib import Path
import subprocess
import tempfile
import sys
ROOT=Path(__file__).resolve().parents[1]
MASTER="98375c3ab37fffa0cb99bce539d255121c6737f09a201c63bb28e609292f6bb7"
RATIOS={"MonocoqueTrim":.14,"BonnetTrim":.38,"HatchTrim":.28,"DoorFLTrim":.24,"DoorFRTrim":.24,"DoorRLTrim":.21,"DoorRRTrim":.21}
if __name__=="__main__":
    out=sys.argv[sys.argv.index("--")+1]
    data=subprocess.check_output(["zstd","-dc",str(ROOT/"prototypes/astra_studio/viewer/models/Astra.glb.zst")])
    assert hashlib.sha256(data).hexdigest()==MASTER
    with tempfile.TemporaryDirectory() as temp:
        source=Path(temp)/"Astra.glb";source.write_bytes(data)
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(source),merge_vertices=True)
    # Preserve exact rest world transformations. Parent-independent meshes may
    # be reassembled in the game through these nodes' source transforms.
    for obj in list(bpy.context.scene.objects):
        if obj.type=="MESH" and obj.name in RATIOS:
            pose=obj.matrix_world.copy()
            obj.parent=None;obj.matrix_world=pose
    for obj in list(bpy.context.scene.objects):
        if obj.name not in RATIOS:bpy.data.objects.remove(obj,do_unlink=True)
    for name,ratio in RATIOS.items():
        obj=bpy.data.objects[name]
        mat=next(i for i,m in enumerate(obj.data.materials) if m.name=="Enamel")
        mesh=bmesh.new();mesh.from_mesh(obj.data)
        bmesh.ops.delete(mesh,geom=[f for f in mesh.faces if f.material_index!=mat],context="FACES")
        # Remove loose, unpainted vertices; material decimation is restricted to
        # the painted element, never across the four moving door boundaries.
        bmesh.ops.delete(mesh,geom=[v for v in mesh.verts if not v.link_faces],context="VERTS")
        for f in mesh.faces:f.material_index=0
        mesh.to_mesh(obj.data);mesh.free();obj.data.materials.clear();obj.data.materials.append(bpy.data.materials["Enamel"])
        for uv in list(obj.data.uv_layers):obj.data.uv_layers.remove(uv)
        bpy.context.view_layer.objects.active=obj
        decimate=obj.modifiers.new("Fair skin", "DECIMATE")
        decimate.ratio=ratio;decimate.use_collapse_triangulate=True
        bpy.ops.object.modifier_apply(modifier=decimate.name);obj.data.update()
        obj.data.calc_loop_triangles();print("PAINT",name,len(obj.data.loop_triangles),flush=True)
    # No externally authored textures: export geometry only. The runtime
    # retains the original paint material and its dynamic overrides.
    bpy.ops.export_scene.gltf(filepath=out,export_format="GLB",export_animations=False,export_materials="NONE")
