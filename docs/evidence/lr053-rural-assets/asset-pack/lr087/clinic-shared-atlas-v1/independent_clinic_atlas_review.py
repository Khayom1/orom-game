#!/usr/bin/env python3
"""Independent exact Suman graph/payload, UV, mip and local asset path verification."""
import argparse
from copy import deepcopy
from hashlib import sha1,sha256
from io import BytesIO
import json
from pathlib import Path
import struct

import numpy as np
from PIL import Image

PINS={
    "suman_near.glb":("d94e91827ba48ada3b057d30407c560b3ddd0db8","95d69f9bb6878f48302cffa07f92447814d78e5c4aea8e2f3d463e02433f4732"),
    "suman_far.glb":("7cb6652730ded69db92c6fb92db1df0293fbf9af","d953a4da3cdc0dfc36dd0dfb60f99db21bfa165b397edbbca5b64833844f0a58"),
}
CORE={
    "suman_far.gltf":"c5d203210ce4378677c590adebf1f5a4331f78530aeaf8fb70d6a74ad575d84d",
    "suman_near.gltf":"3bbb674f8d2b894cc4402e4bf52d464da302adc243c7700e5e27b0f0496e2b6d",
    "suman_far.bin":"da17c7b56616b2fb6fe9804ab86f542ed5fd01b038a32012a3b7c2a8b46b1799",
    "suman_near.bin":"0aa05129e09cc948c1604c13476d356574b57bfd41756fd00612dd8f9a986139",
    "suman-enamel.png":"c9b8826190bda76e7be976c60594a82d48e54fdbbcb9138e46edc5f02fd38ea8",
}
MIP_SHA="a9005cc8d1b48fb5d7909fb1d37fcd7b202b37b81ae44dcbe9e7ae505aaa3595"
README_SHA="115fbb0b3104348ed22edd4a0cc22694806786317c6739d1535e10b8cbb5d90e"
PORCH_SHA="29f45094321b2904c72d845056cba45edc63330e1f3d996c7cd2c7b870984fa3"
PORCH_BLOB="07e767af4e3d5867b106c7825fcfcba348852d5a"
SAMPLER={"magFilter":9728,"minFilter":9987,"wrapS":33071,"wrapT":33071}


def need(ok,issue):
    if not ok:raise ValueError(issue)


def digest(raw):return sha256(raw).hexdigest()
def git_blob(raw):return sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()


def load(root,n):
    p=root/n
    need(n==Path(n).name and root.resolve()==root and not p.is_symlink() and
         p.is_file() and p.resolve().parent==root,"noncanonical incoming path")
    return p.read_bytes()


def glb(raw):
    prefix=struct.unpack_from("<4sIII4s",raw)
    magic,v,sz,n,tag=prefix
    need((magic,v,sz,tag)==(b"glTF",2,len(raw),b"JSON") and n%4==0,"GLB JSON")
    sz,tag=struct.unpack_from("<I4s",raw,20+n)
    need(tag==b"BIN\0" and sz+28+n==len(raw),"GLB binary")
    return json.loads(raw[20:20+n]),raw[28+n:]


def reverse(d,geom,texture,tier):
    # This reconstructs original GLB bytes using only the two selected
    # assets plus their common PNG, not the old JSON chunk or BIN template.
    need(d["images"]==[{"uri":"suman-enamel.png"}] and
         d["buffers"]==[{"byteLength":len(geom),"uri":f"suman_{tier}.bin"}],
         "incoming path changed; exact local sibling basenames only")
    v=deepcopy(d)
    v["images"]=[{"bufferView":len(v["bufferViews"]),"mimeType":"image/png"}]
    v["bufferViews"].append({"buffer":0,"byteOffset":len(geom),"byteLength":len(texture)})
    v["buffers"]=[{"byteLength":len(geom)+len(texture)}]
    p=json.dumps(v,separators=(",",":"),ensure_ascii=False).encode()
    p+=b" "*(-len(p)%4)
    raw=struct.pack("<4sIII4s",b"glTF",2,28+len(p)+len(geom)+len(texture),len(p),b"JSON")+p
    raw+=struct.pack("<I4s",len(geom)+len(texture),b"BIN\0")+geom+texture
    return raw,v


