"""Independent bounds and GLTF primitive inspection of the staged art contract."""
from __future__ import annotations
import base64
import hashlib
import json
import re
from pathlib import Path

MODELS=frozenset(("opel_astra_g","mercedes_s_class_1999","lada_niva_4x4","toyota_prado_120",
                  "vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"))
PARTS=frozenset(("body_near","body_far","interior_near","wheel_near","wheel_far"))
WHEELS=("front_left","front_right","rear_left","rear_right")
CAPS={"near_triangles":6000,"far_triangles":2500,"near_surfaces":12,"far_surfaces":8,
      "model_source_bytes":2_000_000,"all_source_bytes":12_000_000,"external_textures":0}
SAFE=re.compile(r"[a-zA-Z0-9_.\-/]+")

class Held(ValueError):
    pass

def need(ok,label):
    if not ok:
        raise Held(label)

def safe(path):
    need(type(path) is str and SAFE.fullmatch(path) and all(t not in ("",".","..") for t in path.split("/")),
         f"unsafe project-relative path {path!r}")
    return path

def pinned_file(root, rel):
    safe(rel)
    p=root
    for seg in rel.split("/"):
        p=p/seg
        need(not p.is_symlink(),f"symlink artifact {rel}")
    need(p.is_file(),f"missing artifact {rel}")
    return p

def octets(path,maximum):
    need(path.is_file() and not path.is_symlink(),f"nonregular input {path.name}")
    with path.open("rb") as f:
        r=f.read(maximum+1)
    need(0<len(r)<=maximum,f"input size {path.name}")
    return r

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def gltf_stats(data):
    j=json.loads(data)
    need(j.get("asset",{}).get("version")=="2.0","wrong native glTF spec")
    need(not j.get("images") and not j.get("textures"),"textured/remote extras not in untextured art scope")
    binary=[]
    prefix="data:application/octet-stream;base64,"
    for b in j["buffers"]:
        uri=b.get("uri","")
        need(type(uri) is str and uri.startswith(prefix),"external or non-embedded buffer")
        try:
            blob=base64.b64decode(uri[len(prefix):],validate=True)
        except ValueError as e:
            raise Held("invalid embedded buffer") from e
        need(b["byteLength"]==len(blob),"embedded byte length")
        binary.append(blob)
    for b in j["bufferViews"]:
        start=b.get("byteOffset",0)
        size=b.get("byteLength")
        need(type(start) is int and type(size) is int and 0<=start<=start+size<=len(binary[b["buffer"]]),
             "gltf bufferView out of range")
    access=j["accessors"]
    meshes=j["meshes"]
    nodes=j["nodes"]
    def read(i,stack):
        need(i not in stack and type(i) is int and 0<=i<len(nodes),"gltf scene graph cycle or bad index")
        n=nodes[i]
        tri=0
        surf=0
        if "mesh" in n:
            for p in meshes[n["mesh"]]["primitives"]:
                need(p.get("mode",4)==4 and "POSITION" in p["attributes"] and "indices" in p,"strict indexed triangles needed")
                count=access[p["indices"]]["count"]
                vertices=access[p["attributes"]["POSITION"]]["count"]
                need(type(count) is int and 0<count<=500000 and count%3==0 and type(vertices) is int and vertices>0,
                     "invalid triangle indices")
                tri+=count//3
                surf+=1
        for child in n.get("children",[]):
            a,b=read(child,stack|{i});tri+=a;surf+=b
        return tri,surf
    sums=[read(i,set()) for i in j["scenes"][j.get("scene",0)]["nodes"]]
    return sum(t for t,_ in sums),sum(s for _,s in sums)

def assets(root,manifest_file,expected_sha):
    raw=octets(manifest_file,500_000)
    need(digest(raw)==expected_sha,"asset manifest exact SHA mismatch")
    m=json.loads(raw)
    need(m["schema"]=="orom.lr127.vehicle-art/1" and m["external_textures"]==0 and
         m["no_engines_bays_or_mechanical_internals"] is True,"wrong art scope")
    need(set(m["models"])==MODELS,"all eight models required by art budget")
    files={}
    rows={}
    viz={}
    for key,a in m["models"].items():
        need(a["native_physics_approval"] is False and set(a["files"])==PARTS and set(a["wheels"])==set(WHEELS),"art proxy scope")
        parts={}
        for part,p in a["files"].items():
            need(p["path"].startswith("res://"),"art origin")
            rel=safe(p["path"].removeprefix("res://"))
            need(rel.endswith(".gltf") and rel not in files,"distinct staged art paths")
            blob=octets(pinned_file(root,rel),CAPS["model_source_bytes"])
            need(len(blob)==p["bytes"] and digest(blob)==p["sha256"],"art blob changed "+rel)
            tri,surf=gltf_stats(blob)
            need(tri==p["triangles"] and surf==p["surfaces"],"independent geometry count "+rel)
            files[rel]=blob
            parts[part]={"path":rel,"triangles":tri,"surfaces":surf,"bytes":len(blob),"sha256":digest(blob)}
        count=lambda axis,k:sum(parts[role][k]*n for role,n in ((f"body_{axis}",1),(f"wheel_{axis}",4)) +
                                ((("interior_near",1),) if axis=="near" else ()))
        actual={f"{lod}_{k}":count(lod,k) for lod in ("near","far") for k in ("triangles","surfaces")}
        for field,value in actual.items():
            need(value<=CAPS[field],"provisional mobile budget "+key+"/"+field)
        for lod in ("near","far"):
            need(all(actual[f"{lod}_{k}"]==a["visible_budget"][lod][k] for k in ("triangles","surfaces")),"LOD mounted counts disagree")
        need(actual["far_triangles"]<actual["near_triangles"],"far LOD is not reduced")
        need(sum(p["bytes"] for p in parts.values())<=CAPS["model_source_bytes"],"asset model byte cap")
        stem=lambda part:"res://"+parts[part]["path"]
        viz[key]=[{"path":stem("body_near"),"at":[0,-.6,0]},{"path":stem("interior_near"),"at":[0,-.6,0]}]
        for wheel in WHEELS:
            pos=a["wheels"][wheel]["position_m"]
            need(type(pos) is list and len(pos)==3 and all(type(v) in [int,float] and abs(v)<9 for v in pos),"art pivot bounds")
            viz[key].append({"path":stem("wheel_near"),"at":[pos[0],pos[1]-.6,pos[2]]})
        rows[key]={"provisional_budget_pass":True,"model_source_bytes":sum(p["bytes"] for p in parts.values()),
                   "files":parts,**actual}
    need(sum(len(x) for x in files.values())<=CAPS["all_source_bytes"],"fleet unique source byte cap")
    return files,viz,{"scope":"embedded untextured detached glTF; geometry counts, not VRAM or gameplay",
        "manifest_sha256":expected_sha,"budgets":CAPS,"rows":rows,"total_unique_source_bytes":sum(map(len,files.values())),
        "models":len(rows),"gltf_files":len(files),"engine_bay_meshes_expected":False}
