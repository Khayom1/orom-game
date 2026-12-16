#!/usr/bin/env python3
"""Opt-in, sealed LR-101 source overlay projection. Never write to a baseline or load asset code."""
import argparse
import ctypes
import errno
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import stat
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import uuid

HERE=Path(__file__).resolve().parent
OWNER="b402a920d00f62de5029602d6838eff4b93b6097"
SCHEMA="orom.j2.post-lr097-opt-in-plan/1"
BASE_CATALOG="88d1c004665140eb3b83123af35b7f825b796edd6463a7bbf7c1ff97919b6f45"
BASE_DEFAULT="a2f83f73e2c1be7aa909f43d581210314f4bc21b977dcd677f01fbceb8d6c9f9"
BASE_MAT="0e9c00a87ef2d556202093d0dd350db528f777731deb474150c114e1b2d2762b"
PLAN_FILE_SHA = "26fdeaa160061ad64de1d4ef80ebaf53828f176218ab74226f54dfe0d26f052b"
PLAN_FILES = {"overlay.py":PLAN_FILE_SHA,
              "overlay.lock.json":"f4d2f3cdf57539071611ebedfccbb7d8e8fed97427fc0348edacfd90c0d61008"}
DEST = "overlay-handoff"
SEAL = "overlay-receipt.json"
HOLDS = {"legacy_siting","school_forecourt","native","mobile","packaging","release"}
OVERLAY_HOLDS = HOLDS | {"clinic_site_join","shop_site_joins","source_view_native"}
OWNER_SHA = "666ad07887ca2d49d06b162799e5ea0f4ed2a192e8d95d9c2191ca443799a7ab"
ACCEPTANCE_SHA = "d4c2a8e02e3ceac01c0e72f1e1fd0c71660d438f93e3e5538747d2d7fb089117"
BINDINGS = {
    "clinic-porch-v2":{"clinic.fixed_proxy_contract"},
    "school-lod-v1":{"school.lod_policy"},
    "shop-edges-v1":{"general.support_additions","grocery.support_additions"},
    "du-mat-v3":{"du_hujra.near","du_hujra.matched_selector","du_hujra.overhead_contract"}
}
OP_MODES = {
    "clinic-porch-v2":"REPLACE_ONE_FIXED_SET_SOURCE_PROPOSAL",
    "du-mat-v3":"ATOMIC_DU_MAT_ART_OPT_IN_SOURCE_PROPOSAL",
    "school-lod-v1":"REPLACE_POLICY_KEEP_FIXED_SET_SOURCE_PROPOSAL",
    "shop-edges-v1":"ATOMIC_APPEND_TWO_SUPPORTS_EACH_SHOP_SOURCE_PROPOSAL",
    "civic-visual-v1":"FIXED_CAMERA_HISTORICAL_EVIDENCE_ONLY",
    "materializer-v1":"RUNBOOK_AND_REPLAY_ONLY",
    "house-transport-entry-v2":"ENTRY_V2_OFFLINE_TRANSPORT_ONLY",
    "house-transport-stock-v1":"STOCK_ARCHIVAL_COMPARISON_ONLY",
}
STAGED_SUFFIXES = {".json",".glb",".txt",".md",".png",".svg",".webp",".zip"}
P = "docs/evidence/lr053-rural-assets/asset-pack/"
UPSTREAM_PUB = {
    "clinic-porch-v2": {
        "commit": "04ad5381a6babcd1660f4a0ce921ead7d085ff93",
        "files": {
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/clinic-porch-v2/README.md": "e974e59149c88dbb92e3518d32bb503abc83f93d",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/clinic-porch-v2/clinic-proxies-v2.json": "07e767af4e3d5867b106c7825fcfcba348852d5a",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/clinic-porch-v2/clinic-route-evidence.json": "a0f35b9fd8c2a1b02f9e22d3a20778a7e5a083b5",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/clinic-porch-v2/independent-clinic-result.json": "dfb9d9a7fe022ef024c7f9f2753ce85649145c02"
        }
    },
    "school-lod-v1": {
        "commit": "2cc0f4639cb2e38fb409dfc33747c1585887bdb1",
        "files": {
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/school-lod-v1/README.md": "8e729a5db14290122b360bec60cc3563bb65fcc0",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/school-lod-v1/independent-evidence.json": "218acc3b458183e29bb73aeea1c96097b8bf76b5",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/school-lod-v1/school-lod-contract.json": "8cfc021b333600a13dbb99395b0e8f60e4bbe9c4",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/school-lod-v1/school-lod-evidence.json": "f200d9c19284ca83beb3d1b494a9af203727bd11"
        }
    },
    "shop-edges-v1": {
        "commit": "73964ecaa1b61e0b455eb97cdecd1f9ba12c5100",
        "files": {
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/shop-edges-v1/README.md": "60a1c44abf51a0b7d75fe935bad11b930f820c36",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/shop-edges-v1/independent-shop-edges-result.json": "3f907fb374c85850c9c17e6defef1ac43e3ca42a",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/shop-edges-v1/shop-edge-contract.json": "20854e6c50f08d175e7a68d709acf4761d0277d5",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/shop-edges-v1/verified-tree.json": "cd8425e38510f7a1f1a8f4014a5c3a1eb314ed8b"
        }
    },
    "civic-visual-v1": {
        "commit": "9cf0e32eb8248aca0c8b9787cc40c34b514e4511",
        "files": {
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/civic-visual-v1/README.md": "876427d8fc9eac68edb0620fefe767f388cfb980",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/civic-visual-v1/blender-receipt.json": "c7b11e918bf267efd0b74063915d824db529801d",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/civic-visual-v1/contact-sheet.png": "4e506abda77509ffb8a5cf55e89713c3698ea6a9",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/civic-visual-v1/controls.json": "02f1ab2d9f0885aa74b654d51226e87e992ce8b9",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/civic-visual-v1/peer-visual.json": "f6baf7347cc34aff0897d3064c4a6e367493ff3b",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/civic-visual-v1/reference.json": "f4ef2fe812c2962ce1a3b32708fd47750d0c7576"
        }
    },
    "house-transport-entry-v2": {
        "commit": "b5a09666331acedc5c156273c289c3320ab1b239",
        "files": {
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/README.md": "eec1ab3a68879f7743db1a838d892b7a5ce6d438",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/blender-evidence.json": "8612a48f2b05af26416af1335053b0548743b1ad",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/direct-layout-evidence.json": "5fba3bbd48d0e83e75edaebec7cac9e039eb8f3c",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/entry-index-v2.zip": "074e690071e740146d654e0b330e3629273f4067",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/evidence.json": "c1ca27a506aed2983f6f7e6a17f463003049e74f",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/independent-transport-result.json": "a40f5d32c92ccb82e4d048ad66e62f2a7ac625bb",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/stock-index-v1.zip": "12cc003ac82f6c084e86b7a7945bc3d57401f75b"
        }
    },
    "house-transport-stock-v1": {
        "commit": "b5a09666331acedc5c156273c289c3320ab1b239",
        "files": {
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/README.md": "eec1ab3a68879f7743db1a838d892b7a5ce6d438",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/blender-evidence.json": "8612a48f2b05af26416af1335053b0548743b1ad",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/direct-layout-evidence.json": "5fba3bbd48d0e83e75edaebec7cac9e039eb8f3c",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/entry-index-v2.zip": "074e690071e740146d654e0b330e3629273f4067",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/evidence.json": "c1ca27a506aed2983f6f7e6a17f463003049e74f",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/independent-transport-result.json": "a40f5d32c92ccb82e4d048ad66e62f2a7ac625bb",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/house-transport-v1/stock-index-v1.zip": "12cc003ac82f6c084e86b7a7945bc3d57401f75b"
        }
    },
    "materializer-v1": {
        "commit": "b07e2056efbec859b2d14ca28d576ab3c528f9bf",
        "files": {
            "docs/evidence/lr053-rural-assets/asset-pack/lr097/consumer-v1/README.md": "90814960c641e33a21970e2955304f1e866b1467",
            "docs/evidence/lr053-rural-assets/asset-pack/lr097/consumer-v1/independent-materializer-result.json": "ac567a1fbc7743b0ded75e77239a1b2484522077",
            "docs/evidence/lr053-rural-assets/asset-pack/lr097/consumer-v1/replay.json": "fc1cecca1847780b2a76fb4b3fa8665fed213707",
            "docs/evidence/lr053-rural-assets/asset-pack/lr097/consumer-v1/upstream.lock.json": "8e4637e54954467207a8c201b27b6b6575d1391e"
        }
    },
    "du-mat-v3": {
        "commit": "d67bc39369146c246ac293c4ca9152c96cf86fb7",
        "files": {
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-mat-v3/README.md": "86796236c54f0ae523c76a35cdf9944cf109315d",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-mat-v3/du_hujra_mat_near_indexed.glb": "43a25fba983f05de36743852554df04f58c1f71e",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-mat-v3/independent-entry-mat-result.json": "af9aed798a750a26217491de59b07a29c1e4f945",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-mat-v3/mat-contract-v3.json": "64630c7e8a79f3523df077af3301b39c9a1a1084",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-mat-v3/mat-evidence-v3.json": "f48fd7331bb7bd3b1dd5933217d63d5c011d9446",
            "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-mat-v3/planview.webp": "dc89352a9cd9bc926dbfb25ae8437403a8c01055"
        }
    }
}


