#!/usr/bin/env python3
"""Independent bounded, off-device transport replay. No producer module imports or extracted archive paths."""
import argparse
import hashlib
from io import BytesIO
import json
from pathlib import Path
import struct
import zipfile
import zlib

GIT={"houses/du_hujra_near.glb":"0c7d6dd6c234ac338c277105bbeef8b9d7abb427","houses-index-v1/du_hujra_near_indexed.glb":"14c0914c496e5f9f8cb40080a1cdd112f8dea771","houses/du_hujra_far.glb":"11f10f13c1b4e7f0ebc565649028d88a4449da5b","houses-index-v1/du_hujra_far_indexed.glb":"11f2c63a4072e440d0f28cdd5fc6e803e7a1e657","houses-entry-index-v2/du_hujra_entry_near_indexed.glb":"e44e7f27f1e1aa87b310df7702e99df529e9e5cc","houses-threshold-v1/near/du_hujra_near.glb":"7f83e79c21162498fbea76185c453f7dc84769e6","houses-threshold-v1/ramps/du_hujra_threshold.glb":"804959e0e2b01a47dd2c08d468942ea10da4f5c7","houses/gil_i_safed_near.glb":"e01acff3c649d5056be8ca9a5caee9872808ce66","houses-index-v1/gil_i_safed_near_indexed.glb":"b20431b8b3da6ece81f734ddbb604cdbe70a0644","houses/gil_i_safed_far.glb":"bf4b94e014b92532fd4d0860ab26dcfdac174c10","houses-index-v1/gil_i_safed_far_indexed.glb":"f406f078b0c3c0c4ae790444d6b756d9d5650e8a","houses-entry-index-v2/gil_i_safed_entry_near_indexed.glb":"a0671adc3e426bbb2dab272ab0349d247fcc494a","houses-threshold-v1/near/gil_i_safed_near.glb":"e798efc0b7350e04bf12514432df58642c879497","houses-threshold-v1/ramps/gil_i_safed_threshold.glb":"6c41c6794dbfb837b8014420dff74e975e9d5c1f","houses/havlii_bogh_near.glb":"b4fc1b9f0b8c3985d86bbea2763f3b3ad667b17a","houses-index-v1/havlii_bogh_near_indexed.glb":"fb2db6f9e8ddd45f555bd89728820b4623597b7d","houses/havlii_bogh_far.glb":"1911aefd03c63898c87b9496a869ccd6d2d2d104","houses-index-v1/havlii_bogh_far_indexed.glb":"b02222f15b9d2f7962a803598b4477b270067538","houses-entry-index-v2/havlii_bogh_entry_near_indexed.glb":"5039d5277e7696823aae84a32c923f5a81f3d218","houses-threshold-v1/near/havlii_bogh_near.glb":"ac5be3bc6cab067b6f7fd7233c2ce0507d9777dc","houses-threshold-v1/ramps/havlii_bogh_threshold.glb":"fe135d46cb0ec2e4762b6a4782e10bd25427871c"}
REQUEST="09a557063245b8ff5a7da2e96b9dae0f88660aaa"
COMMITS={"houses":"ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3",
         "houses-index-v1":"5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab",
         "houses-entry-index-v2":"e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea",
         "houses-threshold-v1":"f737c298592d4a77d4ff2b44c18de1a3699f26aa"}
FROZEN={"stock-index-v1":(22776,"9c41baa0e0446d14f821420182b5482a340d834a1610209b917fc8ca1ba93acf"),
        "entry-index-v2":(23691,"ecfe9f1b4a98a709fe4400b4786d3e7b7c12e47060a8f5c51f9664c335b3c572")}
C=["du_hujra","gil_i_safed","havlii_bogh"]
VARIANTS={
    "stock-index-v1":[(f"houses-index-v1/{k}_{t}_indexed.glb",f"houses/{k}_{t}.glb")
                      for k in C for t in ("far","near")],
    "entry-index-v2":[(f"houses-entry-index-v2/{k}_entry_near_indexed.glb",f"houses-threshold-v1/near/{k}_near.glb")
                     for k in C]+[(f"houses-threshold-v1/ramps/{k}_threshold.glb",)*2 for k in C]
                      +[(f"houses/{k}_far.glb",)*2 for k in C]
}
TAG=b"OROM-J2-ASSET-1\0"
SCOPE="Exact GLB storage only. Use the separately pinned native intake and collision contracts. Do not ship this ZIP or decoder to the game."
LEVELS=(1,3,6,9)
MAX=2*1024*1024


def need(ok,reason):
    if not ok: raise ValueError(reason)


def sha(x):return hashlib.sha256(x).hexdigest()


def git(x):return hashlib.sha1(f"blob {len(x)}\0".encode()+x).hexdigest()


