"""CPU plan view of two checked detached-room GLBs. Diagnostic only, no scene save."""
import bpy
from hashlib import sha256
from pathlib import Path
import math
import struct
import json
import sys


def require(ok):
    if not ok:
        raise ValueError("invalid plan-view input")


def fetch(path,sha):
    data = path.read_bytes()
    require(not path.is_symlink() and sha256(data).hexdigest()==sha)
    return data


def triangles(data):
    n = struct.unpack_from("<I",data,12)[0]
    doc,blob = json.loads(data[20:20+n]),data[28+n:]
    def rows(i,fmt):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        start = v["byteOffset"]
        return list(struct.iter_unpack(fmt,blob[start:start+v["byteLength"]]))
    for node in doc["nodes"]:
        p, = doc["meshes"][node["mesh"]]["primitives"]
        pos = rows(p["attributes"]["POSITION"],"<3f")
        rgb = rows(p["attributes"]["COLOR_0"],"<4B")
        ids = [x[0] for x in rows(p["indices"],"<H")] if "indices" in p else list(range(len(pos)))
        for k in range(0,len(ids),3):
            indices = ids[k:k+3]
            require(len({rgb[i] for i in indices})==1)
            yield node["name"],k//3,[pos[i] for i in indices],tuple(c/255 for c in rgb[indices[0]][:3])


colors = {}
def material(rgb):
    if rgb not in colors:
        m = bpy.data.materials.new("plan")
        m.use_nodes = True
        tree = m.node_tree
        tree.nodes.clear()
        src = tree.nodes.new("ShaderNodeEmission")
        src.inputs[0].default_value = (*rgb,1)
        tree.links.new(src.outputs[0],tree.nodes.new("ShaderNodeOutputMaterial").inputs[0])
        colors[rgb] = m
    return colors[rgb]


def label(x,y,txt,size,color):
    c = bpy.data.curves.new("annotation","FONT")
    c.body,c.size,c.align_x,c.align_y = txt,size,"CENTER","CENTER"
    c.materials.append(material(color))
    o = bpy.data.objects.new("annotation",c)
    o.location=(x,y,3.4)
    bpy.context.collection.objects.link(o)


def face(pts,rgb):
    material(rgb)
    faces.append(tuple(range(len(verts),len(verts)+len(pts))))
    verts.extend(pts)
    palette.append(rgb)


def rectangle(x,y,w,h,z,color):
    face([(x+u*w/2,y+v*h/2,z) for u,v in ((-1,-1),(1,-1),(1,1),(-1,1))],color)


def ring(x,y,r,w,z,color):
    def point(a,d):
        return x+d*math.cos(a),y+d*math.sin(a),z
    for i in range(96):
        a,b = (math.tau*j/96 for j in (i,i+1))
        face([point(a,r-w/2),point(a,r+w/2),point(b,r+w/2),point(b,r-w/2)],color)


def panel(x,raw,ramp,after):
    # Include the detached room, omitting roof, lintel and opening header,
    # and show its actual open leaf and the matched detached threshold.
    ink = (.008,.016,.027)
    accent = (.055,.90,.67) if after else (1.,.43,.10)
    white = (.96,.97,1.)
    rectangle(x,0,4.34,6.10,-.4,(.021,.042,.067))
    rectangle(x,0,4.12,4.83,-.3,(.051,.082,.108))
    for n,i,points,rgb in list(triangles(raw))+list(triangles(ramp)):
        if n=="compound":
            if not (898<=i<1162 or 1260<=i<1380) or 946<=i<958 or 1042<=i<1054:
                continue
        elif n=="optional_threshold_addon":
            if i<16:
                continue
        elif n!="door_канорӣ0":
            continue
        face([(x+u+3.84,-w-1.05,y) for u,y,w in points],rgb)
    # Signed 3D gap, distinct from the projected center/radius markers.
    cx = x+3.84-4.19
    for z,w,color in ((3.05,.050,ink),(3.10,.021,accent)):
        ring(cx,0,.29,w,z,color)
        for direction in (-1,1):
            for i in range(11):
                rectangle(cx+.085+i*.177,direction*.32,.114,w,z,color)
        rectangle(cx,0,.125,w,z,color)
        rectangle(cx,0,w,.125,z+.001,color)
    label(x,2.72,"V3     /     MAT  -0.26 m  Z" if after else "V2     /     ORIGINAL  MAT",.215,white)
    label(x,-2.72,("+144.6" if after else "-36.9")+" mm    /    Capsule to mat",.206,accent)


def main():
    require(bpy.app.background and "--" in sys.argv)
    here,th,out = map(Path,sys.argv[sys.argv.index("--")+1:])
    require(not out.exists() and out.suffix==".webp")
    old = fetch(here.parent/"houses-entry-index-v2"/"du_hujra_entry_near_indexed.glb",
                "1df7f6414f8ee2cf639449986b4e4422216bd41b1df4495464668b25405bea0c")
    new = fetch(here/"du_hujra_mat_near_indexed.glb",
                "91fdc9abda8ee354f766797a414f166b366a8677456b50b0138f5ebc9f44b471")
    ramp = fetch(th/"ramps"/"du_hujra_threshold.glb",
                 "0d9c85fc8e1e7f9fb807944126b1a94a4e959c07c706d71634a3277919f68239")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.device="CPU"
    scene.cycles.samples=8
    scene.cycles.use_denoising=False
    scene.cycles.max_bounces=0
    scene.world=bpy.data.worlds.new("ink")
    scene.world.color=(.007,.014,.025)
    scene.view_settings.view_transform="Standard"
    scene.render.resolution_x,scene.render.resolution_y = 1280,900
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="WEBP"
    scene.render.image_settings.quality=97
    scene.render.image_settings.color_mode="RGB"
    scene.render.filepath=str(out.resolve())
    bpy.ops.object.camera_add(location=(0,0,10))
    camera = bpy.context.object
    camera.data.type="ORTHO"
    camera.data.ortho_scale=9.18
    scene.camera=camera
    panel(-2.24,old,ramp,False)
    panel(2.24,new,ramp,True)
    mesh = bpy.data.meshes.new("roof_cut_diagnostic")
    mesh.from_pydata(verts,[],faces)
    indices={rgb:i for i,rgb in enumerate(colors)}
    for m in colors.values():
        mesh.materials.append(m)
    for p,rgb in zip(mesh.polygons,palette,strict=True):
        p.material_index=indices[rgb]
    mesh.update()
    bpy.context.collection.objects.link(bpy.data.objects.new("comparison",mesh))
    bpy.ops.render.render(write_still=True)


verts,faces,palette = [],[],[]
if __name__=="__main__":
    main()
