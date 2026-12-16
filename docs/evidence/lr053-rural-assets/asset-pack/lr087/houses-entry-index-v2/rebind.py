#!/usr/bin/env python3
"""Rebind *only* the reviewed, threshold-corrected LR-087 near meshes. Python 3.10+."""
from collections import Counter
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
TOOLS = HERE.parent / "houses-index-v1"
STOCK = HERE.parent / "houses"
INDEX_COMMIT = "5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab"
THRESHOLD_COMMIT = "f737c298592d4a77d4ff2b44c18de1a3699f26aa"
V1_SHA = {
    "optimize.py": "a77ca448a1241f334a1a223fa8cacaff36528a0af878d95659f583ed22cc2680",
    "verify.py": "18508c3728eed113322288575e19c2d540e4fa9082580aa6cd422ede993cdb8c",
    "import_check.py": "e5848213132cd05f63837d0c626db534bd8f5272fca17926b7f1d6ad0ca3b129",
    "index.json": "a0582d8692d9b199a87231cf5155d43683daa08f33a1d4e9d515ed8b27ddf2f7",
    "overhead.json": "f6885e14cd280e7fc8c99df2b0dec8e85ee72780b5399d70fb62ac8ee9bdab0e",
}
TH_SHA = {
    "threshold-contract.json": "923b97c489070d3f46019b77b358c10ce8569ceec5d52c072d632b2a0a737411",
    "threshold-evidence.json": "70b9073aab057ca81efad4636859fe778fdda633dcafb75db101d7cb55e1f7a7",
    "LICENSE.txt": "456e111b672ac40bb4cd733e9e57c1299eb9dd9fd0439ba5352452fa95ffb3b5",
}
KEYS = ("du_hujra", "gil_i_safed", "havlii_bogh")


def need(ok, why):
    if not ok:
        raise ValueError(why)


def checked(root, name, hex_digest):
    path = root / name
    need(not root.is_symlink() and not path.is_symlink() and path.is_file()
         and path.resolve().is_relative_to(root.resolve()), "not a regular local file: "+name)
    data = path.read_bytes()
    need(sha256(data).hexdigest() == hex_digest, "pin mismatch: "+name)
    return data


def source_module(name, source):
    # Execute only the exact reviewed bytes. No import through arbitrary
    # checkout paths or stale Python bytecode. Restore search path after v1.
    module = ModuleType(name)
    module.__file__ = str(TOOLS / (name + ".py"))
    old = sys.path[:]
    try:
        exec(compile(source, module.__file__, "exec"), module.__dict__)
    finally:
        sys.path[:] = old
    return module


def load_tools(with_blender):
    assets = {n: checked(TOOLS, n, d) for n,d in V1_SHA.items()}
    engine = source_module("optimize", assets["optimize.py"])
    need("optimize" not in sys.modules, "use a fresh process")
    sys.modules["optimize"] = engine
    try:
        audit = source_module("verify", assets["verify.py"])
        importer = source_module("import_check", assets["import_check.py"]) if with_blender else None
    finally:
        del sys.modules["optimize"]
    v1 = json.loads(assets["index.json"])
    proof = json.loads(assets["overhead.json"])
    need(v1["commit"] == proof["source"] == engine.PARENT and
         v1["overhead_contract_sha256"] == V1_SHA["overhead.json"], "old source mismatch")
    return engine, audit, importer, v1, proof


def anchors(root, engine, src):
    meta = {n: checked(root, n, d) for n,d in TH_SHA.items()}
    kit = json.loads(meta["threshold-contract.json"])
    evidence = json.loads(meta["threshold-evidence.json"])
    need(kit["schema"] == "orom.lr093.house-threshold-v1"
         and kit["stock_commit"] == engine.PARENT
         and kit["stock_inputs_git_blobs"] == {k:v for k,v in engine.PINS.items() if k != "LICENSE.txt"}
         and set(kit["compound_assets"]) == set(KEYS)
         and evidence["threshold_contract_sha256"] == TH_SHA["threshold-contract.json"],
         "threshold kit disagreement")
    files = {}
    for k,patch in kit["compound_assets"].items():
        near,far,ramp = patch["corrected_near"], patch["matching_unchanged_far"], patch["optional_static_ramps"]
        n,f = k+"_near.glb", k+"_far.glb"
        need(near["file"] == "near/"+n and ramp["file"] == "ramps/"+k+"_threshold.glb"
             and far["original_source_file"] == f and far["immutable_git_blob"] == engine.PINS[f]
             and far["sha256"] == engine.digest(src[f]) and near["sha256"] != engine.digest(src[n])
             and ramp["instantiate_once_across_lods"] and ramp["preserve_existing_ground_shapes"],
             "non-atomic threshold kit")
        for ref in (near, ramp):
            files[ref["file"]] = checked(root, ref["file"], ref["sha256"])
    return kit["compound_assets"], evidence["results"], files