def need(ok,message):
    if not ok:
        raise ValueError(message)


def canonical(data):
    return (json.dumps(data,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False)+"\n").encode()


def pares(items):
    m={}
    for k,v in items:
        need(k not in m,"duplicate member: "+k)
        m[k]=v
    return m


def parse(raw):
    return json.loads(raw.decode("utf-8"),object_pairs_hook=pares,parse_constant=lambda x:need(False,"nonfinite: "+x))


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def blob(raw):
    return hashlib.sha1(f"blob {len(raw)}\0".encode()+raw).hexdigest()


def safe_path(rel):
    p=PurePosixPath(rel)
    need(p.parts and not p.is_absolute() and p.as_posix()==rel and not set(p.parts)&{"..",".git",".godot",".github"}
         and not any(c in rel for c in ("\x00","\\",":","\n","\r")),"unsafe relative path")
    return p


def pin_read(root,path):
    p=root/safe_path(path)
    need(p.resolve(strict=True)==p and p.is_file() and not (p.stat().st_mode&0o111)
         and p.stat().st_size<4_000_000,"not a sealed ordinary input: "+path)
    return p.read_bytes()


def real_dir(path):
    p=Path(os.path.abspath(path))
    need(p.resolve(strict=True)==p and p.is_dir(),"expected real stationary directory")
    return p


