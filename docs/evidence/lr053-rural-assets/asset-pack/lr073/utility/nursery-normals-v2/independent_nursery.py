#!/usr/bin/env python3
"""Independent LR-101 nursery binary and matched-image review. No author writes."""
from argparse import ArgumentParser
from collections import Counter
from copy import deepcopy
from hashlib import sha1,sha256
import json
from pathlib import Path
import math
import struct

from PIL import Image

SOURCE_COMMIT="2f0d20e7989f784fe4de96360f6ca62eda44be57"
PINS={
    "nursery_near.glb":("a838c60de8a274ff3897dc96c3ec4264d7f7ba54","3767be447c213925ae675e049b0b1b2cedac07f6242d606b4829b057b24bc78f",51544),
    "nursery_far.glb":("28551cb018108e737262436ff176a11bedb5a3b0","3cff253fd6c4b34584644a030112062479f4fb9d289e6663751243bfbc5d6027",21564)}
CANDIDATE="nursery-near-normals-v2.glb"
CANDIDATE_SHA="ff3b10588d88ec45006dc1bdef36398c1697146fe67b97cb906a9eecd46118c8"


def need(ok,msg):
    if not ok:
        raise ValueError(msg)


def sha(raw):
    return sha256(raw).hexdigest()


def git(raw):
    return sha1(f"blob {len(raw)}\x00".encode()+raw).hexdigest()


def unpack(raw):
    magic,ver,total,n,typ=struct.unpack_from("<4sIII4s",raw)
    need(magic==b"glTF" and ver==2 and typ==b"JSON" and total==len(raw) and n%4==0,"header")
    length,kind=struct.unpack_from("<I4s",raw,20+n)
    need(28+n+length==len(raw) and kind==b"BIN\x00","embedded payload")
    return json.loads(raw[20:20+n]),raw[28+n:]


def pack(doc,b):
    j=json.dumps(doc,separators=(",",":")).encode()
    j+=b" "*(-len(j)%4)
    return struct.pack("<4sIII4s",b"glTF",2,28+len(j)+len(b),len(j),b"JSON")+j+struct.pack("<I4s",len(b),b"BIN\x00")+b


def records(doc,b):
    u=doc["meshes"][0]["primitives"][0]
    need(set(u["attributes"])=={"POSITION","NORMAL","COLOR_0"} and doc["scene"]==0 and
             doc["scenes"]==[{"nodes":[0]}] and u["material"]==0,"simple graph")
    need(doc["buffers"]==[{"byteLength":len(b)}] and len(doc["accessors"])==len(doc["bufferViews"])==4,
         "buffer count")
    ranges=[]
    rows={}
    for k,i in dict(u["attributes"],indices=u["indices"]).items():
        a=doc["accessors"][i]; v=doc["bufferViews"][a["bufferView"]]
        fmt,typ,component={
            "POSITION":("<3f","VEC3",5126),"NORMAL":("<3f","VEC3",5126),
            "COLOR_0":("<4B","VEC4",5121),"indices":("<H","SCALAR",5123)}[k]
        need((a["type"],a["componentType"],a.get("normalized",False))==(typ,component,k=="COLOR_0"),
             "numeric format")
        width=struct.calcsize(fmt)
        start,end=v["byteOffset"],v["byteOffset"]+v["byteLength"]
        need(v["buffer"]==0 and v["target"]==(34963 if k=="indices" else 34962)
             and 0<=start<end<=len(b) and start%4==0 and "byteStride" not in v and
             "sparse" not in a and not a.get("byteOffset",0) and end-start==a["count"]*width,
             "record range")
        raw=[b[o:o+width] for o in range(start,end,width)]
        rows[k]=(raw,[struct.unpack(fmt,q) for q in raw])
        ranges.append((start,end))
    ranges.sort()
    need(ranges[0][0]==0 and ranges[-1][1]==len(b) and all(a[1]==q[0] for a,q in zip(ranges,ranges[1:])),
         "aliased or unused data")
    n=len(rows["POSITION"][0])
    need(len(rows["NORMAL"][0])==len(rows["COLOR_0"][0])==n and
         all(c[-1]==255 for c in rows["COLOR_0"][1]),"channel length or opaque alpha")
    idx=[i[0] for i in rows["indices"][1]]
    need(len(idx)%3==0 and 0<=min(idx)<=max(idx)<n,"bad triangle indices")
    p=rows["POSITION"][1]; normals=rows["NORMAL"][1]
    need(all(abs(math.hypot(*v)-1)<2e-6 for v in normals),"nonunit normal")
    pos_a=doc["accessors"][u["attributes"]["POSITION"]]
    for rule,f in (("min",min),("max",max)):
        bound=[struct.unpack("<f",struct.pack("<f",x))[0] for x in pos_a[rule]]
        need(bound==list(map(f,zip(*p))),"declared bounds drift")
    return rows,idx


