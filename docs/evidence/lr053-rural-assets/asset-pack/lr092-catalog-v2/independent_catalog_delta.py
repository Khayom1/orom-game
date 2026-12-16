#!/usr/bin/env python3
"""Peer replay for a fixed catalog delta; use only a reviewed, isolated checkout."""
import argparse
from copy import deepcopy
from hashlib import sha256, sha1
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import struct
import subprocess
import sys
import tempfile

V1_COMMIT = "bb500a5ffd037e75d6883c19f6e38558999f7bb0"
V1_SUBTREE = "ac9343593a5fd6ac7890b8e1da96b589939626db"
AP = "docs/evidence/lr053-rural-assets/asset-pack/"
HOUSES = {"gil_i_safed","havlii_bogh","du_hujra"}


def verify(condition, note):
    if not condition:
        raise ValueError(note)


def oid(b):
    return sha1(f"blob {len(b)}\0".encode()+b).hexdigest()


def digest(b):
    return sha256(b).hexdigest()


def pairs(items):
    out = {}
    for key,value in items:
        verify(key not in out, "duplicate: "+key)
        out[key] = value
    return out


def parse(b):
    return json.loads(b, object_pairs_hook=pairs, parse_constant=lambda _:verify(False,"nonfinite"))


def add(index, records):
    for name, value in records.items():
        p = PurePosixPath(name)
        verify(not p.is_absolute() and '..' not in p.parts and p.as_posix() == name
               and '\\' not in name and name not in index, "ambiguous input: "+name)
        index[name] = value


def files_in(root):
    for p in root.rglob("*"):
        verify(not p.is_symlink(), "symlink: "+p.name)
        if not p.is_dir():
            verify(p.is_file() and not p.stat().st_mode & 0o111, "nonregular or executable input")
            yield p.relative_to(root).as_posix()


def check_file(root,name,rec):
    verify(len(rec) in (3,4) and rec[0] == "100644", "mode/length: "+name)
    data = (root/name).read_bytes()
    verify(len(data) == rec[2] and oid(data) == rec[1], "Git bytes: "+name)
    if len(rec)==4:
        verify(digest(data) == rec[3], "sha256: "+name)
    return len(data)


def old_inputs(folder, bundle):
    # Validate all published v1 files independently, before any reviewed code is run.
    verify(not folder.is_symlink() and subtree(folder)==V1_SUBTREE, "not exact v1 subtree")
    plan = parse((folder/"catalog.json").read_bytes())
    lock = parse((folder/"sources.lock.json").read_bytes())
    verify(set(plan["blocking_source_holds"]) == HOUSES and plan["paired_source_preflight"]=="HOLD",
           "v1 house holds missing")
    index = {}
    for pkg in lock["packages"].values():
        add(index, pkg["files"])
    add(index,lock["motion_references"])
    name = AP+"lr084-quality-gates/assets.lock.json"
    check_file(bundle,name,index[name])
    legacy = parse((bundle/name).read_bytes())
    for pkg in legacy["packages"]:
        add(index,pkg["files"])
    total = sum(check_file(bundle,n,t) for n,t in index.items())
    verify((len(index),total) == (453,20683719), "wrong v1 identity domain")
    return plan,index


def local_git_size_replay(store, index):
    args = ["git","--no-replace-objects","-C",str(store),"-c","protocol.allow=never",
            "cat-file","--batch-check=%(objectname) %(objecttype) %(objectsize)"]
    git_env = {"PATH":os.environ["PATH"],"GIT_NO_LAZY_FETCH":"1","GIT_CONFIG_NOSYSTEM":"1",
               "GIT_CONFIG_GLOBAL":os.devnull,"GIT_TERMINAL_PROMPT":"0","GIT_ALLOW_PROTOCOL":""}
    result = subprocess.run(args,env=git_env,check=True,capture_output=True,timeout=45,
                            input="".join(rec[1]+"\n" for rec in index.values()).encode())
    verify(result.stdout.decode().splitlines()==[f"{r[1]} blob {r[2]}" for r in index.values()],
           "local Git object identity/type/size mismatch")