def jsonbytes(x):
    return (json.dumps(x,ensure_ascii=False,sort_keys=True,separators=(",",":"))+"\n").encode()


def glb(data):
    need(struct.unpack_from("<4sII",data)==(b"glTF",2,len(data)),"GLB header")
    q,k=struct.unpack_from("<I4s",data,12)
    need(k==b"JSON" and q%4==0 and 28+q<len(data),"GLB JSON")
    n,t=struct.unpack_from("<I4s",data,20+q)
    b=data[28+q:]
    need(t==b"BIN\0" and len(b)==n,"GLB BIN")
    d=json.loads(data[20:20+q])
    need(d["buffers"]==[{"byteLength":n}] and
         not ({"extensionsUsed","extensionsRequired","animations","skins","images"}&set(d)),
         "new extension or unexpected standard GLB structure")
    blocks=[]; streams={}; logical={}; count={"glb_bytes":len(data),"bin_bytes":n,
                                             "triangles":0,"primitives":0,"vertex_rows":0}
    for m in d["meshes"]:
        (p,)=m["primitives"]
        need(p.get("mode",4)==4 and set(p["attributes"])=={"POSITION","NORMAL","COLOR_0"},"changed primitives")
        attrs={**p["attributes"],**({"I":p["indices"]} if "indices" in p else {})}
        verts=d["accessors"][attrs["POSITION"]]["count"]
        count["vertex_rows"]+=verts
        count["primitives"]+=1
        for k,a0 in attrs.items():
            a=d["accessors"][a0]; v=d["bufferViews"][a["bufferView"]]
            w={"I":2,"COLOR_0":4,"NORMAL":12,"POSITION":12}[k]
            need("sparse" not in a and "byteStride" not in v and a.get("byteOffset",0)==0
                 and v["buffer"]==0 and a["count"]*w==v["byteLength"],"noncanonical pinned accessor")
            start=v["byteOffset"];end=start+v["byteLength"]
            need(0<=start<end<=len(b),"invalid buffer bound")
            blocks.append((start,end,k,w,a["count"],verts))
            streams[k]=[b[i:i+w] for i in range(start,end,w)]
        rawrows=[p+n+c for p,n,c in zip(streams["POSITION"],streams["NORMAL"],streams["COLOR_0"],strict=True)]
        indices=[struct.unpack("<H",x)[0] for x in streams.pop("I")] if "I" in streams else range(len(rawrows))
        need(len(indices)%3==0 and all(0<=i<verts for i in indices),"foreign index record")
        count["triangles"]+=len(indices)//3
        logical[m.get("name",str(len(logical)))]=[rawrows[i] for i in indices]
    blocks.sort()
    need(len(blocks)==len(d["bufferViews"]) and
         len({(a,b) for a,b,*_ in blocks})==len(blocks),"unused or duplicate view")
    end=0
    for a,z,*_ in blocks:
        need(a>=end and not any(b[end:a]),"nonzero alignment data")
        end=z
    need(not any(b[end:]),"nonzero final padding")
    return data[:28+q],d,b,blocks,logical,count


class Cursor:
    def __init__(self,value):
        self.value=value;self.at=0
    def take(self,k):
        pos=self.at
        need(0<=k<=len(self.value)-pos,"short bounded transfer block")
        self.at=pos+k
        return self.value[pos:pos+k]
    def empty(self):
        return self.at==len(self.value)


def stream_codes(reader,n):
    a=reader.take(n);b=reader.take(n)
    return [x+(y<<8) for x,y in zip(a,b,strict=True)]


def decode_palette(reader,n,w):
    k,=struct.unpack("<H",reader.take(2))
    need(0<k<=n,"wrong palette cardinality")
    ds=reader.take(k*w); table=[ds[i:i+w] for i in range(0,len(ds),w)]
    need(len(set(table))==k,"ambiguous literal palette")
    ids=list(reader.take(n)) if k<=256 else stream_codes(reader,n)
    need(list(dict.fromkeys(ids))==list(range(k)),"unknown/noncanonical palette ordinal")
    return [table[i] for i in ids]


def restore_block(reader,k,w,n,verts):
    if k=="COLOR_0": return reader.take(n*w)
    if k=="NORMAL": return b"".join(decode_palette(reader,n,w))
    if k=="POSITION":
        c0=decode_palette(reader,n,4);c1=decode_palette(reader,n,4);c2=decode_palette(reader,n,4)
        return b"".join(i+j+k for i,j,k in zip(c0,c1,c2,strict=True))
    out=[]; high_water=0
    for code in stream_codes(reader,n):
        need(code<=high_water and (code!=0 or high_water<verts),"unknown decoded index")
        out.append(high_water-code)
        if code==0: high_water+=1
    need(high_water==verts,"incomplete canonical index order")
    return struct.pack(f"<{n}H",*out)


