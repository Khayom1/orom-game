"""Measured Blender 4.3.2 import and CPU silhouette. Does not save or render through Blender."""
from array import array
from hashlib import sha256
import json
import math
from pathlib import Path
import struct
import sys
import time

import bpy

ALLOWED={"proxy_master.glb":"ecf2c7894b3c4e1aeecc87e28f4a76db88828fbd4919b60803dcbf02c9d70873",
         "proxy_packed.glb":"408e2d6dd940cfc7c292796d29cbad02b6fdc1880e99bd194c6a5075edc81f59"}
FRAME=(0,7,15,22,30)
DISTANCES=(4,14,35)
CANVAS=256

def require(value,why):
    if not value:raise RuntimeError(why)

def vec(v):
    return tuple(float(n) for n in v)

def matrix(v):
    return tuple(vec(r) for r in v)

def rss():
    for line in Path("/proc/self/smaps_rollup").read_text().splitlines():
        if line.startswith("Rss:"):return int(line.split()[1])*1024
    raise RuntimeError("this benchmark requires observed Linux smaps rollup RSS")

def digest(val):
    return sha256(json.dumps(val,sort_keys=True,separators=(",",":"),allow_nan=False).encode()).hexdigest()

def arrhash(v):
    b=array("f",[0.])*len(v)
    v.foreach_get(b)
    return sha256(b.tobytes()).hexdigest()

def pixels(verts,tris,distance):
    n=CANVAS;mark=bytearray(n*n)
    f=n/(2*math.tan(math.radians(52)/2))
    points=[(n*.5+x*f/(distance+y),n*.5-(z-.90)*f/(distance+y)) for x,y,z in verts]
    for i,j,k in tris:
        (x0,y0),(x1,y1),(x2,y2)=(points[i],points[j],points[k])
        sign=(x1-x0)*(y2-y0)-(y1-y0)*(x2-x0)
        if abs(sign)<1e-11:continue
        s=1 if sign>0 else -1
        for y in range(max(0,int(min(y0,y1,y2))),min(n,int(max(y0,y1,y2))+1)):
            for x in range(max(0,int(min(x0,x1,x2))),min(n,int(max(x0,x1,x2))+1)):
                a,b=x+.5,y+.5
                if (s*((x1-x0)*(b-y0)-(y1-y0)*(a-x0))>=0 and
                    s*((x2-x1)*(b-y1)-(y2-y1)*(a-x1))>=0 and
                    s*((x0-x2)*(b-y2)-(y0-y2)*(a-x2))>=0):mark[y*n+x]=1
    return [sum(mark),sha256(bytes(mark)).hexdigest()]

def col(v):
    if type(v) in (float,int,bool,str):return v
    try:return vec(v)
    except (TypeError,ValueError):return None

