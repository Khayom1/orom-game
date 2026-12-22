"""Derive compact rigid district LODs from the approved Corolla S R3, not a replacement design.
Blender 4.3: blender -b -t 2 --python-exit-code 1 -P tools/build_corolla_district_lods.py -- <source.glb> <output-dir>
Source: Khayom1/orom-game e61744632bf5d0dd26de117558e20a6767993b92
prototypes/jarvis4/corolla-s-factory/Toyota_Corolla_S_2012.glb.
"""
from pathlib import Path
import hashlib, sys, subprocess
sys.path.insert(0,str(Path(__file__).resolve().parent))
import bpy
from refine_corolla_headlamps import refine_headlamps, EMITTER
from corolla_inner_lamp_bezel import apply as fit_inner_lamp_wing
from refine_corolla_door_cards import refine_corolla_door_cards
from corolla_exterior_finish import run as apply_exterior_finish
from contain_corolla_headliner import contain_corolla_headliner

src, out = map(Path,sys.argv[sys.argv.index("--")+1:])
assert hashlib.sha256(src.read_bytes()).hexdigest()=="ace2c4fc65266c9ef17ed3aefe35b50682f21a1b65510a6d4665c078f1c5a5da", "Wrong authoring source"
out.mkdir(parents=True, exist_ok=True)
def simplify(obj, ratio):
    if ratio>=1: return
    obj.data=obj.data.copy()
    m=obj.modifiers.new("Surface error LOD","DECIMATE")
    m.ratio=ratio
    m.use_collapse_triangulate=True
    ev=obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh=bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True,depsgraph=bpy.context.evaluated_depsgraph_get())
    obj.modifiers.clear(); obj.data=mesh
def join(objects, name, parent):
    # Join in world space. Keep an explicit Empty for each wheel's original rest transform.
    if not objects: return
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:o.select_set(True)
    anchor=objects[0];bpy.context.view_layer.objects.active=anchor
    if len(objects)>1:bpy.ops.object.join()
    world=anchor.matrix_world.copy();anchor.parent=parent;anchor.matrix_world=world;anchor.name=name
for level in (1,2):
    far=level==2
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src),merge_vertices=True)
    bpy.context.view_layer.update()
    refine_headlamps(far)
    if not far:
        print("Cabin door refinement:", refine_corolla_door_cards())
        print("Headliner fit:", contain_corolla_headliner())
    body=bpy.data.objects['Exterior']; cabin=bpy.data.objects['Cabin']; groups={'shell':[],'cabin':[]}
    root=bpy.data.objects['CorollaS']; holders={}; originals={}
    for code in ('FL','FR','RL','RR'):
        station=bpy.data.objects['WheelStation_'+code]
        roll=bpy.data.objects['WheelSpin_'+code]
        groups[code]=[]; originals[code]=set(roll.children_recursive)
        pivot=bpy.data.objects.new('Wheel'+code,None); bpy.context.collection.objects.link(pivot)
        pivot.parent=root;pivot.matrix_world=station.matrix_world.copy();holders[code]=pivot
    inside=set(cabin.children_recursive)
    for obj in list(bpy.context.scene.objects):
        if obj.type!='MESH':continue
        name=obj.name.lower(); group=next((code for code,nodes in originals.items() if obj in nodes),'cabin' if obj in inside else 'shell')
        if far and (group=="cabin" or any(w in name for w in ['badge','interlocking','caliper','disc_and_hat','rear_drum','heater trace','screw','microprism','flute','moulding','blade end','wiper','lens optical','inner amber','bulb shield','decklid cut line','door / panel shutline','panel reveal'])):
            bpy.data.objects.remove(obj,do_unlink=True);continue
        if obj.name.startswith((EMITTER, "Corolla chamber ", "Halogen bulb cap ", "Halogen parking bulb ")):ratio=1.0
        elif not far and any(word in name for word in ('mirror bezel','mirror glass','mirror cap','mirror lower trim','molded mirror base')):ratio=1.0
        elif len(obj.data.polygons)<5: ratio=1
        elif len(obj.data.polygons)<70:ratio=1.0 if not far else .50
        elif group=='cabin' and 'door card' in name:ratio=.27
        elif group=='cabin':ratio=.29 if name.startswith(('02','04')) else .19
        elif group in holders:ratio=.065 if far else .23
        elif any(s in name for s in ('side / pressed','headlamp lens','fog apertures','mirror cap','roof pressing','windscreen','stamped hood','rear bumper cover','tail outer wing','lens casing','rear backlight','fender pressed lip')):ratio=.11 if far else .40
        elif 'lattice' in name or 'badge' in name or 'heater trace' in name:ratio=.037 if far else .12
        else:ratio=.08 if far else .23
        simplify(obj,ratio);groups[group].append(obj)
    # Far glazing encloses the cabin when no interior is loaded. Close view retains the authored alpha.
    if far:
        mat=next(m for m in bpy.data.materials if 'Laminated pale blue' in m.name)
        bs=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
        bs.inputs['Alpha'].default_value=1.0;bs.inputs['Base Color'].default_value=(.042,.070,.081,1)
        # The authored tyre normal is useful only at close range.
        for mat in bpy.data.materials:
            if mat.node_tree:
                for node in mat.node_tree.nodes:
                    if node.type=='BSDF_PRINCIPLED':
                        for link in list(node.inputs['Normal'].links):mat.node_tree.links.remove(link)
    for key,members in groups.items():
        if key not in holders:
            # Transparent windows/lenses need independent sort origins; do not batch opposing sides.
            opaque=[]
            for o in members:
                if o.name.startswith(EMITTER) or any(s.material and ('Laminated pale blue' in s.material.name or 'Clear optical lens' in s.material.name) for s in o.material_slots) and (not far or 'lens' in o.name.lower()):
                    m=o.matrix_world.copy();o.parent=root;o.matrix_world=m
                else:opaque.append(o)
            join(opaque,'CorollaBody' if key=='shell' else 'CorollaCabin',root)
        else:
            join(members, 'Rolling'+key, holders[key])
    # Delete only empty grouping nodes, never the four explicit rest pivots.
    for obj in list(bpy.context.scene.objects):
        if obj.type=='EMPTY' and obj not in holders.values() and obj !=root:
            bpy.data.objects.remove(obj,do_unlink=True)
    bpy.context.view_layer.update()
    # A collapsed/joined wheel can contain unused or repeated loops. Clean them
    # before export rather than leaving mutation to the glTF writer.
    for mesh in set(obj.data for obj in bpy.context.scene.objects if obj.type=='MESH'):
        mesh.validate(clean_customdata=False)
        mesh.update()
    untrimmed=out / f".corolla_lod{level}.glb"
    bpy.ops.export_scene.gltf(filepath=str(untrimmed),export_format='GLB', export_animations=False,export_cameras=False,export_lights=False,export_extras=False)
    print("Exterior trim refinement:",apply_exterior_finish(untrimmed,out / f"corolla_lod{level}.glb"))
    fit_inner_lamp_wing(out / f"corolla_lod{level}.glb")
    untrimmed.unlink()
    subprocess.run(["zstd","-q","-f","-19",str(out / f'corolla_lod{level}.glb'),"-o",str(out / f'corolla_lod{level}.orom')],check=True)
