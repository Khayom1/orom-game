"""Optional EXT_texture_webp pack for single-buffer, static GLB.

Keep geometry bytes, PBR settings and dimensions. Strictly keep decoded pixels
of non-color maps unchanged. Check native compare before packaging game files.
"""
from argparse import ArgumentParser
from collections import defaultdict
from io import BytesIO
from pathlib import Path
import hashlib,json,math,struct
import numpy as np
from PIL import Image

EXT = "EXT_texture_webp"

def encode(blob, is_color):
    with Image.open(BytesIO(blob)) as im:
        if im.mode not in ("RGB","RGBA") or im.info.get("icc_profile"):
            return None
        pixels=np.asarray(im,dtype=np.int16)
        best=None
        modes=[{"lossless":True,"method":6,"exact":True}]
        if is_color and im.mode=="RGB":
            modes += [dict(quality=q,method=6) for q in (94,91,88,85,82)]
        for settings in modes:
            out=BytesIO()
            im.save(out,"WEBP",**settings)
            data=out.getvalue()
            if len(data)>=.97*len(blob) or (best and len(best[0])<=len(data)):
                continue
            with Image.open(BytesIO(data)) as dec:
                arr=np.asarray(dec,dtype=np.int16)
            err=np.abs(pixels-arr)
            mse=float(np.square(err.astype(np.float32)).mean())
            psnr=10.*math.log10(255**2/max(mse,1e-12))
            p99=float(np.percentile(err,99))
            if (mse==0. or (is_color and psnr>=39.5 and p99<=8 and err.mean()<1.9)):
                best=(data,dict(encoded_bytes=len(data),p99=p99,psnr=round(psnr,3),model="decoded exact" if mse==0. else "albedo only"))
        return best

def pack(src,dst):
    raw=src.read_bytes()
    magic,version,total,jslen,kind=struct.unpack_from("<4sIII4s",raw)
    if (magic,version,total,kind)!=(b"glTF",2,len(raw),b"JSON"):
        raise ValueError("Expected GLB 2.0")
    doc=json.loads(raw[20:20+jslen]); buf=raw[28+jslen:]
    if len(doc["buffers"])!=1 or doc.get("extensionsRequired"):
        raise ValueError("Expected one base buffer")
    images=doc["images"]
    imgrefs=defaultdict(list)
    role=defaultdict(set)
    for i,t in enumerate(doc["textures"]):
        if "source" in t and not t.get("extensions"):
            imgrefs[t["source"]].append(i)
    def roles(material):
        for key,val in material.items():
            if isinstance(val,dict):
                if key.endswith("Texture") and "index" in val:
                    yield val["index"],key
                yield from roles(val)
    for m in doc["materials"]:
        for i,k in roles(m):
            role[i].add(k)
    enc={}
    report=[]
    replaced=set()
    for i,row in enumerate(images):
        if i not in imgrefs or row.get("mimeType") not in ("image/jpeg","image/png"):
            continue
        vi=row["bufferView"]
        if any(x.get("bufferView")==vi for x in doc["accessors"]) or sum(x.get("bufferView")==vi for x in images)>1:
            continue
        v=doc["bufferViews"][vi]
        a=v.get("byteOffset",0)
        color=(set().union(*(role[j] for j in imgrefs[i]))<= {"baseColorTexture","emissiveTexture"}
               and all(role[j] for j in imgrefs[i]))
        new=encode(buf[a:a+v["byteLength"]],color)
        if new:
            enc[i]=new[0];report.append(dict(image=row.get("name",str(i)),source_bytes=v["byteLength"],**new[1]));replaced.add(vi)
    if not enc:
        return dict(source=len(raw),packed=len(raw),imports="unchanged",images=[])
    kept=[]; groups=[]
    for vi,v in enumerate(doc["bufferViews"]):
        if vi not in replaced:
            off=v.get("byteOffset",0)
            kept.append((off,off+v["byteLength"],vi,v))
    for row in sorted(kept):
        if groups and row[0]<=groups[-1][1]:
            group=groups[-1];group[1]=max(group[1],row[1]);group[2].append(row)
        else: groups.append([row[0],row[1],[row]])
    new=bytearray(); table=[]; remap={}
    for a,b,part in groups:
        new.extend(b"\0"*((a-len(new))%4))
        base=len(new);new.extend(buf[a:b])
        for start,_,vi,v in part:
            remap[vi]=len(table);table.append(dict(v,byteOffset=base+start-a))
    for a in doc["accessors"]:
        if "bufferView" in a: a["bufferView"]=remap[a["bufferView"]]
        if "sparse" in a: raise ValueError("Sparse accessor not supported")
    for i,row in enumerate(images):
        if i not in enc:
            if "bufferView" in row: row["bufferView"]=remap[row["bufferView"]]
            continue
        new.extend(b"\0"*(-len(new)%4))
        row.update(bufferView=len(table),mimeType="image/webp")
        table.append(dict(buffer=0,byteOffset=len(new),byteLength=len(enc[i])))
        new.extend(enc[i])
        for j in imgrefs[i]:
            tx=doc["textures"][j]
            del tx["source"];tx["extensions"]={EXT:{"source":i}}
    doc["bufferViews"]=table
    doc["buffers"][0]["byteLength"]=len(new)
    doc.setdefault("extensionsUsed",[]).append(EXT)
    doc["extensionsRequired"]=[EXT]
    payload=json.dumps(doc,ensure_ascii=False,separators=(",",":")).encode()
    payload+=b" "*(-len(payload)%4);new.extend(b"\0"*(-len(new)%4))
    blob=struct.pack("<4sIII4s",magic,2,28+len(payload)+len(new),len(payload),b"JSON")+payload+struct.pack("<I4s",len(new),b"BIN\0")+new
    if len(blob)>=len(raw): raise ValueError("No model savings")
    dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(blob)
    return dict(original=len(raw),packed=len(blob),sha256=hashlib.sha256(blob).hexdigest(),images=report)

if __name__=="__main__":
    p=ArgumentParser(description=__doc__);p.add_argument("source",type=Path);p.add_argument("output",type=Path)
    a=p.parse_args();print(json.dumps(pack(a.source,a.output),indent=2))
