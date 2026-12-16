#!/usr/bin/env python3
"""Independent LR-097 civic source, material, GLB and displayed-raster readback."""
from argparse import ArgumentParser
from copy import deepcopy
from hashlib import sha1,sha256
from io import BytesIO
from pathlib import Path
import json
import math
import struct
from PIL import Image

GIT = {
    "suman_far.glb": ("7cb6652730ded69db92c6fb92db1df0293fbf9af",86000),
    "suman_near.glb": ("d94e91827ba48ada3b057d30407c560b3ddd0db8",369108),
    "school_far.glb": ("060456e5fd5c5073d6f56d264d6403ca58c0c6d0",37676),
    "school_near.glb": ("8ea41a9bb540c19d8aacbf9667d4f1a3dee9b7c0",262448),
    "public-office-far.glb": ("e10d0a4cdcc64975e52b5f4a3c0ced704628a1ce",36556),
    "public-office-near.glb": ("7b648e2c95e1bc9eb7010b74c3b8eabe06b02f77",132608),
}
VIEWS=("front","angle","rear","entry")
CATEGORIES=("clinic","school","visitor")


def need(ok,reason):
    if not ok:
        raise ValueError(reason)


def sha(raw):
    return sha256(raw).hexdigest()


def canon(x):
    return (json.dumps(x,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False)+"\n").encode()


def glb(raw):
    need(struct.unpack_from("<4sII",raw)==(b"glTF",2,len(raw)),"GLB v2")
    js_n, _, = struct.unpack_from("<I4s",raw,12)
    d=json.loads(raw[20:20+js_n])
    b=raw[28+js_n:]
    need(raw[16:20]==b"JSON" and raw[24+js_n:28+js_n]==b"BIN\0"
         and struct.unpack_from("<I",raw,20+js_n)[0]==len(b),"GLB chunks")
    return d,b