def read_anchor(b,name,digest):
    raw=pin_read(b,"anchors/"+name)
    need(sha(raw)==digest,"baseline anchor drift: "+name)
    return parse(raw)


def anchored(b):
    need(sha(pin_read(b,"ledger/owner.md"))==OWNER_SHA and
         sha(pin_read(b,"ledger/receipt.md"))==ACCEPTANCE_SHA,"ledger cut or acceptance history changed")
    catalog=read_anchor(b,"catalog-v2.json",BASE_CATALOG)
    default=read_anchor(b,"materializer-default.json",BASE_DEFAULT)
    mat=read_anchor(b,"materializer-du-mat-v3.json",BASE_MAT)
    need(catalog["paired_source_preflight"]=="SOURCE_ONLY" and catalog["blocking_source_holds"]=={}
         and set(catalog["remaining_acceptance_holds"])==HOLDS,"candidate misidentified as release")
    for x in (default,mat):
        need(x["game_integration"]=="HOLD" and x["placement_authorized"] is x["release_authorized"] is x["apk_authorized"] is False
             and x["native_acceptance"]==x["device_acceptance"]=="UNVERIFIED"
             and x["remaining_acceptance_holds"]==catalog["remaining_acceptance_holds"],"anchor lost limitations")
    need(default["optional_du_mat"]["selected"] is False and mat["optional_du_mat"]["selected"] is True,
         "materializer profiles reversed")
    return catalog,default,mat


def check_choice(choices):
    checked=set(choices)
    need(len(choices)==len(checked) and checked<=UPSTREAM_PUB.keys(),"duplicate or unknown opt-in")
    archives={"house-transport-entry-v2","house-transport-stock-v1"}
    need(len(checked&archives)<=1 and not ("du-mat-v3" in checked and checked&archives),
         "conflicting archive or explicit mat profile")
    need("du-mat-v3" not in checked or "materializer-v1" in checked,"mat requires exact explicit materializer")
    return checked


