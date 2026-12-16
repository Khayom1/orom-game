#!/usr/bin/env python3
"""LR-101 exact nursery material-facing repair. Rebuilds one optional near GLB."""
import argparse
from copy import deepcopy
from hashlib import sha1,sha256
import io
import json
import math
from pathlib import Path
import struct

import numpy as np
from PIL import Image

HERE=Path(__file__).resolve().parent
STOCK_COMMIT="2f0d20e7989f784fe4de96360f6ca62eda44be57"
PINS={"nursery_near.glb":"a838c60de8a274ff3897dc96c3ec4264d7f7ba54",
      "nursery_far.glb":"28551cb018108e737262436ff176a11bedb5a3b0"}
SOURCE_SHA={"nursery_near.glb":"3767be447c213925ae675e049b0b1b2cedac07f6242d606b4829b057b24bc78f",
            "nursery_far.glb":"3cff253fd6c4b34584644a030112062479f4fb9d289e6663751243bfbc5d6027"}
NAME="nursery-near-normals-v2.glb"
REPORT="normal-repair-evidence.json"
EPS=1e-4
MIN_FACING=.22
AUDIT_LOCK_SHA="5b8fc5e68126a1409be6bc048ecc4545af34be12b34c62c973233806eb9da5c6"


def require(ok,msg):
    if not ok:raise ValueError(msg)


def gid(data):return sha1(f"blob {len(data)}\0".encode()+data).hexdigest()
def sha(data):return sha256(data).hexdigest()


def parse(data):
    magic,v,n,h,kind=struct.unpack_from("<4sIII4s",data)
    require((magic,v,n,kind)==(b"glTF",2,len(data),b"JSON") and h%4==0,"GLB container")
    spec=json.loads(data[20:20+h])
    length,binary=struct.unpack_from("<I4s",data,20+h)
    body=data[28+h:]
    require(binary==b"BIN\0" and length==len(body)==spec["buffers"][0]["byteLength"],"BIN")
    return spec,body


def pack(spec,body):
    head=json.dumps(spec,separators=(",",":"),allow_nan=False).encode()
    head+=b" "*(-len(head)%4)
    return (struct.pack("<4sIII4s",b"glTF",2,28+len(head)+len(body),len(head),b"JSON")+head+
            struct.pack("<I4s",len(body),b"BIN\0")+body)


def array(spec,body,index):
    a=spec["accessors"][index]; v=spec["bufferViews"][a["bufferView"]]
    ty={5126:"<f4",5121:"u1",5123:"<u2"}[a["componentType"]]
    dims={"VEC2":2,"VEC3":3,"VEC4":4,"SCALAR":1}[a["type"]]
    o=v["byteOffset"]+a.get("byteOffset",0)
    require(v["buffer"]==0 and "byteStride" not in v and "sparse" not in a
            and o+a["count"]*dims*np.dtype(ty).itemsize<=len(body),"accessor")
    return np.frombuffer(body,dtype=ty,count=a["count"]*dims,offset=o).reshape(a["count"],dims)


def one_mesh(spec):
    (node,)=spec["nodes"]; (mesh,)=spec["meshes"]; (prim,)=mesh["primitives"]
    require(set(node) in ({"name","mesh"},{"mesh"}) and spec["scenes"]==[{"nodes":[0]}] and node["mesh"]==0
            and prim["material"]==0 and len(spec["materials"])==1
            and prim.get("mode",4)==4,"single static root material")
    return prim


def nursery(raw):
    spec,body=parse(raw)
    prim=one_mesh(spec); attributes=prim["attributes"]
    require(set(attributes)=={"POSITION","NORMAL","COLOR_0"} and not any(
        k in spec for k in ("images","textures","animations","skins")),"original opaque vertex-color route")
    mat,=spec["materials"]
    require(mat["alphaMode"]=="OPAQUE" and not mat.get("doubleSided",False)
            and not mat.get("normalTexture"),"material route drift")
    pos,n,col=(array(spec,body,attributes[x]) for x in ("POSITION","NORMAL","COLOR_0"))
    ix=array(spec,body,prim["indices"]).reshape(-1,3)
    require(len(pos)==len(n)==len(col) and int(ix.max())<len(pos)
            and np.isfinite(pos).all() and np.isfinite(n).all()
            and np.max(np.abs(np.linalg.norm(n,axis=1)-1))<2e-6,"vertex streams")
    corners=pos[ix].astype(np.float64)
    v=np.cross(corners[:,1]-corners[:,0],corners[:,2]-corners[:,0])
    lengths=np.linalg.norm(v,axis=1)
    require(np.min(lengths)>1e-12,"non-degenerate face")
    face=v/lengths[:,None]
    projection=np.sum(face[:,None,:]*n[ix].astype(np.float64),axis=2)
    return spec,(pos,n,col,ix),face,projection


