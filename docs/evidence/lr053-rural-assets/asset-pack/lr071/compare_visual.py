
"""Exact LR-071 baseline comparison, inventory and software render verification."""
from dataclasses import dataclass
import argparse
import hashlib
import io
import json
import math
from pathlib import Path
import struct

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from build_visual import srgb

BASE="bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c"
PAIRS={
    "maize_archleaf": ("riverside", "maize", "Maize / Ҷуворимакка",
        "a staggered canopy, husked ear and open tassel",
        ("a93563009979390e9dac8208ac11a1273920be95","ab1ef611f37c7477f9edcee5525d8ee9ca87eeb3")),
    "verge_alluvium":("stone","verge","Alluvial verge / Сангҳои канори роҳ",
        "rounded chips staggered behind weathered cobbles",
        ("b8003d731042798abdcfef3af8794a58410abb36","80847267a9d68ee960bd37bce05fbcdf67202aa8")),
    "jar_redslip":("props","pottery","Red-slip jar / Кӯза",
        "a narrow neck, open interior and thumb-loop handle",
        ("0fef595c0c3a0dec532076d491d63c8aac3dcf3e","88ecb99d5e416b602af27d491620fee477f949a2")),
}
ANGLES=(0,60,120,180,240,300)
UP=np.array([0,1,0])
W,H=252,148
FONT=Path("/usr/share/fonts/truetype/dejavu")
BG=(238,232,215)
INK=(46,51,41)

def font(px,kind="Sans"):
    return ImageFont.truetype(str(FONT/f"DejaVu{kind}.ttf"),px)

@dataclass
class Mesh:
    pos:np.ndarray
    normal:np.ndarray
    color:np.ndarray
    index:np.ndarray
    uv:np.ndarray | None
    texture:np.ndarray | None
    double_sided:bool
    size:int
    sha256:str

def read(path, pin=None):
    raw=path.read_bytes()
    git=hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()
    if pin and git!=pin:
        raise ValueError(f"Pinned baseline mismatch: {path}: {git}")
    assert struct.unpack_from("<4sII",raw)==(b"glTF",2,len(raw))
    n,tag=struct.unpack_from("<I4s",raw,12)
    assert tag==b"JSON"
    spec=json.loads(raw[20:20+n])
    m,tag=struct.unpack_from("<I4s",raw,20+n)
    assert tag==b"BIN\0" and len(raw)==28+n+m
    bin=memoryview(raw)[28+n:]
    def view(i):
        v=spec["bufferViews"][i]
        start=v.get("byteOffset",0)
        assert v["buffer"]==0 and start%4==0
        return bin[start:start+v["byteLength"]]
    def acc(i):
        a=spec["accessors"][i]
        size={"VEC4":4,"VEC3":3,"VEC2":2,"SCALAR":1}[a["type"]]
        dtype={5121:np.dtype("u1"),5123:np.dtype("<u2"),5126:np.dtype("<f4")}[a["componentType"]]
        arr=np.frombuffer(view(a["bufferView"]),dtype=dtype,count=a["count"]*size,
                          offset=a.get("byteOffset",0)).reshape(-1,size)
        return arr/np.iinfo(dtype).max if a.get("normalized") else arr
    assert len(spec["meshes"])==len(spec["scenes"])==len(spec["nodes"])==1
    p,=spec["meshes"][0]["primitives"]
    attr=p["attributes"]
    assert p.get("mode",4)==4
    k=acc(p["indices"]).reshape(-1,3)
    v=acc(attr["POSITION"])
    n=acc(attr["NORMAL"])
    c=acc(attr["COLOR_0"])[:,:3]
    uv=acc(attr["TEXCOORD_0"]) if "TEXCOORD_0" in attr else None
    img=None
    if uv is not None:
        assert np.isfinite(uv).all() and np.min(uv)>=0 and np.max(uv)<=1
        assert len(spec["images"])==len(spec["textures"])==1
        image=spec["images"][0]
        assert image["mimeType"]=="image/png" and "uri" not in image
        img=srgb(np.array(Image.open(io.BytesIO(view(image["bufferView"]))).convert("RGB")))
        assert img.shape==(64,128,3)
    assert np.isfinite(v).all() and np.max(k)<len(v) and k.min()>=0
    # Existing baseline has its own tolerances; enforce the new package's rules.
    if pin is None:
        assert np.isfinite(n).all() and np.max(np.abs(np.linalg.norm(n,axis=1)-1))<2e-5
        cross=np.cross(v[k[:,1]]-v[k[:,0]],v[k[:,2]]-v[k[:,0]])
        assert np.linalg.norm(cross,axis=1).min()>1e-8
        assert abs(v[:,1].min())<.001
        assert np.isfinite(c).all() and np.min(c)>=.025 and np.max(c)<=1
    return Mesh(v,n,c,k,uv,img,spec['materials'][p.get('material',0)].get('doubleSided',False),len(raw),hashlib.sha256(raw).hexdigest())

