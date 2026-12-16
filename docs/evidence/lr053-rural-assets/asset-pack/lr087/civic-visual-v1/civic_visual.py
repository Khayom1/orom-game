#!/usr/bin/env python3
"""LR-097 civic asset fixed-camera desktop reference. Python 3.10+ standard library."""
from __future__ import annotations
import argparse
import binascii
from collections import Counter
from dataclasses import dataclass
from hashlib import sha1,sha256
import json
import math
from pathlib import Path
import struct
import sys
import zlib

HERE = Path(__file__).resolve().parent
VERSION = "orom.lr097.civic-fixed-camera/1"
W,H = 216,148
BG = (29,39,48)
SOURCE = {
 "clinic.near":("8e6b7fefacc2710a685c742ac873347f978f840e","clinic/suman_near.glb",
 "d94e91827ba48ada3b057d30407c560b3ddd0db8","95d69f9bb6878f48302cffa07f92447814d78e5c4aea8e2f3d463e02433f4732",5880,2),
 "clinic.far":("8e6b7fefacc2710a685c742ac873347f978f840e","clinic/suman_far.glb",
 "7cb6652730ded69db92c6fb92db1df0293fbf9af","d953a4da3cdc0dfc36dd0dfb60f99db21bfa165b397edbbca5b64833844f0a58",1336,2),
 "school.near":("fa4ccb34e8e3119e671ca9023009a531e2d39a64","school/school_near.glb",
 "8ea41a9bb540c19d8aacbf9667d4f1a3dee9b7c0","7302f81a4a78d5331bb8833d84809f9ce57b83bfaa764138af0ee97540d0ba47",4186,3),
 "school.far":("fa4ccb34e8e3119e671ca9023009a531e2d39a64","school/school_far.glb",
 "060456e5fd5c5073d6f56d264d6403ca58c0c6d0","35eb83306d57475e753772ee5b30896ee0d540bff9f9fbd142dc1e0886a7d212",588,1),
 "visitor.near":("2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b","public-office/public-office-near.glb",
 "7b648e2c95e1bc9eb7010b74c3b8eabe06b02f77","dd31cec27246f784521ac53958a111390a291bcc421f2e80921ec538cb1d3872",2352,17),
 "visitor.far":("2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b","public-office/public-office-far.glb",
 "e10d0a4cdcc64975e52b5f4a3c0ced704628a1ce","3924a2be0236b91203bf725acdd946f75e9f5abc3b3926c730acc551c52a5eb4",580,11),
}
ASSETS=("clinic","school","visitor")
VIEWS=("front","angle","rear","entry")
CAMERA_CENTER={"clinic":(0,2.45,2.5),"school":(0,2.52,0),"visitor":(0,2.05,2.17)}
CAMERA_WIDTH={"clinic":(16.2,19.1,18.9,6.4),"school":(16.4,18.7,17.8,6.1),
              "visitor":(13.8,17.3,17.0,5.7)}
VIEW_DIRECTION=((0,.10,1),(1.,.66,1.31),(-.94,.52,-1.21),(0,.018,1))
LIGHT_VECTOR=(-.61,.90,.73)
REPLAY="reference.json"
SHEET="contact-sheet.png"


def need(ok,why):
    if not ok:
        raise ValueError(why)


def sha(data):
    return sha256(data).hexdigest()


def git(data):
    return sha1(f"blob {len(data)}\0".encode()+data).hexdigest()


def canonical(data):
    return (json.dumps(data,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False)+"\n").encode()


def fmt(v):
    return round(v,7)


def dot(a,b):
    return sum(x*y for x,y in zip(a,b))


def add(a,b):
    return tuple(x+y for x,y in zip(a,b))


def delta(a,b):
    return tuple(x-y for x,y in zip(a,b))


def cross(a,b):
    return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])


def unit(a):
    n=math.hypot(*a)
    need(n>1e-12,"degenerate geometry direction")
    return tuple(x/n for x in a)


def number(a,lo,hi):
    need(type(a) in (int,float) and math.isfinite(a) and lo<=a<=hi, "nonfinite or out-of-range number")
    return a


def decompose(raw):
    need(len(raw)>=28 and struct.unpack_from("<4sII",raw)==(b"glTF",2,len(raw)),"not GLB v2")
    s,k=struct.unpack_from("<I4s",raw,12)
    need(k==b"JSON" and s%4==0 and 28+s<=len(raw),"invalid GLB JSON boundary")
    d=json.loads(raw[20:20+s])
    b,t=struct.unpack_from("<I4s",raw,20+s)
    need(t==b"BIN\0" and b==len(raw)-s-28,"invalid embedded buffer")
    return d,raw[28+s:]


