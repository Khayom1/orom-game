#!/usr/bin/env python3
"""Read-only consumer of one sealed original Fleet GLB: exact view sharing only."""
from collections import Counter
from copy import deepcopy
from hashlib import sha256
import json
import math
from pathlib import Path
import struct
import sys
import zlib

HERE=Path(__file__).resolve().parent
SHARED=HERE.parent
AUTHOR=SHARED/"orom-lr130-shared-character-rig-v1.1"
PRIOR=SHARED/"orom-lr130-character-lossless-packing"
MAN="03b521b3f30e2ce3652e86a031e991bcda47748855c05d54195bea20980dfb46"
SUM="67f8de9972e2a0242494e4eefc8ffa752a5afad8fbb708d3200ae77e37c86383"
GLB="5947fb4afee1e1613d9be377a5b0b5bcb7f74aeca3d5e82e5f2d575badc0af0e"
PORT="123fa8f103187b8c6e03b537d891d4a87b581fece4611a4d8552ccaa0e667858"
RIG="3741babfd8ec68d2063d46e334944a5b84e87d9c5b56b4e0c352e05fa2b69b99"
PRIOR_MAN="31e7988793c8c93a41a0b1c2ccf2130ad56bf113f7a5f38dab5237c5968b6d1a"
PRIOR_SUM="5c16ba8a355ae5cbcfbda306d9a3eb7066e0eb17f0f07460fd21ac4308e1d0fb"
ROOT={"accessors","asset","bufferViews","buffers","materials","meshes","nodes","scene","scenes","skins"}
FORMAT={5121:"B",5123:"H",5126:"f"}
DIM={"SCALAR":1,"VEC3":3,"VEC4":4,"MAT4":16}

def need(ok,why):
    if not ok:raise ValueError(why)
def sha(b):return sha256(b).hexdigest()
def dump(v):return json.dumps(v,sort_keys=True,ensure_ascii=True,separators=(",",":"),allow_nan=False).encode("ascii")
def pad(n):return (-n)%4
def pair(keys):
    out={}
    for k,v in keys:
        need(k not in out,"duplicate JSON member")
        out[k]=v
    return out
def read(p,digest):
    need(p.resolve()==p and p.is_file() and 0<p.stat().st_size<2_000_000,"bounded explicit sealed path")
    b=p.read_bytes();need(sha(b)==digest,"sealed input mismatch")
    return b
def closure(base,s,m):
    result={}
    for row in read(base/"SHA256SUMS",s).decode("ascii").splitlines():
        d,n=row.split("  ",1);path=Path(n)
        need(not path.is_absolute() and ".." not in path.parts and n not in result,"explicit scoped seal roster")
        result[n]=read(base/path,d)
    need(sha(result["freeze-manifest.json"])==m,"manifest pin mismatch")
    specs=json.loads(result["freeze-manifest.json"])["files"]
    need(set(result)==set(specs)|{"freeze-manifest.json"} and all(k=={"bytes":len(result[n]),"sha256":sha(result[n])}
         for n,k in specs.items()),"not exact sealed closure")
    return result
def source_inputs():
    prior=closure(PRIOR,PRIOR_SUM,PRIOR_MAN)
    authored=closure(AUTHOR,SUM,MAN)
    raw=authored["asset/original_adult_neutral_a.glb"]
    need(sha(raw)==GLB and sha(authored["evidence/portable-replay.json"])==PORT and sha(authored["src/rig-contract.json"])==RIG,
         "wrong exact author GLB, review or rigid reference contract")
    return prior,authored,raw

def pack(doc,raw):
    j=dump(doc);j+=b" "*pad(len(j));b=raw+b"\0"*pad(len(raw))
    return struct.pack("<4sII",b"glTF",2,28+len(j)+len(b))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(b),b"BIN\0")+b