def unit(v):
    return v / np.linalg.norm(v,axis=-1,keepdims=True)

def project(degrees, models):
    theta=math.radians(degrees)
    elev=math.radians(18 if degrees in (0,120,240) else 31)
    eye=np.array([math.sin(theta)*math.cos(elev),math.sin(elev),math.cos(theta)*math.cos(elev)])
    r=unit(np.cross(UP,eye))
    camera=np.column_stack((r,-np.cross(eye,r),eye))
    verts=np.concatenate([m.pos for m in models])@camera
    lo,hi=verts.min(axis=0),verts.max(axis=0)
    scale=min((W-24)/(hi[0]-lo[0]),(H-20)/(hi[1]-lo[1]))
    shift=np.array([W/2,H/2,0])-scale*(lo+hi)/2
    return camera,scale,shift

def render(mesh, cam, scale, shift):
    z=np.full((H,W),-np.inf)
    out=np.zeros((H,W,3))
    p=mesh.pos@cam*scale+shift
    # Camera-relative diffuse light. No auto exposure/contrast, alpha or shadows
    # that could change the silhouette when switching rows.
    sun=unit(np.array([-.58,-.74,.58]))@cam.T
    for idx in mesh.index:
        a,b,c=p[idx]
        ix0,iy0=np.floor(np.minimum.reduce((a,b,c))[:2]).astype(int)
        ix1,iy1=np.ceil(np.maximum.reduce((a,b,c))[:2]).astype(int)+1
        ix0,iy0=max(ix0,0),max(iy0,0)
        ix1,iy1=min(ix1,W),min(iy1,H)
        ys,xs=np.mgrid[iy0:iy1,ix0:ix1]
        x,y=xs+.5-a[0],ys+.5-a[1]
        bx,by=b[:2]-a[:2]
        cx,cy=c[:2]-a[:2]
        det=bx*cy-by*cx
        if abs(det)<1e-7 or (det>=0 and not mesh.double_sided):
            continue
        B=(x*cy-y*cx)/det
        C=(bx*y-by*x)/det
        A=1-B-C
        depth=A*a[2]+B*b[2]+C*c[2]
        ok=(A>=0)&(B>=0)&(C>=0)&(depth>z[iy0:iy1,ix0:ix1])
        if not ok.any():
            continue
        z[iy0:iy1,ix0:ix1][ok]=depth[ok]
        weights=np.stack((A[ok],B[ok],C[ok]),axis=1)
        normals=unit(weights@mesh.normal[idx])
        normals*=np.where(normals@cam[:,2]<0,-1,1)[:,None]
        diffuse=np.maximum(0,normals@sun)
        base=weights@mesh.color[idx]
        if mesh.texture is not None:
            uv=weights@mesh.uv[idx]
            ht,wt,_=mesh.texture.shape
            tex=np.minimum(np.maximum(uv*np.array([wt,ht])-.5,0),np.array([wt-1,ht-1]))
            x0,y0=tex.astype(int).T
            x1,y1=np.minimum(x0+1,wt-1),np.minimum(y0+1,ht-1)
            fx,fy=(tex-np.stack((x0,y0),axis=1)).T
            t1=mesh.texture[y0,x0]*(1-fx[:,None])+mesh.texture[y0,x1]*fx[:,None]
            t2=mesh.texture[y1,x0]*(1-fx[:,None])+mesh.texture[y1,x1]*fx[:,None]
            base*=(t1*(1-fy[:,None])+t2*fy[:,None])
        out[iy0:iy1,ix0:ix1][ok]=base*(.51+.49*diffuse[:,None])
    mask=np.isfinite(z)
    pix=np.full((H,W,3),(230,225,211),dtype=np.uint8)
    pix[mask]=np.rint(np.clip(np.where(out[mask]<=.0031308,out[mask]*12.92,
                                      1.055*out[mask]**(1/2.4)-.055),0,1)*255)
    assert mask.any() and not (mask[0].any() or mask[-1].any() or mask[:,0].any() or mask[:,-1].any())
    return Image.fromarray(pix),mask