def subtree(root):
    """Rebuild Git tree identity from the flat union, independent of the author's lock."""
    entries = []
    for p in root.iterdir():
        verify(not p.is_symlink(), "unexpected link")
        key = p.name.encode("utf-8")
        if p.is_dir():
            mode, ident, order = b"40000", subtree(p), key+b"/"
        else:
            verify(p.is_file() and not p.stat().st_mode & 0o111,"wrong local source type")
            mode, ident, order = b"100644", oid(p.read_bytes()), key
        entries.append((order,mode+b" "+key+b"\0"+bytes.fromhex(ident)))
    body = b"".join(x[1] for x in sorted(entries))
    return sha1(f"tree {len(body)}\0".encode()+body).hexdigest()


def new_inputs(bundle, index):
    added = {}
    for dirname, expectation in UPSTREAM.items():
        folder = bundle / (AP + "lr087/") / dirname
        verify(folder.is_dir() and not folder.is_symlink() and subtree(folder)==expectation["subtree"],
               "wrong upstream subtree: "+dirname)
        subset = {}
        for path in files_in(folder):
            f = folder/path
            raw = f.read_bytes()
            subset[f.relative_to(bundle).as_posix()] = ["100644", oid(raw), len(raw), digest(raw)]
        verify(len(subset)==expectation["files"] and sum(t[2] for t in subset.values())==expectation["bytes"],
               "wrong upstream extent")
        add(added,subset)
    add(index,added)
    verify(set(files_in(bundle))==set(index),"extra or missing input")
    return added

def staged_stream(data):
    """Fingerprint expanded triangle attributes, not encoded vertex count or AABB."""
    magic, ver, size, text_size, kind = struct.unpack_from("<4sIII4s",data)
    verify((magic,ver,size,kind)==(b"glTF",2,len(data),b"JSON"), "not glTF 2")
    gltf = parse(data[20:20+text_size])
    length,chunk = struct.unpack_from("<I4s",data,20+text_size)
    binary = data[28+text_size:]
    verify(chunk==b"BIN\0" and length==len(binary),"bad binary buffer")
    signature = sha256()
    def frame(b):
        signature.update(struct.pack("<I",len(b)))
        signature.update(b)

    def accessor(number):
        a = gltf["accessors"][number]
        v = gltf["bufferViews"][a["bufferView"]]
        verify(v["buffer"]==0 and "sparse" not in a,"unexpected house stream")
        code = a["componentType"]
        width = {5121:1,5123:2,5125:4,5126:4}[code]*{"SCALAR":1,"VEC3":3,"VEC4":4}[a["type"]]
        offset = v.get("byteOffset",0)+a.get("byteOffset",0)
        stride = v.get("byteStride",width)
        stop = offset + (a["count"]-1)*stride + width
        verify(offset>=0 and stride>=width and 0<a["count"]<=1_000_000
               and stop<=v.get("byteOffset",0)+v["byteLength"]<=len(binary), "bad accessor range")
        return [binary[i:i+width] for i in range(offset,stop,stride)]

    stats = dict(vertices=0,triangles=0,primitives=0,indexed=0)
    for mesh in gltf["meshes"]:
        frame(b"mesh")
        for part in mesh["primitives"]:
            verify(part.get("mode",4)==4 and set(part["attributes"])=={"POSITION","NORMAL","COLOR_0"},
                   "wrong mode or attribute set")
            attrs = [accessor(part["attributes"][key]) for key in ("POSITION","NORMAL","COLOR_0")]
            n = len(attrs[0])
            verify(n == len(attrs[1]) == len(attrs[2]), "different attribute lengths")
            if "indices" in part:
                indices = [int.from_bytes(b,"little") for b in accessor(part["indices"])]
                stats["indexed"] += 1
            else:
                indices = range(n)
            verify(len(indices)%3 == 0 and max(indices)<n, "bad face references")
            stats["vertices"] += n
            stats["triangles"] += len(indices)//3
            stats["primitives"] += 1
            frame(str(part.get("material")).encode())
            for attr in attrs:
                frame(b"".join(attr[i] for i in indices))
    return signature.hexdigest(),stats