def planner_snapshot(path):
    folder=real_dir(path)
    need(PLAN_FILES.keys() <= {p.name for p in folder.iterdir()}, "missing frozen planner inputs")
    for name,expected in PLAN_FILES.items():
        need(sha(pin_read(folder,name))==expected,"planner byte drift: "+name)
    need(PLAN_FILES["overlay.py"]==PLAN_FILE_SHA,"unexpected planner version")
    return folder


def plan_from(folder,b,requested):
    args=[sys.executable,"-IB",str(folder/"overlay.py"),"--bundle",str(b)]
    for key in requested:
        args.extend(("--select",key))
    p=subprocess.run(args,check=False,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=30)
    need(p.returncode==0 and not p.stderr,"upstream plan refused: "+p.stderr.decode("utf-8","replace")[:380])
    x=parse(p.stdout)
    need(p.stdout==canonical(x),"noncanonical upstream plan")
    return x,p.stdout


def allow_role(role,item,source,pub):
    need(type(item) is dict,"malformed role: "+role)
    name=item["repo_path"]
    need(name.startswith(P) and safe_path(name).suffix in STAGED_SUFFIXES,"non-data operation role: "+role)
    need(item["commit"]==pub["commit"] and pub["files"].get(name)==item["git_blob"],
         "stale or mixed immutable publication: "+role)
    raw=pin_read(source,name)
    need(item["bytes"]==len(raw) and item["sha256"]==sha(raw) and item["git_blob"]==blob(raw),
         "raw role mismatch: "+role)
    pointer=item.get("json_pointer")
    if pointer is not None and (pointer or name.endswith(".json")):
        need(type(pointer) is str and name.endswith(".json"),"unexpected pointer")
        pointer_read(parse(raw),pointer)
    return name,raw


def pointer_read(d,p):
    need(type(p) is str and (p=="" or p.startswith("/")),"bad pointer")
    for part in p.split("/")[1:]:
        part=part.replace("~1","/").replace("~0","~")
        need(isinstance(d,dict) and part in d,"pointer mismatch")
        d=d[part]
    return d


STOCK_INDEX_COMMIT="5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab"
STOCK_INDEX = {
    "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-index-v1/du_hujra_far_indexed.glb": "11f2c63a4072e440d0f28cdd5fc6e803e7a1e657",
    "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-index-v1/du_hujra_near_indexed.glb": "14c0914c496e5f9f8cb40080a1cdd112f8dea771",
    "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-index-v1/gil_i_safed_far_indexed.glb": "f406f078b0c3c0c4ae790444d6b756d9d5650e8a",
    "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-index-v1/gil_i_safed_near_indexed.glb": "b20431b8b3da6ece81f734ddbb604cdbe70a0644",
    "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-index-v1/havlii_bogh_far_indexed.glb": "b02222f15b9d2f7962a803598b4477b270067538",
    "docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-index-v1/havlii_bogh_near_indexed.glb": "fb2db6f9e8ddd45f555bd89728820b4623597b7d"
}
REQUIRE_ALIAS={
    "proxy_contract":"fixed_proxy_contract","leaf":"moving_leaf_mesh","overhead":"overhead_contract",
    "ramp":"persistent_ramp_mesh","selected_recipe":"matched_selector","threshold_contract":"threshold_hulls_and_directions"
}
HOUSES=("du_hujra","gil_i_safed","havlii_bogh")
EXPECT_REQUIRE = {
    "clinic-porch-v2":{"clinic."+k for k in ("near","far","proxy_contract")},
    "school-lod-v1":{"school."+k for k in ("near","far","proxy_contract","route_evidence")},
    "shop-edges-v1":{s+"."+k for s in ("general","grocery") for k in ("near","far","leaf","overhead","proxy_contract")},
    "du-mat-v3":{"du_hujra."+k for k in ("near","far","proxy_contract","ramp","threshold_contract","selected_recipe","overhead")},
    "civic-visual-v1":{s+"."+k for s in ("clinic","school","visitor-office") for k in ("near","far")},
    "house-transport-entry-v2":{s+"."+k for s in HOUSES for k in ("near","far","ramp")},
    "house-transport-stock-v1":{s+"."+k for s in HOUSES for k in ("near","far")},
    "materializer-v1":set(),
}


