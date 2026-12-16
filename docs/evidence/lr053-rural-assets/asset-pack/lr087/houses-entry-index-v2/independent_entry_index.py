#!/usr/bin/env python3
"""Independent LR-093 corrected-near expansion and v2 overhead binding.
Does not import the build or author's verifier; Python 3.10+ standard library.
"""
import argparse
from copy import deepcopy
from hashlib import sha1,sha256
import json
import math
from pathlib import Path
import struct

MOBILE="5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab"
THRESHOLD="f737c298592d4a77d4ff2b44c18de1a3699f26aa"
STOCK="ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3"
ENTRY_SHA="3056c1b958db682083ce40df50a72b0861ae5401733f3b63360529bba60f5aba"
OVER_SHA="60cccb1df1a025271ac6024891ac4cf5eea84f567b0e4b5d721cf4c5a3840b89"
TOOL_BLOB={"index.json":"ee4c848a55f4f41a176918641c3bb700da708c97",
           "overhead.json":"1eb967b442ac2b3d2a0c36cfc2c50031126640d9"}
THRESHOLD_BLOB={
 "LICENSE.txt":"291fe3aae241cf26a3563a180ac4ffdaa42beaaf",
 "threshold-contract.json":"db3837c431c4b8c634a82b861f901f17b92d02fd",
 "threshold-evidence.json":"4e8d91c292dbbf9185b3249f199fd06889ac6a97",
 "near/du_hujra_near.glb":"7f83e79c21162498fbea76185c453f7dc84769e6",
 "near/gil_i_safed_near.glb":"e798efc0b7350e04bf12514432df58642c879497",
 "near/havlii_bogh_near.glb":"ac5be3bc6cab067b6f7fd7233c2ce0507d9777dc",
 "ramps/du_hujra_threshold.glb":"804959e0e2b01a47dd2c08d468942ea10da4f5c7",
 "ramps/gil_i_safed_threshold.glb":"6c41c6794dbfb837b8014420dff74e975e9d5c1f",
 "ramps/havlii_bogh_threshold.glb":"fe135d46cb0ec2e4762b6a4782e10bd25427871c"}


def need(a,message):
    if not a: raise ValueError(message)


def digest(b):
    return sha256(b).hexdigest()


def oid(b):
    return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()


def read(p,name,sha=None,git=None):
    path=p/name
    need(not path.is_symlink() and path.resolve().is_relative_to(p.resolve()),"nonlocal paired asset")
    b=path.read_bytes()
    need((sha is None or digest(b)==sha) and (git is None or oid(b)==git),"wrong pair pin: "+name)
    return b


