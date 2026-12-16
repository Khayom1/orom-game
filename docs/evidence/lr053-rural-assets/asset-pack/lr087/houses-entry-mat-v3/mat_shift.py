#!/usr/bin/env python3
"""Optional LR-093 detached-room mat position only. No gameplay or world edits."""
from copy import deepcopy
from hashlib import sha256
from pathlib import Path
from types import ModuleType
import argparse
import json
import math
import struct
import sys

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
V2 = HERE.parent / "houses-entry-index-v2"
COMMIT = "e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea"
PINS = {
    "rebind.py":"ab25d0b61c17ad0bd9a77039a310e1299b435b23285e7764c685e9a02e5549b4",
    "entry-index-v2.json":"3056c1b958db682083ce40df50a72b0861ae5401733f3b63360529bba60f5aba",
    "entry-overhead-v2.json":"60cccb1df1a025271ac6024891ac4cf5eea84f567b0e4b5d721cf4c5a3840b89",
    "du_hujra_entry_near_indexed.glb":"1df7f6414f8ee2cf639449986b4e4422216bd41b1df4495464668b25405bea0c",
}
KEY = "du_hujra"
OUT = "du_hujra_mat_near_indexed.glb"
SOURCE = "du_hujra_entry_near_indexed.glb"
GROUP = (982,994,1006)
DZ = -.26
EXPECTED = (
    ((-5.34,.015,-1.89),(-4.04,.062,-1.16)),
    ((-5.26,.065,-1.83),(-5.188,.079,-1.22)),
    ((-4.26,.065,-1.83),(-4.188,.079,-1.22)),
)


def need(cond, msg):
    if not cond:
        raise ValueError(msg)


def reviewed():
    values = {}
    for name,expected in PINS.items():
        path = V2/name
        need(not path.is_symlink() and not V2.is_symlink(), "source symlink")
        raw = path.read_bytes()
        need(sha256(raw).hexdigest() == expected, "v2 pin: "+name)
        values[name] = raw
    api = ModuleType("rebind")
    api.__file__ = str(V2/"rebind.py")
    exec(compile(values["rebind.py"],api.__file__,"exec"),api.__dict__)
    return api,values


def context(root, motion, blender):
    v2,pinned = reviewed()
    eng,audit,imp,_,proof = v2.load_tools(blender)
    if motion:
        for name,sha in audit.MOTION_PINS.items():
            need(eng.git((motion/name).read_bytes())==sha,"unrelated player reference")
    src = eng.load_sources(v2.STOCK)
    kits,evidence,files = v2.anchors(root,eng,src)
    manifest = json.loads(pinned["entry-index-v2.json"])
    assets = {a["near"]["file"]:v2.checked(V2,a["near"]["file"],a["near"]["sha256"])
              for a in manifest["compounds"].values()}
    regenerated = v2.bind(eng,audit,proof,src,kits,evidence,files,assets)
    need(all(data==pinned[name] for name,data in regenerated.items()), "v2 selector drift")
    lot = json.loads(src["inventory.json"])["compounds"][KEY]
    return v2,eng,audit,imp,lot,kits[KEY],files,src,pinned


def box(points, index, audit):
    result = audit.closed_box(points[3*index:3*index+36])
    need(result is not None, "expected complete 12-triangle closed box")
    return result


def f32(x):
    return struct.unpack("<f",struct.pack("<f",x))[0]