UPSTREAM={
    "school-route-v1": {
        "commit": "8c710e18bc76e46c8f5ec870778329f44d858be9",
        "parent": "fa4ccb34e8e3119e671ca9023009a531e2d39a64",
        "tree": "add79a588f39cc25e396eb06ab816c244358fccf",
        "subtree": "667011fac5c23d2d9cf888eb9a4a208044bb1a7a",
        "files": 6,
        "bytes": 56025
    },
    "houses-index-v1": {
        "commit": "5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab",
        "parent": "ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3",
        "tree": "29f7ca93ca06fd97c103ee9a6714d98fc64ea90c",
        "subtree": "e3ce13e547cde8c1c32f497bd64c46be3cb2220a",
        "files": 16,
        "bytes": 548815
    },
    "houses-threshold-v1": {
        "commit": "f737c298592d4a77d4ff2b44c18de1a3699f26aa",
        "parent": "ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3",
        "tree": "58634086cb0391ad010b984074219bd90f310e04",
        "subtree": "ba2a2fe7057b2c79f369ef4c25fa0c745f6f125c",
        "files": 13,
        "bytes": 533173
    },
    "houses-entry-index-v2": {
        "commit": "e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea",
        "parent": "5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab",
        "tree": "b3f9e65ff67ef61598015952ba8ed2eec6944189",
        "subtree": "d377b7250dcb3062fa39ce82996d696849085d90",
        "files": 9,
        "bytes": 432240
    }
}

def reference_domain(old,bundle):
    kit = bundle/AP/"lr087"
    stock_index = kit/"houses-index-v1"
    threshold = kit/"houses-threshold-v1"
    contract = (threshold/"threshold-contract.json").read_bytes()
    raw_index = parse((stock_index/"index.json").read_bytes())
    corrected = parse(contract)
    verify(parse((threshold/"independent-evidence.json").read_bytes())["reviewed_contract_sha256"]==digest(contract)
           and corrected["stock_commit"]==raw_index["commit"]==old["package_pins"]["houses"]["commit"],
           "mismatched source ancestry")
    groups = {}
    totals = [0,0,0,0,0]
    for key in sorted(HOUSES):
        base = old["buildings"][key]
        patch = corrected["compound_assets"][key]
        alt = raw_index["compounds"][key]
        groups[key] = {}
        for tier in ("near","far"):
            original = (bundle / base[tier]["path"]).read_bytes()
            indexed = (stock_index/alt[tier]["file"]).read_bytes()
            first, a = staged_stream(original)
            second, b = staged_stream(indexed)
            verify(first==second and b["indexed"]==b["primitives"] and a["indexed"]==0
                   and a["triangles"]==b["triangles"]==base[tier]["triangles"]
                   and digest(indexed)==alt[tier]["sha256"], "old indexed stream mismatch")
            groups[key][tier] = first
            totals = [u+v for u,v in zip(totals, [len(original),len(indexed),a["vertices"],b["vertices"],b["triangles"]])]
        # Far alone matching stock is not a license to select one half of the old indexed pair.
        near = (threshold / patch["corrected_near"]["file"]).read_bytes()
        groups[key]["corrected_near"] = staged_stream(near)[0]
        verify(groups[key]["near"]!=groups[key]["corrected_near"]
               and digest(near)==patch["corrected_near"]["sha256"]
               and patch["matching_unchanged_far"]["sha256"]==base["far"]["sha256"],
               "no separation between corrected and stock near")
        ramp = patch["optional_static_ramps"]
        verify(digest((threshold / ramp["file"]).read_bytes())==ramp["sha256"]
               and ramp["instantiate_once_across_lods"] is True, "ramp binding changed")
    verify(totals==[579624,458796,20304,14452,6768], "stock-only totals")
    return groups,corrected,raw_index