def required_bindings(id,descriptors,baseline,src):
    need(set(descriptors)==EXPECT_REQUIRE[id],"partial set of baseline companions")
    for role,item in descriptors.items():
        scope,k=role.split(".",1)
        name=item["repo_path"]
        if id=="house-transport-stock-v1":
            need(name.endswith(f"/{scope}_{k}_indexed.glb") and STOCK_INDEX.get(name)==item["git_blob"]
                 and item["commit"]==STOCK_INDEX_COMMIT,"wrong stock archive companion")
        else:
            old=baseline["buildings"][scope]["roles"][REQUIRE_ALIAS.get(k,k)]
            pin=baseline["payload_files"][old["file"]]
            need(name==pin["source_path"] and item["commit"]==pin["source_commit"] and item["git_blob"]==pin["git_blob"]
                 and item["sha256"]==pin["sha256"] and item["bytes"]==pin["bytes"],
                 "wrong original role/mesh/collider: "+role)
        data=pin_read(src,name)
        need(sha(data)==item["sha256"] and blob(data)==item["git_blob"] and len(data)==item["bytes"],
             "old companion differs: "+role)
    return {name:desc["git_blob"] for name,desc in descriptors.items()}


def bind_checks(id,roles,catalog,default,mat):
    if id=="clinic-porch-v2":
        role=roles["clinic.fixed_proxy_contract"]
        need(role["repo_path"].endswith("/clinic-proxies-v2.json") and role["json_pointer"]==""
             and catalog["buildings"]["clinic"]["base_box_count"]==19,
             "clinic does not replace the original 19-box source contract")
    elif id=="school-lod-v1":
        x=roles["school.lod_policy"]
        need(x["repo_path"].endswith("/school-lod-contract.json") and x["json_pointer"]=="/policy"
             and default["buildings"]["school"]["roles"]["fixed_proxy_contract"]["file"].endswith("/school-proxies-v2.json")
             and catalog["buildings"]["school"]["base_box_count"]==23,
             "school old proxy or route mismatched")
    elif id=="shop-edges-v1":
        a,b=roles["general.support_additions"],roles["grocery.support_additions"]
        need(a["git_blob"]==b["git_blob"] and a["repo_path"].endswith("/shop-edge-contract.json")
             and a["json_pointer"]!=b["json_pointer"],"partial or crossed shop support")
        for name in ("general","grocery"):
            need(roles[name+".support_additions"]["json_pointer"]=="/shops/"+name+"/paired_proposal/support_additions" and
                 default["buildings"][name]["policy"]["moving_leaf_boxes"]==6,
                 "wrong separate shop hinge")
    elif id=="du-mat-v3":
        old=default["buildings"]["du_hujra"]["roles"]
        new=mat["buildings"]["du_hujra"]["roles"]
        for role,r in roles.items():
            key=role.split(".",1)[1]
            need(new[key]["file"]=="payload/"+r["repo_path"]
                 and (new[key].get("json_pointer") or "")==(r.get("json_pointer") or "")
                 and mat["payload_files"][new[key]["file"]]["git_blob"]==r["git_blob"]
                 and old[key]["file"]!=new[key]["file"],"mat changed art or mixed old collision/selector")
        need(all(old[r]==new[r] for r in ("far","persistent_ramp_mesh","fixed_proxy_contract","threshold_hulls_and_directions")),
             "mat changed common source companions")