def sub(a, b):
    return tuple(x-y for x,y in zip(a,b))


def dot(a, b):
    return sum(x*y for x,y in zip(a,b))


def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def triangle_box(tri, center, half):
    # Complete triangle/AABB SAT: 3 box axes, face normal, and 9 edge cross
    # axes. Unlike the source crop proof this does not clip polygons.
    q = [sub(p, center) for p in tri]
    if any(min(vals) > span or max(vals) < -span for vals,span in zip(zip(*q), half)):
        return False
    edges = [sub(q[i],q[i-1]) for i in range(3)]
    axes = [cross(edges[0],edges[1])]
    axes += [cross(edge,a) for edge in edges for a in ((1,0,0),(0,1,0),(0,0,1))]
    for axis in axes:
        radii = dot(half, map(abs,axis))
        pts = [dot(p,axis) for p in q]
        if min(pts)>radii or max(pts)<-radii:
            return False
    return True


def contacts(meshes, center, half):
    hits = 0
    for _,_,_,points in meshes:
        for i in range(0,len(points),3):
            hits += int(triangle_box(points[i:i+3],center,half))
    return hits


def aperture(lot, door, entry, tiers):
    ident = door["id"]
    building = next(b for b in lot["buildings"] if b["id"] == ident.split("_дар_")[0])
    outward = building["entry_front"]
    depth = outward.index(1)
    side = 2-depth
    h = door["hinge"]
    mid = [0,.951,0]
    mid[side] = h[side] + (.52 if side == 0 else -.52)
    mid[depth] = max(p[depth] for p in building["outline"]) - .005
    span = [.32,.949,.32]
    span[depth] = .275
    need(entry["id"] == ident and entry["ramp_entry_outward"] == outward
         and entry["inward_direction_contract"] == [-v for v in outward]
         and entry["inward_direction_stock_record"] == door["inward_direction"]
         and entry["nominal_static_opening_width_height_m"] == [door["width_m"], door["height_m"]]
         and abs(mid[side]-entry["ramp_high_edge_center_m"][side]) < 1e-7
         and abs(mid[depth]+.005-h[depth]-.19) < 1e-7, "wrong entrance frame")
    witness = {t:contacts(meshes,mid,span) for t,meshes in tiers.items()}
    need(witness["stock_near"] > 0 and witness["bound_near"] == witness["original_far"] == 0,
         "aperture collision or missing control")
    return {"id":ident,"center_m":[round(x,6) for x in mid],"half_m":span,
            "touching_triangles":witness,"inward":entry["inward_direction_contract"]}


def ramp_witness(raw, entries, boxes, jumps, engine):
    d,b = engine.unpack(raw)
    p, = d["meshes"][0]["primitives"]
    need(d["nodes"] == [{"mesh":0,"name":"optional_threshold_addon"}]
         and "indices" not in p and p["mode"] == 4, "ramp primitive")
    points = [struct.unpack("<3f",r) for r in engine.rows(d,b,p["attributes"]["POSITION"],12)]
    need(len(points) == 48*len(entries), "ramp budget")
    for i,e in enumerate(entries):
        hull = e["paired_shape"]
        surface = points[48*i:48*(i+1)]
        exact = {struct.unpack("<3f",struct.pack("<3f",*v)) for v in hull["points_compound_local_m"]}
        need(hull["shape"] == "convex_hull" and hull["same_shape_near_far"]
             and hull["room_entry_id"] == e["id"] and hull["visual_and_collision_origin"] == [0,0,0]
             and len(exact) == 10 and exact == set(surface), "ramp hull mismatch")
        # Existing head examples require wholly flat support. Reject even
        # overlap of their projected support disks with the ramp AABBs.
        for sample in jumps:
            axes = [(min(v[n] for v in surface),max(v[n] for v in surface)) for n in (0,2)]
            clearance = math.hypot(*(max(a-x,x-b,0) for x,(a,b) in zip(sample["xz_m"],axes)))
            need(clearance > .29, "changed support under jump")
    gap = min(b["min"][1] for b in boxes)-max(v[1] for v in points)
    need(gap > 2.1299, "low combined clearance")
    return {"glb_bytes":len(raw), "triangles":len(points)//3,"primitive_count":1,
            "hulls":len(entries),"overhead_min_y_minus_ramp_max_y_m":round(gap,6)}