def cli(entry, args, expected):
    call = [sys.executable, "-I", "-O", "-B", str(entry[0]), "--base", str(entry[1]), *map(str,args)]
    out = subprocess.run(call, capture_output=True, timeout=45)
    verify(out.returncode==expected, f"CLI {expected} != {out.returncode}, {out.stderr[:180]!r}")
    if expected == 1:
        verify(not out.stdout and out.stderr.startswith(b"SOURCE_REFUSED:"),
               "expected explicit refusal, not a crash")
    return out.stdout


def control_proposals(entry, args, plan, folder, changes):
    controls = []
    p = folder/"private-comparison.json"
    def refused(name,data):
        p.write_bytes(data)
        try:
            cli(entry,[*args,"--compare",p],1)
        except ValueError as exc:
            raise ValueError("unsafe proposal accepted or failed unexpectedly: "+name) from exc
        controls.append(name)
    good = json.dumps(plan,ensure_ascii=False,separators=(",",":"),allow_nan=False).encode()
    p.write_bytes(good)
    cli(entry,[*args,"--compare",p],0)
    for name, path, value in changes:
        other = deepcopy(plan)
        cursor = other
        for key in path[:-1]:
            cursor = cursor[key]
        if value is Ellipsis:
            del cursor[path[-1]]
        else:
            cursor[path[-1]]=value
        wrong = json.dumps(other,ensure_ascii=False,separators=(",",":"),allow_nan=False).encode()
        verify(wrong!=good,"negative case changed nothing: "+name)
        refused(name,wrong)
    refused("duplicate approval key, last false",b'{"apk_authorized":true,'+good[1:])
    refused("whole catalog truncated",good[:-1])
    refused("fabricated non-finite device result",b'{"A35":NaN,'+good[1:])
    return controls


def mutate_copy(entry, bundle, dest, cases):
    # No hard links: only unique files inside a new private temporary directory are modified.
    copy = dest/"union"
    shutil.copytree(bundle,copy,copy_function=shutil.copyfile)
    checked = []
    for label,rel,replacement in cases:
        f = copy/rel
        original = f.read_bytes()
        verify(replacement!=original, "inert case: "+label)
        if replacement is None:
            f.rename(dest/"held-out")
        else:
            f.write_bytes(replacement)
        try:
            cli(entry, ["--bundle",copy],1)
        except ValueError as e:
            raise ValueError("unrejected bundle change: "+label) from e
        finally:
            if replacement is None:
                (dest/"held-out").rename(f)
            else:
                f.write_bytes(original)
        checked.append(label)
    cli(entry, ["--bundle",copy],0)
    return checked

MOTION = {
    "school": {
        "commit": "fa4ccb34e8e3119e671ca9023009a531e2d39a64",
        "tree": "9192b095c8e139e6231250dbf2e056d5bdf3bcbb",
        "files": {
            "game/player.gd": "2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
            "project.godot": "c90ac9d53b1f0496f0be56d97e7eeec7ee993338"
        }
    },
    "visitor_office": {
        "commit": "2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b",
        "tree": "7e92718d391d8c2c6e120e8275d09f1853f29650",
        "files": {
            "game/player.gd": "2d4d9fcf1b2c8595a1089927ac04b037b624cadd",
            "project.godot": "c90ac9d53b1f0496f0be56d97e7eeec7ee993338"
        }
    },
    "general_grocery": {
        "commit": "1cefb799ad4b6519b02ead0aded31d546c5cdf31",
        "tree": "f8faa0893de3858cf0817f9612856d8917aff082",
        "files": {
            "game/player.gd": "d8b9732c6b012af0120ff8aba281c6d8dac9e9fb",
            "project.godot": "c90ac9d53b1f0496f0be56d97e7eeec7ee993338"
        }
    }
}


