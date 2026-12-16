"""LR130 predeclared content and reporting contract. No owner numeric tolerance was supplied."""
from __future__ import annotations
import base64
from hashlib import sha256
import json
from pathlib import Path
import re
import struct

ENGINE_SHA="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ENGINE_ID="4.6.3.stable.official.7d41c59c4"
BASE_RELEASE="b6a011458cda6d88faa7b4540b2dc9a8e040f846"
BASE_ART_SHA="221e79bcb614a50713a6397302c5c8c8dece62bdecea93dc0b7ff1a3696634e1"
BASE_MOUNT_SHA="239d16c2e1e03c890e0a5c39f6bcac40f32c679fe396004bdb7d1f1d021593c5"
ART_SCHEMA="orom.lr127.vehicle-art/1"
PACK_REV="orom.lr130.glb-lossless/1"
GEOMETRY_REV="orom.lr127.vehicle-art/2-swept-opening"
MODELS=frozenset(("opel_astra_g","mercedes_s_class_1999","lada_niva_4x4","toyota_prado_120",
 "vaz_2107","vaz_2110","vaz_2106","daewoo_nexia"))
ROLES=frozenset(("body_near","body_far","interior_near","wheel_near","wheel_far"))
PAIRS=3
FORMAT_URIPREFIX="data:application/octet-stream;base64,"
LIMIT=500_000
PROMOTION_FIELDS=frozenset((
 "stock_installed","device_a35_measured","fps_measured","pixel_readback",
 "gpu_memory_measured","texture_vram_measured","animation_parity_measured","physical_parity_measured",
 "full_runtime_ram_improvement","fully_lossless","compatibility_gate","semantic_geometry_lossless",
))
HASH=re.compile(r"[a-f0-9]{64}")

class Held(ValueError):
    def __init__(self,code,info):
        super().__init__(info)
        self.code=code

def need(ok,reason,info):
    if not ok:
        raise Held(reason,info)

def digest(v):
    return sha256(v).hexdigest()

def json_clean(raw):
    def no_dups(rows):
        out={}
        for k,v in rows:
            need(k not in out,"DUPLICATE_JSON_KEY","duplicate source key "+k)
            out[k]=v
        return out
    def reject(x):
        raise Held("JSON_NONFINITE","need finite metadata; got "+x)
    return json.loads(raw,object_pairs_hook=no_dups,parse_constant=reject)

def canon(v):
    return (json.dumps(v,sort_keys=True,separators=(",",":"),allow_nan=False,ensure_ascii=True)+"\n").encode()

def safe_file(root,rel,limit=LIMIT):
    need(type(rel) is str and re.fullmatch(r"[a-zA-Z0-9_./-]+",rel) and
         all(p not in ("",".","..") for p in rel.split("/")),"ARTIFACT_PATH","unsafe manifest resource "+str(rel))
    f=Path(root)
    for p in rel.split("/"):
        f=f/p
        need(not f.is_symlink(),"ARTIFACT_PATH","symlink pack resource "+rel)
    need(f.is_file() and 0<f.stat().st_size<=limit,"ARTIFACT_SIZE","bounded regular file required "+rel)
    return f.read_bytes()

def exact_geometry_shape(d,blob,binary_format):
    need(d.get("asset",{}).get("version")=="2.0" and len(d.get("buffers",[]))==1 and
         not d.get("images") and not d.get("textures") and not d.get("animations") and not d.get("skins"),
         "AUTHORED_ROLE_SCOPE","one geometry BIN, no texture/animation/skinning in this measured 40-role cohort")
    buf=d["buffers"][0]
    need(type(buf.get("byteLength")) is int and buf["byteLength"]==len(blob),"BINARY_LENGTH",
         "explicit buffer bytes must match unpadded binary length")
    for v in d.get("bufferViews",[]):
        start=v.get("byteOffset",0)
        size=v.get("byteLength")
        need(v.get("buffer")==0 and type(start) is int and type(size) is int and 0<=start<=start+size<=len(blob),
             "VIEW_OUT_OF_RANGE","bufferView points outside actual single binary blob")
    for ext in d.get("extensionsRequired",[]):
        need(type(ext) is str and ext in [],
             "UNKNOWN_RUNTIME_COMPRESSION","this exact lossless lane does not silently admit required "+str(ext))
    return {"logical_json_sha256":digest(canon(d)),"bin_sha256":digest(blob),"bin_bytes":len(blob),
            "exact_semantic_sha256":digest(canon(d)+b"\0"+blob),"format":binary_format}