def compile_plan(plan,planner_bytes,anchor_set,bundle,chosen):
    catalog,default,mat=anchor_set
    accepted=check_choice(chosen)
    seen=plan["selected_ids"]
    need(plan["schema"]==SCHEMA and plan["owner_cut"]==OWNER
         and plan["ledger_cut"]=="ab4adf8eda62fb51d43d907b801464003f9a930b"
         and plan["base_catalog_compiled_sha256"]==BASE_CATALOG
         and plan["native_acceptance"]==plan["device_acceptance"]=="UNVERIFIED"
         and plan["activation_permitted"] is plan["apk_authorized"] is plan["placement_authorized"] is plan["release_authorized"] is False
         and plan["selection_state"]==("OPT_IN_SOURCE_PLAN_NOT_ACTIVATED" if accepted else "BASELINE_ONLY_NO_OVERLAY")
         and type(seen) is list and len(seen)==len(accepted) and set(seen)==accepted,
         "master plan is partial, stale, or implies readiness")
    need(plan["hold_states"].keys()==OVERLAY_HOLDS and
         all(isinstance(h,dict) and h["status"]=="HOLD" and h["owner"]==("OWNER" if k=="release" else "J1")
             for k,h in plan["hold_states"].items()),"lost downstream hold")
    bind,ev=plan["binding_operations"],plan["evidence_operations"]
    need(type(bind) is type(ev) is dict and set(bind)==accepted&BINDINGS.keys()
         and set(ev)==accepted-BINDINGS.keys(),"plan contains omitted/mixed operations")
    output,owners,visible_roles,inactive,companions={},{},{},{},{}
    src=real_dir(bundle/"sources")
    for group,ops in (("bindings",bind),("evidence",ev)):
        for id,op in sorted(ops.items()):
            roles=op["roles"]
            need(type(roles) is dict and roles and op["native_authority"] is False
                 and op["mode"]==OP_MODES[id],"operation authority or empty roles")
            need(op.get("requires_selection",[])==(["materializer-v1"] if id=="du-mat-v3" else []),
                 "lost opt-in dependency")
            need(op["commit"]==UPSTREAM_PUB[id]["commit"] and not (set(op["conflicts"]) & accepted),
                 "stale or conflicting selected publication")
            companions[id]=required_bindings(id,op["requires"],default,src)
            if group=="bindings":
                need(set(roles)==BINDINGS[id],"partial near/collision or shared support operation")
                bind_checks(id,roles,catalog,default,mat)
            elif id.startswith("house-transport-"):
                archive_paths={item["repo_path"] for item in roles.values() if item["repo_path"].endswith(".zip")}
                want="entry-index-v2.zip" if id=="house-transport-entry-v2" else "stock-index-v1.zip"
                need(len(archive_paths)==1 and next(iter(archive_paths)).endswith("/"+want),
                     "archive variant mixed or combined")
            for role,item in sorted(roles.items()):
                name,data=allow_role(role,item,src,UPSTREAM_PUB[id])
                path=f"{group}/{name}"
                need(path not in output or output[path]==data,"incompatible payload dictionary collision")
                output[path]=data
                ref={"file":path,"origin":item["commit"],"sha256":item["sha256"],
                     "git_blob":item["git_blob"],"json_pointer":item.get("json_pointer")}
                if group=="bindings":
                    need(role not in owners,"duplicate effective binding")
                    owners[role]=id
                    scope,slot=role.split(".",1)
                    old=default["buildings"][scope]["roles"].get(slot)
                    was=old and default["payload_files"][old["file"]]
                    need(bool(was)==(slot!="support_additions"),"missing or unexpected baseline role")
                    visible_roles[role]={"record_id":id,"previous_baseline":was,"proposed_exact_source":ref}
                else:
                    inactive.setdefault(id,{})[role]=ref
            evidence=op.get("evidence_roles",{})
            need(type(evidence) is dict and not set(evidence)&set(roles),
                 "evidence role name collides with a true operation")
            for k,item in sorted(evidence.items()):
                name,data=allow_role(k,item,src,UPSTREAM_PUB[id])
                path=f"evidence/{name}"
                need(path not in output or output[path]==data,"nonidentical evidence payload collision")
                output[path]=data
                inactive.setdefault(id,{})[k]={
                    "file":path,"origin":item["commit"],"sha256":item["sha256"],
                    "git_blob":item["git_blob"],"json_pointer":item.get("json_pointer")
                }
    need(len(visible_roles)==sum(len(BINDINGS[k]) for k in bind),"incomplete binding coverage")
    doc={
        "schema":"orom.j2.lr101.sealed-overlay-preview/1",
        "request":OWNER,"source_only":True,"activation_permitted":False,
        "native_or_physical_A35_verified":False,"apk_authorized":False,"native_hold_unchanged":True,
        "catalog_sha256":BASE_CATALOG,"untouched_default_materializer_receipt_sha256":BASE_DEFAULT,
        "untouched_optional_reference_sha256":BASE_MAT,
        "planner_output_sha256":sha(planner_bytes),
        "overlay_input_inventory_sha256":plan["overlay_input_inventory_sha256"],
        "selected_ids":sorted(accepted),"holds":plan["hold_states"],
        "binding_proposals_not_installed_in_baseline":visible_roles,
        "reverified_old_companion_git_blobs":companions,
        "evidence_read_only_no_extraction":inactive,
        "payload":{k:{"sha256":sha(b),"git_blob":blob(b),"bytes":len(b)} for k,b in sorted(output.items())},
    }
    return SimpleNamespace(entries={**output,SEAL:canonical(doc)}, receipt=canonical(doc), plan=doc)