def encoded(plan):
    return (json.dumps(plan,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False)+"\n").encode()


def validate_lock(v1,v2,bundle,added):
    lock = parse((v2/"delta.lock.json").read_bytes())
    base = lock["base_catalog"]
    verify(base["commit"]==V1_COMMIT and base["parent"]=="bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c"
           and base["tree"]=="47b1c40be848b45852f996b777e6c38cb649a3c4"
           and len(base["files"])==8, "wrong upstream verifier")
    for path,rec in base["files"].items():
        verify(path==AP+"lr092-catalog-v1/"+Path(path).name,"alias of v1 path")
        check_file(v1,Path(path).name,rec)
    profiles = lock["historical_profiles"]
    verify(set(profiles)==set(MOTION),"partial motion references")
    for name, pin in MOTION.items():
        actual = profiles[name]
        verify(actual["commit"]==pin["commit"] and actual["tree"]==pin["tree"]
               and set(actual["files"])==set(pin["files"]),"historical source mapping")
        for f, expected in pin["files"].items():
            item = actual["files"][f]
            rel = item["verified_bytes_at"]
            verify(rel.startswith("references/") and rel.endswith("/"+f)
                   and oid((bundle/rel).read_bytes())==expected==item["git_blob"],"profile blob")
    union = {}
    expected_commits = {v["commit"] for v in UPSTREAM.values()}
    verify(len(lock["packages"])==len(expected_commits) and
           {v["commit"] for v in lock["packages"].values()}==expected_commits,"missing revision")
    for pkg in lock["packages"].values():
        dirname = next(name for name,r in UPSTREAM.items() if r["commit"]==pkg["commit"])
        pin = UPSTREAM[dirname]
        verify(pkg["parent"]==pin["parent"] and pkg["tree"]==pin["tree"]
               and len(pkg["files"])==pin["files"]
               and all(name.startswith(AP+"lr087/"+dirname+"/") for name in pkg["files"]),
               "unapproved lineage or scope")
        add(union,pkg["files"])
    verify(union==added,"new lock differs from independent trees")
    return lock