def uv_and_material(doc,bin_,tier):
    def access(i):
        a=doc["accessors"][i]
        x=doc["bufferViews"][a["bufferView"]]
        n={"VEC2":2,"VEC3":3,"VEC4":4,"SCALAR":1}[a["type"]]
        dt={5126:np.dtype("<f4"),5123:np.dtype("<u2"),5121:np.dtype("u1")}[a["componentType"]]
        at=x["byteOffset"]+a.get("byteOffset",0)
        need(x["buffer"]==0 and "byteStride" not in x and
             at+a["count"]*n*dt.itemsize<=len(bin_),"accessor range")
        return np.frombuffer(bin_,dtype=dt,count=n*a["count"],offset=at).reshape(-1,n)
    (mesh,)=doc["meshes"]
    need(doc["scenes"]==[{"nodes":[0]}] and doc["nodes"]==[{"name":"Suman_"+tier,"mesh":0}]
         and doc["samplers"]==[SAMPLER] and len(mesh["primitives"])==2,"pose or filtering")
    p,q=mesh["primitives"]
    need("TEXCOORD_0" not in p["attributes"] and "COLOR_0" in p["attributes"] and
         "TEXCOORD_0" in q["attributes"],"wrong sign UV stream")
    mats=doc["materials"]
    bt=mats[q["material"]]["pbrMetallicRoughness"]["baseColorTexture"]
    t=doc["textures"][bt["index"]]
    need(t=={"source":0,"sampler":0} and bt.get("texCoord",0)==0 and
         not mats[q["material"]].get("normalTexture"),"texture/material binding changed")
    counts=[]
    for r in (p,q):
        v,n=(access(r["attributes"][f]) for f in ("POSITION","NORMAL"))
        ids=access(r["indices"]).ravel().reshape(-1,3)
        need(len(v)==len(n) and np.isfinite(v).all() and int(ids.max())<len(v),"mesh geometry")
        counts.append(len(ids))
    u=access(q["attributes"]["TEXCOORD_0"])
    need(np.min(u)>=0 and np.max(u)<=1 and np.isfinite(u).all(),"sign UV range")
    return {"corners":sum(counts)*3,"triangles":sum(counts),
            "uv_sha256":digest(u.tobytes()),"uv_rows":len(u),"body_payload":len(bin_),
            "material_binding":"opaque baseColorTexture via TEXCOORD_0 and shared sRGB PNG"}


