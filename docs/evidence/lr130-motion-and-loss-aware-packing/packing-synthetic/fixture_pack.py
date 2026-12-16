#!/usr/bin/env python3
"""Original synthetic glTF fixture and exact guarded GLB arena packing. No stock assets."""
from collections import Counter
from copy import deepcopy
from hashlib import sha256
from itertools import product
import json
import math
from pathlib import Path
import struct
import sys
import zlib

SCHEMA="orom.lr130.synthetic-character-lossless-fixture/1"
MODES=((4,28,11),(14,16,7),(35,8,4))
PALETTES=(("blue",(0.23,0.42,0.71)),("rust",(0.65,0.28,0.19)),("olive",(0.38,0.51,0.28)),("slate",(0.37,0.43,0.48)))
ROOTS={"asset","scene","scenes","nodes","meshes","skins","animations","materials","textures",
       "images","samplers","accessors","bufferViews","buffers","extras"}
PARTS=(
 ("hips",(0,.88,0),(.24,.19,.13),1),("torso",(0,1.16,0),(.30,.34,.16),2),
 ("head",(0,1.65,0),(.14,.19,.125),3),
 ("left_arm",(-.34,1.11,.005),(.083,.28,.075),4),("right_arm",(.34,1.11,.005),(.083,.28,.075),5),
 ("left_leg",(-.139,.44,.012),(.109,.39,.102),6),("right_leg",(.139,.44,.012),(.109,.39,.102),7),
 ("left_foot",(-.139,.10,.066),(.111,.092,.155),6),("right_foot",(.139,.10,.066),(.111,.092,.155),7),
)
BONES=(
 ("root",None,(0,0,0)),("hips",0,(0,.88,0)),("torso",1,(0,.29,0)),("head",2,(0,.47,0)),
 ("left_arm",2,(-.33,.20,0)),("right_arm",2,(.33,.20,0)),
 ("left_leg",1,(-.139,-.12,0)),("right_leg",1,(.139,-.12,0)),
)

def require(x,s):
    if not x: raise ValueError(s)

def encode(o):
    return json.dumps(o,ensure_ascii=True,sort_keys=True,separators=(",",":"),allow_nan=False).encode("ascii")

