#!/usr/bin/env python3
"""Exact two-tier clinic atlas sharing. Optional source candidates; offline replay only."""
from argparse import ArgumentParser
from collections import Counter
from copy import deepcopy
from dataclasses import dataclass
from hashlib import sha1,sha256
import json
from pathlib import Path
import struct
import zlib

HERE = Path(__file__).resolve().parent
COMMIT = "8e6b7fefacc2710a685c742ac873347f978f840e"
REQUEST = "b402a920d00f62de5029602d6838eff4b93b6097"
PINS = {
    "near":("d94e91827ba48ada3b057d30407c560b3ddd0db8",
            "95d69f9bb6878f48302cffa07f92447814d78e5c4aea8e2f3d463e02433f4732",369108,5880,2),
    "far":("7cb6652730ded69db92c6fb92db1df0293fbf9af",
           "d953a4da3cdc0dfc36dd0dfb60f99db21bfa165b397edbbca5b64833844f0a58",86000,1336,2),
}
PNG = "suman-enamel.png"
ATLAS_SHA = "c9b8826190bda76e7be976c60594a82d48e54fdbbcb9138e46edc5f02fd38ea8"
RGB_SHA = "9e1d279c60455efdd68a7b2641d1d64c4d60e747d37ae9c47b36266b6a7d35dd"
SAMPLER = {"magFilter":9728,"minFilter":9987,"wrapS":33071,"wrapT":33071}
KIND = ("near","far")
WIDTHS = {"POSITION":("VEC3",5126,12),"NORMAL":("VEC3",5126,12),
          "TEXCOORD_0":("VEC2",5126,8),"COLOR_0":("VEC4",5121,4),"indices":("SCALAR",5123,2)}


def need(ok,why):
    if not ok:
        raise ValueError(why)


def sha(raw):
    return sha256(raw).hexdigest()


def git(raw):
    return sha1(f"blob {len(raw)}\x00".encode()+raw).hexdigest()


def doc(x):
    return (json.dumps(x,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False)+"\n").encode()


def minified(x):
    return (json.dumps(x,separators=(",",":"),ensure_ascii=False,allow_nan=False)+"\n").encode()


def name(tier,ext):
    return f"suman_{tier}.{ext}"


def read(root,file,size=None):
    p=root/file
    need(not root.is_symlink() and not p.is_symlink() and p.is_file() and
         p.resolve().is_relative_to(root.resolve()),"expected regular local file: "+file)
    if size is not None:
        need(p.stat().st_size==size,"wrong file length: "+file)
    return p.read_bytes()


def unpack(raw):
    need(struct.unpack_from("<4sII",raw)==(b"glTF",2,len(raw)),"GLB version or length")
    n,tag=struct.unpack_from("<I4s",raw,12)
    need(n%4==0 and 28+n<len(raw) and tag==b"JSON","GLB metadata")
    j=json.loads(raw[20:20+n])
    z,tag=struct.unpack_from("<I4s",raw,20+n)
    need(tag==b"BIN\x00" and 28+n+z==len(raw) and z%4==0,"GLB payload")
    return j,raw[28+n:]


@dataclass(frozen=True)
class Source:
    parsed: dict
    geometry: bytes
    png: bytes
    original: bytes
    cost: dict


def normalize(j,tier,n):
    y=deepcopy(j)
    y["bufferViews"].pop()
    y["images"]=[{"uri":PNG}]
    y["buffers"]=[{"byteLength":n,"uri":name(tier,"bin")}]
    return y