def remap(old, new, stock, expanded):
    # Match by exact shape rather than position in the array, then verify
    # all 36 ordered position/normal/tint records of each cuboid in both.
    def sig(box):
        return box["kind"], tuple(box["min"]), tuple(box["max"])
    def table(proof):
        boxes = proof["additive_local_aabbs"]
        lookup = {sig(b):b["first_triangle"] for b in boxes}
        need(len(lookup) == len(boxes), "ambiguous or duplicate overhead")
        return lookup
    before,after = table(old),table(new)
    need(before.keys() == after.keys() and
         all(old[n] == new[n] for n in old if n != "additive_local_aabbs"),
         "overhead or contact mismatch")
    for signature,start in before.items():
        end = after[signature]
        a = stock[0][1][3*start:3*start+36]
        b = expanded[0][1][3*end:3*end+36]
        need(len(a) == len(b) == 36 and a == b, "stale overhead triangle offset")
    # Attach source IDs for traceability only, never for the new selector.
    bound = deepcopy(new)
    for b in bound["additive_local_aabbs"]:
        b["stock_first_triangle"] = before[sig(b)]
    moved = sum(before[k] != after[k] for k in before)
    return bound,moved


def indexed_name(k):
    return k + "_entry_near_indexed.glb"


def bind(engine, audit, proof, src, kits, evidence, files, candidates):
    lots = json.loads(src["inventory.json"])["compounds"]
    group = {}
    overhead = {"schema":"orom.lr093.entry-overhead-v2", "motion":proof["motion"],
                "mode":proof["mode"], "box_space":proof["box_space"],
                "threshold_contract_sha256":TH_SHA["threshold-contract.json"],
                "stock_proof_sha256":V1_SHA["overhead.json"],"compounds":{}}
    total = Counter()
    for k in KEYS:
        patch,lot = kits[k],lots[k]
        near,far,ramp = patch["corrected_near"],patch["matching_unchanged_far"],patch["optional_static_ramps"]
        raw,indexed = files[near["file"]],candidates[indexed_name(k)]
        original_near, original_far = src[lot["near"]["file"]],src[lot["far"]["file"]]
        need(near["sha256"] == engine.digest(raw) and far["sha256"] == engine.digest(original_far)
             and ramp["sha256"] == engine.digest(files[ramp["file"]])
             and patch["original_lot_m_unchanged"] == lot["lot_m"], "wrong source")
        stat,new = audit.compare(raw,indexed)
        old_doc,stock = audit.decode(original_near,False)
        curr,_ = engine.unpack(indexed)
        need(all(curr[n] == old_doc[n] for n in ("nodes","scenes","scene","materials"))
             and [a[0] for a in stock] == [b[0] for b in new]
             and all(a[1] == b[1] for a,b in zip(stock[1:],new[1:],strict=True)),
             "stock leaf, gate or scene changed")
        need(stat["triangles"] == evidence[k]["corrected_near_triangles"] < lot["near"]["triangles"]
             and stat["primitives"] == lot["near"]["primitive_count"], "unexpected near budget")
        _,distant = audit.decode(original_far,False)
        previous = proof["compounds"][k]
        need(previous == audit.overhead(k,lot,{"near":stock,"far":distant}), "stale old geometry")
        current = audit.overhead(k,lot,{"near":new,"far":distant})
        bound,moved = remap(previous,current,stock,new)
        need(moved == {"du_hujra":19,"gil_i_safed":0,"havlii_bogh":18}[k], "changed remap")
        bound["indexed_source_sha256"] = engine.digest(indexed)
        overhead["compounds"][k] = bound
        tiers = {"stock_near":stock, "bound_near":new, "original_far":distant}
        checks = [aperture(lot,d,e,tiers) for d,e in zip(lot["entrances"][1:],patch["entries"],strict=True)]
        solids = current["additive_local_aabbs"]
        jumps = current["stock_proxy_jump_was_unblocked"]
        budget = ramp_witness(files[ramp["file"]],patch["entries"],solids,jumps,engine)
        group[k] = {
            "near":{"file":indexed_name(k), "sha256":engine.digest(indexed), "cost":dict(stat)},
            "reference_corrected_near":near,
            "original_far":far,
            "threshold_ramps":{**ramp,"cost":budget},
            "use_entries_from":"threshold-contract.json#/compound_assets/"+k+"/entries",
            "aperture_sat":checks, "updated_overhead_start_ids":moved,
        }
        total.update(stat)
        total.update({"original_far_bytes":len(original_far),
                      "original_far_triangles":lot["far"]["triangles"],
                      "ramps_bytes":budget["glb_bytes"], "ramps_triangles":budget["triangles"],
                      "hulls":budget["hulls"], "retained_boxes":len(lot["proxy_boxes"]),
                      "overhead_boxes":len(solids),"remapped_starts":moved,
                      "flat_jump_witnesses":len(jumps)})
    over = engine.document(overhead)
    manifest = {"schema":"orom.lr093.entry-index-v2", "compounds":group,
        "original_commit":engine.PARENT,"original_git_blobs":engine.PINS,
        "threshold_commit":THRESHOLD_COMMIT,"threshold_sha256":TH_SHA,
        "index_tools_commit":INDEX_COMMIT,"index_tools_sha256":V1_SHA,
        "overhead_sha256":engine.digest(over), "totals_near_plus_specified_extras":dict(total),
        "rule":"Select matching indexed near OR exact original far per compound. Keep one threshold "
               "mesh with exact hulls + entry directions from the threshold contract, all original "
               "proxies, and one set of entry-overhead-v2 boxes. Only near allows occupancy or contact. "
               "Neither v1 indexed geometry nor stock near belongs in this combination.",
        "state":"Optional; asset evidence only. Requires native and physical-device verification."}
    return {"entry-overhead-v2.json":over, "entry-index-v2.json":engine.document(manifest)}