def recompose(old, v2, lock, index, signatures, threshold, bundle):
    delta = parse((v2/"delta.json").read_bytes())
    change = deepcopy(delta["changes"])
    edits = change.pop("buildings")
    expected = deepcopy(old)
    expected.update(change)
    expected["buildings"].update(edits)
    plan = expected
    verify(digest(encoded(plan))==delta["compiled_catalog_sha256"], "full output reconstruction")
    verify(plan["delta_lock_sha256"]==digest((v2/"delta.lock.json").read_bytes())
           and plan["verified_files"]==len(index)
           and plan["verified_bytes"]==sum(x[2] for x in index.values()),"partial pin count")
    verify(all(t["apk_authorized"] is t["placement_authorized"] is False
               and t["native_acceptance"]==t["device_acceptance"]=="UNVERIFIED" for t in (plan,delta)),
           "premature promotion")
    verify(plan["integration_owner"]=="JARVIS 1" and plan["lineage_lr084"]==old["lineage_lr084"] and
           plan["historical_evidence_profiles"]==lock["historical_profiles"],"old constraints lost")
    verify(set(edits)==HOUSES|{"school"} and set(plan["buildings"])==set(old["buildings"]) and
           sorted(set(old["buildings"])-set(edits))==delta["inherited_unchanged_buildings"],"row coverage")
    for key,p in old["package_pins"].items():
        verify(plan["package_pins"][key]==p,"displaced source pin")
    for key,p in lock["packages"].items():
        verify(plan["package_pins"][key]=={"commit":p["commit"],"parent":p["parent"],
                                          "tree":p["tree"],"file_count":len(p["files"])},
               "incomplete compiled source pin")
    rows = plan["buildings"]
    verify(all(x["placement_authorized"] is False and x["native"]=="UNVERIFIED" for x in rows.values()),
           "implicit placement")
    school,ss = rows["school"],old["buildings"]["school"]
    verify(all(school[t]==ss[t] for t in ("near","far","source_rights","base_box_count"))
           and school["proxy_contract"]["sha256"]=="e91b7d8b540c08f94264d83727897c1b3dea1597bfb1543fd4a26b89caa592ac"
           and school["superseded_reference_only"]==ss["proxy_contract"] and school["forecourt_verified"] is False
           and school["static_source_route"]["segments"]==13 and school["base_box_count"]==23,
           "wrong school selection, stock proxy or fabricated site connection")
    verify(plan["house_variants"]["stock_index"]["selected"] is False, "stock indexed kit selected")
    for k in HOUSES:
        new,initial = rows[k],old["buildings"][k]
        patch = threshold["compound_assets"][k]
        verify(new["far"]==initial["far"] and new["source_rights"]==initial["source_rights"]
               and new["ramp"]["sha256"]==patch["optional_static_ramps"]["sha256"]
               and new["ramp_hulls"]==len(patch["entries"])
               and new["inward_directions_overriding_stock"]==
                   {e["id"]:e["inward_direction_contract"] for e in patch["entries"]},"house contract drift")
        b = (bundle/new["near"]["path"]).read_bytes()
        signature,metrics = staged_stream(b)
        verify(signature==signatures[k]["corrected_near"]!=signatures[k]["near"]
               and metrics["triangles"]==new["near"]["triangles"]
               and new["near"]["sha256"]==digest(b),"stale indexed or raw near selected")
    verify(sum(rows[k]["ramp_hulls"] for k in HOUSES)==5 and
           plan["persistent_ramp_triangles_excluding_shells"]==sum(rows[k]["ramp"]["triangles"] for k in HOUSES)==80
           and plan["shell_triangle_sum_excluding_leaves"]=={
               t:sum(r[t]["triangles"] for r in rows.values()) for t in ("near","far")
           }=={"near":20558,"far":5688},"tier or persistent counts")
    return plan

