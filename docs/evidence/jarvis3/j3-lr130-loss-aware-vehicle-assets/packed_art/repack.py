#!/usr/bin/env python3
"""LR130: lossless GLB packaging for the exact public LR127 v2 wheel-well mesh lock only."""
from __future__ import annotations
import argparse
import base64
from collections import Counter
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import struct
import sys
import tempfile
import zipfile

OWNER="fa0ea686c45de4ea5f77693e38ef92ba97e20064"
BASE_COMMIT="b6a011458cda6d88faa7b4540b2dc9a8e040f846"
BASE_TREE="6e980ce8ddffe1af5834007324ec9c9740115ccf"
MOUNT_SHA="239d16c2e1e03c890e0a5c39f6bcac40f32c679fe396004bdb7d1f1d021593c5"
ART_SHA="221e79bcb614a50713a6397302c5c8c8dece62bdecea93dc0b7ff1a3696634e1"
REVISION="orom.lr130.glb-lossless/1"
GEOMETRY="orom.lr127.vehicle-art/2-swept-opening"
MODELS=frozenset(("opel_astra_g","mercedes_s_class_1999","lada_niva_4x4","toyota_prado_120",
 "vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"))
ROLES=("body_near","body_far","interior_near","wheel_near","wheel_far")
GLTF_URI="data:application/octet-stream;base64,"
MAX_FILE=2_000_000
GLB_JSON=0x4E4F534A
GLB_BIN=0x004E4942

def need(ok,msg):
 if not ok: raise ValueError(msg)
def h(b):
 return sha256(b).hexdigest()
def unique(pairs):
 result={}
 for key,v in pairs:
  need(key not in result,"duplicate JSON member")
  result[key]=v
 return result
def no_constant(bad):
 raise ValueError("nonfinite JSON value "+bad)
def parse(raw):
 need(0<len(raw)<=MAX_FILE,"JSON input size")
 obj=json.loads(raw,object_pairs_hook=unique,parse_constant=no_constant)
 need(isinstance(obj,dict),"JSON object required")
 return obj
def canonical(obj,newline=False,pretty=False):
 return (json.dumps(obj,ensure_ascii=True,sort_keys=True,allow_nan=False,
                     indent=2 if pretty else None,separators=None if pretty else (",",":"))+
         ("\n" if newline else "")).encode("ascii")
def bounded(root,relative,pin=None):
 p=root
 for part in Path(relative).parts:
  need(part not in ("..",".","/") and bool(part),"unsafe source-relative path")
  p=p/part
  need(not p.is_symlink(),"symlink refused in staged input")
 need(p.is_file() and 0<p.stat().st_size<=MAX_FILE,"regular bounded staged input required: "+str(relative))
 b=p.read_bytes()
 if pin is not None: need(h(b)==pin,"source pin mismatch: "+str(relative))
 return b
def intsome(x,minv=0,maxv=MAX_FILE):
 return type(x) is int and minv<=x<=maxv