def dot(a,b):
    return sum(x*y for x,y in zip(a,b,strict=True))


def sub(a,b):
    return tuple(x-y for x,y in zip(a,b,strict=True))


def cross(u,v):
    x,y,z=u; a,b,c=v
    return y*c-z*b,z*a-x*c,x*b-y*a


def unit(v):
    d=math.hypot(*v)
    need(d>1e-12 and math.isfinite(d),"degenerate triangle/tangent")
    return tuple(x/d for x in v)


def facing(rows,idx):
    data,faces=[],[]
    p=rows["POSITION"][1]
    n=rows["NORMAL"][1]
    for off in range(0,len(idx),3):
        i,j,k=idx[off:off+3]
        f=unit(cross(sub(p[j],p[i]),sub(p[k],p[i])))
        data.extend(dot(n[x],f) for x in (i,j,k))
        faces.append(f)
    return data,faces


def verified(raw,new,far):
    source,b=unpack(raw)
    candidate,nb=unpack(new)
    distant,fb=unpack(far)
    old,ix=records(source,b)
    current,jx=records(candidate,nb)
    remote,kx=records(distant,fb)
    need(source["materials"]==candidate["materials"]==distant["materials"] and
         source["materials"][0]["alphaMode"]=="OPAQUE" and
         not source["materials"][0].get("doubleSided",False) and
         "normalTexture" not in source["materials"][0],"two tiers material drift")
    need(candidate["asset"]=={"version":"2.0","generator":"OROM LR-101 bounded corner normals"},"generator")
    # Entire scene graph/integration metadata exact. The only JSON edits
    # outside generator are counts and address/lengths needed by row splits.
    for k,v in source.items():
        if k not in {"asset","buffers","bufferViews","accessors"}:
            need(candidate[k]==v,"unexpected glTF graph/doc edit: "+k)
    for a,z in zip(source["accessors"],candidate["accessors"],strict=True):
        need({k:v for k,v in a.items() if k!="count"}=={k:v for k,v in z.items() if k!="count"},
             "accessor interface drift")
    for a,z in zip(source["bufferViews"],candidate["bufferViews"],strict=True):
        need({k:v for k,v in a.items() if k not in {"byteOffset","byteLength"}}==
             {k:v for k,v in z.items() if k not in {"byteOffset","byteLength"}},"buffer view interface drift")
    old_d,faces=facing(old,ix)
    new_d,faces2=facing(current,jx)
    far_d,_=facing(remote,kx)
    hits=[i for i,d in enumerate(old_d) if d < -.0001]
    need(len(hits)==194 and len({i//3 for i in hits})==151 and len({ix[i] for i in hits})==164,
         "wrong old reversed-corner witness")
    ids=set(hits)
    vertices=len(old["POSITION"][0])
    total=len(current["POSITION"][0])
    need((len(ix),len(jx),len(kx),vertices,total,len(remote["POSITION"][0]))==
         (4404,4404,828,1487,1681,672),"changed budgets")
    for k in ("POSITION","NORMAL","COLOR_0"):
        need(old[k][0]==current[k][0][:vertices],"authored prefix changed: "+k)
    extra=[]
    miny=1.
    maxangle=0.
    gap=0.
    for i,(a,b) in enumerate(zip(ix,jx,strict=True)):
        need(all(old[k][0][a]==current[k][0][b] for k in ("POSITION","COLOR_0")),
             "ordered paint, position or winding drift")
        if i not in ids:
            need(a==b and old["NORMAL"][0][a]==current["NORMAL"][0][b],"valid corner changed")
            continue
        need(b==vertices+len(extra),"wrong split-corner order")
        raw_n=old["NORMAL"][1][a]
        result=current["NORMAL"][1][b]
        f=faces[i//3]
        miny=min(miny,old["POSITION"][1][a][1])
        # Independent tangent coordinates: cross to tangent plane, then
        # cross back. This preserves directional intent without assuming
        # the author arithmetic or float32 implementation.
        t=unit(cross(f,cross(raw_n,f)))
        reconstructed=tuple(math.sqrt(1-.22*.22)*d+.22*e for d,e in zip(t,f,strict=True))
        error=max(abs(x-y) for x,y in zip(reconstructed,result,strict=True))
        gap=max(gap,error)
        need(error<7e-8 and .2199999<new_d[i]<.2200001,"edited corner changed intent")
        maxangle=max(maxangle,math.degrees(math.acos(max(-1.,min(1.,dot(raw_n,result))))))
        extra.append(b)
    need(.09<miny<.092 and faces==faces2 and min(new_d)>0 and min(far_d)>=-.0001,"repair scope/far")
    return {"triangles_near_far":[len(ix)//3,len(kx)//3],
            "faces_affected":len({i//3 for i in hits}),"independent_reversed_counts":[len(hits),0,0],
            "exact_position_color_winding_corners":len(ix),"exact_preserved_unaffected_normals":len(ix)-len(hits),
            "split_rows_with_exact_original_positions_colors":len(extra),"min_affected_y_m":round(miny,9),
            "far_min_geometric_dot":round(min(far_d),9),
            "old_min_geometric_dot":round(min(old_d),9),"new_min_geometric_dot":round(min(new_d),9),
            "largest_angle_from_original_deg":round(maxangle,6),"max_tangent_formula_component_error":gap,
            "added_bytes":len(new)-len(raw),"remaining_unreferenced_pre_split_rows":vertices-len(set(jx)&set(range(vertices)))}

def negatives(near,new,far):
    rejected=[]
    def no(tag,fn):
        try:
            fn()
        except (ValueError,struct.error):
            rejected.append(tag)
            return
        raise ValueError("accepted negative "+tag)
    d,raw=unpack(new)
    p=d["meshes"][0]["primitives"][0]
    nr,idx=records(d,raw)
    old_d,old_bin=unpack(near)
    old,old_ids=records(old_d,old_bin)
    n=len(old["POSITION"][0])
    edited=next(i for i,v in enumerate(idx) if v>=n)
    untouched=next(i for i,v in enumerate(idx) if v<n)
    bad_vertex=idx[edited]
    def data_at(k,i):
        at=p["indices"] if k=="indices" else p["attributes"][k]
        v=d["bufferViews"][d["accessors"][at]["bufferView"]]
        w={"POSITION":12,"NORMAL":12,"COLOR_0":4,"indices":2}[k]
        return v["byteOffset"]+w*i,w
    def edit(k,i,rec):
        off,l=data_at(k,i)
        need(l==len(rec),"control width")
        buf=bytearray(raw)
        buf[off:off+l]=rec
        return pack(d,buf)
    no("stock near does not count as repair",lambda:verified(near,near,far))
    no("no substituted far",lambda:verified(near,far,far))
    no("leave one reversed corner",lambda:verified(near,
        edit("NORMAL",bad_vertex,old["NORMAL"][0][old_ids[edited]]),far))
    no("one unaffected normal changed",lambda:verified(near,
        edit("NORMAL",idx[untouched],struct.pack("<3f",0,1,0)),far))
    no("duplicate loses corrective index",lambda:verified(near,
        edit("indices",edited,struct.pack("<H",old_ids[edited])),far))
    sw=bytearray(raw)
    off,_=data_at("indices",0)
    sw[off:off+4]=sw[off+2:off+4]+sw[off:off+2]
    no("triangle winding reversed",lambda:verified(near,pack(d,sw),far))
    rgba=list(nr["COLOR_0"][1][bad_vertex])
    rgba[0]^=1
    no("split-corner RGB edit",lambda:verified(near,
        edit("COLOR_0",bad_vertex,bytes(rgba)),far))
    r=deepcopy(d)
    r["materials"][0]["doubleSided"]=True
    no("mask by double-sided material",lambda:verified(near,pack(r,raw),far))
    r=deepcopy(d)
    r["nodes"][0]["translation"]=[.01,0,0]
    no("origin shift",lambda:verified(near,pack(r,raw),far))
    no("far digest drift",lambda:need(sha(far[:-1]+bytes([far[-1]^1]))==PINS["nursery_far.glb"][1],
                                      "invalid far companion"))
    return rejected


def witness(folder,frozen,claim):
    keys=("stock_near_studio","normal_v2_near_studio","stock_near_facing","normal_v2_near_facing")
    readback={}
    decoded={}
    pixels={}
    for role in keys:
        p=folder/(role+".png")
        pinned=frozen/(role+".png")
        need(sha(pinned.read_bytes())==claim["input_render_sha256"][role],"authored render pin changed")
        readback[role]=sha(p.read_bytes())
        with Image.open(p) as im:
            need(im.size==(224,192) and im.mode=="RGBA","unmatched camera raster")
            with Image.open(pinned) as expected:
                need(expected.mode==im.mode and expected.size==im.size and expected.tobytes()==im.tobytes(),
                     "decoded rendered pixels drift")
            decoded[role]=sha(im.tobytes())
            pixels[role]=list(struct.iter_unpack("<4B",im.tobytes()))
    alpha=[p[3] for p in pixels[keys[0]]]
    need(all(alpha==[p[3] for p in pix] for pix in pixels.values()),"silhouette changed")
    def red(key):
        return sum(4*r>7*g and 10*r>17*b and r>160 and a>245 for r,g,b,a in pixels[key])
    before,after=red(keys[2]),red(keys[3])
    changed=sum(a[3]>245 and max(abs(x-y) for x,y in zip(a[:3],b[:3],strict=True))>=6
                for a,b in zip(pixels[keys[0]],pixels[keys[1]],strict=True))
    need((before,after,changed)==(100,0,379) and sum(a>245 for a in alpha)==15606,
         "same-camera witness drift")
    im=json.loads((folder/"blender-import.json").read_bytes())
    need(im==claim["blender_import"] and [im["objects"][tag]["reversed_corner_normals"]
         for tag in ("stock_near","normal_v2_near","stock_far")]==[194,0,0],"Blender import receipts differ")
    return {"same_mask_alpha_sha256":sha(bytes(alpha)),"opaque_pixels":15606,
            "visible_diagnostic_red":[before,after],"material_light_changed_pixels":changed,
            "same_view_rgba_hashes":decoded,"peer_png_wrapper_sha256":readback,"blender":im["blender"],
            "authored_render_replay":"decoded pixel bytes exact; timestamp-bearing PNG metadata may differ"}


def cross_assets(asset_root,legacy_lock):
    pin=legacy_lock.read_bytes()
    need(sha(pin)=="5b8fc5e68126a1409be6bc048ecc4545af34be12b34c62c973233806eb9da5c6",
         "wrong independent LR-084 lock")
    meta={name:record for group in json.loads(pin)["packages"] for name,record in group["files"].items()}
    paths=[p for d in ("lr071","lr072","lr073") for p in (asset_root/d).rglob("*.glb")]
    atlas=asset_root/"lr071"/"panj_study_atlas.png"
    all_files=paths+[atlas]+sorted((asset_root/"lr074").glob("*.png"))+[asset_root/"lr074"/"inventory.json"]
    need(len(all_files)==88 and len(paths)==62,"not exact 88-source input set")
    for path in all_files:
        rel="assets/rural/reference_pack_lr053/"+path.relative_to(asset_root).as_posix()
        r=path.read_bytes()
        need(meta[rel]==["100644",git(r),len(r)],"legacy source differs")
    textured={}
    for path in paths:
        spec,b=unpack(path.read_bytes())
        need(not any("normalTexture" in q for q in spec["materials"]),"unapproved material normal map")
        if "images" not in spec:
            continue
        m,=spec["meshes"]
        p,=m["primitives"]
        t,=spec["textures"]
        need(p["attributes"]["TEXCOORD_0"]>=0 and spec["materials"][p["material"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]==0
             and t=={"sampler":0,"source":0},"texture/sampler routing")
        s,=spec["samplers"]
        need(s=={"magFilter":9729,"minFilter":9729,"wrapS":33071,"wrapT":33071},"sampler needs legacy clamp")
        im,=spec["images"]
        v=spec["bufferViews"][im["bufferView"]]
        off=v["byteOffset"]
        raw=b[off:off+v["byteLength"]]
        need(raw==atlas.read_bytes(),"incorrect embedded atlas")
        origin=spec["accessors"][p["indices"]]
        ac=spec["accessors"][p["attributes"]["TEXCOORD_0"]]
        need(ac["normalized"] is True and ac["componentType"]==5123 and ac["type"]=="VEC2","unorm16 UV")
        v=spec["bufferViews"][ac["bufferView"]]
        o=v["byteOffset"]+ac.get("byteOffset",0)
        data=struct.unpack_from("<"+"H"*(2*ac["count"]),b,o)
        uv=[(128*u/65535.,64*w/65535.) for u,w in zip(data[::2],data[1::2],strict=True)]
        v=spec["bufferViews"][origin["bufferView"]]
        need(origin["componentType"]==5123,"near index form")
        seq=struct.unpack_from("<"+"H"*origin["count"],b,v["byteOffset"]+origin.get("byteOffset",0))
        cells=set(); padding=32.; minimum_area=1e12
        for a0,b0,c0 in zip(seq[::3],seq[1::3],seq[2::3]):
            a,b,c=uv[a0],uv[b0],uv[c0]
            bins={(int(x//32.),int(y//32.)) for x,y in (a,b,c)}
            need(len(bins)==1,"triangle crossing atlas tile")
            q,r=bins.pop()
            need(0<=q<=3 and 0<=r<=1,"out-of-atlas UV")
            cells.add(q+4*r)
            for x,y in (a,b,c):
                u,v=x-32*q,y-32*r
                padding=min(padding,u,v,32-u,32-v)
            determinant=abs((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))
            minimum_area=min(minimum_area,determinant)
        need(padding>1.49 and minimum_area>.001,"atlas margin or degenerate triangle")
        stem=path.stem.removesuffix("_near")
        ff,_=unpack(path.with_name(stem+"_far.glb").read_bytes())
        need("images" not in ff and "textures" not in ff and all(
             "TEXCOORD_0" not in r["attributes"] for m in ff["meshes"] for r in m["primitives"]),
             "far unexpectedly needs atlas")
        textured[stem]={"triangle_uv_records":len(seq)//3,"texture_tiles":sorted(cells),
                        "min_border_texels":round(padding,6),"min_abs_uv_determinant_texels2":minimum_area}
    need({k:v["texture_tiles"] for k,v in textured.items()}==
         {"jar_redslip":[5,6],"maize_archleaf":[0,1,2,3,7],"verge_alluvium":[4]},"expected atlas cell usage")
    return {"exact_legacy_files":len(all_files),"exact_legacy_glbs":len(paths),
            "legacy_atlas_sha256":sha(atlas.read_bytes()),"textured_near_triangles":textured}


def main():
    cli=ArgumentParser(description=__doc__)
    cli.add_argument("--stock",type=Path,required=True)
    cli.add_argument("--candidate",type=Path,required=True)
    cli.add_argument("--renders",type=Path)
    cli.add_argument("--frozen-renders",type=Path)
    cli.add_argument("--asset-root",type=Path)
    cli.add_argument("--legacy-lock",type=Path)
    args=cli.parse_args()
    data={f:(args.stock/f).read_bytes() for f in PINS}
    need(all((git(r),sha(r),len(r))==PINS[n] for n,r in data.items()),"not exact approved source")
    new=(args.candidate/CANDIDATE).read_bytes()
    need(sha(new)==CANDIDATE_SHA,"not the reviewed near")
    a,b=(data["nursery_"+t+".glb"] for t in ("near","far"))
    evidence=verified(a,new,b)
    verdict={"source_commit":SOURCE_COMMIT,"stock_git_pins":{n:m[0] for n,m in PINS.items()},
             "candidate_sha256":sha(new),"recomputed_binary":evidence,
             "negative_controls":negatives(a,new,b),
             "scope":"CPU source attributes and desktop imported/paired visual witness only. "
                      "No change to placement or proof of native/Android rendering."}
    if args.renders:
        claim=json.loads((args.candidate/"blender-render-evidence.json").read_bytes())
        need(args.frozen_renders is not None,"frozen author render files required")
        verdict["paired_visual_witness"]=witness(args.renders,args.frozen_renders,claim)
    if args.asset_root or args.legacy_lock:
        need(args.asset_root and args.legacy_lock,"legacy asset root requires exact lock")
        verdict["independent_legacy_anchors"]=cross_assets(args.asset_root,args.legacy_lock)
    print(json.dumps(verdict,sort_keys=True,indent=2))


if __name__=="__main__":
    main()