def gltf_bytes(raw):
    d=json_clean(raw)
    need(type(d) is dict and len(d.get("buffers",[]))==1,"GLTF_BUFFER_SCHEMA","single authored buffer expected")
    b=d["buffers"][0]
    uri=b.pop("uri",None)
    need(type(uri) is str and uri.startswith(FORMAT_URIPREFIX),"NON_EMBEDDED_BASELINE","external/live URI not supported")
    try:
        blob=base64.b64decode(uri[len(FORMAT_URIPREFIX):],validate=True)
    except ValueError as e:
        raise Held("INVALID_BASE64_BUFFER","invalid baseline geometry bytes") from e
    return exact_geometry_shape(d,blob,"gltf")

def glb_bytes(raw):
    need(28<=len(raw)<=LIMIT,"GLB_HEADER","binary package bounded before header parse")
    magic,version,length=struct.unpack_from("<4sII",raw,0)
    need(magic==b"glTF" and version==2 and length==len(raw),"GLB_HEADER","exact GLB v2 length/header mismatch")
    offset=12
    chunks=[]
    while offset<len(raw):
        need(offset+8<=len(raw),"GLB_CHUNK_HEADER","truncated chunk header")
        n,k=struct.unpack_from("<I4s",raw,offset)
        offset+=8
        need(n>0 and n%4==0 and offset+n<=len(raw),"GLB_CHUNK_LENGTH","truncated/misaligned GLB")
        chunks.append((k,raw[offset:offset+n]))
        offset+=n
    need(len(chunks)==2 and chunks[0][0]==b"JSON" and chunks[1][0]==b"BIN\x00","GLB_CHUNK_ORDER",
         "required JSON then BIN and no hidden chunk")
    d=json_clean(chunks[0][1])
    need(type(d) is dict and len(d.get("buffers",[]))==1 and "uri" not in d["buffers"][0],
         "GLB_EXTERNAL_URI","single internal binary without network file dependency")
    b=chunks[1][1]
    actual=d["buffers"][0].get("byteLength")
    need(type(actual) is int and 0<=len(b)-actual<=3 and b[actual:]==b"\x00"*(len(b)-actual),
         "GLB_PADDING","only defined zero BIN padding may differ")
    return exact_geometry_shape(d,b[:actual],"glb")