def block(d,b,accessor):
    need(0<=accessor<len(d["accessors"]),"accessor outside file")
    a=d["accessors"][accessor]
    v=d["bufferViews"][a["bufferView"]]
    c={5121:"B",5123:"H",5125:"I",5126:"f"}[a["componentType"]]
    fmt="<"+c*{"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
    start=v.get("byteOffset",0)+a.get("byteOffset",0)
    stride=v.get("byteStride",struct.calcsize(fmt))
    rows=[struct.unpack_from(fmt,b,start+stride*n) for n in range(a["count"])]
    need(rows and all(all(map(math.isfinite,r)) for r in rows),"invalid channel values")
    return a,rows


def geo(d,b,k):
    out=[]
    position_metadata=0
    for node in d["nodes"]:
        t=node.get("translation",[0,0,0])
        for p in d["meshes"][node["mesh"]]["primitives"]:
            a=p["attributes"]
            v,xyz=block(d,b,a["POSITION"])
            need(v["type"]=="VEC3" and v["componentType"]==5126,"not float32 XYZ")
            bounds=list(zip(*xyz))
            need(v["min"]==list(map(min,bounds)) and v["max"]==list(map(max,bounds)),
                 "invalid POSITION metadata extrema")
            position_metadata+=1
            v,normal=block(d,b,a["NORMAL"])
            need(len(normal)==len(xyz) and all(.9<=math.hypot(*r)<=1.1 for r in normal),"invalid normals")
            cols={}
            for name in set(a)-{"POSITION","NORMAL"}:
                v,cols[name]=block(d,b,a[name])
                need(len(cols[name])==len(xyz), "corner channel count")
            if "indices" in p:
                v,indices=block(d,b,p["indices"])
                ids=[x[0] for x in indices]
                need(min(ids)>=0 and max(ids)<len(xyz),"invalid triangle index")
            else: ids=list(range(len(xyz)))
            material=d["materials"][p["material"]]
            albedo=material["pbrMetallicRoughness"].get("baseColorTexture")
            need((albedo is not None) == ("TEXCOORD_0" in cols),"leaked texture assignment")
            need(len(ids)%3==0,"incomplete triangle")
            mapped=[tuple(x+y for x,y in zip(q,t,strict=True)) for q in xyz]
            out.append((mapped,len(ids)//3,albedo is not None))
    pts=[r for rows,_,_ in out for r in rows]
    tex=[]
    for pic in d.get("images",[]):
        need(pic["mimeType"]=="image/png","wrong image codec")
        v=d["bufferViews"][pic["bufferView"]]
        start,end=v.get("byteOffset",0),v.get("byteOffset",0)+v["byteLength"]
        raw=b[start:end]
        with Image.open(BytesIO(raw)) as im:
            need(im.format=="PNG" and im.size==(512,128) and im.mode=="RGB","unexpected clinic enamel")
            tex.append((len(raw),sha(raw),sha(im.tobytes())))
    texture_shells=sum(textured for _,_,textured in out)
    need(texture_shells==len(tex)==int(k.startswith("clinic.")),"missing clinic material assignment")
    budget={
        "triangles":sum(t for _,t,_ in out),"source_draw_primitives":len(out),
        "vertex_records":len(pts),"material_records":len(d["materials"]),
        "actual_bounds_m":[[round(f(q),7) for q in zip(*pts)] for f in (min,max)],
        "material_policy_sha256":sha(canon({"materials":d["materials"],
             "textures":d.get("textures",[]),"samplers":d.get("samplers",[])})),
        "decoded_albedo_texture_sha256":[p[2] for p in tex],
        "texture_sha256":[p[1] for p in tex],
        "embedded_texture_bytes":sum(p[0] for p in tex)}
    return budget,position_metadata


def truth(folder,inputs):
    r=json.loads((folder/"reference.json").read_bytes())
    sheet_raw=(folder/"contact-sheet.png").read_bytes()
    need(sha(sheet_raw)==r["contact_sheet_sha256"],"wrong frozen contact sheet")
    report={}
    bad_bounds=bad_indices=0
    with Image.open(BytesIO(sheet_raw)) as sheet:
        need(sheet.format=="PNG" and sheet.mode=="RGB" and sheet.size==(1812,687),"wrong plate size")
        for key,entry in r["source_pairs"].items():
            group,tier=key.split(".")
            name=Path(entry["path"]).name
            raw=(inputs/name).read_bytes()
            pins=GIT[name]
            oid=sha1(f"blob {len(raw)}\x00".encode()+raw).hexdigest()
            need((oid,len(raw))==pins and oid==entry["git_blob"] and sha(raw)==entry["sha256"],
                 "not exact remote blob "+name)
            d,b=glb(raw)
            model,n=geo(d,b,key)
            need(all(value==entry["budget"][t] for t,value in model.items()),"independent geometry/material mismatch")
            tiles=[]
            for idx,view in enumerate(VIEWS):
                x=14+(2*idx+int(tier=="far"))*224
                y=96+CATEGORIES.index(group)*202
                im=sheet.crop((x,y,x+216,y+148))
                digest=sha(im.tobytes())
                expected=entry["views"][view]
                need(digest==expected["lit_raster_sha256"],"wrong rendered tile")
                rgb=im.tobytes()
                need(sum(rgb[j:j+3]!=bytes((29,39,48)) for j in range(0,len(rgb),3))==expected["foreground_pixels"],
                     "wrong displayed silhouette count")
                tiles.append(view)
            z=deepcopy(d)
            p=z["meshes"][0]["primitives"][0]
            z["accessors"][p["attributes"]["POSITION"]]["min"]=[0,0,0]
            z["accessors"][p["attributes"]["POSITION"]]["max"]=[0,0,0]
            try:geo(z,b,key)
            except ValueError as exc:
                need("extrema" in str(exc),"wrong bounds-control failure")
                bad_bounds+=1
            else:raise ValueError("accepted invalid POSITION bounds")
            p=d["meshes"][0]["primitives"][0]
            if "indices" in p:
                a=d["accessors"][p["indices"]]
                b2=bytearray(b)
                v=d["bufferViews"][a["bufferView"]]
                o=v.get("byteOffset",0)+a.get("byteOffset",0)
                code={5121:"B",5123:"H",5125:"I"}[a["componentType"]]
                struct.pack_into("<"+code,b2,o,2**(struct.calcsize(code)*8)-1)
                try:geo(d,b2,key)
                except ValueError as exc:
                    need("index" in str(exc),"wrong index-control failure")
                    bad_indices+=1
                else:raise ValueError("accepted invalid index")
            report[key]={"source_git_blob":oid,"source_sha256":entry["sha256"],
                         "displayed_lit_tile_hashes_replayed":tiles,"declared_position_extrema":n,
                         "parsed":model}
    need(len(report)==6 and bad_bounds==6,"incomplete peer tests")
    return {"source_pairs":report,"topology_and_tiles":"PASS",
            "invalid_bounds_rejected":bad_bounds,"invalid_triangle_index_rejected":bad_indices,
            "references_checked":["GLB local/channel layouts and world AABB","material/sampler objects",
                                  "decoder-independent clinic PNG bytes and pixels",
                                  "all rendered tiles and foreground counts in displayed PNG"],
            "scope":"CPU source and existing reference image comparison; not native behavior or hardware output."}


if __name__=="__main__":
    cli=ArgumentParser(description=__doc__)
    cli.add_argument("--civic",type=Path,required=True)
    cli.add_argument("--inputs",type=Path,required=True)
    x=cli.parse_args()
    print(json.dumps(truth(x.civic,x.inputs),sort_keys=True,indent=2,ensure_ascii=False))