def parse(g):
    need(type(g) is bytes and 28<len(g)<=1_000_000,"bounded embedded GLB")
    tag,rev,n=struct.unpack_from("<4sII",g)
    need((tag,rev,n)==(b"glTF",2,len(g)),"GLB header must match")
    j,kind=struct.unpack_from("<I4s",g,12)
    need(kind==b"JSON" and j%4==0 and 20+j+8<len(g),"bad JSON chunk")
    k,kind=struct.unpack_from("<I4s",g,20+j)
    need(kind==b"BIN\0" and k%4==0 and 28+j+k==len(g),"bad binary chunk")
    root=json.loads(g[20:20+j],object_pairs_hook=pair,parse_constant=lambda _:(_ for _ in ()).throw(ValueError("non-finite JSON")))
    start=28+j;raw=g[start:]
    need(type(root) is dict and set(root)==ROOT and root["asset"]["version"]=="2.0","unreviewed GLB root, animation, texture or codec")
    def walk(x,path=()):
        if type(x) is dict:
            need(not set(x)&{"uri","extensions","extensionsUsed","extensionsRequired","sparse","targets","byteStride"},
                 "unreviewed relocation/texture/sparse/extension semantics")
            need("bufferView" not in x or len(path)==2 and path[0]=="accessors" and type(path[1]) is int,
                 "unknown view relocation index")
            for n,obj in x.items():walk(obj,path+(n,))
        elif type(x) is list:
            for n,obj in enumerate(x):walk(obj,path+(n,))
    walk(root)
    need(type(root["buffers"]) is list and len(root["buffers"])==1 and set(root["buffers"][0])=={"byteLength"},
         "single embedded arena only")
    bn=root["buffers"][0]["byteLength"]
    need(type(bn) is int and 0<bn<=len(raw)<=bn+3 and not any(raw[bn:]),"untracked buffer bytes")
    pos=0; ranges=[]
    for v in root["bufferViews"]:
        need(set(v) in ({"buffer","byteOffset","byteLength"},{"buffer","byteOffset","byteLength","target"}),"unreviewed view metadata")
        o,b=v["byteOffset"],v["byteLength"]
        need(type(o) is int and o%4==0 and type(b) is int and b>0 and type(v["buffer"]) is int and
             v["buffer"]==0 and v.get("target") in (None,34962,34963) and 0<=o<o+b<=bn,"view out of bounds")
        ranges.append((o,o+b))
    for a,b in sorted(ranges):
        need(pos<=a<=pos+3 and not any(raw[pos:a]),"overlap or nonalignment untracked interior")
        pos=b
    need(pos==bn,"unknown embedded tail")
    used=set()
    for row in root["accessors"]:
        need(set(row) in ({"bufferView","componentType","type","count"},{"bufferView","componentType","type","count","min","max"}),
             "unreviewed accessor stride, offsets or sparse shapes")
        i=row["bufferView"];n=row["count"];f=FORMAT.get(row["componentType"]);d=DIM.get(row["type"])
        need(type(i) is int and 0<=i<len(ranges) and type(n) is int and n>0 and f and d and
             len(raw[ranges[i][0]:ranges[i][1]])==n*d*struct.calcsize(f),"invalid logical accessor byte span")
        used.add(i)
    need(used==set(range(len(ranges))),"unreviewed unused view")
    return root,raw[:bn],j

def payload(d,b,i):
    v=d["bufferViews"][i];start=v["byteOffset"]
    metadata={k:x for k,x in v.items() if k not in ("buffer","byteOffset")}
    return metadata,b[start:start+v["byteLength"]]
def accession(d,b,i):
    row=d["accessors"][i]
    return payload(d,b,row["bufferView"])[1]
def unpack(d,b,i):
    x=d["accessors"][i]
    return list(struct.iter_unpack("<"+FORMAT[x["componentType"]]*DIM[x["type"]],accession(d,b,i)))
def normalized(d,b):
    s=deepcopy(d);del s["buffers"],s["bufferViews"]
    for x in s["accessors"]:
        m,v=payload(d,b,x.pop("bufferView"))
        x["referenced_bytes"]=[m,sha(v)]
    return s
def equal(a,b,c,e):
    need(len(a["accessors"])==len(c["accessors"]),"index set altered")
    for x,y in zip(a["accessors"],c["accessors"]):
        need(payload(a,b,x["bufferView"])==payload(c,e,y["bufferView"]),"exact logical payload altered")
    need(normalized(a,b)==normalized(c,e),"logical material/geometry/skin/rig/scene metadata altered")
