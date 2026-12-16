"""Bounded static glTF checks for two exact native hydration slots, no media IO."""
from collections import Counter
from math import isfinite
import json
import re
import struct
import zlib

class Refused(ValueError):
    pass

def need(ok, why):
    if not ok: raise Refused(why)

def integer(x, lo, hi):
    return type(x) is int and lo<=x<=hi

def decoded(b):
    def unique(pairs):
        out={}
        for k,v in pairs:
            need(k not in out,"duplicate JSON key")
            out[k]=v
        return out
    def finite(x):
        v=float(x)
        need(isfinite(v),"nonfinite JSON value")
        return v
    def reject(x):
        raise Refused("nonfinite JSON token")
    return json.loads(b,object_pairs_hook=unique,parse_constant=reject,parse_float=finite)

FORMATS={5120:"b",5121:"B",5122:"h",5123:"H",5125:"I",5126:"f"}
COMP={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT4":16}
PLAYER_TEX=re.compile(r"textures/player_[A-Za-z0-9_]{1,96}\.png\Z")
ROCK_TEXTURE="rock_rock_07_nor_gl_1k.jpg"
MAX_GLB=16*1024*1024
MAX_GEOM_ROWS=200_000

def glb(data):
    need(type(data) is bytes and 28<=len(data)<=MAX_GLB,"not a bounded GLB")
    magic,version,size=struct.unpack_from("<4sII",data)
    need((magic,version,size)==(b"glTF",2,len(data)),"wrong GLB header")
    js,tag=struct.unpack_from("<I4s",data,12)
    need(tag==b"JSON" and 4<=js<=min(1_000_000,len(data)-28) and js%4==0,"wrong JSON chunk")
    d=decoded(data[20:20+js].decode("utf-8").rstrip(" "))
    ln,tag=struct.unpack_from("<I4s",data,20+js)
    need(tag==b"BIN\0" and ln%4==0 and 28+js+ln==len(data) and ln>=4,"unexpected GLB binary framing")
    payload=data[28+js:]
    need(type(d) is dict and type(d.get("asset")) is dict and d["asset"].get("version")=="2.0","wrong glTF version")
    b=d.get("buffers")
    need(type(b) is list and len(b)==1 and type(b[0]) is dict and set(b[0])=={"byteLength"} and
         integer(b[0]["byteLength"],1,len(payload)) and len(payload)-b[0]["byteLength"]<=3 and
         all(c==0 for c in payload[b[0]["byteLength"]:]),"external/altered BIN buffer")
    need(not ({"EXT_meshopt_compression","KHR_mesh_quantization","KHR_draco_mesh_compression","EXT_texture_webp"}
              & set(d.get("extensionsRequired",[]))),"unsupported required extension")
    return d,payload[:b[0]["byteLength"]]

def shape_png(data):
    need(type(data) is bytes and 45<=len(data)<=MAX_GLB and data.startswith(b"\x89PNG\r\n\x1a\n"),"wrong player PNG signature")
    i=8;first=True; idat=False; observed=None
    while i+12<=len(data):
        n,tag=struct.unpack_from(">I4s",data,i)
        need(n<=len(data)-i-12 and re.fullmatch(rb"[A-Za-z]{4}",tag),"invalid PNG chunk framing")
        raw=data[i+8:i+8+n]
        checksum=struct.unpack_from(">I",data,i+8+n)[0]
        need((zlib.crc32(tag+raw)&0xffffffff)==checksum,"PNG CRC mismatch")
        i+=12+n
        if first:
            need(tag==b"IHDR" and n==13,"PNG first chunk must be IHDR")
            w,h,depth,col,cm,fm,it=struct.unpack(">IIBBBBB",raw)
            need(1<=w<=1024 and 1<=h<=1024 and cm==0 and fm==0 and it in (0,1) and
                 col in (0,2,3,4,6) and depth in (1,2,4,8,16),"PNG shape outside authored policy")
            observed=[w,h];first=False
        elif tag==b"IDAT": idat=idat or n>0
        elif tag==b"IEND":
            need(idat and n==0 and i==len(data),"PNG incomplete or trailing payload")
            return observed
    raise Refused("PNG IEND/IDAT missing")

def shape_jpeg(data):
    need(type(data) is bytes and 30<=len(data)<=MAX_GLB and data[:2]==b"\xff\xd8" and data[-2:]==b"\xff\xd9",
         "missing or truncated JPEG markers")
    i=2; dims=None; tags=0
    while i+2<=len(data)-2 and tags<512:
        tags+=1
        need(data[i]==255,"noncanonical JPEG marker")
        while i<len(data) and data[i]==255:i+=1
        need(i+3<=len(data),"early JPEG end")
        marker=data[i];i+=1
        length=struct.unpack_from(">H",data,i)[0]
        need(2<=length and i+length<=len(data)-2,"out-of-bounds JPEG segment")
        if marker in (0xC0,0xC1,0xC2):
            need(length>=11,"short JPEG SOF")
            depth,h,w=struct.unpack_from(">BHH",data,i+2)
            need(depth==8 and 1<=w<=4096 and 1<=h<=4096 and dims is None,"unexpected JPEG size/type")
            dims=[w,h]
        if marker==0xDA:
            need(dims is not None and i+length<len(data)-2,"JPEG missing dimensions/scan")
            return dims
        i+=length
    raise Refused("JPEG scan missing")

def shape_hdr(data):
    need(type(data) is bytes and 60<=len(data)<=MAX_GLB and data.startswith((b"#?RADIANCE\n",b"#?RGBE\n")),
         "wrong HDR signature")
    h,sep,rest=data.partition(b"\n\n")
    need(bool(sep) and len(h)<4096 and b"FORMAT=32-bit_rle_rgbe" in h,"HDR missing exact RGBE header")
    line,sep,payload=rest.partition(b"\n")
    m=re.fullmatch(rb"-Y ([1-9][0-9]{0,3}) \+X ([1-9][0-9]{0,3})",line)
    need(bool(m) and bool(sep) and len(payload)>16,"HDR missing equirectangular dimensions/payload")
    y,x=map(int,m.groups())
    need(x==2*y and x<=4096 and y<=2048,"unexpected HDR aspect/dimensions")
    return [x,y]

def rock_dependencies(blob):
    d,b=glb(blob)
    meshes,nodes=d.get("meshes"),d.get("nodes")
    views,acc=d.get("bufferViews"),d.get("accessors")
    need(type(meshes) is type(nodes) is type(views) is type(acc) is list and
         1<=len(meshes)<=32 and 1<=len(nodes)<=128 and 1<=len(views)<=512 and 1<=len(acc)<=512,
         "rock GLB lacks bounded actual scene geometry")
    mesh_nodes=[n["mesh"] for n in nodes if type(n) is dict and "mesh" in n]
    need(all(integer(m,0,len(meshes)-1) for m in mesh_nodes) and set(mesh_nodes)==set(range(len(meshes))),
         "rock mesh table not attached to nodes")
    # Read typed, bounded geometry without import. Side data/material appearance is
    # deliberately not a geometry or Godot validation claim.
    extent=0
    def stream(index,sem):
        nonlocal extent
        need(integer(index,0,len(acc)-1) and type(acc[index]) is dict,"bad rock geometry accessor")
        row=acc[index]
        count,vi,kind,typ=row.get("count"),row.get("bufferView"),row.get("type"),row.get("componentType")
        need(integer(count,1,120_000) and integer(vi,0,len(views)-1) and
             "sparse" not in row and "normalized" not in row and
             ((sem=="position" and kind=="VEC3" and typ==5126) or
              (sem=="index" and kind=="SCALAR" and typ in (5121,5123,5125))),"unsupported rock geometry stream")
        fmt="<"+("fff" if sem=="position" else FORMATS[typ])
        bytes_per=struct.calcsize(fmt)
        v=views[vi]
        need(type(v) is dict and v.get("buffer")==0,"rock stream outside primary BIN")
        offset,span,stride,ao=v.get("byteOffset",0),v.get("byteLength"),v.get("byteStride",bytes_per),row.get("byteOffset",0)
        need(integer(offset,0,len(b)-1) and integer(span,1,len(b)-offset) and integer(ao,0,span-1) and
             integer(stride,bytes_per,252) and ao+(count-1)*stride+bytes_per<=span,"rock geometry outside declared byte range")
        extent+=count
        need(extent<=250_000,"rock inspection budget exceeded")
        return (struct.unpack_from(fmt,b,offset+ao+i*stride) for i in range(count)),count
    for m in meshes:
        need(type(m) is dict and type(m.get("primitives")) is list and 1<=len(m["primitives"])<=32,
             "rock mesh missing bounded triangles")
        for prim in m["primitives"]:
            need(type(prim) is dict and prim.get("mode",4)==4 and type(prim.get("attributes")) is dict,
                 "rock mesh is not surface triangles")
            pos,n=stream(prim["attributes"].get("POSITION"),"position")
            need(n>=3 and all(isfinite(f) and abs(f)<=1000 for row in pos for f in row),
                 "empty, nonfinite or implausible rock coordinates")
            if "indices" in prim:
                ix,k=stream(prim["indices"],"index")
                need(k>=3 and k%3==0 and all(i<n for (i,) in ix),"invalid rock index triangles")
            else:
                need(n%3==0,"invalid expanded rock triangles")
    need(type(d.get("images",[])) is list and len(d.get("images",[]))<=12,"unexpected static rock image table")
    external=set()
    for r in d.get("images",[]):
        need(type(r) is dict,"invalid rock image row")
        if "uri" in r:
            need(r["uri"]==ROCK_TEXTURE and "bufferView" not in r,"unexpected external rock dependency")
            need(not external and r.get("mimeType","image/jpeg")=="image/jpeg","duplicate or mismatched rock JPEG external image")
            external.add("assets/visual/rock/"+ROCK_TEXTURE)
        else:
            need(integer(r.get("bufferView"),0,len(d.get("bufferViews",[]))-1),"rock image references unknown binary")
            v=d["bufferViews"][r["bufferView"]]
            need(type(v) is dict and v.get("buffer")==0 and
                 integer(v.get("byteOffset",0),0,len(b)-1) and integer(v.get("byteLength"),1,len(b)-v.get("byteOffset",0)),
                 "rock image BIN interval out of bounds")
    def uri_paths(x,path=()):
        if isinstance(x,dict):
            for k,v in x.items():
                if k=="uri":
                    need(len(path)==2 and path[0]=="images" and v==ROCK_TEXTURE,"unexpected URI outside named rock image")
                uri_paths(v,(*path,k))
        elif isinstance(x,list):
            for i,v in enumerate(x):uri_paths(v,(*path,i))
    uri_paths(d)
    return external

class Packed:
    def __init__(self,data):
        self.d,self.data=glb(data)
        self.cache={}
        self.overall=0
    def data_for(self,i):
        xs=self.d.get("accessors")
        need(type(xs) is list and len(xs)<=1024 and integer(i,0,len(xs)-1),"invalid accessor index")
        if i in self.cache: return self.cache[i]
        a=xs[i]
        need(type(a) is dict and set(a)=={"bufferView","componentType","count","type","min","max"},
             "unknown character accessor layout")
        count,kind,component=a["count"],a["type"],a["componentType"]
        need(integer(count,1,MAX_GEOM_ROWS) and kind in COMP and component in FORMATS,
             "unsupported or unbounded accessor")
        size=struct.calcsize("<"+FORMATS[component])*COMP[kind]*count
        views=self.d.get("bufferViews")
        need(type(views) is list and len(views)<=1024 and integer(a["bufferView"],0,len(views)-1),"unknown packed view")
        v=views[a["bufferView"]]
        need(type(v) is dict and set(v)=={"buffer","byteOffset","byteLength"} and type(v["buffer"]) is int and v["buffer"]==0 and
             integer(v["byteOffset"],0,len(self.data)-size) and v["byteOffset"]%4==0 and type(v["byteLength"]) is int and
             v["byteLength"]==size,"out-of-range or non-dense accessor")
        chunk=self.data[v["byteOffset"]:v["byteOffset"]+size]
        rows=list(struct.iter_unpack("<"+FORMATS[component]*COMP[kind],chunk))
        self.overall+=count
        need(self.overall<=400_000 and (component!=5126 or all(isfinite(x) for w in rows for x in w)),
             "nonfinite or excessive geometry")
        calc_min=list(map(min,zip(*rows)));calc_max=list(map(max,zip(*rows)))
        need(calc_min==a["min"] and calc_max==a["max"],"accessor min/max disagrees with original bytes")
        self.cache[i]=(kind,component,count,chunk,rows)
        return self.cache[i]

def texture_uris(d):
    ext=d.get("images")
    need(type(ext) is list and 1<=len(ext)<=16,"unexpected player texture set")
    paths=[]
    for e in ext:
        need(type(e) is dict and e.get("mimeType")=="image/png" and "bufferView" not in e and
             type(e.get("uri")) is str and PLAYER_TEX.fullmatch(e["uri"]),"texture is not exact local Player PNG namespace")
        paths.append("assets/characters/"+e["uri"])
    need(len(set(paths))==len(paths),"duplicate texture aliases")
    def inspect(obj,path=()):
        if type(obj) is dict:
            for k,v in obj.items():
                if k=="uri": need(len(path)==2 and path[0]=="images","unexpected external URI")
                inspect(v,(*path,k))
        elif type(obj) is list:
            for i,v in enumerate(obj): inspect(v,(*path,i))
    inspect(d)
    return set(paths)

def without(d, keys):
    return {k:v for k,v in d.items() if k not in keys}

def f32(v):
    return struct.unpack("<f",struct.pack("<f",v))[0]

def verify_player_pair(body_bin,arms_bin,historical=False):
    b,a=Packed(body_bin),Packed(arms_bin)
    bd,ad=b.d,a.d
    comparing={"buffers","bufferViews","accessors","nodes","meshes","skins","animations"}
    need(without(bd,comparing)==without(ad,comparing),"scene/material/texture graph diverged")
    need("animations" not in ad and type(bd.get("animations")) is list and
         len(bd["animations"])>0,"missing original movement or added arm animation library")
    clips={x.get("name") for x in bd["animations"] if type(x) is dict}
    if historical: need({"idle","walk","run","sit_down_chair","phone_text"}<=clips,"original authored clip set missing")
    refs=texture_uris(bd)
    need(refs==texture_uris(ad),"new/omitted local texture dependency")
    bn,an=bd.get("nodes"),ad.get("nodes")
    bm,am=bd.get("meshes"),ad.get("meshes")
    bs,ass=bd.get("skins"),ad.get("skins")
    need(type(bn) is type(an) is list and 2<=len(bn)==len(an)<=200 and
         type(bm) is type(am) is list and 1<=len(am)<=len(bm)<=24 and
         type(bs) is type(ass) is list and 1<=len(bs)==len(ass)<=4,"unexpected authored node/skeleton extent")
    node_owners=Counter(n["mesh"] for n in bn if type(n) is dict and "mesh" in n)
    need(node_owners==Counter(range(len(bm))),"nonunique body mesh owner; this verifier refuses ambiguous profile")
    need(all(type(n) is dict and type(n.get("name")) is str for n in bn+an),
         "anonymous skin nodes outside exact authored format")
    names=[n["name"] for n in bn]
    for u,v in zip(bs,ass,strict=True):
        need(type(u) is type(v) is dict and without(u,{"inverseBindMatrices"})==without(v,{"inverseBindMatrices"}),
             "bone/skin identity changed")
        joints=u.get("joints")
        need(type(joints) is list and (60 if historical else 2)<=len(joints)<=160 and len(joints)==len(set(joints)) and
             all(integer(i,0,len(bn)-1) for i in joints),"invalid original joint mapping")
        need(len({names[i] for i in joints})==len(joints),"ambiguous names within an authored skin")
        old=b.data_for(u["inverseBindMatrices"]); new=a.data_for(v["inverseBindMatrices"])
        need(old[:4]==new[:4] and old[:3]==("MAT4",5126,len(joints)),"inverse bind matrices differ")
    expected_mesh_map={}; triangle_count=0; body_count=0
    for i,u in sorted(enumerate(bn),key=lambda x:x[1].get("mesh",-1)):
        v=an[i]
        need(without(u,{"mesh","skin"})==without(v,{"mesh","skin"}),"node name/transform/hierarchy changed")
        if "mesh" not in u:
            need(u==v,"nonrenderable skin node changed")
            continue
        need(integer(u["mesh"],0,len(bm)-1) and integer(u.get("skin"),0,len(bs)-1),"unsupported unskinned body mesh")
        joints=bs[u["skin"]]["joints"]
        arm_ids={j for j,k in enumerate(joints) if any(word in names[k] for word in ("UpperArm","Forearm","Hand","Finger"))}
        need(bool(arm_ids),"no recognized authored arm joints")
        old_mesh=bm[u["mesh"]]
        need(type(old_mesh) is dict and type(old_mesh.get("primitives")) is list and 1<=len(old_mesh["primitives"])<=50,
             "bad skinned primitives")
        eligible=[]
        for prim in old_mesh["primitives"]:
            attrs=prim.get("attributes")
            need(type(attrs) is dict and {"POSITION","WEIGHTS_0","JOINTS_0"}<=attrs.keys() and prim.get("mode",4)==4,
                 "required skinned triangle attributes missing")
            V=b.data_for(attrs["POSITION"]); J=b.data_for(attrs["JOINTS_0"]); W=b.data_for(attrs["WEIGHTS_0"])
            need(V[:2]==("VEC3",5126) and J[0]=="VEC4" and J[1] in (5121,5123) and W[:2]==("VEC4",5126) and
                 V[2]==J[2]==W[2],"unrecognized source vertex/joint/weight shape")
            flags=[]
            for ids,weights in zip(J[4],W[4],strict=True):
                need(all(integer(j,0,len(joints)-1) for j in ids) and all(0<=w<=1.001 for w in weights) and
                     0.97<=sum(weights)<=1.03,"invalid joint or arm weight")
                total=0.0
                for j,w in zip(ids,weights,strict=True):
                    if j in arm_ids: total=f32(total+w)
                flags.append(total>=f32(0.6))
            ind=b.data_for(prim["indices"])
            need(ind[0]=="SCALAR" and ind[1] in (5121,5123,5125) and ind[2]%3==0,"nontriangle source indices")
            seq=[x[0] for x in ind[4]]
            need(all(integer(x,0,V[2]-1) for x in seq),"source triangle references outside its vertices")
            body_count+=len(seq)//3
            cut=[j for k in range(0,len(seq),3) if all(flags[j] for j in seq[k:k+3]) for j in seq[k:k+3]]
            if cut: eligible.append((prim,cut))
        if not eligible:
            need("mesh" not in v and "skin" not in v,"non-arm primitives retained")
            continue
        expected_mesh_map[u["mesh"]]=len(expected_mesh_map)
        need(type(v.get("mesh")) is int and v["mesh"]==expected_mesh_map[u["mesh"]] and v.get("skin")==u["skin"] and
             v["mesh"]<len(am),"arms mesh order or bind diverged")
        now=am[v["mesh"]]
        need(without(old_mesh,{"primitives"})==without(now,{"primitives"}) and len(now["primitives"])==len(eligible),
             "mesh attributes/primitives changed")
        for (old,cut),new in zip(eligible,now["primitives"],strict=True):
            need(without(old,{"indices","attributes","targets"})==without(new,{"indices","attributes","targets"}),
                 "primitive/material changed")
            q=a.data_for(new["indices"])
            need(q[:3]==("SCALAR",5125,len(cut)) and [x[0] for x in q[4]]==cut,"ordered retained triangles differ")
            triangle_count+=len(cut)//3
            def verify_map(old_map,new_map):
                need(type(old_map) is type(new_map) is dict and old_map.keys()==new_map.keys(),"vertex semantics changed")
                for attr,i in old_map.items():
                    need(b.data_for(i)[:4]==a.data_for(new_map[attr])[:4],"changed original vertex/morph bytes: "+attr)
            verify_map(old["attributes"],new["attributes"])
            old_t,new_t=old.get("targets",[]),new.get("targets",[])
            need(type(old_t) is type(new_t) is list and len(old_t)==len(new_t),"morph targets changed")
            for m,n in zip(old_t,new_t,strict=True):verify_map(m,n)
    need(0<triangle_count<body_count and len(expected_mesh_map)==len(am),"all-body or empty arms remap")
    if historical:
        need(body_count==7426 and triangle_count==2195 and len(arms_bin)<1_048_576,"documented retained topology differs")
    return {"body_triangles":body_count,"arm_triangles":triangle_count,"matching_texture_refs":sorted(refs),
            "unchanged_retained_attribute_bytes":True,"original_ordered_faces":True,
            "inverse_bind_matrices_match":True,"arms_animations":0,
            "did_not_run_Godot_or_pose":True}