def work_guard(path,foreign):
    root=real_dir(path)
    st=root.stat()
    need(root not in (Path.home(),Path("/")) and st.st_uid==os.geteuid() and stat.S_IMODE(st.st_mode)==0o700,
         "scratch must be an owned 0700 disposable directory")
    for base in foreign:
        need(not (base==root or base.is_relative_to(root) or root.is_relative_to(base)),"scratch overlaps read-only inputs")
    for p in (root,*root.parents):
        need(not any(os.path.lexists(p/s) for s in (".git",".github",".godot","project.godot")) and
             not all(os.path.lexists(p/s) for s in ("HEAD","objects","refs")),
             "scratch lies in a live Git/project tree")
    return root


def dir_names(root):
    return {p.name for p in root.iterdir()}


def sealed(root,expected):
    need(root.is_dir() and not root.is_symlink() and stat.S_IMODE(root.stat().st_mode)==0o700,
         "missing sealed stage")
    paths,dirs={},set()
    for p in root.rglob("*"):
        s=p.lstat()
        rel=p.relative_to(root).as_posix()
        safe_path(rel)
        if stat.S_ISDIR(s.st_mode):
            need(stat.S_IMODE(s.st_mode)==0o700,"wrong staged directory mode")
            dirs.add(rel)
        else:
            need(stat.S_ISREG(s.st_mode) and s.st_nlink==1 and stat.S_IMODE(s.st_mode)==0o600,
                 "linked, nonregular or wrong-mode staged file")
            need(rel in expected and s.st_size==len(expected[rel]) and p.read_bytes()==expected[rel],
                 "staged contents changed: "+rel)
            paths[rel]=s.st_size
    need(paths.keys()==expected.keys() and dirs=={
         a.as_posix() for k in expected for a in safe_path(k).parents if a!=PurePosixPath(".")},
         "extra or missing sealed paths")


def rename_new(fd,src,dst):
    # One Linux no-replace operation, using the pinned scratch directory descriptor.
    need(src==Path(src).name and dst==Path(dst).name,"atomic names must stay in scratch")
    fn=getattr(ctypes.CDLL(None,use_errno=True),"renameat2",None)
    need(fn is not None and sys.platform=="linux","Linux atomic rename unavailable")
    fn.argtypes=[ctypes.c_int,ctypes.c_char_p,ctypes.c_int,ctypes.c_char_p,ctypes.c_uint]
    fn.restype=ctypes.c_int
    if fn(fd,os.fsencode(src),fd,os.fsencode(dst),1)!=0:
        error=ctypes.get_errno()
        if error in (errno.ENOSYS,errno.EINVAL,errno.ENOTSUP):
            raise ValueError("no atomic no-replace support on scratch filesystem")
        raise OSError(error,os.strerror(error),dst)


def write_exact(path,raw):
    handle=os.open(path,os.O_WRONLY|os.O_NOFOLLOW|os.O_CREAT|os.O_EXCL,0o600)
    with os.fdopen(handle,"wb") as out:
        out.write(raw)
        out.flush()
        os.fchmod(out.fileno(),0o600)
        os.fsync(out.fileno())