def scoped_doc(doc,buf):
 need(doc.get("asset",{}).get("version")=="2.0" and
      set(doc)=={"asset","accessors","buffers","bufferViews","materials","meshes","nodes","scene","scenes"},
      "not scoped released mesh document (external/texture/extension/animation data)")
 def walk(o):
  if isinstance(o,dict):
   need(not (set(o)&{"uri","extensions","extensionsUsed","extensionsRequired","animations","skins","targets","weights","sparse"}),
        "external, animated, skin, morph or extension paths unsupported")
   for v in o.values(): walk(v)
  elif isinstance(o,list):
   for v in o: walk(v)
 walk(doc)
 need(doc["buffers"]==[{"byteLength":len(buf)}],"strict single buffer")
 need(doc["scene"]==0 and doc["scenes"]==[{"nodes":[0]}] and len(doc["nodes"])==1 and len(doc["meshes"])==1,
      "one exact scene/root/mesh, no hidden extra graph")
 node=doc["nodes"][0]
 need(set(node)=={"mesh","name"} and node["mesh"]==0 and isinstance(node["name"],str),"static identity node")
 need(set(doc["meshes"][0])=={"primitives","name"},"static known mesh declaration")
 prim=doc["meshes"][0]["primitives"];acc=doc["accessors"];views=doc["bufferViews"]
 need(1<=len(prim)<=3 and len(prim)==len(doc["materials"]) and len(acc)==len(views)==4*len(prim),
      "single indexed mesh with known material surfaces and fixed declaration counts")
 for v in views:
  need(set(v)=={"buffer","byteOffset","byteLength","target"} and v["buffer"]==0 and
       intsome(v["byteOffset"]) and v["byteOffset"]%4==0 and
       intsome(v["byteLength"],1,len(buf)) and v["byteOffset"]+v["byteLength"]<=len(buf) and
       v["target"] in (34962,34963),"bounded inlined view")
 for i,a in enumerate(acc):
  need({"bufferView","componentType","count","type"}<=set(a)<={"bufferView","componentType","count","type","min","max"} and
       a["bufferView"]==i and a["componentType"] in (5126,5123) and intsome(a["count"],1,60000)
       and a["type"] in ("VEC3","VEC4","SCALAR"),"known contiguous accessors")
  c={"VEC3":3,"VEC4":4,"SCALAR":1}[a["type"]]
  w=4 if a["componentType"]==5126 else 2
  need(a["count"]*c*w==views[i]["byteLength"],"accessors use exact authorized buffer bytes")
 tris=0
 used=set()
 for p in prim:
  need(set(p)=={"attributes","indices","material","mode"} and p["mode"]==4
       and set(p["attributes"])=={"POSITION","NORMAL","COLOR_0"},"exact attribute slots, no topology/skin rewrite")
  need(intsome(p["material"],0,len(prim)-1) and intsome(p["indices"],0,len(acc)-1),"bounded role indices")
  ia=p["indices"]; ai=acc[ia]; iv=views[ia]
  need(ai["componentType"]==5123 and ai["type"]=="SCALAR" and ai["count"]%3==0 and iv["target"]==34963,
       "exact indexed triangle representation")
  tris+=ai["count"]//3
  at=p["attributes"]
  for label,typ in (("POSITION","VEC3"),("NORMAL","VEC3"),("COLOR_0","VEC4")):
   x=at[label]
   need(intsome(x,0,len(acc)-1) and acc[x]["type"]==typ and
        acc[x]["componentType"]==5126 and views[x]["target"]==34962,"original precision and format")
   used.add(x)
  cv=acc[at["POSITION"]]["count"]
  need(cv==acc[at["NORMAL"]]["count"]==acc[at["COLOR_0"]]["count"],"paired vertex attributes")
  indices=buf[iv["byteOffset"]:iv["byteOffset"]+iv["byteLength"]]
  need(all(a[0]<cv for a in struct.iter_unpack("<H",indices)),"indexed triangle reference out of vertex bounds")
  used.add(ia)
 need(len(used)==len(acc),"hidden unreferenced accessor")
 return {"source_triangles":tris,"source_surface_count":len(prim)}

def unpack_gltf(raw):
 d=parse(raw)
 a=d.get("buffers")
 need(isinstance(a,list) and len(a)==1 and isinstance(a[0],dict) and
      set(a[0])=={"uri","byteLength"},"one inlined buffer with no private/external data")
 uri=a[0].get("uri")
 need(isinstance(uri,str) and uri.startswith(GLTF_URI),"external URI refused")
 blob=base64.b64decode(uri[len(GLTF_URI):],validate=True)
 need(0<len(blob)<=MAX_FILE and intsome(a[0]["byteLength"],1) and len(blob)==a[0]["byteLength"],"exact decoded binary length")
 need(base64.b64encode(blob).decode("ascii")==uri[len(GLTF_URI):],"noncanonical base64")
 del a[0]["uri"]
 return d,blob,scoped_doc(d,blob)

def encode_glb(d,b):
 j=canonical(d)
 j+=b" "*(-len(j)%4)
 k=b+b"\0"*(-len(b)%4)
 size=12+8+len(j)+8+len(k)
 need(size<=MAX_FILE,"container size bound")
 return struct.pack("<4sII",b"glTF",2,size)+struct.pack("<II",len(j),GLB_JSON)+j+struct.pack("<II",len(k),GLB_BIN)+k