def iou(a,b):
    return float((a&b).sum()/(a|b).sum())

def describe(m):
    lo,hi=m.pos.min(axis=0),m.pos.max(axis=0)
    return {"triangles":len(m.index),"vertices":len(m.pos),"bytes":m.size,
            "size_m":[round(x,5) for x in (hi-lo).tolist()],
            "min_y_m":round(float(lo[1]),5),"embedded_atlas":m.texture is not None,
            "sha256":m.sha256}

def sheet(key,models,info,dst):
    label,note=info[2:4]
    width=1100
    image=Image.new("RGB",(width,1135),BG)
    d=ImageDraw.Draw(image)
    d.rectangle((0,0,width,8),fill="#687050")
    d.text((20,19),"OROM  /  PANJ VISUAL STUDIES  /  LR-071",font=font(14,"SansMono"),fill="#4b563b")
    d.text((19,42),label,font=font(32,"Serif"),fill=INK)
    d.text((20,90),note,font=font(14),fill=INK)
    for j,head in enumerate(("01  #64 | NEAR","02  STUDY | NEAR","03  #64 | FAR","04  STUDY | FAR")):
        d.text((54+j*259,121),head,font=font(13,"SansMono"),fill=INK)
    scores=[]
    for i,angle in enumerate(ANGLES):
        camera,scale,shift=project(angle,models)
        renders=[render(m,camera,scale,shift) for m in models]
        yy=144+i*(H+10)
        d.text((12,yy+65),f"{angle:03}°",font=font(12,"SansMono"),fill=INK)
        for j,(img,mask) in enumerate(renders):
            image.paste(img,(54+j*259,yy))
        n0,n1,f0,f1=[pair[1] for pair in renders]
        scores.append({"azimuth":angle,"same_frame_px_per_meter":round(scale,3),
                       "baseline_lod_iou":round(iou(n0,f0),4),
                       "candidate_lod_iou":round(iou(n1,f1),4),
                       "change_near_iou":round(iou(n0,n1),4),
                       "change_far_iou":round(iou(f0,f1),4)})
    d.text((20,1100),"Same orthographic frame within each row. Alternating elevation: 18° / 31°. Static software render, not engine capture.",
           font=font(12),fill=INK)
    image.save(dst/f"{key}_six_views.png",optimize=True)
    return scores

def main(pack,base,dst):
    dst.mkdir(parents=True,exist_ok=True)
    document={"frozen_base":BASE,"angles_degrees":list(ANGLES),"studies":{}}
    for key,info in PAIRS.items():
        folder,stem,_,_,(near,far)=info
        def old(lod,pin):
            name=f"{stem}_{lod}.glb"
            path=base/folder/name if (base/folder/name).is_file() else base/name
            return read(path,pin)
        models=[old("near",near),read(pack/f"{key}_near.glb"),
                old("far",far),read(pack/f"{key}_far.glb")]
        baseline_near,c_near,baseline_far,c_far=models
        assert c_near.uv is not None and c_far.uv is None
        assert len(c_far.index)<=.45*len(c_near.index) and c_far.size<c_near.size
        assert np.max(np.abs(np.ptp(c_far.pos,axis=0)-np.ptp(c_near.pos,axis=0)))<.15
        assert c_near.size<64_000 and c_far.size<20_000
        scores=sheet(key,models,info,dst)
        peak=min(v["candidate_lod_iou"] for v in scores)
        print(key, [len(x.index) for x in models], peak)
        assert peak>=.72, (key,peak)
        document["studies"][key]={"baseline_path":f"lr061/{folder}/{stem}",
            "baseline_blob_sha":{"near":near,"far":far},"baseline_near":describe(baseline_near),
            "baseline_far":describe(baseline_far),"candidate_near":describe(c_near),
            "candidate_far":describe(c_far),"six_views":scores}
    (dst/"inventory.json").write_text(json.dumps(document,indent=2)+"\n")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("pack",type=Path)
    p.add_argument("baseline",type=Path)
    p.add_argument("output",type=Path)
    a=p.parse_args()
    main(a.pack,a.baseline,a.output)