def compact(g):
    d,b,_=parse(g)
    dm={}
    view_updates={}
    out=bytearray()
    dst=[]
    for i,v in enumerate(d["bufferViews"]):
        tag,raw=payload(d,b,i)
        key=(dump(tag),raw)
        if key not in dm:
            dm[key]=[len(dst),[]]
            out.extend(b"\0"*pad(len(out)));dst.append(v|{"byteOffset":len(out)});out.extend(raw)
        dm[key][1].append(i)
        view_updates[i]=dm[key][0]
    for row in d["accessors"]:row["bufferView"]=view_updates[row["bufferView"]]
    d["bufferViews"]=dst
    d["buffers"][0]["byteLength"]=len(out)
    result=pack(d,bytes(out))
    groups=sorted(((entry[1],len(k[1]),json.loads(k[0]).get("target")) for k,entry in dm.items() if len(entry[1])>1),
                  key=lambda x:x[0])
    return result,groups

def quantities(d,b):
    need(len(d["meshes"])==len(d["skins"])==1 and len(d["nodes"])==32,"singular assembly expected")
    skeleton=d["skins"][0];bn=skeleton["joints"]
    need(len(bn)==len(set(bn))==21,"unique bone topology")
    bind=skeleton["inverseBindMatrices"];matrices=unpack(d,b,bind)
    need(len(matrices)==21 and all(len(m)==16 and all(math.isfinite(q) for q in m) for m in matrices),
         "inverse bind matrix shape")
    vertices=triangles=0
    attr_sizes=Counter()
    skin_views=[]
    for p in d["meshes"][0]["primitives"]:
        ids=p["attributes"]
        need(set(ids)=={"POSITION","NORMAL","JOINTS_0","WEIGHTS_0"} and p["mode"]==4,"exact triangle and skin attributes")
        aa,nn,jj,ww=(unpack(d,b,ids[x]) for x in ("POSITION","NORMAL","JOINTS_0","WEIGHTS_0"))
        idx=unpack(d,b,p["indices"])
        v=len(aa);z=len(idx)
        need(v==len(nn)==len(jj)==len(ww) and z%3==0 and not any(x[0]>=v for x in idx),"exact geometry ranges")
        need(all(abs(sum(x)-1)<1e-6 and min(x)>=0. and all(math.isfinite(zv) for zv in x) for x in ww)
             and all(max(x)<len(bn) and len(x)==4 for x in jj),"normalized in-range skin influences")
        need(all(all(math.isfinite(x) for x in q) for q in aa+nn),"finite surfaces")
        need(0<=p["material"]<len(d["materials"]),"material reference in range")
        vertices+=v;triangles+=z//3
        for name,i in ids.items():attr_sizes[name]+=len(accession(d,b,i))
        skin_views.append([sha(accession(d,b,i)) for i in (ids["JOINTS_0"],ids["WEIGHTS_0"])])
    return {"mesh_count":1,"skinned_primitives":len(d["meshes"][0]["primitives"]),"vertices":vertices,"triangles":triangles,
            "materials":len(d["materials"]),"skin":1,"joints":len(bn),"assembly_nodes":len(d["nodes"]),
            "inverse_bind_bytes":len(accession(d,b,bind)),"inverse_bind_sha256":sha(accession(d,b,bind)),
            "all_joint_index_and_weight_sha256":sha(dump(skin_views)),
            "material_palette_sha256":sha(dump(d["materials"])),"bytes_by_logical_attribute":dict(attr_sizes),
            "animations":0,"embedded_or_external_textures":0}