def parse(data,want_indexed):
    need(struct.unpack_from("<4sII",data)==(b"glTF",2,len(data)),"GLB provenance")
    x=12; chunks={}
    while x<len(data):
        n,k=struct.unpack_from("<I4s",data,x)
        need(n%4==0 and k not in chunks and x+8+n<=len(data),"GLB extent")
        chunks[k]=data[x+8:x+8+n]; x+=8+n
    need(set(chunks)=={b"JSON",b"BIN\0"},"unexpected chunks")
    d=json.loads(chunks[b"JSON"])
    b=chunks[b"BIN\0"]
    need(len(d["buffers"])==1 and "uri" not in d["buffers"][0]
         and d["buffers"][0]["byteLength"]<=len(b),"not embedded")
    def read_attr(idx,width,code,shape,normal=False):
        a=d["accessors"][idx]; v=d["bufferViews"][a["bufferView"]]
        n=a["count"]; start=v.get("byteOffset",0)+a.get("byteOffset",0)
        end=start+n*width
        need(a["componentType"]==code and a["type"]==shape and a.get("normalized",False)==normal
             and v["buffer"]==0 and "sparse" not in a and v.get("byteStride",width)==width
             and 0<=start<end<=v.get("byteOffset",0)+v["byteLength"]<=len(b),"GLB accessor")
        return [b[i:i+width] for i in range(start,end,width)]
    out={}; cost={"verts":0,"expanded_corners":0,"draws":0,"glb_bytes":len(data)}
    nodes=d["nodes"]
    need(d["scenes"][d.get("scene",0)]["nodes"]==list(range(len(nodes))),"unexpected scene order")
    for n in nodes:
        name=n["name"]
        need(set(n)=={"name","mesh"} and name not in out,"changed local transforms")
        out[name]=[]
        for p in d["meshes"][n["mesh"]]["primitives"]:
            need(p.get("mode",4)==4 and ("indices" in p)==want_indexed,"wrong triangle indexing")
            a=p["attributes"]
            need(set(a)=={"POSITION","NORMAL","COLOR_0"},"surface attribute set")
            pos=read_attr(a["POSITION"],12,5126,"VEC3")
            normals=read_attr(a["NORMAL"],12,5126,"VEC3")
            colors=read_attr(a["COLOR_0"],4,5121,"VEC4",True)
            need(len(pos)==len(normals)==len(colors),"unaligned vertex channels")
            rows=[p+n+c for p,n,c in zip(pos,normals,colors,strict=True)]
            if want_indexed:
                seq=[struct.unpack("<H",v)[0] for v in read_attr(p["indices"],2,5123,"SCALAR")]
                need(list(dict.fromkeys(seq))==list(range(len(rows))) and len(set(rows))==len(rows),
                     "bad index, unused/duplicate vertex, or noncanonical first use")
                require_box=d["accessors"][a["POSITION"]]
                xyz=list(zip(*(struct.unpack("<3f",v) for v in pos)))
                need([min(q) for q in xyz]==require_box["min"] and [max(q) for q in xyz]==require_box["max"],
                     "encoded POSITION accessor extent")
            else:
                seq=range(len(rows))
            need(len(seq)%3==0,"triangle winding sequence")
            out[name].append([rows[i] for i in seq])
            cost["verts"]+=len(rows); cost["expanded_corners"]+=len(seq);cost["draws"]+=1
    return d,out,cost,d["buffers"][0]["byteLength"]


def match(raw,new):
    a,one,ca,ba=parse(raw,False)
    b,two,cb,bb=parse(new,True)
    need(len(one)==len(two) and one==two,"indexed expansion differs from corrected original")
    need(all(a[n]==b[n] for n in ("materials","nodes","scenes","scene"))
         and ca["draws"]==cb["draws"],"visual material or topology structure altered")
    return two,ca,cb,ba,bb


def source_delta(start,edits):
    shift=0
    for edit in edits:
        source=edit["first_source_triangle"]
        need(start+11<source or start>=source+12,"crop overlaps an overhead cuboid")
        if source<start:
            shift+=12*(len(edit["retained_lateral_intervals_m"])-1)
    return start+shift


def record_slice(rows,start):
    need(type(start) is int and start>=0 and len(rows)>=start*3+36,"invalid cuboid start")
    return rows[3*start:3*start+36]


def positions(rows):
    return [struct.unpack("<3f",v[:12]) for v in rows]


def expected_overhead(before,after,stock,now,far,edits):
    k="additive_local_aabbs"
    need(set(after)==set(before)|{"indexed_source_sha256"} and
         all(v==after[n] for n,v in before.items() if n!=k), "nonoverhead metadata changed")
    prev={x["first_triangle"]:x for x in before[k]}
    new={x["stock_first_triangle"]:x for x in after[k]}
    need(prev.keys()==new.keys() and len(prev)==len(before[k])==len(after[k]),"duplicated/removed shape")
    changed=0; overhead_positions=[]
    for p,old in prev.items():
        b=new[p]; q=b["first_triangle"]
        require_shape={n:v for n,v in b.items() if n not in ("stock_first_triangle","first_triangle")}
        need(require_shape == {n:v for n,v in old.items() if n!="first_triangle"} and
             q==source_delta(p,edits),"scope/new triangle start doesn't match physical trims")
        r=record_slice(stock,p)
        s=record_slice(now,q)
        need(s==r,"ordered position/normal/tint mismatch at new triangle start")
        sxyz=positions(s)
        bounds=list(zip(*sxyz))
        need([min(v) for v in bounds]==old["min"] and [max(v) for v in bounds]==old["max"] and
             len(set(sxyz))==8,"desynchronized cuboid")
        if p!=q: changed+=1
        if b["kind"]=="porch": overhead_positions=sxyz
    far_xyz=positions(record_slice(far,after["far_common_porch_first_triangle"]))
    pack=lambda vs:{frozenset(vs[i:i+3]) for i in range(0,36,3)}
    need(pack(far_xyz)==pack(overhead_positions),"original far slab no longer matches")
    return len(prev),changed