def zip_out(entries,level):
    f=BytesIO()
    with zipfile.ZipFile(f,"w",allowZip64=False) as z:
        for name,payload in entries:
            i=zipfile.ZipInfo(name,(1980,1,1,0,0,0))
            i.create_system=3
            i.external_attr=0o100644<<16
            z.writestr(i,payload,compress_type=zipfile.ZIP_DEFLATED,compresslevel=level)
    return f.getvalue()


def manifest(variant,known):
    return jsonbytes({"format":"OROM off-device DEFLATE transport 1","variant":variant,
                      "request_commit":REQUEST, "source_commits":COMMITS, "scope":SCOPE,
                      "restore":[{"path":n,"bytes":len(known[n]),"sha256":sha(known[n]),"git_blob":GIT[n]}
                                 for n,_ in VARIANTS[variant]]})


def unpack(archive,which,known):
    need(0<len(archive)<MAX,"wrong bounded ZIP size")
    with zipfile.ZipFile(BytesIO(archive)) as z:
        files=z.infolist()
        need([i.filename for i in files]==["transport.json","streams.bin"] and not z.comment,
             "unexpected/duplicate ZIP member")
        for i in files:
            need(i.compress_type==zipfile.ZIP_DEFLATED and i.flag_bits==0 and
                 i.create_system==3 and i.external_attr==0o100644<<16 and not i.extra and not i.comment
                 and 0<i.file_size<MAX and i.date_time==(1980,1,1,0,0,0),"unsupported ZIP metadata")
        check=z.read(files[0]); payload=z.read(files[1])
        need(check==manifest(which,known),"wrong variant, path, byte digest or source revision")
    cursor=Cursor(payload)
    need(cursor.take(len(TAG))==TAG,"wrong stream schema")
    out={}
    for f,_ in VARIANTS[which]:
        ref=known[f]
        head,d,p,spans,m,_=glb(ref)
        need(cursor.take(len(head))==head,"changed exact GLB metadata")
        b=bytearray(len(p))
        for a,z,k,w,n,v in spans:
            decoded=restore_block(cursor,k,w,n,v)
            need(len(decoded)==z-a,"private inverse wrong width")
            b[a:z]=decoded
        raw=head+b
        need(raw==ref and git(raw)==GIT[f],"exact restoration fails physical GLB")
        _,newdoc,_,_,logic,_=glb(raw)
        need(d==newdoc and logic==m,"decoded attributes changed")
        out[f]=raw
    need(cursor.empty(),"trailing data")
    return check,payload,out


def lane_words(words):
    return bytes(i%256 for i in words)+bytes(i>>8 for i in words)


def unique_rows(rows,w):
    chronology=list(dict.fromkeys(rows))
    index={p:j for j,p in enumerate(chronology)}
    positions=[index[p] for p in rows]
    return struct.pack("<H",len(chronology))+b"".join(chronology)+(
        bytes(positions) if len(chronology)<=256 else lane_words(positions))


def replicate_filters(raw):
    hdr,d,bin,spans,m,_=glb(raw)
    packed=[hdr]
    for a,z,k,w,n,v in spans:
        b=bin[a:z]
        if k=="COLOR_0": packed.append(b)
        if k=="NORMAL": packed.append(unique_rows([b[i:i+12] for i in range(0,len(b),12)],12))
        if k=="POSITION":
            for bias in (0,4,8):
                packed.append(unique_rows([b[i+bias:i+bias+4] for i in range(0,len(b),12)],4))
        if k=="I":
            maxref=0; codes=[]
            for i, in struct.iter_unpack("<H",b):
                need(i<=maxref,"inconsistent predicted index input")
                codes.append(maxref-i)
                maxref=max(maxref,i+1)
            need(maxref==v,"missing reference")
            packed.append(lane_words(codes))
    return b"".join(packed)


def stats(files):
    totals={"files":len(files)}
    for _,v in files:
        for k,n in glb(v)[-1].items():
            totals[k]=totals.get(k,0)+n
    return totals


def raw_deflate(data,n):
    z=zlib.compressobj(n,wbits=-15)
    return len(z.compress(data)+z.flush())


def tests(which,archive,meta,payload,known):
    complete=[]
    def reject(name,raw,key=which):
        try:unpack(raw,key,known)
        except (ValueError,zipfile.BadZipFile,struct.error,zlib.error,UnicodeError):
            complete.append(name)
        else:raise ValueError("accepted unsafe archive control: "+name)
    other=next(v for v in VARIANTS if v!=which)
    reject("variant mismatch",archive,other)
    reject("incomplete framing",archive[:-17])
    test=json.loads(meta)
    test["restore"][0]["path"]="unapproved-asset.glb"
    reject("unapproved member destination",zip_out([("transport.json",jsonbytes(test)),("streams.bin",payload)],6))
    test=json.loads(meta); test["restore"][0]["sha256"]="0"*64
    reject("wrong exact GLB digest",zip_out([("transport.json",jsonbytes(test)),("streams.bin",payload)],6))
    reject("unexpected member name",zip_out([("transport.json",meta),("unexpected.bin",payload)],6))
    reject("nested ordinary member not part of variant",zip_out([("transport.json",meta),("streams.bin",payload),("unused/readme.txt",b"test")],6))
    reject("valid ZIP wrong buffer bytes",zip_out([("transport.json",meta),("streams.bin",payload[:-1]+bytes([payload[-1]^1]))],6))
    reject("valid ZIP trailing storage",zip_out([("transport.json",meta),("streams.bin",payload+b"\0")],6))
    return complete