def png_chunk(k,p):
    return struct.pack(">I",len(p))+k+p+struct.pack(">I",binascii.crc32(k+p)&0xffffffff)


def png(w,h,p):
    need(len(p)==w*h*3,"RGB raster shape")
    rows=b"".join(b"\0"+p[i:i+w*3] for i in range(0,len(p),w*3))
    return b"\x89PNG\r\n\x1a\n"+png_chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+ \
        png_chunk(b"IDAT",zlib.compress(rows,9))+png_chunk(b"IEND",b"")


def decode_png(raw):
    need(raw[:8]==b"\x89PNG\r\n\x1a\n" and len(raw)<1_500_000,"unsupported embedded PNG")
    p=8; data=[]; size=None; terminated=False
    while p<len(raw):
        need(p+12<=len(raw),"short PNG")
        n,k=struct.unpack_from(">I4s",raw,p); end=p+8+n
        need(end+4<=len(raw) and binascii.crc32(raw[p+4:end])&0xffffffff==
             struct.unpack_from(">I",raw,end)[0],"invalid PNG boundary/CRC")
        v=raw[p+8:end]
        if k==b"IHDR":
            need(p==8 and n==13,"invalid IHDR")
            w,h,bits,typ,c,f,interlace=struct.unpack(">IIBBBBB",v)
            need(0<w<=1024 and 0<h<=1024 and bits==8 and typ in (2,6) and c==f==interlace==0,
                 "PNG must be simple RGB/RGBA noninterlaced")
            size=(w,h,3 if typ==2 else 4)
        elif k==b"IDAT":
            need(size is not None,"PNG ordering")
            data.append(v)
        elif k==b"IEND":
            need(n==0 and end+4==len(raw),"unexpected bytes after PNG")
            terminated=True
        else:
            # Fail closed on ICC/color intent, tables, palette/alpha overrides.
            # Fixed source clinic enamel is an untagged opaque RGB PNG.
            raise ValueError("unsupported PNG chunk "+repr(k))
        p=end+4
    need(size and data and terminated,"incomplete PNG")
    w,h,c=size
    stride=w*c+1
    z=zlib.decompressobj()
    scan=z.decompress(b"".join(data),h*stride+1)
    need(len(scan)==h*stride and z.eof and not z.unused_data,"invalid PNG scan or deflate bound")
    old=bytearray(w*c); normalized=bytearray()
    def paeth(a,b,c):
        p=a+b-c; x=abs(p-a);y=abs(p-b);z=abs(p-c)
        return a if x<=y and x<=z else b if y<=z else c
    for y in range(h):
        filt=scan[y*stride]; row=bytearray(scan[y*stride+1:(y+1)*stride])
        need(filt<=4,"unsupported PNG row filter")
        for x in range(len(row)):
            a=row[x-c] if x>=c else 0
            b=old[x]; d=old[x-c] if x>=c else 0
            bump=(0,a,b,(a+b)//2,paeth(a,b,d))[filt]
            row[x]=(row[x]+bump)&255
        if c==4:
            need(all(q==255 for q in row[3::4]),"transparent clinic decal")
            for x in range(0,len(row),4):
                normalized.extend(row[x:x+3])
        else:
            normalized.extend(row)
        old=row
    return w,h,bytes(normalized)


def srgb_linear(x):
    return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4


SRGB_TO_LINEAR=tuple(srgb_linear(x/255) for x in range(256))


def color8(v):
    v=max(0.,min(1.,v))
    s=12.92*v if v<=.0031308 else 1.055*v**(1/2.4)-.055
    return min(255,int(s*255+.5))


def mip_bytes(w,h):
    out=0
    while True:
        out+=w*h*4
        if w==h==1:return out
        w=max(1,w//2); h=max(1,h//2)


@dataclass
class Part:
    xyz:list
    normal:list
    tint:list
    uv:list
    indices:list
    texture:tuple | None
    double:bool
    name:str


def mesh(raw):
    need(len(raw)<=4_000_000,"GLB greater than guard input bound")
    d,b=decompose(raw)
    need(not (set(d)&{"extensions","extensionsUsed","extensionsRequired","animations","skins","cameras"}),
         "unsupported GLB extension/animation/camera")
    need(len(d["buffers"])==1 and set(d["buffers"][0])=={"byteLength"}
         and d["buffers"][0]["byteLength"]<=len(b),"only one embedded BIN allowed")
    nodes=d["nodes"]; meshes=d["meshes"]; access=d["accessors"]; views=d["bufferViews"]
    need(d["scenes"]==[{"nodes":list(range(len(nodes)))}] and d.get("scene",0)==0,
         "unsupported scene hierarchy")
    need({n["mesh"] for n in nodes}==set(range(len(meshes))),"unreferenced meshes")
    mats=d["materials"]
    need(len(nodes)<=64 and len(mats)<=64,"too many draws/materials")
    def area(i):
        v=views[i]
        a=v.get("byteOffset",0); l=v["byteLength"]
        need(set(v)<={"buffer","byteOffset","byteLength","byteStride","target"}
             and v["buffer"]==0 and 0<=a<a+l<=len(b),"invalid BIN view")
        return a,l,v
    def attr(i,shape,forms,scale):
        a=access[i]; offset=a.get("byteOffset",0); start,length,v=area(a["bufferView"])
        c=a["componentType"]; n=a["count"]
        need(set(a)<={"name","bufferView","byteOffset","componentType","normalized","count","type","min","max"}
             and a["type"]==shape and c in forms and 0<n<=120000,"unsupported accessor/array limit")
        need(a.get("normalized",False)==(scale and c!=5126),"unexpected normalization")
        codec={5121:"B",5123:"H",5125:"I",5126:"f"}[c]
        frac=255 if scale and c==5121 else 65535 if scale and c==5123 else 1
        fmt="<"+codec*{"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[shape]
        wid=struct.calcsize(fmt); stride=v.get("byteStride",wid)
        need(0<=offset and wid<=stride and offset+(n-1)*stride+wid<=length,"bad accessor stride")
        raw=[struct.unpack_from(fmt,b,start+offset+i*stride) for i in range(n)]
        need(all(all(math.isfinite(t) for t in r) for r in raw),"nonfinite accessor")
        return raw if frac==1 else [tuple(x/frac for x in r) for r in raw]
    images=[]
    for im in d.get("images",[]):
        need(set(im)=={"bufferView","mimeType"} and im["mimeType"]=="image/png","only embedded PNG albedo")
        start,length,_=area(im["bufferView"])
        tex=b[start:start+length]; w,h,p=decode_png(tex)
        images.append((w,h,p,length,sha(tex)))
    textures=[]
    for q in d.get("textures",[]):
        need(set(q)=={"source","sampler"},"unexpected texture source")
        s=d["samplers"][q["sampler"]]
        need(set(s)=={"magFilter","minFilter","wrapS","wrapT"} and s["magFilter"]==9728
             and s["minFilter"] in (9728,9987) and s["wrapS"]==s["wrapT"]==33071,
             "only exact clamp / reference level-zero nearest policy")
        textures.append(images[q["source"]])
    materials=[]
    for m in mats:
        check={"name","pbrMetallicRoughness","doubleSided","alphaMode"}
        need(set(m)<=check and m.get("alphaMode","OPAQUE")=="OPAQUE" and
             isinstance(m.get("doubleSided",False),bool),"unsupported material features or opacity")
        p=m.get("pbrMetallicRoughness",{})
        need(set(p)<={"baseColorFactor","baseColorTexture","metallicFactor","roughnessFactor"}
             and p.get("metallicFactor")==0,"unsupported PBR substitution")
        number(p.get("roughnessFactor",1),0,1)
        fac=tuple(number(x,0,1) for x in p.get("baseColorFactor",[1,1,1,1]))
        need(len(fac)==4 and fac[-1]==1,"alpha-bearing baseColor")
        tex=p.get("baseColorTexture")
        if tex:
            need(set(tex)<={"index","texCoord"} and tex.get("texCoord",0)==0,"unsupported texture transform")
        materials.append((fac[:3],textures[tex["index"]] if tex else None,m.get("doubleSided",False)))
    parts=[]
    for n in nodes:
        need(set(n)<={"name","mesh","translation"},"unsupported transforms")
        tr=tuple(number(v,-64,64) for v in n.get("translation",(0,0,0)))
        need(len(tr)==3,"invalid node transform")
        for p in meshes[n["mesh"]]["primitives"]:
            need(set(p)<={"attributes","material","mode","indices"} and p.get("mode",4)==4,"unsupported primitive")
            a=p["attributes"]
            need({"POSITION","NORMAL"}<=set(a)<={"POSITION","NORMAL","COLOR_0","TEXCOORD_0"},"unsupported vertex attrs")
            local=attr(a["POSITION"],"VEC3",{5126},False)
            decl=access[a["POSITION"]]
            axes=list(zip(*local))
            need(decl.get("min")==[min(q) for q in axes] and decl.get("max")==[max(q) for q in axes],
                 "incorrect local binary32 POSITION accessor bounds")
            xyz=[add(t,tr) for t in local]
            need(all(all(-64<=q<=64 for q in t) for t in xyz),"position outside accepted civic source")
            normal=attr(a["NORMAL"],"VEC3",{5126},False)
            need(len(normal)==len(xyz) and all(.9<=math.hypot(*q)<=1.1 for q in normal),"non-unit normal")
            default_color,texture,double=materials[p["material"]]
            if "COLOR_0" in a:
                shape=access[a["COLOR_0"]]["type"]
                need(shape in ("VEC3","VEC4"),"unsupported vertex tint size")
                vc=attr(a["COLOR_0"],shape,{5121,5123,5126},True)
                need(len(vc)==len(xyz) and all(all(0<=q<=1 for q in row) and (len(row)==3 or row[3]==1) for row in vc),
                     "invalid tint or vertex alpha")
                tint=[tuple(u*v for u,v in zip(default_color,c)) for c in vc]
            else:
                tint=[default_color]*len(xyz)
            has_uv="TEXCOORD_0" in a
            need(has_uv==(texture is not None),"mismatched canonical albedo texture/UV")
            uv=attr(a["TEXCOORD_0"],"VEC2",{5126,5121,5123},True) if has_uv else [(0,0)]*len(xyz)
            need(len(uv)==len(xyz),"mismatched UV count")
            seq=[q[0] for q in attr(p["indices"],"SCALAR",{5123,5125,5121},False)] if "indices" in p else list(range(len(xyz)))
            need(len(seq)%3==0 and min(seq)>=0 and max(seq)<len(xyz),"indices out of range")
            parts.append(Part(xyz,normal,tint,uv,seq,texture,double,n["name"]))
            need(len(parts)<=64,"too many primitives")
    need(parts,"empty scene")
    pts=[xyz for q in parts for xyz in q.xyz]
    box=([fmt(min(t)) for t in zip(*pts)],[fmt(max(t)) for t in zip(*pts)])
    info={"glb_bytes":len(raw),"triangles":sum(len(p.indices)//3 for p in parts),
          "vertex_records":len(pts),"source_draw_primitives":len(parts),"material_records":len(mats),
          "decoded_texture_count":len(images),"embedded_texture_bytes":sum(i[3] for i in images),
          "modeled_rgba8_mip_bytes":sum(mip_bytes(i[0],i[1]) for i in images),
          "texture_sha256":[i[-1] for i in images],
          "decoded_albedo_texture_sha256":[sha(i[2]) for i in images],
          "material_policy_sha256":sha(canonical({"materials":d["materials"],"textures":d.get("textures",[]),
                                                  "samplers":d.get("samplers",[])})),"actual_bounds_m":box}
    return parts,info


def camera(kind,view):
    idx=VIEWS.index(view); center=CAMERA_CENTER[kind]
    if view=="entry":
        center=(0,1.85,center[2])
    return center,CAMERA_WIDTH[kind][idx],VIEW_DIRECTION[idx]


def render(parts,cfg):
    ctr,width,d=cfg
    d=unit(d); right=unit(cross((0,1,0),d)); up=unit(cross(d,right)); light=unit(LIGHT_VECTOR)
    scale=W/width
    pixels=bytearray(BG*(W*H))
    albedo=bytearray(3*W*H); mask=bytearray(W*H)
    texture=bytearray(W*H)
    depth=[-math.inf]*(W*H)
    for item in parts:
        has=item.texture is not None
        if has:
            tw,th,pix,_,_=item.texture
        proj=[]
        for p in item.xyz:
            p=delta(p,ctr); proj.append((W/2+scale*dot(p,right),H/2-scale*dot(p,up),dot(p,d)))
        lum=[dot(n,light) for n in item.normal]
        for off in range(0,len(item.indices),3):
            i,j,k=item.indices[off:off+3]
            a,b,c=proj[i],proj[j],proj[k]
            sn=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
            if abs(sn)<1e-10 or (not item.double and sn>0):
                continue
            xmin=max(0,math.ceil(min(a[0],b[0],c[0])-.5))
            xmax=min(W-1,math.floor(max(a[0],b[0],c[0])-.5))
            ymin=max(0,math.ceil(min(a[1],b[1],c[1])-.5))
            ymax=min(H-1,math.floor(max(a[1],b[1],c[1])-.5))
            if xmin>xmax or ymin>ymax:
                continue
            ir=1/sn; m=(b[1]-c[1])*ir; n=(c[0]-b[0])*ir
            p=(c[1]-a[1])*ir; q=(a[0]-c[0])*ir
            ca,cb,cc=item.tint[i],item.tint[j],item.tint[k]
            if has:
                ua,ub,uc=item.uv[i],item.uv[j],item.uv[k]
            for y in range(ymin,ymax+1):
                dy=y+.5-c[1]; row=y*W
                for x in range(xmin,xmax+1):
                    dx=x+.5-c[0]
                    wa=m*dx+n*dy; wb=p*dx+q*dy; wc=1-wa-wb
                    if min(wa,wb,wc)<-1e-9:
                        continue
                    ii=row+x; z=wa*a[2]+wb*b[2]+wc*c[2]
                    if z<=depth[ii]+1e-9:
                        continue
                    depth[ii]=z; mask[ii]=1; texture[ii]=int(has)
                    al=[wa*ca[v]+wb*cb[v]+wc*cc[v] for v in range(3)]
                    if has:
                        u=max(0,min(tw-1,int(tw*(wa*ua[0]+wb*ub[0]+wc*uc[0]))))
                        v=max(0,min(th-1,int(th*(wa*ua[1]+wb*ub[1]+wc*uc[1]))))
                        ti=3*(v*tw+u)
                        al=[x*SRGB_TO_LINEAR[pix[ti+j]] for j,x in enumerate(al)]
                    direct=(wa*lum[i]+wb*lum[j]+wc*lum[k])*(-1 if sn>0 else 1)
                    shade=.64+.36*max(0.,direct)
                    for k0,col in enumerate(al):
                        albedo[3*ii+k0]=color8(col)
                        pixels[3*ii+k0]=color8(col*shade)
    covered=[i for i,x in enumerate(mask) if x]
    need(len(covered)>400,"camera failed to see accepted geometry")
    bbox=[min(i%W for i in covered),min(i//W for i in covered),
          max(i%W for i in covered),max(i//W for i in covered)]
    mean=[fmt(sum(albedo[3*i+k] for i in covered)/len(covered)) for k in range(3)]
    return {"pixels":bytes(pixels),"albedo":bytes(albedo),"mask":bytes(mask),"metadata":{
        "camera_center_width_direction":[list(ctr),width,list(cfg[2])],
        "foreground_pixels":len(covered),"projected_bbox_xyxy":bbox,
        "embedded_enamel_pixels":sum(texture),"foreground_albedo_mean_rgb":mean,
        "mask_sha256":sha(mask),"albedo_sha256":sha(albedo),"lit_raster_sha256":sha(pixels)}}


def pair_metrics(a,b):
    both=[i for i in range(W*H) if a["mask"][i] and b["mask"][i]]
    union=sum(x or y for x,y in zip(a["mask"],b["mask"]))
    return {"mask_iou":fmt(len(both)/union),"mean_abs_rgb_delta_shared_pixels":
            fmt(sum(abs(a["albedo"][3*i+k]-b["albedo"][3*i+k]) for i in both for k in range(3))/(len(both)*3))
            if both else None,
            "near_only_pixels":sum(a["mask"])-len(both),"far_only_pixels":sum(b["mask"])-len(both)}


def result(key,raw,check_identity):
    rev,relative,blob,expect,tris,draws=SOURCE[key]
    if check_identity:
        need(git(raw)==blob and sha(raw)==expect,"immutable Git/SHA mismatch: "+key)
    pieces,model=mesh(raw)
    if check_identity:
        need(model["triangles"]==tris and model["source_draw_primitives"]==draws,"wrong visible budget: "+key)
    kind=key.split(".")[0]
    views={k:render(pieces,camera(kind,k)) for k in VIEWS}
    if check_identity:
        for k,v in views.items():
            a,b,c,d=v["metadata"]["projected_bbox_xyxy"]
            need(k=="entry" or 1<=a<c<=W-2 and 1<=b<d<=H-2,"wide reference cropped: "+key+"."+k)
        if kind=="clinic":
            need(views["entry"]["metadata"]["embedded_enamel_pixels"]>40,"embedded clinic enamel not actually rendered")
    return model,views


BUDGET=("glb_bytes","triangles","vertex_records","source_draw_primitives",
        "material_records","decoded_texture_count","embedded_texture_bytes","modeled_rgba8_mip_bytes")


def disposition(key,actual,current,model,views):
    issues=[]
    for cost in BUDGET:
        if actual[cost]>model[cost]:
            issues.append("budget "+cost)
    if actual["actual_bounds_m"]!=model["actual_bounds_m"]:
        issues.append("compound local bounds")
    if actual["material_policy_sha256"]!=model["material_policy_sha256"]:
        issues.append("material and sampler contract")
    if actual["decoded_albedo_texture_sha256"]!=model["decoded_albedo_texture_sha256"]:
        issues.append("decoded albedo texture contract")
    report={}
    for view in VIEWS:
        a,b=current[view],views[view]
        m=pair_metrics(a,b)
        for k,tag in (("mask_sha256","silhouette"),("albedo_sha256","canonical albedo"),("lit_raster_sha256","lit composition")):
            if a["metadata"][k]!=b["metadata"][k]:
                issues.append(view+" "+tag)
        report[view]=m
    return {"scope":"fixed canonical views; not a native runtime, accessibility, performance, or placement test",
            "key":key,"accepted_visual_equivalent":not issues,"issues":issues,"view_comparison":report}


# Compact bitmap labels keep the visual sheet self-contained: no font dependency.
GLYPHS={
"A":[14,17,17,31,17,17,17],"B":[30,17,17,30,17,17,30],"C":[14,17,16,16,16,17,14],
"D":[30,17,17,17,17,17,30],"E":[31,16,16,30,16,16,31],"F":[31,16,16,30,16,16,16],
"G":[14,17,16,23,17,17,15],"H":[17,17,17,31,17,17,17],"I":[14,4,4,4,4,4,14],
"J":[7,2,2,2,18,18,12],"K":[17,18,20,24,20,18,17],"L":[16,16,16,16,16,16,31],
"M":[17,27,21,21,17,17,17],"N":[17,25,25,21,19,19,17],"O":[14,17,17,17,17,17,14],
"P":[30,17,17,30,16,16,16],"Q":[14,17,17,17,21,18,13],"R":[30,17,17,30,20,18,17],
"S":[15,16,16,14,1,1,30],"T":[31,4,4,4,4,4,4],"U":[17,17,17,17,17,17,14],
"V":[17,17,17,17,17,10,4],"W":[17,17,17,21,21,21,10],"X":[17,17,10,4,10,17,17],
"Y":[17,17,10,4,4,4,4],"Z":[31,1,2,4,8,16,31],"0":[14,17,19,21,25,17,14],
"1":[4,12,4,4,4,4,14],"2":[14,17,1,2,4,8,31],"3":[30,1,1,14,1,1,30],
"4":[2,6,10,18,31,2,2],"5":[31,16,16,30,1,1,30],"6":[14,16,16,30,17,17,14],
"7":[31,1,2,4,8,8,8],"8":[14,17,17,14,17,17,14],"9":[14,17,17,15,1,1,14],
"-":[0,0,0,31,0,0,0],"/":[1,1,2,4,8,16,16]," ":[0]*7,":":[0,4,4,0,4,4,0],
".":[0,0,0,0,0,4,4]}


def contact(results):
    pad=14; tile=W+8; start=66; row=H+54
    width=2*pad+8*tile-8; height=start+3*row+15
    dark=(14,24,33)
    out=bytearray(dark*(width*height))
    def fill(x,y,w,h,c):
        for v in range(y,y+h):
            st=3*(v*width+x);out[st:st+3*w]=bytes(c*w)
    def write(x,y,label,c,s=2):
        for ch in label:
            for j,n in enumerate(GLYPHS[ch]):
                for k in range(5):
                    if n&(16>>k):
                        fill(x+k*s,y+j*s,s,s,c)
            x+=6*s
    pale=(231,235,233); dim=(143,164,176); accent=(133,212,187)
    write(pad,10,"OROM  /  CIVIC ASSET VISUAL REFERENCE",pale,3)
    write(pad,43,"LR-097   STATIC DESKTOP SOURCE QA   NOT DEVICE OR NATIVE ACCEPTANCE",dim,2)
    for j,kind in enumerate(ASSETS):
        yy=start+j*row
        write(pad,yy,kind.upper(),accent,2)
        for v,view in enumerate(VIEWS):
            for i,tier in enumerate(("near","far")):
                x=pad+(2*v+i)*tile; z=yy+30
                v0=results[kind+"."+tier][1][view]["pixels"]
                for r in range(H):
                    st=3*((z+r)*width+x);out[st:st+3*W]=v0[3*r*W:3*(r+1)*W]
                fill(x,z+H,W,2,accent if i==0 else (78,100,118))
                label=(view+" "+tier).upper()
                write(x+6,yy+17,label,dim,1)
                detail=str(results[kind+"."+tier][0]["triangles"])+" TRI / "+str(results[kind+"."+tier][0]["source_draw_primitives"])+" DRAWS"
                write(x+6,z+H+7,detail,dim,1)
    return png(width,height,bytes(out))


def references(folder):
    raw={}
    results={}
    refs={}
    for key,(rev,path,blob,expected,_,_) in SOURCE.items():
        f=folder/Path(path).name
        need(not f.is_symlink() and f.is_file(),"exact source file required: "+f.name)
        raw[key]=f.read_bytes()
        m,v=result(key,raw[key],True)
        results[key]=(m,v)
        refs[key]={"commit":rev,"path":"docs/evidence/lr053-rural-assets/asset-pack/lr087/"+path,
                   "git_blob":blob,"sha256":expected,"budget":m,
                   "views":{k:x["metadata"] for k,x in v.items()}}
    pair={kind:{view:pair_metrics(results[kind+".near"][1][view],results[kind+".far"][1][view])
                for view in VIEWS} for kind in ASSETS}
    png_bytes=contact(results)
    declaration={
      "schema":VERSION,
      "static_scope":"Exact three accepted fictional civic source pairs. No site, runtime, collision, navigation, GPU, APK or A35 claim.",
      "pixel_policy":{"width":W,"height":H,"background_srgb":BG,"software_cpu":"opaque triangles; orthographic; stable primitive order and back-face culling; no AA",
                      "material":"GLB linear base color × normalized vertex tint × decoded sRGB embedded PNG at level-zero nearest clamp; reference lambert shade 0.64 ambient + 0.36 directional",
                      "lighting_direction":LIGHT_VECTOR,
                      "limits":"not engine PBR/specular/shadows, hardware mips, texture filtering, camera visibility, draw batching, GPU memory, performance or device output",
                      "candidate":"exact mask, albedo and lit pixel comparators at all four cameras; exact material/sampler and decoded texture contract; no single source budget exceedance; conservative visual-equivalent substitutions only"},
      "composition_holds":{
          "clinic":"Original source pair only; do not use data as a native entrance or later collision/geometry acceptance.",
          "school":"Original far omits desks and parked leaves; use near for occupied/approaching/visible classroom. Native view transitions not exercised.",
          "visitor":"Original far deliberately shades the mouth closed; near before visibility, approach, occupancy or uncertainty. Do not use far facade as a collider."},
      "contact_sheet_sha256":sha(png_bytes),"source_pairs":refs,"descriptive_near_far_deltas_not_acceptance_thresholds":pair}
    return raw,results,declaration,png_bytes


def pack(doc,blob):
    block=json.dumps(doc,sort_keys=True,separators=(",",":")).encode()
    block+=b" "*(-len(block)%4)
    return struct.pack("<4sII",b"glTF",2,28+len(block)+len(blob))+struct.pack("<I4s",len(block),b"JSON")+block+ \
           struct.pack("<I4s",len(blob),b"BIN\0")+blob


def self_tests(raw,base):
    checks={}
    def reject(name,fn):
        try:fn()
        except ValueError:
            checks[name]="rejected"
        else:
            raise ValueError("accepted negative control: "+name)
    def evaluate(key,b):
        m,v=result(key,b,False)
        return disposition(key,m,v,*base[key])
    def jsonchange(key,mutate):
        j,b=decompose(raw[key]); mutate(j)
        return pack(j,b)
    def outcome(name,key,chosen,reason):
        report=evaluate(key,chosen)
        need(not report["accepted_visual_equivalent"] and any(reason in s for s in report["issues"]),
             "missed visual guard "+name+": "+str(report))
        checks[name]=report["issues"]
    key="visitor.near"
    need(evaluate(key,raw[key])["accepted_visual_equivalent"],"same exact input does not pass")
    checks["identical_source_positive_control"]="accepted"
    metal=lambda j:j["materials"][0]["pbrMetallicRoughness"].update(metallicFactor=.5)
    reject("unsupported_material_substitute",lambda:mesh(jsonchange(key,metal)))
    external=lambda j:j["buffers"][0].update(uri="https://invalid.example/never-fetch.bin")
    reject("no_external_fetch",lambda:mesh(jsonchange(key,external)))
    rotated=lambda j:j["nodes"][0].update(rotation=[0,0,0,1])
    reject("unsupported_transform",lambda:mesh(jsonchange(key,rotated)))
    bad_pos=lambda j:j["accessors"][0].update(min=[0,0,0],max=[0,0,0])
    reject("false_position_accessor_extent",lambda:mesh(jsonchange("school.far",bad_pos)))
    tint=lambda j:j["materials"][0]["pbrMetallicRoughness"].update(baseColorFactor=[.04,.08,.85,1])
    outcome("palette_drift",key,jsonchange(key,tint),"canonical albedo")
    rough=lambda j:j["materials"][0]["pbrMetallicRoughness"].update(roughnessFactor=.2)
    outcome("roughness_drift_not_silently_ignored",key,jsonchange(key,rough),"material and sampler contract")
    move=lambda j:j["nodes"][0].update(translation=[.22,0,0])
    outcome("silhouette_shift",key,jsonchange(key,move),"silhouette")
    outcome("far_as_near_is_not_compatible",key,raw["visitor.far"],"canonical albedo")
    outcome("near_as_far_breaks_mobile_draw_limit","visitor.far",raw[key],"budget")
    kc="clinic.near"
    j,b=decompose(raw[kc])
    ix=j["images"][0]["bufferView"]; v=j["bufferViews"][ix]; i=v["byteOffset"]; length=v["byteLength"]
    # Replace only enamel PNG with valid painted pixels. Offset and all mesh
    # attributes remain intact, so gate must see the loss of the real sign.
    painted=png(512,128,bytes((224,38,64))*(512*128))
    altered=b[:i]+painted+b[i+length:]
    altered+=b"\0"*(-len(altered)%4)
    j["buffers"][0]["byteLength"]=len(altered)
    v["byteLength"]=len(painted)
    for ni,q in enumerate(j["bufferViews"]):
        if ni!=ix and q.get("byteOffset",0)>i:q["byteOffset"]+=len(painted)-length
    outcome("valid_embedded_sign_texture_substitute",kc,pack(j,altered),"entry canonical albedo")
    return {"controls":checks,"result":"PASS"}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--inputs",type=Path,required=True,help="temporary directory of six exact GLBs")
    mode=p.add_mutually_exclusive_group()
    mode.add_argument("--emit",type=Path,help="new output folder, only exact anchors")
    mode.add_argument("--selftest",action="store_true")
    mode.add_argument("--candidate",help="one local replacement as clinic.near=/path/asset.glb")
    x=p.parse_args()
    raw,base,doc,sheet=references(x.inputs)
    expect=canonical(doc)
    if x.emit:
        out=x.emit.resolve()
        need(out!=HERE and not out.is_relative_to(x.inputs.resolve()),"must not write into source")
        out.mkdir(parents=True,exist_ok=False)
        for name,data in ((REPLAY,expect),(SHEET,sheet)):
            with (out/name).open("xb") as f:f.write(data)
        print(sha(expect),REPLAY); print(sha(sheet),SHEET)
        return 0
    need((HERE/REPLAY).read_bytes()==expect and (HERE/SHEET).read_bytes()==sheet,"immutable pinned reference replay mismatch")
    if x.selftest:
        print(canonical(self_tests(raw,base)).decode(),end="")
    elif x.candidate:
        key,path=x.candidate.split("=",1)
        need(key in base,"unsupported asset key")
        candidate=Path(path)
        need(candidate.is_file() and not candidate.is_symlink(),"regular local candidate needed")
        actual,views=result(key,candidate.read_bytes(),False)
        report=disposition(key,actual,views,*base[key])
        print(canonical(report).decode(),end="")
        return 0 if report["accepted_visual_equivalent"] else 2
    else:
        print("PASS source pins, all 24 canonical actual-geometry views, independent image bytes, and source budgets")
    return 0


if __name__=="__main__":
    try: sys.exit(main())
    except (ValueError,KeyError,TypeError,OSError,IndexError,struct.error,ArithmeticError,zlib.error) as e:
        print("REFUSED: "+str(e),file=sys.stderr);sys.exit(1)