def repair(source):
    doc,(pos,n,col,ix),faces,proj=nursery(source)
    reversed_mask=proj < -EPS
    affected=np.argwhere(reversed_mask)
    require(len(affected)==194 and int(np.count_nonzero(reversed_mask.any(axis=1)))==151
            and int(np.unique(ix[reversed_mask]).size)==164
            and .09<float(pos[ix[reversed_mask],1].min())<.092 and -.561<float(proj.min())<-.559,
            "expected exact reversed foliage normals absent")
    indices=ix.copy()
    append_pos=[];append_n=[];append_col=[]
    for hit,(face,corner) in enumerate(affected):
        v=int(ix[face,corner])
        face_normal=faces[face]
        initial=n[v].astype(np.float64)
        tangent=initial-float(np.dot(initial,face_normal))*face_normal
        require(float(np.linalg.norm(tangent))>.6,"new correction necessary for antiparallel normals")
        tangent/=np.linalg.norm(tangent)
        corrected=math.sqrt(1-MIN_FACING*MIN_FACING)*tangent+MIN_FACING*face_normal
        append_pos.append(pos[v])
        append_col.append(col[v])
        append_n.append(corrected)
        indices[face,corner]=len(pos)+hit
    streams=[np.concatenate((pos,np.asarray(append_pos,dtype="<f4"))),
             np.concatenate((n,np.asarray(append_n,dtype="<f4"))),
             np.concatenate((col,np.asarray(append_col,dtype="u1"))),indices.astype("<u2",copy=False)]
    out=deepcopy(doc); data=bytearray()
    for i,(v,a) in enumerate(zip(out["bufferViews"],out["accessors"])):
        data.extend(bytes(-len(data)%4)); v["byteOffset"]=len(data)
        r=streams[i].tobytes();v["byteLength"]=len(r);data.extend(r)
        a["count"]=len(streams[i]) if i<3 else int(streams[i].size)
    data.extend(bytes(-len(data)%4));out["buffers"][0]["byteLength"]=len(data)
    # All original paths, material definitions, root transform and bounding
    # declarations remain byte-identical after semantic decoding.
    out["asset"]["generator"]="OROM LR-101 bounded corner normals"
    return pack(out,data)