def decode_glb(raw):
 need(32<=len(raw)<=MAX_FILE,"bounded GLB")
 m,version,full=struct.unpack_from("<4sII",raw)
 need(m==b"glTF" and version==2 and full==len(raw),"exact GLB 2.0 header length")
 js,t1=struct.unpack_from("<II",raw,12)
 need(t1==GLB_JSON and js%4==0 and 20+js+8<=len(raw),"expected first aligned JSON chunk")
 rawjson=raw[20:20+js];j=rawjson.rstrip(b" ")
 need(0<=len(rawjson)-len(j)<=3 and j.endswith(b"}"),"JSON padding spaces only")
 doc=parse(j)
 need(j==canonical(doc),"raw sorted JSON and formatting contract")
 bpos=20+js
 sz,t2=struct.unpack_from("<II",raw,bpos)
 need(t2==GLB_BIN and sz%4==0 and bpos+8+sz==len(raw),"expected final aligned BIN chunk")
 need(isinstance(doc.get("buffers"),list) and len(doc["buffers"])==1 and
      isinstance(doc["buffers"][0],dict) and intsome(doc["buffers"][0].get("byteLength"),1,sz),"bounded BIN decoded length")
 real=doc["buffers"][0]["byteLength"]
 b=raw[bpos+8:bpos+8+real];padding=raw[bpos+8+real:]
 need(len(padding)<=3 and padding==b"\0"*len(padding),"BIN padding zero only")
 return doc,b,scoped_doc(doc,b)

def lossless(raw):
 d,b,budget=unpack_gltf(raw)
 glb=encode_glb(d,b)
 e,g,result=decode_glb(glb)
 need(canonical(d)==canonical(e) and b==g and budget==result,"transport round trip changed data")
 return glb,h(b),h(canonical(d)),budget