def faults(plan,old):
    school = ["buildings","school"]
    cases = [
        ("whole source pin omitted",["package_pins","school_route"],Ellipsis),
        ("wrong ancestral commit",["package_pins","threshold","parent"],V1_COMMIT),
        ("partial delta tree",["package_pins","threshold","tree"],Ellipsis),
        ("stock index pin exchanged",["package_pins","stock_index","commit"],UPSTREAM["houses-threshold-v1"]["commit"]),
        ("partial source bytes",["verified_bytes"],plan["verified_bytes"]-1),
        ("partial source count",["verified_files"],plan["verified_files"]-1),
        ("omit inherited clinic",["buildings","clinic"],Ellipsis),
        ("remove historical motion file",["historical_motion_inputs","files"],{}),
        ("collapse historical player identity",["historical_evidence_profiles","school","files","game/player.gd","git_blob"],
         MOTION["general_grocery"]["files"]["game/player.gd"]),
        ("erase earlier placement holds",["lineage_lr084","restrictions"],[]),
        ("school forecourt approval",school+["forecourt_verified"],True),
        ("school new route with old proxies",school+["proxy_contract"],old["buildings"]["school"]["proxy_contract"]),
        ("school swept contact reduced to static",school+["static_source_route","segments"],1),
        ("school native claim",school+["native"],"PASS"),
        ("stock index preferred",["house_variants","stock_index","selected"],True),
        ("du hujra wrong detached vector",["buildings","du_hujra","inward_directions_overriding_stock","канорӣ_дар_1"],[1,0,0]),
        ("drop persistent ramp shape",["buildings","du_hujra","ramp_hulls"],1),
        ("omit persistent ramp counts",["persistent_ramp_triangles_excluding_shells"],0),
        ("pretend handset verified",["device_acceptance"],"VERIFIED"),
        ("invent A35 benchmark",["physical_A35_fps"],60),
        ("pretend native verified",["native_acceptance"],"VERIFIED"),
        ("stage world automatically",["placement_authorized"],True),
        ("substitute numeric authorization",["apk_authorized"],0),
        ("grant export",["apk_authorized"],True),
        ("declare combined readiness",["consolidated_test_ready"],True),
        ("promote source gate to ready",["paired_source_preflight"],"READY"),
    ]
    for key in sorted(HOUSES):
        old_index = plan["house_variants"]["stock_index"]["compounds"][key]
        prefix = ["buildings",key]
        for tier in ("near","far"):
            cases.append((key+" stale indexed "+tier,prefix+[tier],old_index[tier]))
        cases.append((key+" stock porch with cropped near",prefix+["overhead"],plan["house_variants"]["stock_index"]["overhead"]))
        cases.append((key+" activation without ramp",prefix+["ramp"],Ellipsis))
    for key in sorted(plan["remaining_acceptance_holds"]):
        cases.append(("drop "+key+" hold",["remaining_acceptance_holds",key],Ellipsis))
    cases.extend([
        ("drift rebind commit",["package_pins","entry_index","commit"],V1_COMMIT),
        ("select threshold-only",["house_variants","threshold","selected"],True),
        ("drop corrected overhead",["buildings","du_hujra","overhead"],None),
        ("restore stale triangle addresses",["buildings","du_hujra","remapped_triangle_starts"],0),
        ("lower collider count",["buildings","havlii_bogh","fixed_shape_count_including_ramps"],42),
        ("assign raw DEFLATE shrinkage",["packaging_savings"],True)])
    return cases


def raw_faults(plan,bundle):
    stock = plan["house_variants"]["stock_index"]
    cases = [("missing school route peer",plan["buildings"]["school"]["route_peer"]["path"],None),
             ("missing stock reference",stock["index"]["path"],None),
             ("missing threshold contract",plan["buildings"]["du_hujra"]["threshold_contract"]["path"],None)]
    peer = plan["house_variants"]["corrected_entry_index"]
    cases += [("missing rebind evidence",peer["peer"]["path"],None),
              ("replace rebound overhead with valid old contract",peer["overhead"]["path"],
               (bundle/stock["overhead"]["path"]).read_bytes())]
    for key in sorted(HOUSES):
        row = plan["buildings"][key]
        old = stock["compounds"][key]
        cases.append((key+" stale near bytes",row["near"]["path"],(bundle/old["near"]["path"]).read_bytes()))
        cases.append((key+" indexed far substitution",row["far"]["path"],(bundle/old["far"]["path"]).read_bytes()))
    return cases

HOLD_KEYS = {"legacy_siting","mobile","native","packaging","release","school_forecourt"}
PINS = {
    "check_delta.py":"8f749674a68d6a99d5a46310e9c2bf0f46ec3b9947ea4a97105c09bbb65fe1e6",
    "delta.lock.json":"a9af3a28a314b64b8ca6de491f477ac147e5a1bcbe21fdee043ce46483bde30e",
    "delta.json":"f34af08b7af0a692275d3aea2e086217aacf829c2d81dd57c75fa28e93dd203b"
}


