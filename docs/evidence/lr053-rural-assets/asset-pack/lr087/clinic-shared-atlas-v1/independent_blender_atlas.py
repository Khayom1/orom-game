#!/usr/bin/env python3
"""Independent importer/mip-input parity only; no native uploader or allocation claim."""
from array import array
from collections import Counter
from hashlib import sha256
from pathlib import Path
import json
import sys
import bpy

stock,candidate,output=map(Path,sys.argv[sys.argv.index("--")+1:])


def _get_texture(obj):
    sign=[]
    for m in obj.data.materials:
        if not m.use_nodes: continue
        for node in m.node_tree.nodes:
            if node.type=="TEX_IMAGE":
                assert node.image
                sign.append(node)
    (node,)=sign
    return node


def _observe(path,packed):
    before=set(bpy.context.scene.objects)
    assert bpy.ops.import_scene.gltf(filepath=str(path),import_pack_images=packed,merge_vertices=False)=={"FINISHED"}
    (obj,)=[x for x in set(bpy.context.scene.objects)-before if x.type=="MESH"]
    mesh=obj.data
    mesh.calc_loop_triangles()
    layer=mesh.uv_layers.active
    assert layer is not None and len(mesh.materials)==2
    n=_get_texture(obj)
    img=n.image
    a=array("f",[0.])*len(img.pixels)
    img.pixels.foreach_get(a)
    texture={"size":tuple(img.size),"colorspace":img.colorspace_settings.name,"rgba_float_hash":sha256(a.tobytes()).hexdigest(),
             "sampler_readback":[n.interpolation,n.extension],"uv_count":len(layer.data)}
    # The importer may use version-specific names/packing; compare the
    # actual corner UV candidates, not label text or source paths.
    uv=array("f")
    for t in mesh.loop_triangles:
        for i in t.loops:
            uv.extend(layer.data[i].uv)
    return {"polygons":len(mesh.polygons),"triangles":len(mesh.loop_triangles),
            "matches_geometry_channels_from_import":{"uv_corner_sha256":sha256(uv.tobytes()).hexdigest(),
            "material_polygon_counts":sorted(Counter(x.material_index for x in mesh.polygons).items())},
            "image":texture},img.as_pointer()


out=[]
for packed in (False,True):
    for desc,order in (("near_first",("near","far")),("far_first",("far","near"))):
        rows={}; identities={}
        for origin,path,ext in (("embedded",stock,"glb"),("shared",candidate,"gltf")):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            measurements={}
            handles=[]
            for tier in order:
                data,h=_observe(path/f"suman_{tier}.{ext}",packed)
                measurements[tier]=data;handles.append(h)
            rows[origin]=measurements
            identities[origin]=len(set(handles))
        assert rows["embedded"]==rows["shared"] and identities=={"embedded":2,"shared":1},(rows,identities)
        out.append({"pack_images":packed,"import_order":desc,"identical_import_channels_by_tier":rows["shared"],
                    "application_image_handles":identities})
report={"renderer":"Blender "+bpy.app.version_string,"cases":out,
        "scope":"same color input, UV, primitive and image-handle import parity. No native/A35/cache performance claim."}
with output.open("x") as h:h.write(json.dumps(report,sort_keys=True,indent=2)+"\n")
print("OROM_ATLAS_INDEPENDENT",len(out),[li["application_image_handles"] for li in out])
