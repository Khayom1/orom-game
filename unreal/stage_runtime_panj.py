#!/usr/bin/env python3
"""Add a baked Code33 placement/approach preview to an existing offline stage."""
from __future__ import annotations
import argparse
import hashlib
import io
import json
import math
from pathlib import Path
import struct

SNAPSHOT = Path(__file__).with_name("panj_code33_layout.json")
AGGREGATE = "assets/yozgand_real/road_aggregate.webp"

def to_cm(v):
    return [round(-100*v[2], 3), round(100*v[0], 3), round(100*v[1], 3)]

def visual_rows(rows, apron):
    if not apron:
        return rows
    station, before, tip, width = apron
    dx, dz = tip[0]-before[0], tip[2]-before[2]
    length=math.hypot(dx,dz)
    result = [row for i,row in enumerate(rows) if i*.5-80 < station-.2]
    result.append([*tip,width])
    # Match the Godot terminal visual deck rather than drawing the short reverse turn.
    for i in range(1,8):
        result.append([tip[0]+dx/length*i*.5,tip[1],tip[2]+dz/length*i*.5,width])
    return result

def road_mesh(rows, png):
    if len(rows)<150:
        raise ValueError("Expected the original 80 m Code33 profile at half-metre stations")
    points=[]; uv=[]; normals=[]; indices=[]
    for i,(x,y,z,w) in enumerate(rows):
        px,py,pz,_=rows[max(0,i-1)]
        nx,ny,nz,_=rows[min(len(rows)-1,i+1)]
        dx,dy,dz=nx-px,ny-py,nz-pz
        h=math.hypot(dx,dz)
        if not (h>.05 and 2.5<=w<=4.6):
            raise ValueError("Degenerate approach section")
        n=math.hypot(h,dy)
        for side in (1,-1):
            points.append((x+side*w*dz/h,y+.006,z-side*w*dx/h))
            normals.append((-dx/h*dy/n,h/n,-dz/h*dy/n))
            uv.append(((side*w+w)/3.2,i*.5/3.2))
        if i:
            j=2*i-2
            indices.extend((j,j+1,j+2,j+2,j+1,j+3))
    blob=bytearray()
    views=[]; acc=[]
    def view(data,target=None):
        start=len(blob)
        blob.extend(data)
        blob.extend(b"\0"*((-len(blob))%4))
        v={"buffer":0,"byteOffset":start,"byteLength":len(data)}
        if target:
            v["target"]=target
        views.append(v)
        return len(views)-1
    for vectors,kind in ((points,"VEC3"),(normals,"VEC3"),(uv,"VEC2")):
        flat=[x for v in vectors for x in v]
        a={"bufferView":view(struct.pack(f"<{len(flat)}f",*flat),34962),"componentType":5126,"count":len(vectors),"type":kind}
        if vectors is points:
            a.update(min=[min(d) for d in zip(*points)],max=[max(d) for d in zip(*points)])
        acc.append(a)
    acc.append({"bufferView":view(struct.pack(f"<{len(indices)}H",*indices),34963),"componentType":5123,"count":len(indices),"type":"SCALAR"})
    image=view(png)
    g={"asset":{"version":"2.0","generator":"OROM Panj Code33 visual approach export"},"scene":0,
       "scenes":[{"nodes":[0]}],"nodes":[{"mesh":0,"name":"Panj_Approach_Road"}],
       "meshes":[{"name":"Panj_Approach_Road","primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"TEXCOORD_0":2},"indices":3,"material":0}]}],
       "materials":[{"name":"Panj_Road_Aggregate","pbrMetallicRoughness":{"baseColorTexture":{"index":0},"baseColorFactor":[1,1,1,1],"metallicFactor":0,"roughnessFactor":.86}}],
       "textures":[{"source":0,"sampler":0}],"samplers":[{"wrapS":10497,"wrapT":10497,"minFilter":9987,"magFilter":9729}],
       "images":[{"name":"Panj_Road_Aggregate","mimeType":"image/png","bufferView":image}],
       "buffers":[{"byteLength":len(blob)}],"bufferViews":views,"accessors":acc}
    j=json.dumps(g,separators=(",",":")).encode()
    j+=b" "*((-len(j))%4)
    return struct.pack("<4sIII4s",b"glTF",2,28+len(j)+len(blob),len(j),b"JSON")+j+struct.pack("<I4s",len(blob),b"BIN\0")+blob

def augment(godot_root, target):
    from PIL import Image

    source=json.loads(SNAPSHOT.read_text())
    for path,digest in source["source_files"].items():
        if hashlib.sha256((godot_root/path).read_bytes()).hexdigest()!=digest:
            raise ValueError(f"Layout source changed since the Code33 capture: {path}")
    meta_path=target/"panj_approach.json"
    meta=json.loads(meta_path.read_text())
    png=io.BytesIO()
    with Image.open(godot_root/AGGREGATE) as im:
        raw=im.convert("RGB")
        baked=Image.new("RGB",raw.size)
        def srgb(v):
            return round(255 * (12.92*v if v<.0031308 else 1.055*v**(1/2.4)-.055))
        pixels=[]
        for r,g,b in raw.getdata():
            v=.30+.30*(r/255-.5)+.08*(g/255-.5)-.04*b/255
            pixels.append(tuple(srgb(v+d) for d in (0,.004,-.006)))
        baked.putdata(pixels)
        baked.save(png,"PNG")
    rows=source["approach_smoothed_delta_m"]
    if len(rows)!=161 or rows[-1][:3]!=[0,0,0]:
        raise ValueError("Unexpected Godot route sampling")
    glb=road_mesh(visual_rows(rows,source.get("terminal_apron")),png.getvalue())
    target.joinpath("road_approach.glb").write_bytes(glb)
    center=to_cm(source["market_center_delta_m"])
    entrance=to_cm(source["market_entrance_delta_m"])
    outward=math.degrees(math.atan2(entrance[1]-center[1],entrance[0]-center[0]))
    meta["market"]={"center_cm":center,"entrance_cm":entrance,
                    "market_axis_yaw_deg":round(outward,5),"civic_yaw_deg":round((outward+180)%360,5)}
    meta["runtime_approach_cm"]=[to_cm(r) for r in rows]
    meta["assets"]=[f for f in meta["assets"] if f["file"]!="road_approach.glb"]
    meta["assets"].append({"source":"Code33 route and game road texture (visual preview only)","file":"road_approach.glb","bytes":len(glb),"sha256":hashlib.sha256(glb).hexdigest()})
    meta["runtime_capture"]="Code33 Godot 4.6.3 mounted Panj; captured before Unreal import"
    meta_path.write_text(json.dumps(meta,indent=2,ensure_ascii=False)+"\n")

if __name__=="__main__":
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument("staging_directory",type=Path)
    a.add_argument("--godot-root",type=Path,default=Path(__file__).resolve().parents[1])
    opt=a.parse_args()
    augment(opt.godot_root,opt.staging_directory)