def verify(delivery,root,threshold):
    known={}
    for path,h in GIT.items():
        folder,inside=path.split("/",1)
        base=threshold if folder=="houses-threshold-v1" else root/folder
        f=base/inside
        need(not f.is_symlink() and f.resolve().is_relative_to(base.resolve()),"unexpected local source path")
        data=f.read_bytes()
        need(git(data)==h,"wrong immutable GitHub source "+path)
        known[path]=data
    approved={}
    reported=json.loads((delivery/"evidence.json").read_bytes())["variants"]
    for key,(length,digest) in FROZEN.items():
        archive=(delivery/(key+".zip")).read_bytes()
        need((len(archive),sha(archive))==(length,digest),"wrong frozen transport")
        meta,payload,decoded=unpack(archive,key,known)
        selected=list(decoded.items())
        originals=[(o,known[o]) for _,o in VARIANTS[key]]
        for (pn,p),(on,o) in zip(selected,originals,strict=True):
            new,old=glb(p),glb(o)
            need(new[4]==old[4] and all(new[1][k]==old[1][k] for k in ("nodes","scenes","scene","materials")),
                 "restored indexed art not same ordered triangle attributes")
        altered_payload=TAG+b"".join(replicate_filters(v) for _,v in selected)
        need(altered_payload==payload,"independent exact filtered stream not equal")
        orig_payload=TAG+b"".join(replicate_filters(v) for _,v in originals)
        orig_man=jsonbytes({"comparison":"original art, not the selected indexed tier",
                           "records":[(n,len(v),sha(v),GIT[n]) for n,v in originals]})
        totals={}
        q=reported[key]
        for lev in LEVELS:
            encoded=zip_out([("transport.json",meta),("streams.bin",altered_payload)],lev)
            need(unpack(encoded,key,known)[-1]==decoded,"alternate compression level fails transport")
            if lev==6: need(encoded==archive,"local canonical encoder not byte-identical")
            def ordinary(v,header):return len(zip_out([("contents.json",header),*v],lev))
            def solid(v,header):return len(zip_out([("contents.json",header),("streams.bin",v)],lev))
            totals[str(lev)]={
                "approved_filtered_zip":len(encoded),
                "approved_glbs_independent_raw_deflate":sum(raw_deflate(p,lev) for _,p in selected),
                "approved_zip_per_member":ordinary(selected,meta),
                "approved_zip_solid":solid(b"".join(p for _,p in selected),meta),
                "original_filtered_zip_solid_comparator_only":solid(orig_payload,orig_man),
                "original_glbs_independent_raw_deflate":sum(raw_deflate(p,lev) for _,p in originals),
                "original_zip_per_member":ordinary(originals,orig_man),
                "original_zip_solid":solid(b"".join(p for _,p in originals),orig_man)}
        need(totals==q["zip_and_raw_deflate_bytes_by_level"] and
             stats(selected)==q["approved_and_restored_identical"] and
             stats(originals)==q["source_stats_before_indexing"],"reported comparable byte counts are not exact")
        picked=totals["6"]
        approved[key]={"archive_bytes":len(archive),"archive_sha256":sha(archive),
                       "decoded_stats":stats(selected),
                       "levels":totals,
                       "selected_level6_savings_vs_minimum_ordinary_zip_percent":round(
                          100*(1-len(archive)/min(picked["approved_zip_solid"],picked["approved_zip_per_member"],
                                                  picked["original_zip_solid"],picked["original_zip_per_member"])),4),
                       "no_claim_to_beat_filtered_different_original_source_bytes":picked["original_filtered_zip_solid_comparator_only"],
                       "independent_negative_controls":tests(key,archive,meta,payload,known)}
    return {"source_objects_direct_git_pins":len(GIT),"zlib":zlib.ZLIB_RUNTIME_VERSION,"verified_variants":approved,
            "scope":"Exact off-device GLB transport only. Not a game asset format, APK, native memory, runtime or phone result."}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("delivery","sources","threshold"):p.add_argument(n,type=Path)
    a=p.parse_args()
    print(json.dumps(verify(a.delivery,a.sources,a.threshold),indent=2,sort_keys=True))