def transform(raw, audit):
    doc,parts = audit.decode(raw,True)
    name,_,ids,xyz = parts[0]
    need(name=="compound" and len(parts)==4 and len(xyz)==5940,"wrong compound")
    p = doc["meshes"][0]["primitives"][0]
    a = doc["accessors"][p["attributes"]["POSITION"]]
    view = doc["bufferViews"][a["bufferView"]]
    pos = 28+struct.unpack_from("<I",raw,12)[0]+view["byteOffset"]
    active = set(ids[3*GROUP[0]:3*(GROUP[-1]+12)])
    others = set(ids[:3*GROUP[0]] + ids[3*(GROUP[-1]+12):])
    need(len(active)==84 and active.isdisjoint(others), "shared exterior vertices")
    for ident,bounds in zip(GROUP,EXPECTED):
        actual = box(xyz,ident,audit)
        need(actual==tuple(tuple(map(f32,q)) for q in bounds), "unexpected mat bounds")
    data = bytearray(raw)
    for idx in active:
        zoff = pos + idx*12 + 8
        z = struct.unpack_from("<f",raw,zoff)[0]
        struct.pack_into("<f",data,zoff,z+DZ)
    return bytes(data)


def parity(raw, moved, audit):
    d,a = audit.decode(raw,True)
    e,b = audit.decode(moved,True)
    need(d==e and len(raw)==len(moved) and a[1:]==b[1:] and a[0][2]==b[0][2],
         "changed document, leaf, gate or indices")
    count = 0
    for n,(before,after) in enumerate(zip(a[0][1],b[0][1],strict=True)):
        if 3*GROUP[0]<=n<3*(GROUP[-1]+12):
            old_z = struct.unpack_from("<f",before,8)[0]
            need(before[:8]+struct.pack("<f",old_z+DZ)+before[12:] == after, "mat drift")
            count += 1
        else:
            need(before==after, "other corner changed")
    need(count==108 and moved!=raw,"no change")
    return a,b