def zip_size(entries):
 # Measured deterministic ZIP with DEFLATE level 9, same cold variants,
 # no timestamps at time of run, and no untracked directory records.
 from io import BytesIO
 b=BytesIO()
 with zipfile.ZipFile(b,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
  for path,data in sorted(entries.items()):
   info=zipfile.ZipInfo(path,date_time=(1980,1,1,0,0,0))
   info.compress_type=zipfile.ZIP_DEFLATED
   z.writestr(info,data,compress_type=zipfile.ZIP_DEFLATED,compresslevel=9)
 return len(b.getbuffer())

def read_release(source):
 need(source.is_dir() and not source.is_symlink(),"regular source project root")
 mount=parse(bounded(source,"integration-manifest.json",MOUNT_SHA))
 a0=bounded(source,"generated/manifest.json",ART_SHA); a=parse(a0)
 need(mount["art_manifest_path"]=="generated/manifest.json" and mount["stock_authority"] is False and
      mount["device_authority"] is False,"exact sanitized detached authority only")
 need(a["schema"]=="orom.lr127.vehicle-art/1" and a["geometry_revision"]==GEOMETRY and
      set(a["models"])==MODELS and a["axis"]=={"forward":"-Z","right":"+X","up":"+Y"} and
      a["no_engines_bays_or_mechanical_internals"] is True and a["external_textures"]==0,"exact scoped authored art lock")
 p={x["path"]:x["sha256"] for x in mount["files"] if x["role"] in ("art_mesh","art_manifest")}
 need(len(p)==41 and p["generated/manifest.json"]==ART_SHA,"mount binds 40 roles plus lock")
 return a0,a,p

def repack(source,output):
 need(not source.is_symlink() and not output.is_symlink(),"symlink at stage roots refused")
 need(output.name not in ("", ".", ".."),"nonempty output name required")
 source=source.resolve(strict=True)
 output=output.parent.resolve(strict=True)/output.name
 need(not output.exists() and not output.is_symlink() and output.parent.is_dir() and not output.is_relative_to(source),
      "destination must be absent in another directory (original remains immutable)")
 a0,a,authority=read_release(source)
 before={"generated/manifest.json":a0}
 after={}
 roles={}
 for key,model in sorted(a["models"].items()):
  need(set(model["files"])==set(ROLES),"missing/extraneous model roles")
  for role in ROLES:
   d=model["files"][role]
   old=f"generated/{key}/{role}.gltf"
   new=f"generated/{key}/{role}.glb"
   need(d["path"]=="res://"+old and authority.get(old)==d["sha256"],"exact model-role path required")
   raw=bounded(source,old,d["sha256"])
   need(len(raw)==d["bytes"],"source byte count")
   g,binaryasset,jsonasset,budget=lossless(raw)
   need(budget["source_triangles"]==d["triangles"] and budget["source_surface_count"]==d["surfaces"],"source physical geometry budget")
   bsha=h(g)
   roles[f"{key}/{role}"]={"source_sha256":d["sha256"],"packed_sha256":bsha,"source_bytes":len(raw),
                           "packed_bytes":len(g),"decoded_bin_sha256":binaryasset,"document_without_uri_sha256":jsonasset,**budget}
   d.update(path="res://"+new,bytes=len(g),sha256=bsha,source_bytes=len(raw),source_sha256=h(raw))
   before[old]=raw;after[new]=g
 need(set(authority)==set(before) and len(roles)==40,"no out-of-scope or unconverted role")
 a.update(transport_revision=REVISION,source_art_manifest_sha256=ART_SHA,
          source_public_mount_sha256=MOUNT_SHA,source_public_commit=BASE_COMMIT)
 after["generated/manifest.json"]=canonical(a,newline=True,pretty=True)
 old_bytes=sum(r["source_bytes"] for r in roles.values())
 new_bytes=sum(r["packed_bytes"] for r in roles.values())
 receipt={"schema":"orom.lr130.glb-lossless-receipt/1","request_commit":OWNER,"source_public_commit":BASE_COMMIT,
          "source_public_tree":BASE_TREE,"source_public_mount_sha256":MOUNT_SHA,"source_art_manifest_sha256":ART_SHA,
          "packed_art_manifest_sha256":h(after["generated/manifest.json"]),"asset_roles":len(roles),"models":len(MODELS),
          "raw_only_meshes":{"source_bytes":old_bytes,"packed_bytes":new_bytes,"saving_bytes":old_bytes-new_bytes},
          "raw_meshes_plus_manifest":{"source_bytes":sum(map(len,before.values())),"packed_bytes":sum(map(len,after.values()))},
          "zip_deflate9_meshes":{"source_bytes":zip_size({k:v for k,v in before.items() if k.endswith(".gltf")}),
                                "packed_bytes":zip_size({k:v for k,v in after.items() if k.endswith(".glb")})},
          "zip_deflate9_meshes_plus_manifest":{"source_bytes":zip_size(before),"packed_bytes":zip_size(after)},
          "codec":"none; GLB native binary container only","mesh_quantization":False,"mesh_decoder_dependency":False,
          "assets":roles,"runtime_physics_changed":False,"external_resources":False,"graphics_memory_measured":False}
 # Publish only when every role and decoded round trip passed. Temp is in
 # user's isolated output parent, so neither the master nor input caches change.
 with tempfile.TemporaryDirectory(prefix=".lr130-glb-",dir=output.parent) as temp:
  staged=Path(temp)/"pack"
  staged.mkdir()
  for rel,data in after.items():
   p=staged/rel;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data)
  (staged/"art-pack-receipt.json").write_bytes(canonical(receipt,newline=True,pretty=True))
  need(not output.exists() and not output.is_symlink(),"destination was populated during repack")
  os.rename(staged,output)
 return receipt

if __name__=="__main__":
 p=argparse.ArgumentParser(description=__doc__)
 p.add_argument("--source",type=Path,required=True,help="exact freshly staged sanitized LR127 b6a011 project")
 p.add_argument("--output",type=Path,required=True,help="new empty-name project payload (generated/*)")
 x=p.parse_args()
 try:
  q=repack(x.source.absolute(),x.output.absolute())
 except (ValueError,TypeError,KeyError,OSError,AttributeError,struct.error) as e:
  print("HOLD: "+str(e),file=sys.stderr);raise SystemExit(2) from e
 print(q["packed_art_manifest_sha256"],q["raw_only_meshes"],q["zip_deflate9_meshes"])