def negative_tests(engine, audit, v1, proof, src, kits, files, candidates, reports):
    count = 0
    def reject(fn):
        nonlocal count
        try:
            fn()
        except ValueError:
            count += 1
            return
        raise ValueError("negative control accepted")
    lots = json.loads(src["inventory.json"])["compounds"]
    for k in KEYS:
        patch,lot = kits[k],lots[k]
        raw = files[patch["corrected_near"]["file"]]
        good = candidates[indexed_name(k)]
        stock = src[k+"_near.glb"]
        far = src[k+"_far.glb"]
        v1near = v1["compounds"][k]["near"]
        v1far = v1["compounds"][k]["far"]
        indexed_stock = checked(TOOLS,v1near["file"],v1near["sha256"])
        indexed_far = checked(TOOLS,v1far["file"],v1far["sha256"])
        reject(lambda: audit.compare(raw,stock))
        reject(lambda: audit.compare(raw,indexed_stock))
        reject(lambda: audit.compare(raw,indexed_far))
        reject(lambda: audit.compare(raw,raw))
        reject(lambda: audit.compare(stock,good))
        reject(lambda: audit.compare(raw,candidates[indexed_name(KEYS[(KEYS.index(k)+1)%len(KEYS)])]))
        doc,b = engine.unpack(good)
        prim = doc["meshes"][0]["primitives"][0]
        for slot in [*prim["attributes"].values(),prim["indices"]]:
            off = doc["bufferViews"][doc["accessors"][slot]["bufferView"]]["byteOffset"]
            bad = bytearray(b)
            bad[off] ^= 1
            reject(lambda: audit.compare(raw,engine.pack(deepcopy(doc),bad)))
        old = audit.decode(stock,False)[1]
        new = audit.decode(good,True)[1]
        distant = audit.decode(far,False)[1]
        base = proof["compounds"][k]
        current = audit.overhead(k,lot,{"near":new,"far":distant})
        if base != current:
            reject(lambda: remap(base,base,old,new))
        for action in ("drop","duplicate","shift","id"):
            corrupt = deepcopy(current)
            boxes = corrupt["additive_local_aabbs"]
            if action == "drop":
                boxes.pop()
            elif action == "duplicate":
                boxes.append(boxes[-1])
            elif action == "shift":
                boxes[0]["max"][1] += .001
            else:
                boxes[0]["first_triangle"] += 1
            reject(lambda: remap(base,corrupt,old,new))
        for action in ("far","threshold","overhead","near"):
            name = "entry-index-v2.json"
            damaged = json.loads(reports[name])
            row = damaged["compounds"][k]
            if action == "far":
                row["original_far"]["sha256"] = v1far["sha256"]
            elif action == "threshold":
                row["threshold_ramps"]["instantiate_once_across_lods"] = False
            elif action == "overhead":
                damaged["overhead_sha256"] = V1_SHA["overhead.json"]
            else:
                row["near"]["sha256"] = v1near["sha256"]
            reject(lambda: need(engine.document(damaged) == reports[name], "invalid binding"))
        tiers = {"stock_near":old, "bound_near":new, "original_far":distant}
        for door,entry in zip(lot["entrances"][1:],patch["entries"],strict=True):
            bad = deepcopy(entry)
            bad["inward_direction_contract"] = bad["ramp_entry_outward"]
            reject(lambda: aperture(lot,door,bad,tiers))
            reject(lambda: aperture(lot,door,entry,{**tiers,"bound_near":old}))
            altered = deepcopy(patch["entries"])
            altered[patch["entries"].index(entry)]["paired_shape"]["points_compound_local_m"][0][1] += .001
            reject(lambda: ramp_witness(files[patch["optional_static_ramps"]["file"]],altered,
                         current["additive_local_aabbs"],current["stock_proxy_jump_was_unblocked"],engine))
    return count