def package(root,ext,expected_manifest):
    raw=safe_file(root,"generated/manifest.json",300_000)
    need(type(expected_manifest) is str and HASH.fullmatch(expected_manifest) and digest(raw)==expected_manifest,
         "EXACT_ART_MANIFEST","bytes do not match caller's frozen input SHA")
    f=json_clean(raw)
    need(f.get("schema")==ART_SCHEMA and f.get("geometry_revision")==GEOMETRY_REV and
         f.get("external_textures")==0 and f.get("no_engines_bays_or_mechanical_internals") is True and set(f.get("models",{}))==MODELS,
         "ART_MANIFEST_SCOPE","only exact descendant revised untextured eight-car pack")
    if ext=="glb":
        need(f.get("transport_revision")==PACK_REV and f.get("source_art_manifest_sha256")==BASE_ART_SHA and
             f.get("source_public_mount_sha256")==BASE_MOUNT_SHA and f.get("source_public_commit")==BASE_RELEASE,
             "ART_TRANSPORT_REVISION","new GLB transport must name exact immutable source lineage")
    elif ext=="gltf":
        need(expected_manifest==BASE_ART_SHA and not f.get("transport_revision"),"ART_BASE_REVISION","exact original true glTF source only")
    else:
        raise Held("ART_FORMAT","unsupported transport "+ext)
    files={}
    for model,m in sorted(f["models"].items()):
        need(set(m["files"])==ROLES,"ART_ROLE_COVERAGE",model+" lost or substituted role")
        for role,d in sorted(m["files"].items()):
            expected=f"generated/{model}/{role}.{ext}"
            need(d["path"]=="res://"+expected,"ART_ROLE_PATH","path must name its own role and pinned format")
            dat=safe_file(root,expected)
            need(type(d.get("bytes")) is int and len(dat)==d["bytes"] and digest(dat)==d["sha256"],
                 "ART_FILE_CHANGED","resource bytes differ from exact authored manifest "+expected)
            shape=gltf_bytes(dat) if ext=="gltf" else glb_bytes(dat)
            files[model+"/"+role]={"path":expected,"data":dat,"metadata":d,"shape":shape}
    need(len(files)==40,"ART_ROLE_COVERAGE","all forty distinct roles required")
    return f,files,raw

def parity(a,af,b,bf):
    need(set(af)==set(bf) and len(af)==40,"ART_ROLE_COVERAGE","all before/after roles must pair")
    for top in ("units","axis","origin","palette_hex","far_excludes_interior","prototype_only","external_textures"):
        need(a.get(top)==b.get(top),"ASSET_COHORT_CHANGED","unapproved cohort/catalog or palette change "+top)
    for m in MODELS:
        for k,value in a["models"][m].items():
            if k!="files":
                need(value==b["models"][m].get(k),"ART_ROLE_CONTENT_CHANGED",m+"/"+k)
    out={}
    for k,old in sorted(af.items()):
        new=bf[k]
        need(new["metadata"].get("source_bytes")==len(old["data"]) and
             new["metadata"].get("source_sha256")==digest(old["data"]),"ART_SOURCE_REVISION_OF_ROLE","per-role ancestry does not match "+k)
        for key in ("triangles","surfaces","bounds_m"):
            need(old["metadata"][key]==new["metadata"][key],"ASSET_BUDGET_OR_BOUNDS_CHANGED",k+" "+key)
        need(old["shape"]["exact_semantic_sha256"]==new["shape"]["exact_semantic_sha256"],
             "NOT_LOSSLESS_GEOMETRY",k+" glTF logical metadata and embedded byte payload differ")
        out[k]={"semantic_sha256":old["shape"]["exact_semantic_sha256"],"topology_material_buffer_exact":True,
                "triangles":old["metadata"]["triangles"],"surfaces":old["metadata"]["surfaces"],
                "before_bytes":len(old["data"]),"after_bytes":len(new["data"])}
    return out

def promotion_gate(claim,payload):
    need(type(claim) is dict and set(claim)==PROMOTION_FIELDS and
         all(type(v) is bool for v in claim.values()),"PROMOTION_CLAIM_SHAPE","explicit typed claim predicates required")
    for key in ("stock_installed","device_a35_measured","fps_measured","pixel_readback","gpu_memory_measured",
                "texture_vram_measured","animation_parity_measured","physical_parity_measured","full_runtime_ram_improvement"):
        need(claim[key] is False,"UNSUPPORTED_SCOPE_PROMOTION","this headless asset pairing cannot support "+key)
    needed={"fully_lossless":False,
            "compatibility_gate":payload.get("all_40_native_readbacks_equal") is True and payload.get("all_40_semantic_equal") is True,
            "semantic_geometry_lossless":payload.get("all_40_semantic_equal") is True}
    for k,v in needed.items():
        need(claim[k] is v,"UNSUPPORTED_SCOPE_PROMOTION","claim exceeds or contradicts exact measured scope "+k)
    return True
