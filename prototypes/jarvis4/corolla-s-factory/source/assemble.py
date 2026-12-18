"""Assemble the separately authored, image-free vehicle asset. Blender 4.3+."""
import bpy, json, math, sys
from pathlib import Path
from mathutils import Vector
cwd = Path(__file__).resolve().parent
args = sys.argv[sys.argv.index("--")+1:]
skip_render = "--skip-render" in args
args = [arg for arg in args if arg != "--skip-render"]
if len(args) != 3:
    raise SystemExit("Pass exterior, interior, and wheel master paths; not a partial vehicle.")
files = [Path(arg).resolve() for arg in args]
for path in files:
    if path.suffix.lower() not in (".blend", ".glb") or not path.is_file():
        raise SystemExit(f"Invalid master input: {path.name}")
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
root = bpy.data.objects.new("CorollaS", None)
bpy.context.scene.collection.objects.link(root)
root["class"] = "Passenger sedan"
root["authoring_axes"] = "+X passenger/right, +Y front, +Z up, metres"
root["design_basis"] = "2012 U.S. Toyota Corolla S; year chosen as factory comparator, not confirmed VIN."
kind_names = ["Exterior", "Cabin", "Wheels"]
kind_objects = {}
for label, path in zip(kind_names, files):
    old = set(bpy.data.objects)
    if path.suffix.lower() == ".blend":
        with bpy.data.libraries.load(str(path), link=False) as (src, dst):
            dst.objects = list(src.objects)
        raw = [o for o in dst.objects if o is not None]
    else:
        bpy.ops.import_scene.gltf(filepath=str(path))
        raw = [o for o in bpy.data.objects if o not in old]
    staged = [o for o in raw if o.type in {"MESH","CURVE","FONT","EMPTY"} and not o.name.lower().startswith(("stage_","preview_","studio_","qa_","render_")) and not (o.type=="EMPTY" and o.instance_type != "NONE")]
    if not any(o.type=="MESH" for o in staged):
        raise SystemExit(f"Missing {label} mesh")
    collection = bpy.data.collections.new(label)
    bpy.context.scene.collection.children.link(collection)
    group = bpy.data.objects.new(label, None)
    collection.objects.link(group)
    group.parent = root
    keep = set(staged)
    for o in staged:
        for coll in list(o.users_collection):
            coll.objects.unlink(o)
        collection.objects.link(o)
    bpy.context.view_layer.update()
    for o in staged:
        if o.parent not in keep:
            prior = o.matrix_world.copy()
            o.parent = group
            o.matrix_world = prior
        o.hide_render=False
        o.hide_viewport=False
    for o in raw:
        if o not in keep and o in bpy.data.objects.values():
            bpy.data.objects.remove(o, do_unlink=True)
    kind_objects[label] = staged
bpy.context.view_layer.update()
def mins_maxes(items):
    depsgraph=bpy.context.evaluated_depsgraph_get()
    v=[]
    tris=0
    meshes=0
    for o in items:
        if o.type not in {"MESH","CURVE","FONT"}: continue
        e=o.evaluated_get(depsgraph)
        m=e.to_mesh()
        if m is None: continue
        meshes+=1
        m.calc_loop_triangles()
        tris+=len(m.loop_triangles)
        v.extend(e.matrix_world @ vv.co for vv in m.vertices)
        e.to_mesh_clear()
    if not v: raise ValueError("empty evaluated geometry")
    a=[min(p[k] for p in v) for k in range(3)]
    b=[max(p[k] for p in v) for k in range(3)]
    if any(not math.isfinite(x) for x in a+b): raise ValueError("nonfinite bounds")
    return {"meshes":meshes, "triangles":tris, "min_m":a,"max_m":b,"axis_spans_m":[b[k]-a[k] for k in range(3)]}
report={label:mins_maxes(objs) for label,objs in kind_objects.items()}
report["all"]=mins_maxes([x for os in kind_objects.values() for x in os])
scene=bpy.context.scene
scene.unit_settings.system="METRIC"
scene.unit_settings.scale_length=1.0
asset_objects=set(scene.objects)
# Exclude orphaned and obsolete images. All export-visible raster textures must be authored,
# not any of the eight private reference photographs.
for i in list(bpy.data.images):
    path=i.filepath.replace("\\","/").lower()
    if path.endswith((".jpg",".jpeg")) or "reference_private" in path or "10008641" in i.name:
        raise SystemExit(f"Photo-like dependency blocked: {i.name}")
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(cwd/"Toyota_Corolla_S_2012.blend"))
bpy.ops.export_scene.gltf(filepath=str(cwd/"Toyota_Corolla_S_2012.glb"), export_format="GLB",
                         export_yup=True, export_animations=False, export_cameras=False, export_lights=False)
(cwd/"bounds.json").write_text(json.dumps(report,indent=2)+"\n")
if skip_render:
    sys.exit(0)
# Add a neutral review studio only after writing the model; it isn't part of either export.
def look(obj,target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
def add_area(name,loc,target,energy,size,shape="DISK",size_y=0):
    d=bpy.data.lights.new(name,"AREA")
    d.energy=energy;d.shape=shape;d.size=size
    if size_y:d.size_y=size_y
    o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=loc;look(o,target)
bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,-.008))
floor=bpy.context.object;floor.name="Studio floor"
mat=bpy.data.materials.new("Studio slate");mat.diffuse_color=(.19,.22,.26,1);floor.data.materials.append(mat)
scene.world=bpy.data.worlds.new("Neutral World");scene.world.use_nodes=True
scene.world.node_tree.nodes.get("Background").inputs[0].default_value=(.24,.27,.32,1)
scene.world.node_tree.nodes.get("Background").inputs[1].default_value=.41
add_area("Key broad strip",(-3.7,2.8,5.1),(0,.2,.6),1450,5,"RECTANGLE",2.8)
add_area("Fill strip",(4.0,1.5,3.8),(0,0,.65),950,4,"RECTANGLE",2)
add_area("Rim above",(1,-3.7,4.6),(0,-.1,.65),1550,4.5)
add_area("Interior read fill",(0,-.52,1.29),(0,.74,.95),5,.4)
cd=bpy.data.cameras.new("Review");cam=bpy.data.objects.new("Review",cd);scene.collection.objects.link(cam);scene.camera=cam
scene.render.engine="CYCLES"
scene.cycles.samples=16
scene.cycles.use_denoising=False
scene.render.resolution_x=960;scene.render.resolution_y=660;scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.render.film_transparent=False
scene.view_settings.view_transform="AgX"
views={
"front_three_quarter":((-6.8,5.8,1.86),(0,0,.73),53,0),
"rear_three_quarter":((6.5,-5.5,1.82),(0,0,.7),53,0),
"front":((0,7.4,1.65),(0,0,.69),50,3.95),
"rear":((0,-7.4,1.65),(0,0,.71),50,3.95),
"profile":((-7,0,.75),(0,0,.73),50,5.26),
"cabin":((0,-.63,1.265),(0,.60,.90),17,0),
"drivers_view":((-.38,-.16,1.185),(-.19,.84,.895),20,0),
}
for name in ("front_three_quarter","cabin","rear_three_quarter","profile"):
    pos,target,lens,ortho=views[name]
    cam.location=pos;look(cam,target)
    cd.type="ORTHO" if ortho else "PERSP"; cd.ortho_scale=ortho or 4
    cd.lens=lens;cd.clip_start=.015
    scene.render.filepath=str(cwd/(name+".png"));bpy.ops.render.render(write_still=True)