def report(scene):
    visual=sorted((o for o in scene.objects if o.type=="MESH" and o.name.endswith("_visual")),key=lambda o:o.name)
    arms=sorted((o for o in scene.objects if o.type=="ARMATURE"),key=lambda o:o.name)
    require(len(visual)==len(arms)==12,"expected 12 original visual meshes and rigs")
    shapes={}; skeleton={}; action={}; colors={}; img={}; samples={}
    for m in visual:
        mesh=m.data;mesh.calc_loop_triangles()
        require(len(m.modifiers)==1 and m.modifiers[0].type=="ARMATURE" and m.rigid_body is None,
                "unexpected physics/modifier or lost skinning")
        weights=tuple(tuple((m.vertex_groups[weight.group].name,weight.weight) for weight in v.groups) for v in mesh.vertices)
        require(all(abs(sum(w for _,w in ww)-1)<1e-6 for ww in weights) and any(len(x)>1 for x in weights),
                "altered/non-normalized weights or no multi-joint skinning")
        shapes[m.name]={
            "rest":tuple(vec(v.co) for v in mesh.vertices),"triangles":tuple(tuple(p.vertices) for p in mesh.loop_triangles),
            "corner_normals":tuple(vec(n.vector) for n in mesh.corner_normals),
            "weights":weights,"uv":tuple((l.name,tuple(vec(p.uv) for p in l.data)) for l in mesh.uv_layers),
            "palette_slots":tuple(slot.material.name for slot in m.material_slots),
            "material_indices":tuple(p.material_index for p in mesh.polygons),
            "armature_modifier_target":m.modifiers[0].object.name,
        }
    for rig in arms:
        require(len(rig.data.bones)==8 and rig.rigid_body is None and rig.animation_data is not None,
                "expected imported fixture action on eight joints, no physics")
        ad=rig.animation_data
        tracks=list(ad.nla_tracks)
        require(len(tracks)==1 and len(tracks[0].strips)==1,"fixture action track not exact")
        strip=tracks[0].strips[0]
        require(strip.action is not None,"fixture action absent")
        # Select the exact imported per-rig action so all twelve rigs share the witnessed time.
        tracks[0].mute=True
        ad.action=strip.action
        skeleton[rig.name]=[(bone.name,bone.parent.name if bone.parent else None,matrix(bone.matrix_local),
                             vec(bone.head_local),vec(bone.tail_local)) for bone in rig.data.bones]
        f=rig.animation_data.action
        require(len(f.fcurves)==16 and tuple(f.frame_range)==(0,30),"lost fixture rotation curves or duration")
        action[rig.name]=[(c.data_path,c.array_index,
                        [(vec(p.co),p.interpolation) for p in c.keyframe_points]) for c in f.fcurves]
    for c in sorted(bpy.data.materials,key=lambda c:c.name):
        require(c.use_nodes,"missing palette graph")
        nodes=sorted(c.node_tree.nodes,key=lambda n:n.name)
        colors[c.name]={
            "mat":vec(c.diffuse_color),
            "nodes":[(n.name,n.type,tuple((s.name,col(s.default_value)) for s in n.inputs if hasattr(s,"default_value")),
                      n.image.name if n.type=="TEX_IMAGE" else None) for n in nodes],
            "links":sorted((l.from_node.name,l.from_socket.name,l.to_node.name,l.to_socket.name) for l in c.node_tree.links),
        }
    for i in sorted(bpy.data.images,key=lambda i:i.name):
        require(tuple(i.size)==(64,64),"unexpected decoded PNG extent")
        img[i.name]=(tuple(i.size),i.colorspace_settings.name,arrhash(i.pixels))
    require(len(colors)==len(img)==24 and len({v[2] for v in img.values()})==2,"material/image layout changed")
    require(len({digest(v["nodes"]) for v in colors.values()})>1,"no palette diversity")
    silhouettes={}
    distinct_frames=set()
    for f in FRAME:
        scene.frame_set(f)
        deps=bpy.context.evaluated_depsgraph_get()
        rigs={a.name:tuple((p.name,vec(p.rotation_quaternion),matrix(p.matrix)) for p in a.pose.bones) for a in arms}
        original=rigs["proxy_blue_04m"]
        distinct_frames.add(digest(original))
        samples[str(f)]={"poses":digest(rigs),"deformed":{}}
        for o in visual:
            ev=o.evaluated_get(deps);mesh=ev.to_mesh()
            try:
                loc=tuple(vec(v.co) for v in mesh.vertices)
                require(len(loc)==len(shapes[o.name]["rest"]),"evaluated visual vertex count changed")
                samples[str(f)]["deformed"][o.name]=digest(loc)
                if f in (0,7):
                    distance=int(o.name.split("_")[1][:-1])
                    require(distance in DISTANCES,"camera distance not fixed")
                    mask=pixels(loc,shapes[o.name]["triangles"],distance)
                    require(mask[0]>0,"distance silhouette blank")
                    silhouettes[o.name+"@"+str(f)]=mask
            finally:
                ev.to_mesh_clear()
    require(len(distinct_frames)>=3 and samples["0"]["deformed"]["blue_04m_visual"]!=
           samples["7"]["deformed"]["blue_04m_visual"],"not an actual deformed animation witness")
    return {"visual_objects":len(visual),"meshes":digest(shapes),"armatures":len(arms),"skeleton_binds":digest(skeleton),
       "actions":digest(action),"weights":digest({k:v["weights"] for k,v in shapes.items()}),
       "normals_uv_and_topology":digest({k:(v["triangles"],v["corner_normals"],v["uv"]) for k,v in shapes.items()}),
       "materials":len(colors),"palette_shader_inputs":digest(colors),"decoded_rgba_images":len(img),"decoded_rgba":digest(img),
       "evaluated_frames":list(FRAME),"rig_and_deformed_vertices":digest(samples),
       "tested_distance_metres":list(DISTANCES),"cpu_silhouettes":silhouettes,"cpu_not_gpu_render":True,
       "rig_pose_control_varies_by_frame":True,"exact_imported_action_selected_per_fixture_rig":True,"physical_runtime_observed":False}

def main():
    q=sys.argv[sys.argv.index("--")+1:]
    require(len(q)==2 and q[1] in ("measure","witness"),"use exact fixture and mode")
    p=Path(q[0]).resolve()
    require(p.parent==Path(__file__).resolve().parent/"generated" and p.name in ALLOWED and
            sha256(p.read_bytes()).hexdigest()==ALLOWED[p.name],"only original exact bytes admitted")
    require(bpy.app.version==(4,3,2),"unreviewed desktop importer tool version")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.render.fps=30
    scene.render.fps_base=1.
    init=rss()
    start=time.perf_counter_ns()
    outcome=bpy.ops.import_scene.gltf(filepath=str(p))
    elapsed=time.perf_counter_ns()-start
    after=rss()
    require(outcome=={"FINISHED"},"Blender actual import failed")
    o={"version":bpy.app.version_string,"load_import_ns":elapsed,"rss_before_bytes":init,
       "rss_after_bytes":after,"rss_delta_bytes":after-init,"rss_snapshot_peak_lower_bound_bytes":max(init,after)}
    if q[1]=="witness":o["import_witness"]=report(scene)
    print("LR130_REPORT "+json.dumps(o,sort_keys=True,separators=(",",":"),allow_nan=False))

if __name__=="__main__":main()