def fsync_subdirs(root):
    for p in (root,*[q for q in root.rglob("*") if q.is_dir()]):
        p.chmod(0o700)
        d=os.open(p,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
        try:
            os.fsync(d)
        finally:
            os.close(d)


def operate(action,root,result):
    fd=os.open(root,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
    final=root/DEST
    try:
        fcntl.flock(fd,(fcntl.LOCK_SH if action in ("preview","verify") else fcntl.LOCK_EX)|fcntl.LOCK_NB)
        attr=lambda x: (x.st_dev,x.st_ino)
        need(attr(root.stat())==attr(os.fstat(fd)),"scratch identity changed")
        if action in ("preview","stage"):
            need(not dir_names(root),"scratch is not empty")
        else:
            need(dir_names(root)=={DEST},"not an exact isolated handoff")
        if action=="preview":
            return result.receipt
        if action=="verify":
            sealed(final,result.entries)
            return result.receipt
        if action=="stage":
            stage=Path(tempfile.mkdtemp(dir=root,prefix=".lr101-new-"))
            try:
                for name,raw in sorted(result.entries.items()):
                    p=stage/safe_path(name)
                    p.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
                    write_exact(p,raw)
                fsync_subdirs(stage)
                sealed(stage,result.entries)
                need(dir_names(root)=={stage.name} and attr(root.stat())==attr(os.fstat(fd)),"scratch changed during stage")
                rename_new(fd,stage.name,DEST)
                os.fsync(fd)
                return result.receipt
            finally:
                if stage.is_dir() and not stage.is_symlink():
                    from shutil import rmtree
                    rmtree(stage)
        need(action=="rollback","invalid action")
        sealed(final,result.entries)
        retired=root/(".lr101-retired-"+uuid.uuid4().hex)
        rename_new(fd,DEST,retired.name)
        for path in result.entries:
            (retired/safe_path(path)).unlink()
        parent_dirs={a for k in result.entries for a in safe_path(k).parents if a!=PurePosixPath(".")}
        for parent in sorted(parent_dirs,key=lambda v:(-len(v.parts),v.as_posix())):
            (retired/parent).rmdir()
        retired.rmdir()
        os.fsync(fd)
        need(not dir_names(root),"scratch not restored")
        return canonical({"result":"exact_seal_retired_only","scratch_restored_empty":True,
                          "upstream_default_not_touched":BASE_DEFAULT, "removed_receipt_sha256":sha(result.receipt),
                          "activation_permitted":False})
    finally:
        os.close(fd)


def arguments():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("action",choices=["preview","stage","verify","rollback"])
    p.add_argument("--planner",type=Path,required=True,help="byte-frozen LR-101 planner folder")
    p.add_argument("--bundle",type=Path,required=True,help="exact anchored LR-101 planner inputs")
    p.add_argument("--scratch",type=Path,required=True,help="existing private scratch outside every worktree")
    p.add_argument("--select",action="append",default=[],help="one explicit published opt-in ID, repeat by ID")
    p.add_argument("--compare-plan",type=Path,help="optionally demand an exact full requested plan before any write")
    p.add_argument("--activation",action="store_true",help="valid plan remains a source-only refusal (exit 2)")
    return p.parse_args()


def main():
    a=arguments()
    try:
        selected=check_choice(a.select)
        sources=real_dir(a.bundle)
        planner=planner_snapshot(a.planner)
        root=work_guard(a.scratch,[HERE,planner,sources])
        src=anchored(sources)
        plan,b=plan_from(planner,sources,sorted(selected))
        if a.compare_plan:
            need(a.compare_plan.is_file() and not a.compare_plan.is_symlink() and a.compare_plan.stat().st_size<1_000_000,
                 "comparison must be a small ordinary file")
            need(canonical(parse(a.compare_plan.read_bytes()))==b,"partial or mismatched full plan refusal")
        result=compile_plan(plan,b,src,sources,a.select)
        if a.activation:
            sys.stdout.buffer.write(result.receipt)
            return 2
        sys.stdout.buffer.write(operate(a.action,root,result))
        return 0
    except (ValueError,OSError,TypeError,KeyError,IndexError,RecursionError,subprocess.SubprocessError) as e:
        print("OVERLAY_REFUSED:",e,file=sys.stderr)
        return 1


if __name__=="__main__":
    raise SystemExit(main())