def route(v2, meshes, path, boxes):
    # A swept square along each axial segment is exactly its enlarged box.
    # Upper-body witness only: explicitly separate ground and low yard detail.
    hits = []
    for i,(a,b) in enumerate(zip(path,path[1:])):
        need(a[1]==b[1]==0 and (a[0]==b[0] or a[2]==b[2]),"route must be axial")
        mid = ((a[0]+b[0])/2,.951,(a[2]+b[2])/2)
        half = (.32+abs(b[0]-a[0])/2,.949,.32+abs(b[2]-a[2])/2)
        need(not any(all(q["max"][j]>=mid[j]-half[j] and q["min"][j]<=mid[j]+half[j]
                         for j in range(3)) for q in boxes), "fixed proxy overlap")
        for name,_,_,xyz in meshes:
            for j in range(0,len(xyz),3):
                if v2.triangle_box(xyz[j:j+3],mid,half):
                    hits.append((i,name,j//3))
    return hits


def separation(a,b):
    return math.hypot(*(max(x1-y2,y1-x2,0.) for x1,x2,y1,y2 in zip(*a,*b)))


def body_gap(a,b,q):
    # Exact swept upright lower/upper sphere-center segment vs one closed
    # box. Valid on this axis-aligned final indoor leg above the flat Y0 floor.
    need(a[1]==b[1]==0 and a[2]==b[2],"unexpected endpoint axis")
    inner = ((min(a[0],b[0]),.29,a[2]),(max(a[0],b[0]),1.74-.29,a[2]))
    return separation(inner,q)-.29


def layout(v2, audit, lot, before, after, far, over):
    path = lot["route_segments"][2]
    need(len(path)==10 and all(abs(x-y)<1e-7 for x,y in zip(path[-1],[-4.19,0,-1.05])),
         "room-end position drift")
    active = lot["proxy_boxes"]+over["additive_local_aabbs"]
    prior = route(v2,before,path,active)
    need(len(prior)==16 and all(i==8 and obj=="compound" and
         any(start<=tri<start+12 for start in GROUP) for i,obj,tri in prior),
         "control hits are not just the original mat")
    need(not route(v2,after,path,active) and not route(v2,far,path,active),
         "room route hits geometry")
    floor = next(q for q in lot["proxy_boxes"] if q["kind"]=="walkable_floor"
                 and q["max"][0]<-2 and q["max"][1]==0)
    a,b = path[-2:]
    need(floor["min"][0]<b[0]<a[0]<floor["max"][0] and floor["min"][2]<a[2]<floor["max"][2],
         "no room support")
    result = []
    for start in GROUP:
        old = box(before[0][3],start,audit)
        new = box(after[0][3],start,audit)
        for x,y in zip(old,new):
            need(y==(x[0],x[1],f32(x[2]+DZ)), "cuboid shape changed")
        gap0,gap1 = (body_gap(a,b,q) for q in (old,new))
        need((gap0<0)==(start!=994) and gap1>.14,"bottom cap gap")
        clear = min(separation(new,(q["min"],q["max"])) for q in active
                    if q["kind"]!="walkable_floor")
        need(clear>.23 and new[0][1]>0 and all(floor["min"][i]<new[0][i]<new[1][i]<floor["max"][i]
                                                for i in (0,2)), "furniture or wall interference")
        result.append({"first_triangle":start,"before":old,"after":new,
                       "before_capsule_gap_m":round(gap0,9), "after_capsule_gap_m":round(gap1,9),
                       "after_nearest_nonfloor_proxy_gap_m":round(clear,9)})
    # Test the entire expanded envelope of all three pieces, excluding only
    # themselves. A 5 mm pad still leaves the original 15 mm floor air gap.
    lo,hi = zip(*(q["after"] for q in result))
    lo,hi = list(map(min,zip(*lo))),list(map(max,zip(*hi)))
    mid = [(x+y)/2 for x,y in zip(lo,hi)]
    half = [(y-x)/2+.005 for x,y in zip(lo,hi)]
    for name,_,_,xyz in after:
        for i in range(0,len(xyz),3):
            if name=="compound" and GROUP[0]<=i//3<GROUP[-1]+12:
                continue
            need(not v2.triangle_box(xyz[i:i+3],mid,half),"other art crosses new mat envelope")
    # The swept bounding disk is conservative: radius to furthest leaf
    # vertex, including the knob, around the supplied detached hinge.
    hinge = lot["entrances"][2]["hinge"]
    leaf, = [m[3] for m in after if m[0]=="door_канорӣ0"]
    radius = max(math.hypot(p[0]-hinge[0],p[2]-hinge[2]) for p in leaf)
    gap = math.hypot(*(max(lo[i]-hinge[i],hinge[i]-hi[i],0.) for i in (0,2)))-radius
    need(gap>.25, "possible overlap with the leaf disk")
    return {"closed_solids":result, "full_leaf_disk_to_group_m":round(gap,9),
            "square_prism_half_width_m":.32,"square_prism_y_m":[.002,1.9],
            "detached_path":path,"swept_segments":len(path)-1,
            "v2_prism_hits":[q[2] for q in prior],"v3_prism_hits":[],"original_far_prism_hits":[],
            "v3_proxy_hits":[],"model":"Signed gaps to the static reference capsule along final Y0 leg only; "
            "negative means modeled visual overlap, not a physics result."}

def build(ctx):
    v2,eng,audit,_,lot,kit,files,src,pinned = ctx
    prev = pinned[SOURCE]
    raw = transform(prev,audit)
    before,after = parity(prev,raw,audit)
    far = audit.decode(src[KEY+"_far.glb"],False)[1]
    stock = audit.decode(src[KEY+"_near.glb"],False)[1]
    old = json.loads(pinned["entry-index-v2.json"])["compounds"][KEY]
    over = json.loads(pinned["entry-overhead-v2.json"])["compounds"][KEY]
    need(over["indexed_source_sha256"]==PINS[SOURCE]==old["near"]["sha256"], "wrong source")
    current = audit.overhead(KEY,lot,{"near":after,"far":far})
    original = audit.overhead(KEY,lot,{"near":stock,"far":far})
    rebound,rebased = v2.remap(original,current,stock,after)
    rebound["indexed_source_sha256"] = PINS[SOURCE]
    need(rebound==over and rebased==19,"stale overhead")
    rebound["indexed_source_sha256"] = eng.digest(raw)
    check = layout(v2,audit,lot,before,after,far,current)
    tiers = {"stock_near":stock,"bound_near":after,"original_far":far}
    passages = [v2.aperture(lot,d,e,tiers) for d,e in zip(lot["entrances"][1:],kit["entries"],strict=True)]
    ramps = v2.ramp_witness(files[kit["optional_static_ramps"]["file"]],kit["entries"],
                            current["additive_local_aabbs"],current["stock_proxy_jump_was_unblocked"],eng)
    need(passages==old["aperture_sat"] and ramps==old["threshold_ramps"]["cost"],
         "changed threshold pairing")
    check.update({"schema":"orom.lr093.du-mat-evidence-v3","near_sha256":eng.digest(raw),
                  "v2_near_sha256":PINS[SOURCE],"static_gate_and_leaves_identical":True,
                  "apertures_replayed":passages, "motion_commit":audit.MOTION,
                  "motion_git_blobs":audit.MOTION_PINS,"standing_height_m":1.74,"radius_m":.29,
                  "f32_position_z_records_changed":84, "expanded_corner_count_changed":108,
                  "bytes_changed":sum(x!=y for x,y in zip(raw,prev))})
    payload = eng.document(check)
    manifest = {
        "schema":"orom.lr093.du-mat-v3", "v2_commit":COMMIT, "v2_source_sha256":PINS,
        "compound":KEY, "mat_translation_in_compound_m":[0,0,DZ],
        "translation_scope":"Only the three closed cuboids at the listed triangle IDs; never move the node.",
        "first_triangles":GROUP, "evidence_sha256":eng.digest(payload),
        "near":{"file":OUT,"sha256":eng.digest(raw),"bytes":len(raw),
                "vertices":sum(len(set(m[2])) for m in after),"triangles":sum(len(m[2])//3 for m in after),
                "primitives":len(after)},
        "original_far":old["original_far"], "stock_commit":eng.PARENT, "stock_git_blobs":eng.PINS,
        "threshold_commit":v2.THRESHOLD_COMMIT,"threshold_sha256":v2.TH_SHA,
        "threshold_ramps":old["threshold_ramps"], "use_entries_from":old["use_entries_from"],
        "overhead":rebound,
        "selection":"One optional Du pair: this near OR exact original far. Keep v2 threshold mesh, both "
                    "entry hulls and directions, proxies and all 32 rebound overheads once. Use near "
                    "before approach, interaction, occupancy or uncertainty. Never patch v2 in place.",
        "native":"Visual layout witness only. No gameplay obstruction claim. Ground support, collision "
                 "margins, camera, navigation, actual door motion, native handoff and device checks pending."}
    return {OUT:raw,"mat-evidence-v3.json":payload,"mat-contract-v3.json":eng.document(manifest)}


def refusals(ctx,generated):
    v2,eng,audit,_,lot,kit,files,src,pinned = ctx
    prev = pinned[SOURCE]
    moved = generated[OUT]
    failures = []
    def reject(name,fn):
        try:
            fn()
        except ValueError:
            failures.append(name)
            return
        raise ValueError("unsafe control accepted: "+name)

    reject("unchanged",lambda:parity(prev,prev,audit))
    reject("wrong tier",lambda:parity(prev,src[KEY+"_far.glb"],audit))
    d,b = eng.unpack(moved)
    p = d["meshes"][0]["primitives"][0]
    _,decoded = audit.decode(moved,True)
    ids = decoded[0][2]
    for name,field,index,width,rel in (
        ("outside", "POSITION",ids[0],12,8),("base","POSITION",ids[982*3],12,8),
        ("stripe1","POSITION",ids[994*3],12,8),("stripe2","POSITION",ids[1006*3],12,8),
        ("normal","NORMAL",ids[982*3],12,0),("tint","COLOR_0",ids[982*3],4,0),
        ("x","POSITION",ids[982*3],12,0),("y","POSITION",ids[982*3],12,4),
        ("winding","indices",982*3,2,0)):
        key = p[field] if field=="indices" else p["attributes"][field]
        start = d["bufferViews"][d["accessors"][key]["bufferView"]]["byteOffset"]
        bad = bytearray(b)
        bad[start+width*index+rel] ^= 1
        reject(name,lambda:parity(prev,eng.pack(deepcopy(d),bad),audit))
    for label in ("node","material"):
        bad = deepcopy(d)
        if label=="node":
            bad["nodes"][0]["translation"]=[0,0,DZ]
        else:
            bad["materials"][0]["doubleSided"]=False
        reject(label,lambda:parity(prev,eng.pack(bad,b),audit))
    for label in ("old source","lost overhead","changed tier","no ramps","wrong directions"):
        name = "mat-contract-v3.json"
        bad = json.loads(generated[name])
        if label=="old source":
            bad["overhead"]["indexed_source_sha256"]=PINS[SOURCE]
        elif label=="lost overhead":
            bad["overhead"]["additive_local_aabbs"].pop()
        elif label=="changed tier":
            bad["original_far"]["sha256"]=eng.digest(prev)
        elif label=="no ramps":
            del bad["threshold_ramps"]
        else:
            bad["use_entries_from"]="inventory.json"
        reject(label,lambda:need(eng.document(bad)==generated[name],"wrong dependency"))
    obstacle = {"min":[-4.0,.12,-1.12],"max":[-3.94,.15,-1.08]}
    reject("interior obstacle",lambda:route(v2,decoded,lot["route_segments"][2],[obstacle]))
    return failures


def replay_blender(imp,target):
    a,b = imp.inspect(V2/SOURCE),imp.inspect(target/OUT)
    need(set(a)==set(b),"missing object")
    count = 0
    max_delta = max_normal = 0
    for name,old in a.items():
        new = b[name]
        need(all(old[t]==new[t] for t in ("mat","transform","vertices","polys","colors")),
             "changed imported object")
        need(len(old["normals"])==len(new["normals"])==len(old["positions"]),"normal count")
        for i,(x,y) in enumerate(zip(old["positions"],new["positions"],strict=True)):
            normal = max(abs(p-q) for p,q in zip(old["normals"][i],new["normals"][i]))
            if name=="compound" and 3*GROUP[0]<=i<3*(GROUP[-1]+12):
                err = max(abs((q-p)-s) for p,q,s in zip(x,y,(0,-DZ,0)))
                need(err<1.3e-7 and normal<=2**-24,"incorrect imported shift or normal")
                max_normal = max(max_normal,normal)
                max_delta = max(max_delta,err)
                count += 1
            else:
                need(x==y and normal==0,"unrelated imported corner changed")
    need(count==108,"wrong imported shift count")
    print("IMPORT_PARITY",imp.bpy.app.version_string,"shifted",count,"max_abs_error_m",max_delta,
          "max_normal_delta",max_normal)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--threshold-root",type=Path,required=True)
    cli.add_argument("--motion-root",type=Path)
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--output",type=Path)
    mode.add_argument("--blender",action="store_true")
    opts = cli.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else None)
    ctx = context(opts.threshold_root,opts.motion_root,opts.blender)
    generated = build(ctx)
    negatives = refusals(ctx,generated)
    dst = HERE
    if opts.output:
        dst = opts.output.resolve()
        sources = (V2,HERE,ctx[0].STOCK,ctx[0].TOOLS,opts.threshold_root)
        need(not any(dst.is_relative_to(p.resolve()) for p in sources),"preserve input kits")
        dst.mkdir(parents=True,exist_ok=False)
        for name,data in generated.items():
            with (dst/name).open("xb") as f:
                f.write(data)
    for name,data in generated.items():
        need(ctx[0].checked(dst,name,ctx[1].digest(data))==data,"changed derivative")
    if opts.blender:
        replay_blender(ctx[3],dst)
    print("PASS: 3 mat boxes; 84 Z fields; 108 corners; 9 detached route segments;",
          len(negatives),"refusals")
    print(ctx[1].digest(generated[OUT]),OUT)


if __name__=="__main__":
    main()