def sha(b):return sha256(b).hexdigest()
def pad(n):return (-n)%4
def px_bytes(kind,size=64):
    out=bytearray()
    for y in range(size):
        for x in range(size):
            c=226+((x*7+y*11+(x^y)*3)%29) if kind==0 else 215+((x//4+y//4)%2)*24
            out.extend((c,c,c,255))
    return bytes(out)

def png(kind,size=64):
    def chunk(tag,value):return struct.pack(">I",len(value))+tag+value+struct.pack(">I",zlib.crc32(tag+value))
    rgba=px_bytes(kind,size)
    raw=b"".join(b"\0"+rgba[i*size*4:(i+1)*size*4] for i in range(size))
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",size,size,8,6,0,0,0))+chunk(
        b"IDAT",zlib.compress(raw,level=9))+chunk(b"IEND",b"")

def numerics(typechar,rows):
    return b"".join(struct.pack("<"+typechar*len(row),*row) for row in rows)

def group_mesh(parts,sides,rings,band):
    vs=[];norm=[];uv=[];js=[];ws=[];idx=[]
    for _,(cx,cy,cz),(xrad,yrad,zrad),bone in parts:
        m=len(vs)
        for j in range(rings+1):
            latitude=(j/rings-.5)*math.pi*.97
            for i in range(sides+1):
                u=i/sides;t=u*2*math.pi
                dx,dy,dz=math.cos(latitude)*math.cos(t),math.sin(latitude),math.cos(latitude)*math.sin(t)
                v=(cx+xrad*dx,cy+yrad*dy,cz+zrad*dz)
                vs.append(v);g=(dx/xrad,dy/yrad,dz/zrad)
                L=math.sqrt(sum(c*c for c in g))
                norm.append(tuple(c/L for c in g));uv.append((u,j/rings))
                w=.125 if bone>=2 and j>rings*2//3 else 0.
                js.append((bone,BONES[bone][1] or 0,0,0));ws.append((1-w,w,0.,0.))
        for j in range(rings):
            for i in range(sides):
                a=m+j*(sides+1)+i;b=a+sides+1
                idx.extend((a,b,a+1,b,b+1,a+1))
    return vs,norm,uv,js,ws,idx

def create():
    d={k:[] for k in ROOTS-{"asset","scene","extras"}}
    d["asset"]={"version":"2.0","generator":"OROM LR130 original geometric benchmark fixture"}
    d["scene"]=0
    d["extras"]={"fixture_schema":SCHEMA,"authored_distance_metres":[4,14,35],
       "subject":"nonhuman geometric biped proxy, original synthetic only",
       "physics":"visual only, no rigid bodies, collider or locomotion runtime",
       "pattern":"identical mesh per palette in each authored distance variant"}
    d["samplers"]=[{"magFilter":9729,"minFilter":9987,"wrapS":10497,"wrapT":10497}]
    raw=bytearray()
    def view(b,target=None):
        raw.extend(b"\0"*pad(len(raw)))
        v={"buffer":0,"byteOffset":len(raw),"byteLength":len(b)}
        if target is not None:v["target"]=target
        i=len(d["bufferViews"]);d["bufferViews"].append(v);raw.extend(b);return i
    def accessor(b,ct,tt,count,target=None,limits=None):
        row={"bufferView":view(b,target),"componentType":ct,"count":count,"type":tt}
        if limits is not None:row["min"],row["max"]=limits
        i=len(d["accessors"]);d["accessors"].append(row);return i
    def float_bounds(rows):
        f=tuple(struct.unpack("<"+"f"*len(r),struct.pack("<"+"f"*len(r),*r)) for r in rows)
        return [min(c) for c in zip(*f)],[max(c) for c in zip(*f)]
    def node(record):
        i=len(d["nodes"]);d["nodes"].append(record);return i
    scene=[]
    positions={}
    for f,(_,parent,t) in enumerate(BONES):
        positions[f]=t if parent is None else tuple(a+b for a,b in zip(positions[parent],t))
    by_band={(dist,group):group_mesh(parts,sides,rings,dist)
             for (dist,sides,rings),(group,parts) in product(MODES,((0,PARTS[:2]+PARTS[3:7]),(1,(PARTS[2],)+PARTS[7:])))}
    for p,(palette,factor) in enumerate(PALETTES):
        for band,(dist,sides,rings) in enumerate(MODES):
            tag=f"{palette}_{dist:02d}m"
            rig=node({"name":"proxy_"+tag,"translation":[(p-1.5)*2.5,0,(band-1)*2.5],"children":[]})
            scene.append(rig)
            js=[]
            for bi,(name,parent,t) in enumerate(BONES):
                jj=node({"name":tag+"_"+name,"translation":t})
                js.append(jj)
                d["nodes"][rig if parent is None else js[parent]].setdefault("children",[]).append(jj)
            ibms=[(1.,0.,0.,0.,0.,1.,0.,0.,0.,0.,1.,0.,-x,-y,-z,1.) for x,y,z in positions.values()]
            ib=accessor(numerics("f",ibms),5126,"MAT4",len(ibms))
            skin=len(d["skins"]);d["skins"].append({"name":tag+"_armature","inverseBindMatrices":ib,"skeleton":js[0],"joints":js})
            mesh=len(d["meshes"]);prims=[]
            for g in (0,1):
                v,n,u,j,w,k=by_band[dist,g]
                geom={
                    "POSITION":accessor(numerics("f",v),5126,"VEC3",len(v),34962,float_bounds(v)),
                    "NORMAL":accessor(numerics("f",n),5126,"VEC3",len(v),34962),
                    "TEXCOORD_0":accessor(numerics("f",u),5126,"VEC2",len(v),34962),
                    "JOINTS_0":accessor(numerics("H",j),5123,"VEC4",len(v),34962),
                    "WEIGHTS_0":accessor(numerics("f",w),5126,"VEC4",len(v),34962)}
                indices=accessor(struct.pack("<"+"H"*len(k),*k),5123,"SCALAR",len(k),34963,[ [min(k)],[max(k)] ])
                image=len(d["images"]);d["images"].append({"name":tag+f"_rgba{g}","mimeType":"image/png","bufferView":view(png(g))})
                tex=len(d["textures"]);d["textures"].append({"source":image,"sampler":0})
                mat=len(d["materials"])
                col=(*factor,1.) if g==0 else tuple(round(c*.58,5) for c in factor)+(1.,)
                d["materials"].append({"name":tag+f"_palette{g}","pbrMetallicRoughness":{"baseColorFactor":col,
                        "baseColorTexture":{"index":tex},"metallicFactor":0.,"roughnessFactor":.81}})
                prims.append({"attributes":geom,"indices":indices,"material":mat})
            d["meshes"].append({"name":tag+"_shell","primitives":prims,"extras":{"intended_camera_metres":dist}})
            child=node({"name":tag+"_visual","mesh":mesh,"skin":skin});d["nodes"][rig]["children"].append(child)
            tm=[(i/8,) for i in range(9)]
            sample=accessor(numerics("f",tm),5126,"SCALAR",9,limits=[[0.],[1.]])
            anim={"name":tag+"_walk_proxy","channels":[],"samplers":[]}
            for n in (4,5,6,7):
                q=[]
                for t, in tm:
                    angle=(.30 if n in (4,7) else -.30)*math.sin(t*2*math.pi)
                    q.append((math.sin(angle/2),0.,0.,math.cos(angle/2)))
                rot=accessor(numerics("f",q),5126,"VEC4",9)
                anim["channels"].append({"sampler":len(anim["samplers"]),"target":{"node":js[n],"path":"rotation"}})
                anim["samplers"].append({"input":sample,"output":rot,"interpolation":"LINEAR"})
            d["animations"].append(anim)
    d["scenes"].append({"name":"original_synthetic_comparison_grid","nodes":scene})
    d["buffers"]=[{"byteLength":len(raw)}]
    return pack(d,bytes(raw))

def pack(doc,raw):
    j=encode(doc);j+=b" "*pad(len(j));b=raw+b"\0"*pad(len(raw))
    return struct.pack("<4sII",b"glTF",2,28+len(j)+len(b))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(b),b"BIN\0")+b