def mutations(a,b,c,e):
    suite={}
    for name in ("tampered_material","tampered_bone_rest","tampered_position","tampered_weight",
                 "tampered_inverse_bind","tampered_index","unsupported_animation","unsupported_texture",
                 "unknown_relocation","different_target_descriptor","out_of_bounds_view"):
        f=deepcopy(c);bb=bytearray(e)
        p=f["meshes"][0]["primitives"][0]
        q={"tampered_position":p["attributes"]["POSITION"],"tampered_weight":p["attributes"]["WEIGHTS_0"],
           "tampered_inverse_bind":f["skins"][0]["inverseBindMatrices"],"tampered_index":p["indices"]}.get(name)
        if q is not None:bb[f["bufferViews"][f["accessors"][q]["bufferView"]]["byteOffset"]]^=1
        if name=="tampered_material":f["materials"][0]["pbrMetallicRoughness"]["roughnessFactor"]=.1234
        if name=="tampered_bone_rest":
            n=f["skins"][0]["joints"][1];f["nodes"][n]["translation"][1]+=.01
        if name=="unsupported_animation":f["animations"]=[]
        if name=="unsupported_texture":f["textures"]=[]
        if name=="unknown_relocation":f["asset"]["extras"]["alternate"]={"bufferView":1}
        if name=="different_target_descriptor":f["bufferViews"][0]["target"]=34963
        if name=="out_of_bounds_view":f["bufferViews"][0]["byteOffset"]=len(e)
        try:j,x,_=parse(pack(f,bytes(bb)));equal(a,b,j,x)
        except ValueError:suite[name]="held"
        else:raise ValueError("negative not held: "+name)
    return suite

def original_audit():
    _,author,raw=source_inputs()
    alt,groups=compact(raw)
    a,b,j=parse(raw);d,e,q=parse(alt)
    need(pack(a,b)==raw,"source JSON/BIN wrapper not compact deterministic")
    equal(a,b,d,e)
    profile=quantities(a,b)
    need(profile==quantities(d,e) and profile["vertices"]==6956 and profile["triangles"]==11407 and
         profile["skinned_primitives"]==23 and profile["materials"]==23,"source silhouette/rig inventory mismatch")
    need(alt==compact(alt)[0] and groups==[([17,37],256,34962),([18,38],1024,34962),([19,39],720,34963)],
         "unexpectedly changed bounded sharing opportunity")
    capsule=json.loads(author["src/rig-contract.json"])["collision_proxy"]
    need(capsule["data_only"] is True and capsule["radius_m"]==.22 and capsule["total_height_including_caps_m"]==1.66,
         "separate static proxy contract differs")
    sdiff=len(raw)-len(alt)
    report={"schema":"orom.lr130.fleet-final-single-adult-exact-dedup-readonly/1",
      "scope":"sealed adult neutral A, possible in-memory alternate only",
      "source_manifest":MAN,"source_portable_receipt":PORT,"source_glb_sha256":GLB,
      "earlier_synthetic_packer_manifest":PRIOR_MAN,
      "authored_source":{"glb_bytes":len(raw),"json_chunk_bytes":j,"binary_bytes":len(b),"views":len(a["bufferViews"]),
                        "zlib_deflate_9_not_APK_bytes":len(zlib.compress(raw,9))},
      "in_memory_candidate":{"glb_bytes":len(alt),"json_chunk_bytes":q,"binary_bytes":len(e),"views":len(d["bufferViews"]),
                            "zlib_deflate_9_not_APK_bytes":len(zlib.compress(alt,9)),
                            "unpublished_sha256":sha(alt),"durable_asset_written":False},
      "raw_glb_savings_bytes":sdiff,"raw_glb_savings_percent":round(100*sdiff/len(raw),6),
      "exact_duplicate_views":groups,"model":profile,"normalized_logical_sha256":sha(dump(normalized(a,b))),
      "exact_accessor_primitive_palette_and_rig_semantics":True,"every_logical_accessor_preimage_byte_identical":True,
      "rig_contract_sha256":RIG,"collision_contract_is_unchanged_data_only":True,
      "weighing_source_capsule_as_runtime":False,"negative_controls":mutations(a,b,d,e),
      "animation_or_texture_compression_or_quality_claim_past_static_inputs":False,
      "stock_device_physics_godot_apk_ci_published_or_merged":False,
      "recommended_change":"retain_author_master; optional 0.5-percent packaging only, no texture/timing claim"}
    return report,raw,alt
def main():
    need(sys.flags.isolated and sys.dont_write_bytecode,"isolated no-bytecode execution")
    report,raw,_=original_audit()
    need(read(AUTHOR/"asset/original_adult_neutral_a.glb",GLB)==raw,"master changed during source audit")
    print(json.dumps(report,sort_keys=True,indent=2))
if __name__=="__main__":main()