def bind_ramps(raw,entries,after):
    _,mesh,stats,_=parse(raw,False)
    need(list(mesh)==["optional_threshold_addon"] and stats["draws"]==1,"ramp geometry identity")
    xyz=positions(mesh["optional_threshold_addon"][0])
    need(len(xyz)==48*len(entries),"ramp hull count")
    for i,e in enumerate(entries):
        hull=e["paired_shape"]
        q=xyz[i*48:i*48+48]
        f32=lambda p:struct.unpack("<3f",struct.pack("<3f",*p))
        need(len(set(q))==10 and set(q)=={f32(pt) for pt in hull["points_compound_local_m"]}
             and hull["same_shape_near_far"] is True and hull["visual_and_collision_origin"]==[0,0,0],
             "stale/unpaired ramp geometry")
        for w in after["stock_proxy_jump_was_unblocked"]:
            x,z=w["xz_m"]
            a,b,c=map(tuple,zip(*q))
            gap=math.hypot(max(min(a)-x,0,x-max(a)),max(min(c)-z,0,z-max(c)))
            need(gap>.29,"ramp reaches old flat support disk")
    return len(entries),len(xyz)//3


def verify(pkg,threshold,oldtools,stock):
    m=json.loads(read(pkg,"entry-index-v2.json",ENTRY_SHA))
    after=json.loads(read(pkg,"entry-overhead-v2.json",OVER_SHA))
    oldidx=json.loads(read(oldtools,"index.json",git=TOOL_BLOB["index.json"]))
    before=json.loads(read(oldtools,"overhead.json",git=TOOL_BLOB["overhead.json"]))
    kit=json.loads(read(threshold,"threshold-contract.json",git=THRESHOLD_BLOB["threshold-contract.json"]))
    ev=json.loads(read(threshold,"threshold-evidence.json",git=THRESHOLD_BLOB["threshold-evidence.json"]))
    need(m["index_tools_commit"]==MOBILE and m["threshold_commit"]==THRESHOLD
         and m["original_commit"]==before["source"]==kit["stock_commit"]==STOCK and
         m["original_git_blobs"]==oldidx["git_blobs"] and m["overhead_sha256"]==OVER_SHA
         and after["threshold_contract_sha256"]==ev["threshold_contract_sha256"]==
             m["threshold_sha256"]["threshold-contract.json"]
         and after["stock_proof_sha256"]==oldidx["overhead_contract_sha256"]
         and after["motion"]==before["motion"] and after["mode"]==before["mode"]
         and "Requires native and physical-device" in m["state"]
         and "Neither v1 indexed geometry nor stock near" in m["rule"], "manifest identity or acceptance promoted")
    read(threshold,"LICENSE.txt",git=THRESHOLD_BLOB["LICENSE.txt"])
    inventory=json.loads(read(stock,"inventory.json",git=oldidx["git_blobs"]["inventory.json"]))
    result={}; witnessed=[]
    def rejects(name, f):
        try: f()
        except ValueError: witnessed.append(name)
        else: raise ValueError("unsafe substitution accepted: "+name)
    for key,lot in inventory["compounds"].items():
        r=m["compounds"][key]; k=kit["compound_assets"][key]
        ref,dist,ramp=(r["reference_corrected_near"],r["original_far"],r["threshold_ramps"])
        need(ref==k["corrected_near"] and dist==k["matching_unchanged_far"] and
             k["optional_static_ramps"]=={x:y for x,y in ramp.items() if x!="cost"} and
             ramp["instantiate_once_across_lods"] is True and ramp["preserve_existing_ground_shapes"] is True,
             "wrong pairing or LOD behavior")
        raw=read(threshold,ref["file"],ref["sha256"],THRESHOLD_BLOB[ref["file"]])
        ib=read(pkg,r["near"]["file"],r["near"]["sha256"])
        sb=read(stock,key+"_near.glb",git=oldidx["git_blobs"][key+"_near.glb"])
        fb=read(stock,dist["original_source_file"],dist["sha256"],dist["immutable_git_blob"])
        rb=read(threshold,ramp["file"],ramp["sha256"],THRESHOLD_BLOB[ramp["file"]])
        _,original,_,_=parse(sb,False)
        _,far,_,_=parse(fb,False)
        exact,a,b,ba,bb=match(raw,ib)
        need(set(original)==set(exact) and all(v==exact[n] for n,v in original.items() if n!="compound")
             and a["expanded_corners"]//3==ev["results"][key]["corrected_near_triangles"]
             and a["expanded_corners"]//3<lot["near"]["triangles"],"stock trim/door geometry identity")
        over=after["compounds"][key]
        need(over["indexed_source_sha256"]==r["near"]["sha256"],
             "overhead selector bound to wrong indexed source")
        shapes,moved=expected_overhead(before["compounds"][key],over,original["compound"][0],
                                       exact["compound"][0],far["compound"][0],ev["results"][key]["plinth_edits"])
        need(moved==r["updated_overhead_start_ids"],"changed start count")
        hulls,rt=bind_ramps(rb,k["entries"],over)
        result[key]={"exact_ordered_expanded_corners":a["expanded_corners"],
                     "triangles_with_exact_order_and_winding":a["expanded_corners"]//3,"draw_primitives":a["draws"],
                     "local_unique_verts":b["verts"],"byte_saving_glb":a["glb_bytes"]-b["glb_bytes"],
                     "byte_saving_embedded":ba-bb,"exactly_rebound_boxes":shapes,"remapped_starts":moved,
                     "exact_far_bytes":len(fb),"unchanged_named_leaf_or_gate_meshes":len(original)-1,
                     "ramp_faces":rt,"ramp_hulls":hulls,"unchanged_old_proxies":over["old_boxes_unchanged"]}
        rejects(key+":stock-near-as-reference",lambda:match(sb,ib))
        wrong=deepcopy(over); wrong["additive_local_aabbs"][0]["first_triangle"]+=1
        rejects(key+":one-triangle selector drift",lambda:expected_overhead(before["compounds"][key],wrong,
                  original["compound"][0],exact["compound"][0],far["compound"][0],ev["results"][key]["plinth_edits"]))
        rejects(key+":one ramp omitted",lambda:bind_ramps(rb,k["entries"][:-1],over))
        if moved:
            wrong=deepcopy(over)
            q=next(b for b in wrong["additive_local_aabbs"] if b["first_triangle"]!=b["stock_first_triangle"])
            q["first_triangle"]=q["stock_first_triangle"]
            rejects(key+":stale stock selector",lambda:expected_overhead(before["compounds"][key],wrong,
                      original["compound"][0],exact["compound"][0],far["compound"][0],ev["results"][key]["plinth_edits"]))
    need(sum(v["exactly_rebound_boxes"] for v in result.values())==80 and
         sum(v["remapped_starts"] for v in result.values())==37 and
         sum(v["exact_ordered_expanded_corners"] for v in result.values())==15120 and
         sum(v["ramp_hulls"] for v in result.values())==5 and
         sum(v["unchanged_old_proxies"] for v in result.values())==114, "total combining mismatch")
    return {"index_manifest_sha256":ENTRY_SHA,"overhead_manifest_sha256":OVER_SHA,
            "threshold_commit":THRESHOLD,"stock_index_tools_commit":MOBILE,"stock_asset_commit":STOCK,
            "negative_controls":witnessed,"compounds":result,
            "scope":"Bit-exact corrected-near expansion and static pairing only. No native, frame time, memory, Android device or APK claims."}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for arg in ("package","threshold","stock_tools","stock"):p.add_argument(arg,type=Path)
    x=p.parse_args()
    print(json.dumps(verify(x.package,x.threshold,x.stock_tools,x.stock),sort_keys=True,indent=2))