def final_selection(plan, bundle):
    verify(set(plan["remaining_acceptance_holds"])==HOLD_KEYS and
           all(plan["remaining_acceptance_holds"].values())
           and plan["paired_source_preflight"]=="SOURCE_ONLY" and plan["blocking_source_holds"]=={},
           "source and downstream holds not separated")
    active = plan["house_variants"]["corrected_entry_index"]
    verify(active["selected"] is True and plan["house_variants"]["threshold"]["selected"] is False
           and active["state"]=="STATIC_SOURCE_ONLY","partial or conflicting source selection")
    rows = [plan["buildings"][k] for k in sorted(HOUSES)]
    verify(all(r["selected_recipe"]==active["binding"] and r["overhead"]==active["overhead"]
               and r["near"]["commit"]==active["binding"]["commit"]==UPSTREAM["houses-entry-index-v2"]["commit"]
               and r["fixed_shape_count_including_ramps"]==r["base_box_count"]+r["new_overhead_boxes"]+r["ramp_hulls"]
               and r["source_hold"] is None for r in rows), "unbound source recipe")
    verify([sum(r[k] for r in rows) for k in ("base_box_count","new_overhead_boxes","ramp_hulls","remapped_triangle_starts")]
           ==[114,80,5,37],"wrong proxy/remap totals")
    # This local codec comparison cannot substitute for Android packaging or runtime measurements.
    import zlib
    def compressed(n):
        c = zlib.compressobj(6, wbits=-15)
        return len(c.compress(n)+c.flush())
    samples = {}
    for rec in ("corrected_unindexed_reference_only","near"):
        data = [(bundle/r[rec]["path"]).read_bytes() for r in rows]
        samples[rec] = {"raw":sum(map(len,data)), "deflate6":sum(map(compressed,data))}
    verify(samples["near"]["raw"] < samples["corrected_unindexed_reference_only"]["raw"] and
           samples["near"]["deflate6"] > samples["corrected_unindexed_reference_only"]["deflate6"],
           "recheck packaging hold with this zlib version")
    samples["zlib_runtime"] = zlib.ZLIB_RUNTIME_VERSION
    return samples


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    for name in ("catalog","base","bundle","git"):
        ap.add_argument("--"+name,type=Path,required=True)
    args = ap.parse_args()
    v1,v2,bundle = args.base,args.catalog,args.bundle
    for filename,expected in PINS.items():
        f = v2/filename
        verify(f.is_file() and not f.is_symlink() and digest(f.read_bytes())==expected,"unreviewed checker or plan")
    previous, index = old_inputs(v1,bundle)
    added = new_inputs(bundle,index)
    local_git_size_replay(args.git,index)
    signatures, threshold, _ = reference_domain(previous,bundle)
    lock = validate_lock(v1,v2,bundle,added)
    plan = recompose(previous,v2,lock,index,signatures,threshold,bundle)
    raw = encoded(plan)
    verify(digest(raw)=="88d1c004665140eb3b83123af35b7f825b796edd6463a7bbf7c1ff97919b6f45",
           "compiled catalog is not the exact reviewed projection")
    sizes = final_selection(plan,bundle)
    entry = (v2/"check_delta.py",v1)
    for source in (["--bundle",bundle],["--git",args.git]):
        for flags,status in [([],0),(["--intake"],0),(["--integration"],2),(["--intake","--integration"],2)]:
            verify(cli(entry,[*source,*flags,"--print-catalog"],status)==raw,"CLI mismatch")
    with tempfile.TemporaryDirectory(prefix="review-") as folder:
        tmp = Path(folder)
        bad_plans = control_proposals(entry,["--bundle",bundle],plan,tmp,faults(plan,previous))
        bad_inputs = mutate_copy(entry,bundle,tmp,raw_faults(plan,bundle))
    print(json.dumps(dict(scope="source selection only; neither placement, release, mobile nor native evidence",
                          old_catalog_tree=V1_SUBTREE, upstream=UPSTREAM,
                          modes=["bundle","local_git"], source_exit=0, integration_exit=2,
                          files=len(index),bytes=sum(t[2] for t in index.values()),delta_files=len(added),
                          canonical_sha256=digest(raw), historical_player_blobs=2,
                          remaining_holds=sorted(HOLD_KEYS),corrected_near_only_measurements=sizes,
                          expanded_streams=signatures,rejected_plans=bad_plans,rejected_inputs=bad_inputs),
                     sort_keys=True,indent=2))


if __name__ == "__main__":
    main()