def chain(png):
    img=Image.open(BytesIO(png))
    need(img.mode=="RGB" and img.size==(512,128),"canonical atlas point data")
    pixels=np.asarray(img.convert("RGBA"),dtype=np.uint8)
    need(np.all(pixels[:,:,3]==255),"RGB atlas must upload opaque")
    values=[]
    while True:
        h,w=pixels.shape[:2]
        values.append({"width":w,"height":h,"rgba8_bytes":h*w*4,"sha256":digest(pixels.tobytes())})
        if h==w==1:break
        rows=[np.minimum(np.arange(0,h,2)+k,h-1) for k in (0,1)]
        cols=[np.minimum(np.arange(0,w,2)+k,w-1) for k in (0,1)]
        raw=sum(pixels[np.ix_(r,c)].astype(np.uint16) for r in rows for c in cols)
        pixels=((raw+2)//4).astype(np.uint8)
    return values


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stock",type=Path,required=True)
    p.add_argument("--candidate",type=Path,required=True)
    p.add_argument("--contract-sha",required=True)
    p.add_argument("--porch",type=Path,required=True)
    a=p.parse_args()
    raw={n:load(a.candidate,n) for n in CORE}
    need({k:digest(v) for k,v in raw.items()}==CORE,"frozen incoming bytes")
    raw_contract=load(a.candidate,"shared-atlas-contract.json")
    need(digest(raw_contract)==a.contract_sha,"not the current frozen selector")
    c=json.loads(raw_contract)
    docs=load(a.candidate,"README.md")
    need(digest(docs)==README_SHA,"not current frozen handoff")
    porch_raw=a.porch.read_bytes()
    porch=c["fixed_collision_reference"]
    need(porch=={"commit":"04ad5381a6babcd1660f4a0ce921ead7d085ff93","file":"clinic-porch-v2/clinic-proxies-v2.json",
                 "fixed_boxes_in_separate_contract":21,"git_blob":PORCH_BLOB,"sha256":PORCH_SHA}
         and git_blob(porch_raw)==PORCH_BLOB and digest(porch_raw)==PORCH_SHA,"wrong fixed porch ref")
    proxies=json.loads(porch_raw)["proxies"]
    need(len(proxies)==21 and "porch roof" not in {x["tag"] for x in proxies}
         and "porch front fascia" in {x["tag"] for x in proxies},"obsolete collision enabled")
    selection=c["selection"].lower()
    need(all(t in selection for t in ("exact embedded glb visuals only","21-box porch","occupancy",
                                    "do not re-enable","obsolete broad porch collider","defer the site")),
         "not fail-closed visual rollback")
    need(c["source_commit"]=="8e6b7fefacc2710a685c742ac873347f978f840e"
         and c["sampler"]==SAMPLER and c["shared_texture_path"]=="suman-enamel.png",
         "wrong selected asset scope")
    need(c["selected_graphs"]=={t:f"suman_{t}.gltf" for t in ("near","far")}
         and {k:digest(v) for k,v in raw.items()}=={k:v["sha256"] for k,v in c["candidate_exact"].items()},
         "wrong package selection/digest")
    arrays={}
    refused=[]
    originals={}
    for t,expected in (("near",5880),("far",1336)):
        key=f"suman_{t}"
        old=load(a.stock,key+".glb")
        oldj,oldb=glb(old)
        old_pin=PINS[key+".glb"]
        need((git_blob(old),digest(old))==old_pin,"source pin")
        doc=json.loads(raw[key+".gltf"]); geom=raw[key+".bin"]; image=raw["suman-enamel.png"]
        restored,j=reverse(doc,geom,image,t)
        need(restored==old and j==oldj,"not byte-exact source reconstruction")
        originals[t]=old_pin[1]
        offset=oldj["bufferViews"][oldj["images"][0]["bufferView"]]["byteOffset"]
        need(oldb[:offset]==geom and oldb[offset:]==image,"physical channel transfer")
        arrays[t]=uv_and_material(doc,geom,t)
        need(arrays[t]["triangles"]==expected,"triangle count")
        for label,new_uri in (("noncanonical_atlas_name","other.png"),
                              ("wrong_asset_tier",f"suman_{'far' if t=='near' else 'near'}.bin"),
                              ("subfolder_atlas","images/suman-enamel.png"),
                              ("prefixed_atlas","./suman-enamel.png")):
            alternate=deepcopy(doc)
            if label=="wrong_asset_tier":alternate["buffers"][0]["uri"]=new_uri
            else:alternate["images"][0]["uri"]=new_uri
            try:reverse(alternate,geom,image,t)
            except ValueError:refused.append(t+":"+label)
            else:raise ValueError("nonnative path approved")
    mip_raw=load(a.candidate,"mip-evidence.json")
    need(digest(mip_raw)==MIP_SHA==c["mip_reference_sha256"],"wrong mip reference")
    m=json.loads(mip_raw)
    canonical=chain(raw["suman-enamel.png"])
    need(len(canonical)==10 and canonical==[{k:v for k,v in x.items() if k!="level"} for x in m["mip_levels"]],
         "independent mip bytes differ")
    mass=sum(l["rgba8_bytes"] for l in canonical)
    need(mass==349532 and m["one_resident_reference_payload_bytes"]["saved"]==0
         and m["both_resident_reference_payload_bytes"]["saved"]==mass,"wrong residency claim")
    gates=c["activation_hold"].lower()
    need("one texture object" in gates and "native uploader" in gates and "if it duplicates" in gates
         and "do not activate" in gates and "never mix" in c["selection"].lower(),
         "not held for native/visual/duplicate failures")
    print(json.dumps({"root_contract_sha256":digest(raw_contract),
        "fixed_collision_porch_git_blob":PORCH_BLOB,"readme_sha256":README_SHA,"stock_semantic_and_reencoded_file_hashes":originals,"meshes_and_uv_bindings":arrays,
        "source_assets_reconstructed_byte_exact_without_orig_header":True,
        "independent_RGBA8_levels":len(canonical),"each_RGBA8_chain_payload_bytes":mass,
        "two_resident_to_one_reference_bytes":[2*mass,mass],"one_resident_saved_bytes":0,
        "retired_leaf_or_collision_state_change":False,"native_shared_allocation_verified":False,
        "path_refusal_controls":refused,"scope":"exact source/controlled memory witness; no native revision or release approval"},
        indent=2,sort_keys=True))


if __name__=="__main__":
    main()