def blender_check(importer, root, kits, targets, total):
    metrics = Counter()
    worst = 0
    for k in KEYS:
        a = importer.inspect(root / kits[k]["corrected_near"]["file"])
        b = importer.inspect(targets / indexed_name(k))
        need(set(a) == set(b), "scene objects changed on import")
        for name,old in a.items():
            new = b[name]
            need(all(new[n] == old[n] for n in ("transform","mat","polys","colors","positions"))
                 and len(old["normals"]) == len(new["normals"]) == len(old["positions"]),
                 "imported corners changed")
            error = max(abs(x-y) for u,v in zip(old["normals"],new["normals"]) for x,y in zip(u,v))
            need(error < 1e-4, "imported normal difference")
            worst = max(worst,error)
            metrics.update({"v_before":old["vertices"], "v_after":new["vertices"],
                            "primitives":1, "triangles":old["polys"]})
    need(all(metrics[k] == total[k] for k in metrics), "import count disagreement")
    print("IMPORT_PARITY",json.dumps({"blender":importer.bpy.app.version_string,"files":6,
         "max_normal_component_error":worst,**metrics},sort_keys=True))


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--threshold-root",required=True,type=Path)
    cli.add_argument("--motion-root",type=Path)
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--output",type=Path,help="write regenerated GLBs and JSON only to a new directory")
    mode.add_argument("--blender",action="store_true",help="optional isolated Blender parity")
    opts = cli.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else None)
    need(len(INDEX_COMMIT) == len(THRESHOLD_COMMIT) == 40, "pending exact handoff")
    engine,audit,importer,v1,proof = load_tools(opts.blender)
    if opts.motion_root:
        for name,oid in audit.MOTION_PINS.items():
            need(engine.git((opts.motion_root/name).read_bytes()) == oid, "unrelated player")
    src = engine.load_sources(STOCK)
    kits,evidence,files = anchors(opts.threshold_root,engine,src)
    fresh = {indexed_name(k):engine.index_glb(files[kits[k]["corrected_near"]["file"]]) for k in KEYS}
    reports = bind(engine,audit,proof,src,kits,evidence,files,fresh)
    total = json.loads(reports["entry-index-v2.json"])["totals_near_plus_specified_extras"]
    count = negative_tests(engine,audit,v1,proof,src,kits,files,fresh,reports)
    generated = {**fresh,**reports}
    if opts.output:
        dst = opts.output.resolve()
        roots = (TOOLS,STOCK,HERE,opts.threshold_root)
        need(not any(dst.is_relative_to(x.resolve()) for x in roots), "preserve source kits")
        dst.mkdir(parents=True,exist_ok=False)
        for name,data in generated.items():
            with (dst/name).open("xb") as f:
                f.write(data)
    else:
        dst = HERE
    for name,data in generated.items():
        need(data == checked(dst,name,engine.digest(data)), "byte replay mismatch")
    if opts.blender:
        blender_check(importer,opts.threshold_root,kits,dst,total)
    print("PASS",count,"negative controls; three atomic kits, five entry prisms")
    print(json.dumps(total,sort_keys=True))


if __name__ == "__main__":
    main()