def validate(old,new,far):
    s,(p,n,c,pidx),af,x=nursery(old)
    t,(q,m,k,qidx),bf,y=nursery(new)
    f,(p_far,n_far,c_far,idx_far),_,fd=nursery(far)
    bad=x < -EPS
    same = q[qidx] == p[pidx]
    same_paint = k[qidx] == c[pidx]
    require(np.all(same) and np.all(same_paint) and np.array_equal(af,bf)
            and len(qidx)==len(pidx)==1468 and len(idx_far)==276,
            "triangle corner, winding, palette, or stock pair changed")
    check_keys=("scenes","nodes","meshes","materials")
    require(all(s[key]==t[key] for key in check_keys) and s["accessors"][0]["min"]==t["accessors"][0]["min"] and
            s["accessors"][0]["max"]==t["accessors"][0]["max"] and s["materials"]==f["materials"],
            "bounds, origin, or material changed")
    require(np.array_equal(m[qidx][~bad],n[pidx][~bad]),"an already valid normal changed")
    require(not np.any(y< -EPS) and np.min(y[bad])>MIN_FACING-2e-7
            and np.max(y[bad])<MIN_FACING+2e-7 and np.count_nonzero(fd<-EPS)==0,
            "edited corners still face the wrong side")
    require(len(q)-len(p)==194 and len(new)<=len(old)+5600
            and len(new)+len(far)<80000,"isolated source budget")
    angle=np.arccos(np.clip(np.sum(n[pidx][bad].astype(np.float64)*m[qidx][bad],axis=1),-1.,1.))*180/math.pi
    return {"old_triangles":len(pidx),"same_transformed_triangle_and_color_corners":int(same.size//3),
            "same_other_normals":int(np.count_nonzero(~bad)),
            "new_triangles":len(qidx),"far_triangles":len(idx_far),
            "old_vertices":len(p),"new_vertices":len(q),"far_vertices":len(p_far),
            "normal_moved_corners":int(np.count_nonzero(bad)),
            "source_backwards_corners":int(np.count_nonzero(x< -EPS)),
            "corrected_backwards_corners":int(np.count_nonzero(y< -EPS)),
            "far_backwards_beyond_tolerance":int(np.count_nonzero(fd< -EPS)),
            "stock_worst_face_dot":round(float(x.min()),8),"minimum_corrected_dot_on_edited_corners":round(float(y[bad].min()),8),
            "minimum_all_new_corner_dot":round(float(y.min()),8),"maximum_corner_rotation_degrees":round(float(angle.max()),5),
            "near_source_bytes":len(old),"near_variant_bytes":len(new),"far_byte_unchanged":len(far)}


def audit_pins(root,lock):
    data=lock.read_bytes()
    require(sha(data)==AUDIT_LOCK_SHA,"exact immutable LR-084 source index")
    paths=[p for d in ("lr071","lr072","lr073") for p in (root/d).rglob("*.glb")]
    paths.append(root/"lr071"/"panj_study_atlas.png")
    paths.extend((root/"lr074").glob("*.png"))
    paths.append(root/"lr074"/"inventory.json")
    index={name:meta for group in json.loads(data)["packages"] for name,meta in group["files"].items()}
    require(len(paths)==88,"audit asset set count")
    for p in paths:
        logical="assets/rural/reference_pack_lr053/"+p.relative_to(root).as_posix()
        mode,blob,sz=index[logical]
        b=p.read_bytes()
        require(mode=="100644" and gid(b)==blob and len(b)==sz,"accepted blob mismatch: "+logical)
    return len(paths)


def audit_atlas(root,legacy_lock):
    pins_ok=audit_pins(root,legacy_lock)
    study=root/"lr071"
    source=(study/"panj_study_atlas.png").read_bytes()
    expectations={"jar_redslip":{5,6},"maize_archleaf":{0,1,2,3,7},"verge_alluvium":{4}}
    report={}
    for key,cells in expectations.items():
        raw=(study/(key+"_near.glb")).read_bytes()
        spec,body=parse(raw); p=one_mesh(spec); m,=spec["materials"]
        at=m["pbrMetallicRoughness"]["baseColorTexture"]
        t=spec["textures"][at["index"]]; pic=spec["images"][t["source"]]
        v=spec["bufferViews"][pic["bufferView"]]
        image=body[v["byteOffset"]:v["byteOffset"]+v["byteLength"]]
        require(image==source and Image.open(io.BytesIO(image)).size==(128,64),"wrong embedded atlas image")
        require(spec["samplers"][t["sampler"]]=={"magFilter":9729,"minFilter":9729,
                                                 "wrapS":33071,"wrapT":33071},"expected tile-clamp route")
        index=p["attributes"]["TEXCOORD_0"]
        require(spec["accessors"][index]["normalized"] is True and at.get("texCoord",0)==0,"bound UV set")
        uv=array(spec,body,index).astype("f8")/65535
        ix=array(spec,body,p["indices"]).reshape(-1,3)
        norm=array(spec,body,p["attributes"]["NORMAL"])
        require(np.isfinite(uv).all() and 0<=uv.min() and uv.max()<=1 and
                np.max(np.abs(np.linalg.norm(norm,axis=1)-1))<2e-6,"UV bounds or normals")
        pixels=uv[ix]*np.array([128,64])
        blocks=np.floor(pixels/32).astype(int)
        d,e=pixels[:,1]-pixels[:,0],pixels[:,2]-pixels[:,0]
        require(not np.any(np.abs(d[:,0]*e[:,1]-d[:,1]*e[:,0])<.001)
                and np.all(blocks==blocks[:,0:1]) and set((blocks[:,0,1]*4+blocks[:,0,0]).tolist())==cells
                and float(np.min(np.minimum(pixels%32,32-pixels%32)))>1.49,
                "degenerate or crossing textured UV")
        spec_far,_=parse((study/(key+"_far.glb")).read_bytes())
        require("TEXCOORD_0" not in one_mesh(spec_far)["attributes"]
                and not any(k in spec_far for k in ("images","textures")),"expected texture-free far")
        report[key]={"bound_sampler_clamp":True,"used_cells":sorted(cells),"uv_triangles":len(ix),
                     "min_cell_border_texels":round(float(np.min(np.minimum(pixels%32,32-pixels%32))),6)}
    paths=[p for label in ("lr071","lr072","lr073") for p in (root/label).rglob("*.glb")]
    require(len(paths)==62,"resolved asset inventory")
    images=0
    for p in paths:
        d,_=parse(p.read_bytes()); images+=int("images" in d)
        require(not any("normalTexture" in m for m in d["materials"]),"Unexpected material tangent target")
    require(images==3,"expected texture-free seasonal/prop forms")
    shader= root/"lr074"
    terrain=json.loads((shader/"inventory.json").read_bytes())
    require(len(terrain["materials"])==8 and terrain["addressing"]=="repeat U/V","separate repeat textures")
    normal_err=0.
    for record in terrain["materials"]:
        require(set(record["maps"])=={"albedo","normal","roughness"},"map channels")
        for kind,k in record["maps"].items():
            b=(shader/k["file"]).read_bytes()
            image=Image.open(io.BytesIO(b))
            require(len(b)==k["bytes"] and sha(b)==k["sha256"] and image.size==(256,256)
                    and image.mode==("L" if kind=="roughness" else "RGB"),"map format or hash")
            if kind=="normal":
                n=np.asarray(image,dtype=np.float64)/127.5-1
                err=float(np.max(np.abs(np.linalg.norm(n,axis=2)-1)))
                require(err<.007 and np.min(n[:,:,2])>0,"invalid external tangent normal")
                normal_err=max(normal_err,err)
    return {"atlas_sha256":sha(source),"audit_immutable_git_blobs":pins_ok,"audit_lock_sha256":AUDIT_LOCK_SHA,"three_exact_textured_near_assets":report,
            "audited_glbs_lr071_073":len(paths),"glbs_with_embedded_images":images,
            "asset_normal_texture_binding_absent_by_design":True,
            "terrain_lr074_separate_repeat_maps":24,
            "terrain_lr074_normal_max_length_err":round(normal_err,8),
            "scope":"actual asset bytes; no runtime material settings; LR-075 gallery not used as truth"}


def negative_tests(before,corrected,far):
    failures=[]
    def refuse(label,probe):
        try:probe()
        except (ValueError,IndexError):failures.append(label)
        else:raise ValueError("negative unexpectedly accepted: "+label)

    s,d=parse(corrected)
    def raw(b):
        return pack(s,b)
    refuse("stock_normals_substituted",lambda:validate(before,before,far))
    refuse("near_as_far",lambda:validate(before,corrected,before))
    a=bytearray(d);a[0]^=1
    refuse("geometry_position_bit_changed",lambda:validate(before,raw(a),far))
    a=bytearray(d); a[s["bufferViews"][2]["byteOffset"]+2]^=1
    refuse("authored_vertex_color_bit_changed",lambda:validate(before,raw(a),far))
    spec,b=parse(corrected);spec["materials"][0]["doubleSided"]=True
    refuse("double_sided_material_masks_wrong_normals",lambda:validate(before,pack(spec,b),far))
    refuse("length_truncated",lambda:validate(before,corrected[:-4],far))
    return failures


def main():
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument("--stock",type=Path,required=True)
    a.add_argument("--asset-root",type=Path,required=True)
    a.add_argument("--legacy-lock",type=Path,required=True)
    a.add_argument("--emit",type=Path)
    p=a.parse_args()
    raw={k:(p.stock/k).read_bytes() for k in PINS}
    require({k:gid(v) for k,v in raw.items()}==PINS and {k:sha(v) for k,v in raw.items()}==SOURCE_SHA,
            "immutable accepted source")
    old,far=(raw[k] for k in ("nursery_near.glb","nursery_far.glb"))
    candidate=repair(old)
    result={"stock_commit":STOCK_COMMIT,"stock_git_blobs":PINS,"stock_sha256":SOURCE_SHA,
            "optional_near_sha256":sha(candidate),"material_uv_audit":audit_atlas(p.asset_root,p.legacy_lock),
            "normal_repair":validate(old,candidate,far),
            "negative_controls":negative_tests(old,candidate,far),
            "scope":"source material facing only; no runtime, APK, device or replacement of accepted originals"}
    output={NAME:candidate,REPORT:(json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2)+"\n").encode()}
    if p.emit:
        require(not p.emit.resolve().is_relative_to(p.stock.resolve()),"source stays immutable")
        p.emit.mkdir(parents=True,exist_ok=False)
        for name,d in output.items():
            with (p.emit/name).open("xb") as f:f.write(d)
    else:
        for name,d in output.items():require((HERE/name).read_bytes()==d,"exact replay mismatch "+name)
    print(output[REPORT].decode(),end="")


if __name__=="__main__":
    main()