def mesh_cost(d,payload,tier):
    need(d["nodes"]==[{"name":"Suman_"+tier,"mesh":0}] and d["scenes"]==[{"nodes":[0]}]
         and d["scene"]==0 and len(d["meshes"])==1,"tier scene identity")
    p=d["meshes"][0]["primitives"]
    need(len(p)==2 and len(d["materials"])==2 and d["materials"][1]["pbrMetallicRoughness"]["baseColorTexture"]=={"index":0},
         "model's body/enamel material slots")
    need(d["materials"][0]["pbrMetallicRoughness"].get("baseColorTexture") is None,"extra atlas consumer")
    used,ranges=set(),[]
    cost=Counter()
    for m,q in enumerate(p):
        aa=q["attributes"]
        want={"POSITION","NORMAL","COLOR_0"} if m==0 else {"POSITION","NORMAL","TEXCOORD_0"}
        need(set(aa)==want and q["material"]==m and q.get("mode",4)==4,"primitive contract")
        n=d["accessors"][aa["POSITION"]]["count"]
        for attr,i in {**aa,"indices":q["indices"]}.items():
            a=d["accessors"][i]
            view=d["bufferViews"][a["bufferView"]]
            shape,ctype,width=WIDTHS[attr]
            sz=a["count"]
            o=view["byteOffset"]
            # Handle the exact fixture's normalized RGBA8 in the body.
            need((a["type"],a["componentType"],a.get("normalized",False))==(shape,ctype,attr=="COLOR_0")
                 and view["buffer"]==0 and not a.get("byteOffset",0) and "byteStride" not in view
                 and view["byteLength"]==sz*width and 0<=o<o+sz*width<=len(payload)
                 and i not in used,"wrong attribute format")
            ranges.append((o,o+sz*width));used.add(i)
            if attr=="indices":
                ids=struct.unpack_from(f"<{sz}H",payload,o)
                need(sz%3==0 and max(ids)<n and min(ids)>=0,"index count or range")
                cost.update({"corners":sz,"triangles":sz//3})
            else:
                need(sz==n,"selected attribute rows")
                if attr=="TEXCOORD_0":
                    uv=[struct.unpack_from("<2f",payload,o+i*8) for i in range(n)]
                    need(all(0.<=x<=1. and 0.<=y<=1. for x,y in uv),"out-of-atlas texel")
                    cost["uv_rows"]=sz
                    cost["uv_sha256"]=sha(payload[o:o+sz*width])
        cost.update({"primitives":1,"vertex_rows":n})
    need(len(used)==len(d["accessors"]) and len(ranges)==len(d["bufferViews"]),"unused accessors or views")
    end=0
    for lo,hi in sorted(ranges):
        need(lo==(end+3)&~3 and not any(payload[end:lo]),"overlapping records or nonzero padding")
        end=hi
    need(len(payload)==((end+3)&~3) and not any(payload[end:]),"unexpected BIN tail")
    need((cost["triangles"],cost["primitives"])==PINS[tier][3:],"wrong tier budget")
    cost["geometry_bytes"]=len(payload)
    return dict(cost)


def load_source(root):
    result = {}
    for t in KIND:
        oid,digest,n,_,_=PINS[t]
        raw=read(root,name(t,"glb"),n)
        need(sha(raw)==digest and git(raw)==oid,"not the exact frozen source for "+t)
        d,buf=unpack(raw)
        need(d["images"]==[{"bufferView":len(d["bufferViews"])-1,"mimeType":"image/png"}]
             and d["textures"]==[{"source":0,"sampler":0}] and d["samplers"]==[SAMPLER]
             and d["buffers"]==[{"byteLength":len(buf)}],"exact source texture contract")
        section=d["bufferViews"][-1]
        off=section["byteOffset"]
        need(section=={"buffer":0,"byteOffset":off,"byteLength":996} and off%4==0 and off+996==len(buf),
             "unknown appended PNG layout")
        payload,atlas=buf[:off],buf[off:]
        need(sha(atlas)==ATLAS_SHA,"wrong PNG")
        cost=mesh_cost(normalize(d,t,len(payload)),payload,t)
        result[t]=Source(d,payload,atlas,raw,cost)
    need(result["near"].png==result["far"].png and
         result["near"].parsed["materials"]==result["far"].parsed["materials"],"not a shareable atlas pair")
    return result


def raw_rgb(png):
    need(png[:8]==b"\x89PNG\r\n\x1a\n","expected PNG")
    o=8; comp=bytearray();wh=None;end=False
    while o<len(png):
        n,tag=struct.unpack_from(">I4s",png,o)
        datum=png[o+8:o+8+n]
        stored,=struct.unpack_from(">I",png,o+8+n)
        need(zlib.crc32(tag+datum)==stored,"PNG CRC")
        if tag==b"IHDR":
            need(o==8 and n==13,"PNG header order")
            w,h,bits,channels,z,f,i=struct.unpack(">IIBBBBB",datum)
            need((w,h,bits,channels,z,f,i)==(512,128,8,2,0,0,0),"fixed RGB8 atlas shape")
            wh = (w,h)
        elif tag==b"IDAT":
            need(wh is not None,"unexpected IDAT order")
            comp+=datum
        elif tag==b"IEND":
            need(n==0 and o+12==len(png),"PNG end")
            end=True
        else:
            raise ValueError("unexpected PNG color/ancillary chunks")
        o+=n+12
    need(wh and comp and end,"incomplete PNG")
    w,h=wh
    stride=1+w*3
    z=zlib.decompressobj()
    raw=z.decompress(comp,h*stride+1)
    need(len(raw)==h*stride and z.eof and not z.unused_data,"invalid decompression bounds")
    pixels=bytearray(w*h*3)
    for y in range(h):
        block=raw[y*stride:(y+1)*stride]
        kind=block[0]
        need(0<=kind<=4,"unknown PNG scanline type")
        offset=y*w*3
        for x,v in enumerate(block[1:]):
            a=pixels[offset+x-3] if x>=3 else 0
            b=pixels[offset+x-w*3] if y else 0
            c=pixels[offset+x-w*3-3] if x>=3 and y else 0
            p=a+b-c
            u,vb,vc=(abs(p-vv) for vv in (a,b,c))
            best=a if u<=vb and u<=vc else b if vb<=vc else c
            pixels[offset+x]=(v+(0,a,b,(a+b)//2,best)[kind])&255
    return w,h,bytes(pixels)


def chain(png):
    """Materialize each complete RGBA8 mip. Offline integer box reference, not engine mips."""
    w,h,p=raw_rgb(png)
    rgba=bytearray(w*h*4)
    for i in range(3):
        rgba[i::4]=p[i::3]
    rgba[3::4]=b"\xff"*(w*h)
    out=[(w,h,bytes(rgba))]
    while (w,h)!=(1,1):
        nw,nh=max(1,w//2),max(1,h//2)
        dst=bytearray(nw*nh*4)
        for y in range(nh):
            for x in range(nw):
                region=[4*(yy*w+xx) for yy in (2*y,min(h-1,2*y+1)) for xx in (2*x,min(w-1,2*x+1))]
                for c in range(4):
                    dst[4*(y*nw+x)+c]=(sum(rgba[p+c] for p in region)+2)//4
        out.append((nw,nh,bytes(dst)))
        w,h,rgba=nw,nh,dst
    return out


def extract_candidate(candidate,tier,old):
    j=json.loads(candidate[name(tier,"gltf")])
    b=candidate[name(tier,"bin")]
    img=candidate[PNG]
    need(j==normalize(old.parsed,tier,len(old.geometry)), "scene, attributes, material, texture binding or paths drift: "+tier)
    need(b==old.geometry and mesh_cost(j,b,tier)==old.cost,"geometry/UV or budget drift: "+tier)
    need(img==old.png,"nonidentical atlas")
    p=deepcopy(j)
    p["images"]=old.parsed["images"]
    p["bufferViews"].append(old.parsed["bufferViews"][-1])
    p["buffers"]=old.parsed["buffers"]
    need(p==old.parsed,"nonreversible graph")
    # The source JSON chunk (with its exact padding) remains independently pinned.
    original=old.original
    n=struct.unpack_from("<I",original,12)[0]
    restore=original[:28+n]+b+img
    need(restore==original,"nonreversible original GLB")
    return restore

def create(old):
    png=old["near"].png
    candidate={PNG:png}
    for t,x in old.items():
        candidate[name(t,"bin")]=x.geometry
        candidate[name(t,"gltf")]=minified(normalize(x.parsed,t,len(x.geometry)))
    widths,rows,rgb=raw_rgb(png)
    need(sha(rgb)==RGB_SHA,"unexpected decoded RGB")
    steps=chain(png)
    all_levels=sum(len(px) for _,_,px in steps)
    need((widths,rows)==(512,128) and len(steps)==10 and all_levels==349532,
         "incomplete mip chain")
    for t,x in old.items():
        need(extract_candidate(candidate,t,x)==x.original and chain(x.png)==steps,
             "source and shared mip differ")
    proof={"schema":"orom.lr101.clinic-mip-reference-v1", "target":"RGBA8",
           "base_rgb_sha256":sha(rgb),"base_png_sha256":sha(png),"base_png_bytes":len(png),
           "decoded_texels_and_mips_identical":True,
           "mip_algorithm":"Exact pinned RGB8 source, opaque alpha; reference 2×2 integer box with edge clamp. "
                           "The producer is not the game's color-management or hardware mip pipeline.",
           "mip_levels":[{"level":i,"width":w,"height":h,"rgba8_bytes":len(p),"sha256":sha(p)}
                         for i,(w,h,p) in enumerate(steps)],
           "both_resident_reference_payload_bytes":{"original_two_separate_textures":2*all_levels,
                    "shared_one_texture":all_levels,"saved":all_levels},
           "one_resident_reference_payload_bytes":{"original":all_levels,
                    "shared":all_levels,"saved":0},
           "per_tier_geometry_byte_exact":{t:x.cost for t,x in old.items()},
           "asset_files_only_bytes":{"before_two_glbs":sum(len(x.original) for x in old.values()),
                                      "after_two_gltf_two_bin_one_png":sum(map(len,candidate.values()))},
           "scope":"Exact CPU-side payload measurement; no allocation overhead, GPU driver compression, "
                   "cache guarantee, native import, framerate or A35 result."}
    receipt=doc(proof)
    selector={"schema":"orom.lr101.clinic-shared-atlas-v1","owner_request_commit":REQUEST,
              "source_commit":COMMIT,
              "source_exact":{name(t,"glb"):{"sha256":PINS[t][1],"git_blob":PINS[t][0],"bytes":PINS[t][2]}
                              for t in KIND},
              "candidate_exact":{f:{"bytes":len(p),"sha256":sha(p)} for f,p in candidate.items()},
              "selected_graphs":{t:name(t,"gltf") for t in KIND},
              "shared_texture_path":PNG,"sampler":SAMPLER,"mip_reference_sha256":sha(receipt),
              "fixed_collision_reference":{
                  "commit":"04ad5381a6babcd1660f4a0ce921ead7d085ff93",
                  "file":"clinic-porch-v2/clinic-proxies-v2.json",
                  "sha256":"29f45094321b2904c72d845056cba45edc63330e1f3d996c7cd2c7b870984fa3",
                  "git_blob":"07e767af4e3d5867b106c7825fcfcba348852d5a",
                  "fixed_boxes_in_separate_contract":21},
              "selection":"Only one visible LOD; retain near before visibility, approach, occupancy or uncertainty. "
                          "Never mix visual pairs. Visual rollback restores both exact embedded GLB visuals only; "
                          "retain the separately approved 21-box porch, route and occupancy contracts. Do not "
                          "re-enable the obsolete broad porch collider. Defer the site if native intake is incompatible.",
              "activation_hold":"Require actual intake to prove one texture object for both tier resources, with "
                                "same sRGB, dimensions, alpha, mip chain, filtering and visual result, using the "
                                "native uploader. Verify real memory and queues/deferred loads at chosen settings. "
                                "If it duplicates, regenerates differently, cannot find the canonical PNG or "
                                "fails any visual/visibility/collision gate, do not activate."}
    return dict(candidate,**{"mip-evidence.json":receipt,"shared-atlas-contract.json":doc(selector)})


def checked_existing(root,expected):
    products={}
    for f,t in expected.items():
        got=read(root,f,len(t))
        need(got==t,"candidate readback mismatch: "+f)
        products[f]=got
    return products


def controls(old,built):
    failures=[]
    def refuse(label,fn):
        try:
            fn()
        except (ValueError,KeyError,IndexError,struct.error):
            failures.append(label)
            return
        raise ValueError("accepted guard mutation: "+label)

    for t,x in old.items():
        file=name(t,"gltf")
        r=json.loads(built[file])
        other="far" if t=="near" else "near"
        refuse(t+":wrong_lod",lambda:extract_candidate({**built,file:built[name(other,"gltf")]},t,x))
        refuse(t+":missing_shared_atlas",lambda:extract_candidate({k:p for k,p in built.items() if k!=PNG},t,x))
        refuse(t+":changed_atlas_bytes",lambda:extract_candidate({**built,PNG:built[PNG][:-1]+bytes([built[PNG][-1]^1])},t,x))
        for mode in ("split_atlas_path","wrong_mip_filter","body_translation","different_color","duplicate_visible_scene",
                     "legacy_embedded_uri","broken_buffer_path"):
            modified=deepcopy(r)
            if mode=="split_atlas_path":
                modified["images"][0]["uri"]="suman-enamel-copy.png"
            elif mode=="wrong_mip_filter":
                modified["samplers"][0]["minFilter"]=9729
            elif mode=="body_translation":
                modified["nodes"][0]["translation"]=[0,.01,0]
            elif mode=="different_color":
                modified["materials"][1]["pbrMetallicRoughness"]["baseColorFactor"]=[.9,1,1,1]
            elif mode=="duplicate_visible_scene":
                modified["scenes"][0]["nodes"].append(0)
            elif mode=="legacy_embedded_uri":
                modified["images"]=x.parsed["images"]
            else:
                modified["buffers"][0]["uri"]=name(other,"bin")
            refuse(t+":"+mode,lambda:extract_candidate({**built,file:minified(modified)},t,x))
        for attr,mi in (("POSITION",0),("NORMAL",0),("COLOR_0",0),("TEXCOORD_0",1),("indices",1)):
            p=r["meshes"][0]["primitives"][mi]
            a=p["indices"] if attr=="indices" else p["attributes"][attr]
            start=r["bufferViews"][r["accessors"][a]["bufferView"]]["byteOffset"]
            raw=bytearray(built[name(t,"bin")])
            raw[start]^=1
            refuse(t+":"+attr+"_bytes_drift",lambda:extract_candidate({**built,name(t,"bin"):bytes(raw)},t,x))
    report=json.loads(built["mip-evidence.json"])
    report["mip_levels"].pop()
    refuse("incomplete_mip_declared",lambda:need(doc(report)==built["mip-evidence.json"],"wrong receipt"))
    return failures


def main():
    cli=ArgumentParser(description=__doc__)
    cli.add_argument("--source",type=Path,required=True,help="two immutable clinic GLBs")
    cli.add_argument("--output",type=Path,help="absent destination; default verifies adjacent files")
    opts=cli.parse_args()
    old=load_source(opts.source)
    result=create(old)
    refusals=controls(old,result)
    if opts.output:
        out=opts.output.resolve()
        need(not opts.output.is_symlink() and not out.is_relative_to(opts.source.resolve())
             and not out.is_relative_to(HERE),"preserve all source and package folders")
        out.mkdir(parents=True,exist_ok=False)
        for f,p in result.items():
            with (out/f).open("xb") as q:
                q.write(p)
    else:
        out=HERE
    actual=checked_existing(out,result)
    for t,x in old.items():
        need(extract_candidate(actual,t,x)==x.original,"GLB readback")
    print("PASS: exact two-tier round trip, one atlas, ten identical complete mips,",len(refusals),"guards")
    print(json.dumps({"controls":refusals,"manifest_sha256":sha(result["shared-atlas-contract.json"]),
                      "mip_evidence_sha256":sha(result["mip-evidence.json"])},sort_keys=True))


if __name__=="__main__":
    main()