def object_unique(pairs):
    result={}
    for n,v in pairs:
        require(n not in result,"duplicate JSON keys")
        result[n]=v
    return result

def validate(doc,raw):
    require(type(doc) is dict and set(doc)==ROOTS and doc["asset"]["version"]=="2.0"
            and doc["extras"]["fixture_schema"]==SCHEMA,"only declared local fixture format")
    def safe(obj,path=()):
        if type(obj) is dict:
            require(not set(obj).intersection(("extensions","extensionsUsed","extensionsRequired","sparse","uri","targets")),
                    "unsupported incremental/compressed/external GLB layout")
            require("bufferView" not in obj or len(path)==2 and path[0] in ("accessors","images")
                    and type(path[1]) is int,"unknown remap-sensitive bufferView location")
            require(not path or not set(obj).intersection(("bufferViews","buffers")),
                    "unknown nested buffer definitions")
            for k,x in obj.items():safe(x,path+(k,))
        elif type(obj) is list:
            for i,x in enumerate(obj):safe(x,path+(i,))
    safe(doc)
    require(type(doc["buffers"]) is list and len(doc["buffers"])==1 and set(doc["buffers"][0])=={"byteLength"},
            "only one embedded buffer")
    n=doc["buffers"][0]["byteLength"]
    require(type(n) is int and 0<n<=len(raw)<=n+3 and not any(raw[n:]),"GLB arena size and padding")
    ranges=[]; views=doc["bufferViews"]
    for view in views:
        require(set(view) in ({"buffer","byteOffset","byteLength"},{"buffer","byteOffset","byteLength","target"}),
                "unsupported bufferView metadata")
        o,b=view["byteOffset"],view["byteLength"]
        require(type(view["buffer"]) is int and view["buffer"]==0 and type(o) is int and type(b) is int
                and o%4==0 and o>=0 and b>0 and o+b<=n and
                ("target" not in view or type(view["target"]) is int and view["target"] in (34962,34963)),
                "invalid embedded view")
        ranges.append((o,o+b))
    segments=sorted(ranges)
    next_start=0
    for a,z in segments:
        require(a>=next_start and a-next_start<=3 and not any(raw[next_start:a]),"overlap/unknown untracked layout")
        next_start=z
    require(next_start==n,"unused unexplained arena tail")
    sizes={5123:2,5126:4};comps={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT4":16}
    used=set()
    def lookup(o):
        index=o["bufferView"]
        require(type(index) is int and 0<=index<len(views),"invalid view reference")
        used.add(index);return views[index],ranges[index]
    for accessor in doc["accessors"]:
        require(set(accessor) in ({"bufferView","componentType","type","count"},{"bufferView","componentType","type","count","min","max"}),
                "unsupported accessor metadata")
        v,_=lookup(accessor)
        size=sizes.get(accessor["componentType"]);parts=comps.get(accessor["type"]);count=accessor["count"]
        require(size is not None and parts is not None and type(count) is int and count>0 and size*parts*count==v["byteLength"],
                "unsupported byte layout or width")
    for img in doc["images"]:
        require(set(img)=={"name","mimeType","bufferView"} and img["mimeType"]=="image/png","PNG only")
        v,(a,z)=lookup(img)
        require("target" not in v and raw[a:a+8]==b"\x89PNG\r\n\x1a\n","bad embedded PNG")
    require(used==set(range(len(views))),"unreferenced buffer view")
    return n

def parse(glb):
    require(type(glb) is bytes and 28<len(glb)<=32_000_000,"GLB bounded byte input")
    tag,ver,n=struct.unpack_from("<4sII",glb)
    require((tag,ver,n)==(b"glTF",2,len(glb)),"GLB 2 exact header")
    l,t=struct.unpack_from("<I4s",glb,12);idx=20+l
    require(t==b"JSON" and l%4==0 and idx+8<len(glb),"GLB exact JSON chunk")
    k,u=struct.unpack_from("<I4s",glb,idx)
    require(u==b"BIN\0" and k%4==0 and idx+k+8==len(glb),"GLB exact embedded binary chunk")
    doc=json.loads(glb[20:idx],object_pairs_hook=object_unique,
                   parse_constant=lambda _:(_ for _ in ()).throw(ValueError("nonfinite JSON")))
    raw=glb[idx+8:]
    return doc,raw[:validate(doc,raw)]

def content(doc,raw,i):
    v=doc["bufferViews"][i]; off=v["byteOffset"]
    return v.get("target"),raw[off:off+v["byteLength"]]

def optimize(glb):
    doc,raw=parse(glb)
    targets={};out=bytearray();views=[];mapping={}
    for i,v in enumerate(doc["bufferViews"]):
        target,b=content(doc,raw,i);key=(target,b)
        if key not in targets:
            out.extend(b"\0"*pad(len(out)));targets[key]=len(views)
            views.append(v|{"byteOffset":len(out)});out.extend(b)
        mapping[i]=targets[key]
    for group in ("accessors","images"):
        for item in doc[group]:item["bufferView"]=mapping[item["bufferView"]]
    doc["bufferViews"]=views;doc["buffers"][0]["byteLength"]=len(out)
    result=pack(doc,bytes(out));parse(result);return result

def fingerprint(d,b):
    cp=deepcopy(d)
    del cp["buffers"],cp["bufferViews"]
    # Independent full semantic normalization, not packer mapping or index equality.
    for field in ("accessors","images"):
        for row in cp[field]:
            target,raw=content(d,b,row.pop("bufferView"))
            row["binary"]=[target,len(raw),sha(raw)]
    return sha(encode(cp))

def exact_equal(d1,b1,d2,b2):
    for field in ("accessors","images"):
        require(len(d1[field])==len(d2[field]),"different logical accessor/image count")
        for x,y in zip(d1[field],d2[field]):
            require(content(d1,b1,x["bufferView"])==content(d2,b2,y["bufferView"]),"not exact referenced bytes")
    require(fingerprint(d1,b1)==fingerprint(d2,b2),"scene, rig, primitive, material or animation metadata changed")

def vector_check(src,opt):
    a,b=parse(src);c,d=parse(opt);exact_equal(a,b,c,d)
    require(opt==optimize(opt),"compaction not idempotent")
    examples={}
    for label in ("geometry_byte","normal_byte","weight_byte","joint_byte","anim_byte","material_palette",
                  "bone_pose","rig_bind_byte","embedded_image_byte","distance_contract","primitive_topology",
                  "unsupported_codec","external_uri","invalid_view","wrong_stored_length","asset_version","hidden_view_reference"):
        f,g=deepcopy(a),bytearray(b)
        prim=f["meshes"][0]["primitives"][0]
        field={"geometry_byte":"POSITION","normal_byte":"NORMAL","weight_byte":"WEIGHTS_0","joint_byte":"JOINTS_0"}.get(label)
        vi=None
        if field:vi=f["accessors"][prim["attributes"][field]]["bufferView"]
        elif label=="primitive_topology":vi=f["accessors"][prim["indices"]]["bufferView"]
        elif label=="anim_byte":vi=f["accessors"][f["animations"][0]["samplers"][0]["output"]]["bufferView"]
        elif label=="rig_bind_byte":vi=f["accessors"][f["skins"][0]["inverseBindMatrices"]]["bufferView"]
        elif label=="embedded_image_byte":vi=f["images"][0]["bufferView"]
        if vi is not None:g[f["bufferViews"][vi]["byteOffset"]+14]^=1
        if label=="material_palette":f["materials"][0]["pbrMetallicRoughness"]["baseColorFactor"][0]=0.
        if label=="bone_pose":f["nodes"][2]["translation"][1]+=.002
        if label=="distance_contract":f["meshes"][0]["extras"]["intended_camera_metres"]+=1
        if label=="unsupported_codec":f["images"][0]["extensions"]={"KHR_texture_basisu":{}}
        if label=="external_uri":f["images"][0]["uri"]="foreign.png"
        if label=="invalid_view":f["images"][0]["bufferView"]=-1
        if label=="wrong_stored_length":f["bufferViews"][0]["byteLength"]-=3
        if label=="asset_version":f["asset"]["version"]="3.0"
        if label=="hidden_view_reference":f["extras"]["unreviewed_view"]={"bufferView":0}
        try:mut,mutb=parse(pack(f,bytes(g)));exact_equal(a,b,mut,mutb)
        except (ValueError,KeyError):examples[label]="held"
        else:raise ValueError("semantic or format drift was not detected: "+label)
    tex_before=sum(len(content(a,b,i)[1]) for i in {x["bufferView"] for x in a["images"]})
    tex_after=sum(len(content(c,d,i)[1]) for i in {x["bufferView"] for x in c["images"]})
    def geometry(j):
        lod={}
        for m in j["meshes"][:3]:
            lod[m["extras"]["intended_camera_metres"]]=[
                sum(j["accessors"][p["attributes"]["POSITION"]]["count"] for p in m["primitives"]),
                sum(j["accessors"][p["indices"]]["count"]//3 for p in m["primitives"])]
        return lod
    return {"fixture_schema":SCHEMA,"detached_original_only":True,"compression_or_quantization":False,
      "source":{"total_bytes":len(src),"arena_bytes":len(b),"views":len(a["bufferViews"]),
                "stored_png_bytes":tex_before,"sha256":sha(src)},
      "packed":{"total_bytes":len(opt),"arena_bytes":len(d),"views":len(c["bufferViews"]),
                "stored_png_bytes":tex_after,"sha256":sha(opt)},
      "stable_logical_counts":{"meshes":len(a["meshes"]),"skins":len(a["skins"]),"animations":len(a["animations"]),
        "materials":len(a["materials"]),"accessors":len(a["accessors"]),"images":len(a["images"])},
      "vertices_and_triangles_per_lod":geometry(a),"semantic_sha256":fingerprint(a,b),
      "exact_referenced_bytes_and_scene_metadata":True,"test_controls":examples,
      "blender_import_fps_gpu_android_native_or_stock_claims":False,
      "texture_encoding":{"embedded":"PNG RGBA8","transcoded_to_ktx2_astc_etc2":False}}

def main():
    require(sys.flags.isolated and sys.dont_write_bytecode,"use -IB or -IOB")
    src=create();opt=optimize(src);report=vector_check(src,opt)
    if len(sys.argv)==3 and sys.argv[1]=="--write-offline-artifacts":
        out=Path(sys.argv[2]).resolve()
        require(out==Path(__file__).resolve().parent/"generated" and out.is_dir(),"only isolated generated artifact location")
        for name,value in (("proxy_master.glb",src),("proxy_packed.glb",opt)):
            target=out/name
            if target.exists():require(target.read_bytes()==value,"refuse changed master or optimized artifact")
            else:target.write_bytes(value)
    elif len(sys.argv)!=1:raise ValueError("unrecognized mode")
    print(json.dumps(report,indent=2,sort_keys=True))

if __name__=="__main__":main()

